local S,P,Paths,J=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.json')
local M={}
local order={'Apps','Windows','Workspaces','Media & Brightness','Screenshots','Notifications','System','Calendar','Other'}
local keys={['return']='Enter',kp_enter='Enter',space='Space',tab='Tab',escape='Esc',print='Print',up='↑',down='↓',left='←',right='→',mouse_up='Scroll ↑',mouse_down='Scroll ↓',['mouse:272']='Left drag',['mouse:273']='Right drag',xf86poweroff='Power',xf86monbrightnessup='Brightness ↑',xf86monbrightnessdown='Brightness ↓',xf86audioraisevolume='Vol ↑',xf86audiolowervolume='Vol ↓',xf86audiomute='Mute',xf86audioplay='Play',xf86audionext='Next',xf86audioprev='Prev',['switch:on:lid switch']='Lid close',['switch:off:lid switch']='Lid open'}
local mods={SUPER='Super',SHIFT='Shift',CTRL='Ctrl',CONTROL='Ctrl',ALT='Alt',MOD1='Alt'}
local function capital(s) return s:sub(1,1):upper()..s:sub(2) end
function M.chord(modifiers,key)
    local chord=J.array();for word in modifiers:gsub('+',' '):gmatch('%S+') do chord[#chord+1]=mods[word:upper()] or capital(word:lower()) end
    key=S.trim(key);chord[#chord+1]=keys[key:lower()] or capital(key);return chord
end
local commands={
 {'kitty','Apps','Terminal (kitty)'},{'$term','Apps','Terminal (kitty)'},{'code','Apps','VS Code',true},{'firefox','Apps','Firefox',true},{'nautilus','Apps','Files (nautilus)',true},{'spotify','Apps','Spotify',true},
 {'app-launcher.lua','Apps','App launcher'},{'qs-toggle.lua keybinds','Apps','This cheat sheet'},{'lockscreen-wallpaper-selector.lua','Apps','Lock-screen wallpaper picker'},{'wallpaper-selector.lua','Apps','Wallpaper picker'},
 {'hyprlock','System','Lock screen'},{'power-menu.lua','System','Power menu'},{'performance-mode.lua','System','Cycle CPU power mode'},
 {'hidden-workspace-open.lua','Workspaces','Open hidden workspace'},{'hidden-workspace-close.lua','Workspaces','Close hidden workspace'},
 {'session-start.lua reload','System','Reload desktop and startup services'},{'hyprctl reload','System','Reload Hyprland config'},{'lid-close.lua','System','Lock and blank on lid close'},{'display-restore.lua','System','Wake the panel on lid open'},
 {'screenshot.lua full','Screenshots','Whole screen'},{'screenshot.lua selection','Screenshots','Select a region'},
 {'makoctl dismiss --all','Notifications','Dismiss all'},{'makoctl dismiss','Notifications','Dismiss newest'},
 {'brightness-control.lua up','Media & Brightness','Brightness up'},{'brightness-control.lua down','Media & Brightness','Brightness down'},
 {'volume-control.lua up','Media & Brightness','Volume up'},{'volume-control.lua down','Media & Brightness','Volume down'},{'volume-control.lua mute','Media & Brightness','Mute toggle'},
 {'voice-agent.lua key-down','Media & Brightness','Dictation: press / hold'},{'voice-agent.lua key-up','Media & Brightness','Dictation: release'},{'voice-agent.lua escape','Media & Brightness','Finish dictation'},
 {'eww-cal.lua prev','Calendar','Previous month'},{'eww-cal.lua next','Calendar','Next month'},
}
local dispatchers={killactive={'Windows','Close active window'},fullscreen={'Windows','Toggle fullscreen'},togglefloating={'Windows','Toggle floating'},movewindow={'Windows','Move window'},resizewindow={'Windows','Resize window'},pin={'Windows','Pin window'},focuswindow={'Windows','Focus {a} window'},movefocus={'Windows','Focus {a}'},exit={'System','Exit Hyprland'}}
function M.classify(dispatch,args)
    args=S.trim(args)
    if dispatch=='workspace' then return 'Workspaces',({['+1']='Next workspace',['e+1']='Next workspace',['-1']='Previous workspace',['e-1']='Previous workspace'})[args] or 'Workspace '..args end
    if dispatch=='movetoworkspace' or dispatch=='movetoworkspacesilent' then return 'Workspaces','Move window → workspace '..args..(dispatch=='movetoworkspacesilent' and ' (stay here)' or '') end
    if dispatchers[dispatch] then return dispatchers[dispatch][1],(dispatchers[dispatch][2]:gsub('{a}',function() return args end)) end
    if dispatch=='exec' then
        local command=args:lower():gsub('%.sh','%.lua')
        for _,r in ipairs(commands) do local at=command:find(r[1],1,true);if at and (not r[4] or (at==1 and (command==r[1] or command:sub(#r[1]+1,#r[1]+1):match('%s')))) then return r[2],r[3] end end
        if command:match('makoctl mode .*do%-not%-disturb') then return 'Notifications','Toggle Do Not Disturb' end
        if command:match('eww .*close calendar') then return 'Calendar','Close the calendar' end
        local words=S.words(args);local name=S.basename(table.remove(words,1) or ''):gsub('%.[%a]+$',''):gsub('[-_]+',' ');local values={}
        for _,v in ipairs(words) do if v:sub(1,1)~='-' then values[#values+1]=v end end
        return 'Other',capital(name)..(#values>0 and ' · '..table.concat(values,' ') or '')
    end
    return 'Other',S.trim(dispatch..' '..args)
end
function M.read(path)
    local binds={}
    local function add(submap,mod,key,dispatcher,args)
        if dispatcher=='submap' then return end
        local group,action=M.classify(dispatcher,args);if submap~='' then group=capital(submap) end
        binds[#binds+1]={group=group,action=action,chord=M.chord(mod,key)}
    end
    if path:match('%.lua$') then
        local out,rc,err=P.run({S.which('lua') or 'luajit',Paths.root..'/lib/lua/hl-recorder.lua',S.checked({'realpath',path})},{timeout=10});assert(rc==0,err)
        for _,line in ipairs(S.lines(out)) do local a,b,c,d,e=line:match('^(.-)\t(.-)\t(.-)\t(.-)\t(.*)$');if a then add(a,b,c,d,e) end end
    else
        local seen,vars={},{}
        local function expand(value) return (value:gsub('%$([%w_]+)',function(name) return vars[name] or '$'..name end)) end
        local function read(file)
            local real,rc=S.run({'realpath',file});if rc~=0 or seen[real] then return end;seen[real]=true;local submap=''
            for _,line in ipairs(S.lines(S.read(real))) do local key,value=line:match('^%s*([^#=]+)%s*=%s*(.*)$')
                if key then key=S.trim(key);value=S.trim(value)
                    if key:sub(1,1)=='$' then vars[key:sub(2)]=expand(value)
                    elseif key=='source' then local nextfile=expand(value):gsub('^~/',Paths.home..'/');read(nextfile:sub(1,1)=='/' and nextfile or S.dirname(real)..'/'..nextfile)
                    elseif key=='submap' then submap=value=='reset' and '' or value
                    elseif key:match('^bind[a-z]*$') then local a,b,c,d=value:match('^([^,]*),([^,]*),([^,]*),?(.*)$');if a then add(submap,expand(S.trim(a)),S.trim(b),S.trim(c),expand(S.trim(d))) end end
                end
            end
        end;read(path)
    end;return binds
end
function M.sections(binds)
    local groups,slots={},{}
    for _,bind in ipairs(binds) do
        if not groups[bind.group] then groups[bind.group]=J.array();slots[bind.group]={} end
        local row=slots[bind.group][bind.action];if not row then row={action=bind.action,keys=J.array()};slots[bind.group][bind.action]=row;groups[bind.group][#groups[bind.group]+1]=row end
        local duplicate=false;for _,chord in ipairs(row.keys) do if table.concat(chord,'\0')==table.concat(bind.chord,'\0') then duplicate=true end end
        if not duplicate then row.keys[#row.keys+1]=bind.chord end
    end
    local ranks={};for i,name in ipairs(order) do ranks[name]=i end;local names={};for name in pairs(groups) do names[#names+1]=name end
    table.sort(names,function(a,b) if (ranks[a] or 99)==(ranks[b] or 99) then return a<b end;return (ranks[a] or 99)<(ranks[b] or 99) end)
    local out=J.array();for _,name in ipairs(names) do out[#out+1]={title=name,items=groups[name]} end;return out
end
return M
