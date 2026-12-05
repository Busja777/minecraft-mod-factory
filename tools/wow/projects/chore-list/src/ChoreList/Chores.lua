local _, ns = ...
local L = ns.L

-- The character's lists in ChoreListCharDB (1.2: the templates account-wide in ChoreListDB) and the reset check: at login (a reset that passed
-- while offline) and every few seconds while playing.
-- 1.3: the reminder. Once per login (not after a /reload or a loading screen), REMIND_DELAY seconds
-- after entering the world, so the reset check of PLAYER_LOGIN has already run and the count is right;
-- and once per reset WARN_BEFORE seconds before it, checked with the reset check.

local TICK = 10 -- seconds between two reset checks

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Chore List"] .. ":|r " .. msg)
end

-- Server time, the same clock the reset times are stored in. nil when it cannot be read.
function ns.Now()
  local now = GetServerTime and GetServerTime()
  if type(now) ~= "number" or ns.IsSecret(now) then return nil end
  return now
end

function ns.SecondsLeft(kind)
  local api = C_DateAndTime
  if not api then return nil end
  if kind == "daily" then return ns.ResetSeconds(api.GetSecondsUntilDailyReset) end
  return ns.ResetSeconds(api.GetSecondsUntilWeeklyReset)
end

function ns.List(kind)
  return ns.db and ns.db[kind]
end

-- offline: the check at login; the chat line then says the reset came while the player was away.
function ns.CheckResets(offline)
  if not ns.db then return end
  local now = ns.Now()
  if not now then return end
  local changed = false
  for _, kind in ipairs(ns.KINDS) do
    if ns.CheckReset(ns.db, kind, now, ns.SecondsLeft(kind)) then
      local n = ns.Uncheck(ns.db[kind])
      if n > 0 then
        changed = true
        if kind == "daily" then
          ns.Print(offline and L["The daily reset came while you were away: your daily chores are open again."] or L["Daily reset: your daily chores are open again."])
        else
          ns.Print(offline and L["The weekly reset came while you were away: your weekly chores are open again."] or L["Weekly reset: your weekly chores are open again."])
        end
      end
    end
  end
  if changed and ns.Refresh then ns.Refresh() end
end

-- "Name-Realm" of the character, written into a template it saves; nil when it cannot be read.
function ns.CharacterName()
  local name = UnitName and UnitName("player")
  local realm = GetRealmName and GetRealmName()
  if type(name) ~= "string" or ns.IsSecret(name) or name == "" then return nil end
  if type(realm) ~= "string" or ns.IsSecret(realm) or realm == "" then return name end
  return name .. "-" .. realm
end

local function onLogin()
  ChoreListCharDB = ns.Normalize(ChoreListCharDB)
  ns.db = ChoreListCharDB
  ChoreListDB = ns.NormalizeAccount(ChoreListDB) -- 1.2; absent before, so it starts empty
  ns.store = ChoreListDB
  ns.CheckResets(true)
end

-- 1.3: the warnings before a reset, for each list with open tasks.
function ns.CheckWarnings()
  if not ns.db or not ns.db.remind then return end
  local now = ns.Now()
  if not now then return end
  for _, kind in ipairs(ns.KINDS) do
    local left, open = ns.SecondsLeft(kind), ns.OpenCount(ns.db[kind])
    if ns.ShouldWarn(ns.db, kind, now, left, open) then ns.Print(ns.WarnText(kind, left, open)) end
  end
end

local remindPending = false -- between entering the world and the login reminder: no warnings yet

-- 1.3: the line after login. A reset that is near counts as warned: the line names those tasks already.
function ns.Remind()
  remindPending = false
  if not ns.db or not ns.db.remind then return end
  local text = ns.LoginText(ns.db)
  if not text then return end
  local now = ns.Now()
  if now then
    for _, kind in ipairs(ns.KINDS) do
      ns.ShouldWarn(ns.db, kind, now, ns.SecondsLeft(kind), ns.OpenCount(ns.db[kind]))
    end
  end
  ns.Print(text)
end

-- isInitialLogin is true only when logging in, isReloadingUi only after /reload; both false after a
-- loading screen. When the game gives neither as true/false, the first entering counts as a login.
local entered = false
local function onEnteringWorld(isInitialLogin, isReloadingUi)
  if entered then return end
  entered = true
  local login = isInitialLogin == true or (type(isInitialLogin) ~= "boolean" and type(isReloadingUi) ~= "boolean")
  if not login then return end
  if C_Timer and C_Timer.After then
    remindPending = true
    C_Timer.After(ns.REMIND_DELAY, ns.Remind)
  else
    ns.Remind()
  end
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame

frame:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    onLogin()
  elseif event == "PLAYER_ENTERING_WORLD" then
    onEnteringWorld(...)
  end
end)
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")

local elapsed = 0
frame:SetScript("OnUpdate", function(_, dt)
  elapsed = elapsed + dt
  if elapsed < TICK then return end
  elapsed = 0
  if not ns.db then return end
  ns.CheckResets(false)
  if not remindPending then ns.CheckWarnings() end
  if ns.Refresh then ns.Refresh() end -- the "resets in" line of the window
end)
