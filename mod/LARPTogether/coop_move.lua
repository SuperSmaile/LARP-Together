-- 걷기/달리기 속도 맞추기
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local MV = _G.CoopMove or {}
_G.CoopMove = MV

N.on("spd", function(m, from)
  if not N.isHost() or not from or from:IsLocalController() then return end
  local pawn = from.Pawn
  if pawn and pawn:IsValid() then

    local v = tonumber(m[4])
    pcall(function() pawn.WalkSpeed = v; pawn.CharacterMovement.MaxWalkSpeed = v end)
    if v ~= MV.lastLogged then MV.lastLogged = v; log("move: client speed " .. v) end
  end
end)

if not MV.loop then
  MV.loop = LoopInGameThreadAfterFrames(6, function()
    pcall(function()
      if N.isHost() then return end
      local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
      local cm = p.Pawn.CharacterMovement; if not (cm and cm:IsValid()) then return end
      local v = math.floor(cm.MaxWalkSpeed + 0.5)
      if v ~= MV.last or (os.clock() - (MV.lastT or 0)) > 5 then
        MV.last, MV.lastT = v, os.clock()
        N.send("spd|" .. v)
      end
    end)
  end)
end
log("coop_move on")
return MV
