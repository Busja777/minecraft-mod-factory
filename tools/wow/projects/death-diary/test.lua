-- Tests for Death Diary, run by tools/wow/client/run.lua.

-- The stand-in client has no zones, levels or death state; these are the game functions the addon reads.
local STAND_IN = { "GetRealZoneText", "GetSubZoneText", "UnitLevel", "UnitFullName", "UnitIsDeadOrGhost" }
local game

local function client(g)
  game = { zone = "Elwynn Forest", sub = "Goldshire", level = 12, dead = false, fullName = "Yubi", fullRealm = "Silvermoon" }
  for k, v in pairs(g or {}) do game[k] = v end
  GetRealZoneText = function() return game.zone end
  GetSubZoneText = function() return game.sub end
  UnitLevel = function() return game.level end
  UnitFullName = function() return game.fullName, game.fullRealm end
  UnitIsDeadOrGhost = function() return game.dead end
end

local function boot(wow, g, saved)
  client(g)
  DeathDiaryDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "DeathDiary")
  wow.fire("PLAYER_LOGIN")
  return ns
end

-- One death the way the game reports it: dead, then alive again after a release or a resurrection.
local function die(wow, g, alive)
  for k, v in pairs(g or {}) do game[k] = v end
  wow.fire("PLAYER_DEAD")
  wow.clock = wow.clock + 30
  wow.fire(alive or "PLAYER_ALIVE")
end

local function deaths() return DeathDiaryDB.chars["Yubi-Silvermoon"].deaths end
local function lastChat(wow) return wow.chat[#wow.chat] end
local function chatSince(wow, from)
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  return table.concat(out, "\n")
end
local function has(text, part) return text:find(part, 1, true) ~= nil end

local SECRET = { secret = true }

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow)
  die(wow)
  wow.slash("/dd")
  wow.slash("/dd last")
  wow.slash("/dd window")
  wow.slash("/dd quiet on")
  wow.slash("/dd reset")
  wow.slash("/dd note Pulled too much")
  wow.slash("/dd notes")
  wow.slash("/dd note clear")
  wow.slash("/dd stats")
  wow.slash("/dd stats all")
  wow.slash("/dd stats foo")
  wow.slash("/dd reset confirm")
  local allowed = { DeathDiaryDB = true, DeathDiaryFrame = true, SLASH_DEATHDIARY1 = true, SLASH_DEATHDIARY2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("login creates the diary of the character and the settings", function(wow)
  local ns = boot(wow)
  eq(DeathDiaryDB.version, 2, "1.2 saves version 2")
  eq(#deaths(), 0)
  eq(DeathDiaryDB.settings.quiet, false)
  eq(ns.char, DeathDiaryDB.chars["Yubi-Silvermoon"])
  eq(ns.charKey, "Yubi-Silvermoon")
end)

test("a death is noted with zone, sub-zone, level and time, plus one chat line", function(wow)
  boot(wow)
  wow.fire("PLAYER_DEAD")
  local e = deaths()[1]
  eq(#deaths(), 1)
  eq(e.zone, "Elwynn Forest")
  eq(e.sub, "Goldshire")
  eq(e.level, 12)
  eq(e.t, wow.now)
  eq(lastChat(wow), "|cffffd100Death Diary:|r Death 1 noted: Elwynn Forest, Goldshire, level 12.")
end)

test("a second death event for the same death is ignored", function(wow)
  boot(wow)
  wow.fire("PLAYER_DEAD")
  wow.clock = wow.clock + 1
  wow.fire("PLAYER_DEAD")
  eq(#deaths(), 1, "same death")
  wow.clock = wow.clock + 10
  wow.fire("PLAYER_DEAD")
  eq(#deaths(), 2, "a death long after the first one counts even without an alive event")
end)

test("after the player is alive again the next death counts at once", function(wow)
  boot(wow)
  wow.fire("PLAYER_DEAD")
  wow.fire("PLAYER_ALIVE")
  wow.fire("PLAYER_DEAD")
  eq(#deaths(), 2, "after PLAYER_ALIVE")
  wow.fire("PLAYER_UNGHOST")
  wow.fire("PLAYER_DEAD")
  eq(#deaths(), 3, "after PLAYER_UNGHOST")
end)

test("the sub-zone is left out when it is empty or the zone itself", function(wow)
  boot(wow)
  die(wow, { sub = "" })
  die(wow, { sub = "   " })
  die(wow, { sub = "Elwynn Forest" })
  die(wow, { sub = nil })
  for i = 1, 4 do eq(deaths()[i].sub, nil, "death " .. i) end
  eq(lastChat(wow), "|cffffd100Death Diary:|r Death 4 noted: Elwynn Forest, level 12.")
end)

test("secret or missing values are not stored", function(wow)
  local ns = boot(wow)
  die(wow, { zone = SECRET, sub = SECRET, level = SECRET })
  local e = deaths()[1]
  eq(e.zone, nil)
  eq(e.sub, nil)
  eq(e.level, nil)
  eq(lastChat(wow), "|cffffd100Death Diary:|r Death 1 noted: Unknown zone, unknown level.")
  die(wow, { zone = "", sub = "Goldshire", level = 0 })
  eq(deaths()[2].zone, nil)
  eq(deaths()[2].level, nil)
  eq(ns.PlaceText(deaths()[2]), "Unknown zone, Goldshire")
  eq(ns.CleanLevel(-3), nil)
  eq(ns.CleanLevel(0 / 0), nil, "not a number")
  eq(ns.CleanLevel(80.0), 80)
  eq(ns.CleanText(42), nil)
end)

test("missing game functions do not break a death", function(wow)
  boot(wow)
  GetSubZoneText = nil
  UnitLevel = function() error("not available") end
  die(wow)
  eq(deaths()[1].zone, "Elwynn Forest")
  eq(deaths()[1].sub, nil)
  eq(deaths()[1].level, nil)
end)

test("no diary while the name is secret, it starts once the name is known", function(wow)
  wow.player = SECRET
  local ns = boot(wow, { fullName = SECRET })
  eq(ns.char, nil)
  wow.fire("PLAYER_DEAD")
  eq(DeathDiaryDB.chars["Yubi-Silvermoon"], nil)
  eq(#wow.chat, 0)
  wow.player = "Yubi"
  wow.clock = wow.clock + 30
  wow.fire("PLAYER_DEAD")
  eq(#deaths(), 1)
end)

test("the realm comes from UnitFullName when GetRealmName has none", function(wow)
  wow.realm = ""
  local ns = boot(wow, { fullRealm = "ArgentDawn" })
  eq(ns.charKey, "Yubi-ArgentDawn")
  eq(ns.MakeCharKey("Yubi", nil), nil)
  eq(ns.MakeCharKey("", "Silvermoon"), nil)
  eq(ns.MakeCharKey(SECRET, "Silvermoon"), nil)
end)

test("each character has its own diary in the one saved table", function(wow)
  local saved = { chars = { ["Ohm-Silvermoon"] = { deaths = { { zone = "Durotar", level = 5, t = 1 } } } } }
  local ns = boot(wow, nil, saved)
  die(wow)
  eq(#deaths(), 1)
  eq(#DeathDiaryDB.chars["Ohm-Silvermoon"].deaths, 1, "the other character is untouched")
  eq(ns.SummaryLines(ns.Deaths())[1], "Deaths noted for this character: 1.")
end)

test("only the newest 500 deaths are kept", function(wow)
  local ns = boot(wow)
  local list = {}
  for i = 1, 503 do ns.Push(list, { t = i }) end
  eq(#list, 500)
  eq(list[1].t, 4, "the oldest go first")
  eq(list[500].t, 503)
  local small = {}
  for i = 1, 4 do ns.Push(small, { t = i }, 3) end
  eq(#small, 3)
  eq(small[1].t, 2)
end)

test("deaths per zone: most first, then by name, unknown zones together", function(wow)
  local ns = boot(wow)
  local rows = ns.ByZone({ { zone = "B" }, { zone = "A" }, { zone = "C" }, { zone = "C" }, {}, { zone = "A" } })
  eq(#rows, 4)
  eq(rows[1].name, "A"); eq(rows[1].count, 2)
  eq(rows[2].name, "C"); eq(rows[2].count, 2)
  eq(rows[3].name, "B")
  eq(rows[4].name, "Unknown zone"); eq(rows[4].count, 1)
  eq(#ns.ByZone({}), 0)
end)

test("deaths per level bracket of 10", function(wow)
  local ns = boot(wow)
  eq(ns.BracketStart(1), 1)
  eq(ns.BracketStart(10), 1)
  eq(ns.BracketStart(11), 11)
  eq(ns.BracketStart(80), 71)
  eq(ns.BracketStart(90), 81)
  local rows, unknown = ns.ByBracket({ { level = 45 }, { level = 3 }, { level = 10 }, { level = 41 }, {}, { level = 90 } })
  eq(#rows, 3)
  eq(rows[1].from, 1); eq(rows[1].to, 10); eq(rows[1].count, 2)
  eq(rows[2].from, 41); eq(rows[2].to, 50); eq(rows[2].count, 2)
  eq(rows[3].from, 81); eq(rows[3].count, 1)
  eq(unknown, 1)
end)

test("/dd shows the summary of this character and the commands", function(wow)
  boot(wow)
  local from = #wow.chat
  wow.slash("/dd")
  eq(has(chatSince(wow, from), "No deaths noted for this character yet."), true)
  die(wow, { level = 12 })
  die(wow, { level = 15, zone = "Westfall", sub = "Sentinel Hill" })
  die(wow, { level = 21, zone = "Westfall", sub = "" })
  die(wow, { level = SECRET, zone = "Duskwood" })
  from = #wow.chat
  wow.slash("/deathdiary")
  local out = chatSince(wow, from)
  eq(has(out, "Deaths noted for this character: 4."), true, out)
  eq(has(out, "Top zones: Westfall (2), Duskwood (1), Elwynn Forest (1)."), true, out)
  eq(has(out, "By level: Levels 1-10: 0"), false, "empty brackets are not listed")
  eq(has(out, "By level: Levels 11-20: 2, Levels 21-30: 1, unknown level: 1."), true, out)
  eq(has(out, "/dd last lists your last 10 deaths"), true)
end)

test("the summary lists at most five zones", function(wow)
  local ns = boot(wow)
  local list = {}
  for i = 1, 7 do list[i] = { zone = "Zone " .. i, level = 1 } end
  local lines = ns.SummaryLines(list)
  eq(lines[2], "Top zones: Zone 1 (1), Zone 2 (1), Zone 3 (1), Zone 4 (1), Zone 5 (1).")
end)

test("/dd last lists the last 10 deaths, newest first", function(wow)
  local ns = boot(wow)
  local from = #wow.chat
  wow.slash("/dd last")
  eq(lastChat(wow), "|cffffd100Death Diary:|r No deaths noted for this character yet.")
  for i = 1, 12 do
    wow.now = wow.now + 60
    die(wow, { level = i })
  end
  from = #wow.chat
  wow.slash("/dd LAST")
  eq(#wow.chat - from, 11, "header and ten deaths")
  eq(wow.chat[from + 1], "|cffffd100Death Diary:|r Your last 10 deaths, newest first:")
  eq(has(wow.chat[from + 2], "level 12"), true, wow.chat[from + 2])
  eq(has(wow.chat[from + 11], "level 3"), true, wow.chat[from + 11])
  eq(ns.EntryText(deaths()[1]), date("%b %d %H:%M", deaths()[1].t) .. ": Elwynn Forest, Goldshire, level 1")
  eq(ns.WhenText(nil), "unknown time")
  eq(#ns.Last({ 1, 2, 3 }, 10), 3)
  eq(ns.Last({ 1, 2, 3 }, 2)[1], 3)
end)

test("/dd reset needs confirm and clears only this character", function(wow)
  local saved = { chars = { ["Ohm-Silvermoon"] = { deaths = { { zone = "Durotar" } } } } }
  boot(wow, nil, saved)
  die(wow)
  die(wow)
  wow.slash("/dd reset")
  eq(#deaths(), 2, "not without confirm")
  eq(lastChat(wow), "|cffffd100Death Diary:|r This clears all 2 deaths of this character. Type /dd reset confirm to do it.")
  wow.slash("/dd reset now")
  eq(#deaths(), 2)
  wow.slash("/dd reset confirm")
  eq(#deaths(), 0)
  eq(#DeathDiaryDB.chars["Ohm-Silvermoon"].deaths, 1)
  die(wow)
  eq(#deaths(), 1, "the diary keeps noting after a reset")
end)

test("/dd quiet switches the chat note off and on and is saved", function(wow)
  boot(wow)
  wow.slash("/dd quiet on")
  eq(DeathDiaryDB.settings.quiet, true)
  eq(lastChat(wow), "|cffffd100Death Diary:|r No note in chat after a death.")
  local from = #wow.chat
  die(wow)
  eq(#wow.chat, from, "no chat line")
  eq(#deaths(), 1, "still noted")
  wow.slash("/dd quiet maybe")
  eq(lastChat(wow), "|cffffd100Death Diary:|r Use /dd quiet on or /dd quiet off.")
  eq(DeathDiaryDB.settings.quiet, true)
  wow.slash("/dd quiet")
  eq(lastChat(wow), "|cffffd100Death Diary:|r No note in chat after a death.")
  wow.slash("/dd quiet off")
  eq(DeathDiaryDB.settings.quiet, false)
  die(wow)
  eq(has(lastChat(wow), "Death 2 noted"), true)
end)

test("saved settings and deaths survive a reload", function(wow)
  local saved = { version = 1, settings = { quiet = true }, chars = { ["Yubi-Silvermoon"] = { deaths = { { zone = "Durotar", level = 5, t = 1 } } } } }
  boot(wow, nil, saved)
  local from = #wow.chat
  die(wow)
  eq(#wow.chat, from, "still quiet")
  eq(#deaths(), 2)
  eq(deaths()[1].zone, "Durotar")
end)

test("logging in while dead does not note the same death again", function(wow)
  boot(wow, { dead = true })
  wow.fire("PLAYER_DEAD")
  eq(#deaths(), 0)
  wow.fire("PLAYER_UNGHOST")
  die(wow)
  eq(#deaths(), 1)
end)

test("a secret dead state at login is ignored", function(wow)
  boot(wow, { dead = SECRET })
  wow.fire("PLAYER_DEAD")
  eq(#deaths(), 1)
end)

test("events before login change nothing", function(wow)
  client()
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_DEAD")
  wow.slash("/dd")
  eq(DeathDiaryDB, nil)
  eq(#wow.chat, 0)
end)

test("the window shows zones, level brackets and the last death", function(wow)
  local ns = boot(wow)
  die(wow, { level = 12 })
  die(wow, { level = 25, zone = "Westfall", sub = "" })
  wow.slash("/dd window")
  local f = DeathDiaryFrame
  eq(f:IsShown(), true)
  eq(f.zones.rows[1].left:GetText(), "Elwynn Forest")
  eq(f.zones.rows[1].right:GetText(), "1")
  eq(f.zones.rows[3].left:GetText(), "")
  eq(f.levels.rows[1].left:GetText(), "11-20")
  eq(f.levels.rows[2].left:GetText(), "21-30")
  eq(f.total:GetText(), "Deaths: 2")
  eq(has(f.last:GetText(), "Last: "), true)
  eq(has(f.last:GetText(), "Westfall, level 25"), true, f.last:GetText())
  die(wow, { level = 26, zone = "Westfall" })
  eq(f.zones.rows[1].left:GetText(), "Westfall", "refreshed after a death")
  eq(f.zones.rows[1].right:GetText(), "2")
  wow.slash("/dd window")
  eq(f:IsShown(), false)
  wow.slash("/dd reset confirm")
  wow.slash("/dd window")
  eq(f.last:GetText(), "No deaths noted for this character yet.")
  eq(ns.WindowData({}).total, 0)
end)

test("the window folds zones beyond its rows into one line", function(wow)
  local ns = boot(wow)
  local list = {}
  for i = 1, 12 do list[i] = { zone = string.format("Zone %02d", i) } end
  local data = ns.WindowData(list)
  eq(#data.zones, 10)
  eq(data.zones[9][1], "Zone 09")
  eq(data.zones[10][1], "3 other zones")
  eq(data.zones[10][2], 3)
  eq(data.levels[1][1], "Unknown")
  eq(data.levels[1][2], 12)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

local P = "|cffffd100Death Diary:|r "

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- A German client: its language and the words it has for the window (GlobalStrings). The stand-in
-- client has none; zone names come from GetRealZoneText in the client's language.
local function germanClient(wow)
  wow.locale = "deDE"
  ZONE, LEVEL, UNKNOWN = "Zone", "Stufe", "Unbekannt"
end

local GERMAN = { zone = "Wald von Elwynn", sub = "Goldhain" }

test("window headings and the unknown row come from the game, English when the client has none", function(wow)
  local ns = boot(wow)
  eq(ns.GameText("LEVEL", "Level"), "Level")
  eq(ns.WindowData({ {} }).levels[1][1], "Unknown")
  germanClient(wow)
  eq(ns.GameText("LEVEL", "Level"), "Stufe")
  eq(ns.WindowData({ {} }).levels[1][1], "Unbekannt")
  UNKNOWN = ""
  eq(ns.WindowData({ {} }).levels[1][1], "Unknown", "an empty one stays English")
  LEVEL = { secret = true }
  eq(ns.GameText("LEVEL", "Level"), "Level", "so does anything that is not a text")
end)

test("German client: the note after a death, the summary and the help in German", function(wow)
  germanClient(wow)
  boot(wow, GERMAN)
  wow.slash("/dd")
  eq(wow.chat[1], P .. "Für diesen Charakter sind noch keine Tode notiert.")
  eq(wow.chat[2], P .. "/dd last zeigt deine letzten 10 Tode, /dd window öffnet das Fenster, /dd quiet on oder off schaltet die Notiz nach einem Tod aus oder ein, /dd reset confirm leert das Tagebuch dieses Charakters.")
  eq(wow.chat[3], P .. "/dd note <Text> schreibt deine eigene Notiz zu deinem letzten Tod, /dd notes zeigt deine Tode mit Notiz, /dd note clear entfernt die Notiz.")
  eq(wow.chat[4], P .. "/dd stats zeigt die Statistik dieses Charakters, /dd stats all eine Zeile für jeden Charakter deines Accounts.")
  die(wow)
  eq(wow.chat[5], P .. "Tod 1 notiert: Wald von Elwynn, Goldhain, Stufe 12.")
  die(wow, { level = 15, zone = "Westfall", sub = "Späherkuppe" })
  die(wow, { level = 21, zone = "Westfall", sub = "" })
  die(wow, { level = SECRET, zone = "", sub = "" })
  eq(wow.chat[8], P .. "Tod 4 notiert: Unbekannte Zone, Stufe unbekannt.")
  wow.chat = {}
  wow.slash("/dd")
  eq(wow.chat[1], P .. "Notierte Tode dieses Charakters: 4.")
  eq(wow.chat[2], P .. "Häufigste Zonen: Westfall (2), Unbekannte Zone (1), Wald von Elwynn (1).")
  eq(wow.chat[3], P .. "Nach Stufe: Stufe 11-20: 2, Stufe 21-30: 1, Stufe unbekannt: 1.")
end)

test("German client: last deaths, quiet and reset in German, the command words stay English", function(wow)
  germanClient(wow)
  local ns = boot(wow, GERMAN)
  wow.slash("/dd last")
  eq(wow.chat[1], P .. "Für diesen Charakter sind noch keine Tode notiert.")
  die(wow)
  wow.chat = {}
  wow.slash("/dd last")
  eq(wow.chat[1], P .. "Deine letzten 1 Tode, neueste zuerst:")
  eq(wow.chat[2], P .. date("%d.%m. %H:%M", deaths()[1].t) .. ": Wald von Elwynn, Goldhain, Stufe 12")
  eq(ns.WhenText(nil), "Zeit unbekannt")
  eq(ns.WhenText(0), date("%d.%m. %H:%M", 0), "dates the German way")
  wow.slash("/dd quiet on")
  eq(wow.chat[3], P .. "Keine Notiz im Chat nach einem Tod.")
  eq(DeathDiaryDB.settings.quiet, true)
  wow.slash("/dd quiet an")
  eq(wow.chat[4], P .. "Nutze /dd quiet on oder /dd quiet off.", "German command words are not commands")
  wow.slash("/dd quiet off")
  eq(wow.chat[5], P .. "Eine Notiz im Chat nach jedem Tod.")
  wow.slash("/dd reset")
  eq(wow.chat[6], P .. "Damit löschst du alle 1 Tode dieses Charakters. Gib /dd reset confirm ein, um es zu tun.")
  wow.slash("/dd reset bestätigen")
  eq(#deaths(), 1)
  wow.slash("/dd reset confirm")
  eq(wow.chat[8], P .. "Das Tagebuch dieses Charakters ist jetzt leer.")
  eq(#deaths(), 0)
end)

test("German client: the window in German with the game's words", function(wow)
  germanClient(wow)
  local ns = boot(wow, GERMAN)
  wow.slash("/dd window")
  local f = DeathDiaryFrame
  eq(f.title:GetText(), "Death Diary")
  eq(f.zones.head:GetText(), "Zone")
  eq(f.levels.head:GetText(), "Stufe")
  eq(f.total:GetText(), "Tode: 0")
  eq(f.last:GetText(), "Für diesen Charakter sind noch keine Tode notiert.")
  die(wow, { level = SECRET })
  die(wow, { level = 25, zone = "Westfall", sub = "" })
  eq(f.levels.rows[1].left:GetText(), "21-30")
  eq(f.levels.rows[2].left:GetText(), "Unbekannt")
  eq(f.total:GetText(), "Tode: 2")
  eq(f.last:GetText(), "Zuletzt: " .. date("%d.%m. %H:%M", deaths()[2].t) .. ": Westfall, Stufe 25")
  local list = {}
  for i = 1, 12 do list[i] = { zone = string.format("Zone %02d", i) } end
  eq(ns.WindowData(list).zones[10][1], "3 weitere Zonen")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    if not key:find("%H", 1, true) then eq(placeholders(text), placeholders(key), key) end
  end
  eq(n, 48, "every text on screen has its German one (27 in 1.1, 8 more for notes in 1.2, 13 for statistics in 1.3)")
  eq(ns.L["%b %d %H:%M"], "%d.%m. %H:%M", "dates the German way")
end)

test("an English client keeps the English texts and the game's English words", function(wow)
  wow.locale = "enUS"
  ZONE, LEVEL, UNKNOWN = "Zone", "Level", "Unknown"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  die(wow, { level = SECRET })
  eq(wow.chat[1], P .. "Death 1 noted: Elwynn Forest, Goldshire, unknown level.")
  wow.slash("/dd window")
  eq(DeathDiaryFrame.zones.head:GetText(), "Zone")
  eq(DeathDiaryFrame.levels.head:GetText(), "Level")
  eq(DeathDiaryFrame.levels.rows[1].left:GetText(), "Unknown")
  eq(DeathDiaryFrame.total:GetText(), "Deaths: 1")
end)

-- 1.2: your own note on a death -------------------------------------------------------------------------

test("/dd note puts your own note on the newest death and keeps its capitals", function(wow)
  boot(wow)
  die(wow, { level = 12 })
  die(wow, { level = 13, zone = "Westfall", sub = "" })
  wow.slash("/dd note Pulled TWO packs at once")
  eq(deaths()[2].note, "Pulled TWO packs at once")
  eq(deaths()[1].note, nil, "only the newest death")
  eq(lastChat(wow), P .. "Note saved on your last death: Pulled TWO packs at once")
  wow.slash("/dd NOTE")
  eq(lastChat(wow), P .. "Note on your last death: Pulled TWO packs at once")
  wow.slash("/dd note  forgot   the potion ")
  eq(deaths()[2].note, "forgot the potion", "a new note replaces the old one, spaces tidied")
  die(wow, { level = 14 })
  wow.slash("/dd note")
  eq(lastChat(wow), P .. "Your last death has no note yet. Type /dd note and your text, for example /dd note pulled two packs.")
  eq(deaths()[2].note, "forgot the potion", "an older note stays when a new death comes")
end)

test("/dd note clear removes the note, /dd note without deaths says so", function(wow)
  boot(wow)
  wow.slash("/dd note too greedy")
  eq(lastChat(wow), P .. "No deaths noted for this character yet.")
  eq(#deaths(), 0, "a note never makes a death")
  die(wow)
  wow.slash("/dd note too greedy")
  wow.slash("/dd note CLEAR")
  eq(deaths()[1].note, nil)
  eq(lastChat(wow), P .. "The note on your last death is removed.")
  wow.slash("/dd note clear the room first")
  eq(deaths()[1].note, "clear the room first", "clear with more words is a note")
  wow.slash("/dd note |||")
  eq(lastChat(wow), P .. "Your last death has no note yet. Type /dd note and your text, for example /dd note pulled two packs.")
  eq(deaths()[1].note, "clear the room first", "a note of nothing changes nothing")
end)

test("notes are cleaned: no game codes, no control characters, at most 80 characters", function(wow)
  local ns = boot(wow)
  eq(ns.CleanNote("|cffff0000red|r |Hitem:1|h[x]|h"), "cffff0000redr Hitem:1h[x]h", "no | so no colour or link codes")
  eq(ns.CleanNote("a\tb\nc\0d"), "a b c d")
  eq(ns.CleanNote("   "), nil)
  eq(ns.CleanNote(""), nil)
  eq(ns.CleanNote(SECRET), nil)
  eq(ns.CleanNote(42), nil)
  eq(ns.CleanNote(nil), nil)
  local long = string.rep("x", 100)
  eq(#ns.CleanNote(long), 80)
  local umlauts = string.rep("ä", 90) -- two bytes each
  local cut = ns.CleanNote(umlauts)
  eq(#cut, 160, "80 characters, not 80 bytes")
  eq(cut, string.rep("ä", 80), "no umlaut cut in half")
  eq(ns.CleanNote(string.rep("a", 79) .. " bcd"), string.rep("a", 79), "no space left at the end")
end)

test("/dd last and the window show the note behind the death", function(wow)
  local ns = boot(wow)
  die(wow, { level = 12 })
  die(wow, { level = 25, zone = "Westfall", sub = "" })
  wow.slash("/dd note dragged a mob")
  local from = #wow.chat
  wow.slash("/dd last")
  eq(wow.chat[from + 2], P .. date("%b %d %H:%M", deaths()[2].t) .. ': Westfall, level 25 - "dragged a mob"')
  eq(wow.chat[from + 3], P .. date("%b %d %H:%M", deaths()[1].t) .. ": Elwynn Forest, Goldshire, level 12", "no note, no quotes")
  wow.slash("/dd window")
  eq(DeathDiaryFrame.last:GetText(), "Last: " .. date("%b %d %H:%M", deaths()[2].t) .. ': Westfall, level 25 - "dragged a mob"')
  wow.slash("/dd note clear")
  eq(DeathDiaryFrame.last:GetText(), "Last: " .. date("%b %d %H:%M", deaths()[2].t) .. ": Westfall, level 25", "window refreshed")
  wow.slash("/dd note new note")
  eq(has(DeathDiaryFrame.last:GetText(), '"new note"'), true, "refreshed after a new note")
  eq(ns.EntryNoteText({ zone = "Durotar", level = 3, note = "" }), "unknown time: Durotar, level 3", "an empty note is no note")
end)

test("/dd notes lists the deaths with a note, newest first", function(wow)
  local ns = boot(wow)
  wow.slash("/dd notes")
  eq(lastChat(wow), P .. "None of your deaths has a note yet. /dd note <text> adds one to your last death.")
  for i = 1, 14 do
    die(wow, { level = i })
    if i ~= 5 then wow.slash("/dd note number " .. i) end
  end
  local from = #wow.chat
  wow.slash("/dd notes")
  eq(wow.chat[from + 1], P .. "Your last 10 deaths with a note, newest first (13 in all):")
  eq(#wow.chat - from, 11)
  eq(has(wow.chat[from + 2], '"number 14"'), true, wow.chat[from + 2])
  eq(has(wow.chat[from + 11], '"number 4"'), true, "death 5 has none, so it is skipped")
  eq(#ns.WithNotes({ { note = "a" }, {}, { note = "b" } }, 10), 2)
  eq(ns.WithNotes({ { note = "a" }, {}, { note = "b" } }, 1)[1].note, "b")
  eq(ns.NoteCount({ { note = "a" }, { note = 5 }, {} }), 1)
end)

test("notes stay with their death: the 500 cap, reset and other characters", function(wow)
  local saved = { chars = { ["Ohm-Silvermoon"] = { deaths = { { zone = "Durotar", note = "my alt" } } } } }
  local ns = boot(wow, nil, saved)
  die(wow)
  wow.slash("/dd note main")
  eq(DeathDiaryDB.chars["Ohm-Silvermoon"].deaths[1].note, "my alt", "the other character's note is untouched")
  local list = { { t = 1, note = "oldest" } }
  for i = 2, 501 do ns.Push(list, { t = i }) end
  eq(ns.NoteCount(list), 0, "a note goes with its death")
  wow.slash("/dd reset confirm")
  wow.slash("/dd notes")
  eq(lastChat(wow), P .. "None of your deaths has a note yet. /dd note <text> adds one to your last death.")
  eq(ns.SetNote({}, "x"), nil)
end)

test("1.1 saved data: diaries, settings and window place are kept, odd notes are dropped", function(wow)
  local saved = {
    version = 1,
    settings = { quiet = true, point = { "TOPLEFT", "TOPLEFT", 40, -60 } },
    chars = {
      ["Yubi-Silvermoon"] = { deaths = { { zone = "Durotar", level = 5, t = 1 }, { zone = "Mulgore", t = 2, note = { "not a text" } } } },
      ["Ohm-Silvermoon"] = { deaths = { { zone = "Tirisfal", note = "  |cffff0000kept|r  " } } },
      ["Broken-Silvermoon"] = "not a table",
    },
  }
  local ns = boot(wow, nil, saved)
  eq(DeathDiaryDB.version, 2)
  eq(#deaths(), 2)
  eq(deaths()[1].zone, "Durotar")
  eq(deaths()[1].level, 5)
  eq(deaths()[2].note, nil, "a note that is not a text is dropped")
  eq(DeathDiaryDB.chars["Ohm-Silvermoon"].deaths[1].note, "cffff0000keptr", "cleaned like a typed note")
  eq(DeathDiaryDB.chars["Broken-Silvermoon"], "not a table", "left alone")
  eq(DeathDiaryDB.settings.quiet, true)
  eq(DeathDiaryDB.settings.point[3], 40)
  wow.slash("/dd note first note")
  eq(deaths()[2].note, "first note", "a 1.1 death takes a note")
  local again = { version = 2, chars = { ["Yubi-Silvermoon"] = { deaths = { { note = "already 1.2" } } } } }
  wow.chat = {}
  ns = boot(wow, nil, again)
  eq(deaths()[1].note, "already 1.2")
end)

test("German client: notes in German, the command words stay English", function(wow)
  germanClient(wow)
  boot(wow, GERMAN)
  wow.slash("/dd notes")
  eq(wow.chat[1], P .. "Noch keiner deiner Tode hat eine Notiz. /dd note <Text> fügt deinem letzten Tod eine hinzu.")
  die(wow)
  wow.chat = {}
  wow.slash("/dd note")
  eq(wow.chat[1], P .. "Dein letzter Tod hat noch keine Notiz. Gib /dd note und deinen Text ein, zum Beispiel /dd note zwei Gruppen gezogen.")
  wow.slash("/dd note Zu gierig gewesen, Trank vergessen")
  eq(wow.chat[2], P .. "Notiz zu deinem letzten Tod gespeichert: Zu gierig gewesen, Trank vergessen")
  wow.slash("/dd note")
  eq(wow.chat[3], P .. "Notiz zu deinem letzten Tod: Zu gierig gewesen, Trank vergessen")
  wow.slash("/dd last")
  eq(wow.chat[5], P .. date("%d.%m. %H:%M", deaths()[1].t) .. ": Wald von Elwynn, Goldhain, Stufe 12 – „Zu gierig gewesen, Trank vergessen“")
  wow.slash("/dd notes")
  eq(wow.chat[6], P .. "Deine letzten 1 Tode mit Notiz, neueste zuerst (insgesamt 1):")
  wow.slash("/dd window")
  eq(DeathDiaryFrame.last:GetText(), "Zuletzt: " .. date("%d.%m. %H:%M", deaths()[1].t) .. ": Wald von Elwynn, Goldhain, Stufe 12 – „Zu gierig gewesen, Trank vergessen“")
  wow.slash("/dd note löschen")
  eq(deaths()[1].note, "löschen", "a German word is a note, not a command")
  wow.slash("/dd note clear")
  eq(wow.chat[#wow.chat], P .. "Die Notiz zu deinem letzten Tod ist entfernt.")
end)

-- 1.3: statistics per character -------------------------------------------------------------------------

local DAY = 86400

test("recent deaths count the last 7 days and skip deaths without a time", function(wow)
  local ns = boot(wow)
  local now = 100 * DAY
  local list = { { t = now - 8 * DAY }, { t = now - 7 * DAY }, { t = now - 7 * DAY + 1 }, { t = now - 60 }, {}, { t = "x" } }
  eq(ns.RecentCount(list, now), 2, "exactly 7 days ago is outside, a second later inside")
  eq(ns.RecentCount(list, now, 10), 4)
  eq(ns.RecentCount({}, now), 0)
  eq(ns.RecentCount(list, nil), nil, "no time, no count")
  eq(ns.RecentCount(list, SECRET), nil, "a secret time is not used")
  eq(ns.RecentCount(list, 0 / 0), nil)
end)

test("the most deadly level bracket, the time span and the share in percent", function(wow)
  local ns = boot(wow)
  eq(ns.TopBracket({}), nil)
  eq(ns.TopBracket({ {}, { zone = "A" } }), nil, "no levels, no bracket")
  local top = ns.TopBracket({ { level = 35 }, { level = 5 }, { level = 31 }, { level = 8 }, {}, {} })
  eq(top.from, 1, "a tie goes to the lower bracket")
  eq(top.to, 10)
  eq(top.count, 2)
  eq(ns.TopBracket({ { level = 5 }, { level = 75 }, { level = 72 } }).from, 71)
  local first, last = ns.TimeSpan({ { t = 30 }, {}, { t = 10 }, { t = 20 } })
  eq(first, 10); eq(last, 30)
  eq(ns.TimeSpan({ {} }), nil)
  eq(ns.Percent(1, 3), 33); eq(ns.Percent(2, 3), 67); eq(ns.Percent(5, 5), 100); eq(ns.Percent(0, 0), 0)
end)

test("/dd stats shows the highlights of this character, not a copy of the summary", function(wow)
  boot(wow)
  wow.slash("/dd stats")
  eq(lastChat(wow), P .. "No deaths noted for this character yet.")
  local now = wow.now
  wow.now = now - 10 * DAY
  die(wow, { level = 12 })
  die(wow, { level = 14, zone = "Westfall", sub = "" })
  wow.now = now - DAY
  die(wow, { level = 15, zone = "Westfall", sub = "" })
  wow.now = now
  die(wow, { level = 23, zone = "Westfall", sub = "" })
  local from = #wow.chat
  wow.slash("/dd STATS")
  eq(#wow.chat - from, 4, chatSince(wow, from))
  eq(wow.chat[from + 1], P .. "Deaths of this character: 4, 2 of them in the last 7 days.")
  eq(wow.chat[from + 2], P .. "Most deadly zone: Westfall, 3 of 4 deaths (75%).")
  eq(wow.chat[from + 3], P .. "Most deadly levels: 11-20, 3 of 4 deaths (75%).")
  eq(wow.chat[from + 4], P .. "Noted from " .. date("%b %d %H:%M", now - 10 * DAY) .. " to " .. date("%b %d %H:%M", now) .. ".")
  eq(has(chatSince(wow, from), "Top zones"), false, "the full zone list stays in /dd")
end)

test("/dd stats leaves out what the diary does not know", function(wow)
  local ns = boot(wow)
  die(wow, { level = SECRET, zone = SECRET })
  deaths()[1].t = nil
  local from = #wow.chat
  wow.slash("/dd stats")
  eq(chatSince(wow, from), P .. "Deaths of this character: 1, 0 of them in the last 7 days.\n"
    .. P .. "Most deadly zone: Unknown zone, 1 of 1 deaths (100%).")
  local lines = ns.StatsLines(deaths(), nil)
  eq(lines[1], "Deaths noted for this character: 1.", "without the time no recent deaths")
  time = function() error("not available") end
  wow.slash("/dd stats")
  eq(wow.chat[#wow.chat - 1], P .. "Deaths noted for this character: 1.")
  time = nil
  wow.slash("/dd stats")
  eq(wow.chat[#wow.chat - 1], P .. "Deaths noted for this character: 1.")
end)

test("/dd stats all shows one line per character, most deaths first", function(wow)
  local now = wow.now
  local saved = { version = 2, chars = {
    ["Ohm-Silvermoon"] = { deaths = { { zone = "Durotar", level = 5, t = now - 30 * DAY }, { zone = "Durotar", t = now - DAY }, { zone = "Barrens", t = now - 2 * DAY } } },
    ["Zed-Argent Dawn"] = { deaths = { { zone = "Tirisfal", t = now - 50 * DAY } } },
    ["Amy-Silvermoon"] = { deaths = { { zone = "Dun Morogh" } } },
    ["Empty-Silvermoon"] = { deaths = {} },
    ["Broken-Silvermoon"] = "not a table",
    ["NoList-Silvermoon"] = { deaths = "x" },
  } }
  boot(wow, nil, saved)
  die(wow)
  die(wow)
  local from = #wow.chat
  wow.slash("/dd stats all")
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  eq(#out, 6, table.concat(out, "\n"))
  eq(out[1], P .. "All characters: 7 deaths, 4 of them in the last 7 days.")
  eq(out[2], P .. "Ohm-Silvermoon: 3 deaths, 2 in the last 7 days, most deadly zone Durotar (2).")
  eq(out[3], P .. "Yubi-Silvermoon: 2 deaths, 2 in the last 7 days, most deadly zone Elwynn Forest (2).")
  eq(out[4], P .. "Amy-Silvermoon: 1 deaths, 0 in the last 7 days, most deadly zone Dun Morogh (1).", "same count: by name")
  eq(out[5], P .. "Zed-Argent Dawn: 1 deaths, 0 in the last 7 days, most deadly zone Tirisfal (1).")
  eq(out[6], P .. "Empty-Silvermoon: no deaths noted.")
  eq(DeathDiaryDB.chars["Broken-Silvermoon"], "not a table", "odd entries are skipped and left alone")
end)

test("/dd stats all on an empty account, without a time, and with many characters", function(wow)
  local ns = boot(wow)
  wow.slash("/dd stats all")
  eq(lastChat(wow), P .. "No deaths noted on this account yet.")
  eq(ns.AccountLines(nil, wow.now)[1], "No deaths noted on this account yet.")
  local chars = {}
  for i = 1, 23 do chars[string.format("Alt%02d-Realm", i)] = { deaths = { { zone = "Z" } } } end
  local lines = ns.AccountLines(chars, nil)
  eq(#lines, 22, "header, 20 characters, the rest in one line")
  eq(lines[1], "All characters: 23 deaths.")
  eq(lines[2], "Alt01-Realm: 1 deaths, most deadly zone Z (1).")
  eq(lines[21], "Alt20-Realm: 1 deaths, most deadly zone Z (1).")
  eq(lines[22], "3 more characters.")
end)

test("/dd stats with another word shows how to use it; stats change nothing saved", function(wow)
  boot(wow)
  die(wow)
  wow.slash("/dd note keep me")
  wow.slash("/dd stats alle")
  eq(lastChat(wow), P .. "Use /dd stats or /dd stats all.")
  wow.slash("/dd stats ALL")
  eq(lastChat(wow), P .. "Yubi-Silvermoon: 1 deaths, 1 in the last 7 days, most deadly zone Elwynn Forest (1).")
  eq(#deaths(), 1)
  eq(deaths()[1].note, "keep me")
  eq(DeathDiaryDB.version, 2, "no new saved data in 1.3")
  local from = #wow.chat
  wow.slash("/dd")
  eq(has(chatSince(wow, from), "/dd stats shows the statistics of this character, /dd stats all one line for each character of your account."), true)
end)

test("1.0 saved data without version or notes works with /dd stats", function(wow)
  local saved = { chars = { ["Yubi-Silvermoon"] = { deaths = { { zone = "Durotar", level = 5, t = wow.now - DAY }, { zone = "Durotar", sub = "Razor Hill", level = 7 } } } } }
  boot(wow, nil, saved)
  local from = #wow.chat
  wow.slash("/dd stats")
  eq(wow.chat[from + 1], P .. "Deaths of this character: 2, 1 of them in the last 7 days.")
  eq(wow.chat[from + 2], P .. "Most deadly zone: Durotar, 2 of 2 deaths (100%).")
  eq(wow.chat[from + 3], P .. "Most deadly levels: 1-10, 2 of 2 deaths (100%).")
  eq(wow.chat[from + 4], P .. "Noted from " .. date("%b %d %H:%M", wow.now - DAY) .. " to " .. date("%b %d %H:%M", wow.now - DAY) .. ".")
end)

test("German client: statistics in German, the command words stay English", function(wow)
  germanClient(wow)
  local saved = { version = 2, chars = { ["Ohm-Silvermoon"] = { deaths = {} } } }
  boot(wow, GERMAN, saved)
  wow.slash("/dd stats")
  eq(lastChat(wow), P .. "Für diesen Charakter sind noch keine Tode notiert.")
  wow.slash("/dd stats all")
  eq(lastChat(wow), P .. "Auf diesem Account sind noch keine Tode notiert.")
  die(wow, { level = 12 })
  die(wow, { level = 25, zone = "Westfall", sub = "" })
  die(wow, { level = 26, zone = "Wald von Elwynn", sub = "Goldhain" })
  wow.chat = {}
  wow.slash("/dd stats")
  eq(wow.chat[1], P .. "Tode dieses Charakters: 3, davon 3 in den letzten 7 Tagen.")
  eq(wow.chat[2], P .. "Tödlichste Zone: Wald von Elwynn, 2 von 3 Toden (67 %).")
  eq(wow.chat[3], P .. "Tödlichste Stufen: 21-30, 2 von 3 Toden (67 %).")
  eq(wow.chat[4], P .. "Notiert vom " .. date("%d.%m. %H:%M", wow.now) .. " bis " .. date("%d.%m. %H:%M", wow.now) .. ".")
  wow.chat = {}
  wow.slash("/dd stats all")
  eq(wow.chat[1], P .. "Alle Charaktere: 3 Tode, davon 3 in den letzten 7 Tagen.")
  eq(wow.chat[2], P .. "Yubi-Silvermoon: 3 Tode, 3 in den letzten 7 Tagen, tödlichste Zone Wald von Elwynn (2).")
  eq(wow.chat[3], P .. "Ohm-Silvermoon: keine Tode notiert.")
  wow.slash("/dd stats alle")
  eq(wow.chat[4], P .. "Nutze /dd stats oder /dd stats all.", "German command words are not commands")
  local ns = boot(wow, GERMAN)
  local chars = {}
  for i = 1, 22 do chars["A" .. i] = { deaths = { { zone = "Z" } } } end
  local lines = ns.AccountLines(chars, nil)
  eq(lines[1], "Alle Charaktere: 22 Tode.")
  eq(lines[2], "A1: 1 Tode, tödlichste Zone Z (1).")
  eq(lines[22], "2 weitere Charaktere.")
end)
