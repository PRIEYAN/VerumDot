-- Login and full desktop reload share one bounded startup transaction.
-- Workers start independent components in parallel; only their readiness
-- acknowledgements can release the splash. Desktop applications are untouched.
local S,P,J,Paths,H=require('rice.system'),require('rice.posix'),require('rice.json'),require('rice.paths'),require('rice.hypr')
local M={timeout=10,proc='/proc'}
M.panels={'launcher','spotify','controlcenter','keybinds','calendar','processes'}

function M.waybar_helpers()
    local scripts={Paths.scripts..'/waybar-volume.lua',Paths.scripts..'/waybar-spotify.lua',
        Paths.scripts..'/waybar-wifi.lua',Paths.scripts..'/waybar-bluetooth.lua',Paths.scripts..'/power-menu.lua'}
    for _,name in ipairs({'clock-status','hypr-tabs','app-info','brightness-status','mic-status','battery-status','stay-awake'}) do
        scripts[#scripts+1]=Paths.waybar..'/scripts/'..name..'.lua'
    end
    return {scripts=scripts}
end

function M.session()
    return (os.getenv('HYPRLAND_INSTANCE_SIGNATURE') or os.getenv('WAYLAND_DISPLAY') or 'default'):gsub('[^%w_-]','_')
end
function M.state_path() return Paths.run..'/startup-'..M.session()..'.json' end
function M.state()
    local ok,value=pcall(J.decode,S.read(M.state_path()) or '')
    return ok and type(value)=='table' and value or nil
end
function M.ready(token)
    local state=M.state()
    return state~=nil and state.token==token and state.phase=='ready'
end
function M.command(args,seconds)
    local out,rc=P.run(args,{timeout=seconds or .5})
    return rc==0,S.trim(out)
end
function M.layers_ready(namespace)
    local ok,layers=pcall(H.query,'layers')
    local monitors_ok,monitors=pcall(H.query,'monitors')
    if not ok or not monitors_ok or #monitors==0 then return false end
    for _,monitor in ipairs(monitors) do
        local found=false
        for _,level in pairs((layers[monitor.name] or {}).levels or {}) do
            for _,layer in ipairs(level) do
                if layer.namespace==namespace and (layer.w or 0)>0 and (layer.h or 0)>0 and (layer.alpha or 1)>=.99 then found=true end
            end
        end
        if not found then return false end
    end
    return true
end

-- Match argv, owner, session and process start time, never a substring of an
-- arbitrary command. Recheck identity immediately before sending a signal.
function M.matches(component,args)
    local exe=S.basename(args[1] or '')
    if component.scripts then
        for _,script in ipairs(component.scripts) do if exe=='luajit' and args[2]==script then return true end end
        return false
    end
    if component.script then return exe=='luajit' and args[2]==Paths.scripts..'/'..component.script..'.lua' end
    if component.shell then
        return (exe=='qs' or exe=='quickshell') and args[2]=='-p' and args[3]==Paths.quickshell..'/'..component.shell
    end
    if component.id=='bluetooth' then return exe=='blueman-applet' or (exe:match('^python') and S.basename(args[2] or '')=='blueman-applet') end
    return exe==component.binary
end
function M.identity(pid)
    local path=M.proc..'/'..pid
    if S.owner(path)~=P.uid() then return nil end
    local fields=S.words((S.read(path..'/stat') or ''):match('^.*%) (.*)$') or '')
    if fields[1]=='Z' or not fields[20] then return nil end
    return fields[20]
end
function M.processes(component)
    local result={}
    for _,pid in ipairs(P.list(M.proc)) do
        if pid:match('^%d+$') then
            local path=M.proc..'/'..pid
            local args={};for value in (S.read(path..'/cmdline') or ''):gmatch('([^%z]+)') do args[#args+1]=value end
            if M.matches(component,args) then
                local env=S.read(path..'/environ') or ''
                local signature=env:match('HYPRLAND_INSTANCE_SIGNATURE=([^%z]*)')
                local display=env:match('WAYLAND_DISPLAY=([^%z]*)')
                local same=signature and signature==os.getenv('HYPRLAND_INSTANCE_SIGNATURE')
                    or (not signature and display and display==os.getenv('WAYLAND_DISPLAY'))
                local token=same and M.identity(pid)
                if token then result[#result+1]={pid=tonumber(pid),token=token} end
            end
        end
    end
    return result
end
function M.stop(component)
    local processes=M.processes(component)
    for _,process in ipairs(processes) do
        if M.identity(process.pid)==process.token then P.C.kill(process.pid,15) end
    end
    local deadline=P.now()+.8
    repeat
        local alive=false
        for _,process in ipairs(processes) do if M.identity(process.pid)==process.token then alive=true end end
        if not alive then return end
        P.sleep(.04)
    until P.now()>=deadline
    for _,process in ipairs(processes) do
        if M.identity(process.pid)==process.token then P.C.kill(process.pid,9) end
    end
    -- Let process-owned locks and Wayland/D-Bus names be released.
    P.sleep(.1)
end

function M.components()
    local settings=assert(loadfile(Paths.root..'/config/settings.lua'))()
    local function script(name) return {'luajit',Paths.scripts..'/'..name..'.lua'} end
    local components={
        {id='wallpaper',binary='awww',process_binary='awww-daemon',once=true,args={'luajit',Paths.scripts..'/wallpaper.lua','init'},layer='awww-daemon'},
        {id='waybar',binary='waybar',script='waybar-start',args=script('waybar-start'),layer='waybar'},
        {id='desktop',binary='qs',shell='desktop',once=true,args=script('quickshell-start'),ipc='desktop'},
        {id='voice',binary='qs',shell='voice',args={'qs','-p',Paths.quickshell..'/voice','-n'},ipc='voice'},
        {id='battery-watch',binary='luajit',script='battery-watch',args=script('battery-watch')},
        {id='battery-alert',binary='luajit',script='battery-alert',args=script('battery-alert'),enabled=require('rice.battery').path()~=nil},
        {id='idle',binary='hypridle',args={'hypridle'}},
        {id='notifications',binary='mako',args={'mako','--config',Paths.apps..'/mako/config'},bus='org.freedesktop.Notifications'},
        {id='network',binary='nm-applet',args={'nm-applet','--indicator'},bus='org.freedesktop.network-manager-applet'},
        {id='bluetooth',binary='blueman-applet',args={'blueman-applet'},bus='org.blueman.Applet'},
        {id='eww',binary='eww',once=true,args={'eww','-c',Paths.eww,'daemon'}},
    }
    if settings.session_env then
        components[#components+1]={id='polkit',binary='systemctl',once=true,args={'systemctl','--user','start','hyprpolkitagent.service'}}
    end
    return components
end
function M.probe(component)
    if component.ipc then
        local ok,out=M.command({'qs','-p',Paths.quickshell..'/'..component.shell,'ipc','call',component.ipc,'isReady'})
        if not ok or out~='true' then return false end
        if component.id=='desktop' then
            -- The root IPC can respond while a panel's handler is unavailable.
            -- Check each actual click target without opening any UI.
            for _,target in ipairs(M.panels) do
                local alive,value=M.command({'qs','-p',Paths.quickshell..'/desktop','ipc','call',target,'isOpen'})
                if not alive or (value~='true' and value~='false') then return false end
            end
        end
        return true
    elseif component.layer then
        if not M.layers_ready(component.layer) then return false end
        if component.id=='wallpaper' then return M.command({'awww','query'}) end
        return #M.processes(component)>0
    elseif component.id=='polkit' then
        return M.command({'systemctl','--user','is-active','--quiet','hyprpolkitagent.service'})
    elseif component.id=='eww' then
        return M.command({'eww','-c',Paths.eww,'ping'})
    end
    if #M.processes(component)==0 then return false end
    if component.bus then
        local ok,out=M.command({'busctl','--user','call','org.freedesktop.DBus','/org/freedesktop/DBus','org.freedesktop.DBus','NameHasOwner','s',component.bus})
        return ok and out=='b true'
    end
    return true
end

function M.component(id,mode)
    local component
    for _,candidate in ipairs(M.components()) do if candidate.id==id then component=candidate;break end end
    assert(component,'Unknown startup component: '..tostring(id))
    if mode=='verify' then return M.probe(component) and 0 or 1 end
    if mode=='reload' then
        if id=='desktop' then
            -- Stop the unit before killing a fallback process so Restart=on-failure
            -- cannot resurrect the old Qt engine while its replacement starts.
            M.command({'systemctl','--user','stop','verum-quickshell.service'},2)
            -- Older startup configs ran each panel separately. Retire those
            -- engines too, otherwise their layers/IPC can outlive this reload.
            for _,shell in ipairs(M.panels) do M.stop({shell=shell}) end
        elseif id=='eww' then M.command({'eww','-c',Paths.eww,'kill'},1)
        elseif id=='polkit' then M.command({'systemctl','--user','stop','hyprpolkitagent.service'},1) end
        if id~='polkit' then M.stop(component.process_binary and {binary=component.process_binary} or component) end
        if id=='waybar' then
            M.stop({binary='waybar'})
            -- Custom modules use their own process groups. Clean up any that
            -- survived the old bar before its replacement starts new readers.
            M.stop(M.waybar_helpers())
        end
    end
    -- Idempotent login: existing healthy services are adopted; reload replaces them.
    if mode=='reload' or not M.probe(component) then
        if component.once then
            if not M.command(component.args,6) then return 1 end
        else P.detach(component.args) end
    end
    local deadline=P.now()+7
    local stableSince
    repeat
        local ok,ready=pcall(M.probe,component)
        if ok and ready then
            stableSince=stableSince or P.now()
            if P.now()-stableSince>=.35 then return 0 end
        else stableSince=nil end
        P.sleep(.12)
    until P.now()>=deadline
    return 1
end

function M.verify(components,state,update,deadline)
    local ready=true;local jobs={}
    for _,component in ipairs(components) do
        if state.components[component.id]=='ready' then
            local child=P.spawn({'luajit',Paths.scripts..'/session-start.lua','component',component.id,'verify'},{inherit=true,quiet=true})
            jobs[#jobs+1]={id=component.id,pid=child.pid,status='starting'}
        elseif state.components[component.id]~='skipped' then ready=false end
    end
    local verified=M.wait_jobs(jobs,deadline,function(job)
        state.components[job.id]=job.status
        if job.status~='ready' then update(job.id) end
    end)
    return ready and verified
end

-- Every worker must finish successfully. Timeout/failure is explicitly recorded
-- and must never masquerade as readiness. The splash has its own watchdog.
function M.wait_jobs(jobs,deadline,update)
    repeat
        local pending=false
        for _,job in ipairs(jobs) do
            if job.status=='starting' then
                local code=P.status(job.pid,false)
                if code~=nil then job.status=code==0 and 'ready' or 'failed';update(job)
                else pending=true end
            end
        end
        if not pending then break end
        P.sleep(.05)
    until P.now()>=deadline
    local ready=true
    for _,job in ipairs(jobs) do
        if job.status=='starting' then
            P.C.kill(-job.pid,9);P.status(job.pid,true);job.status='timeout';update(job)
        end
        if job.status~='ready' then ready=false end
    end
    return ready
end

function M.run(mode)
    assert(mode=='start' or mode=='reload','Usage: session-start.lua [start|reload]')
    local lock=S.lock('startup-'..M.session());if not lock then return end
    S.mkdir(Paths.cache)
    local log=assert(io.open(Paths.cache..'/startup.log','w'))
    local state={token=M.session()..'-'..P.pid()..'-'..math.floor(P.now()*1000),phase='starting',components={},started=P.now()}
    local function save(message)
        S.atomic(M.state_path(),J.encode(state))
        if message then log:write(string.format('%.2fs %s\n',P.now()-state.started,message));log:flush() end
    end
    save(mode)
    P.detach({'luajit',Paths.scripts..'/splash.lua'},{env={HYPR_STARTUP_TOKEN=state.token}})
    -- Cover the desktop before restarting its UI. A broken/missing splash must
    -- never stop service startup, so this handshake is bounded too.
    local coverDeadline=P.now()+1.8
    repeat
        local ok,out=M.command({'qs','-p',Paths.quickshell..'/splash','ipc','call','splash','isCovered'},.2)
        if ok and out=='true' then break end
        P.sleep(.05)
    until P.now()>=coverDeadline
    if mode=='reload' then
        local ok,reply=pcall(H.request,'reload')
        state.config_ready=ok and S.trim(reply)=='ok'
        save(state.config_ready and ('config reload: '..S.trim(reply)) or ('config reload failed: '..tostring(reply)))
    end
    local configOk,configErrors=pcall(H.request,'configerrors')
    state.config_ready=state.config_ready~=false and configOk and S.trim(configErrors)==''
    if not state.config_ready then save('Hyprland configuration errors: '..tostring(configErrors)) end
    local settings=assert(loadfile(Paths.root..'/config/settings.lua'))()
    if settings.session_env then
        M.command({'dbus-update-activation-environment','--systemd','WAYLAND_DISPLAY','XDG_CURRENT_DESKTOP','HYPRLAND_INSTANCE_SIGNATURE'},1)
    end
    local jobs={};local components=M.components()
    for _,component in ipairs(components) do
        if component.enabled==false or not S.which(component.binary) then
            state.components[component.id]='skipped'
        else
            local child=P.spawn({'luajit',Paths.scripts..'/session-start.lua','component',component.id,mode},{inherit=true,quiet=true})
            jobs[#jobs+1]={id=component.id,pid=child.pid,status='starting'}
            state.components[component.id]='starting'
        end
    end
    save('components launched')
    local allReady=M.wait_jobs(jobs,state.started+M.timeout,function(job)
        state.components[job.id]=job.status;save(job.id..': '..job.status)
    end)
    -- An early worker may have exited after acknowledging readiness while a
    -- slower one was starting. Do not release the splash on that stale result.
    local verified=M.verify(components,state,function(id) save(id..': failed final readiness check') end,state.started+M.timeout)
    allReady=allReady and verified and state.config_ready
    state.phase=allReady and 'ready' or 'failed'
    save(allReady and 'desktop ready' or 'startup incomplete; splash will use its timeout')
    log:close()
    -- Keep repeat presses serialized through the fade/timeout, not just until
    -- the workers finish. A second generation must not inherit the first splash.
    while P.now()<state.started+15.5 do
        local splashLock=S.lock('splash-'..M.session())
        if splashLock then P.unlock(splashLock);break end
        P.sleep(.1)
    end
end
return M
