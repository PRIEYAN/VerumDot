local S,P,Paths,J=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.json')
local M={}
function M.menu()
    local R=require('rice.rofi');local lock=R.toggle('spotify');if not lock then return end
    local player=os.getenv('PLAYER_NAME') or 'spotify'
    local function get(...) local args={'playerctl','-p',player};for _,v in ipairs({...}) do args[#args+1]=v end;return S.run(args) end
    local status,rc=get('status');if rc~=0 then R.choose({'Close'},'spotify','',{'-mesg','Nothing playing','-no-custom'});return end
    local position=tonumber((get('position'))) or 0;local length=(tonumber((get('metadata','mpris:length'))) or 0)/1000000
    local function duration(seconds) return string.format('%d:%02d',seconds/60,seconds%60) end
    local filled=length>0 and math.floor(S.clamp(position/length,0,1)*20+.5) or 0
    local info='<b>'..S.markup(get('metadata','xesam:title'))..'</b>\n'..S.markup(get('metadata','xesam:artist'))..'\n'..string.rep('━',filled)..string.rep('─',20-filled)..'\n'..duration(position)..'              -'..duration(math.max(0,length-position))
    local extras={'-markup-rows','-mesg',info,'-selected-row','1','-no-custom'}
    local art=get('metadata','mpris:artUrl');local file
    if art:match('^file://') then file=art:sub(8):gsub('%%(%x%x)',function(h) return string.char(tonumber(h,16)) end)
    elseif art:match('^https?://') then
        S.mkdir(Paths.cache);local target=Paths.cache..'/spotify-art';local out,code=P.run({'curl','-fLsS','--max-time','5',art},{timeout=6})
        if code==0 and #out>0 then S.atomic(target,out);file=target end
    end
    if file then extras[#extras+1]='-theme-str';extras[#extras+1]='icon { filename: '..string.format('%q',file)..'; }' end
    local rows={{label=J.utf8(0xf04ae),key='previous'},{label=J.utf8(status=='Playing' and 0xf03e4 or 0xf040a),key='play-pause'},{label=J.utf8(0xf04ad),key='next'}}
    local row=R.choose(rows,'spotify','',extras);if row then get(row.key);S.refresh('spotify') end
end
return M
