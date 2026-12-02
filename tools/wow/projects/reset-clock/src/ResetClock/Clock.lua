local _, ns = ...
local L = ns.L

-- Reads the reset countdowns from the game and runs the timers. Each timer's end is kept as a
-- time() value in ResetClockDB.timers, so they keep running across /reload and logouts.

local TICK = 1 -- seconds between two checks of the timer and two refreshes of the window

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Reset Clock"] .. ":|r " .. msg)
end

function ns.Now()
  return time()
end

function ns.DailySeconds()
  return ns.ResetSeconds(C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset)
end

function ns.WeeklySeconds()
  return ns.ResetSeconds(C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset)
end

-- 1.2: the running timers, the one that runs out first comes first.
function ns.Timers()
  return ns.db and ns.db.timers or {}
end

-- The timer that runs out first (the only timer of 1.0/1.1).
function ns.Timer()
  return ns.Timers()[1]
end

-- Returns the new timer and how many run now, or nil when MAX_TIMERS already run.
function ns.StartTimer(seconds, label)
  local timer = ns.NewTimer(seconds, label, ns.Now())
  if not ns.AddTimer(ns.db.timers, timer) then return nil end
  if ns.Refresh then ns.Refresh() end
  return timer, #ns.db.timers
end

-- Stops the timers "/resetclock cancel <what>" names. Returns the stopped timers, or nil and why.
function ns.CancelTimers(what)
  local places, why = ns.PickTimers(ns.db.timers, what)
  if not places then return nil, why end
  local gone = ns.RemoveTimers(ns.db.timers, places)
  if ns.Refresh then ns.Refresh() end
  return gone
end

-- The timer ran out: a line in chat, the raid warning text in the middle of the screen and a sound.
-- sound: false for the second and later timer of the same second, so they sound once together.
local function alert(text, sound)
  ns.Print(text)
  if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo.RAID_WARNING then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo.RAID_WARNING)
  end
  if sound and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
    pcall(PlaySound, SOUNDKIT.RAID_WARNING, "Master")
  end
end

-- offline: the timers ran out before this login; they are reported in chat only, without sound.
-- Returns how many timers ran out.
function ns.CheckTimers(offline)
  if not ns.db then return 0 end
  local done = ns.TakeExpired(ns.db.timers, ns.Now())
  for i, timer in ipairs(done) do
    if offline then ns.Print(ns.DoneText(timer, true)) else alert(ns.DoneText(timer), i == 1) end
  end
  return #done
end

-- 1.3: weekday reminders ------------------------------------------------------------------------------

-- The computer's clock as weekday, minute and day: the same clock as time() and the timers.
-- nil when the game's date() is missing or fails.
function ns.LocalMoment()
  if type(date) ~= "function" then return nil end
  local ok, t = pcall(date, "*t", ns.Now())
  if not ok then return nil end
  return ns.Moment(t)
end

function ns.Reminders()
  return ns.db and ns.db.reminders or {}
end

function ns.ReminderSound()
  return not (ns.db and ns.db.settings.reminderSound == false)
end

-- Returns the new reminder, or nil and why ("day", "time" or "full").
function ns.AddReminderFromText(text)
  local parsed, why = ns.ParseReminderArgs(text)
  if not parsed then return nil, why end
  local r = ns.NewReminder(parsed, ns.LocalMoment())
  if not ns.AddReminder(ns.db.reminders, r) then return nil, "full" end
  return r
end

function ns.RemoveReminders(what)
  local places, why = ns.PickReminders(ns.db.reminders, what)
  if not places then return nil, why end
  return ns.RemoveTimers(ns.db.reminders, places) -- removes any list's places the same way
end

-- atLogin: the reminders of today are told once at login, in chat only, without sound; a reminder
-- whose time has already passed says "earlier today". Returns how many reminders fired.
function ns.CheckReminders(atLogin)
  if not ns.db then return 0 end
  local moment = ns.LocalMoment()
  local fired = ns.TakeDue(ns.db.reminders, moment)
  for _, r in ipairs(fired) do
    ns.Print(ns.ReminderText(r, atLogin and r.at ~= nil and moment.minute > r.at))
  end
  if #fired > 0 and not atLogin and ns.ReminderSound() and PlaySound and SOUNDKIT then
    local sound = SOUNDKIT.ALARM_CLOCK_WARNING_3 or SOUNDKIT.RAID_WARNING
    if sound then pcall(PlaySound, sound, "Master") end
  end
  return #fired
end

local function onLogin()
  ResetClockDB = ns.MigrateDB(ResetClockDB, ns.Now())
  ns.db = ResetClockDB
  ns.CheckTimers(true)
  ns.CheckReminders(true)
  if ns.WindowAtLogin then ns.WindowAtLogin() end
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame

frame:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then onLogin() end
end)
frame:RegisterEvent("PLAYER_LOGIN")

local elapsed = 0
frame:SetScript("OnUpdate", function(_, dt)
  elapsed = elapsed + dt
  if elapsed < TICK then return end
  elapsed = 0
  if not ns.db then return end
  ns.CheckTimers(false)
  ns.CheckReminders(false)
  if ns.Refresh then ns.Refresh() end
end)
