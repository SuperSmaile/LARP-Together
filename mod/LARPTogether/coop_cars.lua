-- 차 두 대 (main / second)
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local K = _G.CoopCars or {}
_G.CoopCars = K
K.loc = K.loc or {main = nil, second = nil}
K.allowMain = K.allowMain or false
K.sideOffset = 420

local function gi() return FindFirstOf("OstaGameInstance_C") end
local function lib() return StaticFindObject("/Game/OstaFunctionLibrary.Default__OstaFunctionLibrary_C") end
local function level()
  local p = pc(); if not p then return "" end
  local ok, s = pcall(function() return GS():GetCurrentLevelName(p, true):ToString() end)
  return ok and s or ""
end

function K.classOf(id)
  local out = {}
  pcall(function() lib():GetVehicles(id, nil, pc(), out, {}, {}, {}) end)
  return out.VehicleOut
end

function K.hostSecondId()
  local g = gi(); if not g then return nil end
  local cur, id = g.CurrentCar, nil
  pcall(function() g.OwnedCars:ForEach(function(i, e) local v = e:get(); if not id and v ~= cur then id = v end end) end)
  return id
end

local function carAlive(a)
  if not alive(a) then return false end
  local ok, r = pcall(function()
    local rc = a.RootComponent
    if not (rc and rc:IsValid() and rc:IsVisible()) then return false end
    local l = a:K2_GetActorLocation()
    return math.abs(l.X) + math.abs(l.Y) > 100
  end)
  return ok and r == true
end
K.alive = carAlive
K.actors = K.actors or {}
function K.isSecond(actor) local a = K.actors.second; return a and carAlive(a) and actor:GetFullName() == a:GetFullName() end
function K.roleOf(actor)
  if not actor then return nil end
  for role, a in pairs(K.actors) do if carAlive(a) and a:GetFullName() == actor:GetFullName() then return role end end
  return "main"
end
local function ghost(a) local l = a:K2_GetActorLocation(); return math.abs(l.X) + math.abs(l.Y) < 100 end
function K.idOf(role)
  if role == "second" then return K.secondId end
  local g = gi(); return g and g.CurrentCar
end

K.target = K.target or {}

function K.place(a, l, r, spots)
  local yr = math.rad(r.Yaw)
  local fx, fy, sx, sy = math.cos(yr), math.sin(yr), -math.sin(yr), math.cos(yr)

  local others = {}
  for _, c in ipairs(FindAllOf("PlayerCarParent_C") or {}) do
    if carAlive(c) and c:GetFullName() ~= a:GetFullName() then others[#others + 1] = c:K2_GetActorLocation() end
  end
  for _, sp in ipairs(spots) do
    local at = {X = l.X + fx * sp[1] + sx * sp[2], Y = l.Y + fy * sp[1] + sy * sp[2], Z = l.Z}
    local busy = false
    for _, o in ipairs(others) do if (o.X - at.X) ^ 2 + (o.Y - at.Y) ^ 2 < 350 ^ 2 then busy = true end end
    for _, dz in ipairs(busy and {} or {0, 40, 100}) do
      local ok, res = pcall(function() return a:K2_TeleportTo({X = at.X, Y = at.Y, Z = at.Z + dz}, r) end)
      if ok and res then return at end
    end
  end
  log("cars: no free spot for a car near the parking point")
  return nil
end
K.spotsMain = {{0, 0}, {-600, 0}, {600, 0}}
K.spotsSecond = {{0, 420}, {0, -420}, {0, 300}, {0, -300}, {650, 0}, {-650, 0}, {1300, 0}, {-1300, 0}}
-- 맵 로드 후 차 위치 맞추기
function K.reconcile()
  local lvl = level(); if lvl == "" or lvl == "MainMenuMap" then return end
  local SMod = _G.CoopStream
  local tracked = {}
  local roles = {"main"}; if K.secondId then roles[2] = "second" end
  for _, role in ipairs(roles) do
    local where = K.loc[role]
    local inst = (where and where ~= lvl and SMod and SMod.inst[where]) and where or nil
    if where and where ~= lvl and not inst then

      if carAlive(K.actors[role]) then K.actors[role]:K2_DestroyActor() end
      K.actors[role] = nil
    else
      local l, r = nil, nil
      if SMod then l, r = SMod.spawnOf(inst) end
      if K.debug and not l then log("cars: no spawn point for " .. role .. " inst=" .. tostring(inst)) end
      if l then

        local together = role == "second" and (K.loc.main or lvl) == (where or lvl)
        local spots = together and K.spotsSecond or K.spotsMain

        local yr = math.rad(r.Yaw)
        local at = {X = l.X - math.sin(yr) * spots[1][2], Y = l.Y + math.cos(yr) * spots[1][2], Z = l.Z}
        local cls = K.classOf(K.idOf(role))
        local a = K.actors[role]
        if not carAlive(a) or (cls and a:GetClass():GetFName():ToString() ~= cls:GetFName():ToString()) then
          if carAlive(a) then a:K2_DestroyActor() end

          a = nil
          for _, c in ipairs(FindAllOf("PlayerCarParent_C") or {}) do
            if carAlive(c) and not ghost(c) and cls and c:GetClass():GetFName():ToString() == cls:GetFName():ToString() then
              local cl = c:K2_GetActorLocation()
              if (cl.X - at.X) ^ 2 + (cl.Y - at.Y) ^ 2 < 300 ^ 2 and not tracked[c:GetFullName()] then a = c; break end
            end
          end
          if not a and cls then
            local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = at, Scale3D = {X = 1, Y = 1, Z = 1}}
            a = GS():BeginDeferredActorSpawnFromClass(pc():GetWorld(), cls, xf, 1, nil, 0)
            GS():FinishSpawningActor(a, xf, 0)
          end
          K.actors[role] = a
        end
        if K.debug then log(string.format("cars: %s where=%s inst=%s at %.0f,%.0f actor=%s", role, tostring(where), tostring(inst), at.X, at.Y, tostring(carAlive(a)))) end
        if carAlive(a) then
          local cur = a:K2_GetActorLocation()

          local key = tostring(inst) .. "|" .. (together and "2" or "1")
          local t = K.target[role]
          local onSpot = t and t.key == key and (cur.X - t.X) ^ 2 + (cur.Y - t.Y) ^ 2 < 80 ^ 2
          if not onSpot then
            local placed = K.place(a, l, r, spots)
            if placed then K.target[role] = {X = placed.X, Y = placed.Y, Z = placed.Z, key = key}
            else K.target[role] = {X = cur.X, Y = cur.Y, Z = cur.Z} end
          end
          pcall(function() a:SetActorHiddenInGame(false); a:SetActorEnableCollision(true) end)
          tracked[a:GetFullName()] = true
        end
      end
    end
  end

  for _, c in ipairs(FindAllOf("PlayerCarParent_C") or {}) do
    if carAlive(c) and not ghost(c) and not tracked[c:GetFullName()] then c:K2_DestroyActor() end
  end
end
K.apply = K.reconcile

N.on("cars", function(m)
  if N.isHost() then return end
  K.secondId = tonumber(m[4])
  K.loc.main = (m[5] ~= "") and m[5] or nil
  K.loc.second = (m[6] ~= "") and m[6] or nil
  K.allowMain = m[7] == "1"
  local main = tonumber(m[8] or "")
  if main then local g = gi(); if g and g.CurrentCar ~= main then g.CurrentCar = main; log("cars: host main car -> " .. main) end end
  K.dirty = true
end)
function K.stateMsg()
  local g = gi()
  return table.concat({"cars", tostring(K.secondId or ""), K.loc.main or "", K.loc.second or "", K.allowMain and "1" or "0",
    tostring(g and g.CurrentCar or "")}, "|")
end
function K.broadcast()
  if not N.isHost() then return end
  local msg = K.stateMsg()
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, msg) end
  end
  K.dirty = true
end
function K.setAllowMain(v) K.allowMain = v and true or false; K.broadcast() end

function K.moved(role, lvl)
  if not role then return end

  local other = (role == "main") and "second" or "main"
  if K.loc[other] == nil then K.loc[other] = level() end
  K.loc[role] = lvl
  K.broadcast()
end

K.lastUsed = K.lastUsed or "main"
if not K.loop then
  K.loop = LoopInGameThreadWithDelay(1000, function()
    pcall(function()
      if not K.hooked then
        K.hooked = pcall(RegisterHook, "/Game/StaticInteractables/Vehicles/TravelVehicle.TravelVehicle_C:Interacted", function(self)
          K.lastUsed = K.roleOf(self:get()) or "main"
          K.lastUsedActor = self:get()
        end)
        if K.hooked then log("cars: travel-vehicle hook on") end
      end
      local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
      if not p.Pawn:IsA(StaticFindObject("/Script/Engine.Character")) then return end
      local wk = worldKey(p:GetWorld())
      if K.world ~= wk then
        K.world = wk; K.actors = {}; K.target = {}; K.dirty = true
        if N.isHost() then
          K.secondId = K.hostSecondId()
          ExecuteInGameThreadWithDelay(1500, function() pcall(K.broadcast) end)
        end
      end

      if N.isHost() then
        local g = gi(); local cur = g and g.CurrentCar
        if cur and K.lastMain and cur ~= K.lastMain then
          K.secondId = K.hostSecondId(); K.broadcast(); log("cars: main car changed -> " .. tostring(cur))
        end
        K.lastMain = cur
      end

      if not K.dirty and (not K.lastCheck or os.clock() - K.lastCheck > 2) then
        K.lastCheck = os.clock()
        for _, role in ipairs({"main", "second"}) do
          local l = K.loc[role]
          local here = l == nil or l == level() or (_G.CoopStream and CoopStream.inst[l])
          if (role == "main" or K.secondId) and here then
            local a, t = K.actors[role], K.target[role]
            if not carAlive(a) then K.dirty = true
            elseif not t or not t.key then K.dirty = true
            elseif t then

              local c = a:K2_GetActorLocation()
              if (c.X - t.X) ^ 2 + (c.Y - t.Y) ^ 2 > 800 ^ 2 then K.dirty = true; if K.debug then log("cars: " .. role .. " drifted, fixing") end end
            end
          end
        end
      end
      if K.dirty and (not K.dirtyAt or os.clock() > K.dirtyAt) then K.dirty = nil; K.dirtyAt = nil; K.reconcile() end
    end)
  end)
end
log("coop_cars on")
return K
