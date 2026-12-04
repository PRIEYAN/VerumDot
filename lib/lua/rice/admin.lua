local S,P,Paths,H=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.hypr')
local M={}
function M.install_forwarding()
    assert(P.uid()==0,'Run this installer with sudo.')
    local hook='/etc/NetworkManager/dispatcher.d/90-verum-hotspot-forwarding';local dropin='/etc/systemd/system/docker.service.d/90-verum-hotspot.conf'
    local backup='/var/lib/verumdot-hotspot/backup-'..os.date('%Y%m%d-%H%M%S')
    local bundle={'#!/usr/bin/luajit\n-- Generated from the rice Lua modules; installed root-owned.\n'}
    for _,name in ipairs({'posix','system','forwarding'}) do local text=assert(S.read(Paths.root..'/lib/lua/rice/'..name..'.lua'));assert(loadstring(text))
        bundle[#bundle+1]='package.preload["rice.'..name..'"] = function()\n'..text..'\nend\n'
    end
    bundle[#bundle+1]='local ok,err=pcall(require("rice.forwarding").run)\nif not ok then io.stderr:write(tostring(err),"\\n");os.exit(1) end\n'
    assert(loadstring(table.concat(bundle):gsub('^#![^\n]*\n','')))
    for _,file in ipairs({hook,dropin}) do if S.exists(file) then S.mkdir(backup);S.checked({'cp','-a','--',file,backup..'/'..S.basename(file)}) end end
    S.checked({'install','-d','-m','755',S.dirname(hook),S.dirname(dropin)})
    S.atomic(hook,table.concat(bundle));S.checked({'chown','root:root',hook});S.checked({'chmod','755',hook})
    S.atomic(dropin,'[Service]\nExecStartPost=-'..hook..'\n');S.checked({'chown','root:root',dropin});S.checked({'chmod','644',dropin})
    S.checked({'systemctl','daemon-reload'});require('rice.forwarding').run()
    print('Installed hotspot forwarding rules; Docker and NetworkManager remain running.');print(S.checked({'iptables','-w','5','-nvL','VERUM-HOTSPOT'}))
end
function M.nvidia()
    print('NVIDIA power-management services\n')
    for _,service in ipairs({'nvidia-suspend.service','nvidia-hibernate.service','nvidia-resume.service'}) do local out=S.run({'systemctl','is-enabled',service});print(string.format('  %-28s %s',service,out~='' and out or 'not installed')) end
    print('\nKernel module parameters\n');for _,name in ipairs({'PreserveVideoMemoryAllocations','TemporaryFilePath'}) do print(string.format('  %-32s %s',name,S.trim(S.read('/sys/module/nvidia/parameters/'..name) or '(unset)'))) end
    print('\nPreserveVideoMemoryAllocations=1 lets the card restore VRAM across suspend. If it is 0, add it to the nvidia modprobe options and rebuild the initramfs.')
end
function M.hypr_update(args)
    local mode,upgrade='migrate',true
    for _,a in ipairs(args) do if a=='--check' then mode='check';upgrade=false elseif a=='--no-upgrade' then upgrade=false elseif a=='--rollback' then mode='rollback'
        elseif a=='--help' or a=='-h' then print('hyprland-lua-update.lua [--no-upgrade|--check|--rollback]');return else error('Unknown option: '..a) end end
    local entry=Paths.root..'/hyprland.lua';local legacy=Paths.root..'/legacy';local files={'hyprland.conf','hypr.conf','workspaces.conf'}
    local function move(from,to) assert(not S.exists(to),'Refusing to overwrite '..to);assert(os.rename(from,to)) end
    local running=pcall(H.query,'version')
    local function restart()
        S.run({'pkill','-SIGUSR2','-x','waybar'})
        if select(2,S.run({'pgrep','-x','hypridle'}))==0 then S.run({'pkill','-x','hypridle'});P.sleep(.3);P.detach({'hypridle'}) end
    end
    if mode=='rollback' then
        for _,name in ipairs(files) do if S.exists(legacy..'/'..name) then move(legacy..'/'..name,Paths.root..'/'..name) end end
        assert(S.exists(Paths.root..'/hyprland.conf'),'No hyprland.conf to roll back to');if S.exists(entry) then move(entry,entry..'.disabled') end
        if running then H.request('reload full-reset');restart() end;print('Restored the legacy configuration.');return
    end
    if not S.exists(entry) and S.exists(entry..'.disabled') then assert(mode~='check','hyprland.lua is disabled');move(entry..'.disabled',entry) end
    assert(S.exists(entry),'hyprland.lua is missing')
    if upgrade then local command={'sudo','pacman','-Syu','--needed','hyprland','hyprlock','hypridle','awww','hyprcursor','hyprutils','hyprlang','aquamarine','xdg-desktop-portal-hyprland','hyprpolkitagent','lua','luajit'}
        assert(select(2,P.run(command,{inherit=true}))==0,'Package upgrade failed') end
    local output,rc,err=P.run({'Hyprland','--verify-config','-c',entry},{timeout=60});assert(rc==0 and (output..err):match('config ok'),output..err)
    assert(#require('rice.keybinds').read(entry)>0,'No keybinds were recorded');print('Hyprland configuration and keybind reader passed.')
    if mode=='check' then return end
    if running then H.request(H.lua_engine() and 'reload' or 'reload full-reset');P.sleep(.5);H.engine=nil
        if not H.lua_engine() then print('Log out and back in to use the upgraded Lua engine. Legacy files remain available.');return end end
    S.mkdir(legacy);for _,name in ipairs(files) do if S.exists(Paths.root..'/'..name) then move(Paths.root..'/'..name,legacy..'/'..name) end end
    if running then restart() end;print('Hyprland now reads '..entry)
end
return M
