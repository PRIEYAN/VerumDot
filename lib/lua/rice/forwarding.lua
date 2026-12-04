local S,P=require('rice.system'),require('rice.posix')
local M={}
function M.run()
    assert(P.uid()==0,'Hotspot forwarding requires root.');P.C.setenv('PATH','/usr/sbin:/usr/bin:/sbin:/bin',1);P.C.setenv('LC_ALL','C',1)
    local lock=P.lock('/run/verum-hotspot-forwarding.lock',10);if not lock then return end
    local function iptables(...)
        local args={'iptables','-w','5'};for _,v in ipairs({...}) do args[#args+1]=v end;return select(2,S.run(args))==0
    end
    if not iptables('-n','-L','DOCKER-USER') then return end
    local chain='VERUM-HOTSPOT';if not iptables('-n','-L',chain) then assert(iptables('-N',chain)) end;assert(iptables('-F',chain))
    local route=S.run({'ip','-4','route','get','1.1.1.1'});local uplink=route:match('%f[%w]dev%s+(%S+)');local count=0
    if uplink then
        for _,line in ipairs(S.lines(S.run({'nmcli','-t','-e','no','-f','UUID,TYPE,DEVICE','connection','show','--active'}))) do
            local uuid,kind,device=line:match('^([^:]+):([^:]+):([^:]+)$')
            if kind=='802-11-wireless' and device~=uplink then
                local mode,rc=S.run({'nmcli','-g','802-11-wireless.mode','connection','show','uuid',uuid})
                local method,rc2=S.run({'nmcli','-g','ipv4.method','connection','show','uuid',uuid})
                if rc==0 and rc2==0 and mode=='ap' and method=='shared' then
                    local subnet=S.run({'ip','-4','route','show','dev',device,'proto','kernel','scope','link'}):match('^(%S+)')
                    if subnet then
                        assert(iptables('-A',chain,'-i',device,'-o',uplink,'-s',subnet,'-m','conntrack','--ctstate','NEW,ESTABLISHED,RELATED','-j','ACCEPT'))
                        assert(iptables('-A',chain,'-i',uplink,'-o',device,'-d',subnet,'-m','conntrack','--ctstate','ESTABLISHED,RELATED','-j','ACCEPT'));count=count+1
                    end
                end
            end
        end
    end
    if count>0 then if not iptables('-C','DOCKER-USER','-j',chain) then assert(iptables('-I','DOCKER-USER','1','-j',chain)) end
    elseif iptables('-C','DOCKER-USER','-j',chain) then assert(iptables('-D','DOCKER-USER','-j',chain)) end
end
return M
