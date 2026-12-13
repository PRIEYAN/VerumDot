-- Executable entrypoints share Lua modules; no script embeds a shell program.
local S,P,Paths,J=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.json')
local M={handlers={}}
local C=M.handlers
local function emit(value) if type(value)=='table' then S.emit(value) elseif type(value)=='string' then print(value) end end
local function bar(method,...) return emit(require('rice.bar')[method](...)) end
local function hardware(method,...) return emit(require('rice.hardware')[method](...)) end
local function migrate()
    local marker=Paths.state..'/.migrated-v1';if S.exists(marker) then return end
    local cache=os.getenv('XDG_CACHE_HOME') or Paths.home..'/.cache'
    for old,key in pairs({[cache..'/hypr_wallpaper']='wallpaper',[cache..'/hypr_lock_wallpaper']='wallpaper-lock',[cache..'/hypr_brightness_boost']='brightness-boost',['/tmp/waybar-performance-mode']='power-mode'}) do
        if not S.exists(Paths.state..'/'..key) and S.owner(old)==P.uid() then local text=S.trim(S.read(old));if text~='' then S.state_set(key,text) end end
    end;S.mkdir(Paths.state);S.atomic(marker,'')
end
C['app-info']=function() bar('app_info') end
C['clock-status']=function() bar('clock') end
C['hypr-tabs']=function(a) bar('workspace',a[1]) end
C['brightness-status']=function(a) bar(a[1]=='--watch' and 'watch_brightness' or 'brightness') end
C['waybar-volume']=function(a) bar(a[1]=='--watch' and 'watch_volume' or 'volume') end
C['mic-status']=function() bar('mic') end
C['mic-toggle']=function() hardware('audio','mic') end
C['volume-control']=function(a) hardware('audio',a[1],a[2]) end
C['brightness-control']=function(a) migrate();hardware('brightness_action',a[1],a[2]) end
C['brightness-adjust']=C['brightness-control']
C['eye-comfort-toggle']=function(a) hardware('eye',a[1]=='apply' and a[2] or a[1] or 'toggle',a[1]=='apply' and a[3] or nil) end
C['fan-control']=function(a) hardware('fan',a[1] or 'get',a[2]) end
C['battery-status']=function() emit(require('rice.battery').bar()) end
C['battery-alert']=function() require('rice.battery').alerts() end
C['battery-watch']=function() require('rice.battery').watch() end
C['performance-mode']=function(a)
    migrate();local hw=require('rice.hardware');local action=a[1] or 'status';local mode=hw.power_mode()
    if action=='toggle' then hw.power_set(({normal='performance',performance='battery',battery='normal'})[mode])
    elseif action=='set' then hw.power_set(a[2]) elseif action=='cache' then assert(({normal=true,performance=true,battery=true})[a[2]],'Invalid power mode');S.state_set('power-mode',a[2]);S.refresh('battery')
    elseif action=='status' then S.emit{text=({normal='ツ',performance='(ᗒᗣᗕ)՞',battery='(˶ᵔ ᵕ ᵔ˶)'})[mode]..' '..mode,tooltip='Click to cycle the CPU power mode',class=J.array({'mode-'..mode})}
    else error('Unknown power-mode action') end
end
C['stay-awake']=function(a) bar('stay_awake',a[1] or 'status') end
C['waybar-spotify']=function(a) bar('spotify',a[1] or 'status') end
C['waybar-wifi']=function(a)
    local N,D=require('rice.network'),require('rice.desktop');local action=a[1] or 'status'
    if action=='status' then emit(N.wifi_bar()) elseif action=='panel' then if not D.page('wifi') then N.wifi_menu() end
    elseif action=='menu' then N.wifi_menu() else error('Unknown Wi-Fi action') end
end
C['waybar-bluetooth']=function(a)
    local N,D=require('rice.network'),require('rice.desktop');local action=a[1] or 'status'
    if action=='status' then emit(N.bt_bar()) elseif action=='panel' then if not D.page('bluetooth') then N.bt_menu() end
    elseif action=='menu' then N.bt_menu() else error('Unknown Bluetooth action') end
end
C['qs-toggle']=function(a) assert(a[1] and a[2],'Usage: qs-toggle.lua SURFACE TARGET');assert(require('rice.desktop').toggle(a[1],a[2]),'Quickshell unavailable') end
C['quickshell-start']=function() require('rice.desktop').start_desktop() end
C['app-launcher']=function() if not require('rice.desktop').toggle('launcher','launcher') then P.exec({'rofi','-show','drun','-config',Paths.rofi..'/config.rasi'}) end end
C['launch-desktop']=function(a)
    local id=assert(a[1],'Desktop entry ID required');assert(id~='' and id:sub(1,1)~='-' and not id:find('[/%z\n]'),'Invalid desktop entry ID')
    if S.which('systemd-run') and select(2,S.run({'systemctl','--user','show-environment'}))==0 then
        P.exec({'systemd-run','--user','--scope','--collect','--quiet','--unit=app-verum-'..P.pid(),'gtk-launch',id})
    end
    P.exec({'gtk-launch',id})
end
C['calendar-popup']=function() C['qs-toggle']({'calendar','calendar'}) end
C['hidden-workspace-open']=function() require('rice.desktop').hidden(true) end
C['hidden-workspace-close']=function() require('rice.desktop').hidden(false) end
C['goto-workspace']=function(a) require('rice.hypr').goto_workspace(assert(a[1],'Workspace required')) end
C['dpms']=function(a) require('rice.hypr').dpms(a[1]) end
C['lid-close']=function() require('rice.desktop').lid_close() end
C['display-restore']=function() require('rice.desktop').restore() end
C['idle']=function() P.exec({'hypridle','--lock',os.getenv('HYPR_IDLE_LOCK') or '5m','--off',os.getenv('HYPR_IDLE_OFF') or '10m'}) end
C['screenshot']=function(a) if a[2]=='--delay' then P.sleep(.25) end;require('rice.session').screenshot(a[1] or 'full') end
C['splash']=function(a)
    local session=require('rice.session')
    if a[1]=='dismiss' then session.splash_dismiss() else session.splash() end
end
C['splash-ready']=function() return require('rice.session').splash_ready() and 0 or 1 end
C['session-start']=function(a)
    local startup=require('rice.startup')
    if a[1]=='component' then return startup.component(a[2],a[3]) end
    return startup.run(a[1] or 'start')
end
C['waybar-start']=function() require('rice.session').waybar() end
C['power-menu']=function(a) local action=a[1] or 'status';if action=='status' then S.emit{text=J.utf8(0xf011),tooltip='Control Centre'} elseif action=='menu' then require('rice.session').power_menu() else require('rice.session').power(action) end end
C['mogger-shutdown']=function() require('rice.session').power('shutdown') end
C['wallpaper']=function(a)
    migrate();local W=require('rice.wallpaper');local action=a[1] or 'get'
    if action=='get' then print(W.current()) elseif action=='list' then for _,file in ipairs(W.list()) do print(file) end
    elseif action=='init' then W.init() elseif action=='set' or action=='set-lock' then W.set(a[2],action=='set-lock') else error('Unknown wallpaper action') end
end
C['wallpaper-center']=function(a) require('rice.wallpaper').pick(a[1]=='lock') end
C['wallpaper-selector']=function() require('rice.wallpaper').pick(false) end
C['lockscreen-wallpaper-selector']=function() require('rice.wallpaper').pick(true) end
C['profile-menu']=function() require('rice.profile').menu() end
C['profile-stats']=function() for _,r in ipairs(require('rice.profile').stats()) do print(string.format('%s %d %s %s',r.key,r.pct,r.label,r.unit)) end end
C['profile-todos']=function(a) local action=a[1] or 'list';local rows=require('rice.profile').todos(action,a[2]);if action=='list' then for _,row in ipairs(rows) do print(row) end end end
C['profile-timer']=function(a) print(require('rice.profile').timer(a[1] or 'status')) end
C['eww-cal']=function(a) require('rice.profile').calendar_action(a[1] or 'reset') end
C['eww/cal-data']=function(a) S.emit(require('rice.profile').calendar(a[1])) end
C['eww/vol-data']=function() local hw=require('rice.hardware');S.emit{volume=hw.volume(),muted=hw.muted()} end
C['eww/vol-action']=function(a)
    local hw=require('rice.hardware');hw.audio(a[1],a[2]);S.run({'eww','--config',Paths.eww,'update','vol_state='..J.encode{volume=hw.volume(),muted=hw.muted()}})
end
C['eww/power-action']=function(a) S.run({'eww','--config',Paths.eww,'close','power'});require('rice.session').power(a[1]) end
C['process-tray']=function(a)
    local T=require('rice.processes');local action=a[1] or 'list'
    if action=='list' then S.emit(T.list()) elseif action=='details' then S.emit(T.details(a[2],a[3])) else print(T.signal(action,a[2],a[3])) end
end
C['keybinds-dump']=function(a) local K=require('rice.keybinds');S.emit(K.sections(K.read(a[1] or (S.exists(Paths.root..'/hyprland.lua') and Paths.root..'/hyprland.lua' or Paths.root..'/hyprland.conf')))) end
C['privacy-control']=function(a)
    local ok,value=pcall(require('rice.privacy').action,a[1] or 'status');S.emit(ok and value or {error=tostring(value)});return ok and 0 or 1
end
C['voice-agent']=function(a) emit(require('rice.voice').action(a[1] or 'status',a[2])) end
C['voice/stream']=function(a) require('rice.voice').action('_record',a[1]) end
C['voice/install']=function() require('rice.voice_install').install() end
C['voice-appearance']=function()
    local H=require('rice.hypr');local function enabled(option) local ok,data=pcall(H.query,'getoption '..option);return ok and (data.bool==true or tonumber(data.int) and tonumber(data.int)~=0) or false end
    S.emit{blur=enabled('decoration:blur:enabled'),motion=enabled('animations:enabled')}
end
C['hotspot-forwarding']=function() require('rice.forwarding').run() end
C['install-hotspot-forwarding']=function() require('rice.admin').install_forwarding() end
C['fix-nvidia-suspend']=function() require('rice.admin').nvidia() end
C['hyprland-lua-update']=function(a) require('rice.admin').hypr_update(a) end
C['theme-install']=function(a) require('rice.theme').action(a[1] or 'install') end
C['anydesk-launch']=function(a)
    local args={'/usr/bin/anydesk'};for _,v in ipairs(a) do args[#args+1]=v end
    P.exec(args,{env={QT_QPA_PLATFORMTHEME=false,QT_STYLE_OVERRIDE=false,GTK_THEME='Adwaita:dark',GTK_APPLICATION_PREFER_DARK_THEME='1'}})
end
C['wxgtk-glass-launch']=function(a) assert(a[1],'A program is required');P.exec(a,{env={GTK_THEME='Adwaita:dark',GTK_APPLICATION_PREFER_DARK_THEME='1',HYPR_WXGTK_GLASS=false}}) end
C['spotify-center']=function() require('rice.media').menu() end
C['lockscreen-spotify']=function(a) require('rice.lockscreen_media').action(a[1] or 'image') end
function M.run(name,args)
    local handler=assert(C[name],'Unknown rice command: '..name)
    local ok,result=xpcall(function() return handler(args) end,function(e) return tostring(e) end)
    if not ok then io.stderr:write(name,': ',result,'\n');return 1 end
    return type(result)=='number' and result or 0
end
return M
