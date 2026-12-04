#!/usr/bin/env luajit
local ffi=require('ffi')
ffi.cdef[[char *realpath(const char*,char*); void free(void*);]]
local ptr=assert(ffi.C.realpath(arg[0],nil));local file=ffi.string(ptr);ffi.C.free(ptr)
local root=file:match('^(.*)/[^/]+$')
package.path=root..'/lib/lua/?.lua;'..package.path
require('rice.paths').init(root)
local ok,err=xpcall(function() require('rice.installer').main(arg) end,function(e) return tostring(e) end)
if not ok then io.stderr:write('setup: ',err,'\n');os.exit(1) end
