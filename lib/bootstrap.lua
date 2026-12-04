local root=... or ((os.getenv('HOME') or '')..'/.config/hypr')
package.path=root..'/lib/lua/?.lua;'..root..'/lib/lua/?/init.lua;'..package.path
local S=require('rice.system')
root=S.checked({'realpath',root})
local P=require('rice.paths')
P.init(root)
return require('rice.commands')
