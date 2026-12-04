#!/usr/bin/env luajit
local here=arg[0]:match('^(.*)/[^/]+$') or '.'
package.path=here..'/../lua/?.lua;'..package.path
os.exit(require('rice.hotspot').main(arg))
