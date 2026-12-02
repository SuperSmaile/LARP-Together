-- 호스트 일시정지 끔 + 같이 자기 (투표)
local N = _G.CoopNet or dofile(MODDIR .. "coop_net.lua")
local SL = _G.CoopSleep or {}
_G.CoopSleep = SL
SL.confirmClass = "/Game/Menus/PauseMenu/ConfirmSleep.ConfirmSleep_C"
SL.yesFn = "BndEvt__ConfirmQuitToMenu_YesButton_K2Node_ComponentBoundEvent_2_OnButtonClickedEvent__DelegateSignature"

local function others()
  local t = {}
  for _, p in ipairs(Controllers()) do
    if p:IsValid() and not p:IsLocalController() and p.Pawn and p.Pawn:IsValid() then
      local live = true; pcall(function() local nc = p.NetConnection; live = nc ~= nil and nc:IsValid() end)
      if live then t[#t + 1] = p end
    end
  end
  return t
end

function SL.inCoop()
  local p = pc(); if not p then return false end
  local ok, standalone = pcall(function() return KSL():IsStandalone(p) end)
  if not ok or standalone then return false end
  if N.isHost() then return #others() > 0 end
  return true
end
local function myName()
  local nm = N.isHost() and "Host" or "Guest"
  pcall(function() nm = pc().PlayerState:GetPlayerName():ToString() end)
  return nm
end

function SL.say(text)
  log("sleep: " .. text)
  pcall(function()
    local p = pc()
    local cls = StaticFindObject("/Game/UI/PopUpWidget.PopUpWidget_C")
    if not (cls and cls:IsValid()) then cls = LoadAsset("/Game/UI/PopUpWidget") and StaticFindObject("/Game/UI/PopUpWidget.PopUpWidget_C") end
    local WBL = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local w = WBL:Create(p, cls, p)
    w:AddToViewport(50)
    w:UpdateText(FText(text))
  end)
end

if not SL.pauseHooked then
  SL.pauseHooked = pcall(RegisterHook, "/Script/Engine.GameplayStatics:SetGamePaused", function(ctx, bPaused)
    local ok, v = pcall(function() return bPaused:get() end)
    if ok and v and N.isHost() and SL.inCoop() then
      pcall(function() bPaused:set(false) end)
      if not SL.pauseNoted then SL.pauseNoted = true; log("sleep: pause blocked in co-op (guests would freeze)") end
    end
  end)
  log("sleep: pause hook " .. tostring(SL.pauseHooked))
end

-- 게임 원래 수면 창 그대로 씀
function SL.doSleep()
  SL.allowUntil = os.clock() + 3
  local ok, err = pcall(function()
    local p = pc()
    local cls = StaticFindObject(SL.confirmClass)
    if not (cls and cls:IsValid()) then LoadAsset("/Game/Menus/PauseMenu/ConfirmSleep"); cls = StaticFindObject(SL.confirmClass) end
    local WBL = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local w = WBL:Create(p, cls, p)
    w:AddToViewport(0)
    w[SL.yesFn](w)
  end)
  log("sleep: sleeping now ok=" .. tostring(ok) .. " " .. tostring(err or ""))
end

local function closeConfirm()
  for _, w in ipairs(FindAllOf("ConfirmSleep_C") or {}) do
    if w:IsValid() then pcall(function() if w:IsInViewport() then w:RemoveFromParent() end end) end
  end
  if _G.CoopStream then CoopStream.cleanupScreen() end
end

function SL.onConfirmOpened()
  if SL.allowUntil and os.clock() < SL.allowUntil then return end
  if not SL.inCoop() then return end
  ExecuteInGameThreadWithDelay(50, function()
    closeConfirm()
    if SL.vote then SL.say("Already waiting for the other player... / Уже ждём второго игрока"); return end
    local who = myName()
    SL.vote = {who = who, t = os.clock(), mine = true, yes = {}}
    if N.isHost() then
      for _, p in ipairs(others()) do N.sendTo(p, "sleepask|" .. who) end
    else
      N.send("sleepask|" .. who)
    end
    SL.say("Asked the other player to sleep... / Спросили второго игрока, ложимся ли спать")
  end)
end

N.on("sleepask", function(m, from)
  local who = m[4] or "?"
  if N.isHost() and from and not from:IsLocalController() then

    SL.vote = {who = who, t = os.clock(), from = from:GetFullName(), yes = {[from:GetFullName()] = true}, askMe = true}
    for _, p in ipairs(others()) do if p ~= from then N.sendTo(p, "sleepask|" .. who) end end
  else
    SL.vote = SL.vote or {who = who, t = os.clock(), yes = {}}
    SL.vote.askMe = true
  end
  SL.say(who .. " wants to sleep: Y - yes, N - no / хочет спать: Y - да, N - нет")
end)
N.on("sleepyes", function(m, from)
  if not N.isHost() then return end
  if SL.vote and from then SL.vote.yes[from:GetFullName()] = true; SL.say((m[4] or "?") .. " agreed to sleep / согласен спать") end
end)
N.on("sleepno", function(m, from)
  local who = m[4] or "?"
  if N.isHost() and from and not from:IsLocalController() then
    for _, p in ipairs(others()) do if p ~= from then N.sendTo(p, "sleepno|" .. who) end end
  end
  SL.vote = nil
  SL.say(who .. " doesn't want to sleep / не хочет спать")
end)
N.on("sleepgo", function() SL.vote = nil; SL.doSleep() end)

function SL.step()
  local p = pc(); if not p then return end

  local open = false
  for _, w in ipairs(FindAllOf("ConfirmSleep_C") or {}) do
    local ok, v = pcall(function() return w:IsValid() and w:IsInViewport() end)
    if ok and v then open = true end
  end
  if open and not SL.wasOpen then SL.onConfirmOpened() end
  SL.wasOpen = open
  local v = SL.vote
  if not v then return end
  if os.clock() - v.t > 60 then SL.vote = nil; SL.say("Nobody answered - no sleep / Никто не ответил - не спим"); return end

  if v.askMe and not v.answered then
    local y, n = false, false
    pcall(function() y = p:IsInputKeyDown({KeyName = FName("Y")}); n = p:IsInputKeyDown({KeyName = FName("N")}) end)
    if y then
      v.answered = true
      if N.isHost() then v.yes[p:GetFullName()] = true else N.send("sleepyes|" .. myName()) end
      SL.say("You agreed, waiting... / Вы согласны, ждём")
    elseif n then
      v.answered = true
      if N.isHost() then for _, o in ipairs(others()) do N.sendTo(o, "sleepno|" .. myName()) end else N.send("sleepno|" .. myName()) end
      SL.vote = nil
      return
    end
  end

  if N.isHost() then
    local all = true
    if not v.mine and not v.yes[p:GetFullName()] then all = false end
    for _, o in ipairs(others()) do if not v.yes[o:GetFullName()] then all = false end end
    if all then
      SL.vote = nil
      for _, o in ipairs(others()) do N.sendTo(o, "sleepgo") end
      SL.doSleep()
    end
  end
end

if not SL.loop then
  SL.loop = LoopInGameThreadWithDelay(100, function()
    local ok, err = xpcall(SL.step, debug.traceback)
    if not ok and not SL.errShown then SL.errShown = true; log("coop_sleep error: " .. tostring(err)) end
  end)
end
log("coop_sleep on")
return SL
