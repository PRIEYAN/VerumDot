local S,P,Paths=require('rice.system'),require('rice.posix'),require('rice.paths')
local M={}
function M.install()
    P.C.umask(63)
    for _,tool in ipairs({'curl','unzip','sha256sum','gcc','pkg-config'}) do assert(S.which(tool),'Missing dependency: '..tool) end
    assert(S.checked({'uname','-m'})=='x86_64','The pinned OpenWhispr CPU build currently supports x86_64 Linux only.')
    local data=(os.getenv('XDG_DATA_HOME') or Paths.home..'/.local/share')..'/verumdot/voice';S.mkdir(data)
    local lock=assert(P.lock(data..'/install.lock',600));local work=S.checked({'mktemp','-d',data..'/.install.XXXXXX'})
    local function run(args,timeout) local out,rc,err=P.run(args,{timeout=timeout or 60});assert(rc==0,err~='' and err or out);return S.trim(out) end
    local function verify(hash,file) return select(2,P.run({'sha256sum','--check','--status'},{input=hash..'  '..file..'\n',timeout=60}))==0 end
    local ok,err=xpcall(function()
        local args={'gcc','-O2',Paths.root..'/vendor/openwhispr/linux-text-monitor.c','-o',work..'/text-probe'}
        for _,flag in ipairs(S.words(run({'pkg-config','--cflags','--libs','atspi-2'}))) do args[#args+1]=flag end
        args[#args+1]='-lgobject-2.0';args[#args+1]='-ldl';run(args);S.mkdir(data..'/bin');run({'install','-m','755',work..'/text-probe',data..'/bin/text-probe'})
        for browser,name in pairs({['google-chrome-stable']='chrome-flags.conf',chromium='chromium-flags.conf'}) do if S.which(browser) then
            local file=Paths.config..'/'..name;local text=S.read(file) or '';local found=false
            for _,line in ipairs(S.lines(text)) do if line=='--force-renderer-accessibility' then found=true end end
            if not found then S.mkdir(Paths.config);S.atomic(file,text..'\n--force-renderer-accessibility\n') end
        end end
        local function download(url,file,seconds) run({'curl','-fL','--retry','3','--connect-timeout','15','--max-time',tostring(seconds),url,'-o',file},seconds*4+30) end
        if not P.which(data..'/bin/whisper-server-linux-x64-cpu') then
            download('https://github.com/OpenWhispr/whisper.cpp/releases/download/0.0.11/whisper-server-linux-x64-cpu.zip',work..'/engine.zip',300)
            assert(verify('d184b6037f33d15f639cf3363c583148a6b2cb8d0ae7b73aafb8e71950f9fbe7',work..'/engine.zip'),'Engine checksum mismatch')
            run({'unzip','-q',work..'/engine.zip','-d',work..'/bin'})
            local binary=run({'find',work..'/bin','-name','whisper-server-linux-x64-cpu','-type','f','-print','-quit'});assert(binary~='','Engine missing in release')
            run({'cp','-a',S.dirname(binary)..'/.',data..'/bin/'});run({'chmod','+x',data..'/bin/whisper-server-linux-x64-cpu'})
        end
        local hash='be07e048e1e599ad46341c8d2a135645097a538221678b7acdd1b1919c6e1b21'
        if not verify(hash,data..'/ggml-tiny.bin') then
            download('https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-tiny.bin',work..'/model.bin',600)
            assert(verify(hash,work..'/model.bin'),'Model checksum mismatch');assert(os.rename(work..'/model.bin',data..'/ggml-tiny.bin'))
        end
    end,function(e) return tostring(e) end)
    S.run({'rm','-rf','--',work});if not ok then error(err,0) end
    print('Installed OpenWhispr whisper.cpp 0.0.11 + Tiny (multilingual).')
end
return M
