-- Shared artwork for the lock screen and Waybar's Spotify dropdown.
-- Hyprlock calls `image` once per second. Never do D-Bus/network work in
-- reload_cmd: it runs on the locker's render thread. A short-lived worker
-- atomically publishes a PNG; no daemon survives the lock screen.
local S,P,Paths=require('rice.system'),require('rice.posix'),require('rice.paths')
local M={}
local function run(args,timeout)
    local out,code=P.run(args,{timeout=timeout or 1});return S.trim(out),code
end
local function player(...)
    local args={'playerctl','-p','spotify'}
    for _,v in ipairs({...}) do args[#args+1]=v end
    return run(args)
end
function M.snapshot()
    local status,code=player('status')
    if code~=0 then
        -- Spotify can be open before it registers its MPRIS player.
        if select(2,run({'pgrep','-x','spotify'}))~=0 then return nil end
        return {status='Stopped',title='Spotify',artist='Choose a song to start listening',position=0,length=0}
    end
    local text=player('metadata','--format','{{xesam:title}}\n{{xesam:artist}}\n{{mpris:artUrl}}\n{{mpris:length}}')
    local title,artist,art,length=text:match('([^\n]*)\n([^\n]*)\n([^\n]*)\n([^\n]*)')
    local position=player('position')
    return {status=status,title=title and title~='' and title or 'Spotify',artist=artist or '',art=art or '',
        length=(tonumber(length) or 0)/1000000,position=tonumber(position) or 0,
        shuffle=player('shuffle')=='On',loop=player('loop')=='Track'}
end
local function escape(s)
    return tostring(s or ''):gsub('[%z\1-\8\11\12\14-\31]',''):gsub('&','&amp;'):gsub('<','&lt;'):gsub('>','&gt;'):gsub('"','&quot;'):gsub("'",'&apos;')
end
local function shorten(s,count)
    local out,n={},0
    for char in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        n=n+1;if n>count then return table.concat(out)..'…' end;out[#out+1]=char
    end
    return table.concat(out)
end
local function clock(n) n=math.floor(math.max(0,n));return string.format('%d:%02d',math.floor(n/60),n%60) end
function M.dominant_color(rgb)
    -- Quantize a tiny thumbnail, preferring its prominent colored regions to
    -- black borders or white lettering. Grayscale covers still get a palette.
    local buckets={}
    for i=1,#rgb-2,3 do
        local r,g,b=rgb:byte(i,i+2)
        local key=math.floor(r/32)*64+math.floor(g/32)*8+math.floor(b/32)
        local bucket=buckets[key] or {r=0,g=0,b=0,n=0,score=0};buckets[key]=bucket
        local hi,lo=math.max(r,g,b),math.min(r,g,b)
        local saturation=hi>0 and (hi-lo)/hi or 0
        local weight=saturation>.15 and hi>32 and 3+saturation*3 or .2
        bucket.r=bucket.r+r;bucket.g=bucket.g+g;bucket.b=bucket.b+b
        bucket.n=bucket.n+1;bucket.score=bucket.score+weight
    end
    local best,best_key
    for key,bucket in pairs(buckets) do
        if not best or bucket.score>best.score or bucket.score==best.score and key<best_key then best,best_key=bucket,key end
    end
    if not best then return '#000000' end
    return string.format('#%02x%02x%02x',math.floor(best.r/best.n+.5),math.floor(best.g/best.n+.5),math.floor(best.b/best.n+.5))
end
function M.icon_color(color)
    local function linear(hex)
        local c=tonumber(hex,16)/255;return c<=.04045 and c/12.92 or ((c+.055)/1.055)^2.4
    end
    local luminance=.2126*linear(color:sub(2,3))+.7152*linear(color:sub(4,5))+.0722*linear(color:sub(6,7))
    return luminance>.179 and '#000000' or '#ffffff'
end
function M.svg(state,art,square_top,accent)
    local height=square_top and 270 or 312
    local svg={string.format('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="600" height="%d" viewBox="0 0 600 %d">',height,height)}
    if not state and square_top then
        state={title='No music playing',artist='Open Spotify to choose a song',status='Stopped',length=0,position=0}
    end
    if not state then return svg[1]..'</svg>' end
    local button,icon='#efdcff','#271037'
    if square_top then
        button=art and art~='' and state.status~='Stopped' and accent and accent:match('^#%x%x%x%x%x%x$') or '#000000'
        icon=M.icon_color(button)
    end
    local function add(s) svg[#svg+1]=s end
    local function text(x,y,size,value,color,weight)
        add(string.format('<text x="%d" y="%d" font-family="Noto Sans, sans-serif" font-size="%d" font-weight="%s" fill="%s">%s</text>',x,y,size,weight or '400',color or '#ffffff',escape(value)))
    end
    local outline=square_top and '<path d="M0 0 H600 V242 A28 28 0 0 1 572 270 H28 A28 28 0 0 1 0 242 Z"/>'
        or '<rect width="600" height="312" rx="28"/>'
    add('<defs><clipPath id="card">'..outline..'</clipPath><clipPath id="text"><rect x="28" y="135" width="438" height="82"/></clipPath><linearGradient id="shade" x2="0" y2="1"><stop stop-color="#000000" stop-opacity=".38"/><stop offset="1" stop-color="#000000" stop-opacity=".8"/></linearGradient></defs><g clip-path="url(#card)"><rect width="600" height="312" fill="#15121a"/>')
    if art and art~='' then add('<image width="600" height="'..height..'" preserveAspectRatio="xMidYMid slice" xlink:href="data:image/jpeg;base64,'..art..'"/>') end
    add('<rect width="600" height="'..height..'" fill="url(#shade)"/>')
    -- The docked Waybar variant omits the lock screen's branding row.
    if not square_top then
        -- Spotify mark, with the lavender treatment from the reference.
        add('<circle cx="46" cy="46" r="19" fill="#efdcff"/><g stroke="#241231" stroke-linecap="round" fill="none"><path d="M34 41 Q46 36 58 42" stroke-width="3.3"/><path d="M35 47 Q46 42 56 48" stroke-width="3"/><path d="M37 53 Q46 49 54 54" stroke-width="2.6"/></g>')
        add('<rect x="429" y="27" width="144" height="42" rx="21" fill="#efdcff"/><g stroke="#241231" fill="none" stroke-width="1.8"><rect x="444" y="39" width="16" height="12" rx="1"/><path d="M442 54 H462"/></g>')
        text(470,55,19,'archlinux','#241231')
    end
    -- Center the remaining content after removing the popup's branding row.
    add(square_top and '<g transform="translate(0 -80)">' or '<g>')
    add('<g clip-path="url(#text)">')
    text(28,169,28,shorten(state.title,25),nil,'600')
    text(28,205,22,shorten(state.artist,32),'#eeeeee')
    add('</g>')
    -- A compact popup button, scaled about its center; lock-screen size stays 82px.
    add(square_top and '<g transform="translate(531 172) scale(0.7317073171) translate(-531 -172)">' or '<g>')
    add('<rect x="490" y="131" width="82" height="82" rx="27" fill="'..button..'"/>')
    if state.status=='Playing' then add('<path d="M521 160 V184 M539 160 V184" stroke="'..icon..'" stroke-width="7"/>')
    else add('<path d="M523 157 L546 172 L523 187 Z" fill="'..icon..'"/>') end
    add('</g>')
    local progress=state.length>0 and S.clamp(state.position/state.length,0,1) or 0
    local x=102+progress*250
    add(string.format('<g stroke-linecap="round"><path d="M102 276 H352" stroke="#ffffff" stroke-opacity=".35" stroke-width="3"/><path d="M102 276 H%.2f" stroke="#ffffff" stroke-width="3"/><path d="M%.2f 267 V285" stroke="#ffffff" stroke-width="6"/></g>',x,x))
    text(102,261,10,clock(state.position),'#dddddd');text(323,261,10,clock(state.length),'#dddddd')
    add('<g stroke="#ffffff" stroke-width="2.8" fill="none"><path d="M29 267 V285 M46 267 L33 276 L46 285 Z"/><path d="M425 267 V285 M408 267 L421 276 L408 285 Z"/></g>')
    add('<g stroke="'..(state.shuffle and '#efdcff' or '#ffffff')..'" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round" fill="none"><path d="M476 268 C486 268 486 284 497 284 M493 280 L497 284 L493 288 M476 284 C486 284 486 268 497 268 M493 264 L497 268 L493 272"/></g>')
    add('<g stroke="'..(state.loop and '#efdcff' or '#ffffff')..'" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round" fill="none"><path d="M543 277 V272 Q543 267 548 267 H562 L558 263 M562 267 L558 271 M565 275 V280 Q565 285 560 285 H546 L550 289 M546 285 L550 281"/></g>')
    if state.shuffle then add('<circle cx="487" cy="297" r="2" fill="#efdcff"/>') end
    if state.loop then text(551,280,11,'1','#efdcff') end
    add('</g></g></svg>');return table.concat(svg)
end
local function directory() return Paths.run..'/lockscreen-spotify' end
function M.art(state,dir)
    local url=state and state.art or ''
    if url=='' then return nil end
    if S.read(dir..'/art-url')==url then return S.read(dir..'/art-base64') end
    -- Only fetch public Spotify artwork. Never pass arbitrary metadata to a shell
    -- or allow an MPRIS URL to request local files/private network endpoints.
    if not url:match('^https://i%.scdn%.co/image/[%w]+$') then return nil end
    local failed=S.read(dir..'/art-failed') or ''
    local when,previous=failed:match('^(%d+)\n(.*)$')
    if previous==url and os.time()-tonumber(when)<60 then return nil end
    local bytes,code=P.run({'curl','-fsS','--max-time','2','--max-filesize','5242880',url},{timeout=3})
    if code~=0 then S.atomic(dir..'/art-failed',os.time()..'\n'..url);return nil end
    local encoded,rc=P.run({'base64','-w0'},{input=bytes,timeout=1})
    if rc~=0 then return nil end
    S.atomic(dir..'/art-base64',encoded);S.atomic(dir..'/art-url',url)
    return encoded
end
function M.art_color(state,art,dir)
    if not art or not state or state.status=='Stopped' then return '#000000' end
    local url=state.art or ''
    local cached=S.read(dir..'/accent')
    if S.read(dir..'/accent-url')==url and cached and cached:match('^#%x%x%x%x%x%x$') then return cached end
    local bytes,code=P.run({'base64','-d'},{input=art,timeout=1})
    local color='#000000'
    if code==0 then
        local rgb,rc=P.run({'ffmpeg','-v','error','-threads','1','-filter_threads','1','-f','image2pipe','-i','pipe:0',
            '-vf','scale=32:32:flags=area','-frames:v','1','-f','rawvideo','-pix_fmt','rgb24','pipe:1'},{input=bytes,timeout=3})
        if rc==0 and #rgb==32*32*3 then color=M.dominant_color(rgb) end
    end
    -- One extraction per cover, shared across the one-second render updates.
    S.atomic(dir..'/accent',color);S.atomic(dir..'/accent-url',url)
    return color
end
function M.render(state,art,target,square_top,accent)
    local _,code=P.run({'rsvg-convert','--output',target..'.tmp'},{input=M.svg(state,art,square_top,accent),timeout=3})
    assert(code==0,'Cannot render Spotify card (install librsvg)')
    assert(os.rename(target..'.tmp',target))
end
function M.update(square_top)
    local dir=directory();S.mkdir(dir);local lock=P.lock(dir..'/update.lock');if not lock then return end
    local target=dir..(square_top and '/dropdown.png' or '/card.png')
    local state=M.snapshot()
    local function publish(art)
        local accent=square_top and M.art_color(state,art,dir) or nil
        M.render(state,art,target,square_top,accent)
    end
    -- Publish new metadata immediately, then improve it with artwork. A stalled
    -- image download must never keep the previous song/closed player visible.
    local cached=state and state.art and S.read(dir..'/art-url')==state.art and S.read(dir..'/art-base64') or nil
    publish(cached)
    if state and not cached then local art=M.art(state,dir);if art then publish(art) end end
    P.unlock(lock)
end
function M.action(action)
    if action=='image' then
        local dir=directory();S.mkdir(dir)
        P.detach({'luajit',Paths.scripts..'/lockscreen-spotify.lua','update'})
        local stat=P.stat(dir..'/card.png')
        -- A previous lock may have left an old card behind. Start transparent
        -- until the first fresh snapshot has been published.
        print(stat and os.time()-stat.mtime<5 and dir..'/card.png' or Paths.apps..'/hyprlock/transparent.png')
    elseif action=='update' then M.update()
    elseif action=='render' then
        -- Quickshell runs this asynchronously while the dropdown is visible.
        M.update(true);print(directory()..'/dropdown.png')
    elseif action=='play-pause' or action=='previous' or action=='next' then player(action)
    elseif action=='shuffle' then player('shuffle','Toggle')
    elseif action=='loop' then player('loop',player('loop')=='Track' and 'None' or 'Track')
    else error('Unknown lock-screen media action') end
end
return M
