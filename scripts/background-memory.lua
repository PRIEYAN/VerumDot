#!/usr/bin/env luajit
local here=arg[0]:match('^(.*)/[^/]+$') or '.'
package.path=here..'/../lib/lua/?.lua;'..package.path
local S,J,M=require('rice.system'),require('rice.json'),require('rice.memory')
local runtime=(os.getenv('XDG_RUNTIME_DIR') or '/run/user/'..S.uid())..'/verum-memory'
-- QML serialises maintenance jobs; a native lock protects manual invocations.
S.mkdir(runtime)
local lock=require('rice.posix').lock(runtime..'/background.lock')
if not lock then os.exit(0) end
local path=runtime..'/background.json'
local ok,state,messages=pcall(function()
    local text=S.read(path);local previous=text and J.decode(text) or {}
    return M.background(previous)
end)
if not ok then messages={'Background reclaim skipped: '..tostring(state)};state={} end
S.atomic(path,J.encode(state))
for _,message in ipairs(messages) do print(message) end
