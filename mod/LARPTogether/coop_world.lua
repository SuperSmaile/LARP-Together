-- 땅 파기 / 구매 결과 공유
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local I = _G.CoopItems
local W = _G.CoopWorld or {}
_G.CoopWorld = W

local function f1(x) return string.format("%.1f", x) end
local function out(msg)
  if N.isHost() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, msg) end
    end
  else N.send(msg) end
end

if _G.CoopProps then
  local have = {}
  for _, c in ipairs(CoopProps.classes) do have[c] = true end
  for _, c in ipairs({"DugDirtPile_C", "MarkerPost_C"}) do if not have[c] then table.insert(CoopProps.classes, c) end end
end

function W.afterDig()
  if N.isHost() or not I then return end
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  local me = p.Pawn:K2_GetActorLocation()
  local n = 0
  for id, a in pairs(I.byId) do
    local au = I.auth and I.auth[id]
    if au and alive(a) then
      local l = a:K2_GetActorLocation()
      local dx, dy = l.X - me.X, l.Y - me.Y
      if dx * dx + dy * dy < 400 * 400 and math.abs(l.X - au[1]) + math.abs(l.Y - au[2]) + math.abs(l.Z - au[3]) > 5 then
        local r = a:K2_GetActorRotation()
        local ph = 0; pcall(function() if a.RootMesh:IsSimulatingPhysics(FName("None")) then ph = 1 end end)
        out(table.concat({"fin", id, ph, f1(l.X), f1(l.Y), f1(l.Z), f1(r.Pitch), f1(r.Yaw), f1(r.Roll)}, "|"))
        I.auth[id] = {l.X, l.Y, l.Z, r.Pitch, r.Yaw, r.Roll}
        n = n + 1
      end
    end
  end
  if n > 0 then log("world: dig moved " .. n .. " items, sent to host") end
end

function W.afterBuy(item)
  if not (I and alive(item)) then return end
  local id = I.idOf[item:GetFullName()]
  if type(id) ~= "number" then return end
  local sale = true; pcall(function() sale = item.IsForSale end)
  out("sale|" .. id .. "|" .. (sale and 1 or 0))
  log("world: bought item " .. id .. " -> sale=" .. tostring(sale))
end

N.on("sale", function(m, from)
  local id = tonumber(m[4])
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(Controllers()) do
      if p:IsValid() and not p:IsLocalController() and p ~= from and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, table.concat(m, "|", 3)) end
    end
  end
  local a = I and I.byId[id]
  if not alive(a) then return end
  pcall(function() a.IsForSale = (m[5] == "1") end)
  pcall(function() a:CheckIfForSale() end)
end)

W.hooks = W.hooks or {}
local HOOKS = {
  dig = {"/Game/Items/Tools/Shovels/ShovelParent.ShovelParent_C:Dig", function()
    ExecuteInGameThreadWithDelay(700, function() pcall(W.afterDig) end)
  end},
  buy = {"/Game/Items/ItemParent.ItemParent_C:BuyItem", function(self)
    local item = self:get()
    ExecuteInGameThreadWithDelay(300, function() pcall(W.afterBuy, item) end)
  end},
}
if not W.loop then
  W.loop = LoopInGameThreadWithDelay(2000, function()
    for name, h in pairs(HOOKS) do
      if not W.hooks[name] then
        local ok = pcall(RegisterHook, h[1], h[2])
        if ok then W.hooks[name] = true; log("world: hook " .. name .. " on") end
      end
    end
  end)
end
log("coop_world on")
return W
