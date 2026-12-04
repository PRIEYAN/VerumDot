local M = {}
local native,P=pcall(require,'rice.posix')
M.posix=native and P or nil
function M.quote(value) return "'" .. tostring(value):gsub("'", "'\\''") .. "'" end
function M.command(args)
    local parts={};for _,v in ipairs(args) do parts[#parts+1]=M.quote(v) end
    return table.concat(parts,' ')
end
function M.run(args, stderr)
    if native then
        local out,code,err=P.run(args,{timeout=30})
        if stderr and code~=0 then out=out..err end
        return out:gsub('\n+$',''),code
    end
    local pipe=assert(io.popen('LC_ALL=C '..M.command(args)..(stderr and ' 2>&1' or ' 2>/dev/null')),'cannot start command')
    local out=pipe:read('*a');local ok,_,code=pipe:close()
    return out:gsub('\n+$',''), ok and 0 or (code or 1)
end
function M.checked(args)
    local out,code=M.run(args,true);assert(code==0,out~='' and out or 'Command failed');return out
end
function M.read(path)
    local f=io.open(path,'rb');if not f then return nil end
    local text=f:read('*a');f:close();return text
end
function M.write(path,text)
    local f,err=io.open(path,'wb');if not f then return nil,err end
    local ok,reason=f:write(text);local closed,close_error=f:close()
    return ok and closed, reason or close_error
end
function M.exists(path) if native then return P.stat(path)~=nil end;local _,code=M.run({'test','-e',path});return code==0 end
function M.uid() if native then return P.uid() end;return tonumber(M.checked({'id','-u'})) end
function M.owner(path) if native then return (P.stat(path) or {}).uid end;local out=M.run({'stat','-c','%u',path});return tonumber(out) end
function M.lines(text)
    local out={};for line in (text or ''):gmatch('[^\n]+') do out[#out+1]=line end;return out
end
function M.words(text)
    local out={};for word in (text or ''):gmatch('%S+') do out[#out+1]=word end;return out
end
function M.fields(path)
    local out={};for line in (M.read(path) or ''):gmatch('[^\n]+') do
        local key,value=line:match('^(%S+)%s+(%S+)');if key then out[key:gsub(':$','')]=tonumber(value) or value end
    end;return out
end
function M.now() if native then return P.now() end;return tonumber((M.read('/proc/uptime') or ''):match('^[%d.]+')) or 0 end
function M.atomic(path,text)
    local tmp=path..'.tmp.'..assert((M.read('/proc/self/stat') or ''):match('^%d+'))
    assert(M.write(tmp,text));M.checked({'chmod','600',tmp});assert(os.rename(tmp,path))
end
function M.mkdir(path)
    if not native then return M.checked({'mkdir','-p',path}) end
    local current=path:sub(1,1)=='/' and '/' or ''
    for part in path:gmatch('[^/]+') do
        current=current..part
        if P.C.mkdir(current,448)~=0 and not P.stat(current) then error('Cannot create '..current,0) end
        current=current..'/'
    end
end
function M.is_dir(path) local s=native and P.stat(path);return s and math.floor(s.mode/4096)%16==4 or false end
function M.sleep(seconds) if native then P.sleep(seconds) else M.run({'sleep',tostring(seconds)}) end end
function M.which(name) if native then return P.which(name) end;local out,code=M.run({'which',name});return code==0 and out or nil end
function M.detach(args,options) assert(native,'LuaJIT is required');return P.detach(args,options) end
function M.trim(text) return (tostring(text or ''):gsub('^%s+',''):gsub('%s+$','')) end
function M.basename(path) return (path:gsub('/+$',''):match('[^/]+$') or path) end
function M.dirname(path) return path:match('^(.*)/[^/]*$') or '.' end
function M.clamp(n,low,high) return math.max(low,math.min(high,n)) end
function M.notify(title,body,options)
    if not M.which('notify-send') then return end
    local args={'notify-send','-a','VerumDot'}
    for _,value in ipairs(options or {}) do args[#args+1]=value end
    args[#args+1]=title;args[#args+1]=body or '';M.run(args)
end
function M.refresh(name)
    local signals={brightness=1,volume=2,mic=3,wifi=8,bluetooth=9,battery=10,stay_awake=11,spotify=12}
    assert(signals[name],'unknown bar signal');M.run({'pkill','-RTMIN+'..signals[name],'-x','waybar'})
end
function M.state_get(key,fallback,valid)
    local value=M.trim(M.read(require('rice.paths').state..'/'..key) or '')
    if value=='' or (valid and not valid(value)) then return fallback end;return value
end
function M.state_set(key,value)
    local dir=require('rice.paths').state;M.mkdir(dir);M.atomic(dir..'/'..key,tostring(value)..'\n')
end
function M.lock(name,wait)
    local dir=require('rice.paths').run;M.mkdir(dir);return P.lock(dir..'/'..name..'.lock',wait)
end
function M.emit(value) print(require('rice.json').encode(value));io.stdout:flush() end
function M.markup(text) return (tostring(text):gsub('&','&amp;'):gsub('<','&lt;'):gsub('>','&gt;'):gsub('"','&quot;'):gsub("'",'&apos;')) end
function M.watch(sources,callback,tick)
    while true do
        local children,fds,buffers={},{},{}
        for _,source in ipairs(sources) do
            local child=P.spawn(source.args);P.C.close(child.input);child.input=nil
            children[#children+1]=child;buffers[child.output]=''
            fds[#fds+1]={fd=child.output,tag=source};fds[#fds+1]={fd=child.error,tag=false}
        end
        callback();local alive=true
        while alive do
            local ready=P.poll(fds,tick and tick*1000 or 1000)
            if #ready==0 and tick then callback() end
            for _,event in ipairs(ready) do
                local data,err=P.read(event.fd)
                if data=='' or (not data and err~=11 and err~=4) then alive=false;break end
                if data and event.tag then
                    buffers[event.fd]=buffers[event.fd]..data
                    while true do
                        local ending=buffers[event.fd]:find('\n',1,true);if not ending then break end
                        local line=buffers[event.fd]:sub(1,ending-1);buffers[event.fd]=buffers[event.fd]:sub(ending+1)
                        if not event.tag.filter or event.tag.filter(line) then callback(line) end
                    end
                end
            end
        end
        for _,child in ipairs(children) do P.C.close(child.output);P.C.close(child.error);P.C.kill(-child.pid,15);P.status(child.pid,true) end
        P.sleep(1)
    end
end
return M
