-- Tests for Chore List, run by tools/wow/client/run.lua.

-- The stand-in client has no server time and no reset timers; these model them. The game's resets
-- follow a fixed schedule: game.daily and game.weekly are the next reset times and move on by a
-- day or a week once they have passed, the way the real counters start over.
local STAND_IN = { "C_DateAndTime", "GetServerTime", "C_Timer" }
local DAY, WEEK = 86400, 7 * 86400
local game

local function client(wow, g)
  game = { daily = wow.now + 3 * 3600, weekly = wow.now + 2 * DAY + 3 * 3600 }
  for k, v in pairs(g or {}) do game[k] = v end
  GetServerTime = function() return game.server or wow.now end
  -- 1.3: C_Timer.After keeps its callbacks in game.timers until the test runs them (run(game)).
  game.timers = {}
  C_Timer = not game.noCTimer and { After = function(seconds, fn) table.insert(game.timers, { seconds = seconds, fn = fn }) end } or nil
  if game.noTimers then C_DateAndTime = nil return end
  local function left(field, period)
    while game[field] <= wow.now do game[field] = game[field] + period end
    return game[field] - wow.now
  end
  C_DateAndTime = {
    GetSecondsUntilDailyReset = function() return game.dailyValue or left("daily", DAY) end,
    GetSecondsUntilWeeklyReset = function() return game.weeklyValue or left("weekly", WEEK) end,
  }
end

local function boot(wow, g)
  client(wow, g)
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "ChoreList")
  wow.fire("PLAYER_LOGIN")
  return ns
end

-- Logs out: the addon's frame is gone. Time passes, then the next login hands back the saved data.
local function relog(wow, ns, away)
  local saved = ChoreListCharDB
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  wow.now = wow.now + (away or 0)
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  ChoreListCharDB = saved
  wow.fire("PLAYER_LOGIN")
  return ns
end

-- Lets seconds pass in steps of ten, the way the game calls OnUpdate every frame.
local function pass(wow, ns, seconds)
  for _ = 1, math.floor(seconds / 10) do
    wow.now = wow.now + 10
    wow.clock = wow.clock + 10
    ns.eventFrame.scripts.OnUpdate(ns.eventFrame, 10)
  end
end

local function last(wow) return wow.chat[#wow.chat] end
local PREFIX = "|cffffd100Chore List:|r "

local function texts(list)
  local out = {}
  for i, task in ipairs(list) do out[i] = (task.done and "x " or "- ") .. task.text end
  return table.concat(out, ", ")
end

-- 1.3: runs the waiting C_Timer callbacks; returns their delays.
local function runTimers()
  local list, delays = game.timers, {}
  game.timers = {}
  for i, t in ipairs(list) do delays[i] = t.seconds; t.fn() end
  return table.concat(delays, ", ")
end

-- Enters the world the way the game does after PLAYER_LOGIN: (isInitialLogin, isReloadingUi).
local function enter(wow, isInitialLogin, isReloadingUi)
  wow.fire("PLAYER_ENTERING_WORLD", isInitialLogin, isReloadingUi)
  return runTimers()
end

test("addon defines only its own globals", function(wow, installed, before)
  local ns = boot(wow)
  wow.slash("/chores add daily Feed the pet")
  wow.slash("/chores add weekly Raid")
  wow.slash("/chores")
  ChoreListFrame.rows[1].check:Click()
  ChoreListFrame.rows[2].remove:Click()
  wow.slash("/chores done daily 1")
  wow.slash("/chores remove daily 1")
  wow.slash("/chores list")
  wow.slash("/chores help")
  wow.slash("/chores save Main")
  wow.slash("/chores templates")
  wow.slash("/chores load main")
  wow.slash("/chores delete 1")
  wow.slash("/chores remind off")
  wow.slash("/chores remind on")
  enter(wow, true, false)
  pass(wow, ns, 4 * 3600)
  local allowed = { ChoreListDB = true, ChoreListCharDB = true, ChoreListFrame = true, SLASH_CHORELIST1 = true, SLASH_CHORELIST2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("/chores and /chorelist are registered, no short alias", function(wow)
  boot(wow)
  eq(SLASH_CHORELIST1, "/chores")
  eq(SLASH_CHORELIST2, "/chorelist")
  eq(SLASH_CHORELIST3, nil)
  wow.slash("/chorelist")
  eq(ChoreListFrame:IsShown(), true)
  wow.slash("/chores")
  eq(ChoreListFrame:IsShown(), false)
  eq(UISpecialFrames[1], "ChoreListFrame", "Escape closes the window")
end)

test("task texts: no escape codes, no line breaks, cut at 100 characters on a whole letter", function(wow)
  local ns = boot(wow)
  eq(ns.CleanText("  Feed   the pet "), "Feed the pet")
  eq(ns.CleanText("|cffff0000Red|r text"), "cffff0000Redr text")
  eq(ns.CleanText("two\nlines\tand tab"), "two lines and tab")
  eq(ns.CleanText("   "), nil)
  eq(ns.CleanText(nil), nil)
  eq(#ns.CleanText(string.rep("a", 150)), 100)
  local umlauts = string.rep("a", 99) .. "\195\164" -- "ä" would end at byte 101
  eq(ns.CleanText(umlauts), string.rep("a", 99), "never half a letter")
  eq(ns.CleanText(string.rep("a", 99) .. " b"), string.rep("a", 99), "no trailing space after the cut")
end)

test("list names: daily and weekly, any case, day and week too", function(wow)
  local ns = boot(wow)
  eq(ns.ParseKind("daily"), "daily")
  eq(ns.ParseKind("DAILY"), "daily")
  eq(ns.ParseKind("day"), "daily")
  eq(ns.ParseKind("Weekly"), "weekly")
  eq(ns.ParseKind("week"), "weekly")
  eq(ns.ParseKind("monthly"), nil)
  eq(ns.ParseKind(nil), nil)
end)

test("/chores add puts tasks on the character's lists", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily Feed the pet")
  eq(last(wow), PREFIX .. "Added to your daily chores: Feed the pet")
  wow.slash("/chores add WEEKLY World boss")
  eq(last(wow), PREFIX .. "Added to your weekly chores: World boss")
  wow.slash("/chores add day Check the mail")
  eq(texts(ChoreListCharDB.daily), "- Feed the pet, - Check the mail")
  eq(texts(ChoreListCharDB.weekly), "- World boss")
  eq(ns.db, ChoreListCharDB)
end)

test("limits: 30 tasks per list, no duplicates, no empty task, unknown list shows the help", function(wow)
  local ns = boot(wow)
  for i = 1, 30 do wow.slash("/chores add daily Task " .. i) end
  eq(#ChoreListCharDB.daily, 30)
  wow.slash("/chores add daily Task 31")
  eq(#ChoreListCharDB.daily, 30)
  eq(last(wow), PREFIX .. "Your daily list is full (30 tasks).")
  wow.slash("/chores add weekly Raid")
  wow.slash("/chores add weekly raid")
  eq(last(wow), PREFIX .. "That task is already on the list.")
  wow.slash("/chores add weekly    ")
  eq(last(wow), PREFIX .. "Write the task after the list, for example /chores add daily Feed the pet.")
  wow.slash("/chores add monthly Rent")
  eq(wow.chat[#wow.chat - 2]:find("/chores opens the list", 1, true) ~= nil, true, "help")
  eq(#ChoreListCharDB.weekly, 1)
  local list = {}
  eq(ns.AddTask(list, string.rep("x", 140)).text, string.rep("x", 100))
  for i = 1, 29 do ns.AddTask(list, "w" .. i) end
  local task, why = ns.AddTask(list, "one more")
  eq(task, nil)
  eq(why, "full")
  eq(ns.AddFailText("full", "weekly"), "Your weekly list is full (30 tasks).")
end)

test("/chores done ticks a task off and on, /chores remove removes it, wrong numbers do nothing", function(wow)
  boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores add daily B")
  wow.slash("/chores add weekly C")
  wow.slash("/chores done daily 2")
  eq(last(wow), PREFIX .. "Done: B")
  eq(texts(ChoreListCharDB.daily), "- A, x B")
  wow.slash("/chores done daily 2")
  eq(last(wow), PREFIX .. "Open again: B")
  eq(texts(ChoreListCharDB.daily), "- A, - B")
  for _, bad in ipairs({ "daily 0", "daily 3", "daily x", "daily 1.5", "daily", "monthly 1", "" }) do
    wow.slash("/chores done " .. bad)
    eq(last(wow), PREFIX .. "No such task. /chores list shows the numbers.", bad)
    wow.slash("/chores remove " .. bad)
    eq(last(wow), PREFIX .. "No such task. /chores list shows the numbers.", bad)
  end
  wow.slash("/chores remove daily 1")
  eq(last(wow), PREFIX .. "Removed: A")
  eq(texts(ChoreListCharDB.daily), "- B")
  eq(texts(ChoreListCharDB.weekly), "- C")
end)

test("/chores list shows both lists with numbers in chat", function(wow)
  boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores add daily B")
  wow.slash("/chores done daily 2")
  local before = #wow.chat
  wow.slash("/chores list")
  eq(#wow.chat, before + 4)
  eq(wow.chat[before + 1], PREFIX .. "Daily chores: 1 of 2 done.")
  eq(wow.chat[before + 2], PREFIX .. "1. A")
  eq(wow.chat[before + 3], PREFIX .. "2. [done] B")
  eq(wow.chat[before + 4], PREFIX .. "Weekly chores: 0 of 0 done.")
end)

test("broken saved data is repaired, more than 30 tasks are cut", function(wow)
  local daily = { { text = "Fine", done = true }, { text = 42 }, "junk", { text = "  " }, { text = "Not done", done = "yes" } }
  local weekly = {}
  for i = 1, 35 do weekly[i] = { text = "W" .. i } end
  ChoreListCharDB = { daily = daily, weekly = weekly, due = { daily = "soon", weekly = 5 }, last = 7, point = "here" }
  local ns = boot(wow)
  eq(texts(ChoreListCharDB.daily), "x Fine, - Not done")
  eq(#ChoreListCharDB.weekly, 30)
  eq(ChoreListCharDB.version, 1)
  eq(type(ChoreListCharDB.last), "table")
  eq(ChoreListCharDB.point, nil)
  eq(ChoreListCharDB.due.daily, game.daily, "a broken due time is read again from the game")
  local fresh = ns.Normalize(nil)
  eq(#fresh.daily, 0)
  eq(#fresh.weekly, 0)
end)

test("the reset check: records the next reset, fires once when it has passed", function(wow)
  local ns = boot(wow)
  local db = ns.Normalize({})
  eq(ns.CheckReset(db, "daily", 1000, 500), false, "nothing known yet")
  eq(db.due.daily, 1500)
  eq(ns.CheckReset(db, "daily", 1490, 10), false)
  eq(db.due.daily, 1500)
  eq(ns.CheckReset(db, "daily", 1500, 86400), true, "the reset itself")
  eq(db.due.daily, 87900)
  eq(db.last.daily, 1500)
  eq(ns.CheckReset(db, "daily", 1510, 86390), false, "only once")
  -- Without a reading from the game the known reset still fires, and nothing new is guessed.
  eq(ns.CheckReset(db, "daily", 90000, nil), true)
  eq(db.due.daily, nil)
  eq(ns.CheckReset(db, "daily", 90010, nil), false)
  -- Long offline: several resets passed, the list is cleared once.
  db.due.weekly = 100
  eq(ns.CheckReset(db, "weekly", 100 + 5 * WEEK, 3 * DAY), true)
  eq(ns.CheckReset(db, "weekly", 110 + 5 * WEEK, 3 * DAY - 10), false)
end)

test("a reset read a moment late does not clear the list twice", function(wow)
  local ns = boot(wow)
  local db = ns.Normalize({})
  ns.CheckReset(db, "daily", 1000, 498) -- due 1498, two seconds before the game resets
  eq(ns.CheckReset(db, "daily", 1498, 2), true)
  eq(db.due.daily, nil, "the game still counts to the same reset: ignored")
  eq(ns.CheckReset(db, "daily", 1499, 1), false)
  eq(ns.CheckReset(db, "daily", 1500, 0), false, "zero seconds left is no reading")
  eq(ns.CheckReset(db, "daily", 1510, 86390), false)
  eq(db.due.daily, 87900)
end)

test("the daily reset while playing unchecks the daily list only, with one line in chat", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores add daily B")
  wow.slash("/chores add weekly C")
  wow.slash("/chores done daily 1")
  wow.slash("/chores done weekly 1")
  local before = #wow.chat
  pass(wow, ns, 3 * 3600 - 20)
  eq(texts(ChoreListCharDB.daily), "x A, - B", "not yet")
  eq(wow.chat[before + 1], PREFIX .. "Daily reset in 30m. Still open: 1 daily task.", "1.3: the warning before")
  pass(wow, ns, 30)
  eq(texts(ChoreListCharDB.daily), "- A, - B")
  eq(texts(ChoreListCharDB.weekly), "x C")
  eq(#wow.chat, before + 2)
  eq(last(wow), PREFIX .. "Daily reset: your daily chores are open again.")
  wow.slash("/chores done daily 2")
  pass(wow, ns, 3600)
  eq(texts(ChoreListCharDB.daily), "- A, x B", "ticked after the reset stays ticked")
  -- A reset with nothing ticked says nothing (only the warning before it, 1.3).
  wow.slash("/chores done daily 2")
  before = #wow.chat
  pass(wow, ns, DAY)
  eq(#wow.chat, before + 1)
  eq(last(wow), PREFIX .. "Daily reset in 30m. Still open: 2 daily tasks.")
end)

test("the weekly reset unchecks the weekly list", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add weekly Raid")
  wow.slash("/chores add weekly Delves")
  wow.slash("/chores done weekly 1")
  wow.slash("/chores done weekly 2")
  pass(wow, ns, 2 * DAY + 3 * 3600 - 20)
  eq(texts(ChoreListCharDB.weekly), "x Raid, x Delves")
  pass(wow, ns, 30)
  eq(texts(ChoreListCharDB.weekly), "- Raid, - Delves")
  eq(last(wow), PREFIX .. "Weekly reset: your weekly chores are open again.")
  eq(ChoreListCharDB.due.weekly, game.weekly)
end)

test("a reset that came while logged out is found at the next login", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores add weekly B")
  wow.slash("/chores done daily 1")
  wow.slash("/chores done weekly 1")
  ns = relog(wow, ns, 5 * 3600) -- past the daily reset, before the weekly one
  eq(texts(ChoreListCharDB.daily), "- A")
  eq(texts(ChoreListCharDB.weekly), "x B")
  eq(last(wow), PREFIX .. "The daily reset came while you were away: your daily chores are open again.")
  wow.slash("/chores done daily 1")
  ns = relog(wow, ns, 3 * WEEK) -- three weeks away
  eq(texts(ChoreListCharDB.daily), "- A")
  eq(texts(ChoreListCharDB.weekly), "- B")
  eq(last(wow), PREFIX .. "The weekly reset came while you were away: your weekly chores are open again.")
end)

test("/reload before the reset keeps every tick", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores done daily 1")
  local before = #wow.chat
  ns = relog(wow, ns, 60)
  eq(texts(ChoreListCharDB.daily), "x A")
  eq(#wow.chat, before)
  eq(ns.db, ChoreListCharDB)
end)

test("without reset timers, server time or with secret values nothing is unchecked", function(wow)
  ChoreListCharDB = { daily = { { text = "A", done = true } }, due = { daily = wow.now - 10 } }
  local ns = boot(wow, { noTimers = true })
  -- The reset known from last time still counts: it passed while offline.
  eq(texts(ChoreListCharDB.daily), "- A")
  wow.slash("/chores done daily 1")
  pass(wow, ns, 2 * DAY)
  eq(texts(ChoreListCharDB.daily), "x A", "nothing new is known, nothing is guessed")
  eq(ns.HeadingInfo("daily"), "1/1")
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  ChoreListCharDB = { daily = { { text = "A", done = true } }, due = { daily = wow.now - 10 } }
  ns = boot(wow, { server = { secret = true } })
  eq(texts(ChoreListCharDB.daily), "x A", "secret server time: no check")
  pass(wow, ns, 60)
  eq(texts(ChoreListCharDB.daily), "x A")
  game.server = nil
  game.dailyValue = { secret = true }
  game.weeklyValue = -5
  eq(ns.SecondsLeft("daily"), nil)
  eq(ns.SecondsLeft("weekly"), nil)
  pass(wow, ns, 10)
  eq(texts(ChoreListCharDB.daily), "- A", "the known reset from last time")
  eq(ChoreListCharDB.due.daily, nil)
end)

test("time left reads short", function(wow)
  local ns = boot(wow)
  eq(ns.FormatLeft(nil), nil)
  eq(ns.FormatLeft(0), "1m")
  eq(ns.FormatLeft(59), "1m")
  eq(ns.FormatLeft(125), "2m")
  eq(ns.FormatLeft(3 * 3600 + 12 * 60 + 59), "3h 12m")
  eq(ns.FormatLeft(2 * DAY + 5 * 3600), "2d 5h")
end)

test("the window lists both kinds with checkboxes, ticks and removes tasks", function(wow)
  local ns = boot(wow)
  wow.slash("/chores")
  local f = ChoreListFrame
  eq(f.title:GetText(), "Chore List")
  eq(f.headings.daily.label:GetText(), "Daily")
  eq(f.headings.weekly.label:GetText(), "Weekly")
  eq(f.headings.daily.empty:IsShown(), true)
  eq(f.headings.daily.empty:GetText(), "Nothing on this list yet.")
  eq(f.headings.daily.info:GetText(), "|cff9d9d9dresets in 3h 0m|r")
  eq(f.headings.weekly.info:GetText(), "|cff9d9d9dresets in 2d 3h|r")
  wow.slash("/chores add daily Feed the pet")
  wow.slash("/chores add daily Check the mail")
  wow.slash("/chores add weekly Raid")
  eq(f.headings.daily.empty:IsShown(), false)
  eq(f.headings.weekly.empty:IsShown(), false)
  eq(#f.rows, 3)
  eq(f.rows[1].label:GetText(), "Feed the pet")
  eq(f.rows[3].label:GetText(), "Raid")
  eq(f.rows[3].kind, "weekly")
  f.rows[2].check:Click()
  eq(texts(ChoreListCharDB.daily), "- Feed the pet, x Check the mail")
  eq(f.rows[2].label:GetText(), "|cff9d9d9dCheck the mail|r", "done tasks are grey")
  eq(f.headings.daily.info:GetText(), "|cff9d9d9d1/2, resets in 3h 0m|r")
  f.rows[1].remove:Click()
  eq(texts(ChoreListCharDB.daily), "x Check the mail")
  eq(f.rows[1].label:GetText(), "|cff9d9d9dCheck the mail|r")
  eq(f.rows[2].label:GetText(), "Raid")
  eq(f.rows[3].label:IsShown(), false, "the spare row is hidden")
  eq(f.rows[3].check:IsShown(), false)
  -- The reset shows in the open window without reopening it.
  pass(wow, ns, 3 * 3600 + 10)
  eq(f.rows[1].label:GetText(), "Check the mail")
  eq(f.headings.daily.info:GetText(), "|cff9d9d9d0/1, resets in 23h 59m|r")
end)

test("the window remembers its place for this character", function(wow)
  local ns = boot(wow)
  wow.slash("/chores")
  local f = ChoreListFrame
  f:SetPoint("TOPLEFT", 100, -50)
  f.scripts.OnDragStop(f)
  eq(ChoreListCharDB.point[1], "TOPLEFT")
  eq(ChoreListCharDB.point[3], 100)
  eq(ChoreListCharDB.point[4], -50)
  ns = relog(wow, ns, 60)
  wow.slash("/chores")
  eq(ChoreListFrame.point[1], "TOPLEFT")
  eq(ChoreListFrame.point[2], UIParent)
  eq(ChoreListFrame.point[4], 100)
end)

test("slash commands before login do nothing, unknown words show the help", function(wow)
  client(wow)
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/chores add daily A")
  wow.slash("/chores")
  eq(#wow.chat, 0)
  eq(ChoreListFrame, nil)
  wow.fire("PLAYER_LOGIN")
  wow.slash("/chores what")
  eq(last(wow), PREFIX .. "/chores remind on or off: at login and 30 minutes before each reset, the chat names your open tasks. Now: on.")
  eq(wow.chat[#wow.chat - 1], PREFIX .. "Templates for all your characters: /chores save Main saves both lists, /chores load Main adds them on another character, /chores templates lists them, /chores delete Main deletes one.")
  eq(last(wow):find("|", #PREFIX + 1, true), nil, "help texts never use a pipe")
  eq(wow.chat[#wow.chat - 2], PREFIX .. "/chores opens the list, /chores add daily Feed the pet adds a task (or weekly), /chores done daily 2 ticks a task off, /chores remove weekly 1 removes one, /chores list shows both lists in chat.")
  eq(ns.db ~= nil, true)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- Every command in a text with its words: "/chores add daily, /chores done daily 2, /chores list".
local WORDS = { add = true, done = true, remove = true, list = true, daily = true, weekly = true,
  save = true, load = true, templates = true, delete = true, remind = true, on = true, off = true }
local function commands(text)
  local out = {}
  for rest in text:gmatch("/chores([^,%.]*)") do
    local cmd = "/chores"
    for word in rest:gmatch("%S+") do
      if not WORDS[word] and not word:match("^%d+$") then break end
      cmd = cmd .. " " .. word
    end
    out[#out + 1] = cmd
  end
  return table.concat(out, ", ")
end

-- A German client: its language and its own words for the two lists (deDE GlobalStrings of 12.1.5).
local function german(wow, g)
  wow.locale = "deDE"
  DAILY, WEEKLY = "Täglich", "Wöchentlich"
  return boot(wow, g)
end

test("German client: the window in German, the headings are the game's own words", function(wow)
  german(wow)
  wow.slash("/chores")
  local f = ChoreListFrame
  eq(f.title:GetText(), "Chore List")
  eq(f.headings.daily.label:GetText(), "Täglich")
  eq(f.headings.weekly.label:GetText(), "Wöchentlich")
  eq(f.headings.daily.empty:GetText(), "Noch nichts auf dieser Liste.")
  eq(f.headings.daily.info:GetText(), "|cff9d9d9dZurücksetzung in 3h 0m|r")
  eq(f.headings.weekly.info:GetText(), "|cff9d9d9dZurücksetzung in 2d 3h|r")
  eq(f.hint:GetText(), "Neu: /chores add daily oder weekly, dann die Aufgabe.")
  wow.slash("/chores add daily Haustier füttern")
  wow.slash("/chores add daily Post holen")
  f.rows[2].check:Click()
  eq(f.rows[1].label:GetText(), "Haustier füttern", "the task stays as typed")
  eq(f.headings.daily.info:GetText(), "|cff9d9d9d1/2, Zurücksetzung in 3h 0m|r")
end)

test("German client: headings fall back to English when the game has no word", function(wow)
  local ns = german(wow)
  DAILY, WEEKLY = nil, ""
  eq(ns.Heading("daily"), "Daily")
  eq(ns.Heading("weekly"), "Weekly", "an empty one stays English")
  DAILY = { secret = true }
  eq(ns.Heading("daily"), "Daily", "so does anything that is not a text")
  DAILY = "Täglich"
  eq(ns.Heading("daily"), "Täglich")
  eq(ns.GameText("NO_SUCH_STRING", "English"), "English")
end)

test("German client: every answer to a command in German, the commands stay English", function(wow)
  german(wow)
  wow.slash("/chores add daily Haustier füttern")
  eq(last(wow), PREFIX .. "Zu deinen täglichen Aufgaben hinzugefügt: Haustier füttern")
  wow.slash("/chores add weekly Weltboss")
  eq(last(wow), PREFIX .. "Zu deinen wöchentlichen Aufgaben hinzugefügt: Weltboss")
  wow.slash("/chores add weekly weltboss")
  eq(last(wow), PREFIX .. "Diese Aufgabe steht schon auf der Liste.")
  wow.slash("/chores add daily")
  eq(last(wow), PREFIX .. "Schreib die Aufgabe hinter die Liste, zum Beispiel /chores add daily Haustier füttern.")
  wow.slash("/chores done daily 1")
  eq(last(wow), PREFIX .. "Erledigt: Haustier füttern")
  wow.slash("/chores done daily 1")
  eq(last(wow), PREFIX .. "Wieder offen: Haustier füttern")
  wow.slash("/chores done daily 1")
  wow.slash("/chores done daily 5")
  eq(last(wow), PREFIX .. "Diese Aufgabe gibt es nicht. /chores list zeigt die Nummern.")
  local before = #wow.chat
  wow.slash("/chores list")
  eq(wow.chat[before + 1], PREFIX .. "Tägliche Aufgaben: 1 von 1 erledigt.")
  eq(wow.chat[before + 2], PREFIX .. "1. [erledigt] Haustier füttern")
  eq(wow.chat[before + 3], PREFIX .. "Wöchentliche Aufgaben: 0 von 1 erledigt.")
  eq(wow.chat[before + 4], PREFIX .. "1. Weltboss")
  wow.slash("/chores remove weekly 1")
  eq(last(wow), PREFIX .. "Entfernt: Weltboss")
  for i = 1, 31 do wow.slash("/chores add weekly Aufgabe " .. i) end
  eq(last(wow), PREFIX .. "Deine wöchentliche Liste ist voll (30 Aufgaben).")
  for i = 2, 31 do wow.slash("/chores add daily Aufgabe " .. i) end
  eq(last(wow), PREFIX .. "Deine tägliche Liste ist voll (30 Aufgaben).")
  local help2 = PREFIX .. "Vorlagen für alle deine Charaktere: /chores save Main speichert beide Listen, /chores load Main fügt sie bei einem anderen Charakter hinzu, /chores templates zeigt alle, /chores delete Main löscht eine."
  local help = PREFIX .. "/chores öffnet die Liste, /chores add daily Haustier füttern fügt eine Aufgabe hinzu (oder weekly), /chores done daily 2 hakt eine Aufgabe ab, /chores remove weekly 1 entfernt eine, /chores list zeigt beide Listen im Chat."
  local help3 = PREFIX .. "/chores remind on oder off: Beim Einloggen und 30 Minuten vor jeder Zurücksetzung nennt der Chat deine offenen Aufgaben. Jetzt: an."
  wow.slash("/chores hilfe")
  eq(wow.chat[#wow.chat - 2], help)
  eq(wow.chat[#wow.chat - 1], help2)
  eq(last(wow), help3)
  before = #ChoreListCharDB.daily
  wow.slash("/chores hinzufügen täglich Kochen")
  eq(wow.chat[#wow.chat - 2], help, "a German command word is no command word")
  wow.slash("/chores add täglich Kochen")
  eq(wow.chat[#wow.chat - 2], help, "nor is a German list name")
  wow.slash("/chores speichern Main")
  eq(wow.chat[#wow.chat - 1], help2, "nor is a German template command")
  wow.slash("/chores erinnerung aus")
  eq(last(wow), help3, "nor is a German reminder command")
  eq(#ChoreListCharDB.daily, before)
  for _, line in ipairs(wow.chat) do
    eq(line:find("|", #PREFIX + 1, true), nil, "no | in: " .. line)
  end
end)

test("German client: the resets in German, while playing and after being away", function(wow)
  local ns = german(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores add weekly B")
  wow.slash("/chores done daily 1")
  wow.slash("/chores done weekly 1")
  pass(wow, ns, 3 * 3600 + 10)
  eq(last(wow), PREFIX .. "Tägliche Zurücksetzung: Deine täglichen Aufgaben sind wieder offen.")
  pass(wow, ns, 2 * DAY)
  eq(last(wow), PREFIX .. "Wöchentliche Zurücksetzung: Deine wöchentlichen Aufgaben sind wieder offen.")
  eq(texts(ChoreListCharDB.weekly), "- B")
  wow.slash("/chores done daily 1")
  wow.slash("/chores done weekly 1")
  ns = relog(wow, ns, DAY)
  eq(last(wow), PREFIX .. "Die tägliche Zurücksetzung kam, während du weg warst: Deine täglichen Aufgaben sind wieder offen.")
  wow.slash("/chores done daily 1")
  ns = relog(wow, ns, 2 * WEEK)
  eq(last(wow), PREFIX .. "Die wöchentliche Zurücksetzung kam, während du weg warst: Deine wöchentlichen Aufgaben sind wieder offen.")
  eq(texts(ChoreListCharDB.daily), "- A")
  eq(texts(ChoreListCharDB.weekly), "- B")
end)

test("German client: lists, ticks and the window position saved in 1.0 are kept", function(wow)
  ChoreListCharDB = { version = 1, daily = { { text = "Feed the pet", done = true } }, weekly = { { text = "Raid" } },
    due = { daily = wow.now + 3 * 3600 }, last = {}, point = { "TOPLEFT", "TOPLEFT", 100, -50 } }
  german(wow)
  eq(texts(ChoreListCharDB.daily), "x Feed the pet")
  eq(texts(ChoreListCharDB.weekly), "- Raid")
  wow.slash("/chores")
  eq(ChoreListFrame.point[1], "TOPLEFT")
  eq(ChoreListFrame.point[4], 100)
  eq(ChoreListFrame.rows[1].label:GetText(), "|cff9d9d9dFeed the pet|r")
  eq(ChoreListFrame.headings.daily.info:GetText(), "|cff9d9d9d1/1, Zurücksetzung in 3h 0m|r")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
    eq(select(2, key:gsub("/chores", "")), select(2, text:gsub("/chores", "")), "the commands stay: " .. key)
    eq(commands(text), commands(key), "the command words stay: " .. key)
    eq(text:find("|", 1, true), nil, "no | in a German text: " .. key)
  end
  eq(n, 55, "every text on screen has its German one")
end)

test("an English client keeps the English texts and words", function(wow)
  wow.locale = "enUS"
  DAILY, WEEKLY = "Daily", "Weekly"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  wow.slash("/chores")
  eq(ChoreListFrame.headings.daily.label:GetText(), "Daily")
  eq(ChoreListFrame.headings.weekly.label:GetText(), "Weekly")
  eq(ChoreListFrame.headings.daily.info:GetText(), "|cff9d9d9dresets in 3h 0m|r")
  eq(ChoreListFrame.hint:GetText(), "Add with /chores add daily or weekly, then the task.")
  wow.slash("/chores add daily Feed the pet")
  eq(last(wow), PREFIX .. "Added to your daily chores: Feed the pet")
  pass(wow, ns, 3 * 3600 + 10)
  wow.slash("/chores done daily 1")
  eq(last(wow), PREFIX .. "Done: Feed the pet")
end)

-- 1.2: templates ---------------------------------------------------------------------------------------

-- Logs out and in on another character of the same account: ChoreListDB stays, ChoreListCharDB is the
-- other character's own (nil for a new one).
local function switch(wow, ns, player, charDB)
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  wow.player = player
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  ChoreListCharDB = charDB
  wow.fire("PLAYER_LOGIN")
  return ns
end

local function names(store)
  local out = {}
  for i, t in ipairs(store) do out[i] = t.name end
  return table.concat(out, ", ")
end

test("/chores save keeps both lists as a template for the whole account, without ticks", function(wow)
  boot(wow)
  wow.slash("/chores add daily Feed the pet")
  wow.slash("/chores add daily Check the mail")
  wow.slash("/chores add weekly Raid")
  wow.slash("/chores done daily 1")
  wow.slash("/chores save Main")
  eq(last(wow), PREFIX .. "Saved template Main: 2 daily and 1 weekly tasks.")
  local t = ChoreListDB.templates.main
  eq(t.name, "Main")
  eq(table.concat(t.daily, ", "), "Feed the pet, Check the mail")
  eq(table.concat(t.weekly, ", "), "Raid")
  eq(t.from, "Yubi-Silvermoon")
  eq(t.daily[1].done, nil, "texts only")
  eq(texts(ChoreListCharDB.daily), "x Feed the pet, - Check the mail", "the character's own list is untouched")
  eq(ChoreListCharDB.templates, nil, "templates are not in the character's data")
  -- The same name in another case replaces the template.
  wow.slash("/chores remove daily 2")
  wow.slash("/chores save MAIN")
  eq(last(wow), PREFIX .. "Template MAIN replaced: 1 daily and 1 weekly tasks.")
  eq(ChoreListDB.templates.main.name, "MAIN")
  eq(#ChoreListDB.templates.main.daily, 1)
end)

test("/chores load on another character adds the missing tasks and keeps its own", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily Feed the pet")
  wow.slash("/chores add daily Check the mail")
  wow.slash("/chores add weekly Raid")
  wow.slash("/chores save Main")
  ns = switch(wow, ns, "Alt", { daily = { { text = "Fishing", done = true }, { text = "check the MAIL", done = true } } })
  eq(texts(ChoreListCharDB.daily), "x Fishing, x check the MAIL", "the alt's own lists")
  wow.slash("/chores")
  wow.slash("/chores load main")
  eq(last(wow), PREFIX .. "Loaded template Main: 2 new tasks, 1 already on your lists.")
  eq(texts(ChoreListCharDB.daily), "x Fishing, x check the MAIL, - Feed the pet", "nothing removed, nothing unticked")
  eq(texts(ChoreListCharDB.weekly), "- Raid")
  eq(ChoreListFrame.rows[3].label:GetText(), "Feed the pet", "the open window shows the new tasks")
  eq(ChoreListFrame.rows[4].label:GetText(), "Raid")
  -- Loading again adds nothing.
  wow.slash("/chores load Main")
  eq(last(wow), PREFIX .. "Loaded template Main: 0 new tasks, 3 already on your lists.")
  eq(#ChoreListCharDB.daily, 3)
  -- The first character still has its own lists, and its own template.
  local alt = ChoreListCharDB
  ns = switch(wow, ns, "Yubi", { daily = { { text = "Feed the pet" } } })
  eq(texts(ChoreListCharDB.daily), "- Feed the pet")
  eq(#alt.daily, 3)
  eq(ns.SortedTemplates(ChoreListDB)[1].from, "Yubi-Silvermoon")
end)

test("loading onto full lists: what does not fit is counted, what is there is not", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily Task 1")
  wow.slash("/chores add daily Extra A")
  wow.slash("/chores add daily Extra B")
  wow.slash("/chores add weekly Raid")
  wow.slash("/chores save Big")
  local full = {}
  for i = 1, 30 do full[i] = { text = "Task " .. i } end
  switch(wow, ns, "Alt", { daily = full })
  wow.slash("/chores load Big")
  eq(wow.chat[#wow.chat - 1], PREFIX .. "Loaded template Big: 1 new tasks, 1 already on your lists.")
  eq(last(wow), PREFIX .. "2 tasks did not fit: a list holds at most 30 tasks.")
  eq(#ChoreListCharDB.daily, 30)
  eq(texts(ChoreListCharDB.weekly), "- Raid", "the weekly list still got its task")
  local db = ns.Normalize({ daily = { { text = "A" } } })
  eq(select(3, ns.LoadTemplate(db, { daily = { "a", "B" }, weekly = {} })), 0)
  eq(texts(db.daily), "- A, - B")
end)

test("template names: cleaned, cut at 30 characters, any case, by number; empty lists and names refused", function(wow)
  local ns = boot(wow)
  wow.slash("/chores save Main")
  eq(last(wow), PREFIX .. "Both lists are empty: there is nothing to save yet.")
  eq(next(ChoreListDB.templates), nil)
  wow.slash("/chores add weekly Raid")
  wow.slash("/chores save    ")
  eq(last(wow), PREFIX .. "Give the template a name, for example /chores save Main.")
  wow.slash("/chores save |cffff0000Red|r  alt")
  eq(ChoreListDB.templates["cffff0000redr alt"].name, "cffff0000Redr alt", "no escape codes in a name")
  wow.slash("/chores save " .. string.rep("n", 40))
  eq(ChoreListDB.templates[string.rep("n", 30)] ~= nil, true)
  eq(ns.CleanText(string.rep("a", 29) .. "\195\164", ns.MAX_NAME), string.rep("a", 29), "never half a letter")
  wow.slash("/chores save Bank alts")
  -- Sorted by name: Bank alts, cffff0000Redr alt, nnn...
  eq(names(ns.SortedTemplates(ChoreListDB)), "Bank alts, cffff0000Redr alt, " .. string.rep("n", 30))
  eq(select(2, ns.FindTemplate(ChoreListDB, "2")).name, "cffff0000Redr alt")
  eq(select(2, ns.FindTemplate(ChoreListDB, "BANK ALTS")).name, "Bank alts")
  eq(ns.FindTemplate(ChoreListDB, "4"), nil)
  eq(ns.FindTemplate(ChoreListDB, ""), nil)
  wow.slash("/chores load")
  eq(last(wow), PREFIX .. "No such template. /chores templates shows them all.")
  wow.slash("/chores load Nope")
  eq(last(wow), PREFIX .. "No such template. /chores templates shows them all.")
  -- A template called "2" is found by its name before the number.
  wow.slash("/chores save 2")
  eq(select(2, ns.FindTemplate(ChoreListDB, "2")).name, "2")
end)

test("at most 20 templates; replacing one still works when all 20 are there", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  for i = 1, 20 do wow.slash("/chores save T" .. i) end
  wow.slash("/chores save T21")
  eq(last(wow), PREFIX .. "You have 20 templates already. Delete one first with /chores delete.")
  eq(ChoreListDB.templates.t21, nil)
  wow.slash("/chores save t5")
  eq(last(wow), PREFIX .. "Template t5 replaced: 1 daily and 0 weekly tasks.")
  wow.slash("/chores delete T7")
  wow.slash("/chores save T21")
  eq(last(wow), PREFIX .. "Saved template T21: 1 daily and 0 weekly tasks.")
  eq(#ns.SortedTemplates(ChoreListDB), 20)
end)

test("/chores templates lists them with numbers, /chores delete removes one by name or number", function(wow)
  local ns = boot(wow)
  wow.slash("/chores templates")
  eq(last(wow), PREFIX .. "No templates yet. /chores save Main saves both lists as a template.")
  wow.slash("/chores add daily A")
  wow.slash("/chores add weekly B")
  wow.slash("/chores save Main")
  ns = switch(wow, ns, "Alt", { daily = { { text = "C" } } })
  wow.slash("/chores save Alts")
  local before = #wow.chat
  wow.slash("/chores templates")
  eq(#wow.chat, before + 3)
  eq(wow.chat[before + 1], PREFIX .. "Templates for all your characters:")
  eq(wow.chat[before + 2], PREFIX .. "1. Alts: 1 daily, 0 weekly tasks (from Alt-Silvermoon)")
  eq(wow.chat[before + 3], PREFIX .. "2. Main: 1 daily, 1 weekly tasks (from Yubi-Silvermoon)")
  wow.slash("/chores delete 2")
  eq(last(wow), PREFIX .. "Deleted template: Main")
  wow.slash("/chores delete main")
  eq(last(wow), PREFIX .. "No such template. /chores templates shows them all.")
  wow.slash("/chores delete ALTS")
  eq(last(wow), PREFIX .. "Deleted template: Alts")
  eq(next(ChoreListDB.templates), nil)
  eq(texts(ChoreListCharDB.daily), "- C", "deleting a template leaves the lists alone")
end)

test("the character's name in a template: without realm, or none when the game hides it", function(wow)
  local ns = boot(wow)
  eq(ns.CharacterName(), "Yubi-Silvermoon")
  GetRealmName = function() return "" end
  eq(ns.CharacterName(), "Yubi")
  UnitName = function() return { secret = true } end
  eq(ns.CharacterName(), nil)
  wow.slash("/chores add daily A")
  wow.slash("/chores save Main")
  eq(ChoreListDB.templates.main.from, nil)
  local before = #wow.chat
  wow.slash("/chores templates")
  eq(wow.chat[before + 2], PREFIX .. "1. Main: 1 daily, 0 weekly tasks", "no (from ...) without a name")
end)

test("lists from 1.1 are kept; templates start empty and broken ones are repaired", function(wow)
  ChoreListCharDB = { version = 1, daily = { { text = "Feed the pet", done = true } }, weekly = { { text = "Raid" } },
    due = { daily = wow.now + 3 * 3600 }, last = {}, point = { "TOPLEFT", "TOPLEFT", 100, -50 } }
  local ns = boot(wow)
  eq(texts(ChoreListCharDB.daily), "x Feed the pet")
  eq(texts(ChoreListCharDB.weekly), "- Raid")
  eq(ChoreListCharDB.point[3], 100)
  eq(ChoreListDB.version, 1)
  eq(next(ChoreListDB.templates), nil)
  eq(ns.store, ChoreListDB)
  local weekly = {}
  for i = 1, 35 do weekly[i] = "W" .. i end
  local store = ns.NormalizeAccount({ templates = {
    good = { name = "Good", daily = { "A", 5, "  ", "B|r" }, weekly = weekly, from = "Yubi" },
    noname = { daily = { "A" } }, junk = "x", [1] = { name = "  " },
    wrongkey = { name = "Other", daily = "A" },
  } })
  eq(names(ns.SortedTemplates(store)), "Good, Other")
  eq(table.concat(store.templates.good.daily, ", "), "A, Br")
  eq(#store.templates.good.weekly, 30)
  eq(store.templates.other.name, "Other", "kept under its own name")
  eq(#store.templates.other.daily, 0)
  eq(#ns.NormalizeAccount(nil).templates, 0)
end)

test("the window shows how to use templates", function(wow)
  boot(wow)
  wow.slash("/chores")
  eq(ChoreListFrame.templateHint:GetText(), "Templates: /chores save, load or templates.")
  eq(ChoreListFrame.hint:GetText(), "Add with /chores add daily or weekly, then the task.")
end)

test("German client: templates in German, names and tasks as typed", function(wow)
  local ns = german(wow)
  wow.slash("/chores")
  eq(ChoreListFrame.templateHint:GetText(), "Vorlagen: /chores save, load oder templates.")
  wow.slash("/chores templates")
  eq(last(wow), PREFIX .. "Noch keine Vorlagen. /chores save Main speichert beide Listen als Vorlage.")
  wow.slash("/chores save Haupt")
  eq(last(wow), PREFIX .. "Beide Listen sind leer: Es gibt noch nichts zu speichern.")
  wow.slash("/chores save")
  eq(last(wow), PREFIX .. "Gib der Vorlage einen Namen, zum Beispiel /chores save Main.")
  wow.slash("/chores add daily Haustier füttern")
  wow.slash("/chores add weekly Weltboss")
  wow.slash("/chores save Haupt")
  eq(last(wow), PREFIX .. "Vorlage Haupt gespeichert: 1 tägliche und 1 wöchentliche Aufgaben.")
  wow.slash("/chores save haupt")
  eq(last(wow), PREFIX .. "Vorlage haupt ersetzt: 1 tägliche und 1 wöchentliche Aufgaben.")
  local before = #wow.chat
  wow.slash("/chores templates")
  eq(wow.chat[before + 1], PREFIX .. "Vorlagen für alle deine Charaktere:")
  eq(wow.chat[before + 2], PREFIX .. "1. haupt: 1 tägliche, 1 wöchentliche Aufgaben (von Yubi-Silvermoon)")
  local full = {}
  for i = 1, 30 do full[i] = { text = "Aufgabe " .. i } end
  ns = switch(wow, ns, "Alt", { weekly = full })
  wow.slash("/chores load Haupt")
  eq(wow.chat[#wow.chat - 1], PREFIX .. "Vorlage haupt geladen: 1 neue Aufgaben, 0 standen schon auf deinen Listen.")
  eq(last(wow), PREFIX .. "1 Aufgaben passten nicht mehr: Eine Liste fasst höchstens 30 Aufgaben.")
  wow.slash("/chores load Nichts")
  eq(last(wow), PREFIX .. "Diese Vorlage gibt es nicht. /chores templates zeigt alle.")
  for i = 2, 20 do wow.slash("/chores save V" .. i) end
  wow.slash("/chores save V21")
  eq(last(wow), PREFIX .. "Du hast schon 20 Vorlagen. Lösche zuerst eine mit /chores delete.")
  wow.slash("/chores delete haupt")
  eq(last(wow), PREFIX .. "Vorlage gelöscht: haupt")
  for _, line in ipairs(wow.chat) do
    eq(line:find("|", #PREFIX + 1, true), nil, "no | in: " .. line)
  end
end)

-- 1.3: the reminder ------------------------------------------------------------------------------------


test("counts read right: one task, several tasks, both lists, nothing open", function(wow)
  local ns = boot(wow)
  eq(ns.TaskCount("daily", 1), "1 daily task")
  eq(ns.TaskCount("daily", 3), "3 daily tasks")
  eq(ns.TaskCount("weekly", 1), "1 weekly task")
  eq(ns.TaskCount("weekly", 2), "2 weekly tasks")
  eq(ns.OpenText(3, 1), "3 daily tasks and 1 weekly task")
  eq(ns.OpenText(0, 2), "2 weekly tasks")
  eq(ns.OpenText(1, 0), "1 daily task")
  eq(ns.OpenText(0, 0), nil)
  local db = ns.Normalize({ daily = { { text = "A", done = true }, { text = "B" } }, weekly = { { text = "C", done = true } } })
  eq(ns.LoginText(db), "Still open: 1 daily task. /chores opens the list.")
  db.weekly[1].done = false
  eq(ns.LoginText(db), "Still open: 1 daily task and 1 weekly task. /chores opens the list.")
  db.daily[2].done, db.weekly[1].done = true, true
  eq(ns.LoginText(db), nil, "all done")
  eq(ns.LoginText(ns.Normalize({})), nil, "empty lists")
  eq(ns.OpenCount(db.daily), 0)
end)

test("after login the chat names the open tasks once, after the login lines", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores add daily B")
  wow.slash("/chores add daily C")
  wow.slash("/chores add weekly D")
  wow.slash("/chores add weekly E")
  wow.slash("/chores done weekly 2")
  ns = relog(wow, ns, 3600)
  local before = #wow.chat
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  eq(#wow.chat, before, "nothing yet: it waits")
  eq(runTimers(), "5")
  eq(#wow.chat, before + 1)
  eq(last(wow), PREFIX .. "Still open: 3 daily tasks and 1 weekly task. /chores opens the list.")
  -- A loading screen later (both false) says nothing, nor does a second entering.
  eq(enter(wow, false, false), "")
  eq(enter(wow, true, false), "")
  eq(#wow.chat, before + 1)
end)

test("after a reset while logged out the reminder counts the tasks it opened again", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores add daily B")
  wow.slash("/chores add weekly C")
  wow.slash("/chores done daily 1")
  wow.slash("/chores done daily 2")
  wow.slash("/chores done weekly 1")
  ns = relog(wow, ns, 5 * 3600) -- past the daily reset, before the weekly one
  enter(wow, true, false)
  eq(wow.chat[#wow.chat - 1], PREFIX .. "The daily reset came while you were away: your daily chores are open again.")
  eq(last(wow), PREFIX .. "Still open: 2 daily tasks. /chores opens the list.")
end)

test("no reminder when everything is done, the lists are empty, after /reload or a loading screen", function(wow)
  local ns = boot(wow)
  local before = #wow.chat
  enter(wow, true, false)
  eq(#wow.chat, before, "empty lists")
  wow.slash("/chores add daily A")
  wow.slash("/chores done daily 1")
  ns = relog(wow, ns, 60)
  before = #wow.chat
  enter(wow, true, false)
  eq(#wow.chat, before, "all done")
  wow.slash("/chores done daily 1")
  ns = relog(wow, ns, 60)
  enter(wow, false, true)
  eq(#wow.chat, before + 1, "/reload: only the answer to the command")
  ns = relog(wow, ns, 60)
  enter(wow, false, false)
  eq(#wow.chat, before + 1, "a loading screen")
  ns = relog(wow, ns, 60)
  enter(wow, true, false)
  eq(last(wow), PREFIX .. "Still open: 1 daily task. /chores opens the list.")
end)

test("without C_Timer the reminder comes at once; without the event's flags the first entering counts", function(wow)
  local ns = boot(wow, { noCTimer = true })
  wow.slash("/chores add weekly Raid")
  ns = relog(wow, ns, 60)
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  eq(last(wow), PREFIX .. "Still open: 1 weekly task. /chores opens the list.")
  ns = relog(wow, ns, 60)
  local before = #wow.chat
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(#wow.chat, before + 1)
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(#wow.chat, before + 1, "only once")
end)

test("/chores remind off and on, saved for the character, shown in the window and the help", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores")
  eq(ChoreListFrame.remindHint:GetText(), "Reminder on: /chores remind off")
  wow.slash("/chores remind")
  eq(last(wow), PREFIX .. "Reminder on: at login and 30 minutes before each reset, the chat names your open tasks.")
  wow.slash("/chores remind OFF")
  eq(last(wow), PREFIX .. "Reminder off. /chores remind on turns it back on.")
  eq(ChoreListCharDB.remind, false)
  eq(ChoreListFrame.remindHint:GetText(), "Reminder off: /chores remind on", "the open window follows")
  wow.slash("/chores help")
  eq(last(wow), PREFIX .. "/chores remind on or off: at login and 30 minutes before each reset, the chat names your open tasks. Now: off.")
  ns = relog(wow, ns, 60)
  local before = #wow.chat
  enter(wow, true, false)
  pass(wow, ns, 3 * 3600)
  eq(#wow.chat, before, "off: no reminder at login, no warning before the reset")
  eq(ChoreListCharDB.remind, false, "kept over a login")
  wow.slash("/chores remind maybe")
  eq(last(wow), PREFIX .. "Reminder off. /chores remind on turns it back on.", "anything else shows the state")
  wow.slash("/chores remind on")
  eq(ChoreListCharDB.remind, true)
  eq(last(wow), PREFIX .. "Reminder on: at login and 30 minutes before each reset, the chat names your open tasks.")
end)

test("the warning before a reset: within 30 minutes, once per reset, only with open tasks", function(wow)
  local ns = boot(wow)
  local db = ns.Normalize({})
  eq(ns.ShouldWarn(db, "daily", 1000, 1801, 2), false, "too early")
  eq(ns.ShouldWarn(db, "daily", 1000, 1800, 0), false, "nothing open")
  eq(db.warned.daily, nil)
  eq(ns.ShouldWarn(db, "daily", 1000, nil, 2), false, "no reading")
  eq(ns.ShouldWarn(db, "daily", 1000, 0, 2), false)
  eq(ns.ShouldWarn(db, "daily", 1000, 1800, 2), true)
  eq(db.warned.daily, 2800)
  eq(ns.ShouldWarn(db, "daily", 1010, 1791, 2), false, "the same reset read a second late")
  eq(ns.ShouldWarn(db, "weekly", 1010, 1790, 1), true, "the weekly list on its own")
  eq(ns.ShouldWarn(db, "daily", 1000 + DAY, 1800, 2), true, "the next day's reset")
  eq(ns.WarnText("daily", 1800, 2), "Daily reset in 30m. Still open: 2 daily tasks.")
  eq(ns.WarnText("weekly", 600, 1), "Weekly reset in 10m. Still open: 1 weekly task.")
end)

test("while playing: one warning before each reset, none again after /reload", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  wow.slash("/chores add weekly B")
  enter(wow, true, false)
  local before = #wow.chat
  pass(wow, ns, 2 * 3600 + 30 * 60)
  eq(#wow.chat, before + 1)
  eq(last(wow), PREFIX .. "Daily reset in 30m. Still open: 1 daily task.")
  eq(ChoreListCharDB.warned.daily, game.daily)
  ns = relog(wow, ns, 60)
  enter(wow, false, true)
  pass(wow, ns, 20 * 60)
  eq(#wow.chat, before + 1, "no second warning after /reload")
  -- The weekly reset falls on a daily reset: one line for each list.
  pass(wow, ns, 2 * DAY) -- to 9 minutes before the weekly reset
  eq(wow.chat[#wow.chat - 1], PREFIX .. "Daily reset in 30m. Still open: 1 daily task.")
  eq(last(wow), PREFIX .. "Weekly reset in 30m. Still open: 1 weekly task.")
end)

test("logging in shortly before a reset: the login line, no warning right after it", function(wow)
  local ns = boot(wow)
  wow.slash("/chores add daily A")
  ns = relog(wow, ns, 3 * 3600 - 10 * 60) -- ten minutes before the daily reset
  local before = #wow.chat
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  pass(wow, ns, 20) -- the reset check runs before the reminder: no warning while it waits
  eq(#wow.chat, before)
  runTimers()
  pass(wow, ns, 60)
  eq(#wow.chat, before + 1)
  eq(last(wow), PREFIX .. "Still open: 1 daily task. /chores opens the list.")
end)

test("lists and templates from 1.2 are kept, the reminder starts on, broken settings repaired", function(wow)
  ChoreListCharDB = { version = 1, daily = { { text = "Feed the pet", done = true }, { text = "Mail" } }, weekly = { { text = "Raid" } },
    due = { daily = wow.now + 3 * 3600 }, last = {}, point = { "TOPLEFT", "TOPLEFT", 100, -50 } }
  ChoreListDB = { version = 1, templates = { main = { name = "Main", daily = { "Feed the pet" }, weekly = {}, from = "Yubi-Silvermoon" } } }
  local ns = boot(wow)
  eq(texts(ChoreListCharDB.daily), "x Feed the pet, - Mail")
  eq(ChoreListCharDB.point[3], 100)
  eq(ChoreListDB.templates.main.name, "Main")
  eq(ChoreListCharDB.remind, true)
  eq(next(ChoreListCharDB.warned), nil)
  enter(wow, true, false)
  eq(last(wow), PREFIX .. "Still open: 1 daily task and 1 weekly task. /chores opens the list.")
  local db = ns.Normalize({ remind = "no", warned = { daily = "soon", weekly = 5 } })
  eq(db.remind, true, "only a real false turns it off")
  eq(db.warned.daily, nil)
  eq(db.warned.weekly, 5)
  eq(ns.Normalize({ remind = false }).remind, false)
  eq(ns.Normalize({ warned = 7 }).warned.daily, nil)
end)

test("German client: the reminder in German, singular and plural", function(wow)
  local ns = german(wow)
  eq(ns.TaskCount("daily", 1), "1 tägliche Aufgabe")
  eq(ns.TaskCount("daily", 2), "2 tägliche Aufgaben")
  eq(ns.TaskCount("weekly", 1), "1 wöchentliche Aufgabe")
  eq(ns.TaskCount("weekly", 4), "4 wöchentliche Aufgaben")
  wow.slash("/chores add daily Haustier füttern")
  wow.slash("/chores add daily Post holen")
  wow.slash("/chores add weekly Weltboss")
  ns = relog(wow, ns, 60)
  enter(wow, true, false)
  eq(last(wow), PREFIX .. "Noch offen: 2 tägliche Aufgaben und 1 wöchentliche Aufgabe. /chores öffnet die Liste.")
  pass(wow, ns, 2 * 3600 + 30 * 60)
  eq(last(wow), PREFIX .. "Tägliche Zurücksetzung in 30m. Noch offen: 2 tägliche Aufgaben.")
  eq(ns.WarnText("weekly", 1800, 1), "Wöchentliche Zurücksetzung in 30m. Noch offen: 1 wöchentliche Aufgabe.")
  wow.slash("/chores")
  eq(ChoreListFrame.remindHint:GetText(), "Erinnerung an: /chores remind off")
  wow.slash("/chores remind")
  eq(last(wow), PREFIX .. "Erinnerung an: Beim Einloggen und 30 Minuten vor jeder Zurücksetzung nennt der Chat deine offenen Aufgaben.")
  wow.slash("/chores remind off")
  eq(last(wow), PREFIX .. "Erinnerung aus. /chores remind on schaltet sie wieder an.")
  eq(ChoreListFrame.remindHint:GetText(), "Erinnerung aus: /chores remind on")
  for _, line in ipairs(wow.chat) do
    eq(line:find("|", #PREFIX + 1, true), nil, "no | in: " .. line)
  end
end)
