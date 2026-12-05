-- Linux process/IPC primitives for LuaJIT. Commands are argv arrays, never
-- shell source. Event readers need no resident bash/socat/grep processes.
local ffi,bit=require('ffi'),require('bit')
ffi.cdef[[
typedef int pid_t;
struct pollfd { int fd; short events; short revents; };
struct timespec { long tv_sec; long tv_nsec; };
struct sockaddr_un { unsigned short sun_family; char sun_path[108]; };
struct dirent { unsigned long d_ino; long d_off; unsigned short d_reclen; unsigned char d_type; char d_name[256]; };
struct statx_timestamp { long long tv_sec; unsigned int tv_nsec; int reserved; };
struct statx { unsigned int mask,blksize; unsigned long long attributes;
 unsigned int nlink,uid,gid; unsigned short mode,spare;
 unsigned long long ino,size,blocks,attributes_mask;
 struct statx_timestamp atime,btime,ctime,mtime; char remainder[128]; };
int pipe2(int pipefd[2], int flags); int fork(void); int execvp(const char*, char *const[]);
int close(int); int dup2(int,int); int open(const char*,int,...); long read(int,void*,unsigned long); long write(int,const void*,unsigned long);
int fcntl(int,int,...); int poll(struct pollfd*,unsigned long,int); int waitpid(int,int*,int);
int kill(int,int); int setsid(void); int setpgid(int,int); int getpid(void); int getppid(void); unsigned int getuid(void);
int prctl(int,...); void _exit(int); int setenv(const char*,const char*,int); int unsetenv(const char*); int chdir(const char*);
int clock_gettime(int,struct timespec*); int nanosleep(const struct timespec*,struct timespec*);
int flock(int,int); int chmod(const char*,unsigned int); int mkdir(const char*,unsigned int); int access(const char*,int);
int socket(int,int,int); int connect(int,const void*,unsigned int); long readlink(const char*,char*,unsigned long);
void* opendir(const char*); struct dirent* readdir(void*); int closedir(void*);
int statx(int,const char*,int,unsigned int,struct statx*);
unsigned int umask(unsigned int);
void (*signal(int,void (*)(int)))(int);
]]
local C=ffi.C
C.signal(13,ffi.cast('void (*)(int)',1)) -- report broken pipes as errors
local M={C=C,ffi=ffi}
function M.now() local t=ffi.new('struct timespec[1]');C.clock_gettime(1,t);return tonumber(t[0].tv_sec)+tonumber(t[0].tv_nsec)/1e9 end
function M.sleep(seconds) local t=ffi.new('struct timespec[1]');t[0].tv_sec=math.floor(seconds);t[0].tv_nsec=(seconds-math.floor(seconds))*1e9;C.nanosleep(t,nil) end
function M.pid() return tonumber(C.getpid()) end
function M.uid() return tonumber(C.getuid()) end
function M.stat(path,follow)
    local s=ffi.new('struct statx[1]');if C.statx(-100,path,follow==false and 256 or 0,2047,s)~=0 then return nil end
    return {uid=tonumber(s[0].uid),mode=tonumber(s[0].mode),ino=tonumber(s[0].ino),size=tonumber(s[0].size),mtime=tonumber(s[0].mtime.tv_sec)}
end
function M.list(path)
    local dir=C.opendir(path);if dir==nil then return {} end
    local out={};while true do local e=C.readdir(dir);if e==nil then break end;local name=ffi.string(e.d_name)
        if name~='.' and name~='..' then out[#out+1]=name end
    end;C.closedir(dir);table.sort(out);return out
end
function M.readlink(path) local b=ffi.new('char[4096]');local n=C.readlink(path,b,4096);return n>=0 and ffi.string(b,n) or nil end
function M.which(name)
    if name:find('/',1,true) then return C.access(name,1)==0 and name or nil end
    for dir in ((os.getenv('PATH') or '/usr/bin')..':'):gmatch('(.-):') do local path=(dir=='' and '.' or dir)..'/'..name;if C.access(path,1)==0 then return path end end
end
function M.lock(path,wait)
    local fd=C.open(path,bit.bor(2,64,524288),ffi.new('unsigned int',384));if fd<0 then return nil end
    local until_time=M.now()+(wait==true and 30 or wait or 0)
    repeat
        if C.flock(fd,6)==0 then return ffi.gc(ffi.new('int[1]',fd),function(h) C.close(h[0]) end) end
        if M.now()>=until_time then C.close(fd);return nil end;M.sleep(.02)
    until false
end
function M.unlock(handle)
    if handle then ffi.gc(handle,nil);C.flock(handle[0],8);C.close(handle[0]) end
end
local function pipe() local f=ffi.new('int[2]');assert(C.pipe2(f,524288)==0,'pipe failed');return tonumber(f[0]),tonumber(f[1]) end
local function nonblock(fd) C.fcntl(fd,4,ffi.new('int',bit.bor(C.fcntl(fd,3),2048))) end
local function exec_child(args,options,parent,stdin_fd,stdout_fd,stderr_fd)
    C.signal(13,ffi.cast('void (*)(int)',0))
    if options.detached then C.setsid() else
        C.setpgid(0,0);C.prctl(1,ffi.new('unsigned long',15),0,0,0)
        if C.getppid()~=parent then C._exit(125) end
    end
    if stdin_fd then C.dup2(stdin_fd,0) end
    if stdout_fd then C.dup2(stdout_fd,1) end
    if stderr_fd then C.dup2(stderr_fd,2) end
    if options.cwd and C.chdir(options.cwd)~=0 then C._exit(126) end
    if options.stdin_file then
        local fd=C.open(options.stdin_file,524288) -- read-only, close-on-exec
        if fd<0 then C._exit(126) end
        if C.dup2(fd,0)<0 then C._exit(126) end
        if fd~=0 then C.close(fd) end
    end
    if options.quiet then
        local fd=C.open('/dev/null',524290)
        if fd<0 or C.dup2(fd,1)<0 or C.dup2(fd,2)<0 then C._exit(126) end
        if fd>2 then C.close(fd) end
    end
    for key,value in pairs(options.env or {}) do if value==false then C.unsetenv(key) else C.setenv(key,tostring(value),1) end end
    local argv=ffi.new('char *[?]',#args+1)
    for i,value in ipairs(args) do argv[i-1]=ffi.cast('char*',value) end
    C.execvp(args[1],argv);C._exit(127)
end
function M.spawn(args,options)
    options=options or {};assert(#args>0,'empty command')
    assert(not options.stdin_file or options.inherit,'stdin_file requires inherited output')
    assert(not options.quiet or options.inherit,'quiet requires inherited output')
    for i,value in ipairs(args) do args[i]=tostring(value);assert(not args[i]:find('%z'),'NUL in argument') end
    local ir,iw,or_,ow,er,ew
    if not options.inherit then ir,iw=pipe();or_,ow=pipe();er,ew=pipe() end
    io.stdout:flush();io.stderr:flush()
    local parent=M.pid();local pid=C.fork();assert(pid>=0,'fork failed')
    if pid==0 then exec_child(args,options,parent,ir,ow,ew) end
    if not options.detached then C.setpgid(pid,pid) end
    if not options.inherit then C.close(ir);C.close(ow);C.close(ew);nonblock(iw);nonblock(or_);nonblock(er) end
    return {pid=tonumber(pid),input=iw,output=or_,error=er}
end
function M.exec(args,options)
    options=options or {}
    for key,value in pairs(options.env or {}) do if value==false then C.unsetenv(key) else C.setenv(key,tostring(value),1) end end
    if options.cwd then assert(C.chdir(options.cwd)==0,'Cannot change working directory') end
    local argv=ffi.new('char *[?]',#args+1)
    for i,value in ipairs(args) do args[i]=tostring(value);assert(not args[i]:find('%z'),'NUL in argument');argv[i-1]=ffi.cast('char*',args[i]) end
    C.signal(13,ffi.cast('void (*)(int)',0));C.execvp(args[1],argv);error('Cannot execute '..args[1],0)
end
jit.off(M.spawn,true)
function M.status(pid,block)
    local s=ffi.new('int[1]');local rc=C.waitpid(pid,s,block and 0 or 1)
    if rc<=0 then return nil end
    local status=tonumber(s[0]);return bit.band(status,127)==0 and bit.rshift(status,8) or 128+bit.band(status,127)
end
function M.poll(fds,milliseconds)
    local p=ffi.new('struct pollfd[?]',#fds)
    for i,entry in ipairs(fds) do p[i-1].fd=entry.fd;p[i-1].events=entry.events or 1 end
    local rc=C.poll(p,#fds,milliseconds or -1);local ready={}
    if rc>0 then for i,entry in ipairs(fds) do if p[i-1].revents~=0 then ready[#ready+1]={fd=entry.fd,events=tonumber(p[i-1].revents),tag=entry.tag} end end end
    return ready
end
function M.read(fd)
    local buffer=ffi.new('char[8192]');local n=C.read(fd,buffer,8192)
    if n>0 then return ffi.string(buffer,n) end
    if n==0 then return '' end
    return nil,ffi.errno()
end
function M.run(args,options)
    options=options or {};local child=M.spawn(args,options)
    if options.inherit then return '',M.status(child.pid,true) or 1,'' end
    local input,offset=options.input or '',1;local stdout,stderr={},{}
    local open={[child.output]='out',[child.error]='err'}
    local start=M.now();local timedout=false
    while next(open) or child.input do
        if child.input and offset>#input then C.close(child.input);child.input=nil end
        local fds={};for fd,tag in pairs(open) do fds[#fds+1]={fd=fd,tag=tag} end
        if child.input then fds[#fds+1]={fd=child.input,events=4,tag='in'} end
        if #fds==0 then break end
        if options.timeout and M.now()-start>options.timeout then
            C.kill(-child.pid,9);timedout=true;break
        end
        for _,event in ipairs(M.poll(fds,100)) do
            if event.tag=='in' then
                if bit.band(event.events,24)~=0 then C.close(child.input);child.input=nil
                else
                    local chunk=input:sub(offset,offset+4095)
                    local n=C.write(child.input,chunk,#chunk)
                    if n>0 then offset=offset+tonumber(n) elseif ffi.errno()~=11 then C.close(child.input);child.input=nil end
                end
            else
                local text,err=M.read(event.fd)
                if text=='' or (text==nil and err~=11 and err~=4) then C.close(event.fd);open[event.fd]=nil
                elseif text then local out=event.tag=='out' and stdout or stderr;out[#out+1]=text end
            end
        end
    end
    for fd in pairs(open) do C.close(fd) end;if child.input then C.close(child.input) end
    local code=M.status(child.pid,false)
    while code==nil do
        if options.timeout and M.now()-start>options.timeout then C.kill(-child.pid,9);timedout=true end
        M.sleep(.01);code=M.status(child.pid,false)
    end
    return table.concat(stdout),timedout and 124 or code,timedout and 'Command timed out' or table.concat(stderr)
end
function M.detach(args,options)
    for i,value in ipairs(args) do args[i]=tostring(value);assert(not args[i]:find('%z'),'NUL in argument') end
    options=options or {};io.stdout:flush();io.stderr:flush()
    local pid=C.fork();assert(pid>=0,'fork failed')
    if pid==0 then
        C.setsid();local grandchild=C.fork();if grandchild<0 then C._exit(1) end;if grandchild>0 then C._exit(0) end
        local null=C.open('/dev/null',2);options.detached=true
        exec_child(args,options,0,null,null,null)
    end
    return M.status(pid,true)==0
end
jit.off(M.detach,true)
function M.socket(path)
    assert(#path<108,'Unix socket path is too long')
    local fd=C.socket(1,bit.bor(1,524288),0);if fd<0 then return nil end
    local address=ffi.new('struct sockaddr_un[1]');address[0].sun_family=1;ffi.copy(address[0].sun_path,path)
    if C.connect(fd,address,ffi.sizeof(address[0]))~=0 then C.close(fd);return nil end
    nonblock(fd);return tonumber(fd)
end
function M.request(path,payload,timeout)
    local fd=assert(M.socket(path),'IPC socket is unavailable');local out={};local deadline=M.now()+(timeout or 3)
    local sent=0
    while sent<#payload do
        if M.now()>deadline then C.close(fd);error('IPC write timed out') end
        if #M.poll({{fd=fd,events=4}},100)>0 then
            local data=payload:sub(sent+1);local n=C.write(fd,data,#data)
            if n>0 then sent=sent+tonumber(n) elseif ffi.errno()~=11 then C.close(fd);error('IPC write failed') end
        end
    end
    while M.now()<deadline do
        if #M.poll({{fd=fd}},100)>0 then local data,err=M.read(fd)
            if data=='' then C.close(fd);return table.concat(out) end
            if data then out[#out+1]=data elseif err~=11 then break end
        end
    end
    C.close(fd);error('IPC read timed out')
end
return M
