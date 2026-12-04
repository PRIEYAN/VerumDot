-- MAC profile changes are transactional: save the original, verify reconnect,
-- and restore the previous setting on failure. Tor checks are browser-scoped.
local S,P,Paths,J=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.json')
local M={}
M.run=function(args,seconds) local out,code,err=P.run(args,{timeout=seconds or 40,env={LC_ALL='C'}});assert(code==0,S.trim(err)~='' and S.trim(err) or 'Command failed');return S.trim(out) end
function M.active()
    local routes=J.decode(M.run({'ip','-j','route','show','default'}));local default={}
    for _,route in ipairs(routes) do if type(route.dev)=='string' then default[route.dev]=true end end
    local devices={};for _,line in ipairs(S.lines(M.run({'nmcli','-t','-f','DEVICE,TYPE,STATE','device'}))) do
        local dev,kind,state=line:match('^([^:]+):([^:]+):(.+)$');assert(dev,'NetworkManager returned an unexpected device record.')
        if (kind=='wifi' or kind=='ethernet') and state=='connected' then devices[#devices+1]={device=dev,kind=kind} end
    end
    table.sort(devices,function(a,b) return default[a.device] and not default[b.device] end)
    local c=assert(devices[1],'Connect to Wi-Fi or Ethernet first.')
    c.uuid=M.run({'nmcli','-g','GENERAL.CON-UUID','device','show',c.device})
    c.prop=c.kind=='wifi' and '802-11-wireless.cloned-mac-address' or '802-3-ethernet.cloned-mac-address'
    c.setting=M.run({'nmcli','--escape','no','-g',c.prop,'connection','show','uuid',c.uuid})
    c.mac=S.trim(assert(S.read('/sys/class/net/'..c.device..'/address'),'Could not read the MAC address for '..c.device))
    return c
end
function M.load()
    local ok,profiles=pcall(J.decode,S.read(Paths.state..'/privacy/profiles.json') or '')
    if not ok or type(profiles)~='table' then return {} end
    local valid={};for uuid,profile in pairs(profiles) do if type(profile)=='table' then local good=true
        for _,key in ipairs({'device','uuid','prop','setting','mac'}) do if type(profile[key])~='string' then good=false end end
        if good then valid[uuid]=profile end
    end end;return valid
end
function M.save(profiles) local dir=Paths.state..'/privacy';S.mkdir(dir);S.atomic(dir..'/profiles.json',J.encode(profiles)..'\n') end
function M.status()
    local result={browser_available=S.which('torbrowser-launcher')~=nil,device='',mac='',randomized=false,restorable=false,error=''}
    local ok,c=pcall(M.active);if not ok then result.error=tostring(c);return result end
    local saved=M.load()[c.uuid];result.device=c.device;result.mac=c.mac;result.randomized=c.setting=='random';result.restorable=saved~=nil
    if saved then result.previous_mac=saved.mac end;return result
end
function M.write(c,setting)
    M.run({'nmcli','connection','modify','uuid',c.uuid,c.prop,setting})
    M.run({'nmcli','--wait','30','connection','up','uuid',c.uuid,'ifname',c.device})
end
function M.mac(enable)
    local dir=Paths.state..'/privacy';S.mkdir(dir);local lock=assert(P.lock(dir..'/lock',60),'Another MAC change is running')
    local c=M.active();local profiles=M.load();local target
    if enable then if not profiles[c.uuid] then profiles[c.uuid]=c;M.save(profiles) end;target='random'
    else target=assert(profiles[c.uuid],'No previous MAC setting was saved for this connection.').setting end
    local ok,err=pcall(function()
        M.write(c,target);local current=M.active()
        assert(current.uuid==c.uuid and current.setting==target,'The expected connection setting was not applied.')
        assert(not enable or current.mac~=c.mac,'The MAC address did not change.')
    end)
    if not ok then local restored=pcall(M.write,c,c.setting)
        error(tostring(err)..(restored and ' The previous connection setting was restored.' or ' Reconnect in the Wi-Fi menu; the original setting is saved.'),0) end
    if not enable then profiles[c.uuid]=nil;M.save(profiles) end;return M.status()
end
function M.check()
    local result={direct_ip='Unavailable',tor_ip='Not connected',tor_verified=false}
    local function fetch(extra)
        local args={'curl','-4','--fail','--silent','--show-error','--connect-timeout','8','--max-time','20'}
        for _,v in ipairs(extra) do args[#args+1]=v end;args[#args+1]='https://check.torproject.org/api/ip'
        local ok,data=pcall(function() return J.decode(M.run(args,25)) end)
        if ok and type(data)=='table' and type(data.IP)=='string' and data.IP~='' then return data end
    end
    local direct=fetch({'--noproxy','*'});if direct then result.direct_ip=direct.IP end
    local tor=fetch({'--noproxy','','--proxy','socks5h://127.0.0.1:9150'})
    if tor then result.tor_verified=tor.IsTor==true;result.tor_ip=result.tor_verified and tor.IP or 'Tor could not be verified' end;return result
end
function M.action(action)
    if action=='status' then return M.status() elseif action=='mac-on' then return M.mac(true) elseif action=='mac-off' then return M.mac(false)
    elseif action=='check' then return M.check()
    elseif action=='browser' then assert(S.which('torbrowser-launcher'),'Install Tor Browser first.');P.detach({'torbrowser-launcher'});return {message='Connect inside Tor Browser to start private browsing.'}
    elseif action=='install' then M.run({'pkexec','/usr/bin/pacman','-S','--needed','--noconfirm','torbrowser-launcher'},600);return M.status() end
    error('Unknown privacy action',0)
end
return M
