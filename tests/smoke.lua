local root=arg[1]
LCD_W,LCD_H,INVERS=128,64,1
EVT_VIRTUAL_NEXT,EVT_VIRTUAL_PREV,EVT_VIRTUAL_ENTER,EVT_VIRTUAL_EXIT,EVT_VIRTUAL_NEXT_PAGE,EVT_VIRTUAL_PREV_PAGE,EVT_VIRTUAL_ENTER_LONG=1,2,3,4,5,6,7
local screen,now,queue,loads={},{},{},{}
now=0
lcd={clear=function() screen={} end,drawText=function(x,y,s,f) screen[#screen+1]={x,y,s,f} end}
function loadScript(path,mode) loads[#loads+1]=path; assert(mode=='tx'); return loadfile(root..path) end
function getTime() return now end
local function enqueue(c,d) queue[#queue+1]={c,d} end
function crossfireTelemetryPop() if #queue==0 then return nil end; local item=table.remove(queue,1); return item[1],item[2] end
local function raw32(n) return string.char(math.floor(n/16777216)%256,math.floor(n/65536)%256,math.floor(n/256)%256,n%256) end
local function info(a,name,count,serial)
  local d={0xEA,a}; for i=1,#name do d[#d+1]=name:byte(i) end; d[#d+1]=0
  local fields=raw32(serial)..raw32(1)..raw32(65536)..string.char(count,1)
  for i=1,#fields do d[#d+1]=fields:byte(i) end; enqueue(0x29,d)
end
local setting=25
local function param(id)
  if id==0 then return string.char(0,11)..'Root\0'
  elseif id==1 then return string.char(0,11)..'General\0'
  elseif id==2 then return string.char(1,8)..'Sample rate\0'..raw32(setting)..raw32(1)..raw32(100)..raw32(25)..string.char(0)..raw32(1)..'Hz\0'
  elseif id==3 then return string.char(0,12)..'Version\0'..'1.0\0'
  elseif id==4 then return string.char(0,9)..'Display\0'..'Off;On\0'..string.char(1,0,1,1)..'\0'
  elseif id==5 then return string.char(0,10)..'Label\0'..'Bench\0'..string.char(12) end
end
function crossfireTelemetryPush(c,d)
  if c==0x28 then
    if d[1]==0 or d[1]==0xA0 then info(0xA0,'Lab Device',5,1) end
    if d[1]==0 or d[1]==0xEE then info(0xEE,'Adapter',0,2) end
    if d[1]==0 or d[1]==0xEC then info(0xEC,'Sensor',0,3) end
    if d[1]==0 or d[1]==0xC8 then info(0xC8,'Controller',0,4) end
  elseif c==0x2C then
    local p=assert(param(d[3])); local response={0xEA,d[1],d[3],0}
    for i=1,#p do response[#response+1]=p:byte(i) end; enqueue(0x2B,response)
  elseif c==0x2D then assert(d[3]==2); setting=d[7] end
  return true
end
local script=assert(loadfile(root..'/SCRIPTS/TOOLS/CRSFWiz.lua'))()
local function step(e,dt) now=now+(dt or 10); return script.run(e or 0) end
local function wait(n) for i=1,n do assert(step(0,10)==0) end end
local function has(s) for _,r in ipairs(screen) do if r[3]:find(s,1,true) then return true end end end
local function snap(name)
 print('SCREEN\t'..name)
 for _,r in ipairs(screen) do print(r[1]..'\t'..r[2]..'\t'..r[4]..'\t'..r[3]) end
end
script.init(); step(); local probe=io.open(root..'/SCRIPTS/TOOLS/CRSFWiz/GUI.lua','r'); local modular=probe~=nil; if probe then probe:close() end
if modular then assert(#loads==1 and loads[1]:find('GUI.lua',1,true)); assert(has('V1.1.1')); snap('home'); step(3); assert(#loads==3 and loads[3]:find('Parameters.lua',1,true)); step() end
snap('discovery'); wait(100); assert(has('Lab Device')); snap('devices')
step(3); wait(20); assert(has('+General')); assert(not has('Sample rate')); snap('parameters'); step(3); assert(has('-General')); assert(has('Sample rate')); snap('expanded'); step(1); step(3); assert(has('Sample rate')); snap('details'); step(3); assert(has('Old: 25')); step(1); assert(has('New: 26')); snap('edit'); step(3); snap('confirm'); step(1); step(3); wait(20); assert(has('Readback OK')); assert(setting==26); snap('readback'); step(3); wait(20); step(4); assert(has('Lab Device'))
if modular then
 assert(step(4)==0); assert(has('Topology')); step(1); step(3); assert(#loads==5 and loads[5]:find('Topology.lua',1,true)); step(); snap('topology-scan'); wait(100); assert(has('Reachable: 4')); assert(has('Host EA / logical')); snap('topology'); step(3); assert(has('Serial:')); snap('topology-details'); step(4); step(5); wait(100); assert(has('Reachable: 4')); step(4); assert(has('V1.1.1')); assert(step(4)==2)
else assert(step(4)==2) end
if modular then
  local function restart(respond)
    now=0; queue={}; crossfireTelemetryPush=respond
    script.init(); step()
  end
  assert(loadfile(root..'/tests/protocol.lua'))({
    restart=restart,step=step,has=has,info=info,enqueue=enqueue
  })
end
print('PASS')
