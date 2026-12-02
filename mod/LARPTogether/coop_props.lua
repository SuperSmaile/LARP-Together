-- 문, 서랍 같은 움직이는 소품
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local PR = _G.CoopProps or {}
_G.CoopProps = PR
PR.classes = {"BackpackParent_C"}
PR.mine = PR.mine or {}
PR.mirrors = PR.mirrors or {}
PR.nextKey = PR.nextKey or 1
PR.lastLoc = PR.lastLoc or {}

local function f1(x) return string.format("%.2f", x) end
local function out(msg)
  if N.isHost() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, msg) end
    end
  else N.send(msg) end
end
local function relay(m, from)
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  end
end

local function meshes(a)
  local list = {}
  local smc = StaticFindObject("/Script/Engine.StaticMeshComponent")
  local arr = a:K2_GetComponentsByClass(smc)
  local function add(c)

    if c and type(c) == "userdata" and c.IsValid == nil and c.get then c = c:get() end
    if c and c.IsValid and c:IsValid() then
      local m = c.StaticMesh
      if m and m:IsValid() and c:IsVisible() then list[#list + 1] = {c = c, path = (m:GetFullName():gsub("^%S+%s+", ""))} end
    end
  end
  if type(arr) == "table" then for _, c in ipairs(arr) do add(c) end
  else pcall(function() arr:ForEach(function(i, e) add(e:get()) end) end) end
  return list
end

function PR.scan()
  local seen = {}
  local side = N.isHost() and "H" or "C"
  for _, cls in ipairs(PR.classes) do
    for _, a in ipairs(FindAllOf(cls) or {}) do
      local hidden = false; pcall(function() hidden = a.bHidden end)
      if alive(a) and not hidden then
        local k = a:GetFullName(); seen[k] = true

        local l = a:K2_GetActorLocation()
        local last = PR.lastLoc[k]
        if PR.mine[k] and last and (math.abs(last[1] - l.X) + math.abs(last[2] - l.Y) + math.abs(last[3] - l.Z)) > 0.5 then
          out(table.concat({"prmv", PR.mine[k], f1(l.X), f1(l.Y), f1(l.Z)}, "|"))
        end
        if not PR.mine[k] or not last or (math.abs(last[1] - l.X) + math.abs(last[2] - l.Y) + math.abs(last[3] - l.Z)) > 0.5 then
          PR.lastLoc[k] = {l.X, l.Y, l.Z}
        end
        if not PR.mine[k] then
          local key = side .. PR.nextKey; PR.nextKey = PR.nextKey + 1
          PR.mine[k] = key
          local ms = meshes(a)
          out(table.concat({"pr", key, #ms, cls, f1(l.X), f1(l.Y), f1(l.Z)}, "|"))
          for _, e in ipairs(ms) do
            local l, r, s = e.c:K2_GetComponentLocation(), e.c:K2_GetComponentRotation(), e.c:K2_GetComponentScale()
            out(table.concat({"prm", key, e.path, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll), f1(s.X), f1(s.Y), f1(s.Z)}, "|"))
          end
        end
      end
    end
  end
  for k, key in pairs(PR.mine) do
    if not seen[k] then PR.mine[k] = nil; out("prx|" .. key) end
  end
end

N.on("pr", function(m, from)
  relay(m, from)
  local key = m[4]
  if PR.mirrors[key] then pcall(function() PR.mirrors[key]:K2_DestroyActor() end) end
  local p = pc(); local world = p:GetWorld()
  local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = {X = 0, Y = 0, Z = 0}, Scale3D = {X = 1, Y = 1, Z = 1}}
  local a = GS():BeginDeferredActorSpawnFromClass(world, StaticFindObject("/Script/Engine.Actor"), xf, 1, nil, 0)
  GS():FinishSpawningActor(a, xf, 0)
  a:AddComponentByClass(StaticFindObject("/Script/Engine.SceneComponent"), false, xf, false)
  PR.mirrors[key] = a
  PR.origin = PR.origin or {}; PR.origin[key] = {tonumber(m[7]) or 0, tonumber(m[8]) or 0, tonumber(m[9]) or 0}
end)

N.on("prmv", function(m, from)
  relay(m, from)
  local a = PR.mirrors[m[4]]; local o = PR.origin and PR.origin[m[4]]
  if not (a and a:IsValid() and o) then return end
  a:K2_SetActorLocation({X = tonumber(m[5]) - o[1], Y = tonumber(m[6]) - o[2], Z = tonumber(m[7]) - o[3]}, false, {}, true)
end)

N.on("prm", function(m, from)
  relay(m, from)
  local a = PR.mirrors[m[4]]; if not (a and a:IsValid()) then return end
  local mesh = StaticFindObject(m[5]); if not (mesh and mesh:IsValid()) then mesh = (LoadAny or LoadAsset)(m[5]) end
  if not (mesh and mesh:IsValid()) then log("props: no mesh " .. m[5]); return end
  local ID = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = {X = 0, Y = 0, Z = 0}, Scale3D = {X = 1, Y = 1, Z = 1}}
  local c = a:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"), false, ID, false)
  c:SetStaticMesh(mesh)
  c:K2_SetWorldLocationAndRotation({X = tonumber(m[6]), Y = tonumber(m[7]), Z = tonumber(m[8])},
    {Pitch = tonumber(m[9]), Yaw = tonumber(m[10]), Roll = tonumber(m[11])}, false, {}, true)
  c:SetWorldScale3D({X = tonumber(m[12]), Y = tonumber(m[13]), Z = tonumber(m[14])})
  pcall(function() c:SetCollisionProfileName(FName("BlockAll"), true) end)

  pcall(function() c:SetCollisionResponseToChannel(2, 0); c:SetCollisionResponseToChannel(4, 0) end)
end)

N.on("prx", function(m, from)
  relay(m, from)
  local a = PR.mirrors[m[4]]
  if a and a:IsValid() then a:K2_DestroyActor() end
  PR.mirrors[m[4]] = nil
end)

function PR.reset() PR.mine, PR.mirrors, PR.lastLoc = {}, {}, {} end

if not PR.loop then
  PR.loop = LoopInGameThreadWithDelay(250, function()
    local ok, err = xpcall(function()
      local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
      local wn = worldKey(p:GetWorld())
      if PR.world ~= wn then PR.reset(); PR.world = wn end
      if not p.Pawn:IsA(StaticFindObject("/Script/Engine.Character")) then return end
      PR.scan()
    end, debug.traceback)
    if not ok and not PR.errShown then PR.errShown = true; log("coop_props error: " .. tostring(err)) end
  end)
end
log("coop_props on")
return PR
