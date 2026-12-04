local S,P,Paths=require('rice.system'),require('rice.posix'),require('rice.paths')
local M={}
function M.ini(file,section,key,value)
    local text=S.read(file) or '';local lines,inside,found,section_seen={},false,false,false
    for line in (text..(text:sub(-1)=='\n' and '' or '\n')):gmatch('(.-)\n') do
        local heading=line:match('^%s*%[([^%]]+)%]%s*$')
        if heading then if inside and not found then lines[#lines+1]=key..'='..value;found=true end;inside=heading==section;if inside then section_seen=true end end
        local existing=line:match('^%s*([^;#=]+)%s*=')
        if inside and existing and S.trim(existing)==key then if not found then lines[#lines+1]=key..'='..value;found=true end else lines[#lines+1]=line end
    end
    if not section_seen then lines[#lines+1]='['..section..']' end
    if not found then lines[#lines+1]=key..'='..value end
    S.mkdir(S.dirname(file));S.atomic(file,table.concat(lines,'\n')..'\n')
end
function M.link(source,target)
    if P.readlink(target)==source then return end
    if P.stat(target,false) then local backup=target..'.prehypr';if P.stat(backup,false) then backup=target..'.bak.'..os.date('%Y%m%d-%H%M%S')..'-'..P.pid() end
        assert(not P.stat(backup,false),'Backup already exists');assert(os.rename(target,backup)) end
    S.mkdir(S.dirname(target));S.checked({'ln','-s','--',source,target})
end
function M.links()
    local config=Paths.config;local share=os.getenv('XDG_DATA_HOME') or Paths.home..'/.local/share'
    return {
        {'gtk-3.0/gtk.css',config..'/gtk-3.0/gtk.css'},{'gtk-4.0/gtk.css',config..'/gtk-4.0/gtk.css'},
        {'wxgtk/playonlinux4',Paths.home..'/.local/bin/playonlinux4'},{'wxgtk/playonlinux4.desktop',share..'/applications/playonlinux4.desktop'},
        {'portal/portals.conf',config..'/xdg-desktop-portal/portals.conf'},{'qt/PureBlack.conf',config..'/qt5ct/colors/PureBlack.conf'},
        {'qt/PureBlack.conf',config..'/qt6ct/colors/PureBlack.conf'},{'kvantum/PureBlackGlass',config..'/Kvantum/PureBlackGlass'},
        {'color-schemes/PureBlack.colors',share..'/color-schemes/PureBlack.colors'},{'icons/kora-white',share..'/icons/kora-white'},
        {'kvantum/NautilusGlass',config..'/Kvantum/NautilusGlass'},{'color-schemes/NautilusGlass.colors',share..'/color-schemes/NautilusGlass.colors'},
        {'kate/nautilus-glass.theme',share..'/org.kde.syntax-highlighting/themes/nautilus-glass.theme'},
    }
end
function M.icons()
    local white=Paths.theme..'/icons/kora-white';if S.exists(white..'/index.theme') then return end
    local source=(os.getenv('XDG_DATA_HOME') or Paths.home..'/.local/share')..'/icons/kora-pgrey';if not S.is_dir(source) then source='/usr/share/icons/kora-pgrey' end
    if not S.is_dir(source) then return end;S.mkdir(white..'/places/scalable')
    for _,name in ipairs(P.list(source..'/places/scalable')) do if name:match('%.svg$') then local text=S.read(source..'/places/scalable/'..name)
        if text then text=text:gsub('fill:rgb%(%d+, ?%d+, ?%d+%)','fill:rgb(255,255,255)'):gsub('fill:#[%da-fA-F]+','fill:#ffffff'):gsub('fill="#[%da-fA-F]+"','fill="#ffffff"');S.write(white..'/places/scalable/'..name,text) end end end
    S.write(white..'/index.theme','[Icon Theme]\nName=kora-white\nComment=kora-pgrey with pure white folder icons\nInherits=kora-pgrey,breeze-dark,Adwaita,hicolor\nDirectories=places/scalable\n\n[places/scalable]\nSize=48\nMinSize=8\nMaxSize=512\nContext=Places\nType=Scalable\n')
    if S.which('gtk-update-icon-cache') then S.run({'gtk-update-icon-cache','-f','-t',white}) end
end
function M.action(action)
    assert(action=='install' or action=='uninstall','Unknown theme action')
    if action=='uninstall' then
        for _,item in ipairs(M.links()) do local source,target=Paths.theme..'/'..item[1],item[2]
            if P.readlink(target)==source then assert(os.remove(target));if P.stat(target..'.prehypr',false) then assert(os.rename(target..'.prehypr',target)) end end
        end;print('Removed rice theme links. Individual settings were left intact.');return
    end
    M.icons()
    for _,item in ipairs(M.links()) do local source=Paths.theme..'/'..item[1]
        if S.exists(source) and (not item[1]:match('^wxgtk/') or P.which('/usr/bin/playonlinux4')) then M.link(source,item[2]) end
    end
    local function set(file,section,key,value) M.ini(Paths.config..'/'..file,section,key,value) end
    set('Kvantum/kvantum.kvconfig','General','theme','PureBlackGlass')
    set('Kvantum/kvantum.kvconfig','Applications','NautilusGlass','kate')
    for _,qt in ipairs({'qt5ct','qt6ct'}) do local file=qt..'/'..qt..'.conf'
        set(file,'Appearance','color_scheme_path',Paths.config..'/'..qt..'/colors/PureBlack.conf');set(file,'Appearance','custom_palette','true');set(file,'Appearance','style','kvantum');set(file,'Appearance','icon_theme','kora-white')
        set(file,'Fonts','general',qt=='qt6ct' and '"Google Sans Flex,11,-1,5,500,0,0,0,0,0,0,0,0,0,0,1,Medium"' or '"Google Sans Flex,11,-1,5,57,0,0,0,0,0,Medium"')
        set(file,'Fonts','fixed',qt=='qt6ct' and '"JetBrainsMono Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"' or '"JetBrainsMono Nerd Font,11,-1,5,50,0,0,0,0,0,Regular"')
    end
    for _,row in ipairs({{'UiSettings','ColorScheme','NautilusGlass'},{'KTextEditor Renderer','Auto Color Theme Selection','false'},{'KTextEditor Renderer','Color Theme','Nautilus Glass'},{'Toolbar style','ToolButtonStyle','NoText'},{'Icons','Theme','breeze-dark'},{'General','Show Menu Bar','false'},{'MainWindow','MenuBar','Disabled'}}) do set('katerc',unpack(row)) end
    for _,gtk in ipairs({'gtk-3.0','gtk-4.0'}) do local file=gtk..'/settings.ini'
        set(file,'Settings','gtk-application-prefer-dark-theme','1');set(file,'Settings','gtk-theme-name','Adwaita-dark');set(file,'Settings','gtk-icon-theme-name','kora-white');set(file,'Settings','gtk-font-name','Iosevka Term 10')
    end
    if S.which('gsettings') then S.run({'gsettings','set','org.gnome.desktop.interface','gtk-theme','Adwaita-dark'});S.run({'gsettings','set','org.gnome.desktop.interface','color-scheme','prefer-dark'}) end
    set('kdeglobals','Icons','Theme','kora-white');set('kdeglobals','General','ColorScheme','PureBlack');set('dolphinrc','UiSettings','ColorScheme','PureBlack')
    print('Theme installed. Restart open GTK/Qt apps to apply it.')
end
return M
