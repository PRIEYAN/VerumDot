#!/usr/bin/env luajit
local root=arg[0]:match('^(.*)/tests/[^/]+$') or '.'
package.path=root..'/lib/lua/?.lua;'..package.path
local S,P,Paths=require('rice.system'),require('rice.posix'),require('rice.paths')
root=S.checked({'realpath',root});Paths.init(root)
local M=require('rice.lockscreen_media')
local dir=S.checked({'mktemp','-d'});Paths.run=dir
local native_run=P.run
local calls={}
local status='Playing';local opened=true
P.run=function(args,options)
    calls[#calls+1]=args
    if args[1]=='pgrep' then return '',opened and 0 or 1 end
    if args[1]~='playerctl' then return native_run(args,options) end
    if not status then return '',1 end
    if args[4]=='status' then return status..'\n',0 end
    if args[4]=='metadata' then return 'A & <song>\nதமிழ் artist\nhttps://i.scdn.co/image/abc123\n188106000\n',0 end
    if args[4]=='position' then return '93.5\n',0 end
    if args[4]=='shuffle' then return 'On\n',0 end
    if args[4]=='loop' then return 'None\n',0 end
    return '',0
end
local state=M.snapshot()
assert(state.title=='A & <song>' and state.artist=='தமிழ் artist')
assert(state.position==93.5 and state.length==188.106 and state.shuffle)
local svg=M.svg(state)
assert(svg:find('A &amp; &lt;song&gt;',1,true))
assert(svg:find('தமிழ் artist',1,true))
M.render(state,nil,dir..'/playing.png')
status='Paused';state=M.snapshot();assert(state and state.status=='Paused')
M.render(state,nil,dir..'/paused.png')
status='Stopped';assert(M.snapshot().status=='Stopped')
status=nil;assert(M.snapshot().title=='Spotify')
opened=false;assert(M.snapshot()==nil)
M.render(nil,nil,dir..'/closed.png')
assert(S.read(dir..'/closed.png'):sub(1,8)=='\137PNG\r\n\26\n')
-- URL policy rejects local/private endpoints without executing a fetch.
local before=#calls
for _,url in ipairs({'file:///etc/passwd','http://127.0.0.1/private','https://i.scdn.co.evil/image/a','https://i.scdn.co/image/a;id'}) do
    assert(M.art({art=url},dir)==nil)
end
assert(#calls==before)
status='Playing'
for _,action in ipairs({'previous','next','play-pause','shuffle','loop'}) do M.action(action) end
assert(calls[#calls][4]=='loop' and calls[#calls][5]=='Track')
assert(not pcall(M.action,'arbitrary-command'))
-- Palette extraction uses real PNG decoding, and is cached between frames.
local png,rc=P.run({'rsvg-convert'},{input='<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="#3169bb"/></svg>',timeout=3})
assert(rc==0)
local encoded=P.run({'base64','-w0'},{input=png,timeout=1})
local colored={status='Playing',art='palette-test',title='Color test',artist='',length=60,position=0}
assert(M.art_color(colored,encoded,dir)=='#3169bb')
local count=#calls
assert(M.art_color(colored,encoded,dir)=='#3169bb' and #calls==count)
assert(M.icon_color('#000000')=='#ffffff' and M.icon_color('#ffffff')=='#000000')
local popup=M.svg(colored,encoded,true,'#3169bb')
assert(popup:find('rx="27" fill="#3169bb"',1,true))
colored.status='Stopped'
assert(M.art_color(colored,encoded,dir)=='#000000')
local empty=M.svg(nil,nil,true)
assert(empty:find('rx="27" fill="#000000"',1,true))
assert(empty:find('M523 157 L546 172 L523 187 Z" fill="#ffffff"',1,true))
assert(M.svg(nil,nil,false):find('<g',1,true)==nil)
assert(M.svg(colored,encoded,false,'#3169bb'):find('rx="27" fill="#efdcff"',1,true))
M.render(nil,nil,dir..'/empty-popup.png',true)
P.run=native_run
print('Passed: real artwork palette, palette cache, icon contrast, empty popup colors, lock-screen isolation')
print('Passed: playing/paused/stopped/open/closed, Unicode and escaping, PNG rendering, artwork URL policy, playback actions')
print('Render fixtures: '..dir)
