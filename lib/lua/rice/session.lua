local S,P,Paths,H=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.hypr')
local M={}
function M.screenshot(mode)
    assert(mode=='full' or mode=='selection','Unknown screenshot mode');local args={'grim','-l','1'}
    if mode=='selection' then local geometry,code=P.run({'slurp'});geometry=S.trim(geometry);if code~=0 or geometry=='' then return end;args[#args+1]='-g';args[#args+1]=geometry end
    local dir=os.getenv('HYPR_SCREENSHOT_DIR') or Paths.home..'/Pictures/Screenshots';S.mkdir(dir)
    local file=dir..'/screenshot-'..os.date('%Y%m%d-%H%M%S')..string.format('-%06d-%d.png',math.floor((P.now()%1)*1e6),P.pid());args[#args+1]=file
    S.checked(args);local stat=P.stat(file);assert(stat and stat.size>0,'Nothing was captured')
    if S.which('wl-copy') then
        -- wl-copy forks a clipboard owner. Capturing its output pipes waits
        -- for that persistent child, causing a five-second timeout per shot.
        -- Pass the PNG directly, discard output, and wait only for its parent.
        local _,code=P.run({'wl-copy','--type','image/png'},{inherit=true,quiet=true,stdin_file=file})
        if code~=0 then S.notify('Screenshot saved; clipboard failed',file,{'-i',file});return end
    end
    S.notify('Screenshot saved',S.basename(file),{'-i',file})
end
function M.power(action)
    if action=='lock' then require('rice.desktop').lock()
    elseif action=='logout' then H.dispatch('hl.dsp.exit()','exit')
    elseif action=='reboot' or action=='suspend' then S.checked({'systemctl',action})
    elseif action=='shutdown' then
        if S.which('rofi') then
            S.mkdir(Paths.run);local theme=Paths.run..'/shutdown-splash.rasi';S.atomic(theme,'* { background-color: black; text-color: red; }\nwindow { fullscreen: true; padding: 40% 0%; }\ntextbox { font: "Impact 150"; horizontal-align: 0.5; vertical-align: 0.5; }\n')
            P.run({'rofi','-e',os.getenv('HYPR_SHUTDOWN_TEXT') or 'MOGGER','-theme',theme},{timeout=1})
        end;S.checked({'systemctl','poweroff'})
    else error('Unknown power action',0) end
end
function M.power_menu()
    local J,R=require('rice.json'),require('rice.rofi');local rows={}
    for i,action in ipairs({'shutdown','reboot','logout','lock'}) do rows[#rows+1]={key=action,label=J.utf8(({0xf011,0xead2,0xf08b,0xf023})[i])} end
    local row=R.choose(rows,'power','Power');if row then M.power(row.key) end
end
function M.splash_ready()
    local Startup=require('rice.startup');local token=os.getenv('HYPR_STARTUP_TOKEN')
    if token then return Startup.ready(token) end
    -- Standalone previews inspect the live desktop, not an old startup result.
    for _,component in ipairs(Startup.components()) do
        if component.enabled~=false and S.which(component.binary) and not Startup.probe(component) then return false end
    end
    return true
end
function M.splash()
    if not S.which('qs') or not S.exists(Paths.root..'/assets/splash.mp4') then return end
    local name=(os.getenv('HYPRLAND_INSTANCE_SIGNATURE') or os.getenv('WAYLAND_DISPLAY') or 'default'):gsub('[^%w_-]','_');local lock=S.lock('splash-'..name);if not lock then return end
    S.mkdir(Paths.cache)
    local out,code,err=P.run({'qs','-p',Paths.quickshell..'/splash','-n'},{timeout=15,env={QT_NO_XDG_DESKTOP_PORTAL='1',QT_FFMPEG_DECODING_HW_DEVICE_TYPES=','}})
    S.write(Paths.cache..'/splash.log',out..err..(code~=0 and '\nsplash: exited with status '..code..'; login continues\n' or ''))
end
function M.splash_dismiss()
    local Startup=require('rice.startup')
    -- Escape remains an ordinary application key when no splash is active.
    local lock=S.lock('splash-'..Startup.session())
    if lock then P.unlock(lock);return end
    Startup.command({'qs','-p',Paths.quickshell..'/splash','ipc','call','splash','dismiss'},.2)
    -- This fallback is outside Qt: it still works if decoding or the event
    -- loop is frozen. Only the current session's splash is stopped.
    Startup.stop({shell='splash'})
end
function M.waybar()
    if not S.which('waybar') then return end;local lock=S.lock('waybar-supervisor');if not lock then return end
    local ready
    for _=1,100 do if pcall(H.directory) then ready=true;break end;P.sleep(.1) end
    assert(ready,'Hyprland socket never appeared');S.mkdir(Paths.cache)
    local logfile=Paths.cache..'/waybar-start.log';local log=assert(io.open(logfile,'w'));local fails=0
    while fails<5 do
        local started=P.now();local child=P.spawn({'waybar','-c',Paths.waybar..'/config.jsonc','-s',Paths.waybar..'/style.css'});P.C.close(child.input)
        local fds={{fd=child.output},{fd=child.error}}
        while #fds>0 do
            for _,event in ipairs(P.poll(fds,1000)) do local bytes,err=P.read(event.fd)
                if bytes and bytes~='' then log:write(bytes);log:flush()
                elseif bytes=='' or (not bytes and err~=11 and err~=4) then
                    P.C.close(event.fd);for i=#fds,1,-1 do if fds[i].fd==event.fd then table.remove(fds,i) end end
                end
            end
        end
        P.status(child.pid,true);local ran=P.now()-started;fails=ran>=5 and 0 or fails+1
        log:write(string.format('\nwaybar exited after %.1fs (%d fast failures)\n',ran,fails));log:flush();if fails<5 then P.sleep(1) end
    end;log:close();S.notify('Waybar','Failed to start after 5 attempts. See '..logfile,{'-u','critical'})
end
return M
