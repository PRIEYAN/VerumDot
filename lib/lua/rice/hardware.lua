local S,P,Paths,H=require('rice.system'),require('rice.posix'),require('rice.paths'),require('rice.hypr')
local M={}
local function first(commands)
    for _,args in ipairs(commands) do if S.which(args[1]) and select(2,S.run(args))==0 then return true end end
    error('No backend accepted the requested change',0)
end
function M.volume()
    local out,rc=S.run({'pamixer','--get-volume'});if rc==0 and tonumber(out) then return tonumber(out) end
    out,rc=S.run({'wpctl','get-volume','@DEFAULT_AUDIO_SINK@'});assert(rc==0,'Audio sink is unavailable');return math.floor(assert(tonumber(out:match('Volume:%s*([%d.]+)')))*100)
end
function M.muted(mic)
    local args=mic and {'pamixer','--default-source','--get-mute'} or {'pamixer','--get-mute'}
    local out,rc=S.run(args);if rc==0 then return out=='true' end
    out,rc=S.run({'wpctl','get-volume',mic and '@DEFAULT_AUDIO_SOURCE@' or '@DEFAULT_AUDIO_SINK@'});return rc==0 and out:find('MUTED',1,true)~=nil
end
function M.audio(action,value)
    if action=='set' then
        local pct=S.clamp(assert(tonumber(value),'Volume must be numeric'),0,150)
        first({{'pamixer','--allow-boost','--set-limit','150','--set-volume',tostring(pct)},
            {'wpctl','set-volume','-l','1.5','@DEFAULT_AUDIO_SINK@',pct..'%'},{'pactl','set-sink-volume','@DEFAULT_SINK@',pct..'%'}})
    elseif action=='up' or action=='down' then
        local sign=action=='up' and '+' or '-'
        first({{'wpctl','set-volume','-l','1.5','@DEFAULT_AUDIO_SINK@','5%'..sign},
            {'pamixer','--allow-boost','--set-limit','150',action=='up' and '-i' or '-d','5'},
            {'pactl','set-sink-volume','@DEFAULT_SINK@',sign..'5%'}})
    elseif action=='mute' or action=='mic' then
        local mic=action=='mic'
        first({{'wpctl','set-mute',mic and '@DEFAULT_AUDIO_SOURCE@' or '@DEFAULT_AUDIO_SINK@','toggle'},
            mic and {'pamixer','--default-source','-t'} or {'pamixer','-t'},
            {'pactl',mic and 'set-source-mute' or 'set-sink-mute',mic and '@DEFAULT_SOURCE@' or '@DEFAULT_SINK@','toggle'}})
    else error('Usage: volume-control.lua up|down|mute|mic|set NUMBER',0) end
    S.refresh(action=='mic' and 'mic' or 'volume')
end
function M.brightness()
    local current=tonumber((S.run({'brightnessctl','get'})));local maximum=tonumber((S.run({'brightnessctl','max'})))
    return current and maximum and maximum>0 and math.floor(current*100/maximum) or 100
end
function M.boost() return tonumber(S.state_get('brightness-boost','1.0',function(v) return tonumber(v)~=nil end)) end
function M.apply_boost(factor)
    factor=S.clamp(factor,1,2);S.state_set('brightness-boost',string.format('%.2f',factor))
    if factor<=1 then H.option('decoration.screen_shader','""','decoration:screen_shader','');return end
    S.mkdir(Paths.shaders);local path=Paths.shaders..'/active_boost.glsl'
    S.atomic(path,string.format([[#version 300 es
precision mediump float;
in vec2 v_texcoord;
layout(location = 0) out vec4 fragColor;
uniform sampler2D tex;
void main() {
 vec4 pixColor = texture(tex, v_texcoord);
 vec3 factor = vec3(float(%.2f));
 pixColor.rgb = clamp(pixColor.rgb * factor, vec3(0.0), vec3(1.0));
 fragColor = pixColor;
}
]],factor))
    H.option('decoration.screen_shader',H.quote(path),'decoration:screen_shader',path)
end
function M.brightness_action(action,value)
    if action=='get' then return string.format('hardware=%d%% boost=%sx effective=%d%%',M.brightness(),M.boost(),M.boost()*100) end
    if action=='set' then S.checked({'brightnessctl','set',S.clamp(assert(tonumber(value),'Brightness must be numeric'),5,100)..'%'})
    elseif action=='reset' then M.apply_boost(1)
    elseif action=='up' then if M.brightness()<100 then S.checked({'brightnessctl','set','+5%'});M.apply_boost(1) else M.apply_boost(M.boost()+.05) end
    elseif action=='down' then if M.boost()>1 then M.apply_boost(M.boost()-.05) else S.checked({'brightnessctl','set',math.max(10,M.brightness()-5)..'%'}) end
    else error('Usage: brightness-control.lua up|down|set NUMBER|reset|get',0) end
    S.refresh('brightness')
end
function M.eye_intensity()
    local processes=S.run({'pgrep','-ax','hyprsunset'})
    local kelvin=processes:match('%-%-temperature%s+(%d+)') or processes:match('%-t%s+(%d+)')
    if kelvin then return S.clamp(math.floor((6500-tonumber(kelvin))/50),0,100),true end
    return tonumber(S.state_get('eye-comfort-intensity','70',function(v) return tonumber(v) and tonumber(v)>=0 and tonumber(v)<=100 end)),false
end
function M.eye(action,value)
    local intensity,enabled=M.eye_intensity()
    if action=='status' then return {enabled=enabled,intensity=intensity,available=S.which('hyprsunset')~=nil} end
    if value then intensity=assert(tonumber(value),'Intensity must be numeric');assert(intensity>=0 and intensity<=100,'Intensity must be between 0 and 100') end
    assert(S.which('hyprsunset'),'hyprsunset is not installed');local lock=assert(S.lock('eye-comfort'),'another eye-comfort change is in flight')
    if action=='toggle' then action=enabled and 'off' or 'on' end
    assert(action=='on' or action=='off','Unknown eye-comfort action')
    S.run({'pkill','-x','hyprsunset'})
    for _=1,20 do if select(2,S.run({'pgrep','-x','hyprsunset'}))~=0 then break end;P.sleep(.05) end
    assert(select(2,S.run({'pgrep','-x','hyprsunset'}))~=0,'Could not stop the previous eye-comfort process')
    if action=='on' then P.detach({'hyprsunset','-t',tostring(6500-intensity*50)});P.sleep(.1);assert(select(2,S.run({'pgrep','-x','hyprsunset'}))==0,'Could not start eye comfort') end
    S.state_set('eye-comfort-intensity',intensity);S.refresh('brightness')
end
function M.power_mode()
    local profile,rc=S.run({'powerprofilesctl','get'});local modes={balanced='normal',performance='performance',['power-saver']='battery'}
    if rc==0 and modes[profile] then return modes[profile] end
    return S.state_get('power-mode','normal',function(v) return v=='normal' or v=='performance' or v=='battery' end)
end
function M.fan_device()
    for _,name in ipairs(P.list('/sys/class/hwmon')) do local dir='/sys/class/hwmon/'..name
        if S.trim(S.read(dir..'/name'))=='hp' and S.exists(dir..'/pwm1_enable') then return dir..'/pwm1_enable' end
    end
end
function M.fan_mode() return S.state_get('fan-mode','auto',function(v) return v=='auto' or v=='normal' or v=='max' end) end
function M.fan_pwm(mode,power)
    assert(mode=='auto' or mode=='normal' or mode=='max','Invalid fan mode')
    return (mode=='max' or (mode=='auto' and power=='performance')) and 0 or 2
end
function M.fan_apply()
    local device=assert(M.fan_device(),'No supported hp-wmi fan node');local target=tostring(M.fan_pwm(M.fan_mode(),M.power_mode()))
    if S.trim(S.read(device))~=target then assert(S.write(device,target),'Fan node is not writable; install the hp-wmi udev rule') end
end
function M.fan(action,value)
    if action=='get' then return M.fan_mode() end
    if action=='cycle' then value=({auto='normal',normal='max',max='auto'})[M.fan_mode()];action='set' end
    if action=='set' then M.fan_pwm(value,'normal');S.state_set('fan-mode',value);M.fan_apply();S.notify('Fan · '..value,'');return end
    if action=='apply' then M.fan_apply();return end
    if action=='status' then local device=M.fan_device();if not device then return 'unsupported' end
        local dir=S.dirname(device);return string.format('setting=%s mode=%s pwm1_enable=%s rpm=%s/%s',M.fan_mode(),M.power_mode(),S.trim(S.read(device)),S.trim(S.read(dir..'/fan1_input') or '0'),S.trim(S.read(dir..'/fan2_input') or '0')) end
    error('Unknown fan action',0)
end
function M.power_set(mode)
    local profiles={normal='balanced',performance='performance',battery='power-saver'}
    assert(profiles[mode],'Unknown power mode')
    if S.which('powerprofilesctl') then S.checked({'powerprofilesctl','set',profiles[mode]})
    elseif S.which('cpupower') then S.checked({'sudo','cpupower','frequency-set','-g',({normal='ondemand',performance='performance',battery='powersave'})[mode]})
    else error('No power profile backend',0) end
    S.state_set('power-mode',mode);pcall(M.fan_apply);S.refresh('battery');S.notify(({normal='ツ',performance='(ᗒᗣᗕ)՞',battery='(˶ᵔ ᵕ ᵔ˶)'})[mode],'')
end
return M
