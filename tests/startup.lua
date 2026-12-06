local S,P,J,Paths,H=require('rice.system'),require('rice.posix'),require('rice.json'),require('rice.paths'),require('rice.hypr')
local Startup=require('rice.startup')
return function(test,equal,temporary)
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
