-- Shared CRSF transport and DEVICE_INFO parser. V1.1.1
local HOST = 0xEA -- change to 0xEF only if required by your link
local PING, INFO, ENTRY, READ, WRITE = 0x28,0x29,0x2B,0x2C,0x2D
local PROBES = {0x00,0xA0,0xEE,0xEC,0xC8,0x00}
local function hx(n) return string.format('%02X',n) end
local function bytes(d,a,b)
  local s=''
  for i=a,b do s=s..string.char(d[i]) end
  return s
end
local function push(c,d) return crossfireTelemetryPush(c,d)==true end
local function probeDevices(s,now)
  if s.probe>#PROBES then return now>=s.next+350,false end
  if now-s.started>1500 then return true,true end
  if now>=s.next and push(PING,{PROBES[s.probe],HOST}) then
    s.probe=s.probe+1; s.next=now+70
  end
  return false
end
local function deviceInfo(d)
  if not d or #d<3 then return nil end
  local a=d[2]
  if a==0 or a==HOST or (d[1]~=HOST and d[1]~=0xEA and d[1]~=0xEF) then return nil end
  local i=3
  while i<=#d and d[i]~=0 do i=i+1 end
  if i+14>#d then return nil end
  local ident=''
  for k=i+1,i+12 do ident=ident..hx(d[k]) end
  return {addr=a,name=bytes(d,3,i-1),count=d[i+13],version=d[i+14],ident=ident,
    elrs=d[i+1]==69 and d[i+2]==76 and d[i+3]==82 and d[i+4]==83}
end
local function recordDevice(s,d)
  local dev=deviceInfo(d)
  if not dev then return end
  local prev=s.byAddr[dev.addr]
  if prev then
    prev.replies=prev.replies+1
    if prev.ident~=dev.ident or prev.name~=dev.name then
      prev.conflict=true
    elseif s.mode=='discover' or s.mode=='manualping' then
      prev.count=dev.count; prev.version=dev.version
    end
    return prev
  end
  dev.replies=1; s.byAddr[dev.addr]=dev; s.devices[#s.devices+1]=dev
  return dev
end
return {HOST=HOST,PING=PING,INFO=INFO,ENTRY=ENTRY,READ=READ,WRITE=WRITE,
  hx=hx,bytes=bytes,push=push,pop=crossfireTelemetryPop,deviceInfo=deviceInfo,
  recordDevice=recordDevice,probeDevices=probeDevices,PROBES=PROBES}
