#!/usr/bin/env luajit
local root=(arg[0]:match('^(.*)/tests/[^/]+$') or '.')
package.path=root..'/lib/lua/?.lua;'..package.path
local S,P,J=require('rice.system'),require('rice.posix'),require('rice.json')
root=S.checked({'realpath',root});local Paths=require('rice.paths');Paths.init(root)
local temporary=S.checked({'mktemp','-d'});local passed,failed=0,0
local function equal(actual,expected) assert(J.encode(actual)==J.encode(expected),'expected '..J.encode(expected)..', got '..J.encode(actual)) end
local function reject(fn,pattern) local ok,err=pcall(fn);assert(not ok,'expected rejection');if pattern then assert(tostring(err):find(pattern,1,true),tostring(err)) end end
local function test(name,fn) local ok,err=xpcall(fn,debug.traceback);if ok then passed=passed+1;print('ok '..name) else failed=failed+1;io.stderr:write('FAIL ',name,'\n',err,'\n') end end
local function patch(target,values,fn)
    local old={};for k,v in pairs(values) do old[k]=target[k];target[k]=v end
    local ok,err=xpcall(fn,debug.traceback);for k in pairs(values) do target[k]=old[k] end;if not ok then error(err,0) end
end
local Memory=require('rice.memory');local Hotspot=require('rice.hotspot');local Installer=require('rice.installer')
test('JSON Unicode, empty arrays, and strict numbers',function()
    equal(J.decode('{"x":"\\ud83d\\ude00","a":[]}'),{x='😀',a=J.array()})
    for _,bad in ipairs({'01','+2','1.','1e','[1,]','{"x":1,}','true garbage','"\\ud800"'}) do reject(function() J.decode(bad) end) end
    equal(J.decode(J.encode({text='one\n"two\\three',number=-3.25})),{text='one\n"two\\three',number=-3.25})
end)
test('native process pipes do not deadlock or evaluate arguments',function()
    local bytes=string.rep('a\0b\n',100000);local out,rc=P.run({'cat'},{input=bytes,timeout=5});equal(out,bytes);equal(rc,0)
    out,rc=P.run({'printf','%s','$(false); `false` "quoted"'},{timeout=2});equal(out,'$(false); `false` "quoted"');equal(rc,0)
    local _,timed=P.run({'sleep','2'},{timeout=.1});equal(timed,124)
    equal(select(2,P.run({'/nonexistent-verum-test'})),127)
end)
test('file locks release explicitly and enforce exclusion',function()
    local a=assert(P.lock(temporary..'/lock'));assert(not P.lock(temporary..'/lock'));P.unlock(a);local b=assert(P.lock(temporary..'/lock',true));P.unlock(b)
end)
test('file-fed clipboard-style children do not hold caller output pipes',function()
    local input,output=temporary..'/clipboard-input',temporary..'/clipboard-output'
    local bytes='PNG-like\0binary\n';assert(S.write(input,bytes))
    local consumer=string.format([[package.path=%q..'/lib/lua/?.lua;'..package.path
local P=require('rice.posix');local f=assert(io.open(%q,'wb'));f:write(io.read('*a'));f:close()
if P.C.fork()==0 then P.sleep(1);P.C._exit(0) end]],root,output)
    local launcher=string.format([[package.path=%q..'/lib/lua/?.lua;'..package.path
local P=require('rice.posix');local _,code=P.run({'luajit','-e',%q},{inherit=true,quiet=true,stdin_file=%q});os.exit(code)]],root,consumer,input)
    local _,code=P.run({'luajit','-e',launcher},{timeout=.5});equal(code,0);equal(S.read(output),bytes)
    equal(select(2,P.run({'cat'},{inherit=true,quiet=true,stdin_file=temporary..'/missing'})),126)
end)
test('reclaim warm floors, cooldown budgets and swap reserve',function()
    local m=Memory.mib
    for _,r in ipairs({{160,0,1024,16},{100,0,1024,4},{96,0,1024,0},{160,60,1024,4},{160,64,1024,0},{160,0,500,0}}) do equal(Memory.amount(r[1]*m,r[2]*m,r[3]*m,96*m,64*m),r[4]*m) end
end)
test('reclaim refuses disk swap and missing swap',function()
    local proc=temporary..'/proc';S.mkdir(proc)
    patch(Memory,{proc=proc},function()
        for _,text in ipairs({'Filename Type Size Used Priority\n','Filename Type Size Used Priority\n/dev/zram0 partition 100 0 100\n/swapfile file 100 0 -2\n'}) do S.write(proc..'/swaps',text);assert(not Memory.only_zram()) end
        S.write(proc..'/swaps','Filename Type Size Used Priority\n/dev/zram0 partition 100 0 100\n');assert(Memory.only_zram())
    end)
end)
test('Spotify requires continuous quiet observations and stays responsive when visible',function()
    local state={};local ready
    for now=0,360,60 do state,ready=Memory.idle_state(state,now,100,true,100) end;assert(ready)
    local _,busy=Memory.idle_state(state,420,3000,true,100);assert(not busy)
    local _,gap=Memory.idle_state(state,500,100,true,100);assert(not gap)
    local _,visible=Memory.idle_state(state,420,100,false,100);assert(not visible)
    assert(Memory.visible({workspace={id=4}},{{activeWorkspace={id=1}},{activeWorkspace={id=4}}}))
    assert(Memory.visible({pinned=true,workspace={id=9}},{{activeWorkspace={id=1}}}))
    assert(not Memory.visible({hidden=true,pinned=true},{{activeWorkspace={id=1}}}))
end)
test('Quickshell refuses inherited application children',function()
    local proc=temporary..'/memoryproc';local cg=temporary..'/cgroup';local pid='12345';S.mkdir(proc..'/'..pid)
    S.write(proc..'/'..pid..'/cmdline','qs\0-p\0'..root..'/apps/quickshell/desktop\0-n\0')
    patch(Memory,{proc=proc,group=function() return cg..'/verum-quickshell.service',{pid,'99999'} end},function()
        patch(S,{owner=function() return P.uid() end},function() reject(function() Memory.quickshell(pid,root) end,'another process') end)
    end)
end)
local uuid='11111111-1111-4111-8111-111111111111'
test('hotspot renamed profile retains saved UUID and credentials on restart',function()
    local profile=temporary..'/hotspot-uuid';local calls={}
    patch(Hotspot,{profile_file=function() return profile end,connections=function() return {{uuid=uuid,kind='802-11-wireless',name='Renamed'}} end,
        setting=function(_,key) return ({['802-11-wireless.mode']='ap',['ipv4.method']='shared',['connection.interface-name']='wlan0'})[key] end,
        active=function() return {} end,adapter=function() return 'wlan0',true end,nm=function(args) calls[#calls+1]=args;return '' end},function()
        patch(S,{which=function() return '/usr/bin/dnsmasq' end},function()
            Hotspot.remember(uuid);equal(Hotspot.saved(),uuid);Hotspot.start();equal(calls,{{'radio','wifi','on'},{'connection','up','uuid',uuid,'ifname','wlan0'}})
        end)
    end)
end)
test('hotspot invalid profiles and unactivated APs are rejected',function()
    assert(not Hotspot.valid_uuid('--all'));reject(function() Hotspot.require_ap('--all') end)
    patch(Hotspot,{connections=function() return {{uuid=uuid,kind='802-11-wireless'}} end,setting=function(_,key) return key=='802-11-wireless.mode' and 'ap' or 'activating' end},function() equal(Hotspot.active(),{}) end)
end)
test('QR special characters and real encoder use dummy credentials',function()
    local ssid,password='Dummy; Wi-Fi','dummy:password;123'
    assert(Hotspot.qr_payload('A;B:C,D"E\\F','p;:x,\\"',true):find('S:A\\;B\\:C\\,D\\"E\\\\F;',1,true))
    if S.which('qrencode') and S.which('zbarimg') then
        patch(Hotspot,{setting=function(_,key) return ({['802-11-wireless.mode']='ap',['802-11-wireless-security.psk']=password,['802-11-wireless.ssid']=ssid,['802-11-wireless.hidden']='no'})[key] end},function()
            local result=Hotspot.credentials(uuid);local bytes,rc=P.run({'base64','-d'},{input=result.qr:match('base64,(.*)')});equal(rc,0);S.write(temporary..'/qr.png',bytes)
            equal(S.checked({'zbarimg','--quiet','--raw',temporary..'/qr.png'}),Hotspot.qr_payload(ssid,password,false))
        end)
    end
end)
test('MAC change rolls back on driver failure and preserves original',function()
    local Privacy=require('rice.privacy');local saved,writes={},{}
    local c={device='wlan0',uuid=uuid,prop='mac',setting='permanent',mac='00:11:22:33:44:55'}
    patch(Paths,{state=temporary..'/private'},function()
        patch(Privacy,{active=function() return c end,load=function() return saved end,save=function(value) saved=value end,write=function(_,setting) writes[#writes+1]=setting end},function()
            reject(function() Privacy.mac(true) end,'restored');equal(writes,{'random','permanent'});equal(saved[uuid].setting,'permanent')
        end)
    end)
end)
test('MAC restore forgets backup only after verification',function()
    local Privacy=require('rice.privacy');local saved={[uuid]={setting='permanent'}};local setting='random'
    patch(Paths,{state=temporary..'/private2'},function()
        patch(Privacy,{active=function() return {device='wlan0',uuid=uuid,setting=setting,mac='00:11:22:33:44:55'} end,load=function() return saved end,save=function(v) saved=v end,write=function(_,v) setting=v end},function()
            local result=Privacy.mac(false);assert(not result.randomized);assert(not saved[uuid])
        end)
    end)
end)
test('todos and stopwatch retain existing data directory and serialize changes',function()
    patch(Paths,{data=temporary..'/data',run=temporary..'/run'},function()
        local Profile=require('rice.profile');Profile.todos('add','Retained & <task>');equal(Profile.todos('list'),{'[ ] Retained & <task>'})
        Profile.todos('toggle',0);equal(Profile.todos('list'),{'[x] Retained & <task>'});Profile.todos('remove',-1);equal(#Profile.todos('list'),1)
        equal(Profile.timer('reset'),'00:00:00 Start');assert(Profile.timer('toggle'):find('Pause'));assert(Profile.timer('toggle'):find('Start'))
    end)
end)
test('calendar produces complete weeks and leap February',function()
    local Profile=require('rice.profile');local now=os.date('*t');local offset=(2028-now.year)*12+2-now.month;local month=Profile.calendar(offset);equal(month.label,'February 2028')
    local count=0;for _,week in ipairs(month.weeks) do equal(#week,7);for _,cell in ipairs(week) do if cell.d~='' then count=count+1 end end end;equal(count,29)
end)
test('process controls reject PID reuse and protect desktop infrastructure',function()
    local Processes=require('rice.processes');reject(function() Processes.identity(P.pid(),'invalid') end,'Process changed')
    for _,name in ipairs({'Hyprland','waybar','quickshell','pipewire-pulse','systemd','uwsm-app'}) do assert(Processes.protected(name)) end
    assert(not Processes.protected('test-application'))
end)
test('voice RMS and stable transcription do not invent suffixes',function()
    local V=require('rice.voice');equal(V.rms(string.rep('\0\0',20)),0);equal(V.rms(string.char(0,128)),32768)
    equal(V.stable('one two revised','one two other'),'one two');equal(V.stable('你好 there','你好 there friend'),'你好 there')
end)
test('Lua keybind recorder resolves current bindings without running commands',function()
    local K=require('rice.keybinds');local binds=K.read(root..'/hyprland.lua');assert(#binds>50);local sections=K.sections(binds);equal(sections[1].title,'Apps')
    equal(K.chord('SUPER CTRL','return'),J.array({'Super','Ctrl','Enter'}));local group,action=K.classify('exec','/rice/scripts/voice-agent.lua key-up');equal(group,'Media & Brightness');equal(action,'Dictation: release')
    local rows=K.sections({{group='Apps',action='Open',chord=J.array({'Super','R'})},{group='Apps',action='Open',chord=J.array({'Super','R'})}});equal(#rows[1].items[1].keys,1)
end)
test('installer preserves assignments and rejects executable manifest data',function()
    equal(Installer.merge_settings('return {\n voice_key = "F12",\n custom = true,\n}\n','return {\n voice_key = "F8",\n new_flag = true,\n}\n'),'return {\n voice_key = "F12",\n new_flag = true,\n}\n')
    assert(Installer.literal('"x"; os.execute("touch /tmp/unsafe")')==nil)
    local file=temporary..'/manifest.json';S.write(file,J.encode{version=1,profile={},packages=J.array({'--evil'}),services=J.array()});reject(function() Installer.read_manifest(file) end,'Invalid manifest entry')
    S.write(file,J.encode{version=1,profile={NO_AUR='9'},packages=J.array(),services=J.array()});reject(function() Installer.read_manifest(file) end,'Invalid boolean')
end)
test('installer skip flags, packages and backup collisions',function()
    local o=Installer.parse({'--config','--no-aur','--no-services'});assert(not o.packages and o.config);equal(o.profile.DO_SERVICES,'0')
    local repo,aur=Installer.packages(o.profile);equal(#aur,0);assert(table.concat(repo,' '):find('luajit',1,true));assert(not table.concat(repo,' '):find('python',1,true))
    local file=temporary..'/existing';S.write(file,'original');S.write(file..'.bak.same','earlier');local backup=Installer.backup(file,'same');equal(backup,file..'.bak.same.1');equal(S.read(backup),'original');equal(S.read(file..'.bak.same'),'earlier')
end)
test('theme INI edits preserve unrelated settings and avoid duplicates',function()
    local file=temporary..'/theme.ini';S.write(file,'[Other]\nkeep=yes\n[Settings]\ntheme=old\n')
    require('rice.theme').ini(file,'Settings','theme','new');equal(S.read(file),'[Other]\nkeep=yes\n[Settings]\ntheme=new\n')
end)
test('touchpads follow udev across machines and skip companion mice',function()
    local detect=assert(loadfile(root..'/config/touchpads.lua'))()
    local files={}
    local function read(path) return files[path] end
    local devices='/proc/bus/input/devices'
    equal(detect(read),{})
    files[devices]='N: Name="Wireless Touchpad"\nH: Handlers=mouse0 event3\n\n'
    files['/sys/class/input/event3/dev']='13:67\n'
    files['/run/udev/data/c13:67']='E:ID_INPUT_MOUSE=1\n'
    equal(detect(read),{})
    for _,id in ipairs({19,27}) do
        files[devices]=files[devices]..'N: Name="Precision Pad, USB"\nH: Handlers=event'..id..' mouse1\n\n'
        files['/sys/class/input/event'..id..'/dev']='13:'..(64+id)..'\n'
        files['/run/udev/data/c13:'..(64+id)]='E:ID_INPUT_TOUCHPAD=1\n'
    end
    equal(detect(read),{'precision-pad--usb','precision-pad--usb-1'})
    files[devices]='N: Name="Generic Trackpad"\nH: Handlers=event8\n\nN: Name="USB Mouse"\nH: Handlers=event9'
    equal(detect(read),{'generic-trackpad'})
end)
test('every runtime entrypoint resolves a registered Lua handler',function()
    local C=require('rice.commands').handlers
    for name in pairs(C) do local file=root..'/scripts/'..name..'.lua';if not S.exists(file) then file=root..'/apps/waybar/scripts/'..name..'.lua' end;assert(loadfile(file),file) end
end)
assert(loadfile(root.."/tests/integration.lua"))()(test,equal,temporary)
assert(loadfile(root.."/tests/startup.lua"))()(test,equal,temporary)
assert(loadfile(root.."/tests/voice.lua"))()(test,equal,temporary)
assert(loadfile(root.."/tests/deployment.lua"))()(test,equal,temporary)
S.run({'rm','-rf','--',temporary});print(string.format('%d tests passed; %d failed',passed,failed));os.exit(failed==0 and 0 or 1)
