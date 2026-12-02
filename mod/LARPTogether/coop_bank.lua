-- 공동 계좌. 잔액은 호스트 파일에
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
_G.Puppet = _G.Puppet or dofile(MODDIR .. "puppet.lua")
local B = _G.CoopBank or {}
_G.CoopBank = B
B.place = {map = "StoresNew", x = -690, y = 0, z = -6, yaw = 0}
B.scale = {X = 1, Y = 1, Z = 1}

B.slotMats = {
  brick = "/Game/Temp/OldRedBricksMat.OldRedBricksMat",
  plaster = "/Game/Materials/Beige.Beige",
  stone = "/Game/Materials/ConcreteBricks.ConcreteBricks",
  trim = "/Game/Materials/OldWhitePaint.OldWhitePaint",
  wood_dark = "/Game/Materials/FurnitureWood2.FurnitureWood2",
  wood_floor = "/Game/Materials/Parquet.Parquet",
  glass = "/Game/Materials/Glass.Glass",
  metal = "/Game/Materials/DarkMetal.DarkMetal",
  roof = "/Game/Materials/PlateRoof.PlateRoof",
  ceiling = "/Game/Materials/OldWhitePaint.OldWhitePaint",
  sign_text = "/Game/Materials/OldWhitePaint.OldWhitePaint",
}
B.counter = {x = -3, y = 0}
B.reach = 190
B.key = "H"
B.account = B.account or 0
B.ui = B.ui or {}
B.nextReq = B.nextReq or 1
B.pending = B.pending or {}

local function valid(o) return o ~= nil and o:IsValid() end
local function gi() return FindFirstOf("OstaGameInstance_C") end
local function eur(c) c = math.floor(c + 0.5); return string.format("%d,%02d EUR", c // 100, c % 100) end
local function wallet() local p = pc(); return (p and p.Balance) or 0 end
local function addWallet(d)
  local p = pc(); if not p then return end
  p.Balance = p.Balance + d
  pcall(function() p:StatsChange() end)
end

local function bankFile()
  local slot = 1; local g = gi(); if g and g.CurrentSave and g.CurrentSave > 0 then slot = g.CurrentSave end
  return MODDIR .. "bank_slot" .. slot .. ".txt"
end
function B.load()
  local f = io.open(bankFile(), "r")
  B.account = f and (tonumber(f:read("*l") or "0") or 0) or 0
  if f then f:close() end
end
function B.save()
  local f = io.open(bankFile(), "w"); if f then f:write(tostring(B.account)); f:close() end
end
local function broadcastBal()
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then N.sendTo(p, "bbal|" .. B.account) end
  end
  B.refreshUI()
end

local function hostOp(kind, req, amount, from)
  amount = math.floor(tonumber(amount) or 0)
  if amount <= 0 then N.sendTo(from, "bfail|" .. req .. "|amount"); return end
  if kind == "wd" and B.account < amount then N.sendTo(from, "bfail|" .. req .. "|not enough in the account"); return end
  B.account = B.account + ((kind == "dep") and amount or -amount)
  B.save()
  N.sendTo(from, "bok|" .. req .. "|" .. ((kind == "dep") and -amount or amount))
  broadcastBal()
  log(string.format("bank: %s %s -> account %s", kind, eur(amount), eur(B.account)))
end
N.on("bdep", function(m, from) if N.isHost() then hostOp("dep", m[4], m[5], from) end end)
N.on("bwd", function(m, from) if N.isHost() then hostOp("wd", m[4], m[5], from) end end)
N.on("bget", function(m, from) if N.isHost() then N.sendTo(from, "bbal|" .. B.account) end end)
N.on("bbal", function(m) B.account = tonumber(m[4]) or 0; B.refreshUI() end)
N.on("bok", function(m)
  B.pending[m[4]] = nil
  addWallet(tonumber(m[5]) or 0)
  B.msg = nil; B.refreshUI()
end)
N.on("bfail", function(m) B.pending[m[4]] = nil; B.msg = "Refused: " .. tostring(m[5]); B.refreshUI() end)

function B.request(kind, amount)
  amount = math.floor(amount)
  if amount <= 0 then return end
  if kind == "dep" and wallet() < amount then B.msg = "Not enough money in your wallet"; B.refreshUI(); return end
  local req = tostring(B.nextReq); B.nextReq = B.nextReq + 1
  B.pending[req] = true
  N.send((kind == "dep" and "bdep|" or "bwd|") .. req .. "|" .. amount)
end

-- 은행 건물 (StoresNew 맵)
function B.spawnBuilding()
  local p = pc(); if not p then return end
  local pl = B.place
  B.bld = Puppet.spawn(p:GetWorld(), "bank", {X = pl.x, Y = pl.y, Z = pl.z}, {collision = true, slotMats = B.slotMats})
  if B.bld then B.bld.actor:K2_SetActorRotation({Pitch = 0, Yaw = pl.yaw, Roll = 0}, false); pcall(function() B.bld.actor:SetActorScale3D(B.scale) end) end
  log("bank: building placed")
end
local function counterWorld()
  local pl = B.place; local yr = math.rad(pl.yaw)
  local c, s = math.cos(yr), math.sin(yr)
  local o = B.off or {0, 0, 0}
  return pl.x + o[1] + B.counter.x * c - B.counter.y * s, pl.y + o[2] + B.counter.x * s + B.counter.y * c
end

local function ucls(n) return StaticFindObject("/Script/UMG." .. n) end
local function WBL() return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary") end

local C = {btn = {R = 0.015, G = 0.015, B = 0.015, A = 0.86}, btnHover = {R = 0.11, G = 0.11, B = 0.11, A = 0.92},
  shade = {R = 0, G = 0, B = 0, A = 0.45}, text = {R = 1, G = 1, B = 1, A = 1},
  dim = {R = 1, G = 1, B = 1, A = 0.72}, bad = {R = 1.0, G = 0.55, B = 0.5, A = 1}}
local function fontOf(kind)
  return StaticFindObject((kind == "display" or kind == "title") and "/Game/Fonts/ZTNature-Regular_Font.ZTNature-Regular_Font"
    or "/Game/Fonts/SimplexSans-Regular_Font.SimplexSans-Regular_Font")
end
local function text(tree, s, kind, size, color)
  local tb = StaticConstructObject(ucls("TextBlock"), tree)
  local f = fontOf(kind)
  local face = (kind == "display") and "Bold" or "Default"
  if valid(f) then pcall(function() tb.Font.FontObject = f; tb.Font.TypefaceFontName = FName(face); tb.Font.Size = size end) end
  tb:SetColorAndOpacity({SpecifiedColor = color or C.text, ColorUseRule = 0})
  tb:SetShadowOffset({X = 1, Y = 1}); tb:SetShadowColorAndOpacity({R = 0, G = 0, B = 0, A = 0.6})
  pcall(function() tb:SetJustification(1) end)
  tb:SetText(FText(s))
  return tb
end
local function button(tree, label, size, width)
  local b = StaticConstructObject(ucls("Button"), tree)

  pcall(function()
    local st = b.WidgetStyle
    for _, k in ipairs({"Normal", "Hovered", "Pressed"}) do
      st[k].DrawAs = 3
      st[k].TintColor = {SpecifiedColor = (k == "Normal") and C.btn or C.btnHover, ColorUseRule = 0}
    end
    b:SetStyle(st)
  end)
  b:SetBackgroundColor({R = 1, G = 1, B = 1, A = 1})
  local sz = StaticConstructObject(ucls("SizeBox"), tree)
  pcall(function() sz:SetMinDesiredWidth(width or 180); sz:SetMinDesiredHeight((size or 34) + 20) end)
  sz:AddChild(text(tree, label, "display", size or 34))
  local s = b:AddChild(sz)
  pcall(function() s:SetPadding({Left = 18, Top = 4, Right = 18, Bottom = 4}); s:SetHorizontalAlignment(2); s:SetVerticalAlignment(2) end)
  return b
end
local function vadd(vb, w, top)
  local s = vb:AddChildToVerticalBox(w)
  pcall(function() s:SetPadding({Left = 0, Top = top or 0, Right = 0, Bottom = 0}); s:SetHorizontalAlignment(2) end)
end
local function hadd(hb, w)
  local s = hb:AddChildToHorizontalBox(w)
  pcall(function() s:SetPadding({Left = 6, Top = 0, Right = 6, Bottom = 0}) end)
end

B.btnState = B.btnState or {}
local function clicked(name, b)
  if not valid(b) then return false end
  local pressed = b:IsPressed(); local was = B.btnState[name]; B.btnState[name] = pressed
  return was and not pressed and b:IsHovered()
end

function B.buildUI()
  local p = pc(); if not p then return end
  local uw = WBL():Create(p, ucls("UserWidget"), p)
  local tree = uw.WidgetTree
  local canvas = StaticConstructObject(ucls("CanvasPanel"), tree); tree.RootWidget = canvas

  local hint = text(tree, "H to use the bank", "body", 26, C.text)
  local hs = canvas:AddChildToCanvas(hint)
  hs:SetAutoSize(true); hs:SetAnchors({Minimum = {X = 1, Y = 1}, Maximum = {X = 1, Y = 1}})
  hs:SetAlignment({X = 1, Y = 1}); hs:SetPosition({X = -24, Y = -62})

  local root = StaticConstructObject(ucls("Overlay"), tree)
  local rs = canvas:AddChildToCanvas(root)
  rs:SetAnchors({Minimum = {X = 0, Y = 0}, Maximum = {X = 1, Y = 1}}); rs:SetOffsets({Left = 0, Top = 0, Right = 0, Bottom = 0})
  local blur = StaticConstructObject(ucls("BackgroundBlur"), tree)
  pcall(function() blur:SetBlurStrength(6) end)
  local bs = root:AddChildToOverlay(blur); pcall(function() bs:SetHorizontalAlignment(0); bs:SetVerticalAlignment(0) end)
  local shade = StaticConstructObject(ucls("Border"), tree); shade:SetBrushColor(C.shade)
  local ss = root:AddChildToOverlay(shade); pcall(function() ss:SetHorizontalAlignment(0); ss:SetVerticalAlignment(0) end)
  local vb = StaticConstructObject(ucls("VerticalBox"), tree)
  local vs = root:AddChildToOverlay(vb); pcall(function() vs:SetHorizontalAlignment(2); vs:SetVerticalAlignment(1); vs:SetPadding({Left = 0, Top = 90, Right = 0, Bottom = 0}) end)
  vadd(vb, text(tree, "Bank", "title", 96, C.text), 0)
  local walletT = text(tree, "", "body", 30, C.text); vadd(vb, walletT, 18)
  local accT = text(tree, "", "body", 30, C.text); vadd(vb, accT, 4)
  local msgT = text(tree, "", "body", 24, C.bad); vadd(vb, msgT, 6)
  vadd(vb, text(tree, "Deposit", "body", 26, C.dim), 22)
  local depRow = StaticConstructObject(ucls("HorizontalBox"), tree); vadd(vb, depRow, 6)
  vadd(vb, text(tree, "Withdraw", "body", 26, C.dim), 18)
  local wdRow = StaticConstructObject(ucls("HorizontalBox"), tree); vadd(vb, wdRow, 6)
  local btns = {}
  for _, e in ipairs({{"10 EUR", 1000}, {"50 EUR", 5000}, {"100 EUR", 10000}, {"All", -1}}) do
    local bd = button(tree, e[1], 30, 150); hadd(depRow, bd); btns["dep" .. e[2]] = {b = bd, kind = "dep", amount = e[2]}
    local bw = button(tree, e[1], 30, 150); hadd(wdRow, bw); btns["wd" .. e[2]] = {b = bw, kind = "wd", amount = e[2]}
  end
  local closeB = button(tree, "Back", 34, 190); vadd(vb, closeB, 30)
  root:SetVisibility(1); hint:SetVisibility(1)
  uw:AddToViewport(45)
  B.ui = {w = uw, hint = hint, panel = root, walletT = walletT, accT = accT, msgT = msgT, btns = btns, closeB = closeB}
end

function B.refreshUI()
  local u = B.ui; if not valid(u.w) then return end
  pcall(function()
    u.walletT:SetText(FText("Your wallet   " .. eur(wallet())))
    u.accT:SetText(FText("Shared account   " .. eur(B.account)))
    u.msgT:SetText(FText(B.msg or ""))
  end)
end

function B.setOpen(open)
  local u = B.ui; local p = pc()
  B.open = open
  if valid(u.panel) then u.panel:SetVisibility(open and 0 or 1) end
  if open then B.msg = nil; N.send("bget"); B.refreshUI() end
  pcall(function()
    p.bShowMouseCursor = open

    if open then WBL():SetInputMode_GameAndUIEx(p, nil, 0, false, false) else WBL():SetInputMode_GameOnly(p, false) end
    p:SetIgnoreLookInput(open)
    p.UIOpen = open
  end)
end

function B.step()
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  local world = p:GetWorld()
  local wk = worldKey(world)
  if B.world ~= wk then
    B.world = wk; B.bld = nil; B.ui = {}; B.open = false; B.off = nil
    local lvl = ""; pcall(function() lvl = GS():GetCurrentLevelName(p, true):ToString() end)
    B.here = (lvl == B.place.map)
    if N.isHost() then B.load() end
    if B.here and p.Pawn:IsA(StaticFindObject("/Script/Engine.Character")) then B.spawnBuilding(); B.buildUI() end
  end

  local SMod = _G.CoopStream
  if not B.here and SMod and SMod.inst[B.place.map] and SMod.ready(B.place.map) and not alive(B.bld and B.bld.actor) then
    local e = SMod.inst[B.place.map]
    B.off = {e.ox, e.oy, e.oz}
    B.bld = Puppet.spawn(p:GetWorld(), "bank", {X = B.place.x + e.ox, Y = B.place.y + e.oy, Z = B.place.z + e.oz}, {collision = true, slotMats = B.slotMats})
    if B.bld then B.bld.actor:K2_SetActorRotation({Pitch = 0, Yaw = B.place.yaw, Roll = 0}, false); pcall(function() B.bld.actor:SetActorScale3D(B.scale) end) end
    if not valid(B.ui.w) then B.buildUI() end
    B.here = true
    log("bank: building placed on the streamed copy")
  end
  if not B.here or not valid(B.ui.w) then return end

  local l = p.Pawn:K2_GetActorLocation()
  local cx, cy = counterWorld()
  local near = (l.X - cx) ^ 2 + (l.Y - cy) ^ 2 < B.reach ^ 2

  local otherUI = false
  pcall(function() otherUI = (p.UIOpen and not B.open) or GS():IsGamePaused(p) end)
  if valid(B.ui.hint) then B.ui.hint:SetVisibility((near and not B.open and not otherUI) and 4 or 1) end
  local down, esc = false, false
  pcall(function() down = p:IsInputKeyDown({KeyName = FName(B.key)}) end)
  pcall(function() esc = p:IsInputKeyDown({KeyName = FName("Escape")}) end)
  if down and not B.keyWas and near and (B.open or not otherUI) then B.setOpen(not B.open) end
  if esc and not B.escWas and B.open then B.setOpen(false); B.escAt = os.time() end

  if B.escAt then
    if os.time() - B.escAt > 1 then B.escAt = nil
    else
      local paused = false; pcall(function() paused = GS():IsGamePaused(p) end)
      local found = false
      for _, w in ipairs(FindAllOf("UserWidget") or {}) do
        if w:IsValid() and w:IsInViewport() and w:GetClass():GetFName():ToString():find("PauseMenu") then
          pcall(function() w:RemoveFromParent() end); found = true
        end
      end
      if found or paused then
        pcall(function() GS():SetGamePaused(p, false) end)
        pcall(function() p.bShowMouseCursor = false; WBL():SetInputMode_GameOnly(p, false); p.UIOpen = false end)
        B.escAt = nil
      end
    end
  end
  B.keyWas = down; B.escWas = esc
  if B.open and not near then B.setOpen(false) end
  if B.open then
    for name, e in pairs(B.ui.btns) do
      if clicked(name, e.b) then
        local amt = e.amount
        if amt < 0 then amt = (e.kind == "dep") and wallet() or B.account end
        B.request(e.kind, amt)
      end
    end
    if clicked("close", B.ui.closeB) then B.setOpen(false) end
    B.refreshUI()
  end
end

if not B.loop then
  B.loop = LoopInGameThreadAfterFrames(2, function()
    local ok, err = xpcall(B.step, debug.traceback)
    if not ok and not B.errShown then B.errShown = true; log("coop_bank error: " .. tostring(err)) end
  end)
end
log("coop_bank on")
return B
