local S,P,Paths=require('rice.system'),require('rice.posix'),require('rice.paths')
local M={}
function M.theme(name) return name:sub(1,1)=='/' and name or Paths.rofi..'/'..name..'.rasi' end
function M.choose(rows,theme,prompt,extra)
    assert(S.which('rofi'),'rofi is not installed')
    local args={'rofi','-dmenu','-i','-format','i','-theme',M.theme(theme),'-p',prompt}
    for _,v in ipairs(extra or {}) do args[#args+1]=v end
    local labels={};for _,row in ipairs(rows) do labels[#labels+1]=type(row)=='table' and row.label or row end
    local out,code=P.run(args,{input=table.concat(labels,'\n')..'\n'})
    if code~=0 and code~=10 then return nil end;out=S.trim(out)
    local index=tonumber(out);if index and index>=0 and index<#rows and index==math.floor(index) then return rows[index+1],index+1,code end
    for i,label in ipairs(labels) do if out==label then return rows[i],i,code end end
end
function M.input(theme,prompt,password)
    local args={'rofi','-dmenu','-theme',M.theme(theme),'-p',prompt,'-theme-str','listview { enabled: false; }'}
    if password then args[#args+1]='-password' end
    local out,code=P.run(args,{input=''});return code==0 and out:gsub('\n$','') or nil
end
function M.toggle(name)
    local lock=S.lock('rofi-'..name)
    if lock then
        local token=(assert(S.read('/proc/self/stat')):match('^.*%) (.*)$'));token=S.words(token)[20]
        S.atomic(Paths.run..'/rofi-'..name..'.pid',P.pid()..' '..token);return lock
    end
    local pid,token=(S.read(Paths.run..'/rofi-'..name..'.pid') or ''):match('^(%d+)%s+(%d+)')
    if pid and S.owner('/proc/'..pid)==P.uid() then
        local stat=S.read('/proc/'..pid..'/stat');local fields=stat and S.words(stat:match('^.*%) (.*)$'))
        if fields and fields[20]==token then P.C.kill(tonumber(pid),15) end
    end
end
function M.script(name,theme,command,extra)
    local lock=M.toggle(name);if not lock then return end
    local args={'rofi','-show',name,'-modi',name..':'..command,'-theme',M.theme(theme)}
    for _,v in ipairs(extra or {}) do args[#args+1]=v end
    P.run(args,{inherit=true})
end
function M.header(prompt)
    io.write('\0prompt\x1f',prompt,'\n\0markup-rows\x1ftrue\n\0no-custom\x1ftrue\n\0keep-selection\x1ftrue\n')
end
return M
