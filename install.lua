#!/usr/bin/env luajit
-- Standalone bootstrap. Install LuaJIT first, then run this file as your user.
local ffi=require('ffi')
ffi.cdef[[int fork(void);int execvp(const char*,char *const[]);int waitpid(int,int*,int);void _exit(int);unsigned int getuid(void);
int pipe2(int[2],int);int dup2(int,int);int close(int);long read(int,void*,unsigned long);int access(const char*,int);]]
local C=ffi.C
local function run(args,capture)
    local fds=ffi.new('int[2]');if capture then assert(C.pipe2(fds,524288)==0) end
    local argv=ffi.new('char *[?]',#args+1);for i,v in ipairs(args) do assert(not v:find('%z'));argv[i-1]=ffi.cast('char*',v) end
    io.stdout:flush();local pid=C.fork();assert(pid>=0)
    if pid==0 then if capture then C.dup2(fds[1],1) end;C.execvp(args[1],argv);C._exit(127) end
    local chunks={};if capture then C.close(fds[1]);local buffer=ffi.new('char[4096]')
        while true do local n=C.read(fds[0],buffer,4096);if n<=0 then break end;chunks[#chunks+1]=ffi.string(buffer,n) end;C.close(fds[0]) end
    local status=ffi.new('int[1]');C.waitpid(pid,status,0);return table.concat(chunks):gsub('\n+$',''),tonumber(status[0])==0
end
jit.off(run,true)
local function checked(args,capture) local out,ok=run(args,capture);assert(ok,'Command failed: '..args[1]);return out end
local function main()
    local known={['--auto']=true,['-y']=true,['--yes']=true,['--update']=true,['--config']=true,['--config-only']=true,['--packages']=true,['--packages-only']=true,['--no-aur']=true,['--no-nvim']=true,['--no-services']=true,['--no-lid']=true,['--no-theme']=true,['--no-anim']=true,['--no-color']=true,['--list-packages']=true}
    local dry,help=false,false
    for _,v in ipairs(arg) do if v=='--dry-run' or v=='-n' then dry=true elseif v=='--help' or v=='-h' then help=true else assert(known[v],'Unknown flag: '..v) end end
    if help then print('VerumDot bootstrap: luajit install.lua [--auto|--update|--config|--packages] [--dry-run]\nOptions: --no-aur --no-nvim --no-services --no-lid --no-theme --no-anim --no-color\nRequires LuaJIT. Clones main and runs setup.lua as your normal user.');return end
    local repo='https://github.com/PRIEYAN/VerumDot.git';local source=(os.getenv('XDG_DATA_HOME') or assert(os.getenv('HOME'))..'/.local/share')..'/VerumDot'
    if dry then print('Would fetch main from '..repo..' into '..source..', then run setup.lua.\nNo packages, files, or network state changed.');return end
    assert(C.getuid()~=0,'Do not run as root; setup uses sudo where needed')
    local _,has_git=run({'git','--version'},true);if not has_git then checked({'sudo','pacman','-Syu','--needed','--noconfirm','git'}) end
    if C.access(source..'/.git',0)==0 then
        assert(checked({'git','-C',source,'branch','--show-current'},true)=='main','Source checkout is not on main')
        assert(checked({'git','-C',source,'status','--porcelain'},true)=='','Source checkout has local changes; save them before updating')
        local origin=checked({'git','-C',source,'remote','get-url','origin'},true):lower()
        assert(origin=='https://github.com/prieyan/verumdot.git' or origin=='https://github.com/prieyan/verumdot' or origin=='git@github.com:prieyan/verumdot.git','Source belongs to another repository')
        checked({'git','-C',source,'fetch','origin','main'});checked({'git','-C',source,'merge-base','--is-ancestor','HEAD','FETCH_HEAD'});checked({'git','-C',source,'merge','--ff-only','FETCH_HEAD'})
    else
        local _,exists=run({'test','-e',source},true);local _,link=run({'test','-L',source},true);assert(not exists and not link,'Source path already exists and is not a Git checkout')
        checked({'mkdir','-p',source:match('^(.*)/[^/]+$')});checked({'git','clone','--depth','1','--branch','main','--single-branch',repo,source})
    end
    local args={'luajit',source..'/setup.lua'};for _,v in ipairs(arg) do args[#args+1]=v end;checked(args)
end
local ok,err=pcall(main);if not ok then io.stderr:write('install: ',tostring(err),'\n');os.exit(1) end
