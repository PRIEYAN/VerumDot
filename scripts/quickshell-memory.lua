#!/usr/bin/env luajit
local here=arg[0]:match('^(.*)/[^/]+$') or '.'
package.path=here..'/../lib/lua/?.lua;'..package.path
local S=require('rice.system')
local M=require('rice.memory')
local ok,message=pcall(function()
    local pid=assert(tonumber(arg[1]),'PID required')
    return M.quickshell(pid,S.checked({'realpath',here..'/..'}))
end)
print(ok and message or 'Idle reclaim skipped: '..tostring(message))
