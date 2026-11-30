-- Drive the launched tool with the radio and LCD mocks from smoke.lua.
local radio=...
local step=radio.step
local NEXT,PREV,ENTER,EXIT=EVT_VIRTUAL_NEXT,EVT_VIRTUAL_PREV,EVT_VIRTUAL_ENTER,EVT_VIRTUAL_EXIT
local PING,ENTRY,READ,WRITE=0x28,0x2B,0x2C,0x2D
local HOST,DEVICE=0xEA,0xA0
local byte=string.char
local root=byte(0,11)..'Root\0'..byte(1,255)

local function expect(label)
  assert(radio.has(label),'Missing LCD text: '..label)
end

local function entry(id,body,remaining,dest)
  local packet={dest or HOST,DEVICE,id,remaining or 0}
  for i=1,#body do packet[#packet+1]=body:byte(i) end
  assert(#packet<=60,'Mock reply exceeds the CRSF frame size')
  radio.enqueue(ENTRY,packet)
end

local function reply(d,body)
  local chunk=d[4]
  local remaining=math.ceil(#body/56)-chunk-1
  assert(remaining>=0,'Unexpected chunk request')
  entry(d[3],body:sub(chunk*56+1,(chunk+1)*56),remaining)
end

local function gain(value)
  return byte(0,0)..'Gain\0'..byte(value,0,100,10,0)
end

local function command(status,message)
  return byte(0,13)..'Test\0'..byte(status,10)..(message or '')..'\0'
end

local function openDevice(count,onRequest,onPing,serial)
  radio.restart(function(op,d)
    assert(d[2]==HOST)
    if op==PING then
      radio.info(DEVICE,'Bench',count,serial or 1)
      if onPing then onPing() end
    else
      assert(d[1]==DEVICE)
      onRequest(op,d)
    end
    return true
  end)
  step(ENTER); step(); step(EXIT)
  expect('Bench')
  step(ENTER)
end

local function openField(body,onRequest,onPing,serial)
  openDevice(1,function(op,d)
    if onRequest and onRequest(op,d) then return end
    assert(op==READ,'Unexpected parameter write')
    assert(d[3]==0 or d[3]==1)
    reply(d,d[3]==0 and root or body)
  end,onPing,serial)
  for i=1,6 do
    if radio.has('ENT:Open PAGE:Read') then break end
    step()
  end
  expect('ENT:Open PAGE:Read')
  step(ENTER); expect('Parameter 1')
end

local function confirmYes()
  step(NEXT); step(ENTER)
end

local function startCommand()
  step(ENTER); expect('Start command?'); confirmYes()
end

-- A reply addressed to another handset or missing its metadata cannot verify a write.
local function readbackCase(response,result)
  local written=false
  openField(gain(10),function(op,d)
    if op==WRITE then
      assert(not written and d[3]==1 and d[4]==11)
      written=true
      return true
    elseif written then
      assert(op==READ and d[3]==1 and d[4]==0)
      response()
      return true
    end
  end)
  step(ENTER); step(NEXT); step(ENTER); expect('Confirm write?'); confirmYes()
  step(0,60); step(); expect(result)
end
readbackCase(function()
  entry(1,gain(11),0,0xEF); entry(1,gain(10))
end,'Value differs!')
readbackCase(function()
  entry(1,byte(0,0)..'Gain\0'..byte(11))
end,'Write unverified')

-- A duplicate identity is harmless. Distinct identities sharing an address are read-only.
local function clash() radio.info(DEVICE,'Bench',1,2) end
readbackCase(function()
  entry(1,gain(11)); clash()
end,'Address conflict')
for _,body in ipairs({gain(10),command(0)}) do
  openField(body,nil,clash)
  step(ENTER); expect('Parameter 1'); expect('Addr clash: read only')
  step(EXIT); step(EXIT); expect('A0! Bench')
end
openField(gain(10),nil,function() radio.info(DEVICE,'Bench',1,1) end)
step(ENTER); step(NEXT); step(ENTER); step(NEXT)
clash(); step(ENTER); expect('Address conflict')

-- Missing timeout or unterminated info invalidates both the description and a command reply.
local incomplete=byte(0,13)..'Test\0'..byte(0)
for _,body in ipairs({incomplete,incomplete..byte(10)..'missing NUL'}) do
  openField(body)
  step(ENTER); expect('Parameter 1'); expect('ROT:Scroll RTN:Back')
  openField(command(0),function(op)
    if op==WRITE then entry(1,body); return true end
  end)
  startCommand(); step(); expect('Command unverified')
end

-- Drop the response to each side-effecting action. Only POLL may be retried.
for _,lost in ipairs({1,4,5}) do
  local actions={}
  openField(command(0),function(op,d)
    if #actions>0 then assert(op==WRITE,'Command retry sent READ') end
    if op==WRITE then
      actions[#actions+1]=d[4]
      if d[4]==6 then entry(1,command(0,'Done'))
      elseif d[4]~=lost then entry(1,command(3,'Proceed?')) end
      return true
    end
  end)
  startCommand()
  if lost~=1 then
    step(); expect('Device asks confirm')
    step(lost==4 and ENTER or EXIT)
  end
  step(0,500); step(); expect('READY: Done')
  assert(table.concat(actions,',')==(lost==1 and '1,6' or '1,'..lost..',6'))
end

-- Accept a device-initiated completion both between polls and while the prompt is open.
for _,status in ipairs({2,3}) do
  local actions=0
  openField(command(0),function(op,d)
    if op==WRITE then
      assert(d[4]==1); actions=actions+1
      entry(1,command(status,'Working')); return true
    end
  end)
  startCommand(); step()
  local waiting=status==2 and 'PROGRESS' or 'Device asks confirm'
  expect(waiting)
  entry(1,command(0,'Foreign'),0,0xEF); entry(2,command(0,'Other field'))
  step(); expect(waiting)
  entry(1,command(0,'Done')); step(ENTER); expect('READY: Done')
  assert(actions==1)
end

-- Reassemble an unsolicited status. ELRS serves further command chunks on POLL.
for _,elrs in ipairs({false,true}) do
  local started,polled=false,false
  local message=command(0,'Done '..string.rep('x',42))
  local first=elrs and 16 or 1
  openField(command(0),function(op,d)
    if op==WRITE and d[4]==1 then
      started=true; entry(1,command(2)); return true
    elseif started then
      if elrs and not polled then
        assert(op==WRITE and d[4]==6)
        polled=true -- simulate losing this reply
      else
        assert(op==READ and d[4]==1)
        entry(1,message:sub(first+1))
      end
      return true
    end
  end,nil,elrs and 0x454C5253 or 1)
  startCommand(); step(); expect('PROGRESS')
  entry(1,message:sub(1,first),1); step()
  if elrs then assert(polled); step(0,500) end
  step(); expect('READY: Done')
end

-- An unsupported root is optional. An end marker for a numbered field ends the scan.
local ids={}
openDevice(7,function(op,d)
  assert(op==READ and d[3]<=2)
  ids[#ids+1]=d[3]
  reply(d,d[3]==1 and gain(10) or byte(0,127))
end)
step(); step(); step(); expect('Gain')
assert(table.concat(ids,',')=='0,1,2')
openDevice(0,function() error('Empty device received a parameter request') end)
expect('No parameters')

-- Append up to the frame limit and verify the exact bytes of the resulting write.
for _,length in ipairs({55,56}) do
  local value=string.rep('x',length)
  local writes=0
  openField(byte(0,10)..'Label\0'..value..byte(0,80),function(op,d)
    if op==WRITE then
      writes=writes+1
      assert(#d==60 and d[3]==1 and d[60]==0)
      assert(string.char(table.unpack(d,4,59))==value..string.rep(' ',56-length))
      return true
    end
  end)
  step(ENTER); expect('Text: '..length)
  step(NEXT); step(ENTER); step(ENTER); expect('Text: 56')
  step(PREV); step(ENTER); confirmYes()
  assert(writes==1)
end

-- A late final ping still gets its full response window. An unsent probe marks a partial scan.
local started,pings
local function topology(lastProbeAllowed)
  pings=0
  radio.restart(function(op)
    assert(op==PING)
    if getTime()-started<1140 or pings>=lastProbeAllowed then return false end
    pings=pings+1; return true
  end)
  step(NEXT); step(ENTER); started=getTime()
  for i=1,151 do step(0,10) end
end
topology(6); assert(pings==6); expect('Discovering...')
radio.info(DEVICE,'Late reply',0,1); step(0,420)
expect('Reachable: 1'); expect('Late reply'); assert(not radio.has('*'))
topology(5); assert(pings==5); expect('Reachable: 0 *')
