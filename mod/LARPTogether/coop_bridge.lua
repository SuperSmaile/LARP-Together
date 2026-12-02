-- 다른 모드(ZIS-5)랑 메시지 주고받기
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local B = _G.CoopBridge or {}
_G.CoopBridge = B
B.peers = B.peers or {}

local function sv(name)
  local ok, v = pcall(function() return ModRef:GetSharedVariable(name) end)
  if ok then return v end
  return nil
end
local function setsv(name, v) pcall(function() ModRef:SetSharedVariable(name, v) end) end
setsv("bridge_ver", 1)

local function pid(p)
  local ok, id = pcall(function() return tostring(p.PlayerState.PlayerId) end)
  return ok and id or "?"
end
local function remotes()
  local out = {}
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then out[#out + 1] = p end
  end
  return out
end

N.on("bx", function(m, from)
  local ch = m[4]
  if not ch or ch == "" then return end
  local msg = table.concat(m, "|", 5)
  local who = "host"
  if from and from:IsValid() and not from:IsLocalController() then who = pid(from); B.peers[who] = from end
  setsv(ch .. "_rx", (sv(ch .. "_rx") or "") .. who .. "\t" .. msg .. "\n")
end)

function B.step()
  local chs = sv("bridge_channels")
  if not chs or chs == "" then return end
  for ch in chs:gmatch("[^,]+") do
    local tx = sv(ch .. "_tx")
    if tx and tx ~= "" then
      setsv(ch .. "_tx", "")
      for line in tx:gmatch("[^\n]+") do
        local to, msg = line:match("^(.-)\t(.*)$")
        if msg then
          local wire = "bx|" .. ch .. "|" .. msg
          if to == "host" then
            if not N.isHost() then N.send(wire) end
          elseif to == "all" then
            if N.isHost() then for _, p in ipairs(remotes()) do N.sendTo(p, wire) end end
          else
            local p = B.peers[to]
            if not (p and p:IsValid()) then
              for _, q in ipairs(remotes()) do if pid(q) == to then p = q end end
            end
            if p and p:IsValid() then N.sendTo(p, wire) end
          end
        end
      end
    end
  end
end

if not B.loop then
  B.loop = LoopInGameThreadWithDelay(50, function()
    local ok, err = pcall(B.step)
    if not ok and not B.errShown then B.errShown = true; log("coop_bridge error: " .. tostring(err)) end
  end)
end
log("coop_bridge on")
return B
