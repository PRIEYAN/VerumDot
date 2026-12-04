local S,J,P,Paths=require('rice.system'),require('rice.json'),require('rice.posix'),require('rice.paths')
local M={}
function M.directory()
    local base=(os.getenv('XDG_RUNTIME_DIR') or '/run/user/'..P.uid())..'/hypr'
    local signature=os.getenv('HYPRLAND_INSTANCE_SIGNATURE')
    if signature and S.exists(base..'/'..signature..'/.socket.sock') then return base..'/'..signature end
    local newest,stamp=nil,-1
    for _,name in ipairs(P.list(base)) do local path=base..'/'..name;local stat=P.stat(path..'/.socket.sock')
        if stat and stat.uid==P.uid() and stat.mtime>=stamp then newest,stamp=path,stat.mtime end
    end
    return assert(newest,'Hyprland IPC is unavailable')
end
function M.request(command) return P.request(M.directory()..'/.socket.sock',command,3) end
function M.query(name) return J.decode(M.request('j/'..name)) end
function M.lua_engine()
    if M.engine==nil then local ok,out=pcall(M.request,'eval return nil');M.engine=ok and S.trim(out)=='ok' end
    return M.engine
end
function M.dispatch(expression,legacy)
    local reply=M.request(M.lua_engine() and ('eval hl.dispatch('..expression..')') or ('dispatch '..legacy))
    assert(S.trim(reply)=='ok',reply);return true
end
function M.quote(value) return string.format('%q',tostring(value)) end
function M.goto_workspace(id) return M.dispatch('hl.dsp.focus({workspace='..M.quote(id)..'})','workspace '..id) end
function M.special(name) return M.dispatch('hl.dsp.workspace.toggle_special('..M.quote(name)..')','togglespecialworkspace '..name) end
function M.dpms(mode) assert(mode=='on' or mode=='off');return M.dispatch('hl.dsp.dpms({action='..M.quote(mode)..'})','dpms '..mode) end
function M.monitor(output,mode,position,scale)
    if M.lua_engine() then
        return M.request('eval hl.monitor({output='..M.quote(output)..',mode='..M.quote(mode)..',position='..M.quote(position)..',scale='..tostring(tonumber(scale) or 1)..'})')
    end
    return M.request('keyword monitor '..table.concat({output,mode,position,scale},','))
end
function M.option(path,value,legacy_key,legacy_value)
    if not M.lua_engine() then return M.request('keyword '..legacy_key..' '..legacy_value) end
    local parts={};for part in path:gmatch('[^.]+') do parts[#parts+1]=part end
    local text=value;for i=#parts,1,-1 do text='{ '..parts[i]..' = '..text..' }' end
    return M.request('eval hl.config('..text..')')
end
function M.focused()
    local monitors=M.query('monitors');for _,m in ipairs(monitors) do if m.focused then return m end end;return monitors[1] or {}
end
function M.events(callback,tick_ms)
    while true do
        local ok,directory=pcall(M.directory);local fd=ok and P.socket(directory..'/.socket2.sock')
        if not fd then callback(nil);P.sleep(1)
        else
            local buffer='';callback('initial>>')
            while true do
                local events=P.poll({{fd=fd}},tick_ms or 1000)
                if #events==0 then callback(nil) else
                    local data,err=P.read(fd)
                    if data=='' or (data==nil and err~=11 and err~=4) then break end
                    if data then buffer=buffer..data
                        while true do local ending=buffer:find('\n',1,true);if not ending then break end
                            local line=buffer:sub(1,ending-1);buffer=buffer:sub(ending+1);callback(line)
                        end
                    end
                end
            end
            P.C.close(fd);P.sleep(.5)
        end
    end
end
return M
