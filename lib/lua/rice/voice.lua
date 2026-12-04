local S,P,Paths,H,J=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.hypr'),require('rice.json')
local M={port=17863}
local function paths()
    M.data=(os.getenv('XDG_DATA_HOME') or Paths.home..'/.local/share')..'/verumdot/voice'
    M.run=assert(os.getenv('XDG_RUNTIME_DIR'),'A desktop user session is required')..'/verumdot-voice'
    M.prefs=(os.getenv('XDG_STATE_HOME') or Paths.home..'/.local/state')..'/verumdot/voice.json'
    M.engine=M.data..'/bin/whisper-server-linux-x64-cpu';P.C.umask(63);S.mkdir(M.run)
end
local function decode(text,default) local ok,data=pcall(J.decode,text or '');return ok and type(data)=='table' and data or default end
function M.state(changes)
    local lock=assert(P.lock(M.run..'/state.lock',20));local data=decode(S.read(M.run..'/state.json'),{enabled=false,phase='off',error='',transcript='',model='Whisper Tiny · CPU'})
    for key,value in pairs(changes or {}) do data[key]=value end
    S.atomic(M.run..'/state.json',J.encode(data)..'\n');P.unlock(lock);return data
end
function M.fail(message) M.state{error=message};S.notify('Voice to text',message);error(message,0) end
function M.phase(name) M.state{phase=name,error='',notice=''} end
function M.active(unit) return select(2,S.run({'systemctl','--user','is-active','--quiet',unit..'.service'}))==0 end
function M.escape(enabled) pcall(H.request,'eval if verumdot_voice_escape then verumdot_voice_escape:set_enabled('..tostring(enabled)..') end') end
function M.unit(unit,...)
    local args={'systemd-run','--user','--quiet','--collect','--unit='..unit,'--property=TimeoutStopSec=5','--property=KillMode=control-group','--property=UMask=0077'}
    for _,key in ipairs({'WAYLAND_DISPLAY','HYPRLAND_INSTANCE_SIGNATURE','XDG_CURRENT_DESKTOP','VERUMDOT_VOICE_SOURCE'}) do if os.getenv(key) then args[#args+1]='--setenv='..key..'='..os.getenv(key) end end
    args[#args+1]=assert(S.which('luajit'));args[#args+1]=Paths.scripts..'/voice-agent.lua'
    for _,value in ipairs({...}) do args[#args+1]=value end
    S.checked(args)
end
local function fields(pid)
    if not pid or S.owner('/proc/'..pid)~=P.uid() then return end
    local text=S.read('/proc/'..pid..'/stat');return text and S.words(text:match('^.*%) (.*)$'))
end
function M.save_pid(name,pid) local f=assert(fields(pid));S.atomic(M.run..'/'..name..'.pid',pid..' '..f[20]..'\n') end
function M.load_pid(name)
    local pid,token=(S.read(M.run..'/'..name..'.pid') or ''):match('^(%d+)%s+(%d+)');local f=fields(pid)
    if f and f[20]==token and f[1]~='Z' then return tonumber(pid),f end
end
local function setting(key) return (S.read(Paths.root..'/config/settings.lua') or ''):match('%f[%w_]'..key..'%s*=%s*"([^"]*)"') end
function M.mode() local p=decode(S.read(M.prefs),{});local mode=p.mode;if mode~='hold' and mode~='toggle' then mode=setting('voice_mode') end;return mode=='toggle' and 'toggle' or 'hold' end
function M.init() return M.state{mode=M.mode(),key=setting('voice_key') or ''} end
local function stop(unit) S.run({'systemctl','--user','stop',unit..'.service'}) end
function M.enable()
    S.run({'gdbus','call','--session','--dest','org.a11y.Bus','--object-path','/org/a11y/bus','--method','org.freedesktop.DBus.Properties.Set','org.a11y.Status','IsEnabled','<true>'})
    if M.active('verumdot-voice') and M.load_pid('engine') then return end
    if not P.which(M.engine) or not S.exists(M.data..'/ggml-tiny.bin') then M.fail('Install the Tiny engine and model first (Install model in the popup).') end
    if S.run({'ss','-Hlt','sport = :17863'})~='' then M.fail('Voice port 17863 is already in use.') end
    M.state{enabled=true,phase='loading',error=''};M.unit('verumdot-voice','_engine')
    for _=1,100 do if M.load_pid('engine') and select(2,P.run({'curl','-fsS','--max-time','1','http://127.0.0.1:17863/health'},{timeout=2}))==0 then M.phase('ready');return end;P.sleep(.1) end
    stop('verumdot-voice');M.fail('Voice engine failed to start. See journalctl --user -u verumdot-voice.')
end
function M.start()
    if M.active('verumdot-dictation') then return end
    if not os.getenv('VERUMDOT_VOICE_SOURCE') and require('rice.hardware').muted(true) then M.fail('Microphone is muted. Unmute it in the side menu before dictating.') end
    M.state{holdReleased=false};M.enable();local target=H.query('activewindow').address or ''
    M.state{phase='starting',error='',transcript=''};if M.mode()=='toggle' then M.escape(true) end
    local ok=pcall(M.unit,'verumdot-dictation','_record',target);if not ok then M.escape(false);M.fail('Could not start microphone capture.') end
end
function M.stop()
    M.escape(false);if M.active('verumdot-dictation') then S.write(M.run..'/stop-request','');local pid=M.load_pid('recorder');if pid then P.C.kill(pid,2) end end
end
function M.rms(bytes)
    local sum,n=0,math.floor(#bytes/2)
    for i=1,n do local lo,hi=bytes:byte(i*2-1,i*2);local sample=lo+hi*256;if sample>=32768 then sample=sample-65536 end;sum=sum+sample*sample end
    return n>0 and math.sqrt(sum/n) or 0
end
function M.stable(previous,current)
    local a,b=S.words(previous),S.words(current);local out={};for i=1,math.min(#a,#b) do if a[i]~=b[i] then break end;out[#out+1]=b[i] end;return table.concat(out,' ')
end
function M.input_ready(target)
    local ok,window=pcall(H.query,'activewindow');if not ok or target=='' or target=='0x0' or window.address~=target then return false end
    local pid=tonumber(window.pid);if not pid or pid<=0 or not P.which(M.data..'/bin/text-probe') then return false end
    local verdict,rc=P.run({M.data..'/bin/text-probe','--probe-editable',tostring(pid),window.title or ''},{timeout=1.5});verdict=S.trim(verdict)
    if verdict=='EDITABLE' or verdict=='TERMINAL' then return true end
    if rc==0 and verdict~='NO_ELEMENT' then return false end
    local parents,candidates={},{}
    for _,line in ipairs(S.lines(S.run({'ps','-eo','pid=,ppid=,tty=,tpgid='}))) do local child,parent,tty,tpgid=line:match('^%s*(%d+)%s+(%d+)%s+(%S+)%s+([%-%d]+)')
        if child then parents[tonumber(child)]=tonumber(parent);if tty:match('^pts/') and tonumber(tpgid)>0 then candidates[#candidates+1]=tonumber(child) end end
    end
    for _,child in ipairs(candidates) do for _=1,128 do if child==pid then return true end;child=parents[child];if not child or child<=1 then break end end end;return false
end
local function signals()
    -- Signal callbacks only set a flag. Disable JIT in this worker so callbacks
    -- cannot interrupt compiled traces; normal bar/helper processes retain JIT.
    jit.off();local state={stopped=false};state.callback=P.ffi.cast('void (*)(int)',function() state.stopped=true end)
    for _,sig in ipairs({1,2,15}) do P.C.signal(sig,state.callback) end;return state
end
function M.engine_run()
    local signal=signals();local child=P.spawn({M.engine,'--model',M.data..'/ggml-tiny.bin','--host','127.0.0.1','--port','17863','--threads',tostring(math.min(4,tonumber(S.checked({'getconf','_NPROCESSORS_ONLN'})))),'--language','en','--max-len','4096','--no-gpu','--suppress-nst'},{inherit=true})
    M.save_pid('engine',child.pid)
    while P.status(child.pid,false)==nil do if signal.stopped then P.C.kill(child.pid,15);P.status(child.pid,true);break end;P.sleep(.1) end
    M.state{enabled=false,phase='off'};os.remove(M.run..'/engine.pid');os.remove(M.run..'/metrics')
end
function M.record(target)
    local signal=signals();local recorder;local ok,err=xpcall(function()
        local route=M.input_ready(target) and 'type' or 'copy';local full,committed,previous='','',''
        local function append(hypothesis)
            local words=S.words(hypothesis);local prior=S.words(committed);local suffix={};for i=#prior+1,#words do suffix[#suffix+1]=words[i] end
            local addition=table.concat(suffix,' ');if addition=='' then return end;local separator=full~='' and ' ' or '';full=full..separator..addition
            if route=='type' then
                if M.input_ready(target) then if select(2,P.run({'wtype','-'},{input=separator..addition,timeout=5}))~=0 then route='copy' end else route='copy' end
            end;committed=committed..(committed~='' and ' ' or '')..addition
        end
        S.write(M.run..'/recording.pcm','');recorder=P.spawn({'pw-record','--target',os.getenv('VERUMDOT_VOICE_SOURCE') or 'auto','--rate','16000','--channels','1','--format','s16','--raw','--sample-count','1920000',M.run..'/recording.pcm'},{inherit=true})
        M.save_pid('recorder',recorder.pid);M.phase('recording');if S.exists(M.run..'/stop-request') then P.C.kill(recorder.pid,2) end
        local segment,last=0,0
        while not signal.stopped do
            local alive=M.load_pid('recorder')~=nil;local final=not alive
            if final then P.status(recorder.pid,true);recorder=nil;M.phase('transcribing') end
            local total=(P.stat(M.run..'/recording.pcm') or {}).size or 0;total=math.floor(total/2)*2;local count=total-segment
            if count>=9600 and (final or total-last>=40000) then
                local file=assert(io.open(M.run..'/recording.pcm','rb'));file:seek('set',segment);local bytes=file:read(count) or '';file:close();last=total
                if M.rms(bytes)<100 then segment=total;previous='';committed=''
                else
                    local flush=final or count>=256000 or (count>=48000 and M.rms(bytes:sub(-25600))<180)
                    assert(S.write(M.run..'/chunk.pcm',bytes))
                    S.checked({'ffmpeg','-nostdin','-loglevel','error','-y','-f','s16le','-ar','16000','-ac','1','-i',M.run..'/chunk.pcm',M.run..'/chunk.wav'})
                    local result,rc=P.run({'curl','-fsS','--max-time','30','http://127.0.0.1:17863/inference','-F','file=@'..M.run..'/chunk.wav','-F','response_format=json','-F','language=en','-F','temperature=0'},{timeout=31})
                    if signal.stopped then break end
                    if rc~=0 then M.phase('ready');M.fail('Live transcription failed; try again.') end
                    local decoded=decode(result,{});local hypothesis=type(decoded.text)=='string' and S.trim(decoded.text:gsub('%s+',' ')) or ''
                    if flush then append(hypothesis);segment=total;previous='';committed=''
                    else
                        if previous~='' and hypothesis~='' then append(M.stable(previous,hypothesis)) end
                        if committed=='' and count>=64000 then local words=S.words(hypothesis);if #words>2 then table.remove(words);table.remove(words);append(table.concat(words,' ')) end end
                        previous=hypothesis
                    end
                end
            end
            if final then break end;if not M.load_pid('engine') then return end;P.sleep(.12)
        end
        if signal.stopped then return end
        if full~='' and route=='copy' then
            local file=M.run..'/clipboard.'..P.pid();S.atomic(file,full);stop('verumdot-voice-clipboard')
            local launched=pcall(M.unit,'verumdot-voice-clipboard','_clipboard',file);if not launched then os.remove(file);M.fail('Could not start the clipboard owner.') end
            local copied=false;for _=1,30 do local out,rc=P.run({'wl-paste','--no-newline'},{timeout=1});if rc==0 and out==full then copied=true;break end;P.sleep(.05) end
            os.remove(file);if not copied then M.phase('ready');M.fail('Could not verify the dictated text on the clipboard.') end
            M.state{phase='copied',notice='Text copied',transcript=''}
        elseif full~='' then M.phase('ready');return
        else M.state{phase='done',notice='No speech detected',transcript=''} end
        P.sleep(1.2);M.phase('ready')
    end,function(e) return tostring(e) end)
    M.escape(false);if recorder then P.C.kill(recorder.pid,2);P.status(recorder.pid,true) end
    for _,name in ipairs({'recording.pcm','chunk.pcm','chunk.wav','recorder.pid','stop-request'}) do os.remove(M.run..'/'..name) end
    if not ok then error(err,0) end
end
function M.metrics()
    local cpu,ram,swap=0,0,0;local pid,f=M.load_pid('engine')
    if pid then local mem=S.fields('/proc/'..pid..'/status');ram=mem.VmRSS or 0;swap=mem.VmSwap or 0
        local ticks=tonumber(f[12])+tonumber(f[13]);local now=P.now();local oldpid,oldticks,oldtime=(S.read(M.run..'/metrics') or ''):match('^(%d+)%s+([%d.]+)%s+([%d.]+)')
        if tonumber(oldpid)==pid and now>tonumber(oldtime) then cpu=100*(ticks-tonumber(oldticks))/tonumber(S.checked({'getconf','CLK_TCK'}))/(now-tonumber(oldtime)) end
        S.atomic(M.run..'/metrics',pid..' '..ticks..' '..now..'\n')
    end;return {cpu=math.max(0,math.floor(cpu*10+.5)/10),ramKiB=ram,swapKiB=swap,gpu=0}
end
function M.bind(key)
    assert(not M.active('verumdot-dictation'),'Finish dictation before changing its shortcut.');os.remove(M.run..'/hold-pending')
    key=S.trim(key):gsub('%s*%+%s*',' + ');local words={};for word in (key..' + '):gmatch('(.-) %+ ') do words[#words+1]=word end
    local symbol=table.remove(words);assert(symbol and symbol:match('^[A-Za-z][A-Za-z0-9_]*$'),'Use a key such as F8, Control_R, or SUPER + V.')
    local mask=0;local masks={SUPER=64,CTRL=4,ALT=8,SHIFT=1};for _,word in ipairs(words) do mask=require('bit').bor(mask,assert(masks[word],'Invalid modifier')) end
    if key:upper()~=(setting('voice_key') or ''):upper() then for _,binding in ipairs(H.query('binds')) do assert(not ((binding.key or ''):lower()==symbol:lower() and binding.modmask==mask),'That shortcut is already assigned. Choose another key.') end end
    local file=Paths.root..'/config/settings.lua';local text=assert(S.read(file));local replaced,n=text:gsub('(voice_key%s*=%s*)"[^"]*"',function(prefix) return prefix..string.format('%q',key) end,1)
    assert(n==1,'Cannot locate voice_key in settings.lua');S.atomic(file,replaced);H.request('reload');M.state{key=key,error=''}
end
function M.action(action,value)
    paths()
    if action=='_engine' then return M.engine_run() elseif action=='_record' then return M.record(value or '')
    elseif action=='_clipboard' then
        assert(value and value:sub(1,#M.run+11)==M.run..'/clipboard.' and S.owner(value)==P.uid(),'Invalid clipboard file')
        local bytes=assert(S.read(value));os.remove(value);P.run({'wl-copy','--foreground','--type','text/plain;charset=utf-8'},{input=bytes});return
    elseif action=='init' then M.init();return elseif action=='status' then return M.init() elseif action=='metrics' then return M.metrics()
    elseif action=='meter' then while true do local file=io.open(M.run..'/recording.pcm','rb');local bytes='';if file then local size=file:seek('end');file:seek('set',math.max(0,size-3200));bytes=file:read('*a');file:close() end
        print(string.format('%.4f',math.min(1,3*math.sqrt(M.rms(bytes)/32768))));io.stdout:flush();P.sleep(.1) end
    elseif action=='panel' then return require('rice.desktop').toggle('voice','voice')
    elseif action=='install' then require('rice.voice_install').install();M.init();M.state{error=''};return end
    if action=='key-down' and M.mode()=='toggle' then action='toggle-record' end
    if action=='escape' and M.mode()~='toggle' then return end
    local release_mode=action=='key-up' and M.mode();if release_mode=='hold' then M.state{holdReleased=true} end
    local lock=assert(P.lock(M.run..'/action.lock',20),'Voice action is still running.')
    if action=='key-down' then
        if S.exists(M.run..'/hold-pending') then return end
        local token=tostring(P.pid());S.atomic(M.run..'/hold-pending',token);P.unlock(lock);lock=nil;P.sleep(.7);lock=assert(P.lock(M.run..'/action.lock',20))
        if S.read(M.run..'/hold-pending')~=token or M.mode()~='hold' then return end;os.remove(M.run..'/stop-request');M.start()
    elseif action=='key-up' then os.remove(M.run..'/hold-pending');if release_mode=='hold' then M.state{holdReleased=true};M.stop() end
    elseif action=='escape' then if M.active('verumdot-dictation') then M.state{holdReleased=true};M.stop() else M.escape(false) end
    elseif action=='bind-key' then M.bind(value or '')
    elseif action=='mode' then
        assert(value=='hold' or value=='toggle','Choose hold or toggle.');assert(not M.active('verumdot-dictation'),'Finish or cancel dictation before changing the key mode.')
        os.remove(M.run..'/hold-pending');S.mkdir(S.dirname(M.prefs));S.atomic(M.prefs,J.encode{mode=value});M.state{mode=value,error=''}
    else
        M.init()
        if action=='enable' then M.enable()
        elseif action=='disable' or (action=='toggle-session' and M.active('verumdot-voice')) then
            os.remove(M.run..'/hold-pending');stop('verumdot-dictation');stop('verumdot-voice');M.escape(false);M.state{enabled=false,phase='off',error='',transcript=''}
        elseif action=='toggle-session' then os.remove(M.run..'/hold-pending');M.enable()
        elseif action=='start' then os.remove(M.run..'/stop-request');M.start()
        elseif action=='stop' then os.remove(M.run..'/hold-pending');M.stop()
        elseif action=='toggle-record' then if M.active('verumdot-dictation') then M.stop() else os.remove(M.run..'/stop-request');M.start() end
        elseif action=='cancel' then os.remove(M.run..'/hold-pending');stop('verumdot-dictation');M.escape(false);M.phase(M.active('verumdot-voice') and 'ready' or 'off')
        else error('Unknown voice action',0) end
    end
end
return M
