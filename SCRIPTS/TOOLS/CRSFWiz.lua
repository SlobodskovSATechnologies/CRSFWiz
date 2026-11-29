-- TNS|CRSF Parameters Wizard|TNE
-- V1.1.0 | EdgeTX monochrome. Lazy-loaded sections.
local ROOT='/SCRIPTS/TOOLS/CRSFWiz/'
local selected,active,gui,err=1,nil,nil,nil
local function load(name,...)
  local chunk,msg=loadScript(ROOT..name..'.lua','tx')
  if not chunk then error(msg or ('Cannot load '..name)) end
  local mod=chunk(...)
  if type(mod)~='table' then error('Invalid module '..name) end
  return mod
end
local function gc() collectgarbage('collect') end
local function open()
  local ok,mod=pcall(function()
    local protocol=load('CRSF')
    local section=load(selected==1 and 'Parameters' or 'Topology',protocol,gui)
    section.init()
    return section
  end)
  if ok then active=mod else err=tostring(mod) end
  gc()
end
local function init()
  active=nil; selected=1; err=nil
  local ok,mod=pcall(load,'GUI')
  if ok then gui=mod else gui=nil; err=tostring(mod) end
end
local function run(event)
  if event==nil then return 0 end
  if active then
    local ret=active.run(event)
    if ret~=2 then return ret end
    active=nil; gc()
  elseif not gui then
    lcd.clear(); lcd.drawText(1,0,'CRSFWiz: error',INVERS); lcd.drawText(1,12,'Check GUI.lua',0)
    if event==EVT_VIRTUAL_EXIT then return 2 end
    return 0
  elseif err then
    local _,enter,exit=gui.events(event)
    if enter or exit then err=nil end
  else
    local delta,enter,exit=gui.events(event)
    if exit then return 2 end
    selected=gui.clamp(selected+delta,1,2)
    if enter then open() end
  end
  if active then return 0 end
  lcd.clear(); gui.header('CRSF Wiz V1.1.0')
  if err then
    gui.line(1,'Module load failed',false); local lines={}; gui.wrap(lines,err)
    for i=1,math.min(gui.ROWS-1,#lines) do gui.line(i+1,lines[i],false) end
    gui.foot('ENT/RTN: Back')
  else
    gui.line(2,'Parameters',selected==1); gui.line(3,'Topology',selected==2)
    gui.foot('ENT:Open RTN:Exit')
  end
  return 0
end
return {init=init,run=run}
