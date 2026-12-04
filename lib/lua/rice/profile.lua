local S,P,Paths,J=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.json')
local M={}
local function load(name,default)
    local ok,data=pcall(J.decode,S.read(Paths.data..'/'..name..'.json') or '')
    return ok and type(data)=='table' and data or default
end
local function save(name,data) S.mkdir(Paths.data);S.atomic(Paths.data..'/'..name..'.json',J.encode(data)..'\n') end
function M.todos(action,value)
    local lock=assert(S.lock('profile-todos',true));local rows=load('profile-todos',J.array())
    if action=='add' and value and value~='' then rows[#rows+1]={text=value,done=false}
    elseif action=='toggle' or action=='remove' then local n=tonumber(value);n=n and n+1
        if n and n==math.floor(n) and rows[n] then if action=='toggle' then rows[n].done=not rows[n].done else table.remove(rows,n) end end
    elseif action~='list' then error('Usage: profile-todos.lua list|add|toggle|remove [VALUE]',0) end
    if action~='list' then save('profile-todos',rows) end
    local labels={};for _,r in ipairs(rows) do labels[#labels+1]='['..(r.done and 'x' or ' ')..'] '..r.text end
    P.unlock(lock);return labels
end
function M.timer(action)
    local lock=assert(S.lock('profile-timer',true));local t=load('profile-timer',{running=false,elapsed=0,started_at=J.null});local now=os.time()
    if action=='reset' then t={running=false,elapsed=0,started_at=J.null}
    elseif action=='toggle' then
        if t.running then t.elapsed=(tonumber(t.elapsed) or 0)+math.max(0,now-(tonumber(t.started_at) or now));t.running=false;t.started_at=J.null
        else t.running=true;t.started_at=now end
    elseif action~='status' then error('Unknown timer action',0) end
    if action~='status' then save('profile-timer',t) end
    local seconds=math.floor(math.max(0,(tonumber(t.elapsed) or 0)+(t.running and now-(tonumber(t.started_at) or now) or 0)))
    P.unlock(lock);return string.format('%02d:%02d:%02d %s',seconds/3600,seconds/60%60,seconds%60,t.running and 'Pause' or 'Start')
end
function M.cpu_sample()
    local nums=S.words((S.read('/proc/stat') or ''):match('cpu%s+([^\n]+)'));local total=0
    for i=1,8 do total=total+(tonumber(nums[i]) or 0) end
    return total-(tonumber(nums[4]) or 0)-(tonumber(nums[5]) or 0),total
end
function M.stats()
    local b,t=M.cpu_sample();P.sleep(.1);local b2,t2=M.cpu_sample();local mem=S.fields('/proc/meminfo');local rows={}
    local function add(key,pct,label,unit) rows[#rows+1]={key=key,pct=math.floor(pct+.5),label=label,unit=unit} end
    local cpu=t2>t and S.clamp((b2-b)/(t2-t)*100,0,100) or 0;add('CPU',cpu,string.format('%.0f%%',cpu),'cpu')
    local function memory(key,total,free)
        total,free=total or 0,free or 0;if total<=0 then return end
        add(key,100*(total-free)/total,string.format('%.1fG/%.1fG',(total-free)/1048576,total/1048576),key:lower())
    end
    memory('RAM',mem.MemTotal,mem.MemAvailable)
    local awake=false
    for _,name in ipairs(P.list('/sys/class/drm')) do if name:match('^card%d+$') then local d='/sys/class/drm/'..name..'/device'
        if (S.read(d..'/uevent') or ''):find('DRIVER=nvidia',1,true) and S.trim(S.read(d..'/power/runtime_status'))~='suspended' then awake=true end
    end end
    if awake and S.which('nvidia-smi') then local out,rc=P.run({'nvidia-smi','--query-gpu=utilization.gpu','--format=csv,noheader,nounits'},{timeout=2});local gpu=tonumber(out:match('^%s*(%d+)'))
        if rc==0 and gpu then add('GPU',gpu,gpu..'%','gpu') end end
    memory('SWAP',mem.SwapTotal,mem.SwapFree)
    local hottest
    for _,name in ipairs(P.list('/sys/class/hwmon')) do local dir='/sys/class/hwmon/'..name
        for _,file in ipairs(P.list(dir)) do if file:match('^temp%d+_input$') then local temp=tonumber(S.read(dir..'/'..file));temp=temp and temp/1000
            if temp and temp>=0 and temp<200 then hottest=math.max(hottest or temp,temp) end end end
    end
    if hottest then add('TEMP',hottest,string.format('%.0f°C',hottest),'temp') end;return rows
end
function M.menu()
    local R=require('rice.rofi');local lock=R.toggle('profile');if not lock then return end
    while true do
        local rows={};for _,v in ipairs(M.stats()) do local cells=math.floor(S.clamp(v.pct,0,100)/10+.5);local color=v.pct>(v.unit=='temp' and 80 or 90) and '#ff0000' or '#ffffff'
            rows[#rows+1]={label=string.format('<span color="%s">%-4s %s%s %s</span>',color,v.key,string.rep('█',cells),string.rep('░',10-cells),v.label)} end
        rows[#rows+1]={label='---'}
        for i,label in ipairs(M.todos('list')) do rows[#rows+1]={label=S.markup(label),action='todo',index=i-1} end
        rows[#rows+1]={label='+ add todo',action='add'};rows[#rows+1]={label='---'}
        rows[#rows+1]={label='⏱  '..M.timer('status'),action='timer'};rows[#rows+1]={label='reset timer',action='reset'}
        local row,_,code=R.choose(rows,'profile','Profile',{'-markup-rows','-no-custom','-mesg',os.getenv('USER') or '', '-kb-custom-1','Alt+Return'})
        if not row then return end
        if row.action=='todo' then M.todos(code==10 and 'remove' or 'toggle',row.index)
        elseif code~=10 then
            if row.action=='add' then local text=R.input('profile','New todo');if text then M.todos('add',text) end
            elseif row.action=='timer' then M.timer('toggle') elseif row.action=='reset' then M.timer('reset') end
        end
    end
end
function M.calendar(offset)
    offset=assert(tonumber(offset or 0),'Calendar offset must be an integer');assert(offset==math.floor(offset))
    local today=os.date('*t');local first=os.time{year=today.year,month=today.month+offset,day=1,hour=12};local date=os.date('*t',first)
    local days=tonumber(os.date('%d',os.time{year=date.year,month=date.month+1,day=0,hour=12}));local lead=date.wday-1
    local count=math.ceil((lead+days)/7)*7;local weeks=J.array()
    for i=0,count-1 do if i%7==0 then weeks[#weeks+1]=J.array() end;local day=i-lead+1;local valid=day>=1 and day<=days
        local week=weeks[#weeks];week[#week+1]={d=valid and tostring(day) or '',today=valid and day==today.day and date.month==today.month and date.year==today.year}
    end
    return {label=os.date('%B %Y',first),weeks=weeks}
end
function M.calendar_action(action)
    local value=tonumber(S.state_get('calendar-offset','0')) or 0
    if action=='prev' then value=value-1 elseif action=='next' then value=value+1 elseif action=='reset' then value=0 else error('Unknown calendar action') end
    S.state_set('calendar-offset',value);S.checked({'eww','--config',Paths.eww,'update','cal_offset='..value,'cal_data='..J.encode(M.calendar(value))})
end
return M
