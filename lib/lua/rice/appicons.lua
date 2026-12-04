local U=require('rice.json').utf8
local M={default='●'}
local exact={}
local function add(code,names) for name in names:gmatch('%S+') do exact[name]=U(code) end end
add(0xF011B,'kitty wezterm');add(0xF018D,'alacritty foot')
add(0xF0239,'firefox');add(0xF02AF,'chromium chromium-browser google-chrome google-chrome-stable google-chrome-beta chrome')
add(0xF059F,'brave brave-browser vivaldi');add(0xF0A1E,'code code-oss visual-studio-code-bin')
add(0xF05DA,'jetbrains-idea');add(0xF14E7,'obsidian');add(0xF024B,'thunar nautilus dolphin pcmanfm org.gnome.nautilus nemo pcmanfm-qt')
add(0xF066F,'discord vesktop');add(0xF04B1,'slack');add(0xF0501,'telegram-desktop telegram org.telegram.desktop')
add(0xF05A3,'whatsapp whatsapp-for-linux');add(0xF04C7,'spotify spotify-launcher');add(0xF057C,'vlc mpv');add(0xF04C3,'pavucontrol')
add(0xF02E9,'imv feh eog loupe');add(0xF0509,'gimp inkscape blender');add(0xF04D3,'steam')
add(0xF0219,'libreoffice-writer libreoffice-startcenter soffice');add(0xF021B,'libreoffice-calc');add(0xF0229,'libreoffice-impress');add(0xF021F,'libreoffice-draw')
add(0xF0226,'zathura org.pwmt.zathura evince okular');add(0xF06A9,'antigravity');add(0xF0349,'rofi');add(0xF08B9,'virt-manager qemu')
local patterns={{'kitty wezterm',0xF011B},{'alacritty foot',0xF018D},{'firefox',0xF0239},{'chrom',0xF02AF},
 {'brave vivaldi',0xF059F},{'code',0xF0A1E},{'obsidian',0xF14E7},{'thunar nautilus dolphin',0xF024B},
 {'discord vesktop',0xF066F},{'spotify',0xF04C7},{'telegram',0xF0501},{'vlc mpv',0xF057C},
 {'libreoffice soffice office',0xF0219},{'zathura evince okular pdf',0xF0226},{'whatsapp',0xF05A3},
 {'term konsole',0xF018D},{'file nemo pcmanfm',0xF024B}}
function M.for_class(class)
    class=(class or ''):lower();if exact[class] then return exact[class] end
    for _,entry in ipairs(patterns) do for part in entry[1]:gmatch('%S+') do if class:find(part,1,true) then return U(entry[2]) end end end
    return M.default
end
return M
