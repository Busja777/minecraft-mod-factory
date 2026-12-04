-- Tests for Rep Session, run by tools/wow/client/run.lua.

-- The game's reputation state, modelled per test: rep.watched is what C_Reputation.GetWatchedFactionData
-- returns, rep.major / rep.friends / rep.ranks hold renown and friendship factions by factionID.
local rep

local function model()
  rep = { watched = nil, major = {}, maxRenown = {}, friends = {}, ranks = {}, calls = {}, list = {}, byID = {} }
  C_Reputation = {
    GetWatchedFactionData = function() return rep.watched end,
    IsMajorFaction = function(id) return rep.major[id] ~= nil end,
    -- 1.2: the reputation panel's list (rep.list, what is not under a collapsed header) and any faction by ID
    -- (the list, then rep.byID for collapsed ones, then the watched one).
    GetNumFactions = function() return rep.count or #rep.list end,
    GetFactionDataByIndex = function(i) return rep.list[i] end,
    GetFactionDataByID = function(id)
      rep.calls[#rep.calls + 1] = id
      for _, data in ipairs(rep.list) do if data.factionID == id then return data end end
      if rep.byID[id] then return rep.byID[id] end
      if rep.watched and rep.watched.factionID == id then return rep.watched end
      return nil
    end,
  }
  C_MajorFactions = {
    GetMajorFactionData = function(id) return rep.major[id] end,
    HasMaximumRenown = function(id) return rep.maxRenown[id] == true end,
  }
  C_GossipInfo = {
    GetFriendshipReputation = function(id)
      return rep.friends[id] or { friendshipFactionID = 0, standing = 0, reactionThreshold = 0 }
    end,
    GetFriendshipReputationRanks = function(id) return rep.ranks[id] or { currentLevel = 0, maxLevel = 0 } end,
  }
end

local function standard(id, name, reaction, value, min, max)
  return { factionID = id, name = name, reaction = reaction, currentStanding = value, currentReactionThreshold = min, nextReactionThreshold = max }
end

local function boot(wow, setup)
  model()
  if setup then setup() end
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "RepSession")
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  return ns
end

-- Changes the watched faction's standing and lets the game report it.
local function gain(wow, value, reaction, min, max)
  local w = rep.watched
  w.currentStanding = value
  if reaction then w.reaction, w.currentReactionThreshold, w.nextReactionThreshold = reaction, min, max end
  wow.fire("UPDATE_FACTION")
end

test("addon defines only its own globals", function(wow, installed, before)
  local ns = boot(wow)
  wow.slash("/rs show") -- creates the window
  local allowed = { RepSessionDB = true, RepSessionFrame = true, SLASH_REPSESSION1 = true, SLASH_REPSESSION2 = true,
    C_Reputation = true, C_MajorFactions = true, C_GossipInfo = true } -- the last three are the test's model
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("rate only after five minutes", function(wow)
  local ns = boot(wow)
  eq(ns.PerHour(1000, 60), nil)
  eq(ns.PerHour(1000, 299), nil)
  eq(ns.PerHour(1000, 300), 12000)
  eq(ns.PerHour(-500, 1800), -1000)
  eq(ns.TimeToNext(3000, 1000, 299), nil, "too early")
  eq(ns.TimeToNext(3000, 0, 3600), nil, "nothing gained")
  eq(ns.TimeToNext(3000, -100, 3600), nil, "lost reputation")
  eq(ns.TimeToNext(3000, 1000, 600), 1800)
  eq(ns.TimeToNext(nil, 1000, 600), nil, "at the top")
end)

test("durations and numbers", function(wow)
  local ns = boot(wow)
  eq(ns.FormatDuration(nil), "...")
  eq(ns.FormatDuration(30), "under a minute")
  eq(ns.FormatDuration(45 * 60), "45m")
  eq(ns.FormatDuration(72 * 60 + 30), "1h 12m")
  eq(ns.FormatDuration(3600 * 3 + 5 * 60), "3h 05m")
  eq(ns.FormatDuration(3600 * 27), "1d 3h")
  eq(ns.FormatNumber(0), "0")
  eq(ns.FormatNumber(1234567), "1,234,567")
  eq(ns.FormatNumber(-2500), "-2,500")
  eq(ns.Signed(250), "+250")
  eq(ns.Signed(-250), "-250")
  LARGE_NUMBER_SEPERATOR = "."
  eq(ns.FormatNumber(12345), "12.345")
end)

test("threshold math: standing grows across a standing, renown starts over", function(wow)
  local ns = boot(wow)
  local a = { kind = "standard", level = 5, value = 8500, min = 3000, max = 9000 }
  local b = { kind = "standard", level = 6, value = 9400, min = 9000, max = 21000 }
  local gained, levels = ns.Step(a, b)
  eq(gained, 900)
  eq(levels, 1)
  local r1 = { kind = "renown", level = 11, value = 2300, min = 0, max = 2500 }
  local r2 = { kind = "renown", level = 12, value = 400, min = 0, max = 2500 }
  gained, levels = ns.Step(r1, r2)
  eq(gained, 600, "200 to finish level 11 and 400 into 12")
  eq(levels, 1)
  gained, levels = ns.Step(r1, { kind = "renown", level = 14, value = 100, min = 0, max = 2500 })
  eq(gained, 200 + 2 * 2500 + 100, "two full levels in between")
  eq(levels, 3)
  gained = ns.Step(r1, { kind = "renown", level = 11, value = 2450, min = 0, max = 2500 })
  eq(gained, 150)
  gained, levels = ns.Step(r2, r1)
  eq(gained, 0, "renown never goes back")
  eq(ns.Needed(a), 500)
  eq(ns.Needed(r1), 200)
  eq(ns.Needed({ kind = "standard", maxed = true, value = 42000, max = 42000 }), nil)
end)

test("login sets the baseline, UPDATE_FACTION books the gain", function(wow)
  local ns = boot(wow)
  eq(ns.watched, nil, "nothing watched yet")
  rep.watched = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  eq(ns.watched, 2600)
  eq(ns.session.factions[2600].gained, 0, "first sight is the baseline")
  wow.clock = wow.clock + 600
  gain(wow, 4250)
  gain(wow, 4500)
  local v = ns.Current()
  eq(v.gained, 500)
  eq(v.seconds, 600)
  eq(v.perHour, 3000)
  eq(v.needed, 4500)
  eq(v.eta, 4500 * 600 / 500)
  eq(v.standing, "Friendly")
end)

test("PLAYER_ENTERING_WORLD after a loading screen does not count twice", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  gain(wow, 4300)
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  eq(ns.Current().gained, 300)
end)

test("a new standing: gain keeps counting, the next goal moves on", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2600, "The Severed Threads", 5, 8800, 3000, 9000)
  wow.fire("PLAYER_ENTERING_WORLD")
  gain(wow, 9300, 6, 9000, 21000)
  local v = ns.Current()
  eq(v.gained, 500)
  eq(v.standing, "Honored")
  eq(v.needed, 11700)
  eq(ns.session.factions[2600].levels, 1)
end)

test("renown faction: earned starts over on a level-up", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2590, "Council of Dornogal", 8, 0, 0, 0)
  rep.major[2590] = { name = "Council of Dornogal", renownLevel = 11, renownReputationEarned = 2300, renownLevelThreshold = 2500 }
  wow.fire("UPDATE_FACTION")
  wow.clock = wow.clock + 1800
  rep.major[2590] = { name = "Council of Dornogal", renownLevel = 12, renownReputationEarned = 400, renownLevelThreshold = 2500 }
  wow.fire("UPDATE_FACTION")
  local v = ns.Current()
  eq(v.gained, 600)
  eq(v.standing, "Renown 12")
  eq(v.perHour, 1200)
  eq(v.needed, 2100)
  eq(ns.FormatDuration(v.eta), "1h 45m")
end)

test("renown at its maximum shows max and no time", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2590, "Council of Dornogal", 8, 0, 0, 0)
  rep.major[2590] = { renownLevel = 25, renownReputationEarned = 0, renownLevelThreshold = 2500 }
  rep.maxRenown[2590] = true
  wow.fire("UPDATE_FACTION")
  local v = ns.Current()
  eq(v.maxed, true)
  eq(v.needed, nil)
  eq(v.eta, nil)
  eq(ns.Lines(v)[4][2], "|cff9d9d9dmax|r")
end)

test("Exalted is the top: max instead of a time", function(wow)
  local ns = boot(wow)
  rep.watched = standard(1, "Old Friends", 8, 42000, 42000, 42000)
  wow.fire("UPDATE_FACTION")
  wow.clock = wow.clock + 3600
  local v = ns.Current()
  eq(v.maxed, true)
  eq(v.eta, nil)
  eq(ns.Lines(v)[4][2], "|cff9d9d9dmax|r")
end)

test("friendship faction: ranks by the friendship numbers, top rank is max", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2640, "Brann Bronzebeard", 4, 0, 0, 3000)
  rep.friends[2640] = { friendshipFactionID = 2640, standing = 7000, reactionThreshold = 6000, nextThreshold = 9000, reaction = "Level 7" }
  rep.ranks[2640] = { currentLevel = 7, maxLevel = 60 }
  wow.fire("UPDATE_FACTION")
  wow.clock = wow.clock + 900
  rep.friends[2640] = { friendshipFactionID = 2640, standing = 9600, reactionThreshold = 9000, nextThreshold = 12000, reaction = "Level 8" }
  rep.ranks[2640] = { currentLevel = 8, maxLevel = 60 }
  wow.fire("UPDATE_FACTION")
  local v = ns.Current()
  eq(v.gained, 2600)
  eq(v.standing, "Level 8")
  eq(v.needed, 2400)
  eq(ns.session.factions[2640].levels, 1)
  rep.friends[2640] = { friendshipFactionID = 2640, standing = 99000, reactionThreshold = 99000, reaction = "Best Friend" }
  wow.fire("UPDATE_FACTION")
  eq(ns.Current().maxed, true)
  eq(ns.Current().needed, nil)
end)

test("switching the watched faction keeps every faction's own baseline", function(wow)
  local ns = boot(wow)
  local a = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  local b = standard(2570, "Hallowfall Arathi", 6, 10000, 9000, 21000)
  rep.watched = a
  wow.fire("UPDATE_FACTION")
  gain(wow, 4500)
  rep.watched = b
  wow.fire("UPDATE_FACTION")
  eq(ns.watched, 2570)
  eq(ns.Current().gained, 0, "the new faction starts at 0")
  gain(wow, 10750)
  eq(ns.Current().gained, 750)
  a.currentStanding = 5000 -- earned while another faction was on the bar
  rep.watched = a
  wow.fire("UPDATE_FACTION")
  eq(ns.Current().gained, 1000, "500 before and 500 while not watched")
  eq(ns.session.factions[2570].gained, 750)
end)

test("secret values are skipped, a secret faction keeps the last one shown", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  rep.watched = standard(2600, "The Severed Threads", 5, { secret = true }, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  eq(ns.Current().gained, 0)
  rep.watched = standard({ secret = true }, "?", 5, 4000, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  eq(ns.watched, 2600)
  rep.watched = standard(2600, "The Severed Threads", 5, 4400, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  eq(ns.Current().gained, 400)
  eq(ns.StandardReading({ factionID = 5, reaction = { secret = true }, currentStanding = 1, currentReactionThreshold = 0, nextReactionThreshold = 3 }), nil)
  eq(ns.RenownReading(5, "x", { renownLevel = 3, renownReputationEarned = { secret = true }, renownLevelThreshold = 2500 }), nil)
  eq(ns.FriendReading(5, "x", { friendshipFactionID = 5, standing = 1, reactionThreshold = 0, nextThreshold = { secret = true } }), nil)
end)

test("unwatching the faction clears it, missing APIs do no harm", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  rep.watched = nil
  wow.fire("UPDATE_FACTION")
  eq(ns.watched, nil)
  eq(ns.Current(), nil)
  rep.watched = { factionID = 0 }
  wow.fire("UPDATE_FACTION")
  eq(ns.watched, nil)
  C_MajorFactions, C_GossipInfo = nil, nil
  rep.watched = standard(2600, "The Severed Threads", 5, 4100, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  eq(ns.Current().gained, 100)
  C_Reputation = nil
  wow.fire("UPDATE_FACTION")
  eq(ns.watched, 2600)
end)

test("/rs prints the watched faction, the gain, the rate and the time", function(wow)
  local ns = boot(wow)
  wow.slash("/rs")
  eq(#wow.chat, 1)
  eq(wow.chat[1]:match("No faction is watched") ~= nil, true)
  rep.watched = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  wow.clock = wow.clock + 60
  gain(wow, 4250)
  wow.chat = {}
  wow.slash("/rs")
  eq(#wow.chat, 4)
  eq(wow.chat[1]:match("Faction: The Severed Threads .*%(Friendly%)") ~= nil, true)
  eq(wow.chat[2]:match("This session: |cff40ff40%+250|r .*in 1m") ~= nil, true)
  eq(wow.chat[3]:match("Per hour: .*after 5 minutes") ~= nil, true, "too early for a rate")
  eq(wow.chat[4], "|cffffd100Rep Session:|r Next standing: 4,750 to go")
  wow.clock = wow.clock + 540
  wow.chat = {}
  wow.slash("/repsession")
  eq(wow.chat[3], "|cffffd100Rep Session:|r Per hour: +1,500")
  eq(wow.chat[4], "|cffffd100Rep Session:|r Next standing: 4,750 to go, about 3h 10m")
end)

test("/rs reset starts over from the current standing", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  wow.clock = wow.clock + 600
  gain(wow, 5000)
  wow.slash("/rs reset")
  eq(wow.chat[1]:match("Session started again%.") ~= nil, true)
  local v = ns.Current()
  eq(v.gained, 0)
  eq(v.seconds, 0)
  gain(wow, 5100)
  eq(ns.Current().gained, 100)
  wow.slash("/rs help")
  eq(wow.chat[2]:match("/rs reset starts a new session") ~= nil, true)
end)

test("the window shows the lines, refreshes, resets and remembers its place", function(wow)
  local ns = boot(wow)
  rep.watched = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  wow.slash("/rs show")
  local f = RepSessionFrame
  eq(f:IsShown(), true)
  eq(UISpecialFrames[1], "RepSessionFrame")
  eq(f.lines[1].left:GetText(), "Faction")
  eq(f.lines[2].right:GetText(), "|cff9d9d9d0|r |cff9d9d9din under a minute|r")
  gain(wow, 4400)
  eq(f.lines[2].right:GetText():match("%+400") ~= nil, true, "UPDATE_FACTION refreshes the window")
  wow.clock = wow.clock + 1200
  f.scripts.OnUpdate(f, 5)
  eq(f.lines[3].right:GetText(), "+1,200")
  f.reset:Click()
  eq(f.lines[2].right:GetText():match("^|cff9d9d9d0|r") ~= nil, true)
  f.point = { "TOPLEFT", UIParent, "TOPLEFT", 40, -80 }
  f.scripts.OnDragStop(f)
  eq(RepSessionDB.point[1], "TOPLEFT")
  eq(RepSessionDB.point[4], -80)
  wow.slash("/rs show")
  eq(f:IsShown(), false)
end)

test("the saved window position is used after a reload", function(wow)
  RepSessionDB = { point = { "TOPLEFT", "TOPLEFT", 40, -80 } }
  local ns = boot(wow)
  wow.slash("/rs show")
  local p = RepSessionFrame.point
  eq(p[1], "TOPLEFT")
  eq(p[5], -80)
end)

test("a broken saved variable is replaced", function(wow)
  RepSessionDB = "broken"
  local ns = boot(wow)
  eq(type(RepSessionDB), "table")
  wow.slash("/rs show")
  eq(RepSessionFrame:IsShown(), true)
end)

test("the client's standing names are used when it has them", function(wow)
  local ns = boot(wow)
  FACTION_STANDING_LABEL6 = "Wohlwollend"
  eq(ns.StandingName(6), "Wohlwollend")
  eq(ns.StandingName(7), "Revered")
  eq(ns.StandingName(9), "?")
end)

-- 1.1: German ------------------------------------------------------------------------------------------

local P = "|cffffd100Rep Session:|r "
local GREY = "|cff9d9d9d"

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- A German client: its language and the words it has (GlobalStrings). The stand-in client has none.
local function germanClient(wow)
  wow.locale = "deDE"
  FACTION, RESET, RENOWN_LEVEL_LABEL, LARGE_NUMBER_SEPERATOR = "Fraktion", "Rücksetzen", "Ruhmstufe %d", "."
  FACTION_STANDING_LABEL5, FACTION_STANDING_LABEL6, FACTION_STANDING_LABEL8 = "Freundlich", "Wohlwollend", "Ehrfürchtig"
end

test("renown, faction and the reset button come from the game, English when the client has none", function(wow)
  local ns = boot(wow)
  eq(ns.RenownText(12), "Renown 12")
  germanClient(wow)
  eq(ns.RenownText(12), "Ruhmstufe 12")
  RENOWN_LEVEL_LABEL = "Ruhmstufe"
  eq(ns.RenownText(3), "Renown 3", "a text without its number is not used")
  RENOWN_LEVEL_LABEL = ""
  eq(ns.RenownText(3), "Renown 3", "an empty one stays English")
  FACTION = { secret = true }
  eq(ns.Lines(nil)[1][1], "Faction", "so does anything that is not a text")
end)

test("German client: the report in German with the game's names", function(wow)
  germanClient(wow)
  local ns = boot(wow)
  wow.slash("/rs")
  eq(wow.chat[1], P .. "Fraktion: " .. GREY .. "Du beobachtest keine Fraktion. Wähle eine im Ruffenster aus.|r")
  rep.watched = standard(2600, "Die Durchtrennten Fäden", 5, 4000, 3000, 9000)
  wow.fire("UPDATE_FACTION")
  wow.clock = wow.clock + 60
  gain(wow, 4250)
  wow.chat = {}
  wow.slash("/rs")
  eq(#wow.chat, 4)
  eq(wow.chat[1], P .. "Fraktion: Die Durchtrennten Fäden " .. GREY .. "(Freundlich)|r")
  eq(wow.chat[2], P .. "Diese Sitzung: |cff40ff40+250|r " .. GREY .. "in 1m|r")
  eq(wow.chat[3], P .. "Pro Stunde: " .. GREY .. "nach 5 Minuten|r")
  eq(wow.chat[4], P .. "Nächster Rang: noch 4.750")
  wow.clock = wow.clock + 540
  gain(wow, 9300, 6, 9000, 21000)
  wow.chat = {}
  wow.slash("/rs")
  eq(wow.chat[1], P .. "Fraktion: Die Durchtrennten Fäden " .. GREY .. "(Wohlwollend)|r")
  eq(wow.chat[2], P .. "Diese Sitzung: |cff40ff40+5.300|r " .. GREY .. "in 10m|r")
  eq(wow.chat[3], P .. "Pro Stunde: +31.800")
  eq(wow.chat[4], P .. "Nächster Rang: noch 11.700, etwa 22m")
  wow.slash("/rs reset")
  eq(wow.chat[5], P .. "Neue Sitzung gestartet.")
  wow.slash("/rs zeigen")
  eq(wow.chat[6], P .. "/rs zeigt die beobachtete Fraktion im Chat, /rs show öffnet das Fenster, /rs reset startet eine neue Sitzung.",
    "German command words are not commands")
end)

test("German client: renown, the top standing and the window in German", function(wow)
  germanClient(wow)
  local ns = boot(wow)
  rep.watched = standard(2590, "Rat von Dornogal", 8, 0, 0, 0)
  rep.major[2590] = { name = "Rat von Dornogal", renownLevel = 11, renownReputationEarned = 2300, renownLevelThreshold = 2500 }
  wow.fire("UPDATE_FACTION")
  wow.clock = wow.clock + 1800
  rep.major[2590] = { name = "Rat von Dornogal", renownLevel = 12, renownReputationEarned = 400, renownLevelThreshold = 2500 }
  wow.fire("UPDATE_FACTION")
  wow.slash("/rs show")
  local f = RepSessionFrame
  eq(f.lines[1].left:GetText(), "Fraktion")
  eq(f.lines[1].right:GetText(), "Rat von Dornogal " .. GREY .. "(Ruhmstufe 12)|r")
  eq(f.lines[2].left:GetText(), "Diese Sitzung")
  eq(f.lines[2].right:GetText(), "|cff40ff40+600|r " .. GREY .. "in 30m|r")
  eq(f.lines[3].left:GetText(), "Pro Stunde")
  eq(f.lines[4].left:GetText(), "Nächster Rang")
  eq(f.lines[4].right:GetText(), "noch 2.100, etwa 1h 45m")
  eq(f.reset:GetText(), "Rücksetzen")
  f.reset:Click()
  eq(f.lines[2].right:GetText(), GREY .. "0|r " .. GREY .. "in unter einer Minute|r")
  rep.maxRenown[2590] = true
  wow.fire("UPDATE_FACTION")
  eq(f.lines[4].right:GetText(), GREY .. "max.|r")
  eq(ns.FormatDuration(3600 * 27), "1d 3h")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
  end
  eq(n, 28, "every text on screen has its German one (16 in 1.1, 6 more in 1.2, 6 more for the history in 1.3)")
end)

test("an English client keeps the English texts and the game's English names", function(wow)
  wow.locale = "enUS"
  FACTION, RESET, RENOWN_LEVEL_LABEL = "Faction", "Reset", "Renown %d"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  rep.watched = standard(2590, "Council of Dornogal", 8, 0, 0, 0)
  rep.major[2590] = { name = "Council of Dornogal", renownLevel = 12, renownReputationEarned = 400, renownLevelThreshold = 2500 }
  wow.fire("UPDATE_FACTION")
  wow.slash("/rs")
  eq(wow.chat[1], P .. "Faction: Council of Dornogal " .. GREY .. "(Renown 12)|r")
  eq(wow.chat[4], P .. "Next standing: 2,100 to go")
  wow.slash("/rs show")
  eq(RepSessionFrame.reset:GetText(), "Reset")
end)

-- 1.2: several factions at once -------------------------------------------------------------------------

local GREEN, RED = "|cff40ff40", "|cffff6060"

local function header(id, name, withRep)
  return { factionID = id, name = name, isHeader = true, isHeaderWithRep = withRep == true,
    reaction = 4, currentStanding = 0, currentReactionThreshold = 0, nextReactionThreshold = 3000 }
end

-- Three factions in the panel: the watched one, another regular one and a header.
local function panel()
  local watched = standard(2600, "The Severed Threads", 5, 4000, 3000, 9000)
  local arathi = standard(2570, "Hallowfall Arathi", 6, 10000, 9000, 21000)
  local assembly = standard(2594, "The Assembly of the Deeps", 5, 5000, 3000, 9000)
  rep.watched = watched
  rep.list = { header(1, "The War Within"), watched, arathi, assembly }
  return watched, arathi, assembly
end

test("list entries: plain headers and secret entries are not factions, headers with a bar are", function(wow)
  local ns = boot(wow)
  eq(ns.ListFaction(nil), nil)
  eq(ns.ListFaction({ factionID = 0 }), nil)
  eq(ns.ListFaction(header(1, "The War Within")), nil)
  eq(ns.ListFaction(header(2590, "Council of Dornogal", true)), 2590)
  eq(ns.ListFaction(standard(2600, "x", 5, 1, 0, 3)), 2600)
  eq(ns.ListFaction({ factionID = { secret = true } }), nil)
  eq(ns.ListFaction({ factionID = 5, isHeader = { secret = true } }), nil)
end)

test("others: biggest gain first, ties by name, the watched one and unchanged ones left out, capped", function(wow)
  local ns = boot(wow)
  local session = { factions = {} }
  local function add(id, name, gained)
    local track = ns.NewTrack(0, { id = id, name = name, standing = "Friendly", kind = "standard", level = 5, value = 0, min = 0, max = 100 })
    track.gained = gained
    session.factions[id] = track
  end
  add(1, "Watched", 900)
  add(2, "Bravo", 300)
  add(3, "Alpha", 300)
  add(4, "Lost", -50)
  add(5, "Nothing", 0)
  add(6, "Big", 2000)
  local list, hidden = ns.Others(session, 1, 600)
  eq(#list, 4)
  eq(hidden, 0)
  eq(list[1].name, "Big")
  eq(list[2].name, "Alpha", "equal gains by name")
  eq(list[3].name, "Bravo")
  eq(list[4].name, "Lost", "a loss comes last")
  eq(list[1].perHour, 12000)
  list, hidden = ns.Others(session, nil, 60, 2)
  eq(#list, 2)
  eq(hidden, 3, "with no watched faction it counts too")
  eq(list[1].name, "Big")
  eq(list[2].name, "Watched")
  list, hidden = ns.Others({ factions = {} }, nil, 0)
  eq(#list, 0)
  eq(hidden, 0)
  eq(#ns.OtherLines(list, hidden), 0, "no rows when nothing else changed")
end)

test("saved settings: 1.1 kept its window position, 1.2 adds the others switch", function(wow)
  local ns = boot(wow)
  local db = ns.Settings({ point = { "TOPLEFT", "TOPLEFT", 40, -80 } })
  eq(db.point[4], -80, "1.1 position kept")
  eq(db.others, true, "other factions on by default")
  eq(ns.Settings({ others = false }).others, false)
  eq(ns.Settings({ others = "yes" }).others, true, "a broken switch is the default")
  eq(ns.Settings({ point = "broken" }).point, nil)
  eq(ns.Settings(nil).others, true)
  eq(ns.Settings(7).others, true)
end)

test("a faction that is not watched counts from login, the report shows it below the watched one", function(wow)
  local watched, arathi
  local ns = boot(wow, function() watched, arathi = panel() end)
  eq(ns.session.factions[2570] ~= nil, true, "baseline at login")
  eq(ns.session.factions[1], nil, "headers are not tracked")
  wow.clock = wow.clock + 600
  arathi.currentStanding = 10750
  watched.currentStanding = 4100
  wow.fire("UPDATE_FACTION")
  eq(ns.session.factions[2570].gained, 750)
  eq(ns.Current().gained, 100, "the watched one as before")
  wow.chat = {}
  wow.slash("/rs")
  eq(#wow.chat, 6)
  eq(wow.chat[4], P .. "Next standing: 4,900 to go, about 8h 10m")
  eq(wow.chat[5], P .. "Other factions:")
  eq(wow.chat[6], P .. "Hallowfall Arathi " .. GREY .. "(Honored)|r: " .. GREEN .. "+750|r " .. GREY .. "(+4,500 per hour)|r")
end)

test("other factions: no rate before five minutes, a loss in red, a new standing counted", function(wow)
  local watched, arathi, assembly
  local ns = boot(wow, function() watched, arathi, assembly = panel() end)
  wow.clock = wow.clock + 60
  arathi.currentStanding, arathi.reaction, arathi.currentReactionThreshold, arathi.nextReactionThreshold = 21500, 7, 21000, 42000
  assembly.currentStanding = 4900
  wow.fire("UPDATE_FACTION")
  local lines = ns.Lines(ns.Current(), ns.CurrentOthers())
  eq(#lines, 7)
  eq(lines[6][1], "Hallowfall Arathi " .. GREY .. "(Revered)|r")
  eq(lines[6][2], GREEN .. "+11,500|r", "no rate yet")
  eq(lines[7][2], RED .. "-100|r")
  eq(ns.session.factions[2570].levels, 1)
end)

test("a faction under a collapsed header keeps counting by its ID", function(wow)
  local watched, arathi
  local ns = boot(wow, function() watched, arathi = panel() end)
  rep.list = { header(1, "The War Within"), watched } -- the player collapses the header with Arathi in it
  rep.byID[2570] = arathi
  arathi.currentStanding = 10400
  wow.fire("UPDATE_FACTION")
  eq(ns.session.factions[2570].gained, 400)
  rep.byID[2570] = nil -- the game no longer gives it out: the count stays
  wow.fire("UPDATE_FACTION")
  eq(ns.session.factions[2570].gained, 400)
  rep.byID[2570] = { factionID = 9999, name = "Other" } -- an answer for another faction is not booked
  wow.fire("UPDATE_FACTION")
  eq(ns.session.factions[2570].gained, 400)
end)

test("other factions: renown and friendship factions in the list, a renown level-up counted right", function(wow)
  local ns = boot(wow, function()
    panel()
    rep.list[#rep.list + 1] = header(2590, "Council of Dornogal", true)
    rep.major[2590] = { name = "Council of Dornogal", renownLevel = 11, renownReputationEarned = 2300, renownLevelThreshold = 2500 }
    rep.list[#rep.list + 1] = standard(2640, "Brann Bronzebeard", 4, 0, 0, 3000)
    rep.friends[2640] = { friendshipFactionID = 2640, standing = 7000, reactionThreshold = 6000, nextThreshold = 9000, reaction = "Level 7" }
  end)
  wow.clock = wow.clock + 1800
  rep.major[2590] = { name = "Council of Dornogal", renownLevel = 12, renownReputationEarned = 400, renownLevelThreshold = 2500 }
  rep.friends[2640] = { friendshipFactionID = 2640, standing = 7300, reactionThreshold = 6000, nextThreshold = 9000, reaction = "Level 7" }
  wow.fire("UPDATE_FACTION")
  local others = ns.CurrentOthers()
  eq(#others, 2)
  eq(others[1].name, "Council of Dornogal")
  eq(others[1].gained, 600)
  eq(others[1].standing, "Renown 12")
  eq(others[1].perHour, 1200)
  eq(others[2].name, "Brann Bronzebeard")
  eq(others[2].gained, 300)
end)

test("the watched faction is never listed twice; switching moves it out of the others", function(wow)
  local watched, arathi
  local ns = boot(wow, function() watched, arathi = panel() end)
  watched.currentStanding, arathi.currentStanding = 4500, 10200
  wow.fire("UPDATE_FACTION")
  eq(ns.session.factions[2600].gained, 500, "read twice, booked once")
  local others = ns.CurrentOthers()
  eq(#others, 1)
  eq(others[1].id, 2570)
  rep.watched = arathi
  wow.fire("UPDATE_FACTION")
  eq(ns.Current().name, "Hallowfall Arathi")
  eq(ns.Current().gained, 200)
  others = ns.CurrentOthers()
  eq(#others, 1)
  eq(others[1].name, "The Severed Threads")
  rep.watched = nil -- nothing watched: every changed faction is an other one
  wow.fire("UPDATE_FACTION")
  eq(#ns.CurrentOthers(), 2)
  wow.chat = {}
  wow.slash("/rs")
  eq(wow.chat[1]:match("No faction is watched") ~= nil, true)
  eq(wow.chat[2], P .. "Other factions:")
  eq(#wow.chat, 4)
end)

test("more than six other factions: the rest as 'and N more'", function(wow)
  local list = {}
  local ns = boot(wow, function()
    panel()
    for i = 1, 9 do
      list[i] = standard(3000 + i, "Faction " .. i, 5, 4000, 3000, 9000)
      rep.list[#rep.list + 1] = list[i]
    end
  end)
  for i = 1, 9 do list[i].currentStanding = 4000 + i * 10 end
  wow.fire("UPDATE_FACTION")
  wow.chat = {}
  wow.slash("/rs")
  eq(#wow.chat, 4 + 1 + 6 + 1)
  eq(wow.chat[6]:match("^" .. P:gsub("%p", "%%%0") .. "Faction 9 ") ~= nil, true, "the biggest first")
  eq(wow.chat[12], P .. GREY .. "and 3 more|r")
end)

test("secret values in the list are skipped, the counts stay", function(wow)
  local watched, arathi
  local ns = boot(wow, function() watched, arathi = panel() end)
  arathi.currentStanding = 10300
  wow.fire("UPDATE_FACTION")
  arathi.currentStanding = { secret = true }
  wow.fire("UPDATE_FACTION")
  eq(ns.session.factions[2570].gained, 300)
  rep.count = { secret = true } -- the game keeps the size of the list to itself: known ones are still read by ID
  arathi.currentStanding = 10500
  wow.fire("UPDATE_FACTION")
  eq(ns.session.factions[2570].gained, 500)
  rep.count = nil
  rep.list[3] = { factionID = { secret = true }, name = "?" }
  rep.byID[2570] = nil
  wow.fire("UPDATE_FACTION")
  eq(ns.session.factions[2570].gained, 500)
end)

test("a client without the list functions shows the watched faction as in 1.1", function(wow)
  local ns = boot(wow, function()
    panel()
    C_Reputation.GetNumFactions, C_Reputation.GetFactionDataByIndex, C_Reputation.GetFactionDataByID = nil, nil, nil
  end)
  eq(ns.session.factions[2570], nil)
  rep.watched.currentStanding = 4400
  wow.fire("UPDATE_FACTION")
  eq(ns.Current().gained, 400)
  wow.chat = {}
  wow.slash("/rs")
  eq(#wow.chat, 4)
end)

test("/rs others off and on: saved for the account, the report follows, before login nothing", function(wow)
  model()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  SlashCmdList.REPSESSION("others off")
  eq(#wow.chat, 0, "before login nothing happens")
  wow.fire("PLAYER_LOGIN")
  local watched, arathi = panel()
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  arathi.currentStanding = 10200
  wow.fire("UPDATE_FACTION")
  wow.slash("/rs others off")
  eq(wow.chat[1], P .. "Only the watched faction is shown. /rs others on shows the others again.")
  eq(RepSessionDB.others, false)
  wow.chat = {}
  wow.slash("/rs")
  eq(#wow.chat, 4, "only the watched faction")
  eq(ns.session.factions[2570].gained, 200, "still counted while hidden")
  wow.slash("/rs others")
  eq(wow.chat[5], P .. "Only the watched faction is shown. /rs others on shows the others again.", "/rs others tells the setting")
  wow.slash("/rs  OTHERS ON ")
  eq(wow.chat[6], P .. "Other factions you gain reputation with are shown below the watched one.")
  eq(RepSessionDB.others, true)
  wow.chat = {}
  wow.slash("/rs")
  eq(#wow.chat, 6)
  wow.slash("/rs help")
  eq(wow.chat[7], P .. "/rs shows the watched faction in chat, /rs show opens the window, /rs reset starts a new session.")
  eq(wow.chat[8], P .. "/rs others off shows only the watched faction, /rs others on every faction you gain reputation with.")
end)

test("the window grows with the other factions and shrinks after a reset", function(wow)
  local watched, arathi, assembly
  local ns = boot(wow, function() watched, arathi, assembly = panel() end)
  local heights = {}
  wow.slash("/rs show")
  local f = RepSessionFrame
  local setHeight = f.SetHeight
  f.SetHeight = function(self, h) heights[#heights + 1] = h end
  arathi.currentStanding, assembly.currentStanding = 10200, 5100
  wow.fire("UPDATE_FACTION")
  eq(f.rows, 7)
  eq(heights[#heights], 142 + 3 * 18)
  eq(f.lines[5].left:GetText(), "Other factions")
  eq(f.lines[6].left:GetText(), "Hallowfall Arathi " .. GREY .. "(Honored)|r")
  eq(f.lines[7].right:GetText(), GREEN .. "+100|r")
  eq(f.lines[7].left:IsShown(), true)
  wow.slash("/rs others off")
  eq(f.rows, 4)
  eq(f.lines[5].left:IsShown(), false)
  wow.slash("/rs others on")
  eq(f.rows, 7)
  f.reset:Click()
  eq(f.rows, 4, "a new session has no other factions yet")
  eq(heights[#heights], 142)
  eq(f.lines[6].right:IsShown(), false)
  eq(ns.session.factions[2570].gained, 0, "baseline again")
  f.SetHeight = setHeight
end)

test("1.1 saved variables after the update: window position kept, other factions on", function(wow)
  RepSessionDB = { point = { "TOPLEFT", "TOPLEFT", 40, -80 } }
  local ns = boot(wow, function() panel() end)
  eq(RepSessionDB.others, true)
  eq(RepSessionDB.point[1], "TOPLEFT")
  wow.slash("/rs show")
  eq(RepSessionFrame.point[5], -80)
  eq(RepSessionFrame:IsShown(), true)
end)

test("German client: the other factions and the new commands in German", function(wow)
  germanClient(wow)
  local watched, arathi
  local list = {}
  local ns = boot(wow, function()
    watched, arathi = panel()
    arathi.name = "Arathi von Heilsturz"
    for i = 1, 7 do
      list[i] = standard(3000 + i, "Fraktion " .. i, 5, 4000, 3000, 9000)
      rep.list[#rep.list + 1] = list[i]
    end
  end)
  wow.clock = wow.clock + 600
  arathi.currentStanding = 12000
  for i = 1, 7 do list[i].currentStanding = 4001 end
  wow.fire("UPDATE_FACTION")
  wow.chat = {}
  wow.slash("/rs")
  eq(wow.chat[5], P .. "Weitere Fraktionen:")
  eq(wow.chat[6], P .. "Arathi von Heilsturz " .. GREY .. "(Wohlwollend)|r: " .. GREEN .. "+2.000|r " .. GREY .. "(+12.000 pro Stunde)|r")
  eq(wow.chat[12], P .. GREY .. "und 2 weitere|r")
  wow.slash("/rs others off")
  eq(wow.chat[13], P .. "Nur die beobachtete Fraktion wird angezeigt. /rs others on zeigt die anderen wieder an.")
  wow.slash("/rs others on")
  eq(wow.chat[14], P .. "Weitere Fraktionen, bei denen du Ruf bekommst, stehen unter der beobachteten.")
  wow.slash("/rs hilfe")
  eq(wow.chat[16], P .. "/rs others off zeigt nur die beobachtete Fraktion, /rs others on jede Fraktion, bei der du Ruf bekommst.")
  wow.slash("/rs show")
  eq(RepSessionFrame.lines[5].left:GetText(), "Weitere Fraktionen")
end)

-- 1.3: history of past sessions -------------------------------------------------------------------------

local HOUR = 3600

-- A session with the given gains ({ name, gained } each), started at start.
local function session(ns, start, gains)
  local sess = ns.NewSession(start)
  for i, g in ipairs(gains) do
    local track = ns.NewTrack(start, { id = i, name = g[1], standing = "Friendly", kind = "standard", level = 5, value = 0, min = 0, max = 100 })
    track.gained = g[2]
    sess.factions[i] = track
  end
  return sess
end

test("archive: biggest gain first, its length, nothing kept without a gain", function(wow)
  local ns = boot(wow)
  local history = {}
  local entry = ns.Archive(history, session(ns, 100, { { "Small", 50 }, { "Big", 2000 }, { "Lost", -30 }, { "Still", 0 } }), 100 + 2 * HOUR, 5000, "Yubi")
  eq(#history, 1)
  eq(history[1], entry)
  eq(entry.ended, 5000)
  eq(entry.seconds, 2 * HOUR)
  eq(entry.char, "Yubi")
  eq(#entry.factions, 3, "an unchanged faction is left out")
  eq(entry.factions[1].name, "Big")
  eq(entry.factions[1].gained, 2000)
  eq(entry.factions[3].name, "Lost")
  eq(entry.more, 0)
  eq(entry.factions[1].last, nil, "only name, id and gain are saved")
  eq(ns.Archive(history, session(ns, 100, { { "Still", 0 } }), 200, 6000), nil)
  eq(ns.Archive(history, ns.NewSession(100), 200, 6000), nil)
  eq(#history, 1, "empty sessions are not kept")
  eq(ns.Archive(nil, session(ns, 100, { { "A", 1 } }), 200, 6000), nil, "no history table, nothing happens")
end)

test("archive: more than six factions are summed up, the history keeps the last ten sessions", function(wow)
  local ns = boot(wow)
  local history = {}
  local gains = {}
  for i = 1, 9 do gains[i] = { "Faction " .. i, i * 10 } end
  local entry = ns.Archive(history, session(ns, 0, gains), 600, 1000)
  eq(#entry.factions, 6)
  eq(entry.more, 3)
  eq(entry.factions[1].name, "Faction 9")
  eq(entry.char, nil)
  for i = 2, 12 do ns.Archive(history, session(ns, 0, { { "Run " .. i, i } }), 600, 1000 + i) end
  eq(#history, 10, "bounded")
  eq(history[1].factions[1].name, "Run 12", "newest first")
  eq(history[10].factions[1].name, "Run 3", "the oldest ones went")
  local sess = session(ns, 500, { { "A", 1 } }) -- a clock that went back never gives a negative length
  eq(ns.Archive(history, sess, 400, 2000).seconds, 0)
end)

test("saved history: broken entries are dropped, good ones kept, at most ten", function(wow)
  local ns = boot(wow)
  eq(#ns.CleanHistory(nil), 0)
  eq(#ns.CleanHistory("broken"), 0)
  local good = { ended = 1000, seconds = 600, char = "Yubi", factions = { { id = 7, name = "A", gained = 100 } }, more = 2 }
  local clean = ns.CleanHistory({
    good,
    "broken",
    { ended = "x", seconds = 1, factions = { { name = "A", gained = 1 } } },
    { ended = 1, seconds = 1 },
    { ended = 1, seconds = 1, factions = { { name = "A" }, "x", { name = 5, gained = 1 } } },
    { ended = 1, seconds = -5, char = 7, more = "x", factions = { { name = "B", gained = -3, id = "x" } } },
  })
  eq(#clean, 2)
  eq(clean[1].char, "Yubi")
  eq(clean[1].factions[1].id, 7)
  eq(clean[1].more, 2)
  eq(clean[2].seconds, 0)
  eq(clean[2].char, nil)
  eq(clean[2].more, 0)
  eq(clean[2].factions[1].id, nil)
  eq(clean[2].factions[1].gained, -3)
  local many = {}
  for i = 1, 14 do many[i] = good end
  eq(#ns.CleanHistory(many), 10)
end)

test("1.2 saved variables after the update: an empty history, position and others switch kept", function(wow)
  RepSessionDB = { point = { "TOPLEFT", "TOPLEFT", 40, -80 }, others = false }
  local ns = boot(wow, function() panel() end)
  eq(type(RepSessionDB.history), "table")
  eq(#RepSessionDB.history, 0)
  eq(RepSessionDB.others, false)
  eq(RepSessionDB.point[4], -80)
  wow.slash("/rs history")
  eq(wow.chat[1], P .. "No past sessions yet. A session is kept when you log out or start a new one.")
  rep.watched.currentStanding = 4300
  wow.fire("UPDATE_FACTION")
  wow.fire("PLAYER_LOGOUT")
  eq(#RepSessionDB.history, 1, "the first session after the update is kept")
  RepSessionDB = { history = "broken", others = true }
  ns = boot(wow)
  eq(#RepSessionDB.history, 0, "a broken history becomes empty")
end)

test("logout keeps the session with its character, a reload starts with it in the history", function(wow)
  local watched, arathi
  local ns = boot(wow, function() watched, arathi = panel() end)
  wow.clock = wow.clock + 2 * HOUR
  watched.currentStanding, arathi.currentStanding = 4500, 12000
  wow.fire("UPDATE_FACTION")
  wow.fire("PLAYER_LOGOUT")
  local h = RepSessionDB.history
  eq(#h, 1)
  eq(h[1].char, "Yubi")
  eq(h[1].ended, wow.now)
  eq(h[1].seconds >= 2 * HOUR, true)
  eq(h[1].factions[1].name, "Hallowfall Arathi")
  eq(h[1].factions[1].gained, 2000)
  eq(h[1].factions[2].name, "The Severed Threads", "the watched faction is in it like any other")
  eq(h[1].factions[2].gained, 500)
  eq(ns.session.factions[2570].gained, 2000, "the running session itself is untouched")
end)

test("the saved history from the last login is listed by /rs history", function(wow)
  RepSessionDB = { others = true, history = {
    { ended = wow.now - 2 * HOUR - 5 * 60, seconds = 72 * 60, char = "Yubi",
      factions = { { id = 2570, name = "Hallowfall Arathi", gained = 2000 }, { id = 2600, name = "The Severed Threads", gained = -150 } }, more = 0 },
    { ended = wow.now - 3 * 24 * HOUR, seconds = 30 * 60, factions = { { name = "Council of Dornogal", gained = 600 } }, more = 4 },
  } }
  local ns = boot(wow)
  wow.slash("/rs history")
  eq(#wow.chat, 3)
  eq(wow.chat[1], P .. "Past sessions:")
  eq(wow.chat[2], P .. "2h 05m ago, played 1h 12m " .. GREY .. "(Yubi)|r: Hallowfall Arathi " .. GREEN .. "+2,000|r, The Severed Threads " .. RED .. "-150|r")
  eq(wow.chat[3], P .. "3d 0h ago, played 30m: Council of Dornogal " .. GREEN .. "+600|r, " .. GREY .. "and 4 more|r")
end)

test("/rs reset and the window's reset button put the session into the history", function(wow)
  local watched, arathi
  local ns = boot(wow, function() watched, arathi = panel() end)
  wow.clock = wow.clock + 600
  arathi.currentStanding = 10300
  wow.fire("UPDATE_FACTION")
  wow.slash("/rs reset")
  eq(wow.chat[1], P .. "Session started again.")
  eq(#RepSessionDB.history, 1)
  eq(RepSessionDB.history[1].factions[1].gained, 300)
  eq(RepSessionDB.history[1].seconds >= 600, true)
  eq(ns.session.factions[2570].gained, 0, "the new session starts at 0")
  eq(ns.session.start, wow.clock)
  wow.slash("/rs reset")
  eq(#RepSessionDB.history, 1, "a reset right after a reset keeps nothing")
  arathi.currentStanding = 10400
  wow.fire("UPDATE_FACTION")
  wow.slash("/rs show")
  RepSessionFrame.reset:Click()
  eq(#RepSessionDB.history, 2)
  eq(RepSessionDB.history[1].factions[1].gained, 100, "newest first")
  wow.chat = {}
  wow.slash("/rs history")
  eq(wow.chat[2], P .. "just now, played under a minute " .. GREY .. "(Yubi)|r: Hallowfall Arathi " .. GREEN .. "+100|r")
end)

test("the history stays at ten sessions over many resets", function(wow)
  local watched, arathi
  local ns = boot(wow, function() watched, arathi = panel() end)
  for i = 1, 13 do
    arathi.currentStanding = 10000 + i * 100
    wow.fire("UPDATE_FACTION")
    wow.slash("/rs reset")
  end
  eq(#RepSessionDB.history, 10)
  eq(RepSessionDB.history[1].factions[1].gained, 100)
  wow.chat = {}
  wow.slash("/rs history")
  eq(#wow.chat, 11)
end)

test("/rs history clear forgets the sessions; before login and without a gain nothing happens", function(wow)
  model()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  SlashCmdList.REPSESSION("history")
  SlashCmdList.REPSESSION("history clear")
  wow.fire("PLAYER_LOGOUT")
  eq(#wow.chat, 0, "before login nothing happens")
  eq(RepSessionDB, nil)
  wow.fire("PLAYER_LOGIN")
  local watched, arathi = panel()
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  wow.fire("PLAYER_LOGOUT")
  eq(#RepSessionDB.history, 0, "a session without a gain is not kept")
  arathi.currentStanding = 10200
  wow.fire("UPDATE_FACTION")
  wow.slash("/rs reset")
  eq(#RepSessionDB.history, 1)
  wow.chat = {}
  wow.slash("/rs  HISTORY CLEAR ")
  eq(wow.chat[1], P .. "History cleared.")
  eq(#RepSessionDB.history, 0)
  wow.slash("/rs history")
  eq(wow.chat[2], P .. "No past sessions yet. A session is kept when you log out or start a new one.")
  wow.slash("/rs history all")
  eq(wow.chat[5], P .. "/rs history lists your last sessions, /rs history clear deletes them.", "an unknown word shows the help")
end)

test("history: a secret character name is left out, the session is still kept", function(wow)
  local watched, arathi
  local ns = boot(wow, function() watched, arathi = panel() end)
  UnitName = function() return { secret = true } end
  arathi.currentStanding = 10200
  wow.fire("UPDATE_FACTION")
  wow.fire("PLAYER_LOGOUT")
  eq(#RepSessionDB.history, 1)
  eq(RepSessionDB.history[1].char, nil)
  UnitName = nil
  arathi.currentStanding = 10300
  wow.fire("UPDATE_FACTION")
  wow.slash("/rs reset")
  eq(#RepSessionDB.history, 2, "a client without UnitName keeps it too")
  eq(RepSessionDB.history[1].char, nil)
end)

test("German client: the history in German", function(wow)
  germanClient(wow)
  RepSessionDB = { history = {
    { ended = wow.now - 2 * HOUR - 5 * 60, seconds = 72 * 60, char = "Yubi",
      factions = { { name = "Arathi von Heilsturz", gained = 12000 } }, more = 2 },
  } }
  local ns = boot(wow)
  wow.slash("/rs history")
  eq(wow.chat[1], P .. "Vergangene Sitzungen:")
  eq(wow.chat[2], P .. "vor 2h 05m, 1h 12m gespielt " .. GREY .. "(Yubi)|r: Arathi von Heilsturz " .. GREEN .. "+12.000|r, " .. GREY .. "und 2 weitere|r")
  RepSessionDB.history[1].ended = wow.now - 10
  wow.slash("/rs history")
  eq(wow.chat[4], P .. "gerade eben, 1h 12m gespielt " .. GREY .. "(Yubi)|r: Arathi von Heilsturz " .. GREEN .. "+12.000|r, " .. GREY .. "und 2 weitere|r")
  wow.slash("/rs history clear")
  eq(wow.chat[5], P .. "Verlauf gelöscht.")
  wow.slash("/rs history")
  eq(wow.chat[6], P .. "Noch keine vergangenen Sitzungen. Eine Sitzung wird gespeichert, wenn du dich ausloggst oder eine neue startest.")
  wow.slash("/rs verlauf")
  eq(wow.chat[9], P .. "/rs history zeigt deine letzten Sitzungen, /rs history clear löscht sie.")
end)
