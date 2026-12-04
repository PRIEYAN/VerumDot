local S,J,P=require('rice.system'),require('rice.json'),require('rice.posix')
local M={profile_name='Verum Hotspot',ssid='Verum-Hotspot'}
local function fail(message) error(message,0) end
function M.nm(args,wait)
    wait=wait or 5
    local argv={'nmcli','--wait',tostring(wait),'--terse','--escape','no'}
    for _,arg in ipairs(args) do argv[#argv+1]=arg end
    local out,code,err=P.run(argv,{timeout=wait+5,env={LC_ALL='C'}})
    if code~=0 then fail(code==124 and 'NetworkManager timed out. Try again.' or S.trim(err)~='' and S.trim(err) or 'NetworkManager request failed.') end
    return (out:gsub('\n+$',''))
end
function M.setting(uuid,field,secret)
    local args=secret and {'--show-secrets'} or {}
    for _,v in ipairs({'--get-values',field,'connection','show','uuid',uuid}) do args[#args+1]=v end
    return M.nm(args)
end
function M.connections(active)
    local args={'--fields','UUID,TYPE,NAME','connection','show'};if active then args[#args+1]='--active' end
    local rows={};for _,line in ipairs(S.lines(M.nm(args))) do
        local uuid,kind,name=line:match('^([^:]+):([^:]+):(.*)$')
        if uuid then rows[#rows+1]={uuid=uuid,kind=kind,name=name} end
    end;return rows
end
function M.valid_uuid(uuid)
    if type(uuid)~='string' then return false end
    local a,b,c,d,e=uuid:match('^(%x+)%-(%x+)%-(%x+)%-(%x+)%-(%x+)$')
    return a and #a==8 and #b==4 and #c==4 and #d==4 and #e==12 or false
end
function M.require_ap(uuid)
    if not M.valid_uuid(uuid) then fail('Invalid hotspot UUID.') end
    if M.setting(uuid,'802-11-wireless.mode')~='ap' then fail('This connection is not a hotspot.') end
end
function M.active()
    local out={};for _,row in ipairs(M.connections(true)) do
        if row.kind=='802-11-wireless' and M.setting(row.uuid,'802-11-wireless.mode')=='ap' and M.setting(row.uuid,'GENERAL.STATE')=='activated' then out[#out+1]=row.uuid end
    end;return out
end
function M.profile_file() return (os.getenv('XDG_STATE_HOME') or os.getenv('HOME')..'/.local/state')..'/hypr/hotspot-uuid' end
function M.remember(uuid)
    assert(M.valid_uuid(uuid),'Invalid UUID');local path=M.profile_file();S.mkdir(S.dirname(path));S.atomic(path,uuid..'\n')
end
function M.saved()
    local rows=M.connections();local remembered=S.trim(S.read(M.profile_file()) or '')
    local matches={};for _,row in ipairs(rows) do if row.uuid==remembered then matches[#matches+1]=row.uuid end end
    if #matches==0 then for _,row in ipairs(rows) do if row.name==M.profile_name then matches[#matches+1]=row.uuid end end end
    if #matches>1 then fail('Multiple Verum Hotspot profiles exist. Rename duplicates in Network Connections.') end
    if matches[1] then
        M.require_ap(matches[1]);if M.setting(matches[1],'ipv4.method')~='shared' then fail('The hotspot must use shared IPv4 in Network Connections.') end
    end
    return matches[1] or ''
end
function M.adapter(preferred)
    for _,line in ipairs(S.lines(M.nm({'--fields','DEVICE,TYPE','device','status'}))) do
        local device,kind=line:match('^(.*):([^:]+)$')
        if kind=='wifi' and (not preferred or preferred=='' or preferred==device) then
            local values=S.lines(M.nm({'--get-values','WIFI-PROPERTIES.AP,WIFI-PROPERTIES.5GHZ','device','show',device}))
            if values[1]=='yes' then return device,values[2]=='yes' end
        end
    end
    fail('No available Wi-Fi adapter supports hotspot mode.')
end
function M.status()
    local active=M.active();local uuid=active[1] or M.saved();local ok,device=pcall(M.adapter)
    return {enabled=#active>0,available=ok,uuid=uuid,ssid=uuid~='' and M.setting(uuid,'802-11-wireless.ssid') or M.ssid,
        device=ok and device or '',band=uuid~='' and M.setting(uuid,'802-11-wireless.band') or '',error=ok and '' or tostring(device)}
end
function M.start()
    if #M.active()>0 then return end
    if not S.which('dnsmasq') then fail('Install dnsmasq to share this connection.') end
    local uuid=M.saved();local preferred=uuid~='' and M.setting(uuid,'connection.interface-name') or ''
    local device,five=M.adapter(preferred=='--' and '' or preferred)
    if uuid=='' then
        uuid=S.trim(assert(S.read('/proc/sys/kernel/random/uuid')))
        local random=assert(io.open('/dev/urandom','rb'));local bytes=random:read(12);random:close()
        local password=bytes:gsub('.',function(c) return string.format('%02x',c:byte()) end)
        M.nm({'connection','add','type','wifi','ifname',device,'con-name',M.profile_name,'ssid',M.ssid,
            'connection.uuid',uuid,'connection.autoconnect','no','802-11-wireless.mode','ap',
            '802-11-wireless.band',five and 'a' or 'bg','802-11-wireless.channel',five and '36' or '1',
            '802-11-wireless-security.key-mgmt','wpa-psk','802-11-wireless-security.proto','rsn',
            '802-11-wireless-security.pairwise','ccmp','802-11-wireless-security.group','ccmp',
            '802-11-wireless-security.pmf','2','802-11-wireless-security.psk',password,'ipv4.method','shared','ipv6.method','disabled'})
    end
    M.remember(uuid);M.nm({'radio','wifi','on'})
    local ok,err=pcall(M.nm,{'connection','up','uuid',uuid,'ifname',device},35)
    if not ok then
        if M.setting(uuid,'802-11-wireless.band')~='a' then fail(err) end
        M.nm({'connection','modify','uuid',uuid,'802-11-wireless.band','bg','802-11-wireless.channel','1'})
        M.nm({'connection','up','uuid',uuid,'ifname',device},35)
    end
end
function M.stop(uuid)
    M.require_ap(uuid);for _,active in ipairs(M.active()) do if active==uuid then M.nm({'connection','down','uuid',uuid},15);return end end
end
function M.qr_payload(ssid,password,hidden)
    local function escape(v) return v:gsub('[\\;,:"]',function(c) return '\\'..c end) end
    return 'WIFI:T:WPA;S:'..escape(ssid)..';P:'..escape(password)..';H:'..tostring(hidden==true)..';;'
end
function M.credentials(uuid)
    M.require_ap(uuid);local password=M.setting(uuid,'802-11-wireless-security.psk',true)
    if password=='' or password=='--' then fail('Hotspot password unavailable. Open hotspot settings to set one.') end
    local ssid=M.setting(uuid,'802-11-wireless.ssid');local hidden=M.setting(uuid,'802-11-wireless.hidden')=='yes'
    local result={uuid=uuid,ssid=ssid,password=password,qr=''}
    if not S.which('qrencode') then result.message='Install qrencode to show the Wi-Fi QR code.';return result end
    local png,code=P.run({'qrencode','-t','PNG','-s','3','-m','4','-o','-'},{input=M.qr_payload(ssid,password,hidden),timeout=5})
    if code~=0 then result.message='Could not generate the Wi-Fi QR code.';return result end
    local base64,rc=P.run({'base64','-w','0'},{input=png,timeout=5})
    if rc==0 then result.qr='data:image/png;base64,'..base64 else result.message='Could not encode the Wi-Fi QR code.' end
    return result
end
function M.main(args)
    local action=args[1] or 'status'
    local ok,result=pcall(function()
        if action=='active' then return #M.active()>0 end
        if action=='status' then return M.status() end
        if action=='credentials' then return M.credentials(args[2]) end
        if action=='edit' then
            M.require_ap(args[2]);M.remember(args[2]);P.detach({'nm-connection-editor','--edit='..args[2]})
            return {message='Stop and start the hotspot after saving changes.'}
        end
        if action=='start' or action=='stop' then
            local runtime=os.getenv('XDG_RUNTIME_DIR') or '/run/user/'..P.uid()
            local lock=P.lock(runtime..'/verum-hotspot.lock');if not lock then fail('Another hotspot action is still running.') end
            local changed,err=pcall(action=='start' and M.start or M.stop,args[2]);S.refresh('wifi')
            if not changed then fail(err) end;return M.status()
        end
        fail('Unknown hotspot action.')
    end)
    if action=='active' then return ok and result and 0 or 1 end
    S.emit(ok and result or {error=tostring(result)});return ok and 0 or 1
end
return M
