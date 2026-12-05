-- 메인메뉴 Co-op 버튼 + 인게임 F6 패널
local CM = _G.CoopMenu or {}
_G.CoopMenu = CM
CM.state = CM.state or "idle"
CM.msg = CM.msg
CM.ip = CM.ip or "127.0.0.1"
CM.ui = {}
CM.btn = {}
CM.worldName = nil

local RECENT = MODDIR .. "coop_recent.txt"
local PORT_HINT = 7777

local C = {
  tile    = {R = 0, G = 0, B = 0, A = 0.67},
  field   = {R = 0, G = 0, B = 0, A = 0.55},
  text    = {R = 1, G = 1, B = 1, A = 1},
  dim     = {R = 0.93, G = 0.89, B = 0.82, A = 0.78},
  ok      = {R = 0.42, G = 0.86, B = 0.45, A = 1},
  bad     = {R = 1.0, G = 0.42, B = 0.40, A = 1},
  busy    = {R = 1.0, G = 0.82, B = 0.45, A = 1},
}

local function cls(name) return StaticFindObject("/Script/UMG." .. name) end
local function WBL() return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary") end
local function KSLo() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end
local function GSo() return StaticFindObject("/Script/Engine.Default__GameplayStatics") end

local function valid(o) return o ~= nil and o:IsValid() end

local function loadRecent()
  local f = io.open(RECENT, "r")
  if not f then return end
  local l = f:read("*l"); f:close()
  if l and l:match("%S") then CM.ip = l:match("^%s*(.-)%s*$") end
end
local function saveRecent(ip)
  local f = io.open(RECENT, "w")
  if f then f:write(ip .. "\n"); f:close() end
end
loadRecent()

local function fonts()
  if valid(CM.fontDisplay) and valid(CM.fontBody) then return end
  CM.fontDisplay = StaticFindObject("/Game/Fonts/ZTNature-Regular_Font.ZTNature-Regular_Font")
  CM.fontBody = StaticFindObject("/Game/Fonts/SimplexSans-Regular_Font.SimplexSans-Regular_Font")
end

local function styleText(tb, kind, size, color)
  fonts()
  local font = (kind == "display") and CM.fontDisplay or CM.fontBody
  local face = (kind == "display") and "Bold" or "Default"
  if valid(font) then
    local ok = pcall(function()
      tb.Font.FontObject = font
      tb.Font.TypefaceFontName = FName(face)
      tb.Font.Size = size
    end)
    if not ok then
      pcall(function() tb:SetFont({FontObject = font, TypefaceFontName = FName(face), Size = size}) end)
    end
  end
  tb:SetColorAndOpacity({SpecifiedColor = color or C.text, ColorUseRule = 0})
  tb:SetShadowOffset({X = 1.5, Y = 1.5})
  tb:SetShadowColorAndOpacity({R = 0, G = 0, B = 0, A = 0.55})
end

local function newW(tree, name) return StaticConstructObject(cls(name), tree) end

local function text(tree, s, kind, size, color)
  local tb = newW(tree, "TextBlock")
  styleText(tb, kind, size, color)
  tb:SetText(FText(s))
  return tb
end

local function setText(tb, s, color)
  if not valid(tb) then return end
  tb:SetText(FText(s))
  if color then tb:SetColorAndOpacity({SpecifiedColor = color, ColorUseRule = 0}) end
end

local function button(tree, label, size, refBtn)
  local b = newW(tree, "Button")
  if valid(refBtn) then
    pcall(function() b:SetStyle(refBtn.WidgetStyle) end)
  else
    b:SetBackgroundColor(C.tile)
  end
  local tb = text(tree, label, "display", size or 32)
  local s = b:AddChild(tb)
  pcall(function()
    s:SetPadding({Left = 18, Top = 2, Right = 28, Bottom = 2})
    s:SetHorizontalAlignment(1)
    s:SetVerticalAlignment(2)
  end)
  return b, tb
end

local function tile(tree, child, pad, color)
  local bd = newW(tree, "Border")
  bd:SetBrushColor(color or C.tile)
  bd:SetPadding(pad or {Left = 18, Top = 10, Right = 18, Bottom = 10})
  bd:SetContent(child)
  return bd
end

local function vadd(vb, w, top, halign)
  local s = vb:AddChildToVerticalBox(w)
  pcall(function()
    s:SetPadding({Left = 0, Top = top or 0, Right = 0, Bottom = 0})
    s:SetHorizontalAlignment(halign or 0)
  end)
  return s
end

local function clicked(name, b)
  if not valid(b) then CM.btn[name] = nil; return false end
  local pressed = b:IsPressed()
  local was = CM.btn[name]
  CM.btn[name] = pressed
  return was and not pressed and b:IsHovered()
end

local function exec(cmd)
  local p = pc(); if not valid(p) then return end
  log("[menu] exec: " .. cmd)
  KSLo():ExecuteConsoleCommand(p, cmd, p)
end

local function playersCount(world)
  local gs = world.GameState
  if valid(gs) then return gs.PlayerArray:GetArrayNum() end
  return 0
end

local function plural(n) return n == 1 and "1 player" or (n .. " players") end

local function validAddress(s)
  if not s or not s:match("%S") then return nil end
  s = s:match("^%s*(.-)%s*$")
  if not s:match("^[%w%.%-]+$") and not s:match("^[%w%.%-]+:%d+$") then return nil end
  return s
end

function CM.lanAddress()
  if CM.lan ~= nil then return CM.lan or nil end
  CM.lan = false
  pcall(function()
    local h = io.popen("ipconfig"); if not h then return end
    local out = h:read("*a"); h:close()
    for ip in out:gmatch("IPv4[^:]*:%s*([%d%.]+)") do
      if ip:match("^192%.168%.") or ip:match("^10%.") or ip:match("^172%.") or ip:match("^26%.") or ip:match("^25%.") then CM.lan = ip; break end
      if not CM.lan then CM.lan = ip end
    end
  end)
  return CM.lan or nil
end

-- 호스트 시작 전에 세이브 슬롯 백업부터
local function startHost()
  CM.state = "hosting_start"; CM.msg = nil

  local gi = FindFirstOf("OstaGameInstance_C")
  if valid(gi) then
    local slot = gi.CurrentSave
    if not slot or slot < 1 then slot = 1 end
    gi.CurrentSave = slot; gi.CurrentLevel = "Home"

    if _G.CoopPersist and CoopPersist.backupSlotAll then
      local ok, e = pcall(CoopPersist.backupSlotAll, slot)
      if not ok then log("[menu] host backup failed: " .. tostring(e)) end
    end
    pcall(function() gi:LoadStats() end)
    log("[menu] host on save slot " .. slot)
  end
  exec("open Home?listen")
end

local function startJoin(addr)
  CM.ip = addr; saveRecent(addr)
  if _G.CoopTravel and CoopTravel.setHost then CoopTravel.setHost(addr) end
  CM.state = "connecting"; CM.msg = nil; CM.t0 = os.clock()
  exec("open " .. addr)
end

CM.startHost, CM.startJoin = startHost, startJoin
local function cancelJoin()
  exec("cancel")
  CM.state = "idle"; CM.msg = "Stopped connecting."
end

local function ensurePuppets()
  if CM.puppetsOn then return end
  local ok, err = true, nil
  CM.puppetsOn = ok
  if not ok then log("[menu] puppets: " .. tostring(err)) end
end

CM.guestPrefix = "CoopGuest_"
-- 게스트는 호스트 집을 자기 슬롯에 저장하면 안 됨 -> CoopGuest_ 슬롯으로
local function redirectSlot(slotParam, fname)
  if CM.state ~= "connected" then return end
  local ok, err = pcall(function()
    local cur = slotParam:get():ToString()

    if cur:match("Stats$") or cur == "GameSettings" then return end
    if cur:sub(1, #CM.guestPrefix) ~= CM.guestPrefix then
      slotParam:set(CM.guestPrefix .. cur)
      log("[menu] guest save redirected: " .. cur .. " -> " .. CM.guestPrefix .. cur .. " (" .. fname .. ")")
    end
  end)
  if not ok then log("[menu] save redirect failed: " .. tostring(err)) end
end
if not _G.coopSaveHooks then
  _G.coopSaveHooks = true
  for _, fn in ipairs({"SaveGameToSlot", "AsyncSaveGameToSlot"}) do
    local ok, err = pcall(RegisterHook, "/Script/Engine.GameplayStatics:" .. fn, function(ctx, saveObj, slotName)
      redirectSlot(slotName, fn)
    end)
    log("[menu] hook " .. fn .. " " .. (ok and "ok" or tostring(err)))
  end
end

local function statusLine()
  local s, col = CM.state, C.dim
  if _G.CoopSteam and CoopSteam.mode and (s == "idle" or s == "error" or s == "hosting_start") then
    local line, kind = CoopSteam.statusLine()
    if line then return line, C[kind] or C.dim end
  end
  if s == "hosting_start" then return "Starting your game...", C.busy end
  if s == "connecting" then
    local t = math.floor(os.clock() - (CM.t0 or os.clock()))
    if t >= 6 then return ("Connecting to %s... no answer yet (%ds)"):format(CM.ip, t), C.busy end
    return ("Connecting to %s..."):format(CM.ip), C.busy
  end
  if s == "error" then return CM.msg or "Something went wrong.", C.bad end
  if CM.msg then return CM.msg, C.dim end
  return "Host a game, or type your friend's address and join.", C.dim
end

local function buildMainMenu(p)
  local mm = FindFirstOf("MainMenuWidget_C")
  if not valid(mm) then return end
  local play = nil
  pcall(function() play = mm.PlayButton end)
  if not valid(play) then
    for _, b in ipairs(FindAllOf("Button") or {}) do
      if b:GetFName():ToString() == "PlayButton" then play = b; break end
    end
  end
  CM.ui.mm = mm
  CM.ui.play = play

  local col = valid(play) and play:GetParent() or nil
  if valid(col) and not valid(CM.coopItem) then
    local tree = mm.WidgetTree
    local b = newW(tree, "Button")
    pcall(function() b:SetStyle(play.WidgetStyle) end)
    local tb = newW(tree, "TextBlock")
    local ref = play:GetChildAt(0)
    if valid(ref) then
      pcall(function() tb:SetFont(ref.Font) end)
      pcall(function() tb:SetColorAndOpacity(ref.ColorAndOpacity) end)
      pcall(function() tb:SetShadowOffset(ref.ShadowOffset); tb:SetShadowColorAndOpacity(ref.ShadowColorAndOpacity) end)
    else
      styleText(tb, "display", 40)
    end
    tb:SetText(FText("Co-op"))
    local s = b:AddChild(tb)
    local ps = play.Slot
    pcall(function() s:SetPadding(play.Slot and ref and ref.Slot.Padding or {Left = 16, Top = 0, Right = 16, Bottom = 0}) end)
    pcall(function() s:SetHorizontalAlignment(ref.Slot.HorizontalAlignment); s:SetVerticalAlignment(ref.Slot.VerticalAlignment) end)
    local cs = nil
    pcall(function() cs = col:AddChildToVerticalBox(b) end)
    if not cs then pcall(function() cs = col:AddChild(b) end) end
    pcall(function()
      cs:SetPadding(ps.Padding)
      cs:SetHorizontalAlignment(ps.HorizontalAlignment)
      cs:SetVerticalAlignment(ps.VerticalAlignment)
      cs:SetSize(ps.Size)
    end)
    CM.coopItem = b
    log("[menu] Co-op item injected into " .. col:GetFName():ToString())
  end

  local uw = WBL():Create(p, cls("UserWidget"), p)
  local tree = uw.WidgetTree
  local canvas = newW(tree, "CanvasPanel"); tree.RootWidget = canvas
  canvas:SetVisibility(4)

  local vb = newW(tree, "VerticalBox")
  local title = text(tree, "LARP-Together", "display", 40)
  vadd(vb, title, 0)

  local charB, charT = button(tree, "Character: Miku", 26, play)
  vadd(vb, charB, 10)
  local hostB = button(tree, "Host game", 32, play)
  vadd(vb, hostB, 12)
  local hostHint = text(tree, "Opens your house to friends on port " .. PORT_HINT .. ".", "body", 18, C.dim)
  vadd(vb, hostHint, 6)

  local steamRow = newW(tree, "HorizontalBox")
  local steamHostB = button(tree, "Host via Steam", 26, play)
  steamRow:AddChildToHorizontalBox(steamHostB)
  local steamJoinB = button(tree, "Join a Steam friend", 26, play)
  local sj = steamRow:AddChildToHorizontalBox(steamJoinB)
  pcall(function() sj:SetPadding({Left = 10, Top = 0, Right = 0, Bottom = 0}) end)
  vadd(vb, steamRow, 18)
  local steamHint = text(tree, "Steam friends, no ports or VPN. Both players need the mod.", "body", 18, C.dim)
  vadd(vb, steamHint, 6)

  local friendsBox = newW(tree, "VerticalBox")
  local friendB, friendT = {}, {}
  for i = 1, 6 do
    friendB[i], friendT[i] = button(tree, "", 24, play)
    vadd(friendsBox, friendB[i], i == 1 and 0 or 4)
  end
  vadd(vb, friendsBox, 8)
  friendsBox:SetVisibility(1)

  if not (_G.CoopSteam and CoopSteam.available()) then
    pcall(function() steamRow:SetVisibility(1); steamHint:SetVisibility(1) end)
  end

  local addrLabel = text(tree, "Friend's address", "body", 20, C.dim)
  vadd(vb, addrLabel, 28)
  local row = newW(tree, "HorizontalBox")
  local edit = newW(tree, "EditableTextBox")
  pcall(function()
    edit.WidgetStyle.TextStyle.Font.FontObject = CM.fontBody
    edit.WidgetStyle.TextStyle.Font.Size = 26
    edit.WidgetStyle.ForegroundColor = {SpecifiedColor = C.text, ColorUseRule = 0}
    edit.WidgetStyle.BackgroundColor = {SpecifiedColor = {R = 0, G = 0, B = 0, A = 0.72}, ColorUseRule = 0}
    edit.WidgetStyle.Padding = {Left = 14, Top = 10, Right = 14, Bottom = 10}
  end)
  edit:SetText(FText(CM.ip))
  pcall(function() edit:SetHintText(FText("192.168.1.20")) end)
  local es = row:AddChildToHorizontalBox(edit)
  pcall(function() es:SetSize({Value = 1, SizeRule = 1}); es:SetVerticalAlignment(0) end)
  local joinB, joinT = button(tree, "Join", 32, play)
  local js = row:AddChildToHorizontalBox(joinB)
  pcall(function() js:SetPadding({Left = 10, Top = 0, Right = 0, Bottom = 0}) end)
  local rowBox = newW(tree, "SizeBox"); rowBox:SetWidthOverride(520); rowBox:SetContent(row)
  vadd(vb, rowBox, 8)
  local note = text(tree, "As a guest you save to separate co-op slots. Your own saves stay as they are.", "body", 18, C.dim)
  pcall(function() note:SetAutoWrapText(true) end)
  local noteBox = newW(tree, "SizeBox"); noteBox:SetWidthOverride(520); noteBox:SetContent(note)
  vadd(vb, noteBox, 6)

  local status = text(tree, "", "body", 20, C.dim)
  pcall(function() status:SetAutoWrapText(true) end)
  local statusBox = newW(tree, "SizeBox"); statusBox:SetWidthOverride(520)
  statusBox:SetContent(status)
  vadd(vb, statusBox, 20)

  local panelTile = tile(tree, vb, {Left = 28, Top = 18, Right = 28, Bottom = 26}, {R = 0, G = 0, B = 0, A = 0.6})
  local slot = canvas:AddChildToCanvas(panelTile)
  slot:SetAutoSize(true)

  local x, y = 420, 447
  pcall(function()
    local o = col.Slot.LayoutData.Offsets
    x = o.Left + math.max(o.Right, 265) + 40
    y = o.Top
  end)
  slot:SetPosition({X = x, Y = y})
  uw:AddToViewport(40)
  uw:SetVisibility(1)

  CM.ui.menu = uw
  CM.ui.hostB, CM.ui.joinB, CM.ui.joinT = hostB, joinB, joinT
  CM.ui.steamHostB, CM.ui.steamJoinB = steamHostB, steamJoinB
  CM.ui.friendsBox, CM.ui.friendB, CM.ui.friendT = friendsBox, friendB, friendT
  CM.ui.addrParts = {}
  for _, w in ipairs({addrLabel, rowBox, noteBox}) do
    local v = 0; pcall(function() v = w:GetVisibility() end)
    CM.ui.addrParts[#CM.ui.addrParts + 1] = {w = w, vis = v}
  end
  CM.ui.charB, CM.ui.charT = charB, charT
  CM.ui.edit, CM.ui.status = edit, status
  if CM.state == "error" or CM.state == "connecting" then CM.menuOpen = true end
end

local function tickMainMenu(world)
  local ui = CM.ui
  local mmVisible = valid(ui.mm) and ui.mm:IsInViewport() and ui.mm:IsVisible()
  if clicked("coop", CM.coopItem) then CM.menuOpen = not CM.menuOpen end
  if valid(ui.menu) then

    ui.menu:SetVisibility((CM.menuOpen and mmVisible) and 4 or 1)
  end
  if not (CM.menuOpen and mmVisible) then return end

  if clicked("host", ui.hostB) and CM.state ~= "connecting" then startHost() end
  if _G.CoopChar then
    if clicked("char", ui.charB) then CoopChar.cycle() end
    setText(ui.charT, CoopChar.buttonText())
  end
  local CS = _G.CoopSteam
  if clicked("steamhost", ui.steamHostB) and CM.state ~= "connecting" and CS then
    local ok, err = CS.host()
    if ok then startHost() else CM.state = "error"; CM.msg = err end
  end
  if clicked("steamjoin", ui.steamJoinB) and CM.state ~= "connecting" and CS then
    local ok, err = CS.join()
    if not ok then CM.state = "error"; CM.msg = err end
  end

  if valid(ui.friendsBox) then
    local hosts = (CS and not CS.picked) and CS.hosts() or {}
    ui.friendsBox:SetVisibility(#hosts > 0 and 0 or 1)

    for _, e in ipairs(ui.addrParts or {}) do if valid(e.w) then e.w:SetVisibility(#hosts > 0 and 1 or e.vis) end end
    for i = 1, #ui.friendB do
      local h = hosts[i]
      if valid(ui.friendB[i]) then
        ui.friendB[i]:SetVisibility(h and 0 or 1)
        if h then
          setText(ui.friendT[i], "Join " .. h.name)
          if clicked("friend" .. i, ui.friendB[i]) then CS.pick(h.id) end
        end
      end
    end
  end
  if clicked("join", ui.joinB) then
    if CM.state == "connecting" then cancelJoin()
    else
      local addr = validAddress(ui.edit:GetText():ToString())
      if addr then startJoin(addr)
      else CM.state = "error"; CM.msg = "Type an address like 192.168.1.20 (or 127.0.0.1 on this PC)." end
    end
  end
  setText(ui.joinT, CM.state == "connecting" and "Cancel" or "Join")
  local s, col = statusLine()
  setText(ui.status, s, col)
end

local function buildInGame(p, world, solo)

  local ref = nil
  pcall(function() local mm = FindFirstOf("MainMenuWidget_C"); if valid(mm) then ref = mm.PlayButton end end)
  local uw = WBL():Create(p, cls("UserWidget"), p)
  local tree = uw.WidgetTree
  local canvas = newW(tree, "CanvasPanel"); tree.RootWidget = canvas
  canvas:SetVisibility(4)
  uw:SetVisibility(4)

  local chipT = text(tree, "", "body", 18, C.text)
  local chip = tile(tree, chipT, {Left = 14, Top = 6, Right = 14, Bottom = 6}, {R = 0, G = 0, B = 0, A = 0.5})
  local cs = canvas:AddChildToCanvas(chip)
  cs:SetAutoSize(true)
  cs:SetAnchors({Minimum = {X = 1, Y = 0}, Maximum = {X = 1, Y = 0}})
  cs:SetAlignment({X = 1, Y = 0})
  cs:SetPosition({X = -24, Y = 20})

  local vb = newW(tree, "VerticalBox")
  vadd(vb, text(tree, "LARP-Together", "display", 48), 0)
  local info = text(tree, "", "body", 22, C.text)
  vadd(vb, tile(tree, info, {Left = 16, Top = 10, Right = 16, Bottom = 10}), 12)
  local backB = button(tree, "Back to game", 32, ref)
  vadd(vb, backB, 16)

  local leaveB = button(tree, solo and "Host this game" or "Leave game", 32, ref)
  vadd(vb, leaveB, 8)

  local allowB, allowT = button(tree, "Friend may drive my car: OFF", 26, ref)
  vadd(vb, allowB, 8)
  local charB, charT = button(tree, "Character: Miku", 26, ref)
  vadd(vb, charB, 8)
  local panel = canvas:AddChildToCanvas(vb)
  panel:SetAutoSize(true)
  panel:SetAnchors({Minimum = {X = 0.5, Y = 0.5}, Maximum = {X = 0.5, Y = 0.5}})
  panel:SetAlignment({X = 0.5, Y = 0.5})
  panel:SetPosition({X = 0, Y = 0})
  vb:SetVisibility(1)

  if solo then chip:SetVisibility(1) end
  CM.solo = solo
  uw:AddToViewport(40)
  CM.ui.game = uw
  CM.ui.chipT, CM.ui.panel, CM.ui.info, CM.ui.backB, CM.ui.leaveB = chipT, vb, info, backB, leaveB
  CM.ui.allowB, CM.ui.allowT = allowB, allowT
  CM.ui.charGB, CM.ui.charGT = charB, charT
  CM.panelOpen = false
end

local function setPanel(open)
  local p = pc(); local ui = CM.ui
  CM.panelOpen = open
  if valid(ui.panel) then ui.panel:SetVisibility(open and 0 or 1) end
  if not valid(p) then return end
  pcall(function()
    p.bShowMouseCursor = open
    if open then WBL():SetInputMode_GameAndUIEx(p, ui.game, 0, false, false)
    else WBL():SetInputMode_GameOnly(p, false) end
  end)
end

local function tickInGame(world)
  local ui = CM.ui
  local p = pc()
  local n = playersCount(world)
  local role = (CM.state == "hosting") and "Hosting" or "Connected"
  if not CM.solo then setText(ui.chipT, ("Co-op  |  %s  |  %s  |  F6"):format(role, plural(n))) end
  if valid(p) then
    local ok, down = pcall(function() return p:WasInputKeyJustPressed({KeyName = FName("F6")}) end)
    if ok and down then setPanel(not CM.panelOpen) end
  end
  if CM.panelOpen then
    if CM.solo then
      setText(ui.info, ("Playing alone. Host this game and a friend can join on port %d."):format(PORT_HINT))
    elseif CM.state == "hosting" then

      local how = (_G.CoopSteam and CoopSteam.mode == "host") and "  Friends join through Steam."
        or "  Friends join by your LAN or VPN address."
      setText(ui.info, ("You're hosting. %s in your game.%s"):format(plural(n), how))
    else
      setText(ui.info, ("Connected to %s. %s in this game."):format(CM.ip, plural(n)))
    end
    if clicked("back", ui.backB) then setPanel(false) end
    if _G.CoopChar and valid(ui.charGB) then
      if clicked("charg", ui.charGB) then CoopChar.cycle() end
      setText(ui.charGT, CoopChar.buttonText())
    end
    if valid(ui.allowB) then
      local hosting = (CM.state == "hosting") and _G.CoopCars
      ui.allowB:SetVisibility(hosting and 0 or 1)
      if hosting then
        if clicked("allow", ui.allowB) then CoopCars.setAllowMain(not CoopCars.allowMain) end
        setText(ui.allowT, "Friend may drive my car: " .. (CoopCars.allowMain and "ON" or "OFF"))
      end
    end
    if CM.msg and valid(ui.info) and CM.state == "connected" then setText(ui.info, CM.msg) end
    if clicked("leave", ui.leaveB) then
      setPanel(false)
      if CM.solo then
        local map = GSo():GetCurrentLevelName(world, true):ToString()
        if map == "" or map == "MainMenuMap" then map = "Home" end
        CM.state = "hosting_start"; CM.msg = nil
        local gi = FindFirstOf("OstaGameInstance_C")
        if valid(gi) then pcall(function() gi:Save() end) end
        exec("open " .. map .. "?listen")
      else
        CM.state = "idle"; CM.msg = "You left the game."
        exec(KSLo():IsServer(p) and "open MainMenuMap" or "disconnect")
      end
    end
  end
end

local function onWorld(p, world)
  CM.ui = {}; CM.btn = {}
  local level = GSo():GetCurrentLevelName(world, true):ToString()
  local standalone = KSLo():IsStandalone(p)
  local server = KSLo():IsServer(p)
  log(("[menu] world %s standalone=%s server=%s state=%s"):format(level, tostring(standalone), tostring(server), CM.state))
  if level == "MainMenuMap" then
    if CM.state == "connecting" then
      CM.state = "error"; CM.msg = ("Couldn't join %s. Check the address and that your friend pressed Host game."):format(CM.ip)
    elseif CM.state == "hosting" or CM.state == "connected" then
      CM.state = "idle"; CM.msg = CM.msg or "The co-op game ended."
    end
    buildMainMenu(p)
    return
  end
  if not standalone then
    CM.state = server and "hosting" or "connected"; CM.msg = nil
    buildInGame(p, world, false)
  else

    if CM.state ~= "connecting" then CM.state = "idle" end
    buildInGame(p, world, true)
  end
end

CM.frames = CM.frames or 0
CM.dbgSeen = CM.dbgSeen or 0
local function debugChannel()
  CM.frames = CM.frames + 1
  if CM.frames % 1800 == 0 then log("[menu] alive, frame " .. CM.frames .. ", state " .. CM.state) end
  if CM.frames % 20 ~= 0 then return end
  if not os.getenv("COOP_TAG") then return end
  local f = io.open(MODDIR .. "menu_cmd.txt", "r"); if not f then return end
  local lines = {}
  for l in f:lines() do lines[#lines + 1] = l end
  f:close()
  for i = CM.dbgSeen + 1, #lines do
    local tag, code = lines[i]:match("^(%w+):(.*)$")
    if not tag then code = lines[i] end
    if (not tag or tag == (os.getenv("COOP_TAG") or "?")) and code:match("%S") then
      local fn, e = load(code, "menu_cmd", "t", _ENV)
      local ok, err = true, e
      if fn then ok, err = xpcall(fn, debug.traceback) else ok = false end
      log("[menu] dbg> " .. code:sub(1, 80) .. (ok and "" or ("  ERR " .. tostring(err))))
    end
  end
  CM.dbgSeen = #lines
end

local function tick()
  debugChannel()
  local p = pc(); if not valid(p) then return end
  local world = p:GetWorld(); if not valid(world) then return end
  local wn = (_G.worldKey and worldKey(world)) or world:GetFullName()
  if wn ~= CM.worldName then
    CM.worldName = wn
    CM.coopItem = valid(CM.coopItem) and CM.coopItem or nil
    local ok, err = xpcall(onWorld, debug.traceback, p, world)
    if not ok then log("[menu] onWorld: " .. tostring(err)) end
    return
  end
  if valid(CM.ui.menu) or valid(CM.coopItem) then tickMainMenu(world) end
  if valid(CM.ui.game) then tickInGame(world) end
end

CM.tick = tick
if not _G.coopMenuLoop then
  _G.coopMenuLoop = LoopInGameThreadAfterFrames(1, function()
    local ok, err = xpcall(CM.tick, debug.traceback)
    if not ok and CM.lastErr ~= err then CM.lastErr = err; log("[menu] tick: " .. tostring(err)) end
  end)
end
log("[menu] coop_menu loaded, ip " .. CM.ip)
