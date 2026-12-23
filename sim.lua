-- Minimal fake Roblox. Catches Lua runtime errors and logic faults; it is NOT Roblox (no physics or rendering).
local NOW, CLOCK = os.time{year=2026,month=12,day=23,hour=12}, 1000
local realtime, realdate = os.time, os.date
os.time = function(t) if t then return realtime(t) end return math.floor(NOW) end
os.clock = function() return CLOCK end
os.date = function(f, t) return realdate(f, t or math.floor(NOW)) end
local ERRORS = {}
local function fail(msg) ERRORS[#ERRORS+1] = tostring(msg) end

local queue = {}
local function resume(co, ...)
  local ok, err = coroutine.resume(co, ...)
  if not ok then fail(debug.traceback(co, err)) end
end
local task = {}
function task.spawn(f, ...) resume(coroutine.create(f), ...) end
function task.delay(s, f, ...) queue[#queue+1] = { at = CLOCK + s, co = coroutine.create(f), args = {...} } end
function task.wait(s)
  s = s or 0.03
  local co, main = coroutine.running()
  if main then return s end
  queue[#queue+1] = { at = CLOCK + s, co = co, args = { s } }
  return coroutine.yield()
end

local V = {}
local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0,__t="Vector3"}, V) end
V.__add = function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
V.__sub = function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
V.__mul = function(a,b)
  if type(a)=="number" then a,b=b,a end
  if type(b)=="number" then return vec(a.X*b,a.Y*b,a.Z*b) end
  return vec(a.X*b.X,a.Y*b.Y,a.Z*b.Z)
end
V.__unm = function(a) return a * -1 end
V.__index = function(v,k)
  if k=="Magnitude" then return math.sqrt(v.X^2+v.Y^2+v.Z^2) end
  if k=="Unit" then local m=v.Magnitude; return m>0 and v*(1/m) or vec() end
  if k=="Dot" then return function(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end end
end
local Vector3 = { new = vec, one = vec(1,1,1), zero = vec() }
-- CFrame: position plus yaw only
local C = {}
local function cf(p, yaw) return setmetatable({Position=p, yaw=yaw or 0, __t="CFrame"}, C) end
local function rot(v,a) local c,s=math.cos(a),math.sin(a); return vec(v.X*c+v.Z*s, v.Y, -v.X*s+v.Z*c) end
C.__index = function(c,k)
  if k=="LookVector" then return rot(vec(0,0,-1), c.yaw) end
  if k=="Rotation" then return cf(vec(), c.yaw) end
end
C.__add = function(a,v) return cf(a.Position+v, a.yaw) end
C.__mul = function(a,b)
  if b.__t=="Vector3" then return a.Position + rot(b,a.yaw) end
  return cf(a.Position + rot(b.Position,a.yaw), a.yaw+b.yaw)
end
local CFrame = {
  new = function(x,y,z) if type(x)=="table" then return cf(x) end return cf(vec(x,y,z)) end,
  lookAt = function(p,t) local d=t-p; return cf(p, math.atan(-d.X, -d.Z)) end,
  Angles = function(_,y) return cf(vec(), y) end,
}

local function signal()
  local s = { list = {} }
  function s:Connect(f) self.list[#self.list+1]=f; return { Disconnect=function() end } end
  function s:Fire(...) for _,f in ipairs(self.list) do task.spawn(f, ...) end end
  return s
end
local SIGNALS = {PlayerAdded=1,PlayerRemoving=1,CharacterAdded=1,OnServerEvent=1,OnClientEvent=1,Triggered=1,Heartbeat=1,Activated=1,InputBegan=1}

local I = {}
local methods = {}
local function new(class, parent)
  local o = setmetatable({ __p = { ClassName=class, Name=class }, __c = {}, __s = {}, __t="Instance" }, I)
  if class=="Part" or class=="Seat" or class=="VehicleSeat" or class=="SpawnLocation" then
    o.__p.Position=vec(); o.__p.CFrame=cf(vec()); o.__p.ThrottleFloat=0; o.__p.SteerFloat=0
  end
  if class=="TextBox" then o.__p.Text="" end
  if class=="Humanoid" then o.__p.Health=100; o.__p.MaxHealth=100 end
  if parent then o.Parent = parent end
  return o
end
I.__index = function(o,k)
  if methods[k] then return methods[k] end
  if SIGNALS[k] then o.__s[k]=o.__s[k] or signal(); return o.__s[k] end
  local v = o.__p[k]
  if v ~= nil then return v end
  for _,c in ipairs(o.__c) do if c.__p.Name==k then return c end end
  return nil
end
I.__newindex = function(o,k,v)
  if k=="Parent" then
    local old=o.__p.Parent
    if old then for i,c in ipairs(old.__c) do if c==o then table.remove(old.__c,i) break end end end
    o.__p.Parent=v
    if v then v.__c[#v.__c+1]=o end
    return
  end
  if k=="Position" and o.__p.CFrame then o.__p.CFrame = cf(v, o.__p.CFrame.yaw) end
  if k=="CFrame" then o.__p.Position = v.Position end
  o.__p[k]=v
end
function methods:GetChildren() local t={} for i,c in ipairs(self.__c) do t[i]=c end return t end
function methods:FindFirstChild(n) for _,c in ipairs(self.__c) do if c.__p.Name==n then return c end end end
function methods:FindFirstChildOfClass(n) for _,c in ipairs(self.__c) do if c.__p.ClassName==n then return c end end end
function methods:WaitForChild(n) return self:FindFirstChild(n) or error("missing child "..n) end
function methods:IsA(n) return self.__p.ClassName==n end
function methods:Destroy() self.Parent=nil; self:ClearAllChildren() end
function methods:ClearAllChildren() for _,c in ipairs(self:GetChildren()) do c.Parent=nil end end
function methods:GetPivot() local p=self.__p.PrimaryPart or self:FindFirstChild("HumanoidRootPart"); return p.CFrame end
function methods:PivotTo(target)
  local old=self:GetPivot()
  for _,c in ipairs(self:GetChildren()) do
    if c.__p.CFrame then c.CFrame = cf(target.Position + rot(c.__p.Position-old.Position, target.yaw-old.yaw), c.__p.CFrame.yaw+target.yaw-old.yaw) end
  end
end
function methods:ScaleTo() end
function methods:Clone()
  local o=new(self.__p.ClassName)
  for k,v in pairs(self.__p) do if k~="Parent" and k~="PrimaryPart" then o.__p[k]=v end end
  for _,c in ipairs(self.__c) do local k=c:Clone(); k.Parent=o; if c==self.__p.PrimaryPart then o.__p.PrimaryPart=k end end
  return o
end
function methods:SetNetworkOwner() end
function methods:MoveTo() end
function methods:Play() end
function methods:Stop() end
function methods:LoadAnimation() return new("AnimationTrack") end
function methods:TakeDamage(n) self.Health = math.max(0, self.Health-n) end
function methods:Sit(h)
  self.__p.Occupant=h; h.__p.SeatPart=self; h.__p.Parent.HumanoidRootPart.CFrame=self.CFrame + vec(0,1,0)
  if self.__s["Occupant"] then self.__s["Occupant"]:Fire() end
end
function methods:GetPropertyChangedSignal(n) self.__s[n]=self.__s[n] or signal(); return self.__s[n] end

local root = new("DataModel")
local services = {}
local function svc(name) if not services[name] then services[name]=new(name, root); services[name].Name=name end return services[name] end
local workspace = svc("Workspace")
workspace.__p.Terrain = { FillBlock=function() end }
workspace.__p.CurrentCamera = new("Camera"); workspace.CurrentCamera.ViewportSize={Y=700}; workspace.CurrentCamera.CFrame=cf(vec())
function methods:Raycast() return nil end

local function copy(t) if type(t)~="table" then return t end local o={} for k,v in pairs(t) do o[k]=copy(v) end return o end
local DB = {}
local function store(name)
  DB[name]=DB[name] or {}
  local d=DB[name]
  return {
    GetAsync=function(_,k) return copy(d[k]) end,
    SetAsync=function(_,k,v) d[k]=copy(v) end,
    RemoveAsync=function(_,k) d[k]=nil end,
    IncrementAsync=function(_,k,n) d[k]=(d[k] or 0)+n; return d[k] end,
    UpdateAsync=function(_,k,f) local r=f(copy(d[k])); if r~=nil then d[k]=copy(r) end return copy(r) end,
    GetSortedAsync=function(_,_,n)
      local rows={} for k,v in pairs(d) do rows[#rows+1]={key=k,value=v} end
      table.sort(rows,function(a,b) return a.value>b.value end)
      while #rows>n do rows[#rows]=nil end
      return { GetCurrentPage=function() return rows end }
    end,
  }
end
local DSS = svc("DataStoreService")
DSS.__p.GetDataStore=function(_,n) return store(n) end
DSS.__p.GetOrderedDataStore=function(_,n) return store(n) end
local subs={}
local MS=svc("MessagingService")
MS.__p.SubscribeAsync=function(_,t,f) subs[t]=f end
MS.__p.PublishAsync=function(_,t,d) if subs[t] then task.spawn(subs[t],{Data=copy(d)}) end end
svc("TextService").__p.FilterStringAsync=function(_,s) return { GetNonChatStringForBroadcastAsync=function() return s end } end
local guid=0
svc("HttpService").__p.GenerateGUID=function() guid=guid+1; return "guid"..guid end
svc("Debris").__p.AddItem=function(_,o) o:Destroy() end
local CAS=svc("ContextActionService"); CAS.__p.BindAction=function() end; CAS.__p.SetTitle=function() end; CAS.__p.SetPosition=function() end
svc("UserInputService").__p.GetFocusedTextBox=function() return nil end

local Players=svc("Players")
local list={}
Players.__p.GetPlayers=function() local t={} for i,p in ipairs(list) do t[i]=p end return t end
Players.__p.GetPlayerByUserId=function(_,id) for _,p in ipairs(list) do if p.UserId==id then return p end end end
Players.__p.GetPlayerFromCharacter=function(_,c) for _,p in ipairs(list) do if p.Character==c then return p end end end
Players.__p.GetNameFromUserIdAsync=function(_,id) return "User"..id end
Players.__p.CreateHumanoidModelFromDescription=function()
  local m=new("Model"); local h=new("Part",m); h.Name="HumanoidRootPart"; new("Humanoid",m); m.PrimaryPart=h; return m
end

local function character(p)
  local m=new("Model", workspace); m.Name=p.Name
  local h=new("Part",m); h.Name="HumanoidRootPart"; new("Humanoid",m); m.PrimaryPart=h
  h.Position=vec(350,9,-130)
  p.__p.Character=m
  p.CharacterAdded:Fire(m)
end
local inbox={}
function methods:FireClient(p, ...) inbox[#inbox+1]={p=p, remote=self.Name, args={copy(...)}} end
function methods:FireAllClients() end
function methods:FireServer(...) self.OnServerEvent:Fire(svc("Players").LocalPlayer, ...) end

local function addPlayer(id, name)
  local p=new("Player"); p.__p.UserId=id; p.Name=name; p.Parent=Players
  p.__p.LoadCharacter=function(self) character(self) end
  p.__p.Kick=function(self, why) self.__p.kicked=why end
  list[#list+1]=p
  Players.PlayerAdded:Fire(p)
  if Players.CharacterAutoLoads and not p.Character then character(p) end
  return p
end
local function removePlayer(p)
  Players.PlayerRemoving:Fire(p)
  for i,q in ipairs(list) do if q==p then table.remove(list,i) break end end
  p.Parent=nil
end

local heartbeat=svc("RunService").Heartbeat
local function run(seconds, step)
  step=step or 0.5
  local stop=CLOCK+seconds
  while CLOCK<stop do
    CLOCK=CLOCK+step; NOW=NOW+step
    heartbeat:Fire(step)
    local due, later = {}, {}
    for _,e in ipairs(queue) do if e.at<=CLOCK then due[#due+1]=e else later[#later+1]=e end end
    queue=later
    for _,e in ipairs(due) do resume(e.co, table.unpack(e.args)) end
  end
end

local enum = {}
enum.__index=function(t,k) local v=setmetatable({}, enum); rawset(t,k,v); return v end
local Random = { new=function(seed)
  local s=seed
  local function n() s=(s*1103515245+12345)%2147483648; return s/2147483648 end
  return { NextNumber=function(_,a,b) a=a or 0; b=b or 1; return a+(b-a)*n() end,
           NextInteger=function(_,a,b) return a+math.floor(n()*(b-a+1)) end }
end }
local any = function() return {} end
math.clamp=function(v,a,b) return math.max(a,math.min(b,v)) end
table.find=function(t,x) for i,v in ipairs(t) do if v==x then return i end end end

local globals = {
  game=root, workspace=workspace, task=task, Vector3=Vector3, CFrame=CFrame, Enum=setmetatable({},enum), Random=Random,
  Instance={ new=new }, Color3={ new=any, fromRGB=any, fromHSV=any }, UDim={ new=any }, Vector2={ zero=vec(), new=any },
  UDim2={ new=any, fromOffset=any, fromScale=any }, RaycastParams={ new=any },
  typeof=function(v) if type(v)=="table" and v.__t then return v.__t end return type(v) end,
  warn=function(m) fail("warn: "..tostring(m)) end, print=function() end,
}
for _,k in ipairs({"math","string","table","os","pairs","ipairs","next","type","tostring","tonumber","pcall","error","assert","select","setmetatable","getmetatable","coroutine","debug"}) do globals[k]=_G[k] end
root.__p.GetService=function(_,n) return svc(n) end
root.__p.BindToClose=function() end
root.__p.JobId="sim"

local cache={}
local function env(scriptObj)
  local e={ script=scriptObj }
  e.require=function(m)
    if cache[m]==nil then
      local f=assert(io.open(m.__p.path)); local src=f:read("a"); f:close()
      cache[m]=assert(load(src, "@"..m.__p.path, "t", env(m)))()
    end
    return cache[m]
  end
  return setmetatable(e, { __index=function(_,k)
    local v=globals[k]
    if v==nil then error("undefined variable '"..k.."'", 2) end
    return v end })
end
local function mount(dir, parent, names)
  for _,n in ipairs(names) do local m=new("ModuleScript", parent); m.Name=n; m.__p.path=dir..n..".lua" end
end
local shared=new("Folder", svc("ReplicatedStorage")); shared.Name="Shared"
mount("src/shared/", shared, {"Config","Calendar","Titles"})
local server=new("Folder", svc("ServerScriptService")); server.Name="Server"
local services_=new("Folder", server); services_.Name="Services"
mount("src/server/Services/", services_, {"Data","Core","World","NPCs","Combat","Ships","Social","Activities","Events","Competition","Admin","Guard"})

return {
  run=run, addPlayer=addPlayer, removePlayer=removePlayer, env=env, new=new, server=server, services=services_, shared=shared,
  svc=svc, DB=DB, inbox=inbox, errors=ERRORS, vec=vec, cf=cf, setNow=function(t) NOW=t end, now=function() return NOW end,
  exec=function(path, scriptObj) local f=assert(io.open(path)); local s=f:read("a"); f:close(); task.spawn(assert(load(s,"@"..path,"t",env(scriptObj)))) end,
}
