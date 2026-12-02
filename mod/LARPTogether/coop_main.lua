-- 모듈 전부 여기서 로드
pcall(dofile, MODDIR .. "coop_prof.lua")
_G.Puppet = _G.Puppet or dofile(MODDIR .. "puppet.lua")
dofile(MODDIR .. "coop_net.lua")
dofile(MODDIR .. "coop_bridge.lua")
dofile(MODDIR .. "coop_char.lua")
dofile(MODDIR .. "coop_puppets.lua")
dofile(MODDIR .. "coop_money.lua")
dofile(MODDIR .. "coop_items.lua")
dofile(MODDIR .. "coop_assets.lua")
dofile(MODDIR .. "coop_props.lua")
dofile(MODDIR .. "coop_state.lua")
dofile(MODDIR .. "coop_travel.lua")
dofile(MODDIR .. "coop_move.lua")
dofile(MODDIR .. "coop_world.lua")
dofile(MODDIR .. "coop_quests.lua")
dofile(MODDIR .. "coop_bank.lua")
dofile(MODDIR .. "coop_cars.lua")
dofile(MODDIR .. "coop_stream.lua")
dofile(MODDIR .. "coop_persist.lua")
dofile(MODDIR .. "coop_seat.lua")
dofile(MODDIR .. "coop_auction.lua")
dofile(MODDIR .. "coop_wear.lua")
dofile(MODDIR .. "coop_tools.lua")
dofile(MODDIR .. "coop_p2.lua")
dofile(MODDIR .. "coop_backpack.lua")
dofile(MODDIR .. "coop_sleep.lua")
pcall(dofile, MODDIR .. "coop_steam.lua")
pcall(dofile, MODDIR .. "coop_sound.lua")
pcall(dofile, MODDIR .. "coop_menu.lua")

local C = _G.CoopMain or {}
_G.CoopMain = C

local function onWorld(wn)
  if C.world == wn then return end
  C.world = wn

  local function kill(pup) pcall(function() Puppet.destroy(pup) end) end
  if CoopMoney then
    for _, b in pairs(CoopMoney.bundles or {}) do if b.pup then kill(b.pup) end end
    CoopMoney.bundles = {}; CoopMoney.pending = {}; CoopMoney.myDrop = nil
  end
  if CoopPuppets then
    for _, st in pairs(CoopPuppets.byPawn or {}) do kill(st.pup) end
    CoopPuppets.byPawn = {}
  end
  log("coop: world " .. wn)
end

-- 플레이어 들어올 때마다 HUD가 하나씩 더 생김;; 중복 제거
local function dedupeHud()
  local function num(o) return tonumber(o:GetFName():ToString():match("_(%d+)$")) or 0 end
  local by = {}
  for _, w in ipairs(FindAllOf("UserWidget") or {}) do
    if w:IsValid() and w:IsInViewport() then
      local c = w:GetClass():GetFName():ToString()
      if c == "StatsHUD_C" or c == "TooltipWidget_C" then by[c] = by[c] or {}; table.insert(by[c], w) end
    end
  end
  local removed = 0
  for _, list in pairs(by) do
    table.sort(list, function(a, b) return num(a) > num(b) end)
    for i = 2, #list do list[i]:RemoveFromParent(); removed = removed + 1 end
  end
  if removed > 0 then
    local p = pc(); if p then pcall(function() p:StatsChange() end) end
    log("coop: removed " .. removed .. " duplicate HUD widgets")
  end
end

if not C.loop then
  C.loop = LoopInGameThreadWithDelay(1000, function()
    local ok, err = xpcall(function()
      local p = pc(); if not p then return end
      onWorld(worldKey(p:GetWorld()))
      dedupeHud()
    end, debug.traceback)
    if not ok and not C.errShown then C.errShown = true; log("coop_main error: " .. tostring(err)) end
  end)
end
log("coop_main loaded")
