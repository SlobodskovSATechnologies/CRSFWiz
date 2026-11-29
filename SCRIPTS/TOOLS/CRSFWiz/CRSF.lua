-- Shared CRSF transport and DEVICE_INFO parser. V1.1.0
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
return {HOST=HOST,PING=PING,INFO=INFO,ENTRY=ENTRY,READ=READ,WRITE=WRITE,
  PROBES=PROBES,hx=hx,bytes=bytes,push=push,pop=crossfireTelemetryPop,deviceInfo=deviceInfo}
