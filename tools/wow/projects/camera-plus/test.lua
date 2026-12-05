-- Tests for Camera Plus, run by tools/wow/client/run.lua.

-- The stand-in client has no CVars, combat or camera views; these model the game functions the addon calls.
local game

local function client(g)
  game = { cvars = { cameraDistanceMaxZoomFactor = "1.9" }, defaults = { cameraDistanceMaxZoomFactor = "1.9" },
    combat = false, saved = {}, loaded = {}, sets = {}, refuse = false, events = nil }
  for k, v in pairs(g or {}) do game[k] = v end
  C_CVar = {
    GetCVar = function(name) return game.cvars[name] end,
    GetCVarDefault = function(name) return game.defaults[name] end,
    SetCVar = function(name, value)
      if game.combat then error("blocked in combat") end
      if game.refuse then return false end
      table.insert(game.sets, value)
      game.cvars[name] = string.format("%.6f", tonumber(value)) -- the game answers with more decimals
      if game.fire then game.fire("CVAR_UPDATE", name, game.cvars[name]) end
      return true
    end,
  }
  InCombatLockdown = function() return game.combat end
  SaveView = function(view) table.insert(game.saved, view) end
  SetView = function(view) table.insert(game.loaded, view) end
  IsMounted = function() return game.mounted end -- 1.3
end

local function boot(wow, g, saved)
  client(g)
  game.fire = wow.fire
  CameraPlusDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "CameraPlus")
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  return ns
end

local function cvar() return tonumber(game.cvars.cameraDistanceMaxZoomFactor) end
local function lastChat(wow) return wow.chat[#wow.chat] or "" end
local function said(wow, pattern)
  for _, line in ipairs(wow.chat) do if line:find(pattern, 1, true) then return true end end
  return false
end

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow)
  wow.slash("/cplus far")
  wow.slash("/cplus save 1")
  wow.slash("/cplus mount 2.4")
  game.mounted = true
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  wow.slash("/cplus")
  local allowed = { CameraPlusDB = true, SLASH_CAMERAPLUS1 = true, SLASH_CAMERAPLUS2 = true,
    C_CVar = true, InCombatLockdown = true, SaveView = true, SetView = true, IsMounted = true, -- these come from the test
    BINDING_HEADER_CAMERAPLUS = true, BINDING_NAME_CAMERAPLUS_TOGGLE = true, -- 1.2: names for Bindings.xml
    BINDING_NAME_CAMERAPLUS_LOAD1 = true, BINDING_NAME_CAMERAPLUS_LOAD2 = true, BINDING_NAME_CAMERAPLUS_LOAD3 = true,
    BINDING_NAME_CAMERAPLUS_SAVE1 = true, BINDING_NAME_CAMERAPLUS_SAVE2 = true, BINDING_NAME_CAMERAPLUS_SAVE3 = true }
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("factors are parsed, clamped to the game's limit and printed short", function(wow)
  local ns = boot(wow)
  eq(ns.ParseFactor(""), 2.6)
  eq(ns.ParseFactor("max"), 2.6)
  eq(ns.ParseFactor("2.2"), 2.2)
  eq(ns.ParseFactor("2,4"), 2.4, "comma as decimal mark")
  eq(ns.ParseFactor("4"), 2.6, "above the limit")
  eq(ns.ParseFactor("0.2"), 1, "below the minimum")
  eq(ns.ParseFactor("1.234"), 1.23)
  eq(ns.ParseFactor("far"), nil)
  eq(ns.ParseFactor("nan"), nil)
  eq(ns.FormatFactor(2.6), "2.6")
  eq(ns.FormatFactor(2), "2")
  eq(ns.FormatFactor(1.95), "1.95")
  eq(ns.Same("2.600000", "2.6"), true)
  eq(ns.Same("2.5", "2.6"), false)
  eq(ns.Same(nil, "2.6"), false)
end)

test("slots 1 to 3 are the game's views 2 to 4, never 1 or 5", function(wow)
  local ns = boot(wow)
  eq(ns.ViewFor("1"), 2)
  eq(ns.ViewFor("2"), 3)
  eq(ns.ViewFor("3"), 4)
  eq(ns.ViewFor("0"), nil)
  eq(ns.ViewFor("4"), nil)
  eq(ns.ViewFor("1.5"), nil)
  eq(ns.ViewFor("x"), nil)
  for _, view in ipairs(ns.VIEWS) do
    if view == 1 or view == 5 then error("view " .. view .. " belongs to the game") end
  end
  eq(ns.SlotList({ [3] = true, [1] = true }), "1, 3")
  eq(ns.SlotList({}), nil)
end)

test("restore value: the old value, else the game's default, else 1.9", function(wow)
  local ns = boot(wow)
  eq(ns.RestoreValue("1.5", "1.9"), "1.5")
  eq(ns.RestoreValue(nil, "2.0"), "2.0")
  eq(ns.RestoreValue(nil, nil), "1.9")
  eq(ns.RestoreValue({ secret = true }, nil), "1.9")
end)

test("/cplus far sets the CVar to 2.6 and remembers the old value", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } })
  wow.slash("/cplus far")
  eq(cvar(), 2.6)
  eq(CameraPlusDB.on, true)
  eq(CameraPlusDB.factor, 2.6)
  eq(CameraPlusDB.previous, "1.5")
  eq(said(wow, "Maximum camera distance is on (factor 2.6)"), true)
end)

test("/cplus far with a number clamps it; changing it keeps the first old value", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.7" } })
  wow.slash("/cplus far 2.2")
  eq(cvar(), 2.2)
  wow.slash("/cplus far 9")
  eq(cvar(), 2.6)
  eq(CameraPlusDB.previous, "1.7")
  wow.slash("/cplus far wide")
  eq(lastChat(wow):find("Use a number from 1 to 2.6", 1, true) ~= nil, true)
  eq(cvar(), 2.6)
end)

test("/cplus off restores the previous value, a second off says so", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } })
  wow.slash("/cplus far")
  wow.slash("/cplus off")
  eq(cvar(), 1.5)
  eq(CameraPlusDB.on, false)
  eq(CameraPlusDB.previous, nil)
  eq(said(wow, "The game's value 1.5 is back"), true)
  wow.slash("/cplus off")
  eq(lastChat(wow):find("already off", 1, true) ~= nil, true)
end)

test("/cplus off without a remembered value falls back to the game's default", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "2.6" }, defaults = { cameraDistanceMaxZoomFactor = "1.9" } },
    { on = true, factor = 2.6 })
  wow.slash("/cplus off")
  eq(cvar(), 1.9)
end)

test("in combat the change waits for PLAYER_REGEN_ENABLED", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.9" } })
  game.combat = true
  wow.slash("/cplus far")
  eq(cvar(), 1.9, "nothing written in combat")
  eq(#game.sets, 0)
  eq(said(wow, "You are in combat"), true)
  wow.slash("/cplus")
  eq(said(wow, "waits for the end of combat"), true)
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(cvar(), 2.6)
  eq(ns.pending, nil)
  eq(lastChat(wow):find("Combat is over", 1, true) ~= nil, true)
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(#game.sets, 1, "nothing left to write")
end)

test("on and off again inside one fight ends with the old value", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.4" } })
  game.combat = true
  wow.slash("/cplus far")
  wow.slash("/cplus off")
  wow.slash("/cplus far 2")
  eq(CameraPlusDB.previous, "1.4", "the waiting restore is the real old value")
  wow.slash("/cplus off")
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(cvar(), 1.4)
  eq(#game.sets, 0, "the CVar already had that value")
end)

test("a refused write is reported and not retried silently", function(wow)
  local ns = boot(wow, { refuse = true })
  wow.slash("/cplus far")
  eq(lastChat(wow):find("did not accept", 1, true) ~= nil, true)
  eq(cvar(), 1.9)
end)

test("settings are reapplied on login", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.9" } }, { on = true, factor = 2.4, previous = "1.6" })
  eq(cvar(), 2.4)
  eq(CameraPlusDB.previous, "1.6", "the old value survives the login")
  eq(#wow.chat, 0, "login is quiet")
end)

test("login in combat (reload in a fight) applies after combat", function(wow)
  client({ combat = true })
  game.fire = wow.fire
  CameraPlusDB = { on = true, factor = 2.6 }
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  eq(cvar(), 1.9)
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(cvar(), 2.6)
end)

test("damaged or old saved settings are repaired", function(wow)
  local ns = boot(wow, nil, { on = "yes", factor = 4, previous = "abc", views = 3 })
  eq(CameraPlusDB.version, 1)
  eq(CameraPlusDB.on, false)
  eq(CameraPlusDB.factor, 2.6)
  eq(CameraPlusDB.previous, nil)
  eq(type(CameraPlusDB.views), "table")
  local ns2 = ns.CleanSettings(nil)
  eq(ns2.factor, 2.6)
  eq(ns.CleanSettings({ on = true, factor = 0.5 }).factor, 1)
end)

test("moving the game's own slider while on switches Camera Plus off and keeps that value", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.9" } })
  wow.slash("/cplus far")
  eq(CameraPlusDB.on, true, "its own write does not count as the player's change")
  game.cvars.cameraDistanceMaxZoomFactor = "1.300000"
  wow.fire("CVAR_UPDATE", "cameraDistanceMaxZoomFactor", "1.300000")
  eq(CameraPlusDB.on, false)
  eq(cvar(), 1.3)
  eq(said(wow, "changed in the game's settings"), true)
  wow.fire("CVAR_UPDATE", "cameraDistanceMaxZoomFactor", "1.300000")
  eq(#wow.chat, 2, "said once")
end)

test("other CVars and changes before the login settled are ignored", function(wow)
  client({ cvars = { cameraDistanceMaxZoomFactor = "1.9" } })
  game.fire = wow.fire
  CameraPlusDB = { on = true, factor = 2.6, previous = "1.9" }
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  game.cvars.cameraDistanceMaxZoomFactor = "1.9" -- the game loads its settings late
  wow.fire("CVAR_UPDATE", "cameraDistanceMaxZoomFactor", "1.9")
  eq(CameraPlusDB.on, true)
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  eq(cvar(), 2.6, "set again after the loading screen")
  wow.fire("CVAR_UPDATE", "cameraFov", "90")
  eq(CameraPlusDB.on, true)
end)

test("save and load camera positions in slots 1 to 3", function(wow)
  local ns = boot(wow)
  wow.slash("/cplus save 1")
  wow.slash("/cplus save 3")
  eq(game.saved[1], 2)
  eq(game.saved[2], 4)
  eq(lastChat(wow), "|cff66ccffCamera Plus:|r Camera position 3 saved. /cplus 3 brings it back.")
  wow.slash("/cplus 1")
  wow.slash("/cplus view 3")
  eq(game.loaded[1], 2)
  eq(game.loaded[2], 4)
  eq(CameraPlusDB.views["Yubi-Silvermoon"][1], true)
  wow.slash("/cplus 2")
  eq(#game.loaded, 2, "an empty slot is not loaded")
  eq(lastChat(wow):find("Slot 2 is empty", 1, true) ~= nil, true)
  wow.slash("/cplus save 5")
  wow.slash("/cplus 4")
  eq(#game.saved, 2)
  eq(#game.loaded, 2)
  eq(lastChat(wow):find("from 1 to 3", 1, true) ~= nil, true)
end)

test("saved slots belong to the character; forget empties one", function(wow)
  local ns = boot(wow, nil, { views = { ["Brakk-Silvermoon"] = { [2] = true } } })
  wow.slash("/cplus 2")
  eq(#game.loaded, 0, "another character's slot")
  wow.slash("/cplus save 2")
  wow.slash("/cplus forget 2")
  eq(CameraPlusDB.views["Yubi-Silvermoon"][2], nil)
  eq(CameraPlusDB.views["Brakk-Silvermoon"][2], true)
  eq(lastChat(wow):find("Slot 2 is empty again", 1, true) ~= nil, true)
  wow.slash("/cplus forget x")
  eq(lastChat(wow):find("from 1 to 3", 1, true) ~= nil, true)
end)

test("a client without SaveView or SetView answers instead of failing", function(wow)
  local ns = boot(wow)
  SaveView = nil
  wow.slash("/cplus save 1")
  eq(lastChat(wow):find("cannot save", 1, true) ~= nil, true)
  CameraPlusDB.views["Yubi-Silvermoon"] = { [1] = true }
  SetView = nil
  wow.slash("/cplus 1")
  eq(lastChat(wow):find("cannot load", 1, true) ~= nil, true)
end)

test("older clients with only GetCVar and SetCVar work too", function(wow)
  client({ cvars = { cameraDistanceMaxZoomFactor = "1.9" } })
  local cvars = game.cvars
  C_CVar = nil
  GetCVar = function(name) return cvars[name] end
  SetCVar = function(name, value) cvars[name] = value end
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  wow.slash("/cplus far")
  eq(cvars.cameraDistanceMaxZoomFactor, "2.6")
  wow.slash("/cplus off")
  eq(cvars.cameraDistanceMaxZoomFactor, "1.9")
end)

test("a secret CVar value is not used as the old value", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = { secret = true } } })
  wow.slash("/cplus far")
  eq(CameraPlusDB.previous, nil)
  game.cvars.cameraDistanceMaxZoomFactor = "2.6"
  wow.slash("/cplus off")
  eq(cvar(), 1.9, "the game's default instead")
end)

test("/cplus and /cameraplus show status and help", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.9" } })
  wow.slash("/cameraplus")
  eq(wow.chat[1], "|cff66ccffCamera Plus:|r Maximum camera distance: off, the game's value is 1.9.")
  eq(wow.chat[2], "|cff66ccffCamera Plus:|r Saved camera positions: none yet.")
  eq(wow.chat[3]:find("/cplus far zooms out", 1, true) ~= nil, true)
  wow.slash("/cplus save 2")
  wow.slash("/cplus FAR 2.2")
  wow.chat = {}
  wow.slash("/cplus help")
  eq(wow.chat[1], "|cff66ccffCamera Plus:|r Maximum camera distance: on, factor 2.2.")
  eq(wow.chat[2], "|cff66ccffCamera Plus:|r Saved camera positions: 2.")
end)

test("slash commands before the login do nothing", function(wow)
  client()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/cplus far")
  eq(cvar(), 1.9)
  eq(#wow.chat, 0)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

local GP = "|cff66ccffCamera Plus:|r "

test("German client: switching on and off, the status and the help in German", function(wow)
  wow.locale = "deDE"
  boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } })
  wow.slash("/cplus")
  eq(wow.chat[1], GP .. "Max. Kameraentfernung: aus, der Wert des Spiels ist 1.5.")
  eq(wow.chat[2], GP .. "Gespeicherte Kamerapositionen: noch keine.")
  eq(wow.chat[3], GP .. "/cplus far zoomt bis zur Grenze des Spiels heraus (oder /cplus far 2.2), /cplus off stellt deine alte Entfernung wieder her, /cplus mount 2.6 legt die Entfernung auf Reittieren fest (/cplus mount off beendet das), /cplus save 1 speichert die Kamera auf Platz 1 bis 3, /cplus 1 holt sie zurück, /cplus forget 1 leert einen Platz.")
  wow.slash("/cplus far")
  eq(lastChat(wow), GP .. "Die maximale Kameraentfernung ist an (Faktor 2.6). Scrolle heraus, um sie zu nutzen.")
  wow.slash("/cplus far 2,2")
  eq(cvar(), 2.2, "a German decimal comma works as before")
  wow.slash("/cplus far weit")
  eq(lastChat(wow), GP .. "Nutze eine Zahl von 1 bis 2.6, zum Beispiel /cplus far 2.2.")
  wow.chat = {}
  wow.slash("/cplus")
  eq(wow.chat[1], GP .. "Max. Kameraentfernung: an, Faktor 2.2.")
  wow.slash("/cplus aus")
  eq(CameraPlusDB.on, true, "a German command word switches nothing off")
  wow.slash("/cplus off")
  eq(lastChat(wow), GP .. "Die maximale Kameraentfernung ist aus. Der Wert des Spiels, 1.5, gilt wieder.")
  wow.slash("/cplus off")
  eq(lastChat(wow), GP .. "Die maximale Kameraentfernung ist schon aus.")
  C_CVar.GetCVar = function() return nil end
  wow.chat = {}
  wow.slash("/cplus")
  eq(wow.chat[1], GP .. "Max. Kameraentfernung: aus.")
end)

test("German client: combat, refused changes and the game's own change in German", function(wow)
  wow.locale = "deDE"
  boot(wow)
  game.combat = true
  wow.slash("/cplus far")
  eq(lastChat(wow), GP .. "Du bist im Kampf. Die Kamera ändert sich, wenn der Kampf endet.")
  wow.slash("/cplus")
  eq(wow.chat[#wow.chat - 1], GP .. "Eine Kameraänderung wartet auf das Ende des Kampfes.")
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(lastChat(wow), GP .. "Der Kampf ist vorbei, die Kamera ist geändert.")
  game.cvars.cameraDistanceMaxZoomFactor = "1.300000"
  wow.fire("CVAR_UPDATE", "cameraDistanceMaxZoomFactor", "1.300000")
  eq(lastChat(wow), GP .. "Die Kameraentfernung wurde in den Optionen des Spiels geändert. Camera Plus ist aus und behält diesen Wert.")
  game.refuse = true
  wow.slash("/cplus far")
  eq(lastChat(wow), GP .. "Das Spiel hat die Änderung nicht angenommen. Versuch es gleich noch einmal.")
end)

test("German client: camera positions in German", function(wow)
  wow.locale = "deDE"
  boot(wow)
  wow.slash("/cplus save 2")
  eq(lastChat(wow), GP .. "Kameraposition 2 gespeichert. /cplus 2 holt sie zurück.")
  wow.slash("/cplus")
  eq(wow.chat[#wow.chat - 1], GP .. "Gespeicherte Kamerapositionen: 2.")
  wow.slash("/cplus 3")
  eq(lastChat(wow), GP .. "Platz 3 ist leer. Speichere zuerst die aktuelle Kamera mit /cplus save 3.")
  wow.slash("/cplus save 4")
  eq(lastChat(wow), GP .. "Wähle einen Platz von 1 bis 3, zum Beispiel /cplus save 1.")
  wow.slash("/cplus view x")
  eq(lastChat(wow), GP .. "Wähle einen Platz von 1 bis 3, zum Beispiel /cplus 1.")
  wow.slash("/cplus forget")
  eq(lastChat(wow), GP .. "Wähle einen Platz von 1 bis 3, zum Beispiel /cplus forget 1.")
  wow.slash("/cplus forget 2")
  eq(lastChat(wow), GP .. "Platz 2 ist wieder leer.")
  wow.slash("/cplus speichern 1")
  eq(#game.saved, 1, "a German command word saves nothing")
  SaveView, SetView = nil, nil
  wow.slash("/cplus save 1")
  eq(lastChat(wow), GP .. "Diese Spielversion kann keine Kamerapositionen speichern.")
  CameraPlusDB.views["Yubi-Silvermoon"][1] = true
  wow.slash("/cplus 1")
  eq(lastChat(wow), GP .. "Diese Spielversion kann keine Kamerapositionen laden.")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
    eq(select(2, key:gsub("/cplus", "")), select(2, text:gsub("/cplus", "")), "the commands stay: " .. key)
    eq(text:find("|", 1, true), nil, "no | in a German text: " .. key)
  end
  eq(n, 35, "every text on screen has its German one (27 up to 1.2, 8 more in 1.3)")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enUS"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  wow.slash("/cplus far")
  eq(lastChat(wow), GP .. "Maximum camera distance is on (factor 2.6). Scroll out to use it.")
  wow.slash("/cplus save 1")
  eq(lastChat(wow), GP .. "Camera position 1 saved. /cplus 1 brings it back.")
end)

-- 1.2: key bindings ------------------------------------------------------------------------------------

-- Bindings.xml as the game reads it: { { name =, header =, category =, body = }, ... } in file order.
local function bindings()
  local f = assert(io.open(ADDON_DIR .. "/Bindings.xml", "r"), "Bindings.xml is missing")
  local xml = f:read("*a")
  f:close()
  local list = {}
  for attrs, body in xml:gmatch("<Binding%s+([^>]-)>(.-)</Binding>") do
    list[#list + 1] = { name = attrs:match('name="([^"]+)"'), header = attrs:match('header="([^"]+)"'),
      category = attrs:match('category="([^"]+)"'), runOnUp = attrs:match('runOnUp="([^"]+)"'), body = body }
  end
  return list, xml
end

-- Presses a key the way the game does: runs the body of the binding (on key down only).
local function press(name)
  for _, b in ipairs(bindings()) do
    if b.name == name then
      local chunk = assert(loadstring(b.body, name))
      return chunk("down")
    end
  end
  error("no binding " .. name)
end

local KEYS = { "CAMERAPLUS_TOGGLE", "CAMERAPLUS_LOAD1", "CAMERAPLUS_LOAD2", "CAMERAPLUS_LOAD3",
  "CAMERAPLUS_SAVE1", "CAMERAPLUS_SAVE2", "CAMERAPLUS_SAVE3" }

test("Bindings.xml: seven bindings under one Camera Plus header in the AddOns group, each with a name", function(wow)
  boot(wow)
  local list, xml = bindings()
  eq(xml:match("^%s*<Bindings>") ~= nil, true, "the root element is <Bindings>")
  eq(xml:match("</Bindings>%s*$") ~= nil, true)
  eq(#list, #KEYS)
  local headers = 0
  for i, b in ipairs(list) do
    eq(b.name, KEYS[i], "order in the key bindings window")
    eq(b.category, "ADDONS", b.name)
    eq(b.runOnUp, nil, "runs once per key press: " .. b.name)
    eq(type(_G["BINDING_NAME_" .. b.name]), "string", "shown name for " .. b.name)
    eq(assert(loadstring(b.body)) ~= nil, true)
    eq(b.body:find("SlashCmdList.CAMERAPLUS(", 1, true) ~= nil, true, "a key does what its command does")
    if b.header then
      headers = headers + 1
      eq(type(_G["BINDING_HEADER_" .. b.header]), "string")
    end
  end
  eq(list[1].header, "CAMERAPLUS", "the header sits on the first binding")
  eq(headers, 1)
  eq(BINDING_HEADER_CAMERAPLUS, "Camera Plus")
  eq(BINDING_NAME_CAMERAPLUS_TOGGLE, "Maximum camera distance on or off")
  eq(BINDING_NAME_CAMERAPLUS_LOAD2, "Load camera position 2")
  eq(BINDING_NAME_CAMERAPLUS_SAVE3, "Save camera position 3")
end)

test("toggle key: switches on with the chosen factor, then back to the old distance", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } })
  press("CAMERAPLUS_TOGGLE")
  eq(cvar(), 2.6, "the game's limit by default")
  eq(CameraPlusDB.on, true)
  eq(CameraPlusDB.previous, "1.5")
  eq(lastChat(wow), GP .. "Maximum camera distance is on (factor 2.6). Scroll out to use it.")
  press("CAMERAPLUS_TOGGLE")
  eq(cvar(), 1.5)
  eq(CameraPlusDB.on, false)
  eq(lastChat(wow), GP .. "Maximum camera distance is off. The game's value 1.5 is back.")
  wow.slash("/cplus far 2.2")
  wow.slash("/cplus off")
  press("CAMERAPLUS_TOGGLE")
  eq(cvar(), 2.2, "the factor picked last with /cplus far")
  eq(CameraPlusDB.factor, 2.2)
end)

test("/cplus toggle does the same as the key", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.8" } })
  wow.slash("/cplus toggle")
  eq(cvar(), 2.6)
  wow.slash("/cplus TOGGLE")
  eq(cvar(), 1.8)
  eq(CameraPlusDB.on, false)
  eq(#game.sets, 2)
end)

test("toggle key in combat waits for the end of the fight; twice in one fight changes nothing", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.4" } })
  game.combat = true
  press("CAMERAPLUS_TOGGLE")
  eq(cvar(), 1.4, "nothing written in combat")
  eq(lastChat(wow), GP .. "You are in combat. The camera changes when combat ends.")
  eq(CameraPlusDB.on, true)
  press("CAMERAPLUS_TOGGLE")
  eq(CameraPlusDB.on, false)
  press("CAMERAPLUS_TOGGLE")
  eq(CameraPlusDB.previous, "1.4", "the waiting restore is the real old value")
  press("CAMERAPLUS_TOGGLE")
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(cvar(), 1.4)
  eq(#game.sets, 0, "the CVar already had that value")
  game.combat = true
  press("CAMERAPLUS_TOGGLE")
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(cvar(), 2.6)
  eq(lastChat(wow), GP .. "Combat is over, the camera change is done.")
end)

test("save and load keys use slots 1 to 3 (the game's views 2 to 4)", function(wow)
  local ns = boot(wow)
  press("CAMERAPLUS_LOAD1")
  eq(#game.loaded, 0, "an empty slot is not loaded")
  eq(lastChat(wow), GP .. "Slot 1 is empty. Save the current camera with /cplus save 1 first.")
  press("CAMERAPLUS_SAVE1")
  press("CAMERAPLUS_SAVE2")
  press("CAMERAPLUS_SAVE3")
  eq(table.concat(game.saved, ","), "2,3,4")
  eq(lastChat(wow), GP .. "Camera position 3 saved. /cplus 3 brings it back.")
  local said = #wow.chat
  press("CAMERAPLUS_LOAD3")
  press("CAMERAPLUS_LOAD1")
  press("CAMERAPLUS_LOAD2")
  eq(table.concat(game.loaded, ","), "4,2,3")
  eq(#wow.chat, said, "loading a position is quiet, as with /cplus 1")
  eq(CameraPlusDB.views["Yubi-Silvermoon"][2], true)
end)

test("keys before the login and on clients without SaveView or SetView do no harm", function(wow)
  client()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  for _, key in ipairs(KEYS) do press(key) end
  eq(cvar(), 1.9)
  eq(#game.saved + #game.loaded + #game.sets, 0)
  eq(#wow.chat, 0)
  wow.fire("PLAYER_LOGIN")
  SaveView, SetView = nil, nil
  press("CAMERAPLUS_SAVE2")
  eq(lastChat(wow), GP .. "This game version cannot save camera positions.")
  ns.SavedSlots()[2] = true
  press("CAMERAPLUS_LOAD2")
  eq(lastChat(wow), GP .. "This game version cannot load camera positions.")
end)

test("saved settings from 1.0 and 1.1 are kept as they are and work with the keys", function(wow)
  local old = { version = 1, on = true, factor = 2.3, previous = "1.7",
    views = { ["Yubi-Silvermoon"] = { [1] = true, [3] = true }, ["Brakk-Silvermoon"] = { [2] = true } } }
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.9" } }, old)
  eq(CameraPlusDB, old, "the same table, nothing rebuilt")
  eq(cvar(), 2.3, "reapplied on login as before")
  local keys = {}
  for k in pairs(CameraPlusDB) do keys[#keys + 1] = k end
  table.sort(keys)
  eq(table.concat(keys, ","), "factor,on,previous,version,views", "no new saved fields in 1.2")
  eq(CameraPlusDB.version, 1)
  press("CAMERAPLUS_LOAD3")
  eq(game.loaded[1], 4, "a slot saved with 1.0 loads by key")
  press("CAMERAPLUS_LOAD2")
  eq(#game.loaded, 1, "another character's slot stays theirs")
  press("CAMERAPLUS_TOGGLE")
  eq(cvar(), 1.7, "the old distance from before 1.2 comes back")
  press("CAMERAPLUS_TOGGLE")
  eq(cvar(), 2.3, "and the factor from before 1.2 is used again")
  eq(CameraPlusDB.views["Brakk-Silvermoon"][2], true)
end)

test("German client: key binding names in German, the keys answer in German", function(wow)
  wow.locale = "deDE"
  boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } })
  eq(BINDING_HEADER_CAMERAPLUS, "Camera Plus")
  eq(BINDING_NAME_CAMERAPLUS_TOGGLE, "Maximale Kameraentfernung an oder aus")
  eq(BINDING_NAME_CAMERAPLUS_LOAD1, "Kameraposition 1 laden")
  eq(BINDING_NAME_CAMERAPLUS_SAVE3, "Kameraposition 3 speichern")
  press("CAMERAPLUS_TOGGLE")
  eq(lastChat(wow), GP .. "Die maximale Kameraentfernung ist an (Faktor 2.6). Scrolle heraus, um sie zu nutzen.")
  press("CAMERAPLUS_SAVE2")
  eq(lastChat(wow), GP .. "Kameraposition 2 gespeichert. /cplus 2 holt sie zurück.")
  press("CAMERAPLUS_TOGGLE")
  eq(lastChat(wow), GP .. "Die maximale Kameraentfernung ist aus. Der Wert des Spiels, 1.5, gilt wieder.")
end)

test("English client: key binding names in English for every slot", function(wow)
  wow.locale = "enUS"
  boot(wow)
  for slot = 1, 3 do
    eq(_G["BINDING_NAME_CAMERAPLUS_LOAD" .. slot], "Load camera position " .. slot)
    eq(_G["BINDING_NAME_CAMERAPLUS_SAVE" .. slot], "Save camera position " .. slot)
  end
  eq(_G.BINDING_NAME_CAMERAPLUS_LOAD4, nil, "no key for a slot that does not exist")
end)

-- 1.3: the camera on mounts ----------------------------------------------------------------------------

local function mountUp(wow) game.mounted = true; wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED") end
local function dismount(wow) game.mounted = false; wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED") end

test("mount factor: parsing, the factor in use, repaired settings", function(wow)
  local ns = boot(wow)
  eq(ns.ParseMount("off"), "off")
  eq(ns.ParseMount("OFF"), "off")
  eq(ns.ParseMount(""), 2.6)
  eq(ns.ParseMount("2,2"), 2.2)
  eq(ns.ParseMount("9"), 2.6)
  eq(ns.ParseMount("fast"), nil)
  eq(ns.Target({ on = false }, false), nil)
  eq(ns.Target({ on = false, mount = 2.6 }, false), nil, "on foot the mount factor does nothing")
  eq(ns.Target({ on = false, mount = 2.6 }, true), 2.6)
  eq(ns.Target({ on = true, factor = 2, mount = 2.6 }, true), 2.6, "the mount factor wins on a mount")
  eq(ns.Target({ on = true, factor = 2, mount = 2.6 }, false), 2)
  eq(ns.Target({ on = true, factor = 2 }, true), 2, "without a mount factor the normal setting stays")
  eq(ns.CleanSettings({ mount = 7 }).mount, 2.6)
  eq(ns.CleanSettings({ mount = "1,5x" }).mount, nil)
  eq(ns.CleanSettings({ mount = { secret = true } }).mount, nil)
  eq(ns.CleanSettings({ mount = "2.3" }).mount, 2.3)
end)

test("/cplus mount 2.6: zooms out on a mount, back to the own value on foot, quietly", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } })
  wow.slash("/cplus mount 2.6")
  eq(lastChat(wow), GP .. "On a mount the camera zooms out up to factor 2.6, on foot your normal setting applies.")
  eq(CameraPlusDB.mount, 2.6)
  eq(#game.sets, 0, "on foot nothing changes yet")
  local chat = #wow.chat
  mountUp(wow)
  eq(cvar(), 2.6)
  eq(CameraPlusDB.previous, "1.5")
  eq(CameraPlusDB.on, false, "the normal setting stays off")
  dismount(wow)
  eq(cvar(), 1.5)
  eq(CameraPlusDB.previous, nil)
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  eq(#game.sets, 2, "the same state twice writes once")
  eq(#wow.chat, chat, "getting on and off a mount is quiet")
end)

test("mount factor and the normal setting together: each in its place", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } })
  wow.slash("/cplus far 2")
  wow.slash("/cplus mount")
  mountUp(wow)
  eq(cvar(), 2.6)
  dismount(wow)
  eq(cvar(), 2)
  eq(CameraPlusDB.previous, "1.5", "the value from before Camera Plus is kept")
  wow.slash("/cplus off")
  eq(cvar(), 1.5)
  eq(lastChat(wow), GP .. "Maximum camera distance is off. The game's value 1.5 is back.")
end)

test("/cplus mount while mounted applies at once; /cplus mount off ends it", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.7" }, mounted = true })
  wow.slash("/cplus mount 2.4")
  eq(cvar(), 2.4)
  wow.chat = {}
  wow.slash("/cplus")
  eq(wow.chat[2], GP .. "On a mount: factor 2.4 (in use now).")
  wow.slash("/cplus mount off")
  eq(cvar(), 1.7)
  eq(CameraPlusDB.mount, nil)
  eq(CameraPlusDB.previous, nil)
  eq(lastChat(wow), GP .. "The camera on mounts is off. On a mount the camera follows your normal setting again.")
  wow.slash("/cplus mount off")
  eq(lastChat(wow), GP .. "The camera on mounts is already off.")
  wow.slash("/cplus mount high")
  eq(lastChat(wow), GP .. "Use a number from 1 to 2.6 or off, for example /cplus mount 2.6 or /cplus mount off.")
  eq(#game.sets, 2)
end)

test("toggle key on a mount: the mount factor stays, the choice applies on foot", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } }, { mount = 2.6 })
  mountUp(wow)
  press("CAMERAPLUS_TOGGLE")
  eq(cvar(), 2.6)
  eq(CameraPlusDB.on, true)
  eq(wow.chat[#wow.chat - 1], GP .. "Maximum camera distance is on (factor 2.6). Scroll out to use it.")
  eq(lastChat(wow), GP .. "You are mounted: the camera stays at factor 2.6 until you dismount.")
  eq(CameraPlusDB.previous, "1.5", "not the mount factor")
  wow.slash("/cplus far 2.1")
  dismount(wow)
  eq(cvar(), 2.1)
  mountUp(wow)
  press("CAMERAPLUS_TOGGLE")
  eq(CameraPlusDB.on, false)
  eq(wow.chat[#wow.chat - 1], GP .. "Maximum camera distance is off.")
  eq(cvar(), 2.6)
  dismount(wow)
  eq(cvar(), 1.5, "the old distance once on foot")
end)

test("mount changes in combat wait for the end of the fight, quietly", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } }, { mount = 2.5 })
  mountUp(wow)
  eq(cvar(), 2.5)
  local chat = #wow.chat
  game.combat = true
  dismount(wow) -- knocked off the mount in a fight
  eq(cvar(), 2.5, "nothing written in combat")
  eq(ns.pending, "1.5")
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(cvar(), 1.5)
  eq(#wow.chat, chat, "no messages for a mount switch")
  -- a command in combat still answers, and the end of the fight says so
  mountUp(wow)
  game.combat = true
  wow.slash("/cplus mount 2")
  eq(lastChat(wow), GP .. "You are in combat. The camera changes when combat ends.")
  dismount(wow)
  eq(CameraPlusDB.previous, nil)
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(cvar(), 1.5)
  eq(lastChat(wow), GP .. "Combat is over, the camera change is done.")
end)

test("a change from outside while on a mount is kept; the next mount uses the factor again", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } }, { mount = 2.6 })
  mountUp(wow)
  game.cvars.cameraDistanceMaxZoomFactor = "1.800000"
  wow.fire("CVAR_UPDATE", "cameraDistanceMaxZoomFactor", "1.800000")
  eq(said(wow, "changed in the game's settings"), true)
  eq(CameraPlusDB.mount, 2.6, "the mount factor is kept for next time")
  local sets = #game.sets
  dismount(wow)
  eq(cvar(), 1.8, "the value from outside stays")
  eq(#game.sets, sets)
  mountUp(wow)
  eq(cvar(), 2.6)
  dismount(wow)
  eq(cvar(), 1.8)
end)

test("reload or logout on a mount: the own value comes back on foot", function(wow)
  -- the game keeps the CVar at the mount factor across the reload; the old value is in the saved settings
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "2.600000" }, mounted = true },
    { version = 1, on = false, factor = 2.6, previous = "1.5", mount = 2.6, views = {} })
  eq(cvar(), 2.6)
  eq(CameraPlusDB.previous, "1.5", "not overwritten by the mount factor")
  eq(#wow.chat, 0, "login is quiet")
  dismount(wow)
  eq(cvar(), 1.5)
end)

test("login on foot after logging out on a mount puts the own value back", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "2.600000" } },
    { on = false, factor = 2.6, previous = "1.5", mount = 2.6 })
  eq(cvar(), 1.5)
  eq(CameraPlusDB.previous, nil)
  mountUp(wow)
  eq(cvar(), 2.6)
end)

test("saved settings from 1.2 keep working and take a mount factor", function(wow)
  local old = { version = 1, on = true, factor = 2.3, previous = "1.7",
    views = { ["Yubi-Silvermoon"] = { [1] = true } } }
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.9" } }, old)
  eq(CameraPlusDB, old, "the same table")
  eq(CameraPlusDB.mount, nil, "the mount factor starts off")
  eq(cvar(), 2.3)
  mountUp(wow)
  eq(cvar(), 2.3, "on a mount the normal setting as in 1.2")
  wow.slash("/cplus mount 2.6")
  eq(cvar(), 2.6)
  dismount(wow)
  eq(cvar(), 2.3)
  press("CAMERAPLUS_TOGGLE")
  eq(cvar(), 1.7, "the old distance from 1.2 comes back")
  press("CAMERAPLUS_LOAD1")
  eq(game.loaded[1], 2)
  eq(CameraPlusDB.version, 1)
end)

test("a client without IsMounted keeps the mount factor and never fails", function(wow)
  local ns = boot(wow)
  IsMounted = nil
  wow.slash("/cplus mount 2.6")
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  eq(cvar(), 1.9)
  eq(CameraPlusDB.mount, 2.6)
end)

test("a secret mount state is not used", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } }, { mount = 2.6 })
  game.mounted = { secret = true }
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  eq(cvar(), 1.5)
  eq(ns.mounted, false)
end)

test("loading screen on a mount keeps the mount factor; the help names /cplus mount", function(wow)
  local ns = boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } }, { mount = 2.2 })
  mountUp(wow)
  game.cvars.cameraDistanceMaxZoomFactor = "1.9" -- the game may load its own value late
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  eq(cvar(), 2.2)
  wow.chat = {}
  wow.slash("/cplus")
  eq(wow.chat[2], GP .. "On a mount: factor 2.2 (in use now).")
  eq(lastChat(wow):find("/cplus mount 2.6 sets the distance on mounts (/cplus mount off ends it)", 1, true) ~= nil, true)
  dismount(wow)
  wow.chat = {}
  wow.slash("/cplus")
  eq(wow.chat[2], GP .. "On a mount: factor 2.2.")
end)

test("German client: the camera on mounts in German", function(wow)
  wow.locale = "deDE"
  boot(wow, { cvars = { cameraDistanceMaxZoomFactor = "1.5" } })
  wow.slash("/cplus mount 2,4")
  eq(lastChat(wow), GP .. "Auf einem Reittier zoomt die Kamera bis Faktor 2.4 heraus, zu Fuß gilt deine normale Einstellung.")
  mountUp(wow)
  eq(cvar(), 2.4)
  wow.chat = {}
  wow.slash("/cplus")
  eq(wow.chat[2], GP .. "Auf Reittieren: Faktor 2.4 (gerade aktiv).")
  press("CAMERAPLUS_TOGGLE")
  eq(lastChat(wow), GP .. "Du bist aufgesessen: Die Kamera bleibt bei Faktor 2.4, bis du absitzt.")
  press("CAMERAPLUS_TOGGLE")
  eq(wow.chat[#wow.chat - 1], GP .. "Die maximale Kameraentfernung ist aus.")
  wow.slash("/cplus mount weit")
  eq(lastChat(wow), GP .. "Nutze eine Zahl von 1 bis 2.6 oder off, zum Beispiel /cplus mount 2.6 oder /cplus mount off.")
  wow.slash("/cplus mount off")
  eq(lastChat(wow), GP .. "Die Kamera auf Reittieren ist aus. Auf einem Reittier gilt wieder deine normale Einstellung.")
  eq(cvar(), 1.5)
  wow.slash("/cplus mount off")
  eq(lastChat(wow), GP .. "Die Kamera auf Reittieren ist schon aus.")
  wow.slash("/cplus mount 2")
  dismount(wow)
  wow.chat = {}
  wow.slash("/cplus")
  eq(wow.chat[2], GP .. "Auf Reittieren: Faktor 2.")
end)
