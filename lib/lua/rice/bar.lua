local S,P,J,H,Paths=require('rice.system'),require('rice.posix'),require('rice.json'),require('rice.hypr'),require('rice.paths')
local Icons=require('rice.appicons')
local M={}
local function module(text,tooltip,class,percentage)
    local value={text=text,tooltip=tooltip or ''};if class then value.class=J.array({class}) end;if percentage then value.percentage=percentage end;return value
end
function M.app_info()
    local ok,window=pcall(H.query,'activewindow');if not ok or not window.class then return module('● No app','No active window') end
    local title=window.title or window.class or 'No title';local chars={};for c in title:gmatch('[%z\1-\127\194-\244][\128-\191]*') do chars[#chars+1]=c end
    local label=#chars>30 and table.concat(chars,'',1,27)..'...' or title
    return module(Icons.for_class(window.class)..' '..S.markup(label),S.markup(title))
end
function M.clock()
    local last='';local special=false
    H.events(function(event)
        if event and (event:match('^initial') or event:find('activespecial',1,true) or event:find('focusedmon',1,true) or event:find('monitoradded',1,true)) then
            local ok,monitor=pcall(H.focused);if ok then special=(monitor.specialWorkspace or {}).name=='special:hidden' end
        end
        local value=module(os.date('%a %d %b  %H:%M'),os.date('%A, %d %B %Y  ·  %H:%M'),special and 'hidden-ws' or nil)
        local encoded=J.encode(value);if encoded~=last then S.emit(value);last=encoded end
    end,1000)
end
function M.workspace(id)
    id=assert(tonumber(id),'Workspace number is required');local last,active,top,exists='',nil,nil,id<=9
    local function emit()
        local value=module(exists and (top and Icons.for_class(top.class or top.initialClass) or tostring(id)) or '',
            top and S.markup(top.title or top.initialTitle or top.class or '') or 'Workspace '..id,active==id and 'active' or 'inactive')
        local encoded=J.encode(value);if last~=encoded then S.emit(value);last=encoded end
    end
    local function refresh()
        if id>9 then exists=false;for _,workspace in ipairs(H.query('workspaces')) do if workspace.id==id then exists=true end end end
        top=nil;for _,client in ipairs(H.query('clients')) do
            if (client.workspace or {}).id==id and (not top or tostring(client.address)<tostring(top.address)) then top=client end
        end;emit()
    end
    H.events(function(line)
        if not line then return end
        local event,data=line:match('^(.-)>>(.*)$');if not event then return end
        local ok=pcall(function()
            if event=='initial' then active=(H.focused().activeWorkspace or {}).id;refresh()
            elseif event=='workspacev2' or event=='workspace' then active=tonumber(data:match('^[^,]+'));emit()
            elseif event=='focusedmon' or event=='focusedmonv2' then active=tonumber(data:match(',([^,]+)'));emit()
            elseif event=='createworkspacev2' or event=='destroyworkspacev2' then if id>9 and tonumber(data:match('^[^,]+'))==id then refresh() end
            elseif event=='closewindow' or event=='windowtitlev2' then if top and tostring(top.address):gsub('^0x','')==data:match('^[^,]+') then refresh() end
            elseif event=='openwindow' or event=='movewindowv2' then refresh() end
        end)
        if not ok then emit() end
    end)
end
function M.volume()
    local hw=require('rice.hardware');local ok,volume=pcall(hw.volume)
    if not ok then return module(J.utf8(0xF075F)..' n/a','Audio sink is unavailable','unavailable') end
    local muted=hw.muted(false)
    return module(J.utf8(muted and 0xF075F or 0xF057E)..' '..volume..'%',muted and 'Click to unmute · scroll to change volume' or 'Click to toggle mute · scroll to change volume',muted and 'muted' or nil,volume)
end
function M.mic()
    local muted=require('rice.hardware').muted(true)
    return module(J.utf8(muted and 0xF131 or 0xF130),muted and 'Microphone muted — click to unmute' or 'Microphone live — click to mute',muted and 'muted' or nil)
end
function M.brightness()
    local hw=require('rice.hardware');local _,eye=hw.eye_intensity();local boost=hw.boost();local value=boost>1 and math.floor(boost*100+.5) or hw.brightness()
    local icon=boost>1 and '⚡' or J.utf8(0xF185)
    if eye then icon='<span foreground="#ffd60a" alpha="95%">'..icon..'</span>' end
    local result=module(icon..' '..value..'%',boost>1 and 'Software boost active · '..value..'%' or 'Scroll to adjust brightness',nil,value)
    local classes=J.array();if boost>1 then classes[#classes+1]='boosted' end;if eye then classes[#classes+1]='eye-comfort' end;if #classes>0 then result.class=classes end
    return result
end
function M.watch_volume()
    local last='';S.watch({{args={'stdbuf','-oL','pactl','subscribe'},filter=function(line) return line:find('on sink',1,true) end}},function()
        local value=M.volume();local encoded=J.encode(value);if encoded~=last then S.emit(value);last=encoded end
    end)
end
function M.watch_brightness()
    S.mkdir(Paths.state);local last=''
    S.watch({{args={'stdbuf','-oL','udevadm','monitor','--udev','--subsystem-match=backlight'},filter=function(line) return line:find(' change ',1,true) end},
        {args={'inotifywait','-q','-m','-e','close_write,moved_to,delete,create','--format','x',Paths.state}}},function()
        local value=M.brightness();local encoded=J.encode(value);if encoded~=last then S.emit(value);last=encoded end
    end)
end
function M.spotify(action)
    local D=require('rice.desktop');local player=os.getenv('PLAYER_NAME') or 'spotify'
    if action=='menu' then assert(D.toggle('spotify','spotify'),'Media card unavailable');return end
    if action=='toggle' then S.checked({'playerctl','-p',player,'play-pause'});S.refresh('spotify');return end
    local status,code=S.run({'playerctl','-p',player,'status'});if code~=0 or status=='Stopped' then return module('','Spotify: not playing') end
    local title=S.run({'playerctl','-p',player,'metadata','xesam:title'});local artist=S.run({'playerctl','-p',player,'metadata','xesam:artist'})
    return module((status=='Paused' and J.utf8(0xF03E4) or '')..'  '..S.markup(title)..' — '..S.markup(artist),S.markup(status..': '..title..' — '..artist),status:lower())
end
function M.stay_awake(action)
    local D=require('rice.desktop')
    if action=='toggle' then if select(2,D.call('controlcenter','controlcenter','toggleStayAwake'))~=0 then D.start('controlcenter','controlcenter','toggleStayAwake') end;return end
    local value=D.call('controlcenter','controlcenter','isStayAwake')
    return value=='true' and module('󰅶','Staying awake — click to allow sleep','activated') or value=='false' and module('󰒲','Normal — click to keep the PC awake','deactivated') or module('󰒲','Stay Awake unavailable — click to start Control Centre','unavailable')
end
return M
