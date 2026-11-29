-- Shared monochrome LCD and key helpers. V1.1.0
local W,H = LCD_W or 128,LCD_H or 64
local ROWS = math.max(1, math.floor((H-18)/9))
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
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
local function is(event,key) return key~=nil and event==key end
local function events(event)
  local delta=0
  if is(event,EVT_VIRTUAL_NEXT) or is(event,EVT_ROT_RIGHT) then delta=1
  elseif is(event,EVT_VIRTUAL_PREV) or is(event,EVT_ROT_LEFT) then delta=-1 end
  return delta,is(event,EVT_VIRTUAL_ENTER),is(event,EVT_VIRTUAL_EXIT),
    is(event,EVT_VIRTUAL_NEXT_PAGE) or is(event,EVT_VIRTUAL_PREV_PAGE)
end
return {W=W,H=H,ROWS=ROWS,clamp=clamp,txt=txt,header=header,foot=foot,line=line,wrap=wrap,is=is,events=events}
