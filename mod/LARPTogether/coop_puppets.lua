-- 다른 플레이어 인형 (호스트=테토, 나머지=미쿠)
_G.Puppet = _G.Puppet or dofile(MODDIR .. "puppet.lua")
local CP = _G.CoopPuppets or {}
_G.CoopPuppets = CP
CP.byPawn = CP.byPawn or {}
CP.models = CP.models or {"teto", "miku"}
CP.hzMove, CP.hzIdle, CP.hzFar, CP.hzHidden = 30, 5, 5, 2

for _, d in ipairs(_G.demoPups or {}) do Puppet.destroy(d) end
_G.demoPups = {}

local function modelFor(pawn, world)

  local chosen = _G.CoopChar and CoopChar.forPawn(pawn)
  if chosen then return chosen end
  local gs = world.GameState
  local ps = pawn.PlayerState
  local idx = 2
  if gs and gs:IsValid() and ps and ps:IsValid() then
    gs.PlayerArray:ForEach(function(i, e)
      local o = e:get()
      if o:IsValid() and o:GetFullName() == ps:GetFullName() then idx = i end
    end)
  end
  return CP.models[idx == 1 and 1 or 2]
end

-- 인형 위치/포즈 매 프레임 갱신
local function step(dt)
  local p = pc(); if not p then return end
  local world = p:GetWorld()
  local alive = {}

  local nowc = os.clock()
  local wa = world:GetAddress()
  if not CP.pawns or not CP.pawnsAt or nowc - CP.pawnsAt > 0.5 or CP.pawnsWorld ~= wa then
    CP.pawns = FindAllOf("OstaPlayerCharacter_C") or {}; CP.pawnsAt = nowc; CP.pawnsWorld = wa
  end
  for _, pawn in ipairs(CP.pawns) do

    local dead = not pawn:IsValid()
    if not dead then pcall(function() local l = pawn:K2_GetActorLocation(); dead = pawn:IsActorBeingDestroyed() or (math.abs(l.X) + math.abs(l.Y) + math.abs(l.Z) < 1) end) end
    if not dead and pawn:IsValid() and not dead and not pawn:IsLocallyControlled() then
      local key = pawn:GetFullName()
      alive[key] = true
      local st = CP.byPawn[key]

      if st and st.pup.actor:IsValid() and _G.CoopChar then
        local want = CoopChar.forPawn(pawn)
        if want and want ~= st.pup.name then Puppet.destroy(st.pup); CP.byPawn[key] = nil; st = nil; log("puppet: character changed to " .. want) end
      end
      if not st or not st.pup.actor:IsValid() then
        local name = modelFor(pawn, world)
        local pup = Puppet.spawn(world, name, pawn:K2_GetActorLocation())
        if pup then
          st = {pup = pup, phase = 0, t = 0}
          CP.byPawn[key] = st
          log("puppet " .. name .. " -> " .. key)
        end
      end
      if st then
        local loc = pawn:K2_GetActorLocation()
        local half = pawn.CapsuleComponent:GetScaledCapsuleHalfHeight()
        local rot = pawn:K2_GetActorRotation()

        local sr = _G.CoopSeat and CoopSeat.roleOfPawn(pawn)
        if sr then
          local at, cyaw, raise = CoopSeat.seatXf(sr)
          if at then rot = {Pitch = 0, Yaw = cyaw, Roll = 0}; loc = at; st.sitRaise = raise end
        end
        st.pup.actor:K2_SetActorLocationAndRotation({X = loc.X, Y = loc.Y, Z = loc.Z - half},
          {Pitch = 0, Yaw = rot.Yaw, Roll = 0}, false, {}, true)
        local v = pawn:GetVelocity()
        local speed = math.sqrt(v.X * v.X + v.Y * v.Y)

        local seatRole = _G.CoopSeat and CoopSeat.roleOfPawn(pawn)
        st.sit = (st.sit or 0) + ((seatRole and 1 or 0) - (st.sit or 0)) * math.min(1, dt * 6)
        if seatRole then speed = 0 end
        local s01 = math.min(1, speed / 350)
        st.s01 = (st.s01 or 0) + (s01 - (st.s01 or 0)) * math.min(1, dt * 8)
        st.phase = st.phase + dt * (2 + speed / 38)
        st.t = st.t + dt
        local aim = pawn:GetBaseAimRotation()
        local pitch = aim.Pitch; if pitch > 180 then pitch = pitch - 360 end

        local I, now = _G.CoopItems, os.clock()
        local crouchT = (I and I.remoteCrouch or 0)
        local target
        if I and I.gesture and now - I.gesture.t < 1.3 then
          crouchT = math.max(crouchT, 1); target = I.gesture
        elseif I and I.remoteHold and now - I.remoteHold.t < 0.5 then
          target = I.remoteHold
        end
        st.crouch = (st.crouch or 0) + (crouchT - (st.crouch or 0)) * math.min(1, dt * 7)
        local reach
        if target then

          local dx, dy, dz = target.x - loc.X, target.y - loc.Y, target.z - (loc.Z - half)
          local yr = math.rad(rot.Yaw); local c, s = math.cos(yr), math.sin(yr)
          reach = {r = {dx * c + dy * s, -dx * s + dy * c, dz}}
        end

        local lookAt
        local okc, cl = pcall(function() return p.PlayerCameraManager:GetCameraLocation() end)
        if okc and cl then
          local dx, dy, dz = cl.X - loc.X, cl.Y - loc.Y, cl.Z - (loc.Z - half)
          local yr = math.rad(rot.Yaw); local c, s = math.cos(yr), math.sin(yr)
          if dx * dx + dy * dy < 600 * 600 then lookAt = {dx * c + dy * s, -dx * s + dy * c, dz} end
        end

        local busy = st.s01 > 0.05 or reach ~= nil or st.crouch > 0.02 or (st.sit > 0.02 and st.sit < 0.98)
        local hz = busy and CP.hzMove or CP.hzIdle
        local dist2 = 0
        if okc and cl then dist2 = (cl.X - loc.X) ^ 2 + (cl.Y - loc.Y) ^ 2 end
        if dist2 > 2500 ^ 2 then hz = CP.hzFar end
        local seen = true
        pcall(function() seen = st.pup.actor:WasRecentlyRendered(0.25) end)
        if not seen then hz = CP.hzHidden end
        if not st.nextPose or now >= st.nextPose then
          st.nextPose = now + 1 / hz
          Puppet.pose(st.pup, {t = st.t, phase = st.phase, speed01 = st.s01, crouch = st.crouch, reach = reach, lookAt = lookAt,
            force = reach ~= nil or st.crouch > 0.02 or st.sit > 0.02, sit = st.sit, half = half, sitRaise = st.sitRaise,
            headPitch = math.max(-40, math.min(40, pitch * 0.7)), headYaw = 0, idle = not busy})

          if _G.CoopWear and CoopWear.follow then pcall(CoopWear.follow, st.pup) end
          if _G.CoopTools and CoopTools.follow then pcall(CoopTools.follow, st.pup, pawn) end
        end
      end
    end
  end
  for key, st in pairs(CP.byPawn) do
    if not alive[key] then Puppet.destroy(st.pup); CP.byPawn[key] = nil; log("puppet removed " .. key) end
  end
end

CP.step = step

if not CP.handle then
CP.last = os.clock()
CP.handle = LoopInGameThreadAfterFrames(1, function()
  local now = os.clock(); local dt = math.min(0.1, now - CP.last); CP.last = now
  local ok, err = xpcall(CP.step, debug.traceback, dt)
  if not ok and not CP.errShown then CP.errShown = true; log("coop_puppets error: " .. tostring(err)) end
end)
end
log("coop_puppets on")
