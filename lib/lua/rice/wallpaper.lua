local S,P,Paths=require('rice.system'),require('rice.posix'),require('rice.paths')
local M={}
local function resolve(image) return S.exists(image or '') and not image:match('^/usr/share/hypr/') and image or Paths.wallpaper_default end
function M.current() return resolve(S.state_get('wallpaper',Paths.wallpaper_default)) end
function M.lock_current() local image=S.state_get('wallpaper-lock','');return image~='' and S.exists(image) and image or M.current() end
function M.list()
    local files={};for _,name in ipairs(P.list(Paths.wallpapers)) do if name:lower():match('%.jpe?g$') or name:lower():match('%.png$') or name:lower():match('%.webp$') then
        local file=Paths.wallpapers..'/'..name;local st=P.stat(file);if st and math.floor(st.mode/4096)%16==8 then files[#files+1]=file end end end
    table.sort(files);return files
end
local function link(image,target) S.mkdir(S.dirname(target));S.checked({'ln','-sfn','--',image,target}) end
local function push(image,transition)
    S.checked({'awww','img',image,'--resize','crop','--transition-type',transition or 'random','--transition-duration','0.7','--transition-fps','60','--transition-bezier','.22,1,.36,1'})
end
function M.set(image,lock)
    image=resolve(assert(image,'An image path is required'));S.state_set(lock and 'wallpaper-lock' or 'wallpaper',image)
    link(image,lock and Paths.lock_wallpaper or Paths.wallpaper)
    if not lock then if not S.exists(Paths.state..'/wallpaper-lock') then link(image,Paths.lock_wallpaper) end;push(image) end
end
function M.init()
    if select(2,S.run({'awww','query'}))~=0 then
        if select(2,S.run({'pgrep','-x','awww-daemon'}))~=0 then P.detach({'awww-daemon'}) end
        local ready=false;for _=1,50 do if select(2,S.run({'awww','query'}))==0 then ready=true;break end;P.sleep(.1) end;assert(ready,'awww-daemon did not come up in time')
    end
    local image=M.current();S.state_set('wallpaper',image);link(image,Paths.wallpaper);push(image,'none');link(M.lock_current(),Paths.lock_wallpaper)
end
function M.pick(lock)
    local rows={};for _,file in ipairs(M.list()) do rows[#rows+1]={key=file,label=S.basename(file)..'\0icon\x1f'..file} end
    local row=require('rice.rofi').choose(rows,'wallpaper',lock and 'Lock Wallpaper' or 'Wallpaper',{'-show-icons','-no-custom'})
    if row then M.set(row.key,lock) end
end
return M
