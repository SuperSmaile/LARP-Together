-- 돈 뭉치 주고받기. G키
_G.Puppet = _G.Puppet or dofile(MODDIR .. "puppet.lua")
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local MO = _G.CoopMoney or {}
_G.CoopMoney = MO
MO.amount = 5000
MO.key = "G"
MO.pickRadius = 85
MO.bundles = MO.bundles or {}
MO.pending = MO.pending or {}
MO.nextId = MO.nextId or 1
MO.nextReq = MO.nextReq or 1

local function balance() local p = pc(); return p and p.Balance or 0 end
local function addBalance(d)
  local p = pc(); if not p then return end
  p.Balance = p.Balance + d
  pcall(function() p:StatsChange() end)
  log(string.format("money: balance %+d -> %d", d, p.Balance))
end

local function spawnVisual(id, x, y, z)
  if MO.bundles[id] and MO.bundles[id].pup then return end
  local p = pc(); if not p then return end
  local pup = Puppet.spawn(p:GetWorld(), "euro50", {X = x, Y = y, Z = z})
  MO.bundles[id] = MO.bundles[id] or {}
  local b = MO.bundles[id]
  b.pup, b.x, b.y, b.z, b.t = pup, x, y, z, os.clock()
end

local function removeVisual(id)
  local b = MO.bundles[id]; if not b then return end
  if b.pup then Puppet.destroy(b.pup) end
  MO.bundles[id] = nil
end

N.on("drop", function(m, from)
  if not N.isHost() then return end
  local id = MO.nextId; MO.nextId = MO.nextId + 1
  local who = from and from:GetFName():ToString() or "?"
  MO.bundles[id] = {amount = tonumber(m[5]), by = who}
  N.broadcast(string.format("spawn|%d|%s|%s|%s|%s|%s", id, m[5], m[6], m[7], m[8], who))
  N.sendTo(from, string.format("drop_ok|%s|%d", m[4], id))
end)

N.on("pick", function(m, from)
  if not N.isHost() then return end
  local id = tonumber(m[4]); local b = MO.bundles[id]
  if b and not b.taken then
    b.taken = true
    N.broadcast(string.format("gone|%d", id))
    N.sendTo(from, string.format("pick_ok|%d|%d", id, b.amount or MO.amount))
  else
    N.sendTo(from, string.format("pick_fail|%d", id))
  end
end)

N.on("spawn", function(m)
  local id = tonumber(m[4])
  spawnVisual(id, tonumber(m[6]), tonumber(m[7]), tonumber(m[8]))
  local b = MO.bundles[id]; b.amount = tonumber(m[5]); b.by = m[9]
end)
N.on("gone", function(m) removeVisual(tonumber(m[4])) end)
N.on("drop_ok", function(m)
  MO.pending["d" .. m[4]] = nil
  addBalance(-MO.amount)
  MO.myDrop = {id = tonumber(m[5]), t = os.clock()}
end)
N.on("pick_ok", function(m)
  MO.pending["p" .. m[4]] = nil
  addBalance(tonumber(m[5]) or MO.amount)
end)
N.on("pick_fail", function(m) MO.pending["p" .. m[4]] = nil end)

local function feet(p)
  local pawn = p.Pawn
  local l = pawn:K2_GetActorLocation()
  return l.X, l.Y, l.Z - pawn.CapsuleComponent:GetScaledCapsuleHalfHeight(), pawn
end

function MO.drop()
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  if not p.Pawn:IsA(StaticFindObject("/Script/Engine.Character")) then return end
  if balance() < MO.amount then log("money: not enough for drop"); return end
  local x, y, z, pawn = feet(p)
  local f = pawn:GetActorForwardVector()
  local req = MO.nextReq; MO.nextReq = MO.nextReq + 1
  MO.pending["d" .. req] = true
  N.send(string.format("drop|%d|%d|%.1f|%.1f|%.1f", req, MO.amount, x + f.X * 90, y + f.Y * 90, z + 1))
end

function MO.step()
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end

  if not p.Pawn:IsA(StaticFindObject("/Script/Engine.Character")) then return end

  local down = false
  pcall(function() down = p:IsInputKeyDown({KeyName = FName(MO.key)}) end)
  if down and not MO.keyWas then
    local id = MO.lookedAt(p)
    if id then MO.pick(id) else MO.drop() end
  end
  MO.keyWas = down

  for _, b in pairs(MO.bundles) do
    if b.pup and b.pup.actor:IsValid() then
      b.yaw = ((b.yaw or 0) + 1.2) % 360
      b.pup.actor:K2_SetActorRotation({Pitch = 0, Yaw = b.yaw, Roll = 0}, false)
    end
  end
end

MO.pickDist, MO.pickCos = 250, math.cos(math.rad(10))
function MO.lookedAt(p)
  local cam = p.PlayerCameraManager
  local cl, cr = cam:GetCameraLocation(), cam:GetCameraRotation()
  local yw, pt = math.rad(cr.Yaw), math.rad(cr.Pitch)
  local fx, fy, fz = math.cos(pt) * math.cos(yw), math.cos(pt) * math.sin(yw), math.sin(pt)
  local best, bestCos
  for id, b in pairs(MO.bundles) do
    if b.pup and not MO.pending["p" .. id] then
      local dx, dy, dz = b.x - cl.X, b.y - cl.Y, (b.z + 1) - cl.Z
      local d = math.sqrt(dx * dx + dy * dy + dz * dz)
      if d < MO.pickDist and d > 1 then
        local c = (dx * fx + dy * fy + dz * fz) / d
        if c > MO.pickCos and (not bestCos or c > bestCos) then best, bestCos = id, c end
      end
    end
  end
  return best
end

function MO.pick(id)
  local b = MO.bundles[id]; if not b then return end
  MO.pending["p" .. id] = true
  N.send(string.format("pick|%d", id))

  local I = _G.CoopItems
  if I then
    local msg = string.format("gest|reach|%.1f|%.1f|%.1f", b.x, b.y, b.z)
    if N.isHost() then
      for _, pp in ipairs(Controllers()) do
        if pp:IsValid() and not pp:IsLocalController() and pp.Pawn and pp.Pawn:IsValid() then N.sendTo(pp, msg) end
      end
    else N.send(msg) end
  end
end

if not MO.loop then
  MO.loop = LoopInGameThreadAfterFrames(1, function()
    local ok, err = xpcall(MO.step, debug.traceback)
    if not ok and not MO.errShown then MO.errShown = true; log("coop_money error: " .. tostring(err)) end
  end)
end
log("coop_money on (key " .. MO.key .. ", " .. MO.amount / 100 .. " EUR)")
return MO
