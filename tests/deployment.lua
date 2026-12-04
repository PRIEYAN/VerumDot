local S,P,Paths=require('rice.system'),require('rice.posix'),require('rice.paths')
return function(test,equal,temporary)
    test('real temporary-home deployment preserves backups and machine settings',function()
        local I=require('rice.installer');local old={home=Paths.home,config=Paths.config,state=Paths.state}
        local ok,err=xpcall(function()
            Paths.home=temporary..'/deploy-home';Paths.config=Paths.home..'/.config';Paths.state=Paths.home..'/.local/state/hypr'
            local o=I.defaults();o.profile.WALLPAPER_DIR=Paths.home..'/Pictures/Wallpapers';o.target=Paths.config..'/hypr';o.stamp='deployment-test'
            S.mkdir(o.target);S.write(o.target..'/keep-original','original');S.mkdir(Paths.state);S.write(Paths.state..'/fan-mode','max\n')
            I.deploy(o)
            equal(S.read(o.target..'.bak.deployment-test/keep-original'),'original');equal(S.read(Paths.state..'/fan-mode'),'max\n')
            assert(S.exists(Paths.config..'/quickshell/desktop/LauncherPanel.qml'));assert(S.exists(o.target..'/assets/current-wallpaper'))
            equal(P.readlink(Paths.config..'/waybar/scripts'),o.target..'/apps/waybar/scripts')
            o.old_settings='return {\n voice_key = "F11",\n voice_mode = "toggle",\n monitor_scale = "1.25",\n}\n';I.personalise(o)
            local text=S.read(o.target..'/config/settings.lua');assert(text:find('voice_key = "F11"',1,true));assert(text:find('monitor_scale = "1.25"',1,true));assert(loadstring(text))
        end,debug.traceback)
        for key,value in pairs(old) do Paths[key]=value end;assert(ok,err)
    end)
end
