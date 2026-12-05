-- 넣어둔 삽이랑 탐지기 인형 등에 붙이기
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local T = _G.CoopTools or {}
_G.CoopTools = T
T.byPid = T.byPid or {}
local ID = "ID_41_B2F941EB4E2EF9EA8F63B69FDC8E26C0"

T.place = {
  s = {seg = "spine2", at = {-22, 0, 14}, rot = {Pitch = 70, Yaw = 0, Roll = 0, Tilt = 28}},
  d = {seg = "spine2", at = {-28, 0, 14}, rot = {Pitch = 70, Yaw = 0, Roll = 0, Tilt = -28}},
}

local function slotIds(p)
  local s, d = 0, 0
  pcall(function() s = p.ShovelSlot[ID] or 0 end)
  pcall(function() d = p.DetectorSlot[ID] or 0 end)
  return tonumber(s) or 0, tonumber(d) or 0
end
local function myPid() local ok, v = pcall(function() return pc().PlayerState:GetPlayerId() end); return ok and v or nil end

N.on("tools", function(m, from)
  local pid, s, d = tonumber(m[4]), tonumber(m[5]) or 0, tonumber(m[6]) or 0
  if not pid then return end
  T.byPid[pid] = {s = s, d = d}
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  end
end)

function T.step()
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  local s, d = slotIds(p)
  local pid = myPid(); if not pid then return end
  local sig = s .. "|" .. d
  if sig ~= T.sent or not T.sentAt or os.clock() - T.sentAt > 10 then
    T.sent, T.sentAt = sig, os.clock()
    local msg = "tools|" .. pid .. "|" .. s .. "|" .. d
    if N.isHost() then
      for _, c in ipairs(Controllers()) do
        if c:IsValid() and not c:IsLocalController() and c.Pawn and c.Pawn:IsValid() then N.sendTo(c, msg) end
      end
    else
      N.send(msg)
    end
  end
end

T.meshPath = T.meshPath or {}
T.meshFail = T.meshFail or {}
-- CDO엔 메시 없어서 잠깐 스폰해서 가져옴
function T.meshOf(id)
  local path = T.meshPath[id]
  if path then
    local sm = StaticFindObject(path)
    if sm and sm:IsValid() then return sm end
  end
  local wk = worldKey(pc():GetWorld())
  if T.meshFail[id] == wk then return nil end
  T.meshFail[id] = wk

  local found
  pcall(function()
    local cls = CoopPersist and CoopPersist.idToClass(id)
    if not (cls and cls:IsValid()) then return end
    local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = {X = 0, Y = 0, Z = -100000}, Scale3D = {X = 1, Y = 1, Z = 1}}
    local a = GS():BeginDeferredActorSpawnFromClass(pc():GetWorld(), cls, xf, 1, nil, 0)
    GS():FinishSpawningActor(a, xf, 0)
    local sm = a.RootMesh.StaticMesh
    a:K2_DestroyActor()
    if sm and sm:IsValid() then
      T.meshPath[id] = (sm:GetFullName():gsub("^%S+%s+", ""))
      found = sm
    end
  end)
  if found then T.meshFail[id] = nil end
  return found
end

local SMC
local function setComp(pup, kind, id)
  pup.tools = pup.tools or {}
  local cur = pup.tools[kind]
  if cur and cur.id == id and cur.comp:IsValid() then return cur end
  if cur and cur.comp:IsValid() then pcall(function() cur.comp:K2_DestroyComponent(cur.comp) end) end
  pup.tools[kind] = nil
  if id == 0 then return nil end
  local sm = T.meshOf(id); if not sm then return nil end
  SMC = (SMC and SMC:IsValid()) and SMC or StaticFindObject("/Script/Engine.StaticMeshComponent")
  local c = pup.actor:AddComponentByClass(SMC, false, {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = {X = 0, Y = 0, Z = 0}, Scale3D = {X = 1, Y = 1, Z = 1}}, false)
  c:SetStaticMesh(sm)
  c:SetCollisionEnabled(0)
  pcall(function() c:SetCastShadow(true) end)
  pup.tools[kind] = {comp = c, id = id}
  log("tools: " .. (kind == "s" and "shovel" or "detector") .. " " .. id .. " shown on " .. pup.name)
  return pup.tools[kind]
end

function T.follow(pup, pawn)
  if not (pup and pup.segRot and pup.actor:IsValid()) then return end
  local okp, pid = pcall(function() return pawn.PlayerState:GetPlayerId() end)
  local have = (okp and T.byPid[pid]) or {s = 0, d = 0}
  for _, kind in ipairs({"s", "d"}) do
    local e = setComp(pup, kind, have[kind] or 0)
    if e then
      local pl = T.place[kind]
      local q, sp, seg = pup.segRot[pl.seg], pup.segPos[pl.seg], pup.model.byName[pl.seg]
      if q and sp and seg then
        local rel = Puppet.qrot(q, {pl.at[1], pl.at[2], pl.at[3]})

        local r = pl.rot
        local lq = Puppet.qmul(Puppet.qaxis(0, 0, 1, r.Yaw), Puppet.qmul(Puppet.qaxis(0, 1, 0, r.Pitch), Puppet.qaxis(1, 0, 0, r.Roll)))

        if r.Tilt then lq = Puppet.qmul(Puppet.qaxis(1, 0, 0, r.Tilt), lq) end
        local qq = Puppet.qmul(q, lq)

        if not e.center then
          e.center = {0, 0, 0}
          pcall(function() local b = e.comp:GetStaticMesh():GetBounds(); e.center = {b.Origin.X, b.Origin.Y, b.Origin.Z} end)
        end
        local c = Puppet.qrot(qq, e.center)
        pcall(function()
          e.comp:K2_SetRelativeTransform({Rotation = {X = qq[1], Y = qq[2], Z = qq[3], W = qq[4]},
            Translation = {X = sp[1] + rel[1] - c[1], Y = sp[2] + rel[2] - c[2], Z = sp[3] + rel[3] - c[3]}, Scale3D = {X = 1, Y = 1, Z = 1}}, false, {}, true)
        end)
      end
    end
  end
end

if not T.loop then
  T.loop = LoopInGameThreadWithDelay(500, function()
    local ok, err = xpcall(T.step, debug.traceback)
    if not ok and not T.errShown then T.errShown = true; log("coop_tools error: " .. tostring(err)) end
  end)
end
log("coop_tools on")
return T
