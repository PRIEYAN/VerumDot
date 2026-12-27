local S,P,J,Paths=require('rice.system'),require('rice.posix'),require('rice.json'),require('rice.paths')
return function(test,equal,temporary)
    test('voice hold threshold, early release, cancellation and toggle mode',function()
        local dir=temporary..'/voice-test';S.mkdir(dir..'/run');S.mkdir(dir..'/state/verumdot');S.write(dir..'/state/verumdot/voice.json','{"mode":"hold"}')
        local file=dir..'/worker.lua'
        S.write(file,'package.path='..string.format('%q',Paths.root..'/lib/lua/?.lua;')..'..package.path\n'..'local S=require("rice.system");require("rice.paths").init('..string.format('%q',Paths.root)..')\n'..[[
local V=require('rice.voice');local dir=arg[2]
V.enable=function() end
V.active=function(unit) return unit=='verumdot-voice' or S.exists(dir..'/starts') end
V.escape=function() end
V.unit=function(unit,...)
 local f=assert(io.open(dir..'/starts','a'));f:write(unit,'\n');f:close()
end
require('rice.hardware').muted=function() return false end
require('rice.hypr').query=function() return {address='0x123'} end
local run=S.run
S.run=function(args,...)
 if args[1]=='systemctl' then return '',0 end
 return run(args,...)
end
V.action(arg[1],arg[3])
]])
        local env={XDG_RUNTIME_DIR=dir..'/run',XDG_STATE_HOME=dir..'/state'}
        local function action(name,value)
            local args={'luajit',file,name,dir};if value then args[#args+1]=value end
            local out,rc,err=P.run(args,{env=env,timeout=3});assert(rc==0,out..err)
        end
        local function press() return P.spawn({'luajit',file,'key-down',dir},{env=env,inherit=true}) end
        local function join(child) equal(P.status(child.pid,true),0) end
        local p=press();P.sleep(.2);action('key-up');join(p);assert(not S.exists(dir..'/starts'))
        equal(J.decode(S.read(dir..'/run/verumdot-voice/state.json')).holdReleased,true)
        local started=P.now();p=press();join(p);assert(P.now()-started>=.3 and P.now()-started<.65);equal(#S.lines(S.read(dir..'/starts')),1)
        equal(J.decode(S.read(dir..'/run/verumdot-voice/state.json')).holdReleased,false);action('key-up');os.remove(dir..'/starts')
        local first=press();P.sleep(.2);action('key-up');local second=press();P.sleep(.2);action('key-up');join(first);join(second);assert(not S.exists(dir..'/starts'))
        p=press();P.sleep(.2);action('cancel');join(p);assert(not S.exists(dir..'/starts'))
        action('mode','toggle');local before=P.now();action('key-down');assert(P.now()-before<.6);equal(#S.lines(S.read(dir..'/starts')),1)
        action('key-up');assert(not S.exists(dir..'/run/verumdot-voice/stop-request'))
        action('key-down');assert(S.exists(dir..'/run/verumdot-voice/stop-request'))
    end)
end
