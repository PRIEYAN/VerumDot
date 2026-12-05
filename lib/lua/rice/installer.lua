-- Installer plans are data. Dry runs never create files, fetch, or invoke sudo.
local S,P,Paths,J=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.json')
local M={}
local groups={core='hyprland awww hypridle hyprlock librsvg hyprcursor xdg-desktop-portal-hyprland xdg-desktop-portal-gtk waybar rofi quickshell mako jq inotify-tools curl rsync git lua luajit libnotify xdg-utils qt6-declarative qt6-svg qt6-wayland qt6-multimedia qt6-multimedia-ffmpeg qt6-imageformats hyprpolkitagent networkmanager bluez bluez-utils pipewire pipewire-pulse wireplumber upower brightnessctl wtype wl-clipboard unzip ffmpeg gcc pkgconf at-spi2-core qrencode',
 audio='pipewire pipewire-pulse pipewire-alsa wireplumber pamixer playerctl',shot='grim slurp swappy wl-clipboard',net='networkmanager network-manager-applet bluez bluez-utils blueman',power='brightnessctl power-profiles-daemon upower hyprsunset cpupower lm_sensors',theme='kvantum kvantum-qt5 qt5ct qt6ct',fonts='ttf-jetbrains-mono-nerd ttf-iosevka-nerd ttf-nerd-fonts-symbols noto-fonts noto-fonts-emoji inter-font',apps='',aur='',legacy=''}
groups.core=groups.core..' dnsmasq'
local aur_groups={aur='spotify kora-icon-theme',legacy='eww'}
local choices={PICK_TERM={kitty='kitty',alacritty='alacritty',foot='foot',wezterm='wezterm',ghostty='ghostty'},PICK_BROWSER={firefox='firefox',chromium='chromium',brave='aur:brave-bin',['zen-browser']='aur:zen-browser-bin'},PICK_FILES={nautilus='nautilus',thunar='thunar tumbler',dolphin='dolphin',nemo='nemo'},PICK_EDITOR={code='aur:visual-studio-code-bin',nvim='neovim ripgrep fd',zed='zed',none=''}}
local flags={['--no-nvim']='DO_NVIM',['--no-services']='DO_SERVICES',['--no-lid']='DO_LID',['--no-theme']='DO_THEME'}
local function unique(items) local out,seen=J.array(),{};for _,item in ipairs(items) do if item~='' and not seen[item] then out[#out+1]=item;seen[item]=true end end;return out end
local function contains(items,value) for _,item in ipairs(items) do if item==value then return true end end;return false end
local function append(items,more) for _,value in ipairs(more) do items[#items+1]=value end end
function M.defaults()
    return {mode='wizard',packages=true,config=true,dry=false,list=false,profile={SEL_GROUPS=J.array({'audio','shot','net','power','theme','fonts','apps','aur'}),EXTRA_PKGS=J.array(),PICK_TERM='kitty',PICK_BROWSER='firefox',PICK_FILES='nautilus',PICK_EDITOR='code',PICK_MONITOR='',PICK_SCALE='1.0',WALLPAPER_DIR=Paths.home..'/Pictures/Wallpapers',DO_LID='1',DO_THEME='1',DO_SERVICES='1',DO_NVIM='1',NO_AUR='0'},voice_key='XF86Launch2',voice_mode='hold'}
end
function M.parse(args,options)
    local o=options or M.defaults()
    for _,arg in ipairs(args) do
        if arg=='--auto' or arg=='-y' or arg=='--yes' then o.mode='auto'
        elseif arg=='--config' or arg=='--config-only' then o.mode='config';o.packages=false;o.config=true
        elseif arg=='--packages' or arg=='--packages-only' then o.mode='packages';o.packages=true;o.config=false
        elseif arg=='--update' then o.mode='update';o.packages=true;o.config=true
        elseif arg=='--dry-run' or arg=='-n' then o.dry=true elseif arg=='--list-packages' then o.list=true
        elseif flags[arg] then o.profile[flags[arg]]='0' elseif arg=='--no-aur' then o.profile.NO_AUR='1'
        elseif arg=='--help' or arg=='-h' then o.help=true elseif arg~='--no-color' and arg~='--no-anim' then error('Unknown flag: '..arg,0) end
    end;return o
end
function M.packages(profile)
    local repo,aur=S.words(groups.core),{}
    for _,group in ipairs(profile.SEL_GROUPS) do assert(groups[group],'Unknown package group: '..tostring(group));append(repo,S.words(groups[group]));append(aur,S.words(aur_groups[group] or '')) end
    if contains(profile.SEL_GROUPS,'apps') then for _,key in ipairs({'PICK_TERM','PICK_BROWSER','PICK_FILES','PICK_EDITOR'}) do
        for _,pkg in ipairs(S.words(choices[key][profile[key]] or '')) do if pkg:sub(1,4)=='aur:' then aur[#aur+1]=pkg:sub(5) else repo[#repo+1]=pkg end end
    end end
    if profile.DO_NVIM=='1' then append(repo,{'neovim','ripgrep','fd','unzip'}) end;append(repo,profile.EXTRA_PKGS)
    if profile.NO_AUR=='1' then aur={};if profile.PICK_EDITOR=='code' then profile.PICK_EDITOR='none' end
        assert(profile.PICK_BROWSER~='brave' and profile.PICK_BROWSER~='zen-browser','Selected browser requires AUR; choose Firefox/Chromium or omit --no-aur') end
    return unique(repo),unique(aur)
end
function M.services(profile)
    local services=J.array({'user:pipewire','user:pipewire-pulse','user:wireplumber'})
    if contains(profile.SEL_GROUPS,'power') then services[#services+1]='system:power-profiles-daemon' end
    if contains(profile.SEL_GROUPS,'net') then append(services,{'system:NetworkManager','system:bluetooth'}) end;return services
end
function M.read_manifest(file)
    local text=S.read(file);if not text then return {packages=J.array(),services=J.array(),profile={}} end
    local data=J.decode(text);assert(data.version==1 and type(data.profile)=='table','Invalid install record version/profile')
    for key,value in pairs(data.profile) do
        if key=='SEL_GROUPS' or key=='EXTRA_PKGS' then assert(type(value)=='table','Invalid profile array');for _,entry in ipairs(value) do assert(type(entry)=='string' and entry:match('^[%w@._+%-]+$') and entry:sub(1,1)~='-','Invalid profile entry') end
        else assert(type(value)=='string' and not value:find('[\n\t%z]'),'Invalid profile value') end
        if key:match('^DO_') or key=='NO_AUR' then assert(value=='0' or value=='1','Invalid boolean in install record') end
    end
    for _,field in ipairs({'packages','services'}) do assert(type(data[field])=='table','Missing manifest entries')
        for _,entry in ipairs(data[field]) do assert(type(entry)=='string','Invalid manifest entry');local value=entry
            if field=='services' then local scope;scope,value=entry:match('^(%a+):(.+)$');assert(scope=='user' or scope=='system','Invalid service scope') end
            assert(value and value:match('^[%w@._+%-]+$') and value:sub(1,1)~='-','Invalid manifest entry')
        end
    end;return data
end
function M.literal(text)
    text=S.trim(text);local quote=text:sub(1,1);if quote~='"' and quote~="'" then return end
    local i=2;while i<=#text do local c=text:sub(i,i)
        if c=='\\' then i=i+2 elseif c==quote then if i~=#text then return end;local f=loadstring('return '..text);if not f then return end;setfenv(f,{});local ok,value=pcall(f);if ok and type(value)=='string' and not value:find('[\n\t%z]') then return value end;return
        else i=i+1 end
    end
end
function M.settings(text)
    local data={};for _,line in ipairs(S.lines(text)) do local key,value=line:match('^%s*([%a_][%w_]*)%s*=%s*(.-),%s*%-%-')
        if not key then key,value=line:match('^%s*([%a_][%w_]*)%s*=%s*(.-),%s*$') end
        if key then data[key]={line=line,value=M.literal(value)} end
    end;return data
end
function M.merge_settings(old,new)
    local settings=M.settings(old);local lines={};for line in (new..(new:sub(-1)=='\n' and '' or '\n')):gmatch('(.-)\n') do
        local key=line:match('^%s*([%a_][%w_]*)%s*=');lines[#lines+1]=settings[key] and settings[key].line or line
    end;return table.concat(lines,'\n')..'\n'
end
function M.adopt(profile,text)
    local settings=M.settings(text)
    for key,pick in pairs({terminal='PICK_TERM',browser='PICK_BROWSER',files='PICK_FILES',editor='PICK_EDITOR'}) do local value=settings[key] and settings[key].value
        if value then local words=S.words(value);local command=S.basename(words[1] or 'none'):gsub('^["\']',''):gsub('["\']$','')
            if key=='editor' then if contains(words,'nvim') then command='nvim' elseif command=='zeditor' then command='zed' end end
            profile[pick]=choices[pick][command] and command or 'none'
        end
    end
    for key,pick in pairs({monitor_output='PICK_MONITOR',monitor_scale='PICK_SCALE',wallpaper_dir='WALLPAPER_DIR'}) do if settings[key] and settings[key].value then profile[pick]=settings[key].value end end
end
local function prompt(label,default)
    io.write(label,' [',default or '',']: ');io.stdout:flush();local answer=io.read('*l');assert(answer,'Interactive setup needs a terminal; use --auto or --dry-run');return answer=='' and default or answer
end
local function yes(label,default) return prompt(label..' (y/n)',default and 'y' or 'n'):lower():sub(1,1)=='y' end
local function select_one(label,options,default)
    print(label);for i,value in ipairs(options) do print('  '..i..') '..value) end
    while true do local index=tonumber(prompt('Choose',tostring(default or 1)));if index and options[index] then return options[index] end end
end
function M.monitors()
    local names={};local ok,monitors=pcall(require('rice.hypr').query,'monitors');if ok then for _,monitor in ipairs(monitors) do names[#names+1]=monitor.name end end
    for _,name in ipairs(P.list('/sys/class/drm')) do if S.trim(S.read('/sys/class/drm/'..name..'/status'))=='connected' then names[#names+1]=name:gsub('^card%d+%-','') end end
    return unique(names)
end
function M.backup(file,stamp)
    if not P.stat(file,false) then return end
    local backup=file..'.bak.'..stamp;local n=0;while P.stat(backup,false) do n=n+1;backup=file..'.bak.'..stamp..'.'..n end
    assert(os.rename(file,backup),'Cannot back up '..file);print('Backed up '..file..' → '..backup);return backup
end
function M.link(source,target,stamp)
    assert(S.exists(source),'Missing config source: '..source);if P.readlink(target)==source then return end
    S.mkdir(S.dirname(target));M.backup(target,stamp);S.checked({'ln','-s','--',source,target})
end
function M.verify()
    assert(S.which('qs') and S.which('luajit'),'Quickshell and LuaJIT are required; run setup.lua --packages first')
    S.checked({'qs','--version'});local tmp=S.checked({'mktemp','-d'})
    S.write(tmp..'/shell.qml',[[import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
Timer { interval: 1; running: true; onTriggered: Qt.exit(0) }
]])
    local out,code,err=P.run({'qs','-p',tmp,'--no-color'},{timeout=15,env={QT_QPA_PLATFORM='offscreen',QT_QUICK_BACKEND='software'}});S.run({'rm','-rf','--',tmp})
    assert(code==0,'Quickshell module check failed: '..out..err)
end
local function run(args,options)
    print('→ '..S.command(args));local out,code,err=P.run(args,options or {inherit=true});assert(code==0,err~='' and err or out~='' and out or 'Command failed');return out
end
function M.install_packages(o)
    local repo,aur={},{}
    for _,pair in ipairs({{o.repo,repo},{o.aur,aur}}) do for _,pkg in ipairs(pair[1]) do if o.mode~='update' or select(2,S.run({'pacman','-Qq',pkg}))~=0 then pair[2][#pair[2]+1]=pkg end end end
    if #repo==0 and #aur==0 then print('All selected dependencies are installed.');return end
    local args={'sudo','pacman','-Syu','--needed'};if o.mode~='update' then args[#args+1]='--noconfirm' end;append(args,repo);run(args)
    if #aur>0 then
        local helper=S.which('yay') or S.which('paru')
        if not helper then
            assert(o.allow_helper~=false,'Install yay/paru or use --no-aur');run({'sudo','pacman','-S','--needed','--noconfirm','base-devel','git'})
            local tmp=S.checked({'mktemp','-d'});local ok,err=pcall(function()
                run({'git','clone','--depth','1','https://aur.archlinux.org/yay-bin.git',tmp..'/yay-bin'})
                run({'makepkg','-si','--noconfirm'},{inherit=true,cwd=tmp..'/yay-bin'})
            end);S.run({'rm','-rf','--',tmp});assert(ok,err);helper=assert(S.which('yay'),'yay bootstrap failed')
        end
        for _,pkg in ipairs(aur) do local command={helper,'-S','--needed'};if o.mode~='update' then command[#command+1]='--noconfirm' end;command[#command+1]=pkg;run(command) end
    end
end
function M.deploy(o)
    local target=o.target
    local existing=select(2,S.run({'realpath','-e',target}))==0 and S.checked({'realpath',target}) or nil
    if existing~=Paths.root then
        assert(Paths.root:sub(1,#target+1)~=target..'/','Source is inside the deployment target')
        M.backup(target,o.stamp);S.mkdir(target)
        run({'rsync','-a','--exclude=.git','--exclude=current-wallpaper','--exclude=lock-wallpaper','--exclude=*.bak.*',Paths.root..'/',target..'/'})
    end
    local function link(src,dst) M.link(target..'/'..src,Paths.config..'/'..dst,o.stamp) end
    for _,name in ipairs({'config','config.jsonc'}) do link('apps/waybar/config.jsonc','waybar/'..name) end
    link('apps/waybar/style.css','waybar/style.css');link('apps/waybar/scripts','waybar/scripts')
    for _,app in ipairs({'hypridle','hyprlock'}) do link('apps/'..app..'/'..app..'.conf',app..'/'..app..'.conf') end
    link('apps/mako/config','mako/config');link('apps/rofi/config.rasi','rofi/config.rasi')
    for _,surface in ipairs({'desktop','launcher','controlcenter','spotify','keybinds','calendar','processes','voice'}) do
        local shared=target..'/apps/quickshell/'..surface..'/shared'
        if P.readlink(shared)~='../shared' then M.backup(shared,o.stamp);S.checked({'ln','-s','../shared',shared}) end
        assert(S.exists(shared..'/Theme.qml'),'Shared QML missing');link('apps/quickshell/'..surface,'quickshell/'..surface)
    end
    for name,surface in pairs({LauncherPanel='launcher',SpotifyPanel='spotify',ControlCenterPanel='controlcenter',KeybindsPanel='keybinds',CalendarPanel='calendar',ProcessesPanel='processes'}) do
        local file=target..'/apps/quickshell/desktop/'..name..'.qml';local source='../'..surface..'/shell.qml'
        if P.readlink(file)~=source then M.backup(file,o.stamp);S.checked({'ln','-s',source,file}) end
    end
    if o.profile.PICK_TERM=='kitty' or S.which('kitty') then link('apps/kitty/kitty.conf','kitty/kitty.conf') end
    local dir=o.profile.WALLPAPER_DIR;S.mkdir(dir);S.mkdir(target..'/assets');local first
    for _,name in ipairs(P.list(dir)) do if name:lower():match('%.png$') or name:lower():match('%.jpe?g$') or name:lower():match('%.webp$') then first=dir..'/'..name;break end end
    if not first then
        first=dir..'/suf.png';local base64='iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAIGNIUk0AAHomAACAhAAA+gAAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAAGYktHRAD/AP8A/6C9p5MAAAAldEVYdGRhdGU6Y3JlYXRlADIwMjYtMDktMzBUMDU6MTE6NDErMDA6MDDi6viIAAAAJXRFWHRkYXRlOm1vZGlmeQAyMDI2LTA5LTMwVDA1OjExOjQxKzAwOjAwk7dANAAAACh0RVh0ZGF0ZTp0aW1lc3RhbXAAMjAyNi0wOS0zMFQwNToxMTo0MSswMDowMMSiYesAAAB4SURBVGje7c9BDQAgEMAw4Hn+BSOCR0OyKej2zKyfOxrQgAY0oAENaEADGtCABjSgAQ1oQAMa0IAGNKABDWhAAxrQgAY0oAENaEADGtCABjSgAQ1oQAMa0IAGNKABDWhAAxrQgAY0oAENaEADGtCABjSgAQ1owGsX6IMAnuKgjwgAAAAASUVORK5CYII='
        local image,code=P.run({'base64','-d'},{input=base64});assert(code==0);S.write(first,image)
    end
    for _,key in ipairs({'wallpaper','wallpaper-lock'}) do local image=S.state_get(key,'');if not S.exists(image) then image=first end
        if key=='wallpaper' or S.exists(Paths.state..'/'..key) then S.state_set(key,image) end
        S.checked({'ln','-sfn','--',image,target..'/assets/'..(key=='wallpaper' and 'current-wallpaper' or 'lock-wallpaper')})
    end
    local template=S.read(target..'/apps/gtk/gtk-3.0/bookmarks.template');if template then local file=Paths.config..'/gtk-3.0/bookmarks';S.mkdir(S.dirname(file));M.backup(file,o.stamp);S.write(file,(template:gsub('/home/USER',function() return Paths.home end))) end
end
function M.personalise(o)
    local file=o.target..'/config/settings.lua';local text=assert(S.read(file));local profile=o.profile
    if o.old_settings then S.atomic(file,M.merge_settings(o.old_settings,text));return end
    local settings={voice_key=string.format('%q',o.voice_key),voice_mode=string.format('%q',o.voice_mode),monitor_output=string.format('%q',profile.PICK_MONITOR),monitor_scale=string.format('%q',profile.PICK_MONITOR=='' and '1' or profile.PICK_SCALE),session_env='true',wallpaper_dir=string.format('%q',profile.WALLPAPER_DIR)}
    if not S.is_dir('/sys/module/nvidia') then settings.nvidia='false' end
    if contains(profile.SEL_GROUPS,'apps') then for key,pick in pairs({terminal='PICK_TERM',browser='PICK_BROWSER',files='PICK_FILES'}) do settings[key]=string.format('%q',profile[pick]) end
        if profile.PICK_EDITOR~='none' then settings.editor=string.format('%q',profile.PICK_EDITOR=='nvim' and profile.PICK_TERM..' -e nvim' or profile.PICK_EDITOR=='zed' and 'zeditor' or profile.PICK_EDITOR) end
    end
    local lines={};for _,line in ipairs(S.lines(text)) do local key=line:match('^%s*([%w_]+)%s*=');if settings[key] then line=(line:match('^%s*') or '')..key..' = '..settings[key]..',' end;lines[#lines+1]=line end
    S.atomic(file,table.concat(lines,'\n')..'\n')
    local prefs=(os.getenv('XDG_STATE_HOME') or Paths.home..'/.local/state')..'/verumdot/voice.json';S.mkdir(S.dirname(prefs));S.atomic(prefs,J.encode{mode=o.voice_mode})
end
function M.nvim(o)
    if o.profile.DO_NVIM~='1' or not S.which('nvim') then return end
    local dir=Paths.config..'/nvim'
    if not S.is_dir(dir..'/lua/plugins') then
        if P.stat(dir,false) then print('Existing Neovim config is not lazy.nvim; overlay left unapplied.');return end
        local tmp=S.checked({'mktemp','-d'});local ok,err=pcall(function()
            run({'git','clone','--depth','1','https://github.com/LazyVim/starter',tmp..'/config'});S.checked({'rm','-rf','--',tmp..'/config/.git'});S.mkdir(S.dirname(dir));assert(os.rename(tmp..'/config',dir))
        end);S.run({'rm','-rf','--',tmp});assert(ok,err)
    end
    M.link(o.target..'/apps/nvim/lua/verum',dir..'/lua/verum',o.stamp);M.link(o.target..'/apps/nvim/lua/plugins/verum.lua',dir..'/lua/plugins/verum.lua',o.stamp)
end
function M.retire(o,kind)
    local wanted=kind=='packages' and unique((function() local out={};append(out,o.repo);append(out,o.aur);return out end)()) or M.services(o.profile)
    local kept=J.array()
    for _,entry in ipairs(o.previous[kind] or {}) do if not contains(wanted,entry) then
        local installed=kind~='packages' or select(2,S.run({'pacman','-Qq',entry}))==0
        if installed then
            local can_remove=kind=='packages' or o.profile.DO_SERVICES=='1'
            if o.mode=='update' and can_remove and yes((kind=='packages' and 'Remove previously required package ' or 'Disable retired service ')..entry..'?',false) then
                local args
                if kind=='packages' then args={'sudo','pacman','-R','--',entry} else local scope,unit=entry:match('^([^:]+):(.+)$');args=scope=='user' and {'systemctl','--user','disable','--now',unit} or {'sudo','systemctl','disable','--now',unit} end
                if not pcall(run,args) then kept[#kept+1]=entry end
            else kept[#kept+1]=entry end
        end
    end end;return kept
end
function M.save(o,packages,services)
    local data={version=1,profile=o.profile,packages=unique(packages),services=unique(services)}
    S.mkdir(S.dirname(o.manifest));local old=S.read(o.manifest);if old then S.atomic(o.manifest..'.bak',old) end;S.atomic(o.manifest,J.encode(data)..'\n')
end
function M.main(args)
    local o=M.parse(args);if o.help then print('VerumDot setup.lua [--auto|--update|--config|--packages] [--dry-run] [--list-packages]\nOptions: --no-nvim --no-aur --no-services --no-lid --no-theme --no-anim --no-color\nRun as your normal user. Existing files are backed up before deployment.');return end
    if o.list then local repo,aur=M.packages(o.profile);print('[repo]\n'..table.concat(repo,'\n')..'\n[aur]\n'..table.concat(aur,'\n'));return end
    assert(P.uid()~=0,'Do not run setup as root; sudo is used where needed')
    assert(Paths.config==Paths.home..'/.config','This rice requires XDG_CONFIG_HOME=$HOME/.config')
    o.target=Paths.config..'/hypr';o.stamp=os.date('%Y%m%d-%H%M%S')..'-'..P.pid();o.manifest=(os.getenv('XDG_STATE_HOME') or Paths.home..'/.local/state')..'/verumdot/install.json';o.previous={packages=J.array(),services=J.array(),profile={}}
    local monitors=M.monitors();o.profile.PICK_MONITOR=monitors[1] or '';local laptop=require('rice.battery').path()~=nil;if not laptop then o.profile.DO_LID='0' end
    print('VerumDot · Lua installer\nSource: '..Paths.root..'\nTarget: '..o.target)
    if o.mode=='wizard' and not o.dry then
        local selection=select_one('Installation mode',{'Full install','Config only','Packages only','Update existing rice'})
        if selection=='Config only' then o.packages=false elseif selection=='Packages only' then o.config=false elseif selection=='Update existing rice' then o.mode='update' end
        if o.mode~='update' then
            if o.packages then
                o.profile.SEL_GROUPS=J.array(S.words(prompt('Package groups (core is always included)',table.concat(o.profile.SEL_GROUPS,' '))))
                if contains(o.profile.SEL_GROUPS,'apps') then
                    for _,row in ipairs({{'PICK_TERM','Terminal',{'kitty','alacritty','foot','wezterm','ghostty'}},{'PICK_BROWSER','Browser',{'firefox','chromium','brave','zen-browser'}},{'PICK_FILES','File manager',{'nautilus','thunar','dolphin','nemo'}},{'PICK_EDITOR','Editor',{'code','nvim','zed','none'}}}) do o.profile[row[1]]=select_one(row[2],row[3]) end
                end
                if not S.which('yay') and not S.which('paru') then o.allow_helper=yes('Bootstrap yay if selected packages need AUR?',true) end
            end
            if o.config then
                o.profile.PICK_MONITOR=prompt('Primary output (blank = automatic)',o.profile.PICK_MONITOR);o.profile.PICK_SCALE=prompt('Scale',o.profile.PICK_SCALE);o.profile.WALLPAPER_DIR=prompt('Wallpaper folder',o.profile.WALLPAPER_DIR)
                o.profile.DO_THEME=yes('Install GTK/Qt theme?',true) and '1' or '0';o.profile.DO_SERVICES=yes('Enable selected services?',true) and '1' or '0'
                if laptop then o.profile.DO_LID=yes('Lock and blank on lid close without suspending?',true) and '1' or '0' end
                o.voice_key=prompt('Voice key/chord',o.voice_key);assert(o.voice_key:match('^[%w_+ :.-]+$'),'Invalid voice key');o.voice_mode=select_one('Voice mode',{'hold','toggle'})
            end
        end
    end
    if o.mode=='update' then
        assert(S.exists(o.target),'No existing rice to update');assert(S.checked({'realpath',o.target})~=Paths.root,'Update from a separate source checkout, not the deployed configuration')
        o.previous=M.read_manifest(o.manifest);for key,value in pairs(o.previous.profile) do if o.profile[key]~=nil then o.profile[key]=value end end
        o.old_settings=S.read(o.target..'/config/settings.lua');if o.old_settings then M.adopt(o.profile,o.old_settings) end
    end
    -- Explicit exclusions win over saved profiles and wizard choices.
    for _,a in ipairs(args) do if flags[a] then o.profile[flags[a]]='0' elseif a=='--no-aur' then o.profile.NO_AUR='1' end end
    o.repo,o.aur=M.packages(o.profile)
    if o.packages then assert(S.which('pacman'),'pacman required; use --config for config only');print('Repo packages: '..table.concat(o.repo,' '));print('AUR packages: '..table.concat(o.aur,' ')) end
    if o.config then print('Deploy configuration; preserve backups. Theme='..o.profile.DO_THEME..', services='..o.profile.DO_SERVICES..', lid='..o.profile.DO_LID..', nvim='..o.profile.DO_NVIM) end
    if o.dry then print('Dry run: no changes made.');return end
    if (o.mode=='wizard' or o.mode=='update') and not yes('Execute this plan?',true) then return end
    if o.packages or (o.config and (o.profile.DO_LID=='1' or o.profile.DO_SERVICES=='1')) then run({'sudo','-v'}) end
    if o.packages then M.install_packages(o) end;M.verify()
    local managed=J.array();local retired_services=J.array()
    if o.config then
        M.deploy(o);M.personalise(o)
        if S.which('Hyprland') then local out,code,err=P.run({'Hyprland','--verify-config','-c',o.target..'/hyprland.lua'},{timeout=60});assert(code==0 and (out..err):match('config ok'),out..err) end
        local _,voice_code,voice_error=P.run({'luajit',o.target..'/scripts/voice/install.lua'},{timeout=2700});if voice_code~=0 then io.stderr:write('Voice installation incomplete; use Install model in the popup. ',voice_error,'\n') end
        M.nvim(o);if o.profile.DO_THEME=='1' then run({'luajit',o.target..'/scripts/theme-install.lua'}) end
        retired_services=M.retire(o,'services')
        if o.profile.DO_SERVICES=='1' then for _,entry in ipairs(M.services(o.profile)) do local scope,unit=entry:match('^([^:]+):(.+)$')
            if scope=='user' then run({'systemctl','--user','enable','--now',unit});managed[#managed+1]=entry
            elseif select(2,S.run({'systemctl','cat',unit..'.service'}))==0 then run({'sudo','systemctl','enable','--now',unit});managed[#managed+1]=entry
            else assert(not o.packages,'Required service missing after package installation: '..unit) end
        end else managed=o.previous.services end
        if o.profile.DO_LID=='1' then
            run({'sudo','install','-D','-m','644',o.target..'/apps/systemd/10-lid-lock.conf','/etc/systemd/logind.conf.d/10-lid-lock.conf'});run({'sudo','rm','-f','/etc/systemd/logind.conf.d/10-lid-hibernate.conf'})
            if require('rice.hardware').fan_device() then run({'sudo','install','-D','-m','644',o.target..'/apps/udev/99-hp-fan.rules','/etc/udev/rules.d/99-hp-fan.rules'});run({'sudo','udevadm','control','--reload'});run({'sudo','udevadm','trigger','--subsystem-match=hwmon'}) end
        end
    end
    if o.packages and o.config then local packages={};append(packages,o.repo);append(packages,o.aur);append(packages,M.retire(o,'packages'));append(managed,retired_services);M.save(o,packages,managed) end
    print('Setup complete. Log out and back in to apply the session configuration; reboot for changed lid policy.')
end
return M
