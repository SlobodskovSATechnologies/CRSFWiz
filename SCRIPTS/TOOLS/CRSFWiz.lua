-- TNS|CRSF Parameters Wizard|TNE
-- V1.0.0 | EdgeTX monochrome (Boxer). No table library, no dependencies.
-- Read/write CRSF parameters. Operate on a disarmed, secured bench system.
-- Protocol: https://github.com/tbs-fpv/tbs-crsf-spec/blob/main/crsf.md
local HOST = 0xEA -- change to 0xEF only if required by your link
local PING, INFO, ENTRY, READ, WRITE = 0x28,0x29,0x2B,0x2C,0x2D
local TIMEOUT, RETRIES, BUSY_LIMIT = 500,3,300 -- 10 ms ticks
local MAX_DATA = 4096 -- bounded assembled parameter; larger entries are reported
local PROBES = {0x00,0xA0,0xEE,0xEC,0xC8,0x00}
local TYPES = {[0]='UINT8','INT8','UINT16','INT16','UINT32','INT32',
  'TYPE06','TYPE07','FLOAT','SELECT','STRING','FOLDER','INFO','COMMAND'}
local SHORT = {[0]='U8','I8','U16','I16','U32','I32','06','07','FLOAT','SEL','STR','DIR','INFO','CMD'}
local CMD = {[0]='READY','START','PROGRESS','CONFIRM?','CONFIRM','CANCEL','POLL'}
local S = {}
local W,H = LCD_W or 128,LCD_H or 64
local ROWS = math.max(1, math.floor((H-18)/9))
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function hx(n) return string.format('%02X',n) end
local function typename(p,short)
  if not p.kind then return 'ERR' end
  return (short and SHORT[p.kind] or TYPES[p.kind]) or ('0x'..hx(p.kind))
end
local function z(s,i)
  local j=string.find(s,'\0',i,true)
  if not j then return nil,i end
  return string.sub(s,i,j-1),j+1
end
local function bytes(d,a,b)
  local s=''
  for i=a,b do s=s..string.char(d[i]) end
  return s
end
-- Force floating arithmetic to avoid signed 32-bit integer overflow on radio.
local function number(s,i,n,signed)
  if i+n-1>#s then return nil,i end
  local v=string.byte(s,i)+0.0
  if signed and v>=128 then v=v-256 end
  for k=i+1,i+n-1 do v=v*256+string.byte(s,k) end
  return v,i+n
end
local function fmt(v,prec)
  if v==nil then return '?' end
  if type(v)=='string' then return v end
  prec=clamp(prec or 0,0,9)
  return string.format('%.'..prec..'f',v/10^prec)
end
local function options(s)
  local o,i={},1
  while true do
    local j=string.find(s,';',i,true)
    o[#o+1]=string.sub(s,i,j and j-1 or #s)
    if not j then break end
    i=j+1
  end
  return o
end
local function decode(id,s)
  if #s<2 then return nil end
  local par,raw=string.byte(s,1,2)
  local t=raw%128
  if t==127 then return {id=id,kind=t,parent=par,name='OUT_OF_RANGE'} end
  local name,i=z(s,3)
  if not name then return nil end
  local p={id=id,parent=par,kind=t,name=name,hidden=raw>=128,raw=raw}
  if t<=5 or t==8 then
    local n= t==8 and 4 or (t<2 and 1 or (t<4 and 2 or 4))
    local signed=t==8 or t%2==1
    p.width=n
    -- Legacy integer parameters: current, min, max, default, unit.
    p.value,i=number(s,i,n,signed); p.min,i=number(s,i,n,signed)
    p.max,i=number(s,i,n,signed); p.default,i=number(s,i,n,signed)
    p.step=1; p.prec=0
    if t==8 then
      p.prec=string.byte(s,i); i=i+1
      p.step,i=number(s,i,4,true)
    end
    p.unit=z(s,i)
    p.editable=p.value~=nil and p.min~=nil and p.max~=nil and p.default~=nil
      and p.prec~=nil and p.prec<=9 and p.step~=nil and p.step>0
      and p.min<=p.value and p.value<=p.max and p.unit~=nil
    -- Some embedded Lua builds use single-precision numbers. Do not write
    -- integers outside their exactly representable range on those builds.
    if p.editable and 16777216.0+1.0==16777216.0 and
       (math.abs(p.min)>16777215 or math.abs(p.max)>16777215) then
      p.editable=false; p.note='Numeric precision limit'
    end
  elseif t==9 then
    local opt; opt,i=z(s,i)
    if opt then
      p.options=options(opt)
      p.value,p.min,p.max,p.default=string.byte(s,i,i+3)
      p.unit=z(s,i+4); p.width=1; p.step=1
      if p.default~=nil and p.unit~=nil then
        -- ELRS often supplies zero min/max; its options list is authoritative.
        p.lo,p.hi=p.min,p.max
        if p.min==0 and p.max==0 and #p.options>1 and S.dev.elrs then p.hi=#p.options-1 end
        p.editable=p.lo<=p.hi and p.hi<#p.options and p.value>=p.lo and p.value<=p.hi
      end
    end
  elseif t==10 or t==12 then
    p.value,i=z(s,i)
    if t==10 then
      p.maxlen=string.byte(s,i)
      -- WRITE has 3 address/id bytes; 55 bytes remain including NUL.
      p.editable=p.value~=nil and p.maxlen~=nil and #p.value<=math.min(p.maxlen,54)
    end
  elseif t==13 then
    p.status,p.timeout=string.byte(s,i,i+1); p.info=z(s,i+2)
  elseif t~=11 then
    p.note='Unknown type: read only'
    p.extra=string.sub(s,i,i+15)
  end
  if (t<=5 or t==8 or t==9 or t==10) and not p.editable and not p.note then p.note='Read only / invalid data' end
  return p
end
local function val(p,v)
  if v==nil then v=p.value end
  if p.kind==9 then return (p.options and v~=nil and p.options[v+1]) or '?' end
  return fmt(v,p.prec)
end
local function resetList() S.sel=1; S.off=0 end
local function move(d,n)
  S.sel=clamp(S.sel+d,1,math.max(1,n))
  S.off=clamp(S.off,0,math.max(0,n-ROWS))
  if S.sel>S.off+ROWS then S.off=S.sel-ROWS end
  if S.sel<=S.off then S.off=S.sel-1 end
end
local function beginDiscovery()
  S.mode='discover'; S.devices={}; S.byAddr={}; S.probe=1; S.next=getTime(); S.started=S.next
  S.dev=nil; S.params=nil; S.full=nil; S.rows=nil; S.req=nil; S.op=nil; S.p=nil; S.edit=nil
  S.message=''; resetList()
end
local function deviceInfo(d)
  local a=d[2]
  if a==0 or a==HOST or (d[1]~=HOST and d[1]~=0xEA and d[1]~=0xEF) then return end
  local i=3
  while i<=#d and d[i]~=0 do i=i+1 end
  if i+14>#d then return end
  local dev=S.byAddr[a]
  if not dev then dev={addr=a}; S.byAddr[a]=dev; S.devices[#S.devices+1]=dev end
  dev.name=bytes(d,3,i-1); dev.count=d[i+13]; dev.version=d[i+14]
  dev.elrs=d[i+1]==69 and d[i+2]==76 and d[i+3]==82 and d[i+4]==83
end
local function visible()
  S.rows={}; local cut=nil
  for i=1,#S.full do
    local r=S.full[i]
    if cut and r.depth<=cut then cut=nil end
    if not cut then
      S.rows[#S.rows+1]=r
      if r.p.kind==11 and S.closed[r.p.id]~=false then cut=r.depth end
    end
  end
  move(0,#S.rows)
end
local function buildTree()
  local children,seen={},{}
  S.full={}
  for id=1,S.dev.count do
    local p=S.params[id]
    if p and p.kind~=127 then
      local a=p.parent
      if a~=0 and (a==id or not S.params[a] or S.params[a].kind~=11) then a=0; p.orphan=true end
      if not children[a] then children[a]={} end
      local c=children[a]; c[#c+1]=id
    end
  end
  local function branch(id)
    local stack={{id=id,depth=0}}
    while #stack>0 do
      local r=stack[#stack]; stack[#stack]=nil
      if not seen[r.id] then
        seen[r.id]=true
        S.full[#S.full+1]={p=S.params[r.id],depth=r.depth}
        local c=children[r.id]
        if c then for j=#c,1,-1 do stack[#stack+1]={id=c[j],depth=r.depth+1} end end
      end
    end
  end
  local roots=children[0] or {}
  for i=1,#roots do branch(roots[i]) end
  for i=1,S.dev.count do
    local p=S.params[i]
    if p and p.kind~=127 and not seen[i] then p.orphan=true; branch(i) end
  end
  visible()
end
local function request(id,cmd,action)
  S.req={id=id,chunk=0,buf='',expected=nil,tries=0,cmd=cmd or READ,action=action,blocked=getTime()}
end
local function scan(dev,preserve)
  S.dev=dev; S.params={}; S.full={}; S.rows={}
  if not preserve then S.closed={}; resetList() end
  S.mode='scan'; S.err=0; S.rootMissing=false; S.scanId=0; S.op=nil; S.p=nil; S.edit=nil
  request(0)
end
local function finishScan()
  S.req=nil; S.mode='tree'; buildTree()
end
local function resultMessage(text)
  S.message=text; S.mode='result'; S.req=nil; S.op=nil; S.edit=nil
end
local function schedulePoll(p)
  S.mode='command'; S.pollAt=getTime()+clamp((p.timeout or 5)*10,30,500)
end
local function finishRead(p)
  local r=S.req; local id=r.id; S.req=nil
  if S.mode=='scan' then
    if p then S.params[id]=p
    elseif id==0 then S.rootMissing=true
    else S.err=S.err+1; S.params[id]={id=id,parent=0,name='Param '..id,note='No valid response'} end
    S.scanId=id+1
    if S.scanId>S.dev.count then finishScan() else request(S.scanId) end
  elseif S.mode=='verify' then
    local wanted=S.op.value
    if p and p.kind==S.p.kind and p.value~=nil then
      S.params[id]=p; S.p=p
      if p.value==wanted then resultMessage('Readback OK') else resultMessage('Value differs!') end
    else resultMessage('Write unverified') end
  elseif S.mode=='command' then
    if not p or p.kind~=13 or p.status==nil then resultMessage('Command unverified'); return end
    S.params[id]=p; S.p=p
    if p.status==0 then resultMessage('READY: '..(p.info or ''))
    elseif p.status==3 then S.mode='cmdconfirm'; S.cmdOff=0; S.cmdLines={}; local msg=p.info or ''; local n=math.floor((W-2)/6); repeat S.cmdLines[#S.cmdLines+1]=string.sub(msg,1,n); msg=string.sub(msg,n+1) until #msg==0
    elseif p.status==1 or p.status==2 or p.status==4 or p.status==5 or p.status==6 then schedulePoll(p)
    else resultMessage('Unknown command status') end
  end
end
local function receive()
  for j=1,6 do
    local c,d=crossfireTelemetryPop()
    if not c then break end
    if d and #d>=2 then
      if c==INFO and (S.mode=='discover' or S.mode=='manualping') then deviceInfo(d)
      elseif S.dev and d[2]==S.dev.addr and (d[1]==HOST or d[1]==0xEA or d[1]==0xEF) then
        local r=S.req
        if c==ENTRY and r and r.sent and #d>=4 and d[3]==r.id and (r.expected==nil or d[4]==r.expected) then
          if #r.buf+#d-4>MAX_DATA then finishRead(nil)
          else
            r.buf=r.buf..bytes(d,5,#d)
            if d[4]==0 then finishRead(decode(r.id,r.buf))
            else
              r.chunk=r.chunk+1; r.expected=d[4]-1; r.sent=nil; r.tries=0; r.blocked=getTime(); r.cmd=READ
            end
          end
        end
        -- 0x2D acknowledgement may be absent on legacy ELRS. Readback is
        -- authoritative; no optimistic UI update and no blind write retry.
      end
    end
  end
end
local function push(c,d) return crossfireTelemetryPush(c,d)==true end
local function sendRead(now)
  local r=S.req
  if not r then return end
  if r.sent and now-r.sent<TIMEOUT then return end
  if r.sent then
    r.sent=nil; r.blocked=now
    if r.tries>=RETRIES then finishRead(nil); return end
    -- Never automatically repeat START/CONFIRM/CANCEL after queueing.
    if r.cmd==WRITE and r.action~=6 then r.cmd=READ end
  end
  local data={S.dev.addr,HOST,r.id,r.cmd==WRITE and r.action or r.chunk}
  if push(r.cmd,data) then r.sent=now; r.tries=r.tries+1
  elseif now-r.blocked>=BUSY_LIMIT then finishRead(nil) end
end
local function encode(p,v)
  local d={S.dev.addr,HOST,p.id}
  if p.kind==10 then
    for i=1,#v do d[#d+1]=string.byte(v,i) end
    d[#d+1]=0
  else
    local n=p.width
    -- floor division of negative values emits two's complement too.
    for i=n-1,0,-1 do d[#d+1]=math.floor(v/256.0^i)%256 end
  end
  return d
end
local function writeValue()
  S.op={value=S.edit.value,data=encode(S.p,S.edit.value),since=getTime()}
  S.mode='writing'; S.req=nil
end
local function command(action)
  S.mode='command'; S.op={deadline=getTime()+12000}; S.pollAt=nil
  request(S.p.id,WRITE,action)
end
local function tick()
  local now=getTime()
  if S.mode=='discover' then
    if now>=S.next and S.probe<=#PROBES then
      if push(PING,{PROBES[S.probe],HOST}) then S.probe=S.probe+1; S.next=now+70 end
    end
    if (S.probe>#PROBES and now>=S.next+350) or now-S.started>1500 then
      S.mode='devices'; resetList()
    end
  elseif S.mode=='manualping' then
    if now>=S.next and not S.manualSent then
      if push(PING,{S.addr,HOST}) then S.manualSent=true; S.next=now+500 end
    elseif S.manualSent and now>=S.next then S.mode='discover'; S.probe=#PROBES+1; S.next=now-350 end
    if now-S.started>800 then S.mode='discover'; S.probe=#PROBES+1; S.next=now-350 end
  elseif S.mode=='writing' then
    if push(WRITE,S.op.data) then S.mode='settle'; S.next=now+60
    elseif now-S.op.since>BUSY_LIMIT then resultMessage('Write not queued') end
  elseif S.mode=='settle' then
    if now>=S.next then S.mode='verify'; request(S.p.id) end
  elseif S.mode=='command' and S.op and now>=S.op.deadline then resultMessage('Command timeout; check device')
  elseif S.mode=='command' and not S.req and S.pollAt and now>=S.pollAt then
    S.pollAt=nil; request(S.p.id,WRITE,6)
  end
  if S.mode=='scan' or S.mode=='verify' or S.mode=='command' then sendRead(now) end
end
-- UI: no popup API or optional libraries required.
local function cut(s,n)
  s=tostring(s or '')
  if #s<=n then return s end
  if n<=1 then return '~' end
  return string.sub(s,1,n-1)..'~'
end
local function txt(x,y,s,flags,n)
  lcd.drawText(x,y,cut(s,n or math.max(1,math.floor((W-x)/6))),flags or 0)
end
local function header(s)
  txt(1,0,s,INVERS,math.floor((W-2)/6))
end
local function foot(s) txt(1,H-8,s,0) end
local function line(i,s,sel) txt(1,10+(i-1)*9,s,sel and INVERS or 0) end
local function wrap(out,s)
  local n=math.floor((W-2)/6)
  repeat out[#out+1]=string.sub(s,1,n); s=string.sub(s,n+1) until #s==0
end
local function details(p)
  local a={}
  wrap(a,p.name); wrap(a,'ID:'..p.id..' Parent:'..p.parent)
  wrap(a,'Type: '..typename(p)); wrap(a,'Hidden: '..(p.hidden and 'yes' or 'no'))
  if p.value~=nil then wrap(a,'Value: '..val(p)..(p.unit or '')) end
  if p.min~=nil then wrap(a,'Min: '..fmt(p.min,p.prec)) end
  if p.max~=nil then wrap(a,'Max: '..fmt(p.max,p.prec)) end
  if p.default~=nil then wrap(a,'Default: '..fmt(p.default,p.prec)) end
  if p.unit~=nil then wrap(a,'Unit: '..p.unit) end
  if p.kind==8 then wrap(a,'Step: '..fmt(p.step,p.prec)) end
  if p.maxlen~=nil then wrap(a,'Max length: '..p.maxlen) end
  if p.status~=nil then wrap(a,'State: '..(CMD[p.status] or '?')); wrap(a,p.info or '') end
  if p.options then for i=1,#p.options do wrap(a,(i-1)..': '..p.options[i]) end end
  if p.orphan then wrap(a,'Invalid parent / cycle') end
  if p.note then wrap(a,p.note) end
  if p.extra then
    local h='Raw:'; for i=1,#p.extra do h=h..' '..hx(string.byte(p.extra,i)) end; wrap(a,h)
  end
  return a
end
local function openDetails(p)
  S.p=p; S.details=details(p); S.detailOff=0; S.mode='details'
end
local function openEdit()
  local p=S.p
  if not p.editable or p.hidden then return end
  S.edit={value=p.value,mult=1,pos=1,char=false}; S.mode='edit'
end
local function confirm(action)
  S.mode='confirm'; S.action=action; S.yes=false
end
local function selectionStep(p,v,d)
  local x=v+d
  while x>=p.lo and x<=p.hi do
    if p.options[x+1] and p.options[x+1]~='' then return x end
    x=x+d
  end
  return v
end
local function editEvent(delta,enter,exit,page)
  local e,p=S.edit,S.p
  if exit then
    if e.char then e.char=false else S.mode='details'; S.edit=nil end
    return
  end
  if p.kind==10 then
    local v=e.value
    -- 1: Save, 2: append, 3: delete last, 4+: character positions.
    if e.char then
      local i=e.pos-3; local c=string.byte(v,i)
      if delta~=0 and c then
        c=32+((c-32+delta)%95)
        e.value=string.sub(v,1,i-1)..string.char(c)..string.sub(v,i+1)
      end
      if enter then e.char=false end
    else
      e.pos=clamp(e.pos+delta,1,3+#v)
      if enter then
        if e.pos==1 then confirm('write')
        elseif e.pos==2 and #v<math.min(p.maxlen,54) then e.value=v..' '
        elseif e.pos==3 and #v>0 then e.value=string.sub(v,1,#v-1)
        elseif e.pos>=4 then e.char=true end
      end
    end
  else
    if page then e.mult=e.mult==1000 and 1 or e.mult*10 end
    if delta~=0 then
      if p.kind==9 then e.value=selectionStep(p,e.value,delta)
      else e.value=clamp(e.value+delta*p.step*e.mult,p.min,p.max) end
    end
    if enter then confirm('write') end
  end
end
local function draw()
  lcd.clear()
  local m=S.mode
  if m=='discover' or m=='manualping' then
    header('CRSF Wizard V1.0.0'); line(2,'Discovering...',false); line(3,'Devices: '..#S.devices,false); foot('RTN: Stop')
  elseif m=='devices' then
    header('V1.0.0 Devices: '..#S.devices)
    local n=#S.devices+1
    for i=1,ROWS do local k=S.off+i; local d=S.devices[k]
      if d then line(i,hx(d.addr)..' '..d.name,k==S.sel)
      elseif k==n then line(i,'> Manual address',k==S.sel) end
    end
    foot('ENT:Open PAGE:Scan')
  elseif m=='manual' then
    header('Manual address'); line(2,'Address: 0x'..hx(S.addr),true); foot('ENT:Ping ROT:Addr')
  elseif m=='scan' then
    header(hx(S.dev.addr)..' '..S.dev.name); line(2,'Reading '..S.scanId..'/'..S.dev.count,false)
    line(3,'Chunk: '..(S.req and S.req.chunk or 0)..' Err:'..S.err,false); foot('RTN: Cancel')
  elseif m=='tree' then
    header(hx(S.dev.addr)..' '..S.dev.name..' '..#S.rows)
    local tx=W-28
    for i=1,ROWS do local k=S.off+i; local r=S.rows[k]
      if r then
        local p=r.p; local x=1+math.min(4,r.depth)*5; local y=10+(i-1)*9; local flags=k==S.sel and INVERS or 0
        local prefix=(p.hidden and '*' or (p.orphan and '!' or ''))
        if p.kind==11 then prefix=prefix..(S.closed[p.id]~=false and '+' or '-') end
        txt(x,y,prefix..p.name,flags,math.max(1,math.floor((tx-x)/6)))
        txt(tx,y,typename(p,true),flags,4)
      end
    end
    if #S.rows==0 then line(2,'No parameters',false) end
    foot('ENT:Open PAGE:Read')
  elseif m=='details' then
    header('Parameter '..S.p.id)
    for i=1,ROWS do if S.details[S.detailOff+i] then line(i,S.details[S.detailOff+i],false) end end
    foot((not S.p.hidden and (S.p.editable or (S.p.kind==13 and S.p.status==0))) and 'ENT:Edit RTN:Back' or 'ROT:Scroll RTN:Back')
  elseif m=='edit' then
    local p,e=S.p,S.edit; header(p.name)
    if p.kind==10 then
      local i=e.pos-3
      line(1,'Text: '..#e.value..'/'..p.maxlen,false)
      line(2,string.sub(e.value,math.max(1,i-8),math.max(19,i+8)),false)
      local label= e.pos==1 and 'Save' or (e.pos==2 and 'Append space' or (e.pos==3 and 'Delete last' or ('Char '..i..': ['..string.sub(e.value,i,i)..']')))
      line(3,label,true); line(4,e.char and 'ROT:Change char' or 'ROT:Select action',false)
    else
      line(1,'Old: '..val(p),false); line(2,'New: '..val(p,e.value),true)
      if p.kind~=9 then line(3,'Step x'..e.mult,false) end
    end
    foot('ENT:OK RTN:Cancel')
  elseif m=='confirm' then
    header(S.action=='write' and 'Confirm write?' or 'Start command?')
    line(1,S.p.name,false)
    if S.action=='write' then line(2,val(S.p,S.edit.value),false) end
    line(4,S.yes and 'NO   [YES]' or '[NO]   YES',true); foot('ROT:Choice ENT:OK')
  elseif m=='cmdconfirm' then
    header('Device asks confirm'); line(1,S.p.name,false)
    for i=2,ROWS do local l=S.cmdLines[S.cmdOff+i-1]; if l then line(i,l,false) end end
    foot('ENT:Confirm RTN:No')
  elseif m=='command' then
    header('Command '..S.p.id); line(1,S.p.name,false); line(2,CMD[S.p.status] or 'Waiting...',false)
    line(3,S.p.info or '',false); foot('RTN:Cancel command')
  elseif m=='result' then
    header('CRSF result'); local a={}; wrap(a,S.message)
    for i=1,math.min(ROWS,#a) do line(i,a[i],false) end
    foot('ENT/RTN: Refresh')
  else
    header('Writing parameter'); line(2,S.p and S.p.name or '',false); foot('Please verify result')
  end
end
local function is(event,key) return key~=nil and event==key end
local function run(event)
  if event==nil then return 0 end
  local delta=0
  if is(event,EVT_VIRTUAL_NEXT) or is(event,EVT_ROT_RIGHT) then delta=1
  elseif is(event,EVT_VIRTUAL_PREV) or is(event,EVT_ROT_LEFT) then delta=-1 end
  local enter=is(event,EVT_VIRTUAL_ENTER)
  local exit=is(event,EVT_VIRTUAL_EXIT)
  local page=is(event,EVT_VIRTUAL_NEXT_PAGE) or is(event,EVT_VIRTUAL_PREV_PAGE)
  local m=S.mode
  if m=='discover' or m=='manualping' then if exit then S.mode='devices'; resetList() end
  elseif m=='devices' then
    move(delta,#S.devices+1)
    if exit then return 2 elseif page then beginDiscovery()
    elseif enter then
      local dev=S.devices[S.sel]
      if dev then scan(dev,false) else S.addr=0xA0; S.mode='manual' end
    end
  elseif m=='manual' then
    S.addr=clamp(S.addr+delta,1,255)
    if exit then S.mode='devices'
    elseif enter then S.mode='manualping'; S.started=getTime(); S.next=S.started; S.manualSent=false end
  elseif m=='scan' then if exit then S.mode='devices'; S.req=nil; resetList() end
  elseif m=='tree' then
    move(delta,#S.rows)
    if exit then S.mode='devices'; resetList()
    elseif page then scan(S.dev,true)
    elseif enter then
      local r=S.rows[S.sel]
      if r then if r.p.kind==11 then S.closed[r.p.id]=S.closed[r.p.id]==false; visible() else openDetails(r.p) end end
    elseif is(event,EVT_VIRTUAL_ENTER_LONG) then local r=S.rows[S.sel]; if r then openDetails(r.p) end end
  elseif m=='details' then
    S.detailOff=clamp(S.detailOff+delta,0,math.max(0,#S.details-ROWS))
    if exit then S.mode='tree'
    elseif enter and not S.p.hidden then
      if S.p.kind==13 and S.p.status==0 then confirm('command') else openEdit() end
    end
  elseif m=='edit' then editEvent(delta,enter,exit,page)
  elseif m=='confirm' then
    if delta~=0 then S.yes=delta>0 end
    if exit or (enter and not S.yes) then S.mode=S.action=='write' and 'edit' or 'details'
    elseif enter and S.yes then if S.action=='write' then writeValue() else command(1) end end
  elseif m=='cmdconfirm' then
    S.cmdOff=clamp(S.cmdOff+delta,0,math.max(0,#S.cmdLines-(ROWS-1)))
    if exit then command(5) elseif enter then command(4) end
  elseif m=='command' then if exit and not (S.req and S.req.cmd==WRITE and S.req.action==5) then command(5) end
  elseif m=='result' then if enter or exit then scan(S.dev,true) end
  end
  receive(); tick(); draw(); return 0
end
-- Accept DEVICE_INFO during a manual directed probe as well.
-- The same receiver filters addresses, and discovery retains previous results.
return {init=beginDiscovery,run=run}
