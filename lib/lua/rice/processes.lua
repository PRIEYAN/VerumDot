local S,P,J=require('rice.system'),require('rice.posix'),require('rice.json')
local M={}
function M.identity(pid,token)
    pid=tonumber(pid);assert(pid and pid>1 and pid==math.floor(pid) and S.owner('/proc/'..pid)==P.uid(),'Process exited or is not owned by you.')
    local raw=assert(S.read('/proc/'..pid..'/stat'),'Process exited.');local fields=S.words(raw:match('^.*%) (.*)$'))
    assert(fields[20]==tostring(token),'Process changed; refresh the list.');return fields,pid
end
function M.protected(name)
    local names={waybar=true,quickshell=true,qs=true,Hyprland=true,hyprland=true,systemd=true,['dbus-daemon']=true,['dbus-broker']=true,wireplumber=true}
    return names[name] or name:match('^pipewire') or name:match('^sshd') or name:match('^login') or name:match('^uwsm')
end
function M.list()
    local rows=J.array();local own=S.words((S.read('/proc/self/stat') or ''):match('^.*%) (.*)$'));local parent=own[2]
    for _,line in ipairs(S.lines(S.checked({'ps','-u',tostring(P.uid()),'-o','pid=,ppid=,stat=,pcpu=,rss=,comm=','--sort=-rss'}))) do
        local pid,ppid,state,cpu,rss,name=line:match('^%s*(%d+)%s+(%d+)%s+(%S+)%s+(%S+)%s+(%d+)%s+(.+)$')
        if pid and tonumber(pid)~=P.pid() and pid~=parent then
            local raw=S.read('/proc/'..pid..'/stat');if raw then local fields=S.words(raw:match('^.*%) (.*)$'))
                rows[#rows+1]={pid=pid,ppid=ppid,state=state,cpu=cpu,rss=rss,token=fields[20],name=name} end
        end
    end;return rows
end
function M.details(pid,token)
    local before,n=M.identity(pid,token);local t=P.now();P.sleep(.3);local after=M.identity(n,token);local elapsed=P.now()-t
    local hz=tonumber(S.checked({'getconf','CLK_TCK'}));local cpu=100*(tonumber(after[12])+tonumber(after[13])-tonumber(before[12])-tonumber(before[13]))/hz/elapsed
    local memory=S.fields('/proc/'..n..'/status');local total=S.fields('/proc/meminfo')
    local result={cpu=math.floor(cpu*10+.5)/10,ramKiB=memory.VmRSS or J.null,swapKiB=memory.VmSwap or J.null,
        ramTotalKiB=total.MemTotal or 0,swapTotalKiB=total.SwapTotal or 0,gpu=J.null,vramMiB=J.null,vramTotalMiB=J.null,gpuNote='Per-process GPU metrics unavailable'}
    if S.which('nvidia-smi') then
        local report,rc=P.run({'nvidia-smi','pmon','-s','um','-c','1'},{timeout=3});local sm,fb,found,gpu,vram
        if rc==0 then
            for _,line in ipairs(S.lines(report)) do local fields=S.words(line)
                if fields[1]=='#' and fields[2]=='gpu' then for i=2,#fields do if fields[i]=='sm' then sm=i-1 elseif fields[i]=='fb' then fb=i-1 end end
                elseif tonumber(fields[2])==n then found=true;local g=sm and tonumber(fields[sm]);local v=fb and tonumber(fields[fb]);if g then gpu=(gpu or 0)+g end;if v then vram=(vram or 0)+v end end
            end
            local capacity,ok=P.run({'nvidia-smi','--query-gpu=memory.total','--format=csv,noheader,nounits'},{timeout=2});local sum=0
            if ok==0 then for _,line in ipairs(S.lines(capacity)) do sum=sum+(tonumber(line) or 0) end end
            result.gpu=gpu or J.null;result.vramMiB=vram or J.null;result.vramTotalMiB=sum>0 and sum or J.null
            result.gpuNote=found and 'NVIDIA · selected process' or 'Not reported on NVIDIA GPU'
        end
    end;M.identity(n,token);return result
end
function M.signal(action,pid,token)
    local fields,n=M.identity(pid,token);assert(not M.protected(S.trim(S.read('/proc/'..n..'/comm'))),'Desktop/session infrastructure is protected.')
    local signal=assert(({terminate=15,suspend=19,resume=18})[action],'Unknown process action');M.identity(n,token)
    assert(P.C.kill(n,signal)==0,'Unable to signal process.');if action=='terminate' and fields[1]:match('^[Tt]') then P.C.kill(n,18) end
    return ({terminate='TERM',suspend='STOP',resume='CONT'})[action]..' sent to PID '..n..'.'
end
return M
