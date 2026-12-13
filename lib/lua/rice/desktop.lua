local S,P,Paths,H=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.hypr')
local M={}
local shared={launcher=true,spotify=true,controlcenter=true,keybinds=true,calendar=true,processes=true,desktop=true}
function M.config(surface) return Paths.quickshell..'/'..(shared[surface] and 'desktop' or surface) end
function M.call(surface,target,method,...)
    local args={'qs','-p',M.config(surface),'ipc','call',target,method}
    for _,value in ipairs({...}) do args[#args+1]=value end
    return S.run(args)
end
function M.start_desktop()
    local lock=assert(S.lock('quickshell-start-'..require('rice.startup').session(),3),'Quickshell startup is busy')
    local function healthy()
        local out,code=P.run({'qs','-p',M.config('desktop'),'ipc','call','desktop','isReady'},{timeout=.3})
        return code==0 and S.trim(out)=='true'
    end
    local pid=tonumber((S.run({'systemctl','--user','show','verum-quickshell.service','-p','MainPID','--value'})))
    local signature=os.getenv('HYPRLAND_INSTANCE_SIGNATURE')
    if pid and pid>0 and signature then
        local env=S.read('/proc/'..pid..'/environ') or ''
        local old=env:match('HYPRLAND_INSTANCE_SIGNATURE=([^%z]*)')
        if old~=signature then S.checked({'systemctl','--user','stop','verum-quickshell.service'}) end
    end
    if healthy() then return end
    local _,manager=S.run({'systemctl','--user','show-environment'})
    if manager~=0 then P.detach({'qs','-p',M.config('desktop'),'-n'});return end
    local _,active=S.run({'systemctl','--user','is-active','--quiet','verum-quickshell.service'})
    if active==0 then
        -- systemd's "active" only means the process exists. Recover a Qt engine
        -- whose IPC never became usable instead of adopting it indefinitely.
        for _=1,4 do
            P.sleep(.15);if healthy() then return end
        end
        S.checked({'systemctl','--user','stop','verum-quickshell.service'})
    end
    S.run({'systemctl','--user','reset-failed','verum-quickshell.service'})
    local args={'systemd-run','--user','--quiet','--collect','--unit=verum-quickshell',
        '--property=Delegate=memory','--property=MemoryAccounting=yes','--property=PartOf=graphical-session.target',
        '--property=StartLimitIntervalSec=30','--property=StartLimitBurst=3','--property=Restart=on-failure',
        '--property=RestartSec=3','--property=KillMode=process'}
    for _,key in ipairs({'WAYLAND_DISPLAY','DISPLAY','HYPRLAND_INSTANCE_SIGNATURE','XDG_CURRENT_DESKTOP','XDG_SESSION_TYPE',
            'QT_QPA_PLATFORM','QT_QPA_PLATFORMTHEME','QSG_RHI_BACKEND','QT_QUICK_CONTROLS_STYLE','QT_STYLE_OVERRIDE'}) do
        if os.getenv(key) then args[#args+1]='--setenv='..key..'='..os.getenv(key) end
    end
    for _,value in ipairs({assert(S.which('qs'),'Quickshell is not installed'),'-p',M.config('desktop'),'-n'}) do args[#args+1]=value end
    S.checked(args)
end
function M.start(surface,target,method)
    if shared[surface] then M.start_desktop() else P.detach({'qs','-p',M.config(surface),'-n'}) end
    for _=1,20 do local _,code=M.call(surface,target,method or 'open');if code==0 then return true end;P.sleep(.25) end
    return false
end
function M.toggle(surface,target)
    if not S.which('qs') or not S.exists(M.config(surface)..'/shell.qml') then return false end
    local _,code=M.call(surface,target,'toggle');return code==0 or M.start(surface,target,'open')
end
function M.page(name)
    local open,code=M.call('controlcenter','controlcenter','isOpen')
    if code~=0 and not M.start('controlcenter','controlcenter') then return false end
    local current=M.call('controlcenter','controlcenter','currentPage')
    if open=='true' and current==name then return select(2,M.call('controlcenter','controlcenter','close'))==0 end
    return select(2,M.call('controlcenter','controlcenter','showPage',name))==0
end
function M.lock()
    if select(2,S.run({'pidof','hyprlock'}))==0 then return true end
    if select(2,S.run({'loginctl','lock-session'}))==0 then return true end
    assert(S.which('hyprlock'),'hyprlock is not installed');return P.detach({'hyprlock','-c',Paths.apps..'/hyprlock/hyprlock.conf'})
end
function M.lid_close() S.run({'playerctl','--all-players','pause'});M.lock();P.sleep(.15);H.dpms('off') end
function M.restore()
    local fields={};for v in ((os.getenv('HYPR_MONITOR_LINE') or 'eDP-1,preferred,auto,1.0')..','):gmatch('(.-),') do fields[#fields+1]=v end
    for _=1,5 do
        H.monitor(unpack(fields));H.dpms('on')
        for _,m in ipairs(H.query('monitors')) do if m.dpmsStatus then M.lock();return end end
        P.sleep(.4)
    end;H.dpms('on');M.lock()
end
function M.hidden(open)
    local monitor=H.focused();local special=(monitor.specialWorkspace or {}).name
    if open then if special~='special:hidden' and tostring((monitor.activeWorkspace or {}).name)=='1' then H.special('hidden') end
    elseif special=='special:hidden' then H.special('hidden');H.goto_workspace('1') end
end
return M
