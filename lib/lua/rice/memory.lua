local S, J, P = require('rice.system'), require('rice.json'), require('rice.posix')
local M = { proc='/proc', cgroup='/sys/fs/cgroup', mib=1024*1024 }
function M.only_zram()
    local devices=S.lines(S.read(M.proc..'/swaps'));if #devices<2 then return false end
    for i=2,#devices do if not devices[i]:match('^/dev/zram%d+%s') then return false end end
    return true
end
function M.amount(anon, swapped, free, warm, budget)
    if free<512*M.mib then return 0 end
    return math.max(0,math.min(16*M.mib,anon-warm, budget-swapped))
end
function M.proc_stat(pid)
    local text=assert(S.read(M.proc..'/'..pid..'/stat'),'process disappeared')
    local fields=S.words(assert(text:match('^.*%) (.*)$'),'invalid process stat'))
    return tonumber(fields[12])+tonumber(fields[13]),fields[20]
end
function M.group(pid, uid)
    local cg=assert(S.read(M.proc..'/'..pid..'/cgroup'),'process disappeared'):gsub('%s+$','')
    local prefix='0::/user.slice/user-'..uid..'.slice/user@'..uid..'.service/app.slice/'
    assert(cg:sub(1,#prefix)==prefix,'not an isolated user application cgroup')
    local group=M.cgroup..cg:sub(4)
    assert((S.fields(group..'/cgroup.stat').nr_descendants or 0)==0,'nested application group')
    local members=S.words(assert(S.read(group..'/cgroup.procs'),'group disappeared'))
    assert(#members>0,'empty process group')
    local found=false
    for _,member in ipairs(members) do
        assert(S.owner(M.proc..'/'..member)==uid,'different user')
        if tonumber(member)==tonumber(pid) then found=true end
    end
    assert(found,'process changed group')
    assert(P.C.access(group..'/memory.reclaim',2)==0,'reclaim not delegated')
    return group,members
end
function M.request(group, amount)
    if S.exists(group..'/memory.zswap.max') then assert(S.write(group..'/memory.zswap.max','0\n')) end
    -- EAGAIN can mean a partially fulfilled request; keep the cooldown either way.
    local ok,err=S.write(group..'/memory.reclaim',string.format('%d swappiness=max\n',amount))
    if not ok and not tostring(err):lower():match('temporarily unavailable') then error(err) end
end
function M.voice_busy()
    local runtime=os.getenv('XDG_RUNTIME_DIR') or '/run/user/'..S.uid()
    local text=S.read(runtime..'/verumdot-voice/state.json');if not text then return false end
    local state=J.decode(text)
    return state.phase=='loading' or state.phase=='starting' or state.phase=='recording' or state.phase=='transcribing'
end
function M.quickshell(pid, root)
    local uid=S.uid();assert(S.owner(M.proc..'/'..pid)==uid,'different user')
    local args={};for value in (assert(S.read(M.proc..'/'..pid..'/cmdline'))):gmatch('([^%z]+)%z') do args[#args+1]=value end
    local expected=root..'/apps/quickshell/desktop';local valid=false
    for i,value in ipairs(args) do if value=='-p' and args[i+1]==expected then valid=true end end
    assert(valid,'not the desktop shell')
    local group,members=M.group(pid,uid)
    assert(group:match('/verum%-quickshell%.service$'),'not the dedicated desktop group')
    local self=assert(S.read('/proc/self/stat')):match('^%d+')
    for _,member in ipairs(members) do assert(member==tostring(pid) or member==self,'another process is using the cgroup') end
    if not M.only_zram() then return 'Skipped: swap is not exclusively zram' end
    if M.voice_busy() then return 'Skipped: dictation active' end
    local idle,code=S.run({'timeout','3','qs','-p',expected,'ipc','call','desktop','memoryIdle'})
    if code~=0 or idle~='true' then return 'Skipped: desktop is not idle' end
    local amount=M.amount(assert(S.fields(group..'/memory.stat').anon),tonumber(assert(S.read(group..'/memory.swap.current'))),
        assert(S.fields(M.proc..'/meminfo').SwapFree)*1024,96*M.mib,64*M.mib)
    if amount<M.mib then return 'Skipped: warm memory floor or swap budget reached' end
    M.request(group,amount)
    return string.format('Quickshell: requested %.1f MiB idle reclaim',amount/M.mib)
end
function M.visible(client,monitors)
    if client.mapped==false or client.hidden==true then return false end
    if client.pinned then return true end
    local workspace=(client.workspace or {}).id
    for _,monitor in ipairs(monitors) do
        for _,key in ipairs({'activeWorkspace','specialWorkspace'}) do
            if workspace~=nil and workspace==(monitor[key] or {}).id then return true end
        end
    end
    return false
end
function M.idle_state(previous,now,ticks,eligible,hz)
    local elapsed=now-(previous.sample_at or now);local delta=ticks-(previous.ticks or ticks)
    local quiet=eligible and elapsed>=20 and elapsed<=90 and delta>=0 and delta<=elapsed*hz*.02
    local since=quiet and (previous.idle_since or now) or now
    local last=previous.last_reclaim or 0
    return {sample_at=now,ticks=ticks,idle_since=since,last_reclaim=last},quiet and now-since>=300 and now-last>=300
end
function M.spotify_group(pid,uid)
    local group,members=M.group(pid,uid)
    assert(group:match('/app%-[^/]+%.scope$'),'not an application scope')
    local identities,ticks={},0
    for _,member in ipairs(members) do
        local exe=P.readlink(M.proc..'/'..member..'/exe')
        assert(exe=='/opt/spotify/spotify' or exe=='/usr/lib/spotify/spotify' or exe=='/usr/bin/spotify','scope contains another application')
        local cpu,token=M.proc_stat(member);ticks=ticks+cpu;identities[#identities+1]=member..':'..token
    end
    table.sort(identities)
    return group,tostring(assert(P.stat(group)).ino)..':'..table.concat(identities,','),ticks
end
local function spotify_clients(clients)
    local out={};for _,c in ipairs(clients) do
        local class=(c.class or ''):lower();if class=='spotify' or class=='spotify-launcher' then out[#out+1]=c end
    end;return out
end
local function snapshot()
    local clients=spotify_clients(require('rice.hypr').query('clients'))
    local monitors=require('rice.hypr').query('monitors');assert(#monitors>0,'no monitor state')
    local statuses=S.lines(S.checked({'timeout','3','playerctl','-a','-p','spotify','status'}))
    local eligible=#statuses>0 and #clients>0
    for _,status in ipairs(statuses) do if status~='Paused' and status~='Stopped' then eligible=false end end
    for _,client in ipairs(clients) do if M.visible(client,monitors) then eligible=false end end
    return clients,eligible
end
function M.background(previous)
    if not M.only_zram() then return {},{'Skipped: swap is not exclusively zram'} end
    local clients,eligible=snapshot()
    local now,uid,hz=S.now(),S.uid(),tonumber(S.checked({'getconf','CLK_TCK'}))
    local state,messages,seen={},{},{}
    for _,client in ipairs(clients) do
        local ok,err=pcall(function()
            local group,identity,ticks=M.spotify_group(client.pid,uid)
            if seen[identity] then return end;seen[identity]=true
            local current,ready=M.idle_state(previous[identity] or {},now,ticks,eligible,hz)
            state[identity]=current
            if not ready then return end
            local amount=M.amount(assert(S.fields(group..'/memory.stat').anon),tonumber(assert(S.read(group..'/memory.swap.current'))),
                assert(S.fields(M.proc..'/meminfo').SwapFree)*1024,128*M.mib,128*M.mib)
            if amount<M.mib then return end
            local _,fresh_identity=M.spotify_group(client.pid,uid)
            local _,still_idle=snapshot()
            if identity~=fresh_identity or not still_idle then current.idle_since=now;return end
            M.request(group,amount);current.last_reclaim=now
            messages[#messages+1]=string.format('Spotify: requested %.1f MiB idle reclaim; PID %d',amount/M.mib,client.pid)
        end)
        if not ok then messages[#messages+1]='Spotify skipped: '..tostring(err) end
    end
    return state,messages
end
return M
