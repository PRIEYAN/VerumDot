#!/usr/bin/env luajit
local file=arg[0]
-- Resolve entrypoint symlinks, then find this checkout.
local ffi=require("ffi")
ffi.cdef[[char *realpath(const char *,char *); void free(void *);]]
local ptr=ffi.C.realpath(file,nil);assert(ptr~=nil,"Cannot resolve entrypoint")
file=ffi.string(ptr);ffi.C.free(ptr)
local root=file:match("^(.*)/[^/]+$")
while root and root~="" do
 local f=io.open(root.."/lib/bootstrap.lua");if f then f:close();break end
 root=root:match("^(.*)/[^/]+$")
end
assert(root and root~="","Cannot find rice library")
os.exit(assert(loadfile(root.."/lib/bootstrap.lua"))(root).run("lockscreen-wallpaper-selector",arg))
