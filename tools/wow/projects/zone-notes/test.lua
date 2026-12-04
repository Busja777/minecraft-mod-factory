-- Tests for Zone Notes, run by tools/wow/client/run.lua.

-- The stand-in client has no maps or zones; these are the game functions the addon reads.
local STAND_IN = { "C_Map", "GetRealZoneText" }
local game

-- Maps of the test world: 37 Elwynn Forest (a zone), 1429 a small cave inside it, 52 Westfall,
-- 125 and 627 two maps called Dalaran.
local MAPS = {
  [37] = { name = "Elwynn Forest", mapType = 3, parentMapID = 13 },
  [1429] = { name = "Fargodeep Mine", mapType = 5, parentMapID = 37 },
  [52] = { name = "Westfall", mapType = 3, parentMapID = 13 },
  [125] = { name = "Dalaran", mapType = 3, parentMapID = 113 },
  [627] = { name = "Dalaran", mapType = 3, parentMapID = 619 },
}

local function client(g)
  game = { map = 37, zone = "Elwynn Forest", calls = 0 }
  for k, v in pairs(g or {}) do game[k] = v end
  C_Map = {
    GetBestMapForUnit = function(unit)
      game.calls = game.calls + 1
      if unit ~= "player" then return nil end
      return game.map
    end,
    GetMapInfo = function(id)
      local m = MAPS[id]
      if not m then return nil end
      return { mapID = id, name = m.name, mapType = m.mapType, parentMapID = m.parentMapID }
    end,
  }
  GetRealZoneText = function() return game.zone end
end

local function boot(wow, g, saved)
  client(g)
  ZoneNotesDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "ZoneNotes")
  wow.fire("PLAYER_LOGIN")
  return ns
end

-- Travel: the game state changes, then the event the game sends on arrival.
local function go(wow, g, event)
  for k, v in pairs(g or {}) do game[k] = v end
  wow.fire(event or "ZONE_CHANGED_NEW_AREA")
end

local P = "|cffffd100Zone Notes:|r "
local SECRET = { secret = true }
local function lastChat(wow) return wow.chat[#wow.chat] end
local function chatSince(wow, from)
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  return out
end
local function has(text, part) return text:find(part, 1, true) ~= nil end
local function notes(key) return ZoneNotesDB.zones[key] and ZoneNotesDB.zones[key].notes end

local ELWYNN = { zones = { [37] = { name = "Elwynn Forest", notes = { { text = "Herbs behind the inn", t = 1 }, { text = "Kobolds in the mine", t = 2 } } } } }
local function copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = copy(v) end
  return out
end

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow)
  wow.fire("PLAYER_ENTERING_WORLD")
  wow.slash("/zn add Herbs behind the inn")
  wow.slash("/zn")
  wow.slash("/zn list")
  wow.slash("/zn all")
  wow.slash("/zn window")
  wow.slash("/zn popup off")
  wow.slash("/zn quiet on")
  wow.slash("/zn remove 1")
  wow.slash("/zonenotes help")
  wow.slash("/zn add Again")
  wow.slash("/zn export")
  wow.slash("/zn export zone")
  wow.slash("/zn import")
  go(wow, { map = 52, zone = "Westfall" })
  local allowed = { ZoneNotesDB = true, ZoneNotesFrame = true, SLASH_ZONENOTES1 = true, SLASH_ZONENOTES2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("login creates the saved table with its settings", function(wow)
  local ns = boot(wow)
  eq(ZoneNotesDB.version, 2, "the saved table of 1.2")
  eq(next(ZoneNotesDB.zones), nil)
  eq(ZoneNotesDB.settings.quiet, false)
  eq(ZoneNotesDB.settings.popup, true)
  eq(ns.db, ZoneNotesDB)
end)

test("a broken saved table is repaired at login", function(wow)
  boot(wow, nil, { zones = "nonsense", settings = 5 })
  eq(type(ZoneNotesDB.zones), "table")
  eq(ZoneNotesDB.settings.popup, true)
end)

test("/zn add saves a note for the zone under its map ID", function(wow)
  boot(wow)
  wow.slash("/zn add Herbs behind the inn")
  eq(lastChat(wow), P .. "Note 1 for Elwynn Forest saved.")
  eq(ZoneNotesDB.zones[37].name, "Elwynn Forest")
  eq(notes(37)[1].text, "Herbs behind the inn")
  eq(notes(37)[1].t, wow.now)
  wow.slash("/zn ADD   Keep   the   Case  ")
  eq(notes(37)[2].text, "Keep the Case", "only the command word is lower-cased, spaces are folded")
end)

test("arrival in a zone with notes prints them and opens the window", function(wow)
  boot(wow, { map = 52, zone = "Westfall" }, copy(ELWYNN))
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(#wow.chat, 0, "Westfall has no notes")
  go(wow, { map = 37, zone = "Elwynn Forest" })
  eq(wow.chat[1], P .. "Your notes for Elwynn Forest:")
  eq(wow.chat[2], P .. "1. Herbs behind the inn")
  eq(wow.chat[3], P .. "2. Kobolds in the mine")
  eq(ZoneNotesFrame:IsShown(), true)
  eq(ZoneNotesFrame.title:GetText(), "Elwynn Forest")
  eq(ZoneNotesFrame.body:GetText(), "1. Herbs behind the inn\n2. Kobolds in the mine")
  go(wow, { map = 52, zone = "Westfall" })
  eq(ZoneNotesFrame:IsShown(), false, "the window closes in a zone without notes")
  eq(#wow.chat, 3)
end)

test("login in a zone with notes shows them once, even when both events fire", function(wow)
  boot(wow, nil, copy(ELWYNN))
  wow.fire("PLAYER_ENTERING_WORLD")
  wow.fire("ZONE_CHANGED_NEW_AREA")
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(#wow.chat, 3, "heading and two notes, once")
  go(wow, { map = 52, zone = "Westfall" })
  go(wow, { map = 37, zone = "Elwynn Forest" })
  eq(#wow.chat, 6, "coming back shows them again")
end)

test("a small map inside a zone counts as the zone", function(wow)
  local ns = boot(wow, { map = 1429, zone = "Elwynn Forest" }, copy(ELWYNN))
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(wow.chat[1], P .. "Your notes for Elwynn Forest:")
  wow.slash("/zn add Cave entrance north")
  eq(#notes(37), 3)
  eq(ZoneNotesDB.zones[1429], nil)
  local info = function(id) return MAPS[id] end
  eq(ns.ZoneOf(37, info, "x"), 37)
  local key, name = ns.ZoneOf(1429, info, "x")
  eq(key, 37); eq(name, "Elwynn Forest")
  local loop = { [1] = { name = "A", mapType = 5, parentMapID = 2 }, [2] = { name = "B", mapType = 5, parentMapID = 1 } }
  key = ns.ZoneOf(1, function(id) return loop[id] end)
  eq(type(key), "number", "a loop of small maps stops")
  key, name = ns.ZoneOf(999, info, "Somewhere")
  eq(key, 999); eq(name, "Somewhere", "unknown map: the game's zone text names it")
end)

test("without a map the zone name is the key, and it moves to the map ID later", function(wow)
  local ns = boot(wow, { map = false, zone = "Stormwind City" })
  wow.slash("/zn add Bank is north")
  eq(notes("Stormwind City")[1].text, "Bank is north")
  game.map = 84
  MAPS[84] = { name = "Stormwind City", mapType = 3, parentMapID = 13 }
  wow.slash("/zn add Auction House east")
  MAPS[84] = nil
  eq(ZoneNotesDB.zones["Stormwind City"], nil, "moved")
  eq(#notes(84), 2)
  eq(notes(84)[1].text, "Bank is north")
  eq(ns.ZoneList(ZoneNotesDB.zones)[1].name, "Stormwind City")
end)

test("a map that turns up after the name does not show the notes twice", function(wow)
  boot(wow, { map = false, zone = "Elwynn Forest" }, copy(ELWYNN))
  ZoneNotesDB.zones["Elwynn Forest"] = ZoneNotesDB.zones[37]
  ZoneNotesDB.zones[37] = nil
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(#wow.chat, 3)
  go(wow, { map = 37 })
  eq(#wow.chat, 3, "same place")
end)

test("two zones with the same name but different maps each show their notes", function(wow)
  local saved = { zones = { [125] = { name = "Dalaran", notes = { { text = "Old one" } } }, [627] = { name = "Dalaran", notes = { { text = "New one" } } } } }
  boot(wow, { map = 125, zone = "Dalaran" }, saved)
  wow.fire("PLAYER_ENTERING_WORLD")
  go(wow, { map = 627 })
  eq(wow.chat[2], P .. "1. Old one")
  eq(wow.chat[4], P .. "1. New one")
end)

test("secret or missing map IDs and names are skipped", function(wow)
  local ns = boot(wow, { map = SECRET, zone = SECRET }, copy(ELWYNN))
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(#wow.chat, 0, "nothing known, nothing shown")
  wow.slash("/zn add Something")
  eq(lastChat(wow), P .. "The game does not tell which zone you are in right now. Try again in a moment.")
  go(wow, { map = SECRET, zone = "Elwynn Forest" })
  eq(#wow.chat, 1, "the name alone does not find notes saved under a map ID")
  game.zone = nil
  wow.slash("/zn list")
  eq(lastChat(wow), P .. "The game does not tell which zone you are in right now. Try again in a moment.")
  eq(ns.CleanMapID(-1), nil)
  eq(ns.CleanMapID(1.5), nil)
  eq(ns.CleanMapID(0 / 0), nil)
  eq(ns.CleanMapID("37"), nil)
  eq(ns.CleanMapID(37), 37)
  MAPS[38] = { name = SECRET, mapType = SECRET, parentMapID = SECRET }
  local key, name = ns.ZoneOf(38, function(id) return MAPS[id] end, "Fallback")
  MAPS[38] = nil
  eq(key, 38); eq(name, "Fallback", "a secret map name falls back to the zone text")
end)

test("missing or failing map functions fall back to the zone text", function(wow)
  boot(wow, { zone = "Westfall" })
  C_Map = nil
  wow.slash("/zn add Farm is safe")
  eq(notes("Westfall")[1].text, "Farm is safe")
  C_Map = { GetBestMapForUnit = function() error("not now") end }
  wow.slash("/zn add Second")
  eq(#notes("Westfall"), 2)
end)

test("notes are cleaned and cut to 200 characters without splitting a letter", function(wow)
  local ns = boot(wow)
  wow.slash("/zn add " .. string.rep("a", 250))
  eq(#notes(37)[1].text, 200)
  eq(lastChat(wow), P .. "Notes are kept to 200 characters, the rest was cut.")
  local s, cut = ns.CleanNote(string.rep("a", 199) .. "ä" .. "bc")
  eq(s, string.rep("a", 199), "the two-byte letter at the edge goes as a whole")
  eq(cut, true)
  eq(ns.CleanNote("|cffff0000red|r and ||pipes"), "cffff0000redr and pipes", "no escape sequences reach the chat")
  eq(ns.CleanNote("   "), nil)
  eq(ns.CleanNote(nil), nil)
  eq(select(2, ns.CleanNote(string.rep("b", 200))), false)
end)

test("/zn add without text and a full zone are refused", function(wow)
  local ns = boot(wow)
  wow.slash("/zn add")
  eq(lastChat(wow), P .. "Type the note after the command: /zn add <text>.")
  eq(ZoneNotesDB.zones[37], nil, "no empty zone is made")
  for i = 1, 10 do wow.slash("/zn add Note " .. i) end
  eq(#notes(37), 10)
  wow.slash("/zn add Eleven")
  eq(#notes(37), 10)
  eq(lastChat(wow), P .. "This zone already has 10 notes. Remove one with /zn remove <number> first.")
  eq(ns.AddNote(ZoneNotesDB.zones, nil, nil, "x"), nil)
end)

test("/zn list and /zn show the notes of this zone, /zn also the commands", function(wow)
  boot(wow, nil, copy(ELWYNN))
  local from = #wow.chat
  wow.slash("/zn list")
  local out = chatSince(wow, from)
  eq(#out, 3)
  eq(out[3], P .. "2. Kobolds in the mine")
  go(wow, { map = 52, zone = "Westfall" })
  from = #wow.chat
  wow.slash("/zn")
  out = chatSince(wow, from)
  eq(out[1], P .. "No notes for Westfall yet. Add one with /zn add <text>.")
  eq(has(out[2], "/zn add <text> notes something for this zone"), true, out[2])
  wow.slash("/zn help")
  eq(has(wow.chat[#wow.chat - 2], "/zn quiet on or off"), true)
  eq(has(wow.chat[#wow.chat - 1], "/zn cat <number> <category>"), true, "the second help line (1.2)")
  eq(has(lastChat(wow), "/zn export"), true, "the third help line (1.3)")
end)

test("/zn remove deletes one note by its number and drops an empty zone", function(wow)
  boot(wow, nil, copy(ELWYNN))
  wow.slash("/zn remove 1")
  eq(lastChat(wow), P .. "Removed: Herbs behind the inn")
  eq(#notes(37), 1)
  eq(notes(37)[1].text, "Kobolds in the mine")
  wow.slash("/zn remove 5")
  eq(lastChat(wow), P .. "Use /zn remove <number> with a number from 1 to 1, see /zn list.")
  wow.slash("/zn remove one")
  wow.slash("/zn remove 0.5")
  eq(#notes(37), 1)
  wow.slash("/zn remove 1")
  eq(ZoneNotesDB.zones[37], nil)
  wow.slash("/zn remove 1")
  eq(lastChat(wow), P .. "No notes for Elwynn Forest yet. Add one with /zn add <text>.")
end)

test("/zn all lists every zone with notes by name", function(wow)
  boot(wow)
  wow.slash("/zn all")
  eq(lastChat(wow), P .. "You have no notes yet. Add one with /zn add <text>.")
  wow.slash("/zn add One")
  wow.slash("/zn add Two")
  go(wow, { map = 52, zone = "Westfall" })
  wow.slash("/zn add Three")
  go(wow, { map = false, zone = "Deeprun Tram" })
  wow.slash("/zn add Four")
  local from = #wow.chat
  wow.slash("/zn all")
  local out = chatSince(wow, from)
  eq(out[1], P .. "Zones with notes: 3")
  eq(out[2], P .. "Deeprun Tram: 1")
  eq(out[3], P .. "Elwynn Forest: 2")
  eq(out[4], P .. "Westfall: 1")
end)

test("/zn quiet switches the chat lines on arrival and is saved", function(wow)
  boot(wow, { map = 52, zone = "Westfall" }, copy(ELWYNN))
  wow.slash("/zn quiet on")
  eq(ZoneNotesDB.settings.quiet, true)
  eq(lastChat(wow), P .. "No chat lines when you enter a zone.")
  local from = #wow.chat
  go(wow, { map = 37, zone = "Elwynn Forest" })
  eq(#wow.chat, from, "no chat lines")
  eq(ZoneNotesFrame:IsShown(), true, "the window still opens")
  wow.slash("/zn quiet maybe")
  eq(lastChat(wow), P .. "Use /zn quiet on or /zn quiet off.")
  wow.slash("/zn quiet")
  eq(lastChat(wow), P .. "No chat lines when you enter a zone.")
  wow.slash("/zn quiet OFF")
  eq(ZoneNotesDB.settings.quiet, false)
  eq(lastChat(wow), P .. "Your notes show in chat when you enter a zone.")
end)

test("/zn popup switches the window on arrival and is saved", function(wow)
  boot(wow, { map = 52, zone = "Westfall" }, copy(ELWYNN))
  wow.slash("/zn popup off")
  eq(ZoneNotesDB.settings.popup, false)
  eq(lastChat(wow), P .. "The notes window stays closed when you enter a zone.")
  go(wow, { map = 37, zone = "Elwynn Forest" })
  eq(ZoneNotesFrame, nil, "no window made")
  eq(has(lastChat(wow), "2. Kobolds"), true, "chat lines still come")
  wow.slash("/zn popup sometimes")
  eq(lastChat(wow), P .. "Use /zn popup on or /zn popup off.")
  wow.slash("/zn popup on")
  eq(lastChat(wow), P .. "The notes window opens when you enter a zone with notes.")
end)

test("/zn window toggles the window, which follows new and removed notes", function(wow)
  local ns = boot(wow, { map = 52, zone = "Westfall" })
  wow.slash("/zn window")
  local f = ZoneNotesFrame
  eq(f:IsShown(), true)
  eq(f.title:GetText(), "Westfall")
  eq(f.body:GetText(), "No notes for this zone yet. Add one with /zn add <text>.")
  wow.slash("/zn add Farm is safe")
  eq(f.body:GetText(), "1. Farm is safe")
  wow.slash("/zn add Gnolls at the mill")
  eq(f.body:GetText(), "1. Farm is safe\n2. Gnolls at the mill")
  wow.slash("/zn remove 1")
  eq(f.body:GetText(), "1. Gnolls at the mill")
  wow.slash("/zn window")
  eq(f:IsShown(), false)
  eq(UISpecialFrames[1], "ZoneNotesFrame", "Escape closes it")
  wow.slash("/zn window")
  f.scripts.OnMouseUp(f, "RightButton")
  eq(f:IsShown(), false, "a right-click dismisses it")
  eq(ns.WindowData(nil, nil).title, "Unknown zone")
end)

test("the window shows only the zone it was opened for", function(wow)
  boot(wow, nil, copy(ELWYNN))
  wow.fire("PLAYER_ENTERING_WORLD")
  local f = ZoneNotesFrame
  ZoneNotesDB.zones[52] = { name = "Westfall", notes = {} }
  game.map, game.zone = 52, "Westfall"
  wow.slash("/zn add Elsewhere")
  eq(f.body:GetText(), "1. Herbs behind the inn\n2. Kobolds in the mine", "a note for another zone does not change it")
end)

test("the window position is saved after dragging", function(wow)
  boot(wow, nil, copy(ELWYNN))
  wow.fire("PLAYER_ENTERING_WORLD")
  local f = ZoneNotesFrame
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -60)
  f.scripts.OnDragStop(f)
  local p = ZoneNotesDB.settings.point
  eq(p[1], "TOPLEFT"); eq(p[2], "TOPLEFT"); eq(p[3], 40); eq(p[4], -60)
end)

test("notes and settings survive a reload and are shared by all characters", function(wow)
  local saved = copy(ELWYNN)
  saved.version, saved.settings = 1, { quiet = true, popup = false }
  wow.player = "Ohm"
  boot(wow, nil, saved)
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(#wow.chat, 0, "still quiet")
  eq(ZoneNotesFrame, nil, "popup still off")
  wow.slash("/zn add From another character")
  eq(#notes(37), 3)
  eq(notes(37)[1].text, "Herbs behind the inn")
end)

test("events and commands before login change nothing", function(wow)
  client()
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_ENTERING_WORLD")
  wow.fire("ZONE_CHANGED_NEW_AREA")
  wow.slash("/zn add Too early")
  eq(ZoneNotesDB, nil)
  eq(#wow.chat, 0)
end)

test("the same zone twice in a row is one arrival, the SamePlace rule", function(wow)
  local ns = boot(wow)
  eq(ns.SamePlace(nil, 37, "Elwynn Forest"), false)
  eq(ns.SamePlace({ key = 37, name = "Elwynn Forest" }, 37, nil), true)
  eq(ns.SamePlace({ key = "Elwynn Forest", name = "Elwynn Forest" }, 37, "Elwynn Forest"), true)
  eq(ns.SamePlace({ key = 125, name = "Dalaran" }, 627, "Dalaran"), false)
  eq(ns.SamePlace({ key = 37, name = "Elwynn Forest" }, 52, "Westfall"), false)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- A German client: its language. Zone names come from the game in German.
local GERMAN = { ["Elwynn Forest"] = "Wald von Elwynn" }
local function germanClient(wow)
  wow.locale = "deDE"
end
-- After boot: the maps of the test world answer with their German names.
local function germanMaps()
  local info = C_Map.GetMapInfo
  C_Map.GetMapInfo = function(id)
    local m = info(id)
    if m then m.name = GERMAN[m.name] or m.name end
    return m
  end
end

test("German client: adding, listing and removing notes in German", function(wow)
  germanClient(wow)
  boot(wow, { zone = "Wald von Elwynn" })
  germanMaps()
  wow.slash("/zn add Kräuter hinter dem Gasthaus")
  eq(lastChat(wow), P .. "Notiz 1 für Wald von Elwynn gespeichert.")
  eq(ZoneNotesDB.zones[37].name, "Wald von Elwynn", "the zone name as the game gives it")
  wow.slash("/zn add")
  eq(lastChat(wow), P .. "Schreib die Notiz hinter den Befehl: /zn add <Text>.")
  wow.slash("/zn add " .. string.rep("a", 250))
  eq(lastChat(wow), P .. "Notizen haben höchstens 200 Zeichen, der Rest wurde abgeschnitten.")
  for i = 3, 10 do wow.slash("/zn add Notiz " .. i) end
  wow.slash("/zn add Elf")
  eq(lastChat(wow), P .. "Diese Zone hat schon 10 Notizen. Lösche zuerst eine mit /zn remove <Nummer>.")
  wow.slash("/zn remove 11")
  eq(lastChat(wow), P .. "Nutze /zn remove <Nummer> mit einer Zahl von 1 bis 10, siehe /zn list.")
  wow.slash("/zn remove 1")
  eq(lastChat(wow), P .. "Gelöscht: Kräuter hinter dem Gasthaus")
  local from = #wow.chat
  wow.slash("/zn list")
  local out = chatSince(wow, from)
  eq(out[1], P .. "Deine Notizen für Wald von Elwynn:")
  eq(out[3], P .. "2. Notiz 3")
  from = #wow.chat
  wow.slash("/zn all")
  out = chatSince(wow, from)
  eq(out[1], P .. "Zonen mit Notizen: 1")
  eq(out[2], P .. "Wald von Elwynn: 9")
end)

test("German client: help, settings and messages in German, the command words stay English", function(wow)
  germanClient(wow)
  boot(wow, { map = 52, zone = "Westfall" })
  germanMaps()
  local from = #wow.chat
  wow.slash("/zn")
  local out = chatSince(wow, from)
  eq(out[1], P .. "Noch keine Notizen für Westfall. Füge eine mit /zn add <Text> hinzu.")
  eq(out[2], P .. "/zn add <Text> notiert etwas für diese Zone, /zn list zeigt ihre Notizen, /zn remove <Nummer> löscht eine, /zn all zeigt alle Zonen mit Notizen, /zn window öffnet das Notizfenster, /zn popup on oder off schaltet das Fenster beim Betreten einer Zone ein oder aus, /zn quiet on oder off schaltet die Chatzeilen beim Betreten aus oder ein.")
  wow.slash("/zn all")
  eq(lastChat(wow), P .. "Du hast noch keine Notizen. Füge eine mit /zn add <Text> hinzu.")
  wow.slash("/zn popup aus")
  eq(lastChat(wow), P .. "Nutze /zn popup on oder /zn popup off.", "German command words are not commands")
  eq(ZoneNotesDB.settings.popup, true)
  wow.slash("/zn popup off")
  eq(lastChat(wow), P .. "Das Notizfenster bleibt geschlossen, wenn du eine Zone betrittst.")
  wow.slash("/zn popup on")
  eq(lastChat(wow), P .. "Das Notizfenster öffnet sich, wenn du eine Zone mit Notizen betrittst.")
  wow.slash("/zn quiet an")
  eq(lastChat(wow), P .. "Nutze /zn quiet on oder /zn quiet off.")
  wow.slash("/zn quiet on")
  eq(lastChat(wow), P .. "Keine Chatzeilen, wenn du eine Zone betrittst.")
  wow.slash("/zn quiet off")
  eq(lastChat(wow), P .. "Deine Notizen erscheinen im Chat, wenn du eine Zone betrittst.")
  from = #wow.chat
  wow.slash("/zn hinzufügen Bauernhof")
  eq(ZoneNotesDB.zones[52], nil, "a German command word adds nothing")
  eq(chatSince(wow, from)[1], P .. "Noch keine Notizen für Westfall. Füge eine mit /zn add <Text> hinzu.")
  game.map, game.zone = SECRET, SECRET
  wow.slash("/zn add Etwas")
  eq(lastChat(wow), P .. "Das Spiel verrät gerade nicht, in welcher Zone du bist. Versuch es gleich noch einmal.")
end)

test("German client: arrival and the window in German", function(wow)
  germanClient(wow)
  local saved = { zones = { [37] = { name = "Elwynn Forest", notes = { { text = "Kräuter hinter dem Gasthaus", t = 1 } } } } }
  local ns = boot(wow, { map = 52, zone = "Westfall" }, saved)
  germanMaps()
  wow.fire("PLAYER_ENTERING_WORLD")
  go(wow, { map = 37, zone = "Wald von Elwynn" })
  eq(wow.chat[1], P .. "Deine Notizen für Wald von Elwynn:", "a name saved in English follows the game's German name")
  eq(wow.chat[2], P .. "1. Kräuter hinter dem Gasthaus")
  local f = ZoneNotesFrame
  eq(f.title:GetText(), "Wald von Elwynn")
  eq(f.body:GetText(), "1. Kräuter hinter dem Gasthaus")
  wow.slash("/zn window")
  go(wow, { map = 52, zone = "Westfall" })
  wow.slash("/zn window")
  eq(f.body:GetText(), "Noch keine Notizen für diese Zone. Füge eine mit /zn add <Text> hinzu.")
  eq(ns.WindowData(nil, nil).title, "Unbekannte Zone")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
    eq(select(2, key:gsub("<", "")), select(2, text:gsub("<", "")), "the hints in brackets stay: " .. key)
  end
  eq(n, 57, "every text on screen has its German one (23 in 1.1, 19 more for the categories in 1.2, 15 for export and import in 1.3)")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enUS"
  local ns = boot(wow, nil, copy(ELWYNN))
  eq(next(ns.L), nil)
  wow.fire("PLAYER_ENTERING_WORLD")
  eq(wow.chat[1], P .. "Your notes for Elwynn Forest:")
  wow.slash("/zn add Third")
  eq(lastChat(wow), P .. "Note 3 for Elwynn Forest saved.")
  wow.slash("/zn quiet on")
  eq(lastChat(wow), P .. "No chat lines when you enter a zone.")
  eq(ns.WindowData(nil, nil).title, "Unknown zone")
end)

-- 1.2: categories --------------------------------------------------------------------------------------

-- Saved data exactly as 1.1 left it: version 1, notes without a category, settings and window place.
local function saved11()
  local saved = copy(ELWYNN)
  saved.version = 1
  saved.zones["Deeprun Tram"] = { name = "Deeprun Tram", notes = { { text = "Bring a snack", t = 3 } } }
  saved.settings = { quiet = false, popup = false, point = { "TOPLEFT", "TOPLEFT", 40, -60 } }
  return saved
end

test("categories: words, labels and the none word", function(wow)
  local ns = boot(wow)
  eq(ns.ParseCategory("danger"), "danger")
  eq(ns.ParseCategory("  DANGER "), "danger", "any case, spaces around")
  eq(ns.ParseCategory("none"), false, "none clears")
  eq(ns.ParseCategory("gefahr"), nil, "the German label is not a command word")
  eq(ns.ParseCategory(""), nil)
  eq(ns.ParseCategory(nil), nil)
  eq(ns.ParseCategory(SECRET), nil)
  eq(ns.CategoryLabel("gather"), "Gathering")
  eq(ns.CategoryLabel("nonsense"), nil)
  eq(ns.CategoryLabel(nil), nil)
  eq(ns.CategoryWords(), "quest (Quest), gather (Gathering), danger (Danger), vendor (Vendor), travel (Travel), treasure (Treasure)")
  for _, cat in ipairs(ns.CATEGORIES) do eq(type(ns.CATEGORY_LABEL[cat]), "string", cat) end
end)

test("saved data of 1.1 is kept and moves to version 2", function(wow)
  local ns = boot(wow, { map = 52, zone = "Westfall" }, saved11())
  eq(ZoneNotesDB.version, 2)
  eq(#notes(37), 2)
  eq(notes(37)[1].text, "Herbs behind the inn")
  eq(notes(37)[1].t, 1)
  eq(notes(37)[1].cat, nil, "old notes have no category")
  eq(notes("Deeprun Tram")[1].text, "Bring a snack", "a name-keyed zone stays")
  eq(ZoneNotesDB.settings.popup, false)
  eq(ZoneNotesDB.settings.point[3], 40)
  go(wow, { map = 37, zone = "Elwynn Forest" })
  eq(lastChat(wow), P .. "2. Kobolds in the mine", "old notes show as before, without a tag")
  local db = { version = 1, zones = { [37] = { name = "X", notes = { { text = "a", cat = "spooky" }, { text = "b", cat = 7 }, { text = "c", cat = "quest" }, "junk" } }, [52] = "junk" } }
  ns.Migrate(db)
  eq(db.zones[37].notes[1].cat, nil, "an unknown category is dropped, the note stays")
  eq(db.zones[37].notes[1].text, "a")
  eq(db.zones[37].notes[2].cat, nil)
  eq(db.zones[37].notes[3].cat, "quest")
  eq(#db.zones[37].notes, 4, "nothing is wiped")
  eq(db.zones[52], "junk")
  eq(ns.Migrate({ zones = 5 }).version, 2)
end)

test("/zn cat sorts a note into a category, none takes it out, and the tag shows everywhere", function(wow)
  boot(wow, nil, copy(ELWYNN))
  wow.slash("/zn cat 2 danger")
  eq(lastChat(wow), P .. "Note 2 is now in the category Danger.")
  eq(notes(37)[2].cat, "danger")
  wow.slash("/zn cat 1 GATHER")
  eq(notes(37)[1].cat, "gather")
  local from = #wow.chat
  wow.slash("/zn list")
  local out = chatSince(wow, from)
  eq(out[2], P .. "1. [Gathering] Herbs behind the inn")
  eq(out[3], P .. "2. [Danger] Kobolds in the mine")
  wow.slash("/zn window")
  eq(ZoneNotesFrame.body:GetText(), "1. [Gathering] Herbs behind the inn\n2. [Danger] Kobolds in the mine")
  wow.slash("/zn cat 1 none")
  eq(lastChat(wow), P .. "Note 1 has no category now.")
  eq(notes(37)[1].cat, nil)
  eq(ZoneNotesFrame.body:GetText(), "1. Herbs behind the inn\n2. [Danger] Kobolds in the mine", "the open window follows")
  wow.slash("/zn remove 1")
  eq(notes(37)[1].cat, "danger", "the category moves with its note")
  go(wow, { map = 52, zone = "Westfall" })
  go(wow, { map = 37, zone = "Elwynn Forest" })
  eq(lastChat(wow), P .. "1. [Danger] Kobolds in the mine", "arrival shows the tag")
end)

test("/zn cat refuses wrong numbers, unknown categories and zones without notes", function(wow)
  local ns = boot(wow, nil, copy(ELWYNN))
  local words = ns.CategoryWords()
  wow.slash("/zn cat")
  eq(lastChat(wow), P .. "Categories: " .. words .. ". Use /zn cat <number> <category>.")
  wow.slash("/zn cat 2")
  eq(lastChat(wow), P .. "Categories: " .. words .. ". Use /zn cat <number> <category>.")
  wow.slash("/zn cat 2 spooky")
  eq(lastChat(wow), P .. "Unknown category. Choose one of: " .. words .. ".")
  wow.slash("/zn cat danger 2")
  eq(lastChat(wow), P .. "Unknown category. Choose one of: " .. words .. ".", "number and word swapped")
  for _, n in ipairs({ "3", "0", "1.5", "one", "-1" }) do
    wow.slash("/zn cat " .. n .. " quest")
    eq(lastChat(wow), P .. "Use /zn cat <number> <category> with a number from 1 to 2, see /zn list.", n)
  end
  wow.slash("/zn cat 1 quest extra")
  eq(has(lastChat(wow), "Categories:"), true, "three words are not a command")
  eq(notes(37)[1].cat, nil, "nothing was set")
  eq(notes(37)[2].cat, nil)
  go(wow, { map = 52, zone = "Westfall" })
  wow.slash("/zn cat 1 quest")
  eq(lastChat(wow), P .. "No notes for Westfall yet. Add one with /zn add <text>.")
  eq(ZoneNotesDB.zones[52], nil, "no empty zone is made")
  game.map, game.zone = SECRET, SECRET
  wow.slash("/zn cat 1 quest")
  eq(lastChat(wow), P .. "The game does not tell which zone you are in right now. Try again in a moment.")
  eq(ns.SetCategory(ZoneNotesDB.zones, nil, nil, 1, "quest"), nil)
end)

test("/zn list <category> shows only that category under the notes' own numbers", function(wow)
  local ns = boot(wow, nil, copy(ELWYNN))
  wow.slash("/zn add Elite patrol on the bridge")
  wow.slash("/zn cat 2 danger")
  wow.slash("/zn cat 3 danger")
  local from = #wow.chat
  wow.slash("/zn list danger")
  local out = chatSince(wow, from)
  eq(#out, 3)
  eq(out[1], P .. "Your Danger notes for Elwynn Forest:")
  eq(out[2], P .. "2. [Danger] Kobolds in the mine")
  eq(out[3], P .. "3. [Danger] Elite patrol on the bridge")
  wow.slash("/zn list vendor")
  eq(lastChat(wow), P .. "No Vendor notes for Elwynn Forest. Set one with /zn cat <number> <category>.")
  wow.slash("/zn list spooky")
  eq(lastChat(wow), P .. "Unknown category. Choose one of: " .. ns.CategoryWords() .. ".")
  wow.slash("/zn list none")
  eq(has(lastChat(wow), "Unknown category."), true, "none is no filter")
  go(wow, { map = 52, zone = "Westfall" })
  wow.slash("/zn list danger")
  eq(lastChat(wow), P .. "No notes for Westfall yet. Add one with /zn add <text>.")
  eq(#ns.NumberedLines({}, "danger"), 0)
end)

test("/zn find lists one category from every zone, by zone name", function(wow)
  boot(wow, { map = 52, zone = "Westfall" }, saved11())
  wow.slash("/zn find travel")
  eq(lastChat(wow), P .. "You have no Travel notes yet. Set one with /zn cat <number> <category>.")
  wow.slash("/zn add Flight master at Sentinel Hill")
  wow.slash("/zn cat 1 travel")
  go(wow, { map = 37, zone = "Elwynn Forest" })
  wow.slash("/zn cat 2 travel")
  go(wow, { map = false, zone = "Deeprun Tram" })
  wow.slash("/zn cat 1 travel")
  local from = #wow.chat
  wow.slash("/zn find TRAVEL")
  local out = chatSince(wow, from)
  eq(#out, 4)
  eq(out[1], P .. "Your Travel notes in every zone: 3")
  eq(out[2], P .. "Deeprun Tram: 1. [Travel] Bring a snack")
  eq(out[3], P .. "Elwynn Forest: 2. [Travel] Kobolds in the mine")
  eq(out[4], P .. "Westfall: 1. [Travel] Flight master at Sentinel Hill")
  wow.slash("/zn find")
  eq(has(lastChat(wow), "Unknown category."), true)
  wow.slash("/zn find none")
  eq(has(lastChat(wow), "Unknown category."), true)
  game.map, game.zone = SECRET, SECRET
  from = #wow.chat
  wow.slash("/zn find travel")
  eq(#chatSince(wow, from), 4, "/zn find works without knowing the zone")
end)

test("categories survive a reload and a zone moving from its name to its map ID", function(wow)
  boot(wow, { map = false, zone = "Stormwind City" })
  wow.slash("/zn add Bank is north")
  wow.slash("/zn cat 1 vendor")
  local saved = ZoneNotesDB
  MAPS[84] = { name = "Stormwind City", mapType = 3, parentMapID = 13 }
  boot(wow, { map = 84, zone = "Stormwind City" }, saved)
  wow.slash("/zn list")
  MAPS[84] = nil
  eq(lastChat(wow), P .. "1. [Vendor] Bank is north")
  eq(notes(84)[1].cat, "vendor")
  eq(ZoneNotesDB.zones["Stormwind City"], nil)
end)

test("German client: categories in German, the category words stay English", function(wow)
  germanClient(wow)
  local ns = boot(wow, { zone = "Wald von Elwynn" }, saved11())
  germanMaps()
  wow.slash("/zn cat 2 danger")
  eq(lastChat(wow), P .. "Notiz 2 gehört jetzt zur Kategorie Gefahr.")
  wow.slash("/zn cat 2 gefahr")
  eq(lastChat(wow), P .. "Unbekannte Kategorie. Wähle eine davon: quest (Quest), gather (Sammeln), danger (Gefahr), vendor (Händler), travel (Reise), treasure (Schatz).")
  eq(notes(37)[2].cat, "danger")
  local from = #wow.chat
  wow.slash("/zn list danger")
  local out = chatSince(wow, from)
  eq(out[1], P .. "Deine Notizen der Kategorie Gefahr für Wald von Elwynn:")
  eq(out[2], P .. "2. [Gefahr] Kobolds in the mine")
  wow.slash("/zn list treasure")
  eq(lastChat(wow), P .. "Keine Notizen der Kategorie Schatz für Wald von Elwynn. Ordne eine mit /zn cat <Nummer> <Kategorie> zu.")
  wow.slash("/zn cat 9 quest")
  eq(lastChat(wow), P .. "Nutze /zn cat <Nummer> <Kategorie> mit einer Zahl von 1 bis 2, siehe /zn list.")
  wow.slash("/zn cat")
  eq(has(lastChat(wow), "Kategorien: quest (Quest), gather (Sammeln)"), true, lastChat(wow))
  wow.slash("/zn cat 2 none")
  eq(lastChat(wow), P .. "Notiz 2 hat jetzt keine Kategorie mehr.")
  wow.slash("/zn find vendor")
  eq(lastChat(wow), P .. "Du hast noch keine Notizen der Kategorie Händler. Ordne eine mit /zn cat <Nummer> <Kategorie> zu.")
  wow.slash("/zn cat 1 gather")
  wow.slash("/zn find gather")
  eq(wow.chat[#wow.chat - 1], P .. "Deine Notizen der Kategorie Sammeln in allen Zonen: 1")
  eq(lastChat(wow), P .. "Wald von Elwynn: 1. [Sammeln] Herbs behind the inn")
  wow.slash("/zn window")
  eq(ZoneNotesFrame.body:GetText(), "1. [Sammeln] Herbs behind the inn\n2. Kobolds in the mine")
  wow.slash("/zn help")
  eq(wow.chat[#wow.chat - 1], P .. "/zn cat <Nummer> <Kategorie> ordnet eine Notiz einer Kategorie zu (" .. ns.CategoryWords() .. "), /zn cat <Nummer> none nimmt sie wieder heraus, /zn list <Kategorie> zeigt nur diese Notizen der Zone, /zn find <Kategorie> zeigt sie aus allen Zonen.")
end)

test("1.2 commands before login change nothing and make no globals", function(wow, installed, before)
  client()
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/zn cat 1 quest")
  wow.slash("/zn find quest")
  wow.slash("/zn list quest")
  eq(ZoneNotesDB, nil)
  eq(#wow.chat, 0)
  boot(wow, nil, copy(ELWYNN))
  wow.slash("/zn cat 1 quest")
  wow.slash("/zn find quest")
  wow.slash("/zn list quest")
  local allowed = { ZoneNotesDB = true, SLASH_ZONENOTES1 = true, SLASH_ZONENOTES2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

-- 1.3: export and import -------------------------------------------------------------------------------

local ELWYNN_TEXT = "ZoneNotes:1;Z,m37,Elwynn Forest;N,-,1,Herbs behind the inn;N,danger,2,Kobolds in the mine;E,2"

-- ELWYNN with a category on the second note, as 1.2 saves it.
local function saved12()
  local saved = copy(ELWYNN)
  saved.version = 2
  saved.zones[37].notes[2].cat = "danger"
  saved.settings = { quiet = false, popup = true }
  return saved
end

-- Pastes text into the import box and presses "Import notes"; returns the chat lines it printed.
local function importText(wow, ns, text)
  wow.slash("/zn import")
  local f = ns.ShareWindow()
  f.box:SetText(text)
  local from = #wow.chat
  f.import:Click()
  return chatSince(wow, from)
end

test("export fields: \\, ; , and | are escaped and come back exactly", function(wow)
  local ns = boot(wow)
  eq(ns.EscapeField([[a\b;c,d|e]]), [[a\bb\sc\cd\pe]])
  eq(ns.UnescapeField([[a\bb\sc\cd\pe]]), [[a\b;c,d|e]])
  for _, s in ipairs({ "", "plain", [[\\]], ";;,,", "\\b", "Kräuter, Erz; Holz", "|cffff0000|r" }) do
    eq(ns.UnescapeField(ns.EscapeField(s)), s, s)
    eq(ns.EscapeField(s):find("[;,|]"), nil, "no separator survives: " .. s)
  end
  eq(ns.UnescapeField([[a\x]]), nil, "unknown escape")
  eq(ns.UnescapeField([[a\]]), nil, "a \\ at the end")
  eq(ns.UnescapeField([[\B]]), nil, "escapes are lower case")
end)

test("the export text: every zone by name, categories, times, and one zone alone", function(wow)
  local ns = boot(wow)
  local zones = saved12().zones
  local text, count, zoneCount = ns.EncodeExport(zones)
  eq(text, ELWYNN_TEXT)
  eq(count, 2); eq(zoneCount, 1)
  zones[52] = { name = "Westfall", notes = { { text = "Farm; mill, and \\ more" } } }
  zones["Deeprun Tram"] = { name = "Deeprun Tram", notes = { { text = "Bring a snack", t = 3, cat = "travel" } } }
  zones[99] = { notes = { { text = "No name known" } } }
  zones[100] = { name = "Empty", notes = {} }
  text, count, zoneCount = ns.EncodeExport(zones)
  eq(text, "ZoneNotes:1;Z,n,Deeprun Tram;N,travel,3,Bring a snack;Z,m37,Elwynn Forest;N,-,1,Herbs behind the inn;N,danger,2,Kobolds in the mine;"
    .. "Z,m99,;N,-,-,No name known;Z,m52,Westfall;N,-,-,Farm\\s mill\\c and \\b more;E,5")
  eq(count, 5); eq(zoneCount, 4, "a zone without notes is left out")
  eq(ns.EncodeExport(zones, 52), "ZoneNotes:1;Z,m52,Westfall;N,-,-,Farm\\s mill\\c and \\b more;E,1")
  eq(ns.EncodeExport(zones, 100), nil)
  eq(ns.EncodeExport(zones, 12345), nil)
  eq(ns.EncodeExport({}), nil)
  eq(select(2, ns.EncodeExport({})), 0)
end)

test("the export skips damaged saved notes and never writes what an import would refuse", function(wow)
  local ns = boot(wow)
  local zones = {
    [37] = { name = "Elwynn Forest", notes = { "junk", { text = "   " }, { text = string.rep("x", 250), t = SECRET, cat = "spooky" }, { text = "ok", t = 1.5 } } },
    [1.5] = { name = "Bad key", notes = { { text = "lost" } } },
  }
  local text, count = ns.EncodeExport(zones)
  eq(count, 2)
  eq(text, "ZoneNotes:1;Z,m37,Elwynn Forest;N,-,-," .. string.rep("x", 200) .. ";N,-,-,ok;E,2")
  local decoded = ns.DecodeExport(text)
  eq(#decoded, 1)
  eq(#decoded[1].notes, 2)
end)

test("export and import round trip: keys, names, texts, categories and times come back", function(wow)
  local ns = boot(wow)
  local zones = saved12().zones
  zones[52] = { name = "Westfall", notes = { { text = "Farm; mill, and \\ more", cat = "vendor", t = 1732100000 } } }
  zones["Deeprun Tram"] = { name = "Deeprun Tram", notes = { { text = "Kräuter für 5 Gold", t = 3, cat = "travel" } } }
  for i = 1, 8 do table.insert(zones[37].notes, { text = "Note " .. i, cat = ns.CATEGORIES[i % 6 + 1] }) end
  local text = ns.EncodeExport(zones)
  local copy2 = {}
  local report = ns.ImportText(copy2, text)
  eq(report.added, 12); eq(report.zones, 3); eq(report.same, 0); eq(report.full, 0)
  for key, entry in pairs(zones) do
    eq(copy2[key].name, entry.name, tostring(key))
    eq(#copy2[key].notes, #entry.notes, tostring(key))
    for i, note in ipairs(entry.notes) do
      eq(copy2[key].notes[i].text, note.text)
      eq(copy2[key].notes[i].cat, note.cat)
      eq(copy2[key].notes[i].t, note.t)
    end
  end
  eq(ns.EncodeExport(copy2), text, "exporting the copy gives the same text")
end)

test("import refuses empty, foreign, newer, cut-off and changed texts as a whole", function(wow)
  local ns = boot(wow)
  local function why(text) return select(2, ns.DecodeExport(text)) end
  eq(why(nil), "empty"); eq(why(""), "empty"); eq(why("  \n "), "empty"); eq(why(SECRET), "empty")
  eq(why("hello"), "foreign")
  eq(why("# Macro Shelf export, 1 macros. Paste it into /macroshelf import."), "foreign")
  eq(why("zonenotes:1;E,0"), "foreign", "the prefix is exact")
  eq(why("ZoneNotes:2;whatever comes in 2"), "newer")
  eq(why("ZoneNotes:12;"), "newer")
  local broken = {
    "ZoneNotes:", "ZoneNotes:x;E,0", "ZoneNotes:0;E,0", "ZoneNotes:1",
    ELWYNN_TEXT:sub(1, -5), ELWYNN_TEXT:sub(1, 40), ELWYNN_TEXT:gsub("E,2", "E,3"), ELWYNN_TEXT .. ";", ELWYNN_TEXT .. ";E,2",
    ELWYNN_TEXT .. ";Z,m52,Westfall", ELWYNN_TEXT:gsub(";E,2", ""),
    "ZoneNotes:1;N,-,-,orphan;E,1", "ZoneNotes:1;X,1;E,0", "ZoneNotes:1;Z,m37;E,0", "ZoneNotes:1;Z,m37,A,B;E,0",
    "ZoneNotes:1;Z,m0,A;E,0", "ZoneNotes:1;Z,mabc,A;E,0", "ZoneNotes:1;Z,m1234567890,A;E,0", "ZoneNotes:1;Z,37,A;E,0",
    "ZoneNotes:1;Z,n,;E,0", "ZoneNotes:1;Z,n,  ;E,0", "ZoneNotes:1;Z,n," .. string.rep("a", 101) .. ";E,0",
    "ZoneNotes:1;Z,m37,A\tB;E,0", "ZoneNotes:1;Z,m37,A\\x;E,0",
    "ZoneNotes:1;Z,m37,A;N,-,-,;E,1", "ZoneNotes:1;Z,m37,A;N,-,-,   ;E,1", "ZoneNotes:1;Z,m37,A;N,-,-;E,1",
    "ZoneNotes:1;Z,m37,A;N,-,-," .. string.rep("a", 201) .. ";E,1",
    "ZoneNotes:1;Z,m37,A;N,Danger,-,x;E,1", "ZoneNotes:1;Z,m37,A;N,dan ger,-,x;E,1", "ZoneNotes:1;Z,m37,A;N,,-,x;E,1",
    "ZoneNotes:1;Z,m37,A;N,-,1.5,x;E,1", "ZoneNotes:1;Z,m37,A;N,-,-1,x;E,1", "ZoneNotes:1;Z,m37,A;N,-,12345678901,x;E,1",
    "ZoneNotes:1;Z,m37,A;N,-,,x;E,1", [[ZoneNotes:1;Z,m37,A;N,-,-,a\;E,1]], "ZoneNotes:1;Z,m37,A;N,-,-,|cffff0000red|r;E,1",
    "ZoneNotes:1;Z,m37,A;E,x", "ZoneNotes:1;Z,m37,A;E,", "ZoneNotes:1;Z,m37,A;E,0,0",
  }
  local eleven = { "ZoneNotes:1;Z,m37,A" }
  for i = 1, 11 do eleven[#eleven + 1] = "N,-,-,n" .. i end
  eleven[#eleven + 1] = "E,11"
  broken[#broken + 1] = table.concat(eleven, ";")
  for _, text in ipairs(broken) do eq(why(text), "broken", text) end
  local zones = saved12().zones
  eq(ns.ImportText(zones, ELWYNN_TEXT:sub(1, -5) .. "Hacked;E,3"), nil, "nothing half-read")
  eq(#zones[37].notes, 2)
  eq(next(zones, next(zones)), nil, "no zone was added")
end)

test("import reads tolerant whitespace, drops unknown categories and cleans what would reach the chat", function(wow)
  local ns = boot(wow)
  local decoded = ns.DecodeExport("\n  " .. ELWYNN_TEXT:sub(1, 30) .. "\r\n" .. ELWYNN_TEXT:sub(31) .. "  \n")
  eq(#decoded[1].notes, 2, "line breaks from wrapping are ignored")
  decoded = ns.DecodeExport("ZoneNotes:1;Z,m37,A;N,spooky,-,From a newer version;N,-,-,  Many   spaces ;N,-,-,\\pcffff0000red\\pr;E,3")
  eq(decoded[1].notes[1].cat, nil, "an unknown category word is dropped, the note stays")
  eq(decoded[1].notes[1].text, "From a newer version")
  eq(decoded[1].notes[2].text, "Many spaces")
  eq(decoded[1].notes[3].text, "cffff0000redr", "no escape sequences reach the chat")
  decoded = ns.DecodeExport("ZoneNotes:1;Z,m37,\\pcffff0000Elwynn;Z,n, Deeprun Tram ;E,0")
  eq(decoded[1].name, "cffff0000Elwynn")
  eq(decoded[2].key, "Deeprun Tram")
  eq(#decoded[2].notes, 0)
  decoded = ns.DecodeExport("ZoneNotes:1;Z,m37,;N,-,-,x;E,1")
  eq(decoded[1].key, 37); eq(decoded[1].name, nil, "a map without a name is fine")
  eq(ns.DecodeExport("ZoneNotes:1;E,0")[1], nil, "an export without notes is valid and adds nothing")
end)

test("import merges: saved notes stay as they are, duplicates and full zones are skipped", function(wow)
  local ns = boot(wow)
  local zones = saved12().zones
  zones[37].notes[1].cat = "gather"
  local report = ns.ImportText(zones, "ZoneNotes:1;Z,m37,Wald von Elwynn;N,quest,9,Herbs behind the inn;N,-,-,New one;N,-,-,New one;E,3")
  eq(report.added, 1); eq(report.same, 2, "the same text twice, also inside one import"); eq(report.zones, 1)
  eq(zones[37].name, "Elwynn Forest", "the saved name stays")
  eq(zones[37].notes[1].cat, "gather", "a saved note is never changed")
  eq(zones[37].notes[1].t, 1)
  eq(zones[37].notes[3].text, "New one")
  eq(ns.ImportText(zones, "ZoneNotes:1;Z,m37,A;N,-,-,herbs behind the inn;E,1").added, 1, "other capitals are another note")
  local parts = { "ZoneNotes:1;Z,m37,A" }
  for i = 1, 10 do parts[#parts + 1] = "N,-,-,Extra " .. i end
  parts[#parts + 1] = "E,10"
  report = ns.ImportText(zones, table.concat(parts, ";"))
  eq(#zones[37].notes, 10, "never more than 10 notes per zone")
  eq(report.added, 6); eq(report.full, 4)
  eq(zones[37].notes[10].text, "Extra 6")
  report = ns.ImportText(zones, table.concat(parts, ";"))
  eq(report.added, 0); eq(report.same, 6); eq(report.full, 4)
end)

test("import finds the right zone: map IDs, zones saved under their name and two maps of one name", function(wow)
  local ns = boot(wow)
  local zones = {
    ["Stormwind City"] = { name = "Stormwind City", notes = { { text = "Bank is north" } } },
    [125] = { name = "Dalaran", notes = { { text = "Old one" } } },
    [627] = { name = "Dalaran", notes = { { text = "New one" } } },
    [52] = { name = "Westfall", notes = { { text = "Farm" } } },
    [99] = "junk",
  }
  ns.ImportText(zones, "ZoneNotes:1;Z,m84,Stormwind City;N,-,-,Auction House east;E,1")
  eq(zones["Stormwind City"], nil, "the zone saved under its name moves to the map ID")
  eq(#zones[84].notes, 2)
  ns.ImportText(zones, "ZoneNotes:1;Z,n,Westfall;N,-,-,Mill;Z,n,Dalaran;N,-,-,Which one?;Z,n,Ironforge;N,-,-,Forge;E,3")
  eq(zones[52].notes[2].text, "Mill", "a name joins the one map of that name")
  eq(zones.Westfall, nil)
  eq(zones.Dalaran.notes[1].text, "Which one?", "two maps of that name: kept apart under the name")
  eq(#zones[125].notes, 1); eq(#zones[627].notes, 1)
  eq(zones.Ironforge.name, "Ironforge")
  ns.ImportText(zones, "ZoneNotes:1;Z,m99,Somewhere;N,-,-,Over junk;Z,m100,;N,-,-,No name;E,2")
  eq(zones[99].notes[1].text, "Over junk", "a damaged saved zone is replaced")
  eq(zones[100].name, nil)
  eq(ns.ZoneName(zones[100], 100), "Unknown zone")
end)

test("/zn export shows every note as one selected text, read only", function(wow)
  local ns = boot(wow, { map = 52, zone = "Westfall" }, saved12())
  wow.slash("/zn export")
  local f = ns.ShareWindow()
  eq(f:IsShown(), true)
  eq(f.title:GetText(), "Zone Notes: Export")
  eq(f.box:GetText(), ELWYNN_TEXT)
  eq(f.import:IsShown(), false)
  eq(f.hint:GetText(), "Press Ctrl+C (Cmd+C on a Mac) to copy, then paste it into /zn import on any character.")
  eq(lastChat(wow), P .. "Notes ready to copy: 2.")
  eq(f.status:GetText(), "Notes ready to copy: 2.")
  f.box:SetText("typed over")
  f.box.scripts.OnTextChanged(f.box, true)
  eq(f.box:GetText(), ELWYNN_TEXT, "typing does not change the export")
  f.box:SetText("set by the game")
  f.box.scripts.OnTextChanged(f.box, false)
  eq(f.box:GetText(), "set by the game", "only typing is undone")
  f.box.scripts.OnEscapePressed(f.box)
  eq(f:IsShown(), false, "Escape closes it")
  wow.slash("/zn export")
  f.scripts.OnMouseUp(f, "RightButton")
  eq(f:IsShown(), false, "a right-click closes it")
  eq(ZoneNotesFrame, nil, "the notes window stays as it was")
end)

test("/zn export zone: only the zone you are in, and the refusals", function(wow)
  local ns = boot(wow, nil, saved12())
  ZoneNotesDB.zones[52] = { name = "Westfall", notes = { { text = "Farm" } } }
  wow.slash("/zn export ZONE")
  eq(ns.ShareWindow().box:GetText(), ELWYNN_TEXT)
  go(wow, { map = 1429 })
  wow.slash("/zn export zone")
  eq(ns.ShareWindow().box:GetText(), ELWYNN_TEXT, "a cave exports its zone")
  wow.slash("/zn export everything")
  eq(lastChat(wow), P .. "Use /zn export or /zn export zone.")
  go(wow, { map = 627, zone = "Dalaran" })
  wow.slash("/zn export zone")
  eq(lastChat(wow), P .. "No notes for Dalaran yet. Add one with /zn add <text>.")
  game.map, game.zone = SECRET, SECRET
  wow.slash("/zn export zone")
  eq(lastChat(wow), P .. "The game does not tell which zone you are in right now. Try again in a moment.")
  wow.slash("/zn export")
  eq(lastChat(wow), P .. "Notes ready to copy: 3.", "all notes need no zone")
end)

test("/zn export zone moves a zone saved under its name to its map first", function(wow)
  local ns = boot(wow, { map = false, zone = "Stormwind City" })
  wow.slash("/zn add Bank is north")
  MAPS[84] = { name = "Stormwind City", mapType = 3, parentMapID = 13 }
  game.map = 84
  wow.slash("/zn export zone")
  MAPS[84] = nil
  eq(ns.ShareWindow().box:GetText(), "ZoneNotes:1;Z,m84,Stormwind City;N,-," .. wow.now .. ",Bank is north;E,1")
end)

test("/zn export with no notes at all", function(wow)
  local ns = boot(wow)
  wow.slash("/zn export")
  eq(lastChat(wow), P .. "You have no notes yet. Add one with /zn add <text>.")
  eq(ns.ShareWindow(), nil, "no window")
end)

test("/zn import: paste, press Import notes, the report, and a second press", function(wow)
  local ns = boot(wow, nil, { zones = { [37] = { name = "Elwynn Forest", notes = { { text = "Herbs behind the inn", t = 5 } } } } })
  wow.fire("PLAYER_ENTERING_WORLD")
  wow.slash("/zn import")
  local f = ns.ShareWindow()
  eq(f:IsShown(), true)
  eq(f.title:GetText(), "Zone Notes: Import")
  eq(f.box:GetText(), "")
  eq(f.import:IsShown(), true)
  eq(f.import:GetText(), "Import notes")
  eq(f.hint:GetText(), "Paste an export here and press Import notes. Your own notes are never changed or deleted.")
  f.box:SetText("my own words")
  f.box.scripts.OnTextChanged(f.box, true)
  eq(f.box:GetText(), "my own words", "the import box takes typing")
  local text = "ZoneNotes:1;Z,m37,Elwynn Forest;N,-,1,Herbs behind the inn;N,danger,2,Kobolds in the mine;Z,m52,Westfall;N,travel,-,Flight master;E,3"
  local out = importText(wow, ns, text)
  eq(#out, 2)
  eq(out[1], P .. "Notes imported: 2. Zones with new notes: 2.")
  eq(out[2], P .. "Already there, skipped: 1.")
  eq(f.status:GetText(), "Notes imported: 2. Zones with new notes: 2. Already there, skipped: 1.")
  eq(ZoneNotesFrame.body:GetText(), "1. Herbs behind the inn\n2. [Danger] Kobolds in the mine", "the open notes window follows")
  eq(ZoneNotesDB.zones[37].notes[1].t, 5)
  eq(ZoneNotesDB.zones[52].notes[1].cat, "travel")
  eq(ZoneNotesDB.zones[52].notes[1].t, nil)
  f.import:Click()
  eq(lastChat(wow), P .. "Already there, skipped: 3.", "the text stays, a second press adds nothing")
  eq(#ZoneNotesDB.zones[37].notes, 2)
  go(wow, { map = 52, zone = "Westfall" })
  eq(lastChat(wow), P .. "1. [Travel] Flight master", "imported notes show on arrival")
end)

test("/zn import tells why nothing was imported and changes nothing", function(wow)
  local ns = boot(wow, nil, saved12())
  local before = ns.EncodeExport(ZoneNotesDB.zones)
  eq(importText(wow, ns, "   ")[1], P .. "There is nothing to import. Paste an export into the box first.")
  eq(importText(wow, ns, "!WA:2!abc")[1], P .. "This is not a Zone Notes export. Nothing was imported.")
  eq(importText(wow, ns, "ZoneNotes:3;new things")[1], P .. "This export comes from a newer version of Zone Notes. Update the addon, then try again.")
  local out = importText(wow, ns, ELWYNN_TEXT:sub(1, -3) .. ";Z,m52,W;N,-,-,x;E,3")
  eq(#out, 1)
  eq(out[1], P .. "The text is broken or incomplete. Nothing was imported. Copy the whole export again.")
  eq(ns.ShareWindow().status:GetText(), "The text is broken or incomplete. Nothing was imported. Copy the whole export again.")
  eq(ns.EncodeExport(ZoneNotesDB.zones), before)
  eq(ZoneNotesDB.zones[52], nil)
  local parts = { "ZoneNotes:1;Z,m37,A" }
  for i = 1, 9 do parts[#parts + 1] = "N,-,-,Extra " .. i end
  parts[#parts + 1] = "E,9"
  out = importText(wow, ns, table.concat(parts, ";"))
  eq(out[1], P .. "Notes imported: 8. Zones with new notes: 1.")
  eq(out[2], P .. "Skipped because the zone already has 10 notes: 1.")
  eq(ns.ImportLines({ added = 0, zones = 0, same = 0, full = 0 })[1], "Notes imported: 0. Zones with new notes: 0.")
end)

test("notes move to another account: export on one, import on the other", function(wow)
  local ns = boot(wow, nil, saved12())
  wow.slash("/zn export")
  local text = ns.ShareWindow().box:GetText()
  local other = { version = 2, zones = { [52] = { name = "Westfall", notes = { { text = "Farm" } } } }, settings = { quiet = true, popup = false } }
  ns = boot(wow, { map = 52, zone = "Westfall" }, other)
  importText(wow, ns, text)
  eq(ZoneNotesDB, other, "the other account's saved table")
  eq(#notes(52), 1)
  eq(notes(37)[2].text, "Kobolds in the mine")
  eq(notes(37)[2].cat, "danger")
  eq(ZoneNotesDB.settings.quiet, true, "settings are not part of an export")
  eq(ZoneNotesDB.version, 2, "the saved table keeps its version")
end)

test("saved data of 1.2 exports as it is and keeps working", function(wow)
  local saved = saved11()
  saved.version = 2
  saved.zones[37].notes[2].cat = "danger"
  local ns = boot(wow, nil, saved)
  eq(ZoneNotesDB.version, 2)
  wow.slash("/zn export")
  eq(ns.ShareWindow().box:GetText(), ("ZoneNotes:1;Z,n,Deeprun Tram;N,-,3,Bring a snack;" .. ELWYNN_TEXT:sub(13):gsub("E,2$", "E,3")))
  wow.slash("/zn list")
  eq(lastChat(wow), P .. "2. [Danger] Kobolds in the mine")
  eq(ZoneNotesDB.settings.point[3], 40)
end)

test("German client: export and import in German, the export text stays the same", function(wow)
  germanClient(wow)
  local ns = boot(wow, { zone = "Wald von Elwynn" }, saved12())
  germanMaps()
  wow.slash("/zn export zone")
  local f = ns.ShareWindow()
  eq(f.box:GetText(), ELWYNN_TEXT:gsub("Elwynn Forest", "Wald von Elwynn"), "the zone name as the game gives it, the words stay")
  eq(f.title:GetText(), "Zone Notes: Exportieren")
  eq(f.hint:GetText(), "Kopiere mit Strg+C (Mac: Cmd+C) und füge es bei einem beliebigen Charakter mit /zn import ein.")
  eq(lastChat(wow), P .. "Notizen zum Kopieren bereit: 2.")
  wow.slash("/zn export alles")
  eq(lastChat(wow), P .. "Nutze /zn export oder /zn export zone.")
  wow.slash("/zn import")
  eq(f.title:GetText(), "Zone Notes: Importieren")
  eq(f.import:GetText(), "Notizen importieren")
  eq(f.hint:GetText(), "Füge hier einen Export ein und klicke auf Notizen importieren. Deine eigenen Notizen werden nie geändert oder gelöscht.")
  local out = importText(wow, ns, ELWYNN_TEXT .. "x")
  eq(out[1], P .. "Der Text ist beschädigt oder unvollständig. Es wurde nichts importiert. Kopiere den ganzen Export noch einmal.")
  eq(importText(wow, ns, "")[1], P .. "Es gibt nichts zu importieren. Füge zuerst einen Export in das Feld ein.")
  eq(importText(wow, ns, "hallo")[1], P .. "Das ist kein Export von Zone Notes. Es wurde nichts importiert.")
  eq(importText(wow, ns, "ZoneNotes:9;")[1], P .. "Dieser Export stammt aus einer neueren Version von Zone Notes. Aktualisiere das Addon und versuch es dann noch einmal.")
  out = importText(wow, ns, "ZoneNotes:1;Z,m37,Elwynn Forest;N,-,-,Herbs behind the inn;N,-,-,Neu;E,2")
  eq(out[1], P .. "Importierte Notizen: 1. Zonen mit neuen Notizen: 1.")
  eq(out[2], P .. "Schon vorhanden, übersprungen: 1.")
  eq(ZoneNotesDB.zones[37].name, "Wald von Elwynn", "an English name in the text does not rename the zone")
  eq(ns.ImportLines({ added = 0, zones = 0, same = 0, full = 2 })[2], "Übersprungen, weil die Zone schon 10 Notizen hat: 2.")
  wow.slash("/zn help")
  eq(lastChat(wow), P .. "/zn export zeigt alle deine Notizen als einen Text zum Kopieren, /zn export zone nur die dieser Zone, /zn import öffnet ein Feld, um so einen Text einzufügen und seine Notizen hinzuzufügen.")
end)

test("1.3 commands before login change nothing and make no globals", function(wow, installed, before)
  client()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/zn export")
  wow.slash("/zn import")
  ns.ShowExport("x", 1)
  ns.ShowImport()
  eq(ns.ShareWindow(), nil, "no window before login")
  eq(ZoneNotesDB, nil)
  eq(#wow.chat, 0)
  boot(wow, nil, copy(ELWYNN))
  wow.slash("/zn export")
  wow.slash("/zn export zone")
  wow.slash("/zn import")
  ns = wow.ns
  ns.ShareWindow().box:SetText(ELWYNN_TEXT)
  ns.ShareWindow().import:Click()
  local allowed = { ZoneNotesDB = true, SLASH_ZONENOTES1 = true, SLASH_ZONENOTES2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)
