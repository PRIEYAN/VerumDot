local S,P,J,Paths=require('rice.system'),require('rice.posix'),require('rice.json'),require('rice.paths')
return function(test,equal,temporary)
    test('forwarding allows only the shared AP subnet and established replies',function()
        local forwarding=require('rice.forwarding');local run,uid,lock=S.run,P.uid,P.lock;local calls={}
        local ok,err=pcall(function()
            P.uid=function() return 0 end;P.lock=function() return true end
            S.run=function(args)
                if args[1]=='iptables' then calls[#calls+1]=table.concat(args,' ');if args[4]=='-L' and args[5]=='VERUM-HOTSPOT' then return '',1 end;return '',0 end
                if args[1]=='ip' then return args[4]=='get' and '1.1.1.1 via 192.0.2.1 dev eno1' or '10.42.0.0/24 proto kernel scope link src 10.42.0.1',0 end
                if args[1]=='nmcli' and args[2]=='-t' then return '11111111-1111-4111-8111-111111111111:802-11-wireless:wlan0\n22222222-2222-4222-8222-222222222222:802-3-ethernet:eno1',0 end
                if args[3]=='802-11-wireless.mode' then return 'ap',0 end;if args[3]=='ipv4.method' then return 'shared',0 end
                error('Unexpected forwarding command')
            end
            forwarding.run()
            local all=table.concat(calls,'\n');assert(all:find('-i wlan0 -o eno1 -s 10.42.0.0/24 -m conntrack --ctstate NEW,ESTABLISHED,RELATED -j ACCEPT',1,true))
            assert(all:find('-i eno1 -o wlan0 -d 10.42.0.0/24 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT',1,true));assert(not all:find('-P FORWARD',1,true))
        end)
        S.run,P.uid,P.lock=run,uid,lock;assert(ok,err)
    end)
    test('native watcher child is cleaned up when its parent exits',function()
        local file=temporary..'/watcher.lua';S.write(file,'package.path='..string.format('%q',Paths.root..'/lib/lua/?.lua;')..'..package.path\nlocal P=require("rice.posix")\nlocal child=P.spawn({"sleep","30"})\nlocal f=assert(io.open(arg[1],"w"));f:write(child.pid);f:close()\nP.sleep(30)\n')
        local child=P.spawn({'luajit',file,temporary..'/child.pid'},{inherit=true});local pid
        for _=1,50 do pid=tonumber(S.read(temporary..'/child.pid'));if pid then break end;P.sleep(.02) end;assert(pid)
        P.C.kill(child.pid,15);P.status(child.pid,true)
        local gone=false;for _=1,50 do local stat=S.read('/proc/'..pid..'/stat');if not stat or stat:match('%) Z ') then gone=true;break end;P.sleep(.02) end
        if not gone then P.C.kill(pid,9) end;assert(gone,'Watcher left its child running')
    end)
    test('real QML scheduler serializes coincident memory jobs',function()
        if not S.which('qs') then return end
        local dir=temporary..'/scheduler';S.mkdir(dir)
        local qml=assert(S.read(Paths.quickshell..'/desktop/shell.qml')):gsub('interval: 300000','interval: 100'):gsub('interval: 60000','interval: 20')
        qml=qml:gsub('command: %[%"luajit%", Quickshell.shellPath%("../../../scripts/quickshell%-memory.lua"%),%s*String%(Quickshell.processId%)%]', 'command: ["luajit", Quickshell.shellPath("mock.lua"), "reclaim"]')
        qml=qml:gsub('command: %[%"luajit%", Quickshell.shellPath%("../../../scripts/background%-memory.lua"%)%]', 'command: ["luajit", Quickshell.shellPath("mock.lua"), "background"]')
        assert(not qml:find('../../../scripts/',1,true),'Scheduler fixture did not replace production jobs')
        S.write(dir..'/shell.qml',qml)
        for _,name in ipairs({'Launcher','Spotify','ControlCenter','Keybinds','Calendar','Processes'}) do S.write(dir..'/'..name..'Panel.qml','import QtQml\nQtObject { property bool shown: false; property bool memoryBusy: false }\n') end
        S.write(dir..'/mock.lua','package.path='..string.format('%q',Paths.root..'/lib/lua/?.lua;')..'..package.path\nlocal P=require("rice.posix")\nlocal dir='..string.format('%q',dir)..'\nlocal lock=P.lock(dir.."/lock")\nif not lock then io.open(dir.."/overlap","w"):close();os.exit(1) end\nlocal f=assert(io.open(dir.."/events","a"));f:write(arg[1],"\\n");f:close();P.sleep(.06)\n')
        local out,rc,err=P.run({'qs','-p',dir,'-n','--no-color'},{timeout=2,env={QT_QPA_PLATFORM='offscreen'}})
        assert(rc==124,out..err);assert(not (out..err):find('Failed to load',1,true),out..err);assert(not S.exists(dir..'/overlap'),'Memory jobs overlapped')
        local events=assert(S.read(dir..'/events'),out..err);local _,a=events:gsub('reclaim','');local _,b=events:gsub('background','');assert(a>1 and b>1,events)
    end)
    test('desktop launcher places applications outside Quickshell cgroup',function()
        if select(2,S.run({'systemctl','--user','show-environment'}))~=0 or not S.which('gtk-launch') then return end
        local dir=temporary..'/launch';S.mkdir(dir..'/applications')
        local worker=dir..'/worker.lua';S.write(worker,'local f=assert(io.open("/proc/self/cgroup"));local data=f:read("*a");f:close();local out=assert(io.open(arg[1],"w"));out:write(data);out:close()\n')
        S.write(dir..'/applications/verum-scope-test.desktop','[Desktop Entry]\nType=Application\nName=Verum scope test\nExec=luajit '..worker..' '..dir..'/result\nTerminal=false\n')
        local out,rc,err=P.run({'luajit',Paths.scripts..'/launch-desktop.lua','verum-scope-test'},{timeout=5,env={XDG_DATA_HOME=dir}})
        assert(rc==0,out..err);local data
        for _=1,50 do data=S.read(dir..'/result');if data then break end;P.sleep(.02) end
        assert(data and data:find('/app-verum-',1,true) and not data:find('/verum-quickshell.service',1,true),data or 'App did not launch')
    end)
end
