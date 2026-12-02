-- 열린 배낭을 다른 사람도 보게. 플레이어당 하나만
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local BP = _G.CoopBackpack or {}
_G.CoopBackpack = BP
BP.ghosts = BP.ghosts or {}

local function f1(x) return string.format("%.1f", x) end

local function relay(msg, from)
  if N.isHost() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, msg) end
    end
  elseif not from then
    N.send(msg)
  end
end

local function destroyGhost(owner)
  local g = BP.ghosts[owner]; BP.ghosts[owner] = nil
  if g and g.a and g.a:IsValid() then pcall(function() g.a:K2_DestroyActor() end) end
end

N.on("bpo", function(m, from)
  local owner, mesh = m[4], m[5]
  if N.isHost() and from and not from:IsLocalController() then relay(table.concat(m, "|", 3), from) end
  local sig = table.concat(m, "|", 6, 11)
  local g = BP.ghosts[owner]
  if g and g.sig == sig and g.a and g.a:IsValid() then g.t = os.clock(); return end
  destroyGhost(owner)
  local sm = StaticFindObject(mesh)
  if not (sm and sm:IsValid()) then pcall(function() sm = LoadAsset(mesh) end) end
  if not (sm and sm:IsValid()) then log("backpack: no mesh " .. tostring(mesh)); return end
  local at = {X = tonumber(m[6]), Y = tonumber(m[7]), Z = tonumber(m[8])}
  local rot = {Pitch = tonumber(m[9]), Yaw = tonumber(m[10]), Roll = tonumber(m[11])}
  local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = at, Scale3D = {X = 1, Y = 1, Z = 1}}
  local ok, err = pcall(function()
    local a = GS():BeginDeferredActorSpawnFromClass(pc():GetWorld(), StaticFindObject("/Script/Engine.Actor"), xf, 1, nil, 0)
    GS():FinishSpawningActor(a, xf, 0)
    local c = a:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"), false, xf, false)
    c:SetStaticMesh(sm)
    pcall(function() c:SetCollisionProfileName(FName("BlockAll"), true) end)
    c:SetCollisionEnabled(3)
    a:K2_SetActorLocationAndRotation(at, rot, false, {}, true)
    a:SetActorScale3D({X = tonumber(m[12]) or 1, Y = tonumber(m[13]) or 1, Z = tonumber(m[14]) or 1})
    BP.ghosts[owner] = {a = a, t = os.clock(), sig = sig}
  end)
  log("backpack: " .. owner .. "'s backpack shown ok=" .. tostring(ok) .. " " .. tostring(err or ""))
end)
N.on("bpc", function(m, from)
  if N.isHost() and from and not from:IsLocalController() then relay(table.concat(m, "|", 3), from) end
  destroyGhost(m[4])
end)

local function myOwnerKey()
  if N.isHost() then return "H" end
  local ok, pid = pcall(function() return pc().PlayerState:GetPlayerId() end)
  return "C" .. tostring(ok and pid or 0)
end

-- 1초마다 위치 보냄, 2.5초 소식 없으면 지움
function BP.step()
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  local now = os.clock()
  local wk = worldKey(p:GetWorld())
  if BP.world ~= wk then
    BP.world = wk; BP.ghosts = {}; BP.open = nil

    BP.preset = {}
    for _, a in ipairs(FindAllOf("BackpackParent_C") or {}) do if a:IsValid() then BP.preset[a:GetFullName()] = true end end
    return
  end

  for owner, g in pairs(BP.ghosts) do if now - g.t > 2.5 then destroyGhost(owner); log("backpack: " .. owner .. "'s backpack closed (no news)") end end
  local me = p.Pawn:K2_GetActorLocation()
  local mine
  for _, a in ipairs(FindAllOf("BackpackParent_C") or {}) do
    if alive(a) and not BP.preset[a:GetFullName()] then
      local hidden = false; pcall(function() hidden = a.bHidden end)
      local l = a:K2_GetActorLocation()
      if not hidden and (l.X - me.X) ^ 2 + (l.Y - me.Y) ^ 2 < 800 ^ 2 then mine = a end
    end
  end
  local owner = myOwnerKey()
  if mine then
    if not BP.lastSent or now - BP.lastSent > 1.0 or BP.open ~= mine:GetFullName() then
      local ok, mesh = pcall(function() return (mine.RootMesh.StaticMesh:GetFullName():gsub("^%S+%s+", "")) end)
      if ok and mesh then
        local l, r, s = mine:K2_GetActorLocation(), mine:K2_GetActorRotation(), mine:GetActorScale3D()
        relay(table.concat({"bpo", owner, mesh, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll),
          string.format("%.3f", s.X), string.format("%.3f", s.Y), string.format("%.3f", s.Z)}, "|"))
        if BP.open ~= mine:GetFullName() then log("backpack: mine opened") end
        BP.open, BP.lastSent = mine:GetFullName(), now
      end
    end
  elseif BP.open then
    BP.open = nil; relay("bpc|" .. owner); log("backpack: mine closed")
  end
end

if not BP.loop then
  BP.loop = LoopInGameThreadWithDelay(300, function()
    local ok, err = xpcall(BP.step, debug.traceback)
    if not ok and not BP.errShown then BP.errShown = true; log("coop_backpack error: " .. tostring(err)) end
  end)
end
log("coop_backpack on")
return BP
