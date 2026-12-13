local S,P,J,Paths,H=require('rice.system'),require('rice.posix'),require('rice.json'),require('rice.paths'),require('rice.hypr')
local Startup=require('rice.startup')
return function(test,equal,temporary)
    local function patch(target,values,fn)
        local old={};for key,value in pairs(values) do old[key]=target[key];target[key]=value end
        local ok,err=xpcall(fn,debug.traceback)
        for key in pairs(values) do target[key]=old[key] end
        assert(ok,err)
    end
    test('splash readiness requires this startup generation and successful completion',function()
        local old=Paths.run;Paths.run=temporary..'/startup-state';S.mkdir(Paths.run)
        local ok,err=pcall(function()
            assert(not Startup.ready('new'))
            for _,phase in ipairs({'starting','failed','timeout'}) do
                S.atomic(Startup.state_path(),J.encode{token='new',phase=phase});assert(not Startup.ready('new'))
            end
            S.atomic(Startup.state_path(),J.encode{token='old',phase='ready'});assert(not Startup.ready('new'))
            S.atomic(Startup.state_path(),J.encode{token='new',phase='ready'});assert(Startup.ready('new'))
            S.atomic(Startup.state_path(),'partial JSON');assert(not Startup.ready('new'))
        end)
        Paths.run=old;assert(ok,err)
    end)
    test('startup layers must be fully mapped on every active output',function()
        local old=H.query
        local layer={namespace='waybar',w=1920,h=40,alpha=1}
        local layers={['eDP-1']={levels={['2']={layer}}}}
        H.query=function(name) return name=='layers' and layers or {{name='eDP-1'},{name='HDMI-A-1'}} end
        local ok,err=pcall(function()
            assert(not Startup.layers_ready('waybar'))
            layers['HDMI-A-1']={levels={['2']={layer}}};assert(Startup.layers_ready('waybar'))
            layer.alpha=.5;assert(not Startup.layers_ready('waybar'))
            layer.alpha=1;layer.h=0;assert(not Startup.layers_ready('waybar'))
        end)
        H.query=old;assert(ok,err)
    end)
    test('desktop restart matches exact process arguments only',function()
        assert(Startup.matches({script='battery-watch'},{'luajit',Paths.scripts..'/battery-watch.lua'}))
        assert(not Startup.matches({script='battery-watch'},{'sh','-c','luajit '..Paths.scripts..'/battery-watch.lua'}))
        assert(not Startup.matches({script='battery-watch'},{'luajit','/other/battery-watch.lua'}))
        assert(Startup.matches({shell='voice'},{'/usr/bin/qs','-p',Paths.quickshell..'/voice','-n'}))
        assert(not Startup.matches({shell='voice'},{'qs','-p',Paths.quickshell..'/desktop','-n'}))
        assert(not Startup.matches({binary='waybar'},{'waybar-unrelated'}))
        assert(Startup.matches(Startup.waybar_helpers(),{'luajit',Paths.waybar..'/scripts/hypr-tabs.lua','14'}))
        assert(not Startup.matches(Startup.waybar_helpers(),{'luajit',Paths.scripts..'/launch-desktop.lua','app'}))
        assert(not Startup.matches(Startup.waybar_helpers(),{'luajit','/other/waybar/scripts/hypr-tabs.lua'}))
    end)
    test('Quickshell readiness checks every panel without opening it',function()
        local missing;local seen={}
        patch(Startup,{command=function(args)
            local target,method=args[6],args[7];seen[target]=method
            if target==missing then return false,'' end
            return true,target=='desktop' and 'true' or 'false'
        end},function()
            local desktop={id='desktop',shell='desktop',ipc='desktop'}
            assert(Startup.probe(desktop))
            for _,target in ipairs(Startup.panels) do
                equal(seen[target],'isOpen');missing=target;assert(not Startup.probe(desktop))
            end
        end)
    end)
    test('an active but unready Quickshell service is replaced',function()
        local lock=assert(P.lock(temporary..'/desktop-start.lock'));local calls={}
        patch(S,{lock=function() return lock end,which=function() return '/usr/bin/qs' end,
            run=function(args) return args[3]=='show' and '0' or '',0 end,
            checked=function(args) calls[#calls+1]=args;return '' end},function()
            patch(P,{sleep=function() end,run=function(args,options)
                equal(args[7],'isReady');assert(options.timeout<=.3);return 'false',0,''
            end},function() require('rice.desktop').start_desktop() end)
        end)
        P.unlock(lock)
        equal(calls[1],{'systemctl','--user','stop','verum-quickshell.service'})
        equal(calls[2][1],'systemd-run')
    end)
    test('Escape is a no-op without a splash and kills a frozen splash only',function()
        local session=require('rice.session');local calls={}
        patch(Startup,{command=function(args,timeout)
            equal(args[6],'splash');equal(args[7],'dismiss');assert(timeout<=.2)
            calls[#calls+1]='ipc';return false,''
        end,stop=function(component) equal(component,{shell='splash'});calls[#calls+1]='stop' end},function()
            patch(S,{lock=function() return P.lock(temporary..'/splash-dismiss.lock') end},function() session.splash_dismiss() end)
            equal(#calls,0)
            patch(S,{lock=function() return nil end},function() session.splash_dismiss() end)
            equal(calls,{'ipc','stop'})
        end)
    end)
    test('final readiness catches a failed service and bounds stalled probes',function()
        local dir=temporary..'/verify';S.mkdir(dir)
        S.write(dir..'/session-start.lua',string.format([[package.path=%q..package.path
assert(arg[1]=='component' and arg[3]=='verify')
if arg[2]=='stalled' then require('rice.posix').sleep(30) end
os.exit(arg[2]=='failed' and 1 or 0)
]],Paths.root..'/lib/lua/?.lua;'))
        patch(Paths,{scripts=dir},function()
            local state={components={healthy='ready',failed='ready',stalled='ready',absent='skipped'}}
            local components={{id='healthy'},{id='failed'},{id='stalled'},{id='absent'}}
            local started=P.now();local changed={}
            assert(not Startup.verify(components,state,function(id) changed[id]=true end,started+.3))
            equal(state.components,{healthy='ready',failed='failed',stalled='timeout',absent='skipped'})
            assert(changed.failed and changed.stalled);assert(P.now()-started<1)
        end)
    end)
    test('startup waits for every worker and bounds a stalled worker',function()
        local function job(id,seconds,code)
            local child=P.spawn({'luajit','-e',string.format('package.path=%q..package.path;require("rice.posix").sleep(%s);os.exit(%d)',Paths.root..'/lib/lua/?.lua;',seconds,code or 0)},{inherit=true,quiet=true})
            return {id=id,pid=child.pid,status='starting'}
        end
        local jobs={job('fast',.02),job('slow',.2)};local started=P.now();local events={}
        assert(Startup.wait_jobs(jobs,started+2,function(j) events[#events+1]=j.id end))
        assert(P.now()-started>=.2);equal(events,{'fast','slow'})
        jobs={job('failed',.01,1),job('stalled',30)};started=P.now()
        assert(not Startup.wait_jobs(jobs,started+.2,function() end))
        equal(jobs[1].status,'failed');equal(jobs[2].status,'timeout');assert(P.now()-started<1)
        assert(not Startup.identity(jobs[2].pid),'Timed-out worker survived')
    end)
end
