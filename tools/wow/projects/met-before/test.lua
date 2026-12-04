-- Tests for Met Before, run by tools/wow/client/run.lua.

-- The stand-in client has no group, units, zones or tooltip data; these are the game functions the addon reads.
local STAND_IN = { "GetNumGroupMembers", "IsInRaid", "UnitIsPlayer", "GetRealZoneText", "GetNormalizedRealmName", "TooltipDataProcessor" }
local game

local SECRET = { secret = true }

-- units = { party1 = { "Grumbash", "Argent Dawn" }, target = { "Ohm" }, ... }; a unit without an entry does not exist.
local function client(g)
  game = { size = 0, raid = false, zone = "Silvermoon City", realm = "Silvermoon", units = {}, npc = {}, posts = {} }
  for k, v in pairs(g or {}) do game[k] = v end
  game.units.player = game.units.player or { "Yubi" }
  GetNumGroupMembers = function() return game.size end
  IsInRaid = function() return game.raid end
  UnitIsPlayer = function(unit)
    if game.isPlayer ~= nil then return game.isPlayer end
    return game.units[unit] ~= nil and not game.npc[unit]
  end
  UnitName = function(unit)
    local u = game.units[unit]
    if not u then return nil end
    return u[1], u[2]
  end
  GetRealZoneText = function() return game.zone end
  GetNormalizedRealmName = function() return game.realm end
  Enum.TooltipDataType = { Unit = 2 }
  TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, fn) table.insert(game.posts, { kind = kind, fn = fn }) end,
  }
end

local function boot(wow, g, saved)
  client(g)
  MetBeforeDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "MetBefore")
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD")
  return ns
end

-- A party of the player plus the given members (party1..partyN).
local function party(wow, members)
  for k in pairs(game.units) do if k:match("^party") or k:match("^raid") then game.units[k] = nil end end
  for i, m in ipairs(members) do game.units["party" .. i] = m end
  game.raid = false
  game.size = #members > 0 and #members + 1 or 0
  wow.fire("GROUP_ROSTER_UPDATE")
end

local function leave(wow)
  party(wow, {})
  wow.fire("GROUP_LEFT")
end

-- A fake tooltip that shows a unit; returns its lines.
local function hover(unit)
  local tip = { lines = {}, shown = 0 }
  function tip:GetUnit() return "?", unit end
  function tip:AddLine(text) table.insert(self.lines, text) end
  function tip:Show() self.shown = self.shown + 1 end
  for _, post in ipairs(game.posts) do post.fn(tip, {}) end
  return tip.lines, tip
end

local function people() return MetBeforeDB.people end
local function lastChat(wow) return wow.chat[#wow.chat] end
local function chatSince(wow, from)
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  return table.concat(out, "\n")
end
local function has(text, part) return text:find(part, 1, true) ~= nil end
local P = "|cffffd100Met Before:|r "

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  game.units.target = { "Ohm" }
  hover("party1")
  wow.slash("/metbefore")
  wow.slash("/metbefore list")
  wow.slash("/metbefore note Grumbash nice tank")
  wow.slash("/metbefore note target healer")
  wow.slash("/metbefore forget Ohm")
  leave(wow)
  wow.slash("/metbefore search tank")
  wow.slash("/metbefore search")
  local allowed = { MetBeforeDB = true, SLASH_METBEFORE1 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("/mb stays with Mail Bell, only /metbefore is registered", function(wow)
  boot(wow)
  eq(SLASH_METBEFORE1, "/metbefore")
  eq(SLASH_METBEFORE2, nil, "no second alias")
  for key in pairs(SlashCmdList) do
    for i = 1, 9 do
      local alias = _G["SLASH_" .. key .. i]
      if not alias then break end
      if alias:lower() == "/mb" then error("/mb is registered by " .. key) end
    end
  end
  eq(pcall(wow.slash, "/mb"), false, "/mb does not reach the addon")
end)

test("login creates the saved table and keeps what was there", function(wow)
  local saved = { people = { ["ohm-silvermoon"] = { name = "Ohm-Silvermoon", times = 2, last = 5 } } }
  local ns = boot(wow, nil, saved)
  eq(MetBeforeDB.version, 2)
  eq(people()["ohm-silvermoon"].times, 2)
  eq(type(MetBeforeDB.session.seen), "table")
  eq(ns.db, MetBeforeDB)
end)

test("joining a group records each member with first seen, last seen, times and zone", function(wow)
  boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" }, { "Ohm" } })
  local g = people()["grumbash-argentdawn"]
  eq(g.name, "Grumbash-Argent Dawn")
  eq(g.times, 1)
  eq(g.first, wow.now)
  eq(g.last, wow.now)
  eq(g.zone, "Silvermoon City")
  local o = people()["ohm-silvermoon"]
  eq(o.name, "Ohm-Silvermoon", "a member without a realm is on the home realm")
  eq(o.times, 1)
  eq(people()["yubi-silvermoon"], nil, "the player is never recorded")
end)

test("a meeting counts once per group session, not on every roster update", function(wow)
  boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  wow.now = wow.now + 600
  game.zone = "The Rookery"
  party(wow, { { "Grumbash", "Argent Dawn" }, { "Ohm" } })
  wow.fire("GROUP_ROSTER_UPDATE")
  wow.fire("PLAYER_ENTERING_WORLD")
  local g = people()["grumbash-argentdawn"]
  eq(g.times, 1)
  eq(g.last, wow.now, "last seen moves on")
  eq(g.first, wow.now - 600, "first seen stays")
  eq(g.zone, "The Rookery")
  party(wow, { { "Ohm" } })
  party(wow, { { "Ohm" }, { "Grumbash", "Argent Dawn" } })
  eq(g.times, 1, "leaving and rejoining the same group is the same session")
  leave(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  eq(g.times, 2, "a new group is a new meeting")
end)

test("raid members are read from raid units, the player's own slot is skipped", function(wow)
  boot(wow)
  game.units.raid1 = { "Yubi" }
  game.units.raid2 = { "Grumbash", "Argent Dawn" }
  game.units.raid3 = { "Ohm" }
  game.raid, game.size = true, 3
  wow.fire("GROUP_ROSTER_UPDATE")
  eq(people()["grumbash-argentdawn"].times, 1)
  eq(people()["ohm-silvermoon"].times, 1)
  eq(people()["yubi-silvermoon"], nil)
end)

test("secret names and realms inside instances are skipped entirely", function(wow)
  boot(wow)
  party(wow, { { SECRET }, { "Grumbash", SECRET }, { "Ohm" } })
  local n = 0
  for _ in pairs(people()) do n = n + 1 end
  eq(n, 1, "only the plain name is recorded")
  eq(people()["ohm-silvermoon"].times, 1)
  game.zone = SECRET
  wow.now = wow.now + 60
  party(wow, { { "Ohm" } })
  eq(people()["ohm-silvermoon"].zone, "Silvermoon City", "a secret zone keeps the old one")
  game.size = SECRET
  wow.fire("GROUP_ROSTER_UPDATE")
  eq(people()["ohm-silvermoon"].times, 1, "a secret group size changes nothing")
  game.size, game.raid = 2, SECRET
  wow.fire("GROUP_ROSTER_UPDATE")
  eq(people()["ohm-silvermoon"].times, 1)
end)

test("non-players, unknown units and missing game functions are skipped", function(wow)
  local ns = boot(wow)
  game.npc.party1 = true
  party(wow, { { "Brann" }, { "Ohm" } })
  eq(people()["brann-silvermoon"], nil, "a follower NPC is not a player")
  eq(people()["ohm-silvermoon"].times, 1)
  game.units.party3 = nil
  game.size = 4
  wow.fire("GROUP_ROSTER_UPDATE")
  UnitIsPlayer = function() error("not available") end
  wow.fire("GROUP_ROSTER_UPDATE")
  GetNumGroupMembers = nil
  wow.fire("GROUP_ROSTER_UPDATE")
  eq(ns.UnitPlayer(SECRET), nil)
  eq(ns.UnitPlayer(nil), nil)
end)

test("a reload inside the group continues the session, a long break starts a new one", function(wow)
  boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  local saved = MetBeforeDB
  wow.now = wow.now + 120
  boot(wow, { size = 2, units = { party1 = { "Grumbash", "Argent Dawn" } } }, saved)
  eq(people()["grumbash-argentdawn"].times, 1, "reload: same session")
  saved = MetBeforeDB
  wow.now = wow.now + 7200
  boot(wow, { size = 2, units = { party1 = { "Grumbash", "Argent Dawn" } } }, saved)
  eq(people()["grumbash-argentdawn"].times, 2, "two hours later: new session")
end)

test("session rules in Core", function(wow)
  local ns = boot(wow)
  local s = { seen = {}, at = 1000 }
  eq(ns.ContinueSession(s, 1100, true), true)
  eq(ns.ContinueSession(s, 1100, false), false, "not in a group")
  eq(ns.ContinueSession(s, 1000 + 3600, true), false, "too long ago")
  eq(ns.ContinueSession(s, 900, true), false, "clock went back")
  eq(ns.ContinueSession(nil, 1100, true), false)
  eq(ns.ContinueSession({ at = 1000 }, 1100, true), false)
end)

test("keys: case, spaces and hyphens in realms do not matter", function(wow)
  local ns = boot(wow)
  eq(ns.Key("Grumbash", "Argent Dawn"), "grumbash-argentdawn")
  eq(ns.Key("grumbash", "ArgentDawn"), "grumbash-argentdawn")
  eq(ns.Key("Grumbash", "Azjol-Nerub"), "grumbash-azjolnerub")
  eq(ns.Key("Ohm", nil, "Silvermoon"), "ohm-silvermoon")
  eq(ns.Key("Ohm", "", "Silvermoon"), "ohm-silvermoon")
  eq(ns.Key("Ohm", nil, nil), nil)
  eq(ns.Key("", "Silvermoon"), nil)
  eq(ns.Key("Two Words", "Silvermoon"), nil)
  eq(ns.Key(SECRET, "Silvermoon"), nil)
  local a, b = ns.SplitTyped(" Grumbash-Argent Dawn ")
  eq(a, "Grumbash"); eq(b, "Argent Dawn")
  a, b = ns.SplitTyped("Ohm")
  eq(a, "Ohm"); eq(b, nil)
end)

test("only the newest 2000 players are kept, players with a note last", function(wow)
  local ns = boot(wow)
  local list = {}
  for i = 1, 6 do list["p" .. i] = { last = i } end
  list.p1.note = "keep"
  eq(ns.Prune(list, 4), 2)
  eq(list.p1 ~= nil, true, "the note keeps the oldest player")
  eq(list.p2, nil); eq(list.p3, nil)
  eq(list.p4 ~= nil, true)
  eq(ns.Prune(list, 4), 0)
  eq(ns.MAX_PEOPLE, 2000)
  for i = 1, 2001 do MetBeforeDB.people["x" .. i .. "-silvermoon"] = { last = i, times = 1 } end
  party(wow, { { "Grumbash", "Argent Dawn" } })
  local n = 0
  for _ in pairs(people()) do n = n + 1 end
  eq(n, 2000)
  eq(people()["grumbash-argentdawn"].times, 1, "the newest stays")
  eq(people()["x1-silvermoon"], nil)
  eq(people()["x2-silvermoon"], nil)
end)

test("the tooltip shows how often and when you met, and your note", function(wow)
  boot(wow)
  eq(#game.posts, 1)
  eq(game.posts[1].kind, 2, "unit tooltips")
  party(wow, { { "Grumbash", "Argent Dawn" } })
  leave(wow)
  wow.now = wow.now + 2 * 86400 + 100
  party(wow, { { "Grumbash", "Argent Dawn" } })
  leave(wow)
  wow.now = wow.now + 2 * 86400
  party(wow, { { "Grumbash", "Argent Dawn" } })
  leave(wow)
  wow.now = wow.now + 2 * 86400 + 5
  wow.slash("/metbefore note Grumbash-ArgentDawn Great tank, knows every route")
  game.units.mouseover = { "Grumbash", "Argent Dawn" }
  local lines, tip = hover("mouseover")
  eq(lines[1], "Met before: 3 times, last 2 days ago")
  eq(lines[2], "Note: Great tank, knows every route")
  eq(tip.shown, 1, "resized")
  game.units.mouseover = { "Stranger" }
  eq(#hover("mouseover"), 0, "someone never met gets nothing")
end)

test("no tooltip lines for secret units or names, non-players, or before login", function(wow)
  boot(wow)
  party(wow, { { "Ohm" } })
  game.units.mouseover = { "Ohm" }
  eq(#hover("mouseover"), 1)
  eq(#hover(SECRET), 0, "secret unit")
  game.units.mouseover = { SECRET }
  eq(#hover("mouseover"), 0, "secret name")
  game.units.mouseover = { "Ohm", SECRET }
  eq(#hover("mouseover"), 0, "secret realm")
  game.units.mouseover = { "Ohm" }
  game.isPlayer = SECRET
  eq(#hover("mouseover"), 0, "secret player flag")
  game.isPlayer = false
  eq(#hover("mouseover"), 0, "not a player")
  game.isPlayer = nil
  local tip = { lines = {} }
  function tip:GetUnit() error("broken") end
  function tip:AddLine(t) table.insert(self.lines, t) end
  game.posts[1].fn(tip, {})
  eq(#tip.lines, 0)
end)

test("without TooltipDataProcessor the addon still loads", function(wow)
  client()
  TooltipDataProcessor = nil
  MetBeforeDB = nil
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  eq(MetBeforeDB.version, 2)
end)

test("time texts", function(wow)
  local ns = boot(wow)
  eq(ns.AgoText(10), "just now")
  eq(ns.AgoText(3600), "1 hour ago")
  eq(ns.AgoText(5 * 3600 + 5), "5 hours ago")
  eq(ns.AgoText(86400), "1 day ago")
  eq(ns.AgoText(40 * 86400), "40 days ago")
  eq(ns.AgoText(-5), "just now")
  eq(ns.TimesText(1), "1 time")
  eq(ns.TimesText(4), "4 times")
  eq(ns.MetText({ times = 0, note = "x" }, 0), nil)
end)

test("/metbefore note sets, changes and removes a note, also on players never met", function(wow)
  boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  wow.slash("/metbefore note grumbash Great tank")
  eq(people()["grumbash-argentdawn"].note, "Great tank", "the only Grumbash, found without the realm")
  eq(lastChat(wow), P .. "Note on Grumbash-Argent Dawn: Great tank")
  wow.slash("/metbefore NOTE Grumbash-Argent Dawn Keeps Pulling")
  eq(people()["grumbash-argentdawn"].note, "Keeps Pulling", "a realm with a space, and the case of the note is kept")
  eq(people()["grumbash-argent"], nil)
  wow.slash("/metbefore note Grumbash-ArgentDawn Pulls well")
  eq(people()["grumbash-argentdawn"].note, "Pulls well")
  wow.slash("/metbefore note Grumbash")
  eq(people()["grumbash-argentdawn"].note, nil)
  eq(lastChat(wow), P .. "Note on Grumbash-Argent Dawn removed.")
  wow.slash("/metbefore note Ohm sold me a pet")
  eq(people()["ohm-silvermoon"].note, "sold me a pet")
  eq(people()["ohm-silvermoon"].times, 0)
  game.units.mouseover = { "Ohm" }
  local lines = hover("mouseover")
  eq(#lines, 1)
  eq(lines[1], "Note: sold me a pet")
  wow.slash("/metbefore note Nobody")
  eq(lastChat(wow), P .. "No note on Nobody to remove.")
  eq(people()["nobody-silvermoon"], nil)
  wow.slash("/metbefore note Ohm a |cffff0000red|r note " .. string.rep("x", 300))
  eq(people()["ohm-silvermoon"].note:sub(1, 16), "a ||cffff0000red", "pipes are escaped")
end)

test("/metbefore note target notes the current target, not an NPC or a secret one", function(wow)
  boot(wow)
  game.units.target = { "Grumbash", "Argent Dawn" }
  wow.slash("/metbefore note target Funny guy")
  eq(people()["grumbash-argentdawn"].note, "Funny guy")
  eq(people()["grumbash-argentdawn"].name, "Grumbash-Argent Dawn")
  game.npc.target = true
  wow.slash("/metbefore note TARGET x")
  eq(lastChat(wow), P .. "Your target is not a player whose name the game shows right now.")
  game.npc.target = nil
  game.units.target = { SECRET }
  wow.slash("/metbefore note target x")
  eq(lastChat(wow), P .. "Your target is not a player whose name the game shows right now.")
  game.units.target = nil
  wow.slash("/metbefore note target x")
  eq(people()["grumbash-argentdawn"].note, "Funny guy")
end)

test("a name on several realms needs the realm", function(wow)
  boot(wow)
  party(wow, { { "Ohm", "Argent Dawn" }, { "Ohm", "Kazzak" } })
  wow.slash("/metbefore note Ohm hi")
  eq(lastChat(wow), P .. "Several players are called Ohm, add the realm: Ohm-Argent Dawn, Ohm-Kazzak.")
  eq(people()["ohm-silvermoon"], nil, "no note on a third Ohm")
  wow.slash("/metbefore forget Ohm")
  eq(lastChat(wow), P .. "Several players are called Ohm, add the realm: Ohm-Argent Dawn, Ohm-Kazzak.")
  wow.slash("/metbefore forget Ohm-Kazzak")
  eq(people()["ohm-kazzak"], nil)
  eq(lastChat(wow), P .. "Ohm-Kazzak forgotten.")
  wow.slash("/metbefore note Ohm hi")
  eq(people()["ohm-argentdawn"].note, "hi", "now unique")
end)

test("/metbefore forget removes a player and keeps them out for the rest of the group", function(wow)
  boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  wow.slash("/metbefore forget Grumbash-Argent Dawn")
  eq(people()["grumbash-argentdawn"], nil)
  wow.fire("GROUP_ROSTER_UPDATE")
  eq(people()["grumbash-argentdawn"], nil, "not back on the next roster update")
  leave(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  eq(people()["grumbash-argentdawn"].times, 1, "a new group remembers them again")
  wow.slash("/metbefore forget Nobody")
  eq(lastChat(wow), P .. "No player called Nobody is remembered.")
  local from = #wow.chat
  wow.slash("/metbefore forget")
  eq(has(chatSince(wow, from), "/metbefore list shows"), true)
end)

test("/metbefore list shows the last 10 players, newest first", function(wow)
  boot(wow)
  wow.slash("/metbefore list")
  eq(lastChat(wow), P .. "No players remembered yet. Join a group and they appear here.")
  for i = 1, 12 do
    wow.now = wow.now + 60
    party(wow, { { "P" .. i, "Kazzak" } })
    leave(wow)
  end
  game.zone = "Dornogal"
  wow.now = wow.now + 3 * 3600
  party(wow, { { "P5", "Kazzak" } })
  leave(wow)
  wow.slash("/metbefore note P5-Kazzak good healer")
  local from = #wow.chat
  wow.slash("/metbefore list")
  eq(#wow.chat - from, 11, "header and ten players")
  eq(wow.chat[from + 1], P .. "The last 10 players you grouped with, newest first:")
  eq(wow.chat[from + 2], P .. "P5-Kazzak: 2 times, last just now in Dornogal - good healer")
  eq(wow.chat[from + 3], P .. "P12-Kazzak: 1 time, last 3 hours ago in Silvermoon City")
  eq(has(chatSince(wow, from), "P3-Kazzak"), true)
  eq(has(chatSince(wow, from), "P2-Kazzak"), false, "older players are not listed")
end)

test("/metbefore and /metbefore help show the commands, nothing runs before login", function(wow)
  client()
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/metbefore list")
  eq(#wow.chat, 0)
  wow.fire("PLAYER_LOGIN")
  local from = #wow.chat
  wow.slash("/metbefore")
  eq(has(chatSince(wow, from), "/metbefore note Name-Realm text"), true)
  eq(has(wow.chat[#wow.chat - 1], "/metbefore up Name-Realm or /metbefore down Name-Realm"), true, "1.2: the rating commands")
  eq(has(lastChat(wow), "/metbefore search text finds players"), true, "1.3: the search")
  from = #wow.chat
  wow.slash("/metbefore help")
  eq(has(chatSince(wow, from), "/metbefore forget Name-Realm"), true)
  from = #wow.chat
  wow.slash("/metbefore whatever")
  eq(has(chatSince(wow, from), "/metbefore list shows the last 10 players"), true)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- A German client: its language and the words it has (GlobalStrings). The stand-in client has none.
local function germanClient(wow)
  wow.locale = "deDE"
  NOTE_COLON = "Notiz:"
end

test("the note label comes from the game, English when the client has none", function(wow)
  local ns = boot(wow)
  eq(select(2, ns.TooltipLines({ note = "x" }, 0)), "Note: x")
  germanClient(wow)
  eq(select(2, ns.TooltipLines({ note = "x" }, 0)), "Notiz: x")
  NOTE_COLON = ""
  eq(select(2, ns.TooltipLines({ note = "x" }, 0)), "Note: x", "an empty one stays English")
  NOTE_COLON = SECRET
  eq(select(2, ns.TooltipLines({ note = "100% sure" }, 0)), "Note: 100% sure", "so does anything that is not a text")
end)

test("German client: the tooltip and the time texts in German", function(wow)
  germanClient(wow)
  local ns = boot(wow, { zone = "Silbermond" })
  party(wow, { { "Grumbash", "Argent Dawn" } })
  leave(wow)
  wow.now = wow.now + 2 * 86400 + 100
  party(wow, { { "Grumbash", "Argent Dawn" } })
  leave(wow)
  wow.now = wow.now + 2 * 86400 + 5
  wow.slash("/metbefore note Grumbash Guter Tank, kennt jeden Weg")
  game.units.mouseover = { "Grumbash", "Argent Dawn" }
  local lines = hover("mouseover")
  eq(lines[1], "Schon getroffen: 2-mal, zuletzt vor 2 Tagen")
  eq(lines[2], "Notiz: Guter Tank, kennt jeden Weg")
  eq(ns.AgoText(10), "gerade eben")
  eq(ns.AgoText(3600), "vor 1 Stunde")
  eq(ns.AgoText(5 * 3600), "vor 5 Stunden")
  eq(ns.AgoText(86400), "vor 1 Tag")
  eq(ns.TimesText(1), "1-mal")
  eq(ns.MetText({ times = 1, last = 0 }, 3600), "Schon getroffen: 1-mal, zuletzt vor 1 Stunde")
end)

test("German client: notes, forget and list in German, the command words stay English", function(wow)
  germanClient(wow)
  boot(wow, { zone = "Silbermond" })
  wow.slash("/metbefore list")
  eq(lastChat(wow), P .. "Noch keine Spieler gemerkt. Tritt einer Gruppe bei, dann erscheinen sie hier.")
  party(wow, { { "Ohm", "Argent Dawn" }, { "Ohm", "Kazzak" }, { "Grumbash", "Argent Dawn" } })
  wow.slash("/metbefore note Ohm hallo")
  eq(lastChat(wow), P .. "Mehrere Spieler heißen Ohm, gib den Realm mit an: Ohm-Argent Dawn, Ohm-Kazzak.")
  wow.slash("/metbefore note Grumbash Guter Tank")
  eq(lastChat(wow), P .. "Notiz zu Grumbash-Argent Dawn: Guter Tank")
  wow.slash("/metbefore note Grumbash")
  eq(lastChat(wow), P .. "Notiz zu Grumbash-Argent Dawn gelöscht.")
  wow.slash("/metbefore note Niemand")
  eq(lastChat(wow), P .. "Zu Niemand gibt es keine Notiz zum Löschen.")
  wow.slash("/metbefore note -Kazzak x")
  eq(lastChat(wow), P .. "-Kazzak ist kein Name, den das Addon verwenden kann.")
  wow.slash("/metbefore note target x")
  eq(lastChat(wow), P .. "Dein Ziel ist kein Spieler, dessen Namen das Spiel gerade zeigt.")
  wow.slash("/metbefore vergessen Ohm-Kazzak")
  eq(people()["ohm-kazzak"] ~= nil, true, "German command words are not commands")
  eq(wow.chat[#wow.chat - 2], P .. "/metbefore list zeigt die letzten 10 Spieler aus deinen Gruppen, /metbefore note Name-Realm Text setzt deine Notiz (ohne Text wird sie gelöscht), /metbefore note target Text notiert etwas zu deinem Ziel, /metbefore forget Name-Realm entfernt einen Spieler.")
  wow.slash("/metbefore forget Ohm-Kazzak")
  eq(lastChat(wow), P .. "Ohm-Kazzak vergessen.")
  wow.slash("/metbefore forget Niemand")
  eq(lastChat(wow), P .. "Kein gemerkter Spieler heißt Niemand.")
  wow.slash("/metbefore note Mira-Kazzak hat mir ein Haustier verkauft")
  leave(wow)
  wow.now = wow.now + 3 * 3600
  local from = #wow.chat
  wow.slash("/metbefore list")
  eq(wow.chat[from + 1], P .. "Die letzten 3 Spieler aus deinen Gruppen, neueste zuerst:")
  eq(wow.chat[from + 2], P .. "Grumbash-Argent Dawn: 1-mal, zuletzt vor 3 Stunden in Silbermond")
  eq(wow.chat[from + 4], P .. "Mira-Kazzak: noch nicht getroffen - hat mir ein Haustier verkauft")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
  end
  eq(n, 44, "every text on screen has its German one")
end)

test("an English client keeps the English texts and the game's English words", function(wow)
  wow.locale = "enUS"
  NOTE_COLON = "Note:"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  wow.slash("/metbefore note Grumbash Great tank")
  eq(lastChat(wow), P .. "Note on Grumbash-Argent Dawn: Great tank")
  game.units.mouseover = { "Grumbash", "Argent Dawn" }
  local lines = hover("mouseover")
  eq(lines[1], "Met before: 1 time, last just now")
  eq(lines[2], "Note: Great tank")
end)

-- 1.2: thumbs rating -----------------------------------------------------------------------------------

test("/metbefore up and down rate a player by Name-Realm, a new rating replaces the old one", function(wow)
  boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  wow.slash("/metbefore up Grumbash-Argent Dawn")
  eq(people()["grumbash-argentdawn"].rating, "up", "a realm with a space")
  eq(lastChat(wow), P .. "Thumbs up for Grumbash-Argent Dawn.")
  wow.slash("/metbefore DOWN grumbash")
  eq(people()["grumbash-argentdawn"].rating, "down", "the only Grumbash, found without the realm")
  eq(lastChat(wow), P .. "Thumbs down for Grumbash-Argent Dawn.")
  eq(people()["grumbash-argentdawn"].times, 1, "rating does not count a meeting")
  wow.slash("/metbefore up Mira-Kazzak")
  eq(people()["mira-kazzak"].rating, "up", "a player never met is added")
  eq(people()["mira-kazzak"].times, 0)
  eq(people()["mira-kazzak"].name, "Mira-Kazzak")
  wow.slash("/metbefore up -Kazzak")
  eq(lastChat(wow), P .. "-Kazzak is not a name the addon can use.")
end)

test("/metbefore up without a name or with target rates the target, not an NPC or a secret one", function(wow)
  boot(wow)
  game.units.target = { "Grumbash", "Argent Dawn" }
  wow.slash("/metbefore up")
  eq(people()["grumbash-argentdawn"].rating, "up")
  eq(people()["grumbash-argentdawn"].name, "Grumbash-Argent Dawn")
  game.units.target = { "Ohm" }
  wow.slash("/metbefore down TARGET")
  eq(people()["ohm-silvermoon"].rating, "down", "target on the home realm")
  game.npc.target = true
  wow.slash("/metbefore up")
  eq(lastChat(wow), P .. "Your target is not a player whose name the game shows right now.")
  eq(people()["ohm-silvermoon"].rating, "down")
  game.npc.target = nil
  game.units.target = { SECRET }
  wow.slash("/metbefore up target")
  eq(lastChat(wow), P .. "Your target is not a player whose name the game shows right now.")
  game.units.target = { "Ohm", SECRET }
  wow.slash("/metbefore unrate")
  eq(people()["ohm-silvermoon"].rating, "down", "a secret realm changes nothing")
  game.units.target = nil
  wow.slash("/metbefore down")
  eq(people()["grumbash-argentdawn"].rating, "up", "no target changes nothing")
end)

test("/metbefore unrate removes only the rating, the note and the meetings stay", function(wow)
  boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  wow.slash("/metbefore note Grumbash Great tank")
  wow.slash("/metbefore down Grumbash")
  wow.slash("/metbefore unrate Grumbash-ArgentDawn")
  local g = people()["grumbash-argentdawn"]
  eq(g.rating, nil)
  eq(g.note, "Great tank")
  eq(g.times, 1)
  eq(lastChat(wow), P .. "Rating on Grumbash-Argent Dawn removed.")
  wow.slash("/metbefore unrate Grumbash")
  eq(lastChat(wow), P .. "No rating on Grumbash to remove.")
  wow.slash("/metbefore unrate Nobody")
  eq(lastChat(wow), P .. "No rating on Nobody to remove.")
  eq(people()["nobody-silvermoon"], nil, "removing never adds a player")
  game.units.target = { "Grumbash", "Argent Dawn" }
  wow.slash("/metbefore up")
  wow.slash("/metbefore unrate target")
  eq(g.rating, nil, "unrate target")
  wow.slash("/metbefore forget Grumbash")
  wow.slash("/metbefore up Grumbash-Argent Dawn")
  eq(people()["grumbash-argentdawn"].note, nil, "forget removes the player with note and rating")
  eq(people()["grumbash-argentdawn"].rating, "up")
end)

test("a name on several realms needs the realm for a rating too", function(wow)
  boot(wow)
  party(wow, { { "Ohm", "Argent Dawn" }, { "Ohm", "Kazzak" } })
  wow.slash("/metbefore up Ohm")
  eq(lastChat(wow), P .. "Several players are called Ohm, add the realm: Ohm-Argent Dawn, Ohm-Kazzak.")
  eq(people()["ohm-silvermoon"], nil, "no rating on a third Ohm")
  wow.slash("/metbefore unrate Ohm")
  eq(lastChat(wow), P .. "Several players are called Ohm, add the realm: Ohm-Argent Dawn, Ohm-Kazzak.")
  wow.slash("/metbefore up Ohm-Kazzak")
  eq(people()["ohm-kazzak"].rating, "up")
  eq(people()["ohm-argentdawn"].rating, nil)
end)

test("the tooltip shows the rating in green or red between the meetings and the note", function(wow)
  local ns = boot(wow)
  party(wow, { { "Grumbash", "Argent Dawn" } })
  wow.slash("/metbefore note Grumbash Great tank")
  wow.slash("/metbefore up Grumbash")
  game.units.mouseover = { "Grumbash", "Argent Dawn" }
  local colors = {}
  local tip = { lines = {} }
  function tip:GetUnit() return "?", "mouseover" end
  function tip:AddLine(text, r, g, b) table.insert(self.lines, text); colors[#self.lines] = { r, g, b } end
  function tip:Show() end
  game.posts[1].fn(tip, {})
  eq(tip.lines[1], "Met before: 1 time, last just now")
  eq(tip.lines[2], "Your rating: Thumbs up")
  eq(tip.lines[3], "Note: Great tank")
  eq(colors[2][2], 1, "green"); eq(colors[2][1] < 1, true)
  wow.slash("/metbefore down Grumbash")
  tip.lines, colors = {}, {}
  game.posts[1].fn(tip, {})
  eq(tip.lines[2], "Your rating: Thumbs down")
  eq(colors[2][1], 1, "red"); eq(colors[2][2] < 1, true)
  wow.slash("/metbefore up Stranger-Kazzak")
  game.units.mouseover = { "Stranger", "Kazzak" }
  local lines = hover("mouseover")
  eq(#lines, 1, "a rated player never met shows only the rating")
  eq(lines[1], "Your rating: Thumbs up")
  game.units.mouseover = { "Stranger", SECRET }
  eq(#hover("mouseover"), 0, "secret realm: nothing")
  eq(select(3, ns.TooltipLines({ times = 1, last = 0, rating = "maybe" }, 0)), nil, "an unknown saved rating shows nothing")
end)

test("/metbefore list shows the rating, list up and list down show only those players", function(wow)
  boot(wow)
  wow.slash("/metbefore list up")
  eq(lastChat(wow), P .. "No player has a thumbs up from you yet.")
  wow.slash("/metbefore list down")
  eq(lastChat(wow), P .. "No player has a thumbs down from you yet.")
  for i = 1, 4 do
    wow.now = wow.now + 60
    party(wow, { { "P" .. i, "Kazzak" } })
    leave(wow)
  end
  wow.slash("/metbefore up P1-Kazzak")
  wow.slash("/metbefore up P3-Kazzak")
  wow.slash("/metbefore down P2-Kazzak")
  wow.slash("/metbefore note P3-Kazzak good healer")
  local from = #wow.chat
  wow.slash("/metbefore list")
  eq(wow.chat[from + 3], P .. "P3-Kazzak: 1 time, last just now in Silvermoon City [|cff40ff40Thumbs up|r] - good healer")
  eq(wow.chat[from + 2], P .. "P4-Kazzak: 1 time, last just now in Silvermoon City", "no rating, no brackets")
  eq(wow.chat[from + 4], P .. "P2-Kazzak: 1 time, last just now in Silvermoon City [|cffff4040Thumbs down|r]")
  from = #wow.chat
  wow.slash("/metbefore list UP")
  eq(#wow.chat - from, 3, "header and two players")
  eq(wow.chat[from + 1], P .. "The last 2 players with a thumbs up, newest first:")
  eq(has(wow.chat[from + 2], "P3-Kazzak"), true)
  eq(has(wow.chat[from + 3], "P1-Kazzak"), true)
  from = #wow.chat
  wow.slash("/metbefore list down")
  eq(wow.chat[from + 1], P .. "The last 1 players with a thumbs down, newest first:")
  eq(has(wow.chat[from + 2], "P2-Kazzak"), true)
  eq(#wow.chat - from, 2)
end)

test("rated players are kept like noted ones when the list is full", function(wow)
  local ns = boot(wow)
  local list = {}
  for i = 1, 6 do list["p" .. i] = { last = i } end
  list.p1.rating = "down"
  list.p2.rating = "up"
  list.p3.rating = "maybe"
  eq(ns.Prune(list, 4), 2)
  eq(list.p1 ~= nil, true, "thumbs down is kept")
  eq(list.p2 ~= nil, true, "thumbs up is kept")
  eq(list.p3, nil, "an unknown rating does not protect")
  eq(list.p4, nil)
end)

test("SetRating and Rating in Core", function(wow)
  local ns = boot(wow)
  local list = {}
  local p, key, before = ns.SetRating(list, "Ohm", "up", "Silvermoon")
  eq(key, "ohm-silvermoon"); eq(p.rating, "up"); eq(before, nil)
  p, key, before = ns.SetRating(list, "Ohm", "down", "Silvermoon")
  eq(before, "up"); eq(p.rating, "down")
  eq(ns.SetRating(list, "Ohm", "sideways", "Silvermoon"), nil, "only up and down")
  eq(list["ohm-silvermoon"].rating, "down")
  p, key, before = ns.SetRating(list, "Ohm", nil, "Silvermoon")
  eq(p.rating, nil); eq(before, "down")
  eq(ns.SetRating(list, "Ohm", nil, "Silvermoon"), nil, "nothing to remove")
  eq(ns.SetRating(list, SECRET, "up", "Silvermoon"), nil)
  eq(ns.SetRating(list, "Two Words", "up", "Silvermoon"), nil)
  eq(ns.Rating({ rating = "up" }), "up")
  eq(ns.Rating({ rating = 1 }), nil)
  eq(ns.Rating(nil), nil)
  eq(ns.RatingText("down"), "Thumbs down")
  eq(ns.RatingText(nil), nil)
end)

test("saved data from 1.0 and 1.1 is kept: players, notes, meetings and the current group", function(wow)
  local saved = {
    version = 1,
    people = {
      ["grumbash-argentdawn"] = { name = "Grumbash-Argent Dawn", times = 3, first = 100, last = wow.now - 60, zone = "Dornogal", note = "Great tank" },
      ["ohm-silvermoon"] = { name = "Ohm-Silvermoon", times = 0, note = "sold me a pet" },
    },
    session = { seen = { ["grumbash-argentdawn"] = true }, skip = {}, at = wow.now - 60 },
  }
  boot(wow, { size = 2, units = { party1 = { "Grumbash", "Argent Dawn" } } }, saved)
  eq(MetBeforeDB.version, 2)
  local g = people()["grumbash-argentdawn"]
  eq(g.times, 3, "the reload inside the group does not count again")
  eq(g.first, 100); eq(g.zone, "Silvermoon City", "still in the group: zone moves on"); eq(g.note, "Great tank"); eq(g.rating, nil)
  eq(people()["ohm-silvermoon"].note, "sold me a pet")
  game.units.mouseover = { "Grumbash", "Argent Dawn" }
  local lines = hover("mouseover")
  eq(#lines, 2, "no rating line until one is given")
  wow.slash("/metbefore down Grumbash")
  eq(g.rating, "down"); eq(g.note, "Great tank"); eq(g.times, 3)
  eq(#hover("mouseover"), 3)
  local again = MetBeforeDB
  boot(wow, nil, again)
  eq(people()["grumbash-argentdawn"].rating, "down", "the rating survives a reload")
  eq(MetBeforeDB.version, 2)
  boot(wow, nil, { people = "broken" })
  eq(type(MetBeforeDB.people), "table", "a broken saved table starts fresh")
  boot(wow, nil, { version = 3, people = {} })
  eq(MetBeforeDB.version, 3, "a newer version number is not turned back")
end)

test("German client: rating texts and the rating list in German", function(wow)
  germanClient(wow)
  boot(wow, { zone = "Silbermond" })
  party(wow, { { "Grumbash", "Argent Dawn" } })
  wow.slash("/metbefore up Grumbash")
  eq(lastChat(wow), P .. "Daumen hoch für Grumbash-Argent Dawn.")
  wow.slash("/metbefore down Grumbash")
  eq(lastChat(wow), P .. "Daumen runter für Grumbash-Argent Dawn.")
  game.units.mouseover = { "Grumbash", "Argent Dawn" }
  eq(hover("mouseover")[2], "Deine Wertung: Daumen runter")
  wow.slash("/metbefore list down")
  eq(wow.chat[#wow.chat - 1], P .. "Die letzten 1 Spieler mit Daumen runter, neueste zuerst:")
  eq(lastChat(wow), P .. "Grumbash-Argent Dawn: 1-mal, zuletzt gerade eben in Silbermond [|cffff4040Daumen runter|r]")
  wow.slash("/metbefore unrate Grumbash")
  eq(lastChat(wow), P .. "Wertung zu Grumbash-Argent Dawn gelöscht.")
  wow.slash("/metbefore unrate Grumbash")
  eq(lastChat(wow), P .. "Zu Grumbash gibt es keine Wertung zum Löschen.")
  wow.slash("/metbefore list up")
  eq(lastChat(wow), P .. "Noch kein Spieler hat von dir Daumen hoch.")
  wow.slash("/metbefore")
  eq(wow.chat[#wow.chat - 1], P .. "/metbefore up Name-Realm oder /metbefore down Name-Realm gibt einem Spieler Daumen hoch oder runter (ohne Name: deinem Ziel), /metbefore unrate Name-Realm löscht die Wertung, /metbefore list up oder /metbefore list down zeigt nur diese Spieler.")
end)

-- 1.3: search ------------------------------------------------------------------------------------------

local DAY = 86400
local function fakeDay(t) return "day" .. tostring(t) end

test("Search in Core: name, realm with or without spaces, zone, note and rating, any case", function(wow)
  local ns = boot(wow)
  local list = {
    ["grumbash-argentdawn"] = { name = "Grumbash-Argent Dawn", times = 2, last = 300, zone = "Dornogal", note = "Great tank" },
    ["ohm-kazzak"] = { name = "Ohm-Kazzak", times = 1, last = 200, zone = "Silvermoon City", rating = "down" },
    ["mira-silvermoon"] = { name = "Mira-Silvermoon", times = 0, note = "sold me a pet", rating = "up" },
  }
  local function names(rows)
    local out = {}
    for i, p in ipairs(rows) do out[i] = p.name end
    return table.concat(out, ", ")
  end
  local rows, total = ns.Search(list, "GRUM", 10)
  eq(names(rows), "Grumbash-Argent Dawn"); eq(total, 1)
  eq(names(ns.Search(list, "argent dawn", 10)), "Grumbash-Argent Dawn", "a realm with a space, both words")
  eq(names(ns.Search(list, "argentdawn", 10)), "Grumbash-Argent Dawn", "the realm typed without the space")
  eq(names(ns.Search(list, "dornogal", 10)), "Grumbash-Argent Dawn", "zone")
  eq(names(ns.Search(list, "PET", 10)), "Mira-Silvermoon", "note")
  eq(names(ns.Search(list, "silvermoon", 10)), "Ohm-Kazzak, Mira-Silvermoon", "zone and realm, newest first, never met last")
  eq(names(ns.Search(list, "thumbs down", 10)), "Ohm-Kazzak", "rating")
  eq(names(ns.Search(list, "  tank   great ", 10)), "Grumbash-Argent Dawn", "every word, in any order")
  eq(select(2, ns.Search(list, "tank kazzak", 10)), 0, "every word has to fit")
  eq(select(2, ns.Search(list, "a", 10)), 3)
  eq(names(ns.Search({ ["x-y"] = { name = "X-Y", rating = "maybe", note = 5, zone = {} } }, "maybe", 10)), "", "an unknown rating or broken fields are not searched")
end)

test("Search in Core: an empty search finds nothing, broken saved entries are skipped", function(wow)
  local ns = boot(wow)
  local list = { ["ohm-kazzak"] = { name = "Ohm-Kazzak", times = 1, last = 5 }, broken = "x", ["n-r"] = {} }
  eq(ns.Search(list, "", 10), nil)
  eq(ns.Search(list, "   ", 10), nil)
  eq(ns.Search(list, nil, 10), nil)
  eq(ns.Search(list, SECRET, 10), nil, "a secret value is no search")
  local rows, total = ns.Search(list, "ohm", 10)
  eq(#rows, 1); eq(total, 1)
  rows, total = ns.Search(list, "n-r", 10)
  eq(total, 1, "a saved entry without a name is found by its key")
  eq(ns.ListText(rows[1], 0), "?: not met yet")
end)

test("Search in Core: pattern characters are plain text", function(wow)
  local ns = boot(wow)
  local list = {
    ["ohm-azjolnerub"] = { name = "Ohm-Azjol-Nerub", times = 1, last = 3, note = "100% sure, [dps] (maybe)" },
    ["mira-kazzak"] = { name = "Mira-Kazzak", times = 1, last = 2, note = "a.b c+d" },
    ["zed-kazzak"] = { name = "Zed-Kazzak", times = 1, last = 1, note = "x ||cffff0000red" },
  }
  eq(select(2, ns.Search(list, "-", 10)), 3, "a hyphen is in every name")
  eq(select(2, ns.Search(list, "azjol-nerub", 10)), 1)
  eq(select(2, ns.Search(list, "100%", 10)), 1)
  eq(select(2, ns.Search(list, "%", 10)), 1, "a lone % is no error")
  eq(select(2, ns.Search(list, "%a", 10)), 0, "%a is not a letter class")
  eq(select(2, ns.Search(list, ".", 10)), 1, "a dot is a dot, not any character")
  eq(select(2, ns.Search(list, "[dps]", 10)), 1)
  eq(select(2, ns.Search(list, "[", 10)), 1)
  eq(select(2, ns.Search(list, "(maybe)", 10)), 1)
  eq(select(2, ns.Search(list, "c+d", 10)), 1)
  eq(select(2, ns.Search(list, "^", 10)), 0)
  eq(select(2, ns.Search(list, "|cffff0000red", 10)), 1, "a | typed finds the escaped one in the note")
end)

test("Search in Core: umlauts and accents in any case", function(wow)
  local ns = boot(wow)
  local list = {
    ["äsrïl-kazzak"] = { name = "Äsrïl-Kazzak", times = 1, last = 3 },
    ["öde-silvermoon"] = { name = "Öde-Silvermoon", times = 1, last = 2, zone = "Schöne Höhle", note = "Großer Heiler" },
    ["élan-silvermoon"] = { name = "Élan-Silvermoon", times = 1, last = 1 },
  }
  eq(ns.Fold("ÄÖÜÉÀÞ×ß abc XYZ"), "äöüéàþ×ß abc xyz")
  eq(ns.Fold(nil), "")
  eq(select(2, ns.Search(list, "äsr", 10)), 1)
  eq(select(2, ns.Search(list, "ÄSRÏL", 10)), 1)
  eq(select(2, ns.Search(list, "öde", 10)), 1)
  eq(select(2, ns.Search(list, "HÖHLE", 10)), 1, "zone with an umlaut")
  eq(select(2, ns.Search(list, "GROSSER", 10)), 0, "ß stays ß")
  eq(select(2, ns.Search(list, "groß", 10)), 1)
  eq(select(2, ns.Search(list, "ÉLAN", 10)), 1)
  eq(select(2, ns.Search(list, "elan", 10)), 0, "accents are not dropped")
end)

test("Search in Core: limit, newest first, and the day of the last meeting", function(wow)
  local ns = boot(wow)
  local list = {}
  for i = 1, 25 do list["p" .. i .. "-kazzak"] = { name = "P" .. i .. "-Kazzak", times = 1, last = i * 10 } end
  local rows, total = ns.Search(list, "kazzak", 10)
  eq(#rows, 10); eq(total, 25)
  eq(rows[1].name, "P25-Kazzak"); eq(rows[10].name, "P16-Kazzak")
  rows = ns.Search(list, "kazzak")
  eq(#rows, ns.LIST, "the list size by default")
  rows, total = ns.Search(list, "day70", 10, fakeDay)
  eq(total, 1); eq(rows[1].name, "P7-Kazzak")
  eq(select(2, ns.Search(list, "day70", 10)), 0, "without a day function no dates")
  list.never = { name = "Never-Kazzak", times = 0, last = 70 }
  eq(select(2, ns.Search(list, "day70", 10, fakeDay)), 1, "a player never met has no day")
  eq(ns.Shorten("abc", 2), "ab")
  eq(ns.Shorten("aä", 2), "a", "an umlaut is not cut in half")
  eq(ns.Shorten("aä", 3), "aä")
  eq(#ns.SearchWords(string.rep("x", 150))[1], ns.MAX_QUERY)
  eq(ns.ListText({ name = "Ohm-Kazzak", times = 1, last = 0, zone = "Dornogal" }, 0, "2026-11-30"),
    "Ohm-Kazzak: 1 time, last just now (2026-11-30) in Dornogal")
end)

test("/metbefore search lists the matches newest first, with the day of the last meeting", function(wow)
  boot(wow)
  wow.slash("/metbefore search tank")
  eq(lastChat(wow), P .. "No remembered player matches \"tank\".")
  party(wow, { { "Grumbash", "Argent Dawn" } })
  leave(wow)
  wow.now = wow.now + 2 * DAY
  game.zone = "Dornogal"
  party(wow, { { "Ohm", "Kazzak" } })
  leave(wow)
  wow.slash("/metbefore note Grumbash Great tank")
  wow.slash("/metbefore up Ohm")
  wow.slash("/metbefore note Mira-Kazzak sold me a pet")
  local from = #wow.chat
  wow.slash("/metbefore SEARCH Kazzak")
  eq(#wow.chat - from, 3, "header and two players")
  eq(wow.chat[from + 1], P .. "Players matching \"Kazzak\", newest first:")
  eq(wow.chat[from + 2], P .. "Ohm-Kazzak: 1 time, last just now (" .. date("%Y-%m-%d", wow.now) .. ") in Dornogal [|cff40ff40Thumbs up|r]")
  eq(wow.chat[from + 3], P .. "Mira-Kazzak: not met yet - sold me a pet", "never met: no day")
  from = #wow.chat
  wow.slash("/metbefore search great TANK")
  eq(#wow.chat - from, 2)
  eq(wow.chat[from + 2], P .. "Grumbash-Argent Dawn: 1 time, last 2 days ago (" .. date("%Y-%m-%d", wow.now - 2 * DAY) .. ") in Silvermoon City - Great tank")
  from = #wow.chat
  wow.slash("/metbefore search " .. date("%Y-%m-%d", wow.now - 2 * DAY))
  eq(has(chatSince(wow, from), "Grumbash-Argent Dawn"), true, "found by the day")
  eq(has(chatSince(wow, from), "Ohm-Kazzak"), date("%Y-%m-%d", wow.now - 2 * DAY) == date("%Y-%m-%d", wow.now))
  from = #wow.chat
  wow.slash("/metbefore search")
  eq(#wow.chat - from, 1)
  eq(has(lastChat(wow), "/metbefore search text finds players"), true, "no words: the help line")
  wow.slash("/metbefore search |cffff0000x")
  eq(lastChat(wow), P .. "No remembered player matches \"||cffff0000x\".", "a typed colour code is shown, not used")
end)

test("/metbefore search shows at most 10 players and how many more match", function(wow)
  boot(wow)
  for i = 1, 12 do
    wow.now = wow.now + 60
    party(wow, { { "P" .. i, "Kazzak" } })
    leave(wow)
  end
  local from = #wow.chat
  wow.slash("/metbefore search kazzak")
  eq(#wow.chat - from, 12, "header, ten players and the rest")
  eq(has(wow.chat[from + 2], "P12-Kazzak"), true)
  eq(lastChat(wow), P .. "2 more players match, add a word to narrow the search.")
  MetBeforeDB.people["p1-kazzak"] = nil
  wow.slash("/metbefore search kazzak")
  eq(lastChat(wow), P .. "1 more player matches, add a word to narrow the search.")
  MetBeforeDB.people["p2-kazzak"] = nil
  from = #wow.chat
  wow.slash("/metbefore search kazzak")
  eq(#wow.chat - from, 11, "exactly ten: no more line")
  eq(has(lastChat(wow), "P3-Kazzak"), true)
end)

test("/metbefore search works on saved data from 1.2 and changes nothing", function(wow)
  local saved = {
    version = 2,
    people = {
      ["grumbash-argentdawn"] = { name = "Grumbash-Argent Dawn", times = 3, first = 100, last = wow.now - 60, zone = "Dornogal", note = "Great tank", rating = "up" },
      ["ohm-silvermoon"] = { name = "Ohm-Silvermoon", times = 0, note = "sold me a pet" },
    },
  }
  boot(wow, nil, saved)
  eq(MetBeforeDB.version, 2, "no new saved data in 1.3")
  wow.slash("/metbefore search thumbs")
  eq(has(lastChat(wow), "Grumbash-Argent Dawn: 3 times"), true)
  wow.slash("/metbefore search pet")
  eq(lastChat(wow), P .. "Ohm-Silvermoon: not met yet - sold me a pet")
  local g = people()["grumbash-argentdawn"]
  eq(g.times, 3); eq(g.note, "Great tank"); eq(g.rating, "up"); eq(g.last, wow.now - 60)
  local n = 0
  for _ in pairs(people()) do n = n + 1 end
  eq(n, 2, "searching adds nobody")
end)

test("German client: search texts in German, the command word stays English", function(wow)
  germanClient(wow)
  boot(wow, { zone = "Silbermond" })
  wow.slash("/metbefore search Tank")
  eq(lastChat(wow), P .. "Kein gemerkter Spieler passt zur Suche „Tank“.")
  for i = 1, 12 do
    wow.now = wow.now + 60
    party(wow, { { "Spieler" .. i, "Kazzak" } })
    leave(wow)
  end
  wow.slash("/metbefore down Spieler12-Kazzak")
  local from = #wow.chat
  wow.slash("/metbefore search daumen")
  eq(wow.chat[from + 1], P .. "Spieler zur Suche „daumen“, neueste zuerst:")
  eq(wow.chat[from + 2], P .. "Spieler12-Kazzak: 1-mal, zuletzt gerade eben (" .. date("%Y-%m-%d", wow.now) .. ") in Silbermond [|cffff4040Daumen runter|r]",
    "the German rating text is searched")
  wow.slash("/metbefore search kazzak")
  eq(lastChat(wow), P .. "2 weitere Spieler passen, ein weiteres Wort grenzt die Suche ein.")
  MetBeforeDB.people["spieler1-kazzak"] = nil
  wow.slash("/metbefore search kazzak")
  eq(lastChat(wow), P .. "1 weiterer Spieler passt, ein weiteres Wort grenzt die Suche ein.")
  wow.slash("/metbefore suche kazzak")
  eq(has(lastChat(wow), "/metbefore search Text findet Spieler"), true, "German command words are not commands")
  wow.slash("/metbefore search")
  eq(lastChat(wow), P .. "/metbefore search Text findet Spieler nach Name, Realm, Zone, Notiz, Wertung oder dem Tag eures letzten Treffens (wie 2026-11-30); jedes Wort muss passen.")
end)

test("search without a working date function still finds by everything else", function(wow)
  boot(wow)
  party(wow, { { "Ohm", "Kazzak" } })
  date = function() error("not available") end
  wow.slash("/metbefore search ohm")
  eq(lastChat(wow), P .. "Ohm-Kazzak: 1 time, last just now in Silvermoon City")
  date = nil
  wow.slash("/metbefore search kazzak")
  eq(lastChat(wow), P .. "Ohm-Kazzak: 1 time, last just now in Silvermoon City")
end)
