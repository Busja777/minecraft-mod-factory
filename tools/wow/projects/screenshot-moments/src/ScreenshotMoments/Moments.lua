local _, ns = ...
local L = ns.L

-- Watches three moments: a level up, an achievement and epic loot of the player; since 1.2 each one
-- can be switched off on its own, since 1.3 the interface can be left out of the picture. Each one plans
-- a screenshot a second later (the game's toast is then on screen), at most one in ns.GAP seconds and
-- never during a loading screen. No combat log. Anything the game hands out as a secret value is skipped.

ns.NOTE_WAIT = 5 -- seconds in which the game's answer to a screenshot belongs to ours

ns.state = { last = nil, pending = nil, loading = false }
ns.taken = nil -- { occasions, at } of the screenshot asked for, until the game answers
local patterns

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Screenshot Moments"] .. ":|r " .. msg)
end

-- A value read from the game; nil when the function is missing or fails.
local function read(fn, ...)
  if not fn then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if not ok then return nil end
  return a, b, c
end

local function now()
  local t = read(GetTime)
  if type(t) ~= "number" or ns.IsSecret(t) then return 0 end
  return t
end

local function later(seconds, fn)
  if C_Timer and C_Timer.After then
    C_Timer.After(seconds, fn)
  else
    fn()
  end
end

-- 1.3: the interface hidden for the screenshot --------------------------------------------------------
-- Screenshot() captures the frame being drawn, so UIParent is hidden right before the call, in the same
-- frame. It comes back on the game's answer (SCREENSHOT_SUCCEEDED / SCREENSHOT_FAILED), after ns.UI_BACK
-- seconds at the latest, and when combat starts. Hiding and showing UIParent is blocked in combat, so in
-- combat it is never hidden; one still hidden when combat starts comes back at the end of combat.

ns.uiHidden = false -- true while we hid UIParent and have not shown it again
local uiRound = 0   -- the safety timer only belongs to the hide that planned it

-- true / false, or nil when the game cannot tell (then the interface is never hidden).
local function inCombat()
  if not InCombatLockdown then return nil end
  local ok, v = pcall(InCombatLockdown)
  if not ok or ns.IsSecret(v) then return nil end
  return v and true or false
end

local function uiShown()
  if not UIParent or not UIParent.IsShown then return nil end
  local ok, v = pcall(UIParent.IsShown, UIParent)
  if not ok or ns.IsSecret(v) then return nil end
  return v and true or false
end

-- Shows the interface again if we hid it. During combat lockdown the call would be blocked, so it is
-- left to PLAYER_REGEN_ENABLED.
function ns.ShowUI()
  if not ns.uiHidden then return end
  if inCombat() == true then return end
  ns.uiHidden = false
  pcall(UIParent.Show, UIParent)
end

-- Hides the interface for the next screenshot when the player wants it. Never without the safety timer.
local function hideUI()
  if not (C_Timer and C_Timer.After) or not UIParent or not UIParent.Hide then return end
  if not ns.HideForShot(ns.db and ns.db.settings, inCombat(), uiShown()) then return end
  pcall(UIParent.Hide, UIParent)
  if uiShown() ~= false then return end
  ns.uiHidden = true
  uiRound = uiRound + 1
  local round = uiRound
  later(ns.UI_BACK, function()
    if round == uiRound then ns.ShowUI() end
  end)
end

-- Takes the screenshot of the waiting moments.
function ns.Shoot()
  local occasions = ns.Take(ns.state)
  if not occasions then return end
  if not Screenshot then
    ns.Print(ns.FailedText(occasions))
    return
  end
  ns.taken = { occasions = occasions, at = now() } -- before the call: the game may answer at once
  hideUI()
  local ok = pcall(Screenshot)
  if not ok then
    ns.taken = nil
    ns.ShowUI()
    ns.Print(ns.FailedText(occasions))
  end
end

-- One moment. → the answer of ns.Offer.
function ns.Moment(occasion)
  local answer = ns.Offer(ns.state, now(), occasion)
  if answer == "shoot" then later(ns.DELAY, ns.Shoot) end
  return answer
end

local function on(key)
  return ns.db ~= nil and ns.MomentOn(ns.db.settings, key)
end

-- The game's answer to a screenshot: a chat line only for ours, never for one taken by key.
local function answered(ok)
  local taken = ns.taken
  ns.taken = nil
  if not taken or now() - taken.at > ns.NOTE_WAIT then return end
  ns.Print(ok and ns.SavedText(taken.occasions) or ns.FailedText(taken.occasions))
end

-- Quality of an item link from the client's cache; nil while unknown or secret.
function ns.ItemQuality(link)
  local q = C_Item and C_Item.GetItemQualityByID and read(C_Item.GetItemQualityByID, link)
  if type(q) == "number" and not ns.IsSecret(q) then return q end
  local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local _, _, quality = read(info, link)
  if type(quality) == "number" and not ns.IsSecret(quality) then return quality end
  return nil
end

local function onLevel(level)
  ns.Moment(ns.LevelOccasion(level))
end

local function onAchievement(id, alreadyEarned)
  -- An achievement the account had already earned is no new moment.
  if alreadyEarned == true and not ns.IsSecret(alreadyEarned) then return end
  local name
  if id ~= nil and not ns.IsSecret(id) then
    local _, n = read(GetAchievementInfo, id)
    name = n
  end
  ns.Moment(ns.AchievementOccasion(name))
end

local function onLoot(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return end
  patterns = patterns or ns.LootPatterns()
  local link = ns.SelfLootLink(text, patterns)
  if not link or not ns.IsEpic(ns.ItemQuality(link)) then return end
  ns.Moment(ns.LootOccasion(link))
end

local function onLogin()
  ScreenshotMomentsDB = ScreenshotMomentsDB or {}
  local db = ScreenshotMomentsDB
  -- 1.0/1.1 saved { version = 1, settings = { on } }; 1.2 adds settings.moments (version 2), 1.3
  -- settings.noui (version 3); everything else is kept.
  db.settings = ns.Migrate(db.settings)
  db.version = 3
  ns.db = db
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame

frame:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    onLogin()
  elseif event == "LOADING_SCREEN_ENABLED" then
    ns.state.loading = true
  elseif event == "LOADING_SCREEN_DISABLED" or event == "PLAYER_ENTERING_WORLD" then
    -- PLAYER_ENTERING_WORLD also ends the block, in case the client ever skips LOADING_SCREEN_DISABLED
    ns.state.loading = false
  elseif event == "SCREENSHOT_SUCCEEDED" then
    ns.ShowUI()
    answered(true)
  elseif event == "SCREENSHOT_FAILED" then
    ns.ShowUI()
    answered(false)
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    -- combat starts: the lockdown follows this event, so the interface can still come back now;
    -- combat ends: the last chance for one that could not come back during combat
    ns.ShowUI()
  elseif event == "PLAYER_LEVEL_UP" then
    if on("level") then onLevel((...)) end
  elseif event == "ACHIEVEMENT_EARNED" then
    if on("achievement") then onAchievement(...) end
  elseif event == "CHAT_MSG_LOOT" then
    if on("loot") then onLoot((...)) end
  end
end)

for _, event in ipairs({
  "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED", "SCREENSHOT_SUCCEEDED", "SCREENSHOT_FAILED",
  "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP", "ACHIEVEMENT_EARNED", "CHAT_MSG_LOOT",
}) do
  pcall(frame.RegisterEvent, frame, event)
end
