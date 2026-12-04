local S,P,J=require('rice.system'),require('rice.posix'),require('rice.json')
local M={}
local function nm(args,seconds)
    local command={'nmcli','--terse','--escape','no'};for _,v in ipairs(args) do command[#command+1]=v end
    local out,code=P.run(command,{timeout=seconds or 3,env={LC_ALL='C'}});return out:gsub('\n+$',''),code
end
function M.wifi_bar()
    if not S.which('nmcli') then return {text='󰤮',tooltip='NetworkManager is not installed',class=J.array({'disconnected'})} end
    local hotspot=false;local ok,active=pcall(require('rice.hotspot').active);if ok then hotspot=#active>0 end
    local classes=J.array();local note=hotspot and '\nHotspot sharing is on' or ''
    for _,line in ipairs(S.lines(nm({'-f','DEVICE,TYPE,STATE','device','status'}))) do
        local device,kind,state=line:match('^(.-):(.-):(.*)$')
        if kind=='ethernet' and state=='connected' then
            classes[1]='ethernet';if hotspot then classes[2]='hotspot' end
            return {text='󰈀',tooltip='Ethernet · '..device..note,class=classes}
        end
    end
    local ssid='';for _,line in ipairs(S.lines(nm({'-f','NAME,TYPE','connection','show','--active'}))) do
        local name,kind=line:match('^(.*):([^:]+)$');if kind and kind:find('wireless',1,true) then ssid=name;break end
    end
    classes[1]=ssid~='' and 'wifi' or 'disconnected';if hotspot then classes[2]='hotspot' end
    return {text=ssid~='' and '󰤨' or '󰤮',tooltip='Wi-Fi · '..(ssid~='' and ssid or 'not connected')..note,class=classes}
end
function M.bt_devices(connected)
    local args={'bluetoothctl','devices'};if connected then args[#args+1]='Connected' end
    local out=P.run(args,{timeout=3});local rows={}
    for _,line in ipairs(S.lines(out)) do local mac,name=line:match('^Device (%S+) (.*)$');if mac then rows[#rows+1]={mac=mac,name=name} end end
    return rows
end
function M.bt_power()
    local out,code=P.run({'bluetoothctl','show'},{timeout=2});return code==124 and 'unknown' or out:match('Powered:%s*(%S+)') or 'no'
end
function M.bt_bar()
    if not S.which('bluetoothctl') then return {text='󰂲',tooltip='bluetoothctl missing — install bluez-utils',class=J.array({'off'})} end
    local powered=M.bt_power();local connected=M.bt_devices(true)[1]
    if connected then return {text='󰂱',tooltip='Bluetooth · '..connected.name,class=J.array({'connected'})} end
    if powered=='yes' or powered=='unknown' then return {text='󰂯',tooltip=powered=='unknown' and 'Bluetooth · starting up' or 'Bluetooth · on, nothing connected',class=J.array({'on'})} end
    return {text='󰂲',tooltip='Bluetooth · off',class=J.array({'off'})}
end
function M.wifi_menu()
    local R=require('rice.rofi');local radio,code=nm({'radio','wifi'},2)
    if code==0 and radio=='disabled' then
        if R.choose({'Turn Wi-Fi on','Close'},'dropdown-right','Wi-Fi off')=='Turn Wi-Fi on' then nm({'radio','wifi','on'}) end;return
    end
    P.detach({'nmcli','device','wifi','rescan'})
    local rows,seen={},{}
    for _,line in ipairs(S.lines(nm({'-f','IN-USE,SIGNAL,SECURITY,SSID','device','wifi','list','--rescan','no'}))) do
        local active,signal,security,ssid=line:match('^(.-):(.-):(.-):(.*)$')
        if ssid and ssid~='' and not seen[ssid] then
            rows[#rows+1]={key='network',ssid=ssid,secured=security~='' and security~='--',label=(active=='*' and '󰤨 ' or '󰤥 ')..ssid..' · '..signal..'%'..(active=='*' and ' ✓' or '')};seen[ssid]=true
        end
    end
    for _,action in ipairs({{'rescan','Rescan networks'},{'hotspot','Hotspot settings'},{'off','Turn Wi-Fi off'},{'advanced','Advanced settings'}}) do rows[#rows+1]={key=action[1],label=action[2]} end
    local row=R.choose(rows,'dropdown-right','Wi-Fi');if not row then return end
    if row.key=='off' then nm({'radio','wifi','off'})
    elseif row.key=='advanced' then P.detach({'nm-connection-editor'})
    elseif row.key=='rescan' then nm({'device','wifi','rescan'},10);return M.wifi_menu()
    elseif row.key=='hotspot' then local uuid=require('rice.hotspot').saved();if uuid~='' then require('rice.hotspot').main({'edit',uuid}) else require('rice.hotspot').main({'start'}) end
    elseif row.key=='network' then
        local _,rc=nm({'connection','up','id',row.ssid},30)
        if rc~=0 then
            local args={'device','wifi','connect',row.ssid}
            if row.secured then local password=R.input('dropdown-right','Password for '..row.ssid,true);if not password or password=='' then return end
                args[#args+1]='password';args[#args+1]=password end
            _,rc=nm(args,30)
        end
        S.notify(rc==0 and 'Connected' or 'Connection failed',row.ssid)
    end
    S.refresh('wifi')
end
function M.bt_menu(pairing)
    local R=require('rice.rofi');local powered=M.bt_power()
    if powered~='yes' and powered~='unknown' then
        if R.choose({'Turn Bluetooth on','Close'},'dropdown-right','Bluetooth off')=='Turn Bluetooth on' then S.checked({'bluetoothctl','power','on'}) end;return
    end
    if pairing then S.notify('Scanning…','Looking for nearby Bluetooth devices');P.run({'bluetoothctl','--timeout','8','scan','on'},{timeout=10}) end
    local connected={};for _,row in ipairs(M.bt_devices(true)) do connected[row.mac]=true end
    local rows={};for _,row in ipairs(M.bt_devices()) do rows[#rows+1]={mac=row.mac,name=row.name,label=row.name..(connected[row.mac] and ' · connected ✓' or ' · paired')} end
    for _,action in ipairs({{'scan','Scan & pair new device'},{'off','Turn Bluetooth off'},{'manager','Bluetooth manager'}}) do rows[#rows+1]={key=action[1],label=action[2]} end
    local row=R.choose(rows,'dropdown-right',pairing and 'Pair device' or 'Bluetooth');if not row then return end
    if row.key=='off' then S.checked({'bluetoothctl','power','off'})
    elseif row.key=='manager' then P.detach({'blueman-manager'})
    elseif row.key=='scan' then return M.bt_menu(true)
    elseif row.mac then
        if pairing then S.run({'bluetoothctl','pair',row.mac});S.run({'bluetoothctl','trust',row.mac}) end
        local action=connected[row.mac] and 'disconnect' or 'connect'
        local _,rc=S.run({'bluetoothctl',action,row.mac});S.notify(rc==0 and (action=='connect' and 'Connected' or 'Disconnected') or 'Connection failed',row.name)
    end
    S.refresh('bluetooth')
end
return M
