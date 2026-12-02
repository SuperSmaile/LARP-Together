-- 경매 동기화. 입찰은 호스트가 판정
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local A = _G.CoopAuction or {}
_G.CoopAuction = A
A.st = A.st or {}
A.esc = A.esc or {}
A.done = A.done or {}
A.sig = A.sig or {}

local function key(a) local l = a:K2_GetActorLocation(); return string.format("%d|%d", math.floor(l.X + 0.5), math.floor(l.Y + 0.5)) end
local function clean(s) return (tostring(s or ""):gsub("[|\r\n]", " ")) end
local function txt(c) local ok, s = pcall(function() return c.Text:ToString() end); return ok and clean(s) or "" end
local function vis(c) local ok, v = pcall(function() return c:IsVisible() end); return (ok and v) and 1 or 0 end
local function rot(c)
  local ok, r = pcall(function() return c.RelativeRotation end)
  if ok and r then return r.Pitch, r.Yaw, r.Roll end
  return 0, 0, 0
end
local function f1(x) return string.format("%.1f", x) end
local function wallet() local p = pc(); return (p and p.Balance) or 0 end
local function addWallet(d)
  if d == 0 then return end
  local p = pc(); if not p then return end
  p.Balance = p.Balance + d
  pcall(function() p:StatsChange() end)
end
local function remotes()
  local t = {}
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then t[#t + 1] = p end
  end
  return t
end
local function find(x, y)
  local best, bd
  for _, a in ipairs(FindAllOf("Auction_C") or {}) do
    if alive(a) then
      local l = a:K2_GetActorLocation()
      local d = (l.X - x) ^ 2 + (l.Y - y) ^ 2
      if d < 500 ^ 2 and (not bd or d < bd) then best, bd = a, d end
    end
  end
  return best
end

local function stateMsg(a, k, win)
  local lp, ly, lr = rot(a.LeftDoor)
  local rp, ry, rr = rot(a.RightDoor)
  local coll = 0; pcall(function() coll = a.OpeningCollision:GetCollisionEnabled() end)
  local b = function(v) return v and 1 or 0 end
  return table.concat({"auc", k, b(a.Closed), b(a.Sold), b(a.Toggled), tostring(a.HighestBid), tostring(a.BidStep), a.TimeLeft, win,
    f1(lp), f1(ly), f1(lr), f1(rp), f1(ry), f1(rr), vis(a.Locks), vis(a.AuctionSign), vis(a.BidButton), coll,
    txt(a.MaxPrice), txt(a.ActualPrice), txt(a.TimerTimeText)}, "|")
end

function A.hostStep()
  local rem = remotes()
  local now = os.clock()
  local p = pc()
  for _, a in ipairs(FindAllOf("Auction_C") or {}) do
    if alive(a) then
      local k = key(a)
      local s = A.st[k]
      local hb = a.HighestBid
      if not s then s = {hb = hb, win = a.PlayerHighestBidder and "H" or "N"}; A.st[k] = s end
      if hb ~= s.hb then
        if hb < s.hb then
          s.win = a.PlayerHighestBidder and "H" or "N"
        elseif a.PlayerHighestBidder then
          s.win = "H"
        else

          if s.win == "C" and p then p.Balance = p.Balance - s.hb; pcall(function() p:StatsChange() end) end
          s.win = "N"
        end
        s.hb = hb
      elseif s.win == "C" and not a.PlayerHighestBidder and not (a.Sold or a.Closed) then
        a.PlayerHighestBidder = true
      end

      if s.win == "C" and #rem == 0 and not a.Sold then a.PlayerHighestBidder = false; s.win = "N" end
      if #rem > 0 then
        local msg = stateMsg(a, k, s.win)
        if msg ~= A.sig[k] or now - (A.sentAt or 0) > 3 then
          A.sig[k] = msg
          for _, r in ipairs(rem) do N.sendTo(r, msg) end
        end
      end
    end
  end
  if now - (A.sentAt or 0) > 3 then A.sentAt = now end
end

function A.onInteracted(a, comp)
  if A.sim or not N.isHost() then return end
  local s = A.st[key(a)]
  local ok, isBtn = pcall(function() return comp:GetFullName() == a.BidButton:GetFullName() end)
  if s and s.win == "C" and ok and isBtn then a.PlayerHighestBidder = false end
end

N.on("aucbid", function(m, from)
  if not N.isHost() then return end
  local x, y, need = tonumber(m[4]), tonumber(m[5]), math.tointeger(tonumber(m[6]))
  local a = find(x, y); if not a then return end
  local k = key(a)
  local s = A.st[k] or {hb = a.HighestBid, win = a.PlayerHighestBidder and "H" or "N"}
  A.st[k] = s
  local prev = a.HighestBid
  if a.Closed or a.Sold or not need or prev + a.BidStep ~= need then
    log("auction: guest bid " .. tostring(need) .. " refused (now " .. tostring(prev) .. ")")
    A.sig[k] = nil; return
  end
  local p = pc(); local bal = p.Balance
  local wasHost = s.win == "H"

  a.PlayerHighestBidder = false
  p.Balance = bal + need + 100000000
  A.sim = true
  local ok, err = pcall(function() a:Interacted(a.BidButton) end)
  A.sim = false
  if ok and a.HighestBid == need then
    p.Balance = bal + (wasHost and prev or 0)
    a.PlayerHighestBidder = true
    s.win, s.hb = "C", need
    log("auction: guest leads with " .. tostring(need))
  else
    p.Balance = bal
    a.PlayerHighestBidder = wasHost
    log("auction: guest bid failed " .. tostring(err))
  end
  pcall(function() p:StatsChange() end)
  A.sig[k] = nil
end)

local AF = {
  tog = "Toggled_5_79725EAF4116FB874F437797599CB28A", id = "ID_11_0691A19A485C3DD785252E87C2FCD447",
  hb = "HighestBid_27_E0BD13E745CF2A97264C50BD5135AEDE", max = "MaxAuctionPrice_28_44361A4343AA9DF4DF3D389C063FFFE9",
  phb = "PlayerHighestBidder_32_D07E054D4AADF6E3EFAF94A966E5B83F", time = "TimeLeft_21_1ECBC82F4C323D0ADB27BDA872FB0BD7",
  closed = "Closed_31_989A011B4A2C2ED61E0A57B6A8CE1DE4", sold = "Bought_37_F4E609844A28952BC0F12E81622651D0",
}
local function inBox(a, ox) local l = a:K2_GetActorLocation(); return math.abs(l.X - ox) < 150000 end
local function money(c)
  local o = {}
  local ok = pcall(function()
    StaticFindObject("/Game/OstaFunctionLibrary.Default__OstaFunctionLibrary_C"):Int64ToMoneyString(c, pc(), o)
  end)
  if ok and o.String then return o.String:ToString() end
  return string.format("%d EUR", c // 100)
end

function A.initInstance(map, e)
  local PS = _G.CoopPersist
  local obj = PS and PS.loadFor and PS.loadFor(map)
  local saved = {}
  if obj then pcall(function() obj.Auctions:ForEach(function(i, it) local d = it:get(); saved[d[AF.id]:ToString()] = {
    tog = d[AF.tog], hb = d[AF.hb], max = d[AF.max], phb = d[AF.phb], time = d[AF.time], closed = d[AF.closed], sold = d[AF.sold]} end) end) end
  local nLoad, nNew = 0, 0
  for _, a in ipairs(FindAllOf("Auction_C") or {}) do
    if alive(a) and inBox(a, e.ox) then
      local id = ""; pcall(function() id = a.ID:ToString() end)
      local s = saved[id]
      if s then
        pcall(function()
          a.Toggled = s.tog; a.HighestBid = s.hb; a.MaxAuctionPrice = s.max; a.PlayerHighestBidder = s.phb
          a.TimeLeft = s.time; a.Closed = s.closed; a.Sold = s.sold
        end)
        if s.closed then pcall(function() a:SetClosed() end)
        elseif s.sold then pcall(function() a:SetOpen() end) end
        pcall(function() a:RefreshNumbers() end)
        pcall(function() a.MaxPrice:K2_SetText(FText(money(s.max))) end)
        nLoad = nLoad + 1
      else
        pcall(function() a:GenerateNew() end)
        nNew = nNew + 1
      end
    end
  end
  log("auction: " .. map .. " copy - " .. nLoad .. " from save, " .. nNew .. " new lots")
end

function A.writeSave(obj, ox)
  obj.Auctions:Empty()
  local n = 0
  for _, a in ipairs(FindAllOf("Auction_C") or {}) do
    if alive(a) and inBox(a, ox) then
      local s = A.st[key(a)]
      local row = {[AF.tog] = a.Toggled, [AF.id] = a.ID:ToString(), [AF.hb] = a.HighestBid, [AF.max] = a.MaxAuctionPrice,
        [AF.phb] = a.PlayerHighestBidder and not (s and s.win == "C"), [AF.time] = a.TimeLeft, [AF.closed] = a.Closed, [AF.sold] = a.Sold}
      obj.Auctions[obj.Auctions:GetArrayNum() + 1] = row
      n = n + 1
    end
  end
  log("auction: saved " .. n .. " auctions")
end

function A.instanceStep()
  local SM = _G.CoopStream; if not SM then return end
  local PS = _G.CoopPersist
  for map, e in pairs(SM.inst) do
    if not e.aucInit and SM.ready(map) then
      e.aucReadyAt = e.aucReadyAt or os.clock()
      local busy = PS and PS.spawnQ and PS.spawnQ.map == map

      if not busy and (e.restored == true or os.clock() - e.aucReadyAt > 6) then
        e.aucInit = true
        pcall(A.initInstance, map, e)
      end
    end
  end
end

local function setRot(c, P, Y, R) pcall(function() c:K2_SetRelativeRotation({Pitch = P, Yaw = Y, Roll = R}, false, {}, true) end) end
local function setVis(c, v) pcall(function() c:SetVisibility(v, false) end) end
local function setTxt(c, s) pcall(function() c:K2_SetText(FText(s)) end) end

N.on("auc", function(m)
  if N.isHost() then return end
  local a = find(tonumber(m[4]), tonumber(m[5])); if not a then return end
  local k = m[4] .. "|" .. m[5]
  local closed, sold, tog = m[6] == "1", m[7] == "1", m[8] == "1"
  local hb, step, time, win = math.tointeger(tonumber(m[9])) or 0, math.tointeger(tonumber(m[10])) or 0, tonumber(m[11]) or 0, m[12]
  A.view = A.view or {}
  A.view[k] = {closed = closed, sold = sold, hb = hb, step = step, win = win}

  local esc = A.esc[k] or 0
  if win == "C" and sold then
    A.esc[k] = nil; A.done[k] = true
  elseif win == "C" then
    if esc ~= hb then addWallet(esc - hb); A.esc[k] = hb end
    A.done[k] = nil
  else
    if esc > 0 then addWallet(esc); log("auction: outbid, refunded " .. tostring(esc)) end
    A.esc[k] = nil
    if not sold then A.done[k] = nil end
  end

  pcall(function()
    a.Closed = true; a.Sold = true; a.MaxAuctionPrice = 0
    a.Toggled = tog; a.HighestBid = hb; a.BidStep = step; a.TimeLeft = time + 30
    a.PlayerHighestBidder = (win == "C")
  end)
  pcall(function() a:RefreshNumbers() end)
  setRot(a.LeftDoor, tonumber(m[13]), tonumber(m[14]), tonumber(m[15]))
  setRot(a.RightDoor, tonumber(m[16]), tonumber(m[17]), tonumber(m[18]))
  setVis(a.Locks, m[19] == "1"); setVis(a.AuctionSign, m[20] == "1"); setVis(a.BidButton, m[21] == "1")
  pcall(function() a.OpeningCollision:SetCollisionEnabled(tonumber(m[22])) end)
  setTxt(a.MaxPrice, m[23] or ""); setTxt(a.ActualPrice, m[24] or ""); setTxt(a.TimerTimeText, m[25] or "")
end)

function A.onInteractedGuest(a, comp)
  if N.isHost() then return end
  local ok, isBtn = pcall(function() return comp:GetFullName() == a.BidButton:GetFullName() end)
  if not (ok and isBtn) then return end
  local l = a:K2_GetActorLocation()
  local k = string.format("%d|%d", math.floor(l.X + 0.5), math.floor(l.Y + 0.5))
  local v = A.view and A.view[k]
  if not v then

    local bd
    for kk, vv in pairs(A.view or {}) do
      local x, y = kk:match("^(-?%d+)|(-?%d+)$")
      local d = x and (tonumber(x) - l.X) ^ 2 + (tonumber(y) - l.Y) ^ 2
      if d and d < 100 ^ 2 and (not bd or d < bd) then k, v, bd = kk, vv, d end
    end
  end
  if not v or v.closed or v.sold then return end
  if v.win == "C" then return end
  local need = v.hb + v.step
  if wallet() < need then
    log("auction: not enough money for " .. tostring(need)); return
  end
  local x, y = k:match("^(-?%d+)|(-?%d+)$")
  N.send("aucbid|" .. x .. "|" .. y .. "|" .. tostring(need))
end

function A.refundAll()
  for k, esc in pairs(A.esc) do if esc > 0 then addWallet(esc); log("auction: refund " .. tostring(esc) .. " (left)") end end
  A.esc = {}; A.view = {}
end

if not A.hooked then
  A.hookLoop = LoopInGameThreadWithDelay(2000, function()
    if A.hooked then return end
    local ok = pcall(RegisterHook, "/Game/StaticInteractables/Auction.Auction_C:Interacted", function(self, comp)
      local a = self:get(); local c = comp and comp:get()
      if not (a and c) then return end
      if N.isHost() then pcall(A.onInteracted, a, c) else pcall(A.onInteractedGuest, a, c) end
    end)
    if ok then A.hooked = true; log("auction: hook on") end
  end)
end
if not A.loop then
  A.loop = LoopInGameThreadWithDelay(250, function()
    pcall(function()
      local p = pc(); if not p then return end
      local wk = worldKey(p:GetWorld())
      if A.world ~= wk then
        if not N.isHost() then A.refundAll() end
        A.world = wk; A.st = {}; A.sig = {}
      end
      if N.isHost() then A.instanceStep(); A.hostStep() end
    end)
  end)
end
log("coop_auction on")
return A
