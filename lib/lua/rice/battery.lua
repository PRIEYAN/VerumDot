local S,P,Paths,J=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.json')
local M={}
function M.path()
    for _,name in ipairs(P.list('/sys/class/power_supply')) do
        if name:match('^BAT') and S.exists('/sys/class/power_supply/'..name..'/capacity') then return '/sys/class/power_supply/'..name end
    end
end
function M.read()
    local path=M.path();if not path then return nil end
    return tonumber(S.read(path..'/capacity')) or 100,S.trim(S.read(path..'/status') or 'Unknown'),path
end
function M.charging(status) return status=='Charging' or status=='Full' or status=='Not charging' end
function M.icon(capacity)
    return J.utf8(capacity>80 and 0xF12A3 or capacity>40 and 0xF12A2 or capacity>15 and 0xF12A1 or 0xF008E)
end
function M.health(path)
    path=path or M.path();if not path then return 'n/a' end
    local full=tonumber(S.read(path..'/energy_full') or S.read(path..'/charge_full'))
    local design=tonumber(S.read(path..'/energy_full_design') or S.read(path..'/charge_full_design'))
    return full and design and design>0 and string.format('%.0f%%',full/design*100) or 'n/a'
end
function M.bar()
    local mode=require('rice.hardware').power_mode();local capacity,status=M.read();local text
    if capacity then
        local icon=M.icon(capacity);local color=({performance='#ff9f0a',battery='#30d158'})[mode]
        if color then icon='<span foreground="'..color..'" alpha="95%">'..icon..'</span>' end
        text=icon..' '..capacity..'%'..(M.charging(status) and ' '..J.utf8(0xF0E7) or '')
    else text=J.utf8(0xF06A5)..' AC' end
    return {text=text,tooltip='',class=J.array({'mode-'..mode})}
end
function M.alerts()
    if not M.path() then return end
    local lock=S.lock('battery-alert');if not lock then return end;S.mkdir(Paths.state)
    while true do
        local capacity,status=M.read();if not capacity then return end
        local fired=false
        for _,level in ipairs({15,20}) do
            local file=Paths.state..'/latch.battery-'..level
            if M.charging(status) or capacity>level then os.remove(file)
            elseif not fired then
                if not S.exists(file) then
                    S.atomic(file,'1');S.notify((level==15 and 'Battery critical' or 'Battery low')..' — '..capacity..'%',
                        level==15 and 'Plug in now — the system will suspend shortly.' or 'Running on reserve. Time to find a charger.',{'-u','critical','-i','battery-caution'})
                end;fired=true
            else S.atomic(file,'1') end
        end
        P.sleep(30)
    end
end
function M.watch()
    local lock=S.lock('battery-watch');if not lock then return end
    if S.which('upower') then S.watch({{args={'stdbuf','-oL','upower','--monitor'}}},function() S.refresh('battery') end);return end
    local last=''
    while true do
        local values={};for _,name in ipairs(P.list('/sys/class/power_supply')) do values[#values+1]=S.trim(S.read('/sys/class/power_supply/'..name..'/online') or '') end
        local current=table.concat(values,',');if current~=last then S.refresh('battery');last=current end;P.sleep(2)
    end
end
return M
