-- Read-only logical reachability view. V1.1.1
local C,G=...
local HOST,INFO,hx=C.HOST,C.INFO,C.hx
local ROWS,clamp,header,line,foot,wrap=G.ROWS,G.clamp,G.header,G.line,G.foot,G.wrap
local S={}
local function beginDiscovery()
  S={mode='discover',devices={},byAddr={},probe=1,next=getTime(),sel=1,partial=false}
  S.started=S.next
end
local function endDiscovery(partial)
  S.partial=partial; S.mode='topology'; S.sel=1
end
local function receive()
  for j=1,6 do
    local c,d=C.pop()
    if not c then break end
    if c==INFO and S.mode=='discover' then C.recordDevice(S,d) end
  end
end
local function tick()
  if S.mode~='discover' then return end
  local done,partial=C.probeDevices(S,getTime())
  if done then endDiscovery(partial) end
end
local function topologyDetails(d)
  local a={}
  wrap(a,d.name); wrap(a,'Address: 0x'..hx(d.addr))
  wrap(a,'Serial: '..string.sub(d.ident,1,8))
  wrap(a,'HW ID: '..string.sub(d.ident,9,16))
  wrap(a,'FW ID: '..string.sub(d.ident,17,24))
  wrap(a,'Params: '..d.count..' Ver:'..d.version)
  wrap(a,'Replies: '..d.replies)
  if d.conflict then wrap(a,'Possible addr clash') end
  wrap(a,'Physical links unknown')
  return a
end
local function draw()
  lcd.clear()
  local m=S.mode
  if m=='discover' then
    header('Topology: Scan'); line(2,'Discovering...',false); line(3,'Devices: '..#S.devices,false); foot('RTN: Stop')
  elseif m=='topology' then
    header('Reachable: '..#S.devices..(S.partial and ' *' or ''))
    -- The trunk denotes logical reachability, never direct physical links.
    line(1,'Host '..hx(HOST)..' / logical',false)
    if #S.devices==0 then line(2,'No replies',false) end
    local n=math.max(1,ROWS-1)
    local first=math.max(0,S.sel-n)
    for j=1,n do
      local k=first+j; local d=S.devices[k]
      if d then line(j+1,'|-'..hx(d.addr)..(d.conflict and '! ' or ' ')..d.name,k==S.sel) end
    end
    foot('ENT:Info PAGE:Scan')
  elseif m=='topodetails' then
    header('Topology: Device')
    for i=1,ROWS do
      local l=S.topoDetails[S.detailOff+i]; if l then line(i,l,false) end
    end
    foot('ROT:Scroll RTN:Back')
  end
end
local function run(event)
  if event==nil then return 0 end
  local delta,enter,exit,page=G.events(event)
  local m=S.mode
  if m=='discover' then
    if exit then endDiscovery(true) end
  elseif m=='topology' then
    S.sel=clamp(S.sel+delta,1,math.max(1,#S.devices))
    if exit then return 2
    elseif page then beginDiscovery()
    elseif enter and S.devices[S.sel] then
      S.topoDetails=topologyDetails(S.devices[S.sel]); S.detailOff=0; S.mode='topodetails'
    end
  elseif m=='topodetails' then
    S.detailOff=clamp(S.detailOff+delta,0,math.max(0,#S.topoDetails-ROWS))
    if exit then S.mode='topology' end
  end
  receive(); tick(); draw(); return 0
end
return {init=beginDiscovery,run=run}
