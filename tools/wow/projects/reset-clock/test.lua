-- Tests for Reset Clock, run by tools/wow/client/run.lua.

-- The stand-in client has no reset clock, no sounds and no raid warnings; these model them.
local STAND_IN = { "C_DateAndTime", "PlaySound", "SOUNDKIT", "RaidNotice_AddMessage", "RaidWarningFrame", "ChatTypeInfo" }
local game

local function client(g)
  game = { daily = 3 * 3600 + 12 * 60, weekly = 2 * 86400 + 5 * 3600, sounds = {}, warnings = {} }
  for k, v in pairs(g or {}) do game[k] = v end
  C_DateAndTime = {
    GetSecondsUntilDailyReset = function() return game.daily end,
    GetSecondsUntilWeeklyReset = function() return game.weekly end,
  }
  SOUNDKIT = { RAID_WARNING = 8959 }
  PlaySound = function(id, channel) table.insert(game.sounds, { id, channel }) end
  RaidWarningFrame = {}
  ChatTypeInfo = { RAID_WARNING = { r = 1, g = 0.3, b = 0 } }
  RaidNotice_AddMessage = function(frame, text) table.insert(game.warnings, text) end
end

local function boot(wow, g)
  client(g)
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "ResetClock")
  wow.fire("PLAYER_LOGIN")
  return ns
end

-- Lets seconds pass, the way the game calls OnUpdate every frame.
local function pass(wow, ns, seconds)
  for _ = 1, seconds do
    wow.now = wow.now + 1
    wow.clock = wow.clock + 1
    ns.eventFrame.scripts.OnUpdate(ns.eventFrame, 1)
  end
end

local function last(wow) return wow.chat[#wow.chat] end
local function has(text, pattern) return text ~= nil and text:find(pattern, 1, true) ~= nil end

test("addon defines only its own globals", function(wow, installed, before)
  local ns = boot(wow)
  wow.slash("/resetclock")
  wow.slash("/resetclock timer 10m tea")
  wow.slash("/resetclock timer")
  wow.slash("/resetclock window")
  pass(wow, ns, 601)
  wow.slash("/resetclock cancel")
  wow.slash("/resetclock help")
  local allowed = { ResetClockDB = true, ResetClockFrame = true, SLASH_RESETCLOCK1 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("/rc stays free for the game's own ready check, only /resetclock is registered", function(wow)
  boot(wow)
  eq(SLASH_RESETCLOCK1, "/resetclock")
  eq(SLASH_RESETCLOCK2, nil, "no second alias")
  for key in pairs(SlashCmdList) do
    for i = 1, 9 do
      local alias = _G["SLASH_" .. key .. i]
      if not alias then break end
      if alias:lower() == "/rc" then error("/rc is registered by " .. key) end
    end
  end
  eq(pcall(wow.slash, "/rc"), false, "/rc does not reach the addon")
end)

test("durations read short: days and hours, hours and minutes, minutes and seconds", function(wow)
  local ns = boot(wow)
  eq(ns.FormatDuration(0), "0s")
  eq(ns.FormatDuration(45), "45s")
  eq(ns.FormatDuration(59.9), "59s", "fractions are cut off")
  eq(ns.FormatDuration(60), "1m 0s")
  eq(ns.FormatDuration(570), "9m 30s")
  eq(ns.FormatDuration(3600), "1h 0m")
  eq(ns.FormatDuration(3 * 3600 + 12 * 60 + 59), "3h 12m")
  eq(ns.FormatDuration(86400), "1d 0h")
  eq(ns.FormatDuration(2 * 86400 + 5 * 3600 + 3599), "2d 5h")
  eq(ns.FormatDuration(-5), "0s")
  eq(ns.FormatDuration(nil), "0s")
end)

test("timer lengths: units, combinations, plain minutes", function(wow)
  local ns = boot(wow)
  eq(ns.ParseDuration("10m"), 600)
  eq(ns.ParseDuration("1h30m"), 5400)
  eq(ns.ParseDuration("1h 30m"), 5400)
  eq(ns.ParseDuration("90s"), 90)
  eq(ns.ParseDuration("2H"), 7200)
  eq(ns.ParseDuration("1m30s"), 90)
  eq(ns.ParseDuration("30s1m"), 90, "order does not matter")
  eq(ns.ParseDuration("15"), 900, "a plain number is minutes")
  eq(ns.ParseDuration("24h"), 86400, "the longest timer")
end)

test("timer lengths: what is refused and why", function(wow)
  local ns = boot(wow)
  local function why(text) return select(2, ns.ParseDuration(text)) end
  eq(why(""), "invalid")
  eq(why("abc"), "invalid")
  eq(why("10x"), "invalid")
  eq(why("1.5h"), "invalid")
  eq(why("-5m"), "invalid")
  eq(why("1h30"), "invalid", "a bare number after a unit is unclear")
  eq(why("5m5m"), "invalid", "a unit twice")
  eq(why("0"), "short")
  eq(why("0s"), "short")
  eq(why("24h1s"), "long")
  eq(why("1441"), "long", "more than 24 hours in minutes")
end)

test("timer arguments: the duration first, the rest is the label", function(wow)
  local ns = boot(wow)
  local s, label = ns.ParseTimerArgs("10m tea")
  eq(s, 600) eq(label, "tea")
  s, label = ns.ParseTimerArgs("1h 30m Raid starts")
  eq(s, 5400) eq(label, "Raid starts")
  s, label = ns.ParseTimerArgs("5 2 eggs")
  eq(s, 300, "a plain number stands alone") eq(label, "2 eggs")
  s, label = ns.ParseTimerArgs("90s")
  eq(s, 90) eq(label, nil)
  s, label = ns.ParseTimerArgs("tea 10m")
  eq(s, nil) eq(label, "invalid")
  s, label = ns.ParseTimerArgs("48h")
  eq(s, nil) eq(label, "long")
end)

test("labels: no escape codes, no line breaks, cut at 40 characters on a whole letter", function(wow)
  local ns = boot(wow)
  eq(ns.CleanLabel("|cffff0000red|r tea"), "cffff0000redr tea")
  eq(ns.CleanLabel("  a\nb  "), "a b")
  eq(ns.CleanLabel("   "), nil)
  eq(ns.CleanLabel(string.rep("x", 50)), string.rep("x", 40))
  local long = string.rep("x", 39) .. "ää" -- the first ä takes bytes 40 and 41
  eq(ns.CleanLabel(long), string.rep("x", 39))
end)

test("/resetclock prints both countdowns", function(wow)
  boot(wow)
  wow.slash("/resetclock")
  eq(#wow.chat, 2)
  eq(wow.chat[1], "|cffffd100Reset Clock:|r Daily reset in 3h 12m.")
  eq(wow.chat[2], "|cffffd100Reset Clock:|r Weekly reset in 2d 5h.")
  wow.slash("/resetclock")
  eq(#wow.chat, 4)
end)

test("without the reset functions or with secret values the countdowns say so", function(wow)
  local ns = boot(wow, { daily = { secret = true } })
  C_DateAndTime.GetSecondsUntilWeeklyReset = nil
  eq(ns.DailySeconds(), nil)
  eq(ns.WeeklySeconds(), nil)
  wow.slash("/resetclock")
  eq(wow.chat[1], "|cffffd100Reset Clock:|r Daily reset: not available.")
  eq(wow.chat[2], "|cffffd100Reset Clock:|r Weekly reset: not available.")
  C_DateAndTime = nil
  eq(ns.DailySeconds(), nil)
  C_DateAndTime = { GetSecondsUntilDailyReset = function() error("broken") end }
  eq(ns.DailySeconds(), nil, "a failing call")
  C_DateAndTime.GetSecondsUntilDailyReset = function() return "soon" end
  eq(ns.DailySeconds(), nil, "not a number")
  C_DateAndTime.GetSecondsUntilDailyReset = function() return -1 end
  eq(ns.DailySeconds(), nil, "below zero")
end)

test("a timer starts, shows the time left and is saved with its end time", function(wow)
  local ns = boot(wow)
  local start = wow.now
  wow.slash("/resetclock timer 10m Tea")
  eq(last(wow), "|cffffd100Reset Clock:|r Timer \"Tea\" started: 10m 0s.")
  eq(ResetClockDB.timers[1].endsAt, start + 600)
  eq(ResetClockDB.timers[1].seconds, 600)
  eq(ResetClockDB.timers[1].label, "Tea", "the label keeps its capital letter")
  pass(wow, ns, 150)
  wow.slash("/resetclock timer")
  eq(last(wow), "|cffffd100Reset Clock:|r Timer \"Tea\": 7m 30s left of 10m 0s.")
  wow.slash("/resetclock")
  eq(#wow.chat, 5, "the countdowns list the running timer too")
  eq(last(wow), "|cffffd100Reset Clock:|r Timer \"Tea\": 7m 30s left of 10m 0s.")
end)

test("when the timer runs out: chat, raid warning and sound, once", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock timer 90s")
  pass(wow, ns, 89)
  eq(#game.sounds, 0)
  eq(#ResetClockDB.timers, 1)
  pass(wow, ns, 1)
  eq(last(wow), "|cffffd100Reset Clock:|r Timer is up!")
  eq(game.warnings[1], "Timer is up!")
  eq(game.sounds[1][1], 8959)
  eq(game.sounds[1][2], "Master")
  eq(#ResetClockDB.timers, 0)
  local count = #wow.chat
  pass(wow, ns, 10)
  eq(#wow.chat, count, "no second announcement")
  eq(#game.sounds, 1)
end)

test("the alert still works without sound and raid warning functions", function(wow)
  local ns = boot(wow)
  PlaySound, SOUNDKIT, RaidNotice_AddMessage = nil, nil, nil
  wow.slash("/resetclock timer 5s pot")
  pass(wow, ns, 5)
  eq(last(wow), "|cffffd100Reset Clock:|r Timer \"pot\" is up!")
end)

test("a running timer survives /reload", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock timer 1h Mount")
  local saved = ResetClockDB
  pass(wow, ns, 600)
  -- /reload: the addon loads again and the game hands back the saved variables.
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  ResetClockDB = saved
  wow.fire("PLAYER_LOGIN")
  eq(ns.Timer().label, "Mount")
  wow.slash("/resetclock timer")
  eq(last(wow), "|cffffd100Reset Clock:|r Timer \"Mount\": 50m 0s left of 1h 0m.")
end)

test("a timer that ran out while logged out is reported at login, without sound", function(wow)
  ResetClockDB = { version = 1, settings = {}, timer = { endsAt = wow.now - 30, seconds = 600, label = "Bread" } }
  boot(wow)
  eq(wow.chat[1], "|cffffd100Reset Clock:|r Timer \"Bread\" ran out while you were away.")
  eq(#game.sounds, 0)
  eq(#ResetClockDB.timers, 0)
end)

test("a broken saved timer is dropped", function(wow)
  ResetClockDB = { settings = {}, timer = { endsAt = "later" } }
  local ns = boot(wow)
  eq(#ResetClockDB.timers, 0)
  eq(#wow.chat, 0)
  pass(wow, ns, 2)
end)

test("1.2: a second timer runs beside the first, cancel stops the only one", function(wow)
  boot(wow)
  wow.slash("/resetclock timer 10m")
  wow.slash("/resetclock timer 5m eggs")
  eq(last(wow), "|cffffd100Reset Clock:|r Timer \"eggs\" started: 5m 0s. 2 timers are running now.")
  eq(#ResetClockDB.timers, 2)
  eq(ResetClockDB.timers[1].seconds, 300, "the one that runs out first comes first")
  wow.slash("/resetclock cancel 1")
  eq(last(wow), "|cffffd100Reset Clock:|r Timer \"eggs\" stopped.")
  wow.slash("/resetclock cancel")
  eq(last(wow), "|cffffd100Reset Clock:|r Timer stopped.", "a single timer needs no number")
  eq(#ResetClockDB.timers, 0)
  wow.slash("/resetclock cancel")
  eq(last(wow), "|cffffd100Reset Clock:|r No timer is running.")
  wow.slash("/resetclock timer")
  eq(last(wow), "|cffffd100Reset Clock:|r No timer running. /resetclock timer 10m starts one.")
  wow.slash("/resetclock timer 2m")
  wow.slash("/resetclock CANCEL")
  eq(last(wow), "|cffffd100Reset Clock:|r Timer stopped.")
end)

test("wrong timer input explains itself and starts nothing", function(wow)
  boot(wow)
  wow.slash("/resetclock timer soon")
  eq(has(last(wow), "Give the time like 10m, 1h30m, 90s or 15 (minutes)"), true)
  wow.slash("/resetclock timer 25h")
  eq(last(wow), "|cffffd100Reset Clock:|r A timer can run at most 24 hours.")
  wow.slash("/resetclock timer 0")
  eq(last(wow), "|cffffd100Reset Clock:|r A timer needs at least one second.")
  eq(#ResetClockDB.timers, 0)
end)

test("the window shows both countdowns and the timer and updates each second", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock window")
  local f = ResetClockFrame
  eq(f:IsShown(), true)
  eq(UISpecialFrames[1], "ResetClockFrame")
  eq(f.lines[1].left:GetText(), "Daily reset")
  eq(f.lines[1].right:GetText(), "3h 12m")
  eq(f.lines[2].right:GetText(), "2d 5h")
  eq(f.lines[3].left:GetText(), "Timer")
  eq(f.lines[3].right:GetText(), "|cff9d9d9d-|r")
  wow.slash("/resetclock timer 2m Tea")
  eq(f.lines[3].left:GetText(), "Tea")
  eq(f.lines[3].right:GetText(), "2m 0s")
  game.daily = game.daily - 60
  pass(wow, ns, 1)
  eq(f.lines[3].right:GetText(), "1m 59s")
  eq(f.lines[1].right:GetText(), "3h 11m")
  pass(wow, ns, 119)
  eq(f.lines[3].left:GetText(), "Timer")
  eq(f.lines[3].right:GetText(), "|cff9d9d9d-|r")
end)

test("the window remembers its place and whether it was open", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock window")
  local f = ResetClockFrame
  f:SetPoint("TOPLEFT", 100, -50)
  f.scripts.OnDragStop(f)
  eq(ResetClockDB.settings.point[1], "TOPLEFT")
  eq(ResetClockDB.settings.point[3], 100)
  eq(ResetClockDB.settings.shown, true)
  local saved = ResetClockDB
  -- /reload with the window open: it comes back at the same place.
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  ResetClockDB = saved
  wow.fire("PLAYER_LOGIN")
  eq(ResetClockFrame:IsShown(), true)
  eq(ResetClockFrame.point[1], "TOPLEFT")
  eq(ResetClockFrame.point[4], 100)
  -- The close button: it stays closed next time.
  ResetClockFrame:Hide()
  ResetClockFrame.scripts.OnHide(ResetClockFrame)
  eq(ResetClockDB.settings.shown, false)
  wow.slash("/resetclock window")
  eq(ResetClockFrame:IsShown(), true)
  wow.slash("/resetclock window")
  eq(ResetClockFrame:IsShown(), false)
  eq(ResetClockDB.settings.shown, false)
end)

test("hiding the whole interface does not count as closing the window", function(wow)
  boot(wow)
  wow.slash("/resetclock window")
  local f = ResetClockFrame
  f.scripts.OnHide(f) -- Alt+Z: OnHide runs, but the window itself is still shown
  eq(ResetClockDB.settings.shown, true)
end)

test("slash commands before login do nothing, unknown words show the help", function(wow)
  client()
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/resetclock timer 5m")
  eq(#wow.chat, 0)
  wow.fire("PLAYER_LOGIN")
  wow.slash("/resetclock what")
  eq(has(last(wow), "/resetclock timer 10m tea starts a timer with a label"), true)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

local P = "|cffffd100Reset Clock:|r "

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

local function german(wow)
  wow.locale = "deDE"
  return boot(wow)
end

test("German client: the countdowns and the help in German", function(wow)
  german(wow)
  wow.slash("/resetclock")
  eq(wow.chat[1], P .. "Tägliche Zurücksetzung in 3h 12m.")
  eq(wow.chat[2], P .. "Wöchentliche Zurücksetzung in 2d 5h.")
  C_DateAndTime = nil
  wow.slash("/resetclock")
  eq(wow.chat[3], P .. "Tägliche Zurücksetzung: nicht verfügbar.")
  eq(wow.chat[4], P .. "Wöchentliche Zurücksetzung: nicht verfügbar.")
  wow.slash("/resetclock hilfe")
  eq(last(wow), P .. "/resetclock timer 10m Tee startet einen Timer mit Namen (bis zu 5 gleichzeitig), /resetclock timer zeigt alle, /resetclock cancel beendet einen (cancel 2, cancel Tee oder cancel all), /resetclock window öffnet das Fenster.")
end)

test("German client: the timer in German, the command words and time letters stay English", function(wow)
  local ns = german(wow)
  wow.slash("/resetclock timer")
  eq(last(wow), P .. "Es läuft kein Timer. /resetclock timer 10m startet einen.")
  wow.slash("/resetclock timer 10m")
  eq(last(wow), P .. "Timer gestartet: 10m 0s.")
  wow.slash("/resetclock timer 1h30m Tee")
  eq(last(wow), P .. "Timer „Tee“ gestartet: 1h 30m. Jetzt laufen 2 Timer.")
  wow.slash("/resetclock cancel 1")
  eq(last(wow), P .. "Timer beendet.")
  pass(wow, ns, 150)
  wow.slash("/resetclock timer")
  eq(last(wow), P .. "Timer „Tee“: noch 1h 27m von 1h 30m.")
  wow.slash("/resetclock abbrechen")
  eq(#ResetClockDB.timers, 1, "German command words are not commands")
  eq(has(last(wow), "/resetclock cancel beendet einen"), true)
  wow.slash("/resetclock cancel")
  eq(last(wow), P .. "Timer „Tee“ beendet.")
  wow.slash("/resetclock cancel")
  eq(last(wow), P .. "Es läuft kein Timer.")
  wow.slash("/resetclock timer 2m")
  wow.slash("/resetclock cancel")
  eq(last(wow), P .. "Timer beendet.")
  wow.slash("/resetclock timer bald")
  eq(last(wow), P .. "Gib die Zeit so an: 10m, 1h30m, 90s oder 15 (Minuten), zum Beispiel /resetclock timer 10m Tee.")
  wow.slash("/resetclock timer 25h")
  eq(last(wow), P .. "Ein Timer läuft höchstens 24 Stunden.")
  wow.slash("/resetclock timer 0")
  eq(last(wow), P .. "Ein Timer braucht mindestens eine Sekunde.")
  wow.slash("/resetclock timer 5s Brot")
  pass(wow, ns, 5)
  eq(last(wow), P .. "Timer „Brot“ ist abgelaufen!")
  eq(game.warnings[1], "Timer „Brot“ ist abgelaufen!", "the raid warning in German too")
end)

test("German client: a timer that ran out while logged out, and the window in German", function(wow)
  wow.locale = "deDE"
  ResetClockDB = { version = 1, settings = {}, timer = { endsAt = wow.now - 30, seconds = 600 } }
  local ns = boot(wow)
  eq(wow.chat[1], P .. "Timer ist abgelaufen, während du weg warst.")
  wow.slash("/resetclock window")
  local f = ResetClockFrame
  eq(f.title:GetText(), "Reset Clock")
  eq(f.lines[1].left:GetText(), "Tägliche Zurücksetzung")
  eq(f.lines[1].right:GetText(), "3h 12m")
  eq(f.lines[2].left:GetText(), "Wöchentliche Zurücksetzung")
  eq(f.lines[3].left:GetText(), "Timer")
  wow.slash("/resetclock timer 2m Tee")
  pass(wow, ns, 1)
  eq(f.lines[3].left:GetText(), "Tee")
  eq(f.lines[3].right:GetText(), "1m 59s")
  eq(ResetClockDB.timers[1].label, "Tee", "the timer is saved the same way as in 1.0")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  local ns = german(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
  end
  eq(n, 60, "every text on screen has its German one (24 in 1.1, 1 dropped and 7 new in 1.2, 30 new for the reminders in 1.3)")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enUS"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  wow.slash("/resetclock")
  eq(wow.chat[1], P .. "Daily reset in 3h 12m.")
  wow.slash("/resetclock timer 5s pot")
  pass(wow, ns, 5)
  eq(last(wow), P .. "Timer \"pot\" is up!")
  wow.slash("/resetclock window")
  eq(ResetClockFrame.lines[2].left:GetText(), "Weekly reset")
end)

-- 1.2: several timers -----------------------------------------------------------------------------------

test("1.2 saved data: the single timer of 1.1 moves into the list, settings stay", function(wow)
  local ns = boot(wow)
  local now = wow.now
  local db = ns.MigrateDB({ version = 1, settings = { shown = true, point = { "TOPLEFT", "TOPLEFT", 10, -20 } },
    timer = { endsAt = now + 300, seconds = 600, label = "Tea" } }, now)
  eq(db.version, 2)
  eq(db.timer, nil, "the old field is gone")
  eq(#db.timers, 1)
  eq(db.timers[1].endsAt, now + 300)
  eq(db.timers[1].seconds, 600)
  eq(db.timers[1].label, "Tea")
  eq(db.settings.shown, true)
  eq(db.settings.point[3], 10)
  -- Running it again (every login does) changes nothing.
  db = ns.MigrateDB(db, now)
  eq(#db.timers, 1)
  eq(db.timers[1].label, "Tea")
  -- Nothing saved yet, or no settings at all.
  db = ns.MigrateDB(nil, now)
  eq(#db.timers, 0) eq(type(db.settings), "table") eq(db.version, 2)
  db = ns.MigrateDB({ version = 1, settings = "x" }, now)
  eq(type(db.settings), "table")
end)

test("1.2 saved data: broken timers are dropped, odd ones repaired, at most five kept", function(wow)
  local ns = boot(wow)
  local now = wow.now
  local db = ns.MigrateDB({ timers = {
    { endsAt = now + 50, seconds = 60 },
    { endsAt = "later" },
    "junk",
    { endsAt = now + 10, label = "|cffff0000Red|r" }, -- no length saved: the time left is used
    { endsAt = now + 20, seconds = -3, label = 42 },
  }, timer = { endsAt = 0 / 0 } }, now)
  eq(#db.timers, 3)
  eq(db.timers[1].endsAt, now + 10, "sorted, the one that runs out first comes first")
  eq(db.timers[1].seconds, 10)
  eq(db.timers[1].label, "cffff0000Redr", "no escape codes")
  eq(db.timers[2].seconds, 20, "a length below one second is repaired")
  eq(db.timers[2].label, nil, "a label that is not text is dropped")
  eq(db.timers[3].seconds, 60)
  local many = {}
  for i = 7, 1, -1 do many[#many + 1] = { endsAt = now + i * 60, seconds = 600 } end
  db = ns.MigrateDB({ timers = many, timer = { endsAt = now + 30, seconds = 60 } }, now)
  eq(#db.timers, 5)
  eq(db.timers[1].endsAt, now + 30, "the 1.1 timer is kept as well")
  eq(db.timers[5].endsAt, now + 240, "the ones that run out last are cut")
end)

test("1.2 logic: adding, ordering and taking out the timers that ran out", function(wow)
  local ns = boot(wow)
  local list = {}
  eq(ns.AddTimer(list, ns.NewTimer(600, "a", 1000)), true)
  eq(ns.AddTimer(list, ns.NewTimer(60, "b", 1000)), true)
  eq(ns.AddTimer(list, ns.NewTimer(300, "c", 1000)), true)
  eq(list[1].label .. list[2].label .. list[3].label, "bca")
  eq(ns.AddTimer(list, ns.NewTimer(10, "d", 1000)), true)
  eq(ns.AddTimer(list, ns.NewTimer(20, "e", 1000)), true)
  eq(ns.AddTimer(list, ns.NewTimer(30, "f", 1000)), false, "the sixth is refused")
  eq(#list, 5)
  local done = ns.TakeExpired(list, 1060)
  eq(#done, 3) eq(done[1].label, "d") eq(done[2].label, "e") eq(done[3].label, "b")
  eq(#list, 2) eq(list[1].label, "c")
  eq(#ns.TakeExpired(list, 1100), 0)
  eq(#ns.TakeExpired({}, 1100), 0)
end)

test("1.2 logic: which timers /resetclock cancel means", function(wow)
  local ns = boot(wow)
  local function pick(list, what)
    local places, why = ns.PickTimers(list, what)
    return places and table.concat(places, ",") or why
  end
  local list = { { endsAt = 1, label = "Tea" }, { endsAt = 2 }, { endsAt = 3, label = "Raid starts" } }
  eq(pick({}, ""), "none")
  eq(pick({}, "all"), "none")
  eq(pick({ list[1] }, ""), "1")
  eq(pick(list, ""), "which")
  eq(pick(list, "  "), "which")
  eq(pick(list, "ALL"), "1,2,3")
  eq(pick(list, "2"), "2")
  eq(pick(list, "4"), "number")
  eq(pick(list, "0"), "number")
  eq(pick(list, "tea"), "1", "labels in any case")
  eq(pick(list, "raid  starts"), "3")
  eq(pick(list, "coffee"), "label")
  eq(table.concat({ ns.RemoveTimers(list, { 3, 1 })[1].label, "|", #list }), "Tea|1")
end)

test("1.2: several timers are listed in order, numbered, by /resetclock timer and /resetclock", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock timer 10m Tea")
  wow.slash("/resetclock timer 1h")
  wow.slash("/resetclock timer 90s Eggs")
  eq(last(wow), P .. "Timer \"Eggs\" started: 1m 30s. 3 timers are running now.")
  pass(wow, ns, 30)
  local n = #wow.chat
  wow.slash("/resetclock timer")
  eq(#wow.chat, n + 3)
  eq(wow.chat[n + 1], P .. "1. Timer \"Eggs\": 1m 0s left of 1m 30s.")
  eq(wow.chat[n + 2], P .. "2. Timer \"Tea\": 9m 30s left of 10m 0s.")
  eq(wow.chat[n + 3], P .. "3. Timer: 59m 30s left of 1h 0m.")
  wow.slash("/resetclock")
  eq(#wow.chat, n + 8, "both resets and three timers")
  eq(wow.chat[n + 6], P .. "1. Timer \"Eggs\": 1m 0s left of 1m 30s.")
  -- Two timers with the same label are fine.
  wow.slash("/resetclock timer 10m Tea")
  eq(#ResetClockDB.timers, 4)
end)

test("1.2: at most five timers run at once, the sixth starts nothing", function(wow)
  boot(wow)
  for i = 1, 5 do wow.slash("/resetclock timer " .. i .. "m") end
  eq(last(wow), P .. "Timer started: 5m 0s. 5 timers are running now.")
  wow.slash("/resetclock timer 6m Late")
  eq(last(wow), P .. "At most 5 timers can run at once. /resetclock cancel stops one.")
  eq(#ResetClockDB.timers, 5)
  wow.slash("/resetclock cancel 5")
  wow.slash("/resetclock timer 6m Late")
  eq(last(wow), P .. "Timer \"Late\" started: 6m 0s. 5 timers are running now.")
end)

test("1.2: cancel by number, by label or all, and what it says when it is unclear", function(wow)
  boot(wow)
  wow.slash("/resetclock timer 10m Tea")
  wow.slash("/resetclock timer 20m")
  wow.slash("/resetclock timer 30m Raid")
  wow.slash("/resetclock cancel")
  eq(last(wow), P .. "3 timers are running: /resetclock cancel 1 to 3 stops one, /resetclock cancel all stops all.")
  eq(#ResetClockDB.timers, 3, "nothing is stopped by guessing")
  wow.slash("/resetclock cancel 7")
  eq(last(wow), P .. "There is no timer 7. /resetclock timer lists them.")
  wow.slash("/resetclock cancel coffee")
  eq(last(wow), P .. "No timer is called \"coffee\". /resetclock timer lists them.")
  wow.slash("/resetclock cancel |cffRAID|r")
  eq(last(wow), P .. "No timer is called \"cffRAIDr\". /resetclock timer lists them.", "no escape codes in the answer")
  wow.slash("/resetclock cancel raid")
  eq(last(wow), P .. "Timer \"Raid\" stopped.")
  wow.slash("/resetclock cancel 2")
  eq(last(wow), P .. "Timer stopped.", "number 2 was the timer without a label")
  eq(ResetClockDB.timers[1].label, "Tea")
  wow.slash("/resetclock timer 5m")
  wow.slash("/resetclock timer 6m")
  wow.slash("/resetclock cancel all")
  eq(last(wow), P .. "3 timers stopped.")
  eq(#ResetClockDB.timers, 0)
  wow.slash("/resetclock cancel all")
  eq(last(wow), P .. "No timer is running.")
  wow.slash("/resetclock timer 5m Pot")
  wow.slash("/resetclock cancel ALL")
  eq(last(wow), P .. "Timer \"Pot\" stopped.", "all with only one timer")
end)

test("1.2: each timer alerts when it runs out; two in the same second sound once", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock timer 60s Tea")
  wow.slash("/resetclock timer 1m Eggs")
  wow.slash("/resetclock timer 2m Bread")
  pass(wow, ns, 59)
  eq(#game.sounds, 0)
  pass(wow, ns, 1)
  eq(#game.warnings, 2)
  eq(game.warnings[1], "Timer \"Tea\" is up!")
  eq(game.warnings[2], "Timer \"Eggs\" is up!")
  eq(#game.sounds, 1, "one sound for both")
  eq(#ResetClockDB.timers, 1)
  eq(ResetClockDB.timers[1].label, "Bread")
  pass(wow, ns, 60)
  eq(last(wow), P .. "Timer \"Bread\" is up!")
  eq(#game.sounds, 2)
  eq(#ResetClockDB.timers, 0)
end)

test("1.2: timers that ran out while away are reported one by one, the others keep running", function(wow)
  ResetClockDB = { version = 2, settings = {}, timers = {
    { endsAt = wow.now - 60, seconds = 600, label = "Bread" },
    { endsAt = wow.now + 120, seconds = 600, label = "Tea" },
    { endsAt = wow.now - 5, seconds = 300 },
  } }
  local ns = boot(wow)
  eq(#wow.chat, 2)
  eq(wow.chat[1], P .. "Timer \"Bread\" ran out while you were away.")
  eq(wow.chat[2], P .. "Timer ran out while you were away.")
  eq(#game.sounds, 0)
  eq(#ResetClockDB.timers, 1)
  eq(ns.Timer().label, "Tea")
end)

test("1.2: a 1.1 timer keeps running after the update, and several timers survive /reload", function(wow)
  ResetClockDB = { version = 1, settings = { shown = false }, timer = { endsAt = wow.now + 600, seconds = 900, label = "Mount" } }
  local ns = boot(wow)
  eq(ResetClockDB.version, 2)
  eq(ResetClockDB.timer, nil)
  wow.slash("/resetclock timer")
  eq(last(wow), P .. "Timer \"Mount\": 10m 0s left of 15m 0s.")
  wow.slash("/resetclock timer 2m Tea")
  local saved = ResetClockDB
  pass(wow, ns, 60)
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  ResetClockDB = saved
  wow.fire("PLAYER_LOGIN")
  eq(#ns.Timers(), 2)
  eq(ns.Timer().label, "Tea")
  pass(wow, ns, 60)
  eq(last(wow), P .. "Timer \"Tea\" is up!")
  eq(ns.Timer().label, "Mount")
end)

test("1.2: the window shows a row per timer, numbered, and grows and shrinks with them", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock window")
  local f = ResetClockFrame
  eq(#f.lines, 7, "both resets and five timers")
  eq(f.lines[3].left:GetText(), "Timer")
  eq(f.lines[4].left:IsShown(), false)
  eq(f.height, 100)
  wow.slash("/resetclock timer 2m Tea")
  eq(f.lines[3].left:GetText(), "Tea", "one timer has no number, as in 1.1")
  wow.slash("/resetclock timer 1m")
  wow.slash("/resetclock timer 3m Bread")
  eq(f.lines[3].left:GetText(), "1. Timer")
  eq(f.lines[3].right:GetText(), "1m 0s")
  eq(f.lines[4].left:GetText(), "2. Tea")
  eq(f.lines[5].left:GetText(), "3. Bread")
  eq(f.lines[5].right:GetText(), "3m 0s")
  eq(f.lines[5].left:IsShown(), true)
  eq(f.lines[6].left:IsShown(), false)
  eq(f.height, 136, "two rows more")
  pass(wow, ns, 60)
  eq(f.lines[3].left:GetText(), "1. Tea")
  eq(f.lines[4].left:GetText(), "2. Bread")
  eq(f.lines[5].left:IsShown(), false)
  eq(f.height, 118)
  pass(wow, ns, 120)
  eq(f.lines[3].left:GetText(), "Timer")
  eq(f.lines[3].right:GetText(), "|cff9d9d9d-|r")
  eq(f.height, 100)
end)

test("1.2 German client: several timers in German, the word all stays English", function(wow)
  local ns = german(wow)
  wow.slash("/resetclock timer 10m Tee")
  wow.slash("/resetclock timer 5m")
  eq(last(wow), P .. "Timer gestartet: 5m 0s. Jetzt laufen 2 Timer.")
  local n = #wow.chat
  wow.slash("/resetclock timer")
  eq(wow.chat[n + 1], P .. "1. Timer: noch 5m 0s von 5m 0s.")
  eq(wow.chat[n + 2], P .. "2. Timer „Tee“: noch 10m 0s von 10m 0s.")
  wow.slash("/resetclock cancel")
  eq(last(wow), P .. "Es laufen 2 Timer: /resetclock cancel 1 bis 2 beendet einen, /resetclock cancel all beendet alle.")
  wow.slash("/resetclock cancel 3")
  eq(last(wow), P .. "Es gibt keinen Timer 3. /resetclock timer zeigt alle.")
  wow.slash("/resetclock cancel Kaffee")
  eq(last(wow), P .. "Kein Timer heißt „Kaffee“. /resetclock timer zeigt alle.")
  wow.slash("/resetclock cancel alle")
  eq(#ResetClockDB.timers, 2, "alle is not the word all, it is looked up as a label")
  wow.slash("/resetclock window")
  eq(ResetClockFrame.lines[3].left:GetText(), "1. Timer")
  eq(ResetClockFrame.lines[4].left:GetText(), "2. Tee")
  wow.slash("/resetclock cancel all")
  eq(last(wow), P .. "2 Timer beendet.")
  for i = 1, 5 do wow.slash("/resetclock timer " .. i .. "m") end
  wow.slash("/resetclock timer 6m")
  eq(last(wow), P .. "Es laufen höchstens 5 Timer gleichzeitig. /resetclock cancel beendet einen.")
  pass(wow, ns, 60)
  eq(game.warnings[1], "Timer ist abgelaufen!")
end)

-- 1.3: weekday reminders -------------------------------------------------------------------------------
-- The stand-in client starts on Friday, 20 November 2026, 18:00 on the computer's clock.

local function clockAt(wow, day, hour, min, sec)
  wow.now = os.time({ year = 2026, month = 11, day = day, hour = hour, min = min or 0, sec = sec or 0 })
end

-- /reload or a new login: the addon loads again and the game hands back the saved variables.
local function relog(wow)
  local saved = ResetClockDB
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  ResetClockDB = saved
  wow.fire("PLAYER_LOGIN")
  return ns
end

test("1.3 logic: weekdays in English and German, times, and the reminder arguments", function(wow)
  local ns = boot(wow)
  eq(ns.ParseWeekday("wed"), 4) eq(ns.ParseWeekday("Wednesday"), 4) eq(ns.ParseWeekday("MI"), 4)
  eq(ns.ParseWeekday("Mittwoch"), 4) eq(ns.ParseWeekday("do"), 5) eq(ns.ParseWeekday("thurs"), 5)
  eq(ns.ParseWeekday("So"), 1) eq(ns.ParseWeekday("sat."), 7) eq(ns.ParseWeekday("sonnabend"), 7)
  eq(ns.ParseWeekday("raid"), nil) eq(ns.ParseWeekday(nil), nil)
  eq(ns.ParseClock("20:00"), 1200) eq(ns.ParseClock("8:30"), 510) eq(ns.ParseClock("20.15"), 1215)
  eq(ns.ParseClock("20"), 1200, "a plain hour") eq(ns.ParseClock("0:00"), 0) eq(ns.ParseClock("23:59"), 1439)
  eq(ns.ParseClock("24:00"), false) eq(ns.ParseClock("20:60"), false) eq(ns.ParseClock("100"), false)
  eq(ns.ParseClock("8:3"), false) eq(ns.ParseClock("raid"), nil) eq(ns.ParseClock(nil), nil)
  eq(ns.ClockText(510), "8:30") eq(ns.ClockText(0), "0:00")
  local r = ns.ParseReminderArgs("wed 20:00 raid night")
  eq(r.day, 4) eq(r.at, 1200) eq(r.label, "raid night")
  r = ns.ParseReminderArgs("Fr Reset")
  eq(r.day, 6) eq(r.at, nil) eq(r.label, "Reset")
  r = ns.ParseReminderArgs("sun")
  eq(r.day, 1) eq(r.at, nil) eq(r.label, nil)
  local none, why = ns.ParseReminderArgs("raid wed")
  eq(none, nil) eq(why, "day")
  none, why = ns.ParseReminderArgs("wed 25:00 raid")
  eq(none, nil) eq(why, "time")
  none, why = ns.ParseReminderArgs("")
  eq(why, "day")
end)

test("1.3 logic: due once a day, never again the same day, again a week later", function(wow)
  local ns = boot(wow)
  local wed = { year = 2026, month = 11, day = 25, wday = 4, hour = 19, min = 59, sec = 0 }
  local list = { { day = 4, at = 1200, label = "raid" } }
  eq(#ns.TakeDue(list, ns.Moment(wed)), 0, "not yet")
  wed.min = nil
  eq(ns.Moment(wed), nil, "a broken date table")
  wed.hour, wed.min = 20, 0
  eq(#ns.TakeDue(list, ns.Moment(wed)), 1)
  eq(list[1].done, 20261125)
  wed.hour = 23
  eq(#ns.TakeDue(list, ns.Moment(wed)), 0, "once a day")
  local next = { year = 2026, month = 12, day = 2, wday = 4, hour = 21, min = 0 }
  eq(#ns.TakeDue(list, ns.Moment(next)), 1, "the next Wednesday")
  eq(list[1].done, 20261202)
  eq(#ns.TakeDue(list, nil), 0, "no clock, nothing fires")
end)

test("1.3 logic: time until the next reminder wraps around the week", function(wow)
  local ns = boot(wow)
  local sat = ns.Moment({ year = 2026, month = 11, day = 21, wday = 7, hour = 23, min = 0, sec = 0 })
  eq(ns.ReminderSeconds({ day = 1 }, sat), 3600, "Sunday begins in an hour")
  eq(ns.ReminderSeconds({ day = 6, at = 1020 }, sat), (6 * 24 - 6) * 3600, "Friday 17:00 is 5 days 18 hours ahead")
  eq(ns.ReminderSeconds({ day = 7, at = 1320 }, sat), 0, "Saturday 22:00 has passed but was not told yet: due")
  eq(ns.ReminderSeconds({ day = 7, at = 1320, done = 20261121 }, sat), 7 * 86400 - 3600, "told today: next week")
  eq(ns.ReminderSeconds({ day = 7, at = 1380 }, sat), 0, "due right now")
  eq(ns.ReminderSeconds({ day = 7, at = 1380, done = 20261121 }, sat), 7 * 86400, "already fired today")
  local r, left = ns.NextReminder({ { day = 6, at = 1020 }, { day = 1, label = "x" } }, sat)
  eq(r.label, "x") eq(left, 3600)
  eq(ns.NextReminder({}, sat), nil)
end)

test("1.3: reminders are set, listed in week order with the time to go, and shown by /resetclock", function(wow)
  boot(wow) -- Friday 18:00
  wow.slash("/resetclock remind")
  eq(last(wow), P .. "No reminder set. /resetclock remind wed 20:00 raid sets one.")
  wow.slash("/resetclock remind wed 20:00 raid")
  eq(last(wow), P .. "Reminder \"raid\" set for every Wednesday 20:00.")
  wow.slash("/resetclock remind mon")
  eq(last(wow), P .. "Reminder set for every Monday.")
  wow.slash("/resetclock remind fri 17:00 reset")
  wow.slash("/resetclock remind Friday 19:00")
  eq(#game.sounds, 0)
  local n = #wow.chat
  wow.slash("/resetclock remind")
  eq(#wow.chat, n + 4)
  eq(wow.chat[n + 1], P .. "1. Monday (next in 2d 6h)")
  eq(wow.chat[n + 2], P .. "2. Wednesday 20:00: raid (next in 5d 2h)")
  eq(wow.chat[n + 3], P .. "3. Friday 17:00: reset (next in 6d 23h)", "17:00 has passed today: next week")
  eq(wow.chat[n + 4], P .. "4. Friday 19:00 (next in 1h 0m)")
  eq(ResetClockDB.reminders[2].day, 4)
  eq(ResetClockDB.reminders[2].at, 1200)
  eq(ResetClockDB.reminders[2].label, "raid")
  n = #wow.chat
  wow.slash("/resetclock")
  eq(#wow.chat, n + 3)
  eq(last(wow), P .. "Next reminder: Friday 19:00 (in 1h 0m).")
end)

test("1.3: a reminder fires when its time comes, once, with a sound and without a raid warning", function(wow)
  local ns = boot(wow)
  SOUNDKIT.ALARM_CLOCK_WARNING_3 = 12889
  wow.slash("/resetclock remind fri 18:01 raid")
  pass(wow, ns, 59)
  eq(last(wow), P .. "Reminder \"raid\" set for every Friday 18:01.")
  pass(wow, ns, 1)
  eq(last(wow), P .. "Reminder: raid (Friday 18:01).")
  eq(#game.sounds, 1)
  eq(game.sounds[1][1], 12889)
  eq(#game.warnings, 0, "a note in chat only")
  local n = #wow.chat
  pass(wow, ns, 120)
  eq(#wow.chat, n, "only once")
  relog(wow)
  eq(#wow.chat, n, "a /reload the same day does not repeat it")
  eq(#game.sounds, 1)
end)

test("1.3: a reminder set for today never fires at once; one later today does", function(wow)
  local ns = boot(wow) -- Friday 18:00
  wow.slash("/resetclock remind fri")
  wow.slash("/resetclock remind fri 17:00 early")
  wow.slash("/resetclock remind fri 18:00 now")
  wow.slash("/resetclock remind fri 18:02 soon")
  local n = #wow.chat
  pass(wow, ns, 119)
  eq(#wow.chat, n)
  pass(wow, ns, 1)
  eq(#wow.chat, n + 1)
  eq(last(wow), P .. "Reminder: soon (Friday 18:02).")
  eq(game.sounds[1][1], 8959, "without the alarm sound the raid warning sound is used")
end)

test("1.3: a day reminder at login, a timed one later, a missed one says earlier today", function(wow)
  ResetClockDB = { version = 2, settings = {}, timers = {}, reminders = {
    { day = 4, label = "Vault" }, { day = 4, at = 1200, label = "raid" }, { day = 4, at = 600 }, { day = 5, label = "Thursday" },
  } }
  clockAt(wow, 25, 19, 59) -- Wednesday
  local ns = boot(wow)
  eq(#wow.chat, 2)
  eq(wow.chat[1], P .. "Reminder: Vault (Wednesday).")
  eq(wow.chat[2], P .. "Reminder for Wednesday 10:00 (earlier today).")
  eq(#game.sounds, 0, "no sound at login")
  pass(wow, ns, 60)
  eq(#wow.chat, 3)
  eq(last(wow), P .. "Reminder: raid (Wednesday 20:00).")
  eq(#game.sounds, 1)
end)

test("1.3: the week wraps from Saturday to Sunday, and a missed day is not told the next day", function(wow)
  clockAt(wow, 21, 23, 59, 58) -- Saturday
  ResetClockDB = { reminders = { { day = 1, label = "Weekly prep" }, { day = 7, at = 1200, label = "missed" } } }
  local ns = boot(wow)
  eq(#wow.chat, 1)
  eq(last(wow), P .. "Reminder: missed (Saturday 20:00, earlier today).")
  pass(wow, ns, 1)
  eq(#wow.chat, 1)
  pass(wow, ns, 1) -- midnight
  eq(#wow.chat, 2)
  eq(last(wow), P .. "Reminder: Weekly prep (Sunday).")
  eq(ResetClockDB.reminders[2].done, 20261122, "Sunday comes last in the week")
  clockAt(wow, 23, 12) -- Monday: Saturday's reminder is not told late
  local n = #wow.chat
  relog(wow)
  eq(#wow.chat, n)
end)

test("1.3: remove by number, by label (every one with it) or all, and what it says when unclear", function(wow)
  boot(wow)
  wow.slash("/resetclock remind remove")
  eq(last(wow), P .. "No reminder is set.")
  wow.slash("/resetclock remind wed 20:00 Raid")
  wow.slash("/resetclock remind remove")
  eq(last(wow), P .. "Reminder \"Raid\" removed.", "the only one")
  wow.slash("/resetclock remind wed 20:00 Raid")
  wow.slash("/resetclock remind thu 20:00 raid")
  wow.slash("/resetclock remind mon")
  wow.slash("/resetclock remind sun reset")
  wow.slash("/resetclock remind remove")
  eq(last(wow), P .. "4 reminders are set: /resetclock remind remove 1 to 4 removes one, /resetclock remind remove all removes all.")
  wow.slash("/resetclock remind remove 5")
  eq(last(wow), P .. "There is no reminder 5. /resetclock remind lists them.")
  wow.slash("/resetclock remind remove tea")
  eq(last(wow), P .. "No reminder is called \"tea\". /resetclock remind lists them.")
  wow.slash("/resetclock remind remove RAID")
  eq(last(wow), P .. "2 reminders removed.")
  eq(#ResetClockDB.reminders, 2)
  wow.slash("/resetclock remind remove 1")
  eq(last(wow), P .. "Reminder removed.")
  eq(ResetClockDB.reminders[1].label, "reset")
  wow.slash("/resetclock remind fri")
  wow.slash("/resetclock remind remove all")
  eq(last(wow), P .. "2 reminders removed.")
  eq(#ResetClockDB.reminders, 0)
end)

test("1.3: at most ten reminders, wrong input explains itself and sets nothing", function(wow)
  boot(wow)
  wow.slash("/resetclock remind raid wed")
  eq(last(wow), P .. "Start with a weekday, for example /resetclock remind wed 20:00 raid or /resetclock remind fri reset.")
  wow.slash("/resetclock remind wed 25:00 raid")
  eq(last(wow), P .. "Give the time from 0:00 to 23:59, for example 20:00 or 8:30.")
  eq(#ResetClockDB.reminders, 0)
  for i = 1, 10 do wow.slash("/resetclock remind mon " .. i .. ":00") end
  eq(#ResetClockDB.reminders, 10)
  wow.slash("/resetclock remind tue")
  eq(last(wow), P .. "At most 10 reminders can be set. /resetclock remind remove takes one off.")
  eq(#ResetClockDB.reminders, 10)
  wow.slash("/resetclock remind wed 20:00 |cffff0000Red|r")
  eq(#ResetClockDB.reminders, 10)
end)

test("1.3: the reminder sound can be turned off and on, and stays so after /reload", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock remind sound off")
  eq(last(wow), P .. "Reminder sound off.")
  eq(ResetClockDB.settings.reminderSound, false)
  wow.slash("/resetclock remind fri 18:01 tea")
  ns = relog(wow)
  pass(wow, ns, 60)
  eq(last(wow), P .. "Reminder: tea (Friday 18:01).")
  eq(#game.sounds, 0)
  wow.slash("/resetclock remind sound")
  eq(last(wow), P .. "Reminder sound on.", "without on or off it switches")
  wow.slash("/resetclock remind sound on")
  eq(ResetClockDB.settings.reminderSound, true)
  wow.slash("/resetclock timer 5s")
  pass(wow, ns, 5)
  eq(#game.sounds, 1, "the timers keep their sound either way")
end)

test("1.3: without the game's date() reminders stay quiet and nothing breaks", function(wow)
  local ns = boot(wow)
  wow.slash("/resetclock remind fri 18:01 raid")
  date = nil
  pass(wow, ns, 120)
  eq(last(wow), P .. "Reminder \"raid\" set for every Friday 18:01.")
  wow.slash("/resetclock remind")
  eq(last(wow), P .. "1. Friday 18:01: raid", "listed without the time to go")
  local n = #wow.chat
  wow.slash("/resetclock")
  eq(#wow.chat, n + 2)
  date = function() error("broken") end
  pass(wow, ns, 2)
  wow.slash("/resetclock remind sat")
  eq(#ResetClockDB.reminders, 2)
end)

test("1.3 saved data: 1.0 to 1.2 get an empty reminder list, everything else stays", function(wow)
  local ns = boot(wow)
  local now = wow.now
  local db = ns.MigrateDB({ version = 1, settings = { shown = true }, timer = { endsAt = now + 300, seconds = 600, label = "Tea" } }, now)
  eq(#db.reminders, 0) eq(#db.timers, 1) eq(db.settings.shown, true)
  eq(db.version, 2, "1.3 adds a field, 1.2 still reads it")
  db = ns.MigrateDB({ version = 2, settings = {}, timers = { { endsAt = now + 60, seconds = 60 } } }, now)
  eq(#db.reminders, 0) eq(#db.timers, 1)
  db = ns.MigrateDB({ reminders = "junk" }, now)
  eq(#db.reminders, 0)
  db = ns.MigrateDB({ reminders = {
    { day = 4, at = 1200, label = "raid", done = 20261118 },
    { day = 8 }, { day = 2.5 }, "junk", { at = 60 },
    { day = 2, at = 1440, label = "|cffff0000Red|r" }, -- a time out of range is dropped, the day kept
    { day = 1, at = 0 / 0, label = 7, done = "today" },
  } }, now)
  eq(#db.reminders, 3)
  eq(db.reminders[1].day, 2, "Monday first")
  eq(db.reminders[1].at, nil)
  eq(db.reminders[1].label, "cffff0000Redr")
  eq(db.reminders[2].label, "raid") eq(db.reminders[2].done, 20261118)
  eq(db.reminders[3].day, 1) eq(db.reminders[3].label, nil) eq(db.reminders[3].done, nil)
  local many = {}
  for i = 1, 12 do many[i] = { day = 7, at = i * 60 } end
  db = ns.MigrateDB({ reminders = many }, now)
  eq(#db.reminders, 10)
  eq(db.reminders[10].at, 600, "the latest in the week are cut")
  db = ns.MigrateDB(db, now)
  eq(#db.reminders, 10, "running it again changes nothing")
end)

test("1.3: a 1.2 player keeps timers and window; reminders survive /reload", function(wow)
  ResetClockDB = { version = 2, settings = { shown = true }, timers = { { endsAt = wow.now + 600, seconds = 900, label = "Mount" } } }
  local ns = boot(wow)
  eq(#wow.chat, 0)
  eq(ResetClockFrame:IsShown(), true)
  wow.slash("/resetclock remind sat 9:30 dailies")
  ns = relog(wow)
  eq(ns.Timer().label, "Mount")
  eq(#ns.Reminders(), 1)
  eq(ns.Reminders()[1].at, 570)
  eq(ResetClockFrame.lines[3].left:GetText(), "Mount", "the window has no reminder rows")
end)

test("1.3: the help names the reminders, the timer help stays last", function(wow)
  boot(wow)
  wow.slash("/resetclock help")
  eq(wow.chat[1], P .. "/resetclock remind wed 20:00 raid sets a reminder for a weekday (time and label are optional, up to 10), /resetclock remind lists them, /resetclock remind remove 2 removes one, /resetclock remind sound off mutes them.")
  eq(has(last(wow), "/resetclock timer 10m tea starts a timer"), true)
end)

test("1.3 German client: weekdays in German, German weekday words accepted, command words stay English", function(wow)
  local ns = german(wow) -- Freitag 18:00
  wow.slash("/resetclock remind")
  eq(last(wow), P .. "Keine Erinnerung gesetzt. /resetclock remind mi 20:00 Raid setzt eine.")
  wow.slash("/resetclock remind mi 20:00 Raid")
  eq(last(wow), P .. "Erinnerung „Raid“ gesetzt für jeden Mittwoch 20:00.")
  wow.slash("/resetclock remind Sonntag")
  eq(last(wow), P .. "Erinnerung gesetzt für jeden Sonntag.")
  wow.slash("/resetclock remind fr 18:01 Tee")
  local n = #wow.chat
  wow.slash("/resetclock remind")
  eq(wow.chat[n + 1], P .. "1. Mittwoch 20:00: Raid (nächste in 5d 2h)")
  eq(wow.chat[n + 2], P .. "2. Freitag 18:01: Tee (nächste in 1m 0s)")
  eq(wow.chat[n + 3], P .. "3. Sonntag (nächste in 1d 6h)")
  wow.slash("/resetclock")
  eq(last(wow), P .. "Nächste Erinnerung: Freitag 18:01: Tee (in 1m 0s).")
  pass(wow, ns, 60)
  eq(last(wow), P .. "Erinnerung: Tee (Freitag 18:01).")
  wow.slash("/resetclock remind entfernen 1")
  eq(last(wow), P .. "Beginne mit einem Wochentag, zum Beispiel /resetclock remind mi 20:00 Raid oder /resetclock remind fr Reset.")
  wow.slash("/resetclock remind remove")
  eq(last(wow), P .. "Es sind 3 Erinnerungen gesetzt: /resetclock remind remove 1 bis 3 entfernt eine, /resetclock remind remove all entfernt alle.")
  wow.slash("/resetclock remind remove Raid")
  eq(last(wow), P .. "Erinnerung „Raid“ entfernt.")
  wow.slash("/resetclock remind sound off")
  eq(last(wow), P .. "Ton für Erinnerungen aus.")
  wow.slash("/resetclock remind mi 24:00")
  eq(last(wow), P .. "Gib die Uhrzeit von 0:00 bis 23:59 an, zum Beispiel 20:00 oder 8:30.")
end)

test("1.3 German client: the note at login, and the window stays the same", function(wow)
  wow.locale = "deDE"
  clockAt(wow, 25, 21) -- Mittwoch
  ResetClockDB = { version = 2, settings = {}, timers = {}, reminders = { { day = 4, at = 1200, label = "Raid" }, { day = 4 } } }
  boot(wow)
  eq(wow.chat[1], P .. "Erinnerung für Mittwoch.")
  eq(wow.chat[2], P .. "Erinnerung: Raid (Mittwoch 20:00, heute schon fällig).")
  wow.slash("/resetclock window")
  eq(ResetClockFrame.lines[3].left:GetText(), "Timer")
  eq(ResetClockFrame.lines[4].left:IsShown(), false)
end)

test("1.3 adds no globals", function(wow, installed, before)
  local ns = boot(wow)
  wow.slash("/resetclock remind fri 18:01 raid")
  wow.slash("/resetclock remind")
  wow.slash("/resetclock remind sound off")
  pass(wow, ns, 61)
  wow.slash("/resetclock remind remove all")
  local allowed = { ResetClockDB = true, ResetClockFrame = true, SLASH_RESETCLOCK1 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)
