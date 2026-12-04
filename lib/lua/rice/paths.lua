local M={}
function M.init(root)
    M.root=root;M.home=assert(os.getenv('HOME'),'HOME is required')
    M.config=os.getenv('XDG_CONFIG_HOME') or M.home..'/.config'
    M.cache=(os.getenv('XDG_CACHE_HOME') or M.home..'/.cache')..'/hypr'
    M.state=(os.getenv('XDG_STATE_HOME') or M.home..'/.local/state')..'/hypr'
    M.data=(os.getenv('XDG_DATA_HOME') or M.home..'/.local/share')..'/hypr'
    M.runtime=os.getenv('XDG_RUNTIME_DIR') or '/run/user/'..require('rice.posix').uid()
    M.run=M.runtime..'/hypr-rice';M.scripts=root..'/scripts';M.apps=root..'/apps'
    M.rofi=M.apps..'/rofi';M.eww=M.apps..'/eww';M.waybar=M.apps..'/waybar'
    M.quickshell=M.apps..'/quickshell';M.theme=M.apps..'/theme';M.shaders=root..'/shaders'
    M.wallpapers=os.getenv('HYPR_WALLPAPER_DIR') or M.home..'/Pictures/Wallpapers'
    M.wallpaper_default=os.getenv('HYPR_WALLPAPER_DEFAULT') or M.wallpapers..'/suf.png'
    M.wallpaper=root..'/assets/current-wallpaper';M.lock_wallpaper=root..'/assets/lock-wallpaper'
end
return M
