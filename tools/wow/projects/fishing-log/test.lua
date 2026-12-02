-- Tests for Fishing Log, run by tools/wow/client/run.lua.

-- The stand-in client has no loot window or zones; these are the game functions the addon reads.
local game

local function client(g)
  game = { fishing = true, zone = "Hallowfall", slots = {} }
  for k, v in pairs(g or {}) do game[k] = v end
  IsFishingLoot = function() return game.fishing end
  GetRealZoneText = function() return game.zone end
  GetNumLootItems = function() if game.count ~= nil then return game.count end return #game.slots end
  -- slot = { kind = "item"|"money"|"currency", quantity = n }
  local KIND = { item = 1, money = 2, currency = 3 }
  GetLootSlotType = function(i)
    local s = game.slots[i]
    if not s then return 0 end
    if s.kindValue ~= nil then return s.kindValue end
    return KIND[s.kind]
  end
  GetLootSlotInfo = function(i)
    local s = game.slots[i]
    if not s then return nil end
    local currencyID = s.kind == "currency" and 3008 or nil
    local quantity = s.kind == "money" and 0 or s.quantity
    local name = s.kind == "money" and "12 Copper" or s.name
    if name == nil then name = "Something" end
    return 132291, name, quantity, currencyID, 1, false, false, nil, false, s.kind == "money"
  end
  -- 1.2: an item link for slots with an item ID (s.link overrides it, e.g. a secret value)
  GetLootSlotLink = function(i)
    local s = game.slots[i]
    if not s or s.kind ~= "item" then return nil end
    if s.link ~= nil then return s.link end
    if not s.id then return nil end
    return "|cffffffff|Hitem:" .. s.id .. "::::::::80:::::|h[" .. tostring(s.name) .. "]|h|r"
  end
  Enum.LootSlotType = { None = 0, Item = 1, Money = 2, Currency = 3 }
end

local function boot(wow, g)
  client(g)
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "FishingLog")
  wow.fire("PLAYER_LOGIN")
  return ns
end

local function fish(name, n, id) return { kind = "item", quantity = n or 1, name = name, id = id } end

-- One loot window from start to end, the way the game reports it without autoloot.
local function catch(wow, slots, zone)
  game.slots = slots or { fish("Bloody Perch") }
  if zone then game.zone = zone end
  wow.fire("LOOT_READY", false)
  wow.fire("LOOT_OPENED", false)
  wow.fire("LOOT_CLOSED")
end

local function chatSince(wow, from)
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  return table.concat(out, "\n")
end

local function has(text, plain) return text:find(plain, 1, true) ~= nil end

test("addon defines only its own globals", function(wow, installed, before)
  local stand = { IsFishingLoot = true, GetRealZoneText = true, GetNumLootItems = true, GetLootSlotType = true, GetLootSlotInfo = true, GetLootSlotLink = true }
  boot(wow)
  catch(wow)
  wow.slash("/fl")
  wow.slash("/fl zones")
  wow.slash("/fl fish")
  wow.slash("/fl records")
  local allowed = { FishingLogDB = true, SLASH_FISHINGLOG1 = true, SLASH_FISHINGLOG2 = true }
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] and not stand[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("login creates the saved data and keeps what is there", function(wow)
  FishingLogDB = { zones = { ["Azj-Kahet"] = { catches = 7, items = 9 } } }
  local ns = boot(wow)
  eq(FishingLogDB.version, 3)
  eq(FishingLogDB.zones["Azj-Kahet"].catches, 7)
  eq(ns.db, FishingLogDB)
  eq(ns.session.catches, 0)
  eq(ns.session.start, wow.clock)
end)

test("a fishing loot window is one catch in the current zone with its item count", function(wow)
  local ns = boot(wow)
  catch(wow, { fish("Bloody Perch", 2), fish("Shiny Pebble", 1) })
  eq(ns.session.catches, 1)
  eq(ns.session.items, 3)
  eq(ns.session.zones.Hallowfall.catches, 1)
  eq(FishingLogDB.zones.Hallowfall.catches, 1)
  eq(FishingLogDB.zones.Hallowfall.items, 3)
  eq(ns.session.first, wow.clock)
end)

test("LOOT_READY twice and LOOT_OPENED count once, the next window counts again", function(wow)
  local ns = boot(wow)
  game.slots = { fish("Bloody Perch") }
  wow.fire("LOOT_READY", false)
  wow.fire("LOOT_READY", false)
  wow.fire("LOOT_OPENED", false)
  eq(ns.session.catches, 1)
  wow.fire("LOOT_CLOSED")
  catch(wow)
  eq(ns.session.catches, 2)
  eq(FishingLogDB.zones.Hallowfall.catches, 2)
end)

test("autoloot: the slots count at the first event, before they empty", function(wow)
  local ns = boot(wow)
  game.slots = { fish("Bloody Perch", 3) }
  wow.fire("LOOT_READY", true)
  game.slots = {} -- autoloot took everything
  wow.fire("LOOT_OPENED", true)
  wow.fire("LOOT_CLOSED")
  eq(ns.session.catches, 1)
  eq(ns.session.items, 3)
end)

test("loot that is not from fishing is not counted", function(wow)
  local ns = boot(wow, { fishing = false })
  catch(wow, { fish("Linen Cloth", 4) })
  eq(ns.session.catches, 0)
  eq(next(FishingLogDB.zones), nil)
  game.fishing = nil
  catch(wow)
  eq(ns.session.catches, 0)
end)

test("money, currency and empty slots add no items, the catch still counts", function(wow)
  local ns = boot(wow)
  catch(wow, { { kind = "money" }, { kind = "currency", quantity = 5 }, fish("Bloody Perch", 0), fish("Shiny Pebble", 1) })
  eq(ns.session.catches, 1)
  eq(ns.session.items, 1)
  catch(wow, { { kind = "money" } })
  eq(ns.session.catches, 2)
  eq(ns.session.items, 1)
end)

test("without the slot type enum the old LOOT_SLOT_ITEM constant is used", function(wow)
  client()
  Enum.LootSlotType = nil
  LOOT_SLOT_ITEM = 1
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  catch(wow, { fish("Bloody Perch", 2), { kind = "currency", quantity = 4 } })
  eq(ns.session.items, 2)
end)

test("without GetLootSlotType a slot without currency counts as an item", function(wow)
  local ns = boot(wow)
  GetLootSlotType = nil
  catch(wow, { fish("Bloody Perch", 2), { kind = "currency", quantity = 4 }, { kind = "money" } })
  eq(ns.session.catches, 1)
  eq(ns.session.items, 2)
end)

test("secret values are skipped", function(wow)
  local ns = boot(wow)
  local secret = { secret = true }
  game.fishing = secret
  catch(wow)
  eq(ns.session.catches, 0, "secret fishing flag")
  game.fishing = true
  catch(wow, { fish("Bloody Perch", secret), fish("Shiny Pebble", 2), { kind = "item", quantity = 5, kindValue = secret } })
  eq(ns.session.catches, 1)
  eq(ns.session.items, 2, "secret quantity and secret slot type skipped")
  game.zone = secret
  catch(wow)
  eq(FishingLogDB.zones.Unknown.catches, 1, "secret zone")
  game.zone = "Hallowfall"
  game.count = secret
  catch(wow)
  eq(ns.session.catches, 3, "secret slot count: the catch counts")
  eq(ns.session.items, 3)
end)

test("no zone name or an empty one is Unknown", function(wow)
  local ns = boot(wow)
  game.zone = nil
  catch(wow)
  game.zone = ""
  catch(wow)
  eq(FishingLogDB.zones.Unknown.catches, 2)
  eq(ns.ZoneName(42), "Unknown")
  eq(ns.ZoneName("Dornogal"), "Dornogal")
end)

test("loot before login and a client without IsFishingLoot do nothing", function(wow)
  client()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  catch(wow)
  eq(ns.session.catches, 0)
  wow.fire("PLAYER_LOGIN")
  IsFishingLoot = nil
  catch(wow)
  eq(ns.session.catches, 0)
  eq(next(FishingLogDB.zones), nil)
end)

test("per hour: a dash until two catches and five minutes, then catches per hour", function(wow)
  local ns = boot(wow)
  local s = ns.NewSession(0)
  eq(ns.PerHour(s, 1000), nil, "no catch")
  ns.AddCatch(s, nil, "A", 1, 100)
  eq(ns.PerHour(s, 100 + 3600), nil, "one catch, however long")
  ns.AddCatch(s, nil, "A", 1, 110)
  eq(ns.PerHour(s, 110), nil, "two quick catches")
  eq(ns.PerHour(s, 100 + 299), nil, "under five minutes")
  eq(ns.PerHour(s, 100 + 300), 24, "two catches in five minutes")
  for i = 1, 28 do ns.AddCatch(s, nil, "A", 1, 110 + i * 20) end
  eq(ns.PerHour(s, 100 + 1800), 60, "30 catches in half an hour")
  eq(ns.PerHour(s, 100 + 7 * 3600), 4, "rounded, falls while you do something else")
  eq(ns.RateText(nil), "–")
  eq(ns.RateText(24), "24")
end)

test("zones sort by catches, ties by name, and add up", function(wow)
  local ns = boot(wow)
  local zones = {
    Hallowfall = { catches = 5, items = 6 }, Dornogal = { catches = 5, items = 5 },
    ["The Ringing Deeps"] = { catches = 9, items = 12 }, Stormwind = { catches = 1, items = 1 },
  }
  local list = ns.SortedZones(zones)
  eq(#list, 4)
  eq(list[1].zone, "The Ringing Deeps")
  eq(list[2].zone, "Dornogal")
  eq(list[3].zone, "Hallowfall")
  eq(#ns.SortedZones(zones, 2), 2)
  local catches, items = ns.Totals(zones)
  eq(catches, 20)
  eq(items, 24)
  eq(#ns.SortedZones({}), 0)
end)

test("/fl prints the session: catches, items, rate and top zones", function(wow)
  local ns = boot(wow)
  wow.slash("/fl")
  eq(chatSince(wow, 0), "|cffffd100Fishing Log:|r No catches yet this session.")
  catch(wow, { fish("A", 2) }, "Hallowfall")
  wow.clock = wow.clock + 20
  catch(wow, nil, "Dornogal")
  local n = #wow.chat
  wow.slash("/fl")
  local text = chatSince(wow, n)
  eq(has(text, "This session: 2 catches, 3 items, – per hour."), true, text)
  eq(has(text, "Top zones: Dornogal 1, Hallowfall 1."), true, text)
  eq(has(text, "The rate shows after two catches"), true, text)
  wow.clock = wow.clock + 580 -- ten minutes after the first catch
  n = #wow.chat
  wow.slash("/fishinglog")
  text = chatSince(wow, n)
  eq(has(text, "This session: 2 catches, 3 items, 12 per hour."), true, text)
  eq(has(text, "The rate shows"), false, text)
end)

test("the summary names only the top three zones", function(wow)
  local ns = boot(wow)
  for i, zone in ipairs({ "A", "B", "B", "C", "C", "C", "D", "D", "D", "D" }) do catch(wow, nil, zone) end
  local n = #wow.chat
  wow.slash("/fl")
  eq(has(chatSince(wow, n), "Top zones: D 4, C 3, B 2."), true)
end)

test("/fl reset starts a new session and keeps the all-time totals", function(wow)
  local ns = boot(wow)
  catch(wow)
  catch(wow)
  wow.clock = wow.clock + 100
  wow.slash("/fl reset")
  eq(has(wow.chat[#wow.chat], "Session started again."), true)
  eq(ns.session.catches, 0)
  eq(ns.session.first, nil)
  eq(ns.session.start, wow.clock)
  eq(next(ns.session.zones), nil)
  eq(FishingLogDB.zones.Hallowfall.catches, 2)
  catch(wow)
  eq(ns.session.first, wow.clock)
end)

test("/fl zones lists all-time catches per zone, most first", function(wow)
  FishingLogDB = { zones = { Dornogal = { catches = 3, items = 4 } } }
  local ns = boot(wow)
  catch(wow, { fish("A", 2) }, "Hallowfall")
  wow.slash("/fl Zones")
  local text = chatSince(wow, 0)
  eq(has(text, "All-time catches per zone (4 catches, 6 items):"), true, text)
  local first = text:find("Dornogal: 3 catches, 4 items", 1, true)
  local second = text:find("Hallowfall: 1 catches, 2 items", 1, true)
  eq(first ~= nil and second ~= nil and first < second, true, text)
end)

test("/fl zones without catches, unknown words print the help", function(wow)
  boot(wow)
  wow.slash("/fl zones")
  eq(has(wow.chat[1], "No catches recorded yet."), true)
  wow.slash("/fl what")
  eq(has(wow.chat[2], "/fl zones lists all catches per zone"), true)
  eq(#wow.chat, 2)
end)

test("a reload keeps the all-time totals and starts a new session", function(wow)
  local ns = boot(wow)
  catch(wow)
  catch(wow, nil, "Dornogal")
  local saved = FishingLogDB
  -- the game saves the variables, reloads the UI and hands them back
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  FishingLogDB = saved
  wow.fire("PLAYER_LOGIN")
  eq(ns.session.catches, 0)
  eq(FishingLogDB.zones.Hallowfall.catches, 1)
  eq(FishingLogDB.zones.Dornogal.catches, 1)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

local P = "|cffffd100Fishing Log:|r "

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- A German client: its language and its word for an unknown zone (GlobalStrings). The stand-in client
-- has none; zone names come from GetRealZoneText in the client's language.
local function germanClient(wow)
  wow.locale = "deDE"
  UNKNOWN = "Unbekannt"
end

test("an unknown zone reads like the game's word for it, the saved key stays Unknown", function(wow)
  local ns = boot(wow)
  eq(ns.ZoneLabel("Unknown"), "Unknown")
  eq(ns.ZoneLabel("Dornogal"), "Dornogal")
  germanClient(wow)
  eq(ns.ZoneLabel("Unknown"), "Unbekannt")
  eq(ns.ZoneLabel("Dornogal"), "Dornogal")
  UNKNOWN = ""
  eq(ns.ZoneLabel("Unknown"), "Unknown", "an empty one stays English")
  UNKNOWN = { secret = true }
  eq(ns.ZoneLabel("Unknown"), "Unknown", "so does anything that is not a text")
end)

test("German client: the session, the help and a reset in German", function(wow)
  germanClient(wow)
  local ns = boot(wow, { zone = "Heilsturz" })
  wow.slash("/fl")
  eq(wow.chat[1], P .. "In dieser Sitzung noch keine Fänge.")
  catch(wow, { fish("A", 2) })
  wow.clock = wow.clock + 20
  game.zone = nil
  catch(wow)
  wow.slash("/fl")
  eq(wow.chat[2], P .. "Diese Sitzung: 2 Fänge, 3 Gegenstände, – pro Stunde.")
  eq(wow.chat[3], P .. "Häufigste Zonen: Heilsturz 1, Unbekannt 1.")
  eq(wow.chat[4], P .. "Am häufigsten gefangen: A 2, Bloody Perch 1.")
  eq(wow.chat[5], P .. "|cff9d9d9dDie Fänge pro Stunde erscheinen nach zwei Fängen und fünf Minuten Angeln.|r")
  eq(FishingLogDB.zones.Unknown.catches, 1, "saved under the same key as before")
  wow.clock = wow.clock + 580
  wow.slash("/fl")
  eq(wow.chat[6], P .. "Diese Sitzung: 2 Fänge, 3 Gegenstände, 12 pro Stunde.")
  eq(#wow.chat, 8, "no hint once the rate shows")
  wow.slash("/fl reset")
  eq(wow.chat[9], P .. "Neue Sitzung gestartet.")
  wow.slash("/fl zonen")
  eq(wow.chat[10], P .. "/fl zeigt diese Sitzung, /fl zones listet alle Fänge pro Zone auf, /fl fish listet sie nach Art auf, /fl records zeigt deine Rekorde, /fl reset startet eine neue Sitzung.",
    "German command words are not commands")
end)

test("German client: all catches per zone in German, the command words stay English", function(wow)
  germanClient(wow)
  local ns = boot(wow)
  wow.slash("/fl zones")
  eq(wow.chat[1], P .. "Noch keine Fänge notiert.")
  FishingLogDB.zones.Unknown = { catches = 1, items = 1 }
  catch(wow, { fish("A", 2) }, "Heilsturz")
  catch(wow, nil, "Heilsturz")
  wow.slash("/fl zones")
  eq(wow.chat[2], P .. "Alle bisherigen Fänge pro Zone (3 Fänge, 4 Gegenstände):")
  eq(wow.chat[3], P .. "  Heilsturz: 2 Fänge, 3 Gegenstände")
  eq(wow.chat[4], P .. "  Unbekannt: 1 Fänge, 1 Gegenstände")
  eq(#wow.chat, 4)
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
  end
  eq(n, 24, "every text on screen has its German one (10 in 1.1, 3 more for the kinds in 1.2, 11 for the records in 1.3)")
end)

test("an English client keeps the English texts and the game's English word", function(wow)
  wow.locale = "enUS"
  UNKNOWN = "Unknown"
  local ns = boot(wow, { zone = "" })
  eq(next(ns.L), nil)
  catch(wow)
  wow.slash("/fl")
  eq(wow.chat[1], P .. "This session: 1 catches, 1 items, – per hour.")
  eq(wow.chat[2], P .. "Top zones: Unknown 1.")
  eq(wow.chat[3], P .. "Most caught: Bloody Perch 1.")
  wow.slash("/fl zones")
  eq(wow.chat[6], P .. "  Unknown: 1 catches, 1 items")
end)

-- 1.2: catches per kind --------------------------------------------------------------------------------

local SECRET = { secret = true }

test("kind key: the item ID from the link, else the name, never a secret", function(wow)
  local ns = boot(wow)
  eq(ns.FishKey("|cffffffff|Hitem:220134::::::::80:::::|h[Dornish Pike]|h|r", "Dornish Pike"), "item:220134")
  eq(ns.FishKey(nil, "Dornish Pike"), "Dornish Pike", "no link")
  eq(ns.FishKey("|cffffffff|Hcurrency:3008|h[Valorstones]|h|r", "Valorstones"), "Valorstones", "a link that is not an item")
  eq(ns.FishKey(SECRET, "Dornish Pike"), "Dornish Pike", "secret link")
  eq(ns.FishKey(SECRET, SECRET), nil, "both secret")
  eq(ns.FishKey("", ""), nil, "both empty")
  eq(ns.FishKey(nil, 42), nil, "a name that is not a text")
  eq(ns.FishID("item:220134"), 220134)
  eq(ns.FishID("Dornish Pike"), nil)
  eq(ns.FishID(nil), nil)
end)

test("kinds: one window adds up per kind, money, currency, empty and secret slots add none", function(wow)
  local ns = boot(wow)
  local store = {}
  ns.AddFish(store, {
    { item = true, quantity = 2, name = "Dornish Pike", link = "|Hitem:220134|h" },
    { item = true, quantity = 1, name = "Dornish Pike", link = "|Hitem:220134|h" },
    { item = true, quantity = 2.7, name = "Shiny Pebble" },
    { item = false, quantity = 5, name = "Valorstones" },
    { item = true, quantity = 0, name = "Arathor Hammerfish", link = "|Hitem:220135|h" },
    { item = true, quantity = SECRET, name = "Bismuth Bitterling", link = "|Hitem:220136|h" },
    { item = true, quantity = 1, name = SECRET, link = SECRET },
  })
  eq(store["item:220134"].count, 3)
  eq(store["item:220134"].name, "Dornish Pike")
  eq(store["Shiny Pebble"].count, 2, "whole items only")
  eq(store.Valorstones, nil)
  eq(store["item:220135"], nil, "nothing in the slot")
  eq(store["item:220136"], nil, "secret quantity")
  local n = 0
  for _ in pairs(store) do n = n + 1 end
  eq(n, 2, "a slot without a readable link or name has no kind")
  -- the name follows the game (a German client after an English one), the key stays
  ns.AddFish(store, { { item = true, quantity = 1, name = "Dornhecht", link = "|Hitem:220134|h" } })
  eq(store["item:220134"].count, 4)
  eq(store["item:220134"].name, "Dornhecht")
  ns.AddFish(store, { { item = true, quantity = 1, name = SECRET, link = "|Hitem:220134|h" } })
  eq(store["item:220134"].count, 5)
  eq(store["item:220134"].name, "Dornhecht", "a secret name keeps the saved one")
end)

test("kinds sort by count, ties by name, and the summary names three", function(wow)
  local ns = boot(wow)
  local store = {
    ["item:1"] = { count = 4, name = "Pike" }, ["item:2"] = { count = 4, name = "Bream" },
    ["item:3"] = { count = 9, name = "Eel" }, Pebble = { count = 1 }, ["item:4"] = { count = 2 },
  }
  local list = ns.SortedFish(store)
  eq(#list, 5)
  eq(list[1].name, "Eel")
  eq(list[2].name, "Bream")
  eq(list[3].name, "Pike")
  eq(list[4].key, "item:4", "no name: sorted by its key")
  eq(list[5].key, "Pebble")
  eq(#ns.SortedFish(store, ns.TOP_FISH), 3)
  eq(#ns.SortedFish({}), 0)
  eq(ns.FishLabel(list[1], "Aal"), "Aal", "the game's name first")
  eq(ns.FishLabel(list[1], nil), "Eel")
  eq(ns.FishLabel(list[1], SECRET), "Eel")
  eq(ns.FishLabel(list[4], nil), "Unknown")
end)

test("in the game: each fishing catch is booked per kind, for the session and all time", function(wow)
  local ns = boot(wow)
  catch(wow, { fish("Dornish Pike", 2, 220134), fish("Shiny Pebble", 1), { kind = "money" }, { kind = "currency", quantity = 3, name = "Valorstones" } })
  catch(wow, { fish("Dornish Pike", 1, 220134) }, "Dornogal")
  eq(ns.session.fish["item:220134"].count, 3)
  eq(ns.session.fish["Shiny Pebble"].count, 1, "without a link the name is the kind")
  eq(ns.session.fish.Valorstones, nil)
  eq(ns.session.fish["12 Copper"], nil)
  eq(FishingLogDB.fish["item:220134"].count, 3)
  eq(FishingLogDB.fish["item:220134"].name, "Dornish Pike")
  eq(ns.session.items, 4, "the item count of 1.0 is the same")
  eq(FishingLogDB.zones.Dornogal.catches, 1)
end)

test("in the game: autoloot, other loot and loot before login book no wrong kinds", function(wow)
  client()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  catch(wow, { fish("Dornish Pike", 1, 220134) })
  wow.fire("PLAYER_LOGIN")
  eq(next(FishingLogDB.fish), nil, "before login")
  game.slots = { fish("Dornish Pike", 3, 220134) }
  wow.fire("LOOT_READY", true)
  game.slots = {}
  wow.fire("LOOT_OPENED", true)
  wow.fire("LOOT_CLOSED")
  eq(FishingLogDB.fish["item:220134"].count, 3, "autoloot: read at the first event, once")
  game.fishing = false
  catch(wow, { fish("Linen Cloth", 4, 2589) })
  eq(FishingLogDB.fish["item:2589"], nil, "not from fishing")
end)

test("in the game: secret links and names, and a client without GetLootSlotLink", function(wow)
  local ns = boot(wow)
  catch(wow, { { kind = "item", quantity = 1, name = "Dornish Pike", id = 220134, link = SECRET } })
  eq(FishingLogDB.fish["Dornish Pike"].count, 1, "secret link: the name")
  catch(wow, { { kind = "item", quantity = 2, name = SECRET, link = SECRET } })
  eq(ns.session.items, 3, "the items still count")
  eq(ns.session.catches, 2)
  GetLootSlotLink = nil
  catch(wow, { fish("Dornish Pike", 1, 220134) })
  eq(FishingLogDB.fish["Dornish Pike"].count, 2)
end)

test("/fl names the three most caught kinds of the session, /fl reset clears them", function(wow)
  local ns = boot(wow)
  catch(wow, { { kind = "item", quantity = 2, name = SECRET, link = SECRET } })
  wow.slash("/fl")
  eq(has(chatSince(wow, 0), "Most caught"), false, "no line without a kind")
  catch(wow, { fish("Pike", 3, 1), fish("Eel", 1, 2) })
  catch(wow, { fish("Bream", 2, 3), fish("Pebble", 1) })
  local n = #wow.chat
  wow.slash("/fl")
  local text = chatSince(wow, n)
  eq(has(text, "Most caught: Pike 3, Bream 2, Eel 1."), true, text)
  wow.slash("/fl reset")
  eq(next(ns.session.fish), nil)
  eq(FishingLogDB.fish["item:1"].count, 3, "all time stays")
  catch(wow, { fish("Pebble", 1) })
  n = #wow.chat
  wow.slash("/fl")
  eq(has(chatSince(wow, n), "Most caught: Pebble 1."), true)
end)

test("/fl fish lists all-time catches per kind, with the game's current item names", function(wow)
  local ns = boot(wow)
  catch(wow, { fish("Dornish Pike", 2, 220134), fish("Shiny Pebble", 1) })
  catch(wow, { fish("Arathor Hammerfish", 5, 220135) })
  wow.slash("/fl FISH")
  eq(wow.chat[1], P .. "All-time catches per kind, most first (3 kinds):")
  eq(wow.chat[2], P .. "  Arathor Hammerfish: 5")
  eq(wow.chat[3], P .. "  Dornish Pike: 2")
  eq(wow.chat[4], P .. "  Shiny Pebble: 1")
  eq(#wow.chat, 4)
  local asked = {}
  C_Item = { GetItemNameByID = function(id)
    asked[#asked + 1] = id
    if id == 220134 then return "Dornhecht" end
    if id == 220135 then return SECRET end
    return nil
  end }
  wow.slash("/fl fish")
  eq(wow.chat[6], P .. "  Arathor Hammerfish: 5", "a secret name: the saved one")
  eq(wow.chat[7], P .. "  Dornhecht: 2")
  eq(wow.chat[8], P .. "  Shiny Pebble: 1", "a kind without ID asks nothing")
  eq(#asked, 2)
  C_Item = { GetItemNameByID = function() error("not cached") end }
  wow.slash("/fl fish")
  eq(wow.chat[11], P .. "  Dornish Pike: 2", "an error: the saved name")
end)

test("/fl fish without kinds explains since when they count; help names /fl fish", function(wow)
  boot(wow)
  wow.slash("/fl fish")
  eq(wow.chat[1], P .. "Nothing recorded per kind yet. Fishing Log counts what you fish up per kind since version 1.2.")
  wow.slash("/fl fishes")
  eq(wow.chat[2], P .. "/fl shows this session, /fl zones lists all catches per zone, /fl fish lists them per kind, /fl records shows your records, /fl reset starts a new session.")
  eq(#wow.chat, 2)
end)

test("1.1 saved data: zones kept, kinds start empty, version 3", function(wow)
  FishingLogDB = { version = 1, zones = { Dornogal = { catches = 3, items = 4 }, Unknown = { catches = 1, items = 1 } } }
  local ns = boot(wow)
  eq(FishingLogDB.version, 3)
  eq(FishingLogDB.zones.Dornogal.catches, 3)
  eq(FishingLogDB.zones.Unknown.items, 1)
  eq(type(FishingLogDB.fish), "table")
  eq(next(FishingLogDB.fish), nil)
  wow.slash("/fl zones")
  eq(wow.chat[1], P .. "All-time catches per zone (4 catches, 5 items):")
  eq(wow.chat[2], P .. "  Dornogal: 3 catches, 4 items")
  catch(wow, { fish("Dornish Pike", 1, 220134) }, "Dornogal")
  eq(FishingLogDB.zones.Dornogal.catches, 4)
  eq(FishingLogDB.fish["item:220134"].count, 1)
end)

test("broken saved kinds are repaired, a reload keeps the kinds", function(wow)
  FishingLogDB = { version = 2, zones = {}, fish = {
    ["item:1"] = { count = 4, name = "Pike" }, ["item:2"] = "junk", [3] = { count = 1 },
    ["item:4"] = { count = "many", name = "" }, ["item:5"] = { count = -2, name = "Eel" }, ["item:6"] = { count = 2.5 },
  } }
  local ns = boot(wow)
  local f = FishingLogDB.fish
  eq(f["item:1"].count, 4)
  eq(f["item:2"], nil)
  eq(f[3], nil)
  eq(f["item:4"].count, 0)
  eq(f["item:4"].name, nil)
  eq(f["item:5"].count, 0)
  eq(f["item:6"].count, 2)
  eq(type(ns.CleanFish("junk")), "table", "fish that is no table becomes an empty one")
  catch(wow, { fish("Pike", 2, 1) })
  local saved = FishingLogDB
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  FishingLogDB = saved
  wow.fire("PLAYER_LOGIN")
  eq(FishingLogDB.fish["item:1"].count, 6)
  eq(next(ns.session.fish), nil, "the new session has no kinds yet")
end)

test("German client: kinds in German, an unnamed kind under the game's word", function(wow)
  germanClient(wow)
  local ns = boot(wow)
  wow.slash("/fl fish")
  eq(wow.chat[1], P .. "Noch nichts nach Art notiert. Fishing Log zählt deine Fänge nach Art seit Version 1.2.")
  FishingLogDB.fish["item:99"] = { count = 1 }
  catch(wow, { fish("Dornhecht", 2, 220134) })
  wow.slash("/fl")
  eq(wow.chat[4], P .. "Am häufigsten gefangen: Dornhecht 2.")
  wow.slash("/fl fish")
  eq(wow.chat[6], P .. "Alle bisherigen Fänge nach Art, die häufigsten zuerst (2 Arten):")
  eq(wow.chat[7], P .. "  Dornhecht: 2")
  eq(wow.chat[8], P .. "  Unbekannt: 1")
  wow.slash("/fl fische")
  eq(wow.chat[9], P .. "/fl zeigt diese Sitzung, /fl zones listet alle Fänge pro Zone auf, /fl fish listet sie nach Art auf, /fl records zeigt deine Rekorde, /fl reset startet eine neue Sitzung.",
    "the command word stays English")
end)

-- 1.3: records -----------------------------------------------------------------------------------------

-- n catches in zone, each step seconds after the one before; returns the chat lines they printed.
local function fishFor(wow, n, step, zone)
  local from = #wow.chat
  for i = 1, n do
    wow.clock = wow.clock + step
    catch(wow, nil, zone)
  end
  return chatSince(wow, from)
end

test("record rate: only from five catches and a quarter of an hour, never from a secret", function(wow)
  local ns = boot(wow)
  eq(ns.RecordRate(4, 0, 3600), nil, "four catches, however long")
  eq(ns.RecordRate(5, 0, 899), nil, "under 15 minutes")
  eq(ns.RecordRate(30, 0, 60), nil, "a lucky first minute is no record")
  eq(ns.RecordRate(5, 0, 900), 20)
  eq(ns.RecordRate(30, 100, 1900), 60)
  eq(ns.RecordRate(7, 0, 1000), 25, "rounded")
  eq(ns.RecordRate(5, nil, 900), nil, "no first catch")
  eq(ns.RecordRate(SECRET, 0, 900), nil)
  eq(ns.RecordRate(5, SECRET, 900), nil)
  eq(ns.RecordRate(5, 0, SECRET), nil)
end)

test("records: the first values are set quietly, a beaten record is news once per session", function(wow)
  local ns = boot(wow)
  local r = ns.NewRecords()
  local s = ns.NewSession(0)
  for i = 1, 6 do ns.AddCatch(s, nil, "A", 1, (i - 1) * 300) end
  local news = ns.CheckRecords(r, s, "A", 1500)
  eq(#news, 0, "nothing to beat yet")
  eq(#s.announced == 0 and next(s.announced) == nil, true, "nothing marked as announced")
  eq(r.catches, 6)
  eq(r.rate, 14, "6 catches in 25 minutes")
  eq(r.zones.A.catches, 6)
  eq(r.zones.A.rate, 14)
  -- a second session beats them
  s = ns.NewSession(2000)
  for i = 1, 6 do ns.AddCatch(s, nil, "A", 1, 2000 + (i - 1) * 60) end
  eq(#ns.CheckRecords(r, s, "A", 2300), 0, "6 is no more than 6, the rate does not count yet")
  ns.AddCatch(s, nil, "A", 1, 2900)
  news = ns.CheckRecords(r, s, "A", 2900)
  eq(#news, 2, "overall catches and rate; the zone records of the same catch are not repeated")
  eq(news[1].kind, "rate")
  eq(news[1].value, 28)
  eq(news[1].old, 14)
  eq(news[1].zone, nil)
  eq(news[2].kind, "catches")
  eq(news[2].value, 7)
  eq(news[2].old, 6)
  eq(r.zones.A.catches, 7, "the zone record still rises")
  eq(r.zones.A.rate, 28)
  ns.AddCatch(s, nil, "A", 1, 2950)
  eq(#ns.CheckRecords(r, s, "A", 2950), 0, "the next catch raises the records quietly")
  eq(r.catches, 8)
  eq(r.zones.A.catches, 8)
end)

test("records: a zone record alone is news, named with its zone", function(wow)
  local ns = boot(wow)
  local r = ns.CleanRecords({ rate = 90, catches = 50, zones = { B = { rate = 0, catches = 2 } } })
  local s = ns.NewSession(0)
  ns.AddCatch(s, nil, "A", 1, 0)
  ns.AddCatch(s, nil, "B", 1, 10)
  ns.AddCatch(s, nil, "B", 1, 20)
  eq(#ns.CheckRecords(r, s, "B", 20), 0, "2 in B is no more than 2")
  eq(r.zones.A, nil, "only the zone of the catch is looked at")
  ns.AddCatch(s, nil, "B", 1, 30)
  local news = ns.CheckRecords(r, s, "B", 30)
  eq(#news, 1)
  eq(news[1].zone, "B")
  eq(news[1].kind, "catches")
  eq(news[1].value, 3)
  eq(news[1].old, 2)
  eq(r.catches, 50, "the overall record stays")
  eq(s.zones.B.first, 10, "a zone's rate counts from its first catch in the session")
end)

test("in the game: the first session sets the records without a word", function(wow)
  local ns = boot(wow)
  eq(fishFor(wow, 6, 300), "")
  local r = FishingLogDB.records
  eq(r.catches, 6)
  eq(r.rate, 15, "the best rate at any catch: 5 catches in 20 minutes, not the 14 at the end")
  eq(r.zones.Hallowfall.catches, 6)
  eq(FishingLogDB.zones.Hallowfall.first, nil, "the zone's first catch is not saved")
  eq(FishingLogDB.zones.Hallowfall.catches, 6)
end)

test("in the game: a beaten record is announced once in the chat window, with the old best", function(wow)
  FishingLogDB = { version = 3, zones = {}, fish = {}, records = { rate = 0, catches = 3, zones = {} } }
  local ns = boot(wow)
  eq(fishFor(wow, 3, 30), "", "level with the record")
  eq(fishFor(wow, 1, 30), P .. "New record: 4 catches in one session (was 3).")
  eq(fishFor(wow, 5, 30), "", "no second announcement this session")
  eq(FishingLogDB.records.catches, 9)
  wow.slash("/fl reset")
  local n = #wow.chat
  fishFor(wow, 9, 30)
  eq(chatSince(wow, n), "", "9 again is no record")
  eq(fishFor(wow, 1, 30), P .. "New record: 10 catches in one session (was 9).", "a new session announces again")
end)

test("in the game: catches per hour count only after five catches and 15 minutes", function(wow)
  FishingLogDB = { records = { rate = 10, catches = 100, zones = { Hallowfall = { rate = 10, catches = 100 } } } }
  local ns = boot(wow)
  eq(fishFor(wow, 5, 10), "", "five quick casts are no rate")
  eq(FishingLogDB.records.rate, 10)
  wow.clock = wow.clock + 860
  eq(fishFor(wow, 1, 0), P .. "New record: 24 catches per hour (was 10).", "6 catches in 15 minutes")
  eq(FishingLogDB.records.zones.Hallowfall.rate, 24, "the zone's rate rose with it, unannounced")
  eq(fishFor(wow, 1, 60), "")
  eq(FishingLogDB.records.rate, 26)
end)

test("in the game: a zone record is named with its zone, an unknown zone with the game's word", function(wow)
  FishingLogDB = { records = { rate = 0, catches = 50, zones = { Dornogal = { rate = 0, catches = 2 }, Unknown = { catches = 1 } } } }
  local ns = boot(wow)
  eq(fishFor(wow, 2, 30, "Dornogal"), "")
  eq(fishFor(wow, 1, 30, "Dornogal"), P .. "New record in Dornogal: 3 catches in one session (was 2).")
  eq(fishFor(wow, 1, 30, "Dornogal"), "")
  game.zone = SECRET
  eq(fishFor(wow, 1, 30), "", "one catch in an unknown zone is level")
  eq(fishFor(wow, 1, 30), P .. "New record in Unknown: 2 catches in one session (was 1).")
  eq(FishingLogDB.records.zones.Unknown.catches, 2)
  eq(FishingLogDB.records.catches, 50)
end)

test("in the game: other loot, loot before login and a reload", function(wow)
  client({ fishing = false })
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  catch(wow)
  wow.fire("PLAYER_LOGIN")
  catch(wow)
  eq(FishingLogDB.records.catches, 0, "loot before login and loot that is not fishing")
  game.fishing = true
  fishFor(wow, 2, 30)
  eq(FishingLogDB.records.catches, 2)
  local saved = FishingLogDB
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  FishingLogDB = saved
  wow.fire("PLAYER_LOGIN")
  eq(FishingLogDB.records.catches, 2, "kept over a reload")
  eq(fishFor(wow, 2, 30), "")
  eq(fishFor(wow, 1, 30), P .. "New record: 3 catches in one session (was 2).", "the reload started a new session")
end)

test("/fl records without records says since when they count", function(wow)
  boot(wow)
  wow.slash("/fl records")
  eq(wow.chat[1], P .. "No records yet. Fishing Log keeps your records since version 1.3.")
  eq(#wow.chat, 1)
  wow.slash("/fl record")
  eq(wow.chat[2], P .. "/fl shows this session, /fl zones lists all catches per zone, /fl fish lists them per kind, /fl records shows your records, /fl reset starts a new session.")
end)

test("/fl records lists the records and the best per zone, most catches first", function(wow)
  FishingLogDB = { records = { rate = 0, catches = 3, zones = { Dornogal = { rate = 0, catches = 3 } } } }
  local ns = boot(wow)
  wow.slash("/fl Records")
  eq(wow.chat[1], P .. "Your records (all characters on this account):")
  eq(wow.chat[2], P .. "  Catches per hour: –")
  eq(wow.chat[3], P .. "  Catches in one session: 3")
  eq(wow.chat[4], P .. "Best per zone:")
  eq(wow.chat[5], P .. "  Dornogal: – per hour, 3 in one session")
  eq(wow.chat[6], P .. "|cff9d9d9dCatches per hour count as a record after five catches and 15 minutes in one session.|r")
  eq(#wow.chat, 6)
  FishingLogDB.records = { rate = 41, catches = 12, zones = {
    Dornogal = { rate = 30, catches = 5 }, Hallowfall = { rate = 41, catches = 12 },
    Azj = { rate = 0, catches = 5 }, Empty = { rate = 0, catches = 0 }, Unknown = { rate = 0, catches = 1 },
  } }
  wow.slash("/fl records")
  eq(wow.chat[7], P .. "Your records (all characters on this account):")
  eq(wow.chat[8], P .. "  Catches per hour: 41")
  eq(wow.chat[9], P .. "  Catches in one session: 12")
  eq(wow.chat[10], P .. "Best per zone:")
  eq(wow.chat[11], P .. "  Hallowfall: 41 per hour, 12 in one session")
  eq(wow.chat[12], P .. "  Azj: – per hour, 5 in one session", "ties by name")
  eq(wow.chat[13], P .. "  Dornogal: 30 per hour, 5 in one session")
  eq(wow.chat[14], P .. "  Unknown: – per hour, 1 in one session")
  eq(#wow.chat, 14, "no zone without a catch, no hint once there is a rate")
end)

test("1.2 and 1.0 saved data: zones and kinds kept, records start empty, version 3", function(wow)
  FishingLogDB = { version = 2, zones = { Dornogal = { catches = 30, items = 31 } },
    fish = { ["item:220134"] = { count = 5, name = "Dornish Pike" } } }
  local ns = boot(wow)
  eq(FishingLogDB.version, 3)
  eq(FishingLogDB.zones.Dornogal.catches, 30)
  eq(FishingLogDB.fish["item:220134"].count, 5)
  eq(FishingLogDB.records.rate, 0)
  eq(FishingLogDB.records.catches, 0)
  eq(next(FishingLogDB.records.zones), nil, "all-time zone totals are no session records")
  eq(fishFor(wow, 1, 0, "Dornogal"), "", "the first catch with 1.3 is no announced record")
  eq(FishingLogDB.records.catches, 1)
  eq(FishingLogDB.zones.Dornogal.catches, 31)
  FishingLogDB = { zones = { Stormwind = { catches = 2, items = 2 } } } -- 1.0 had no version
  ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  eq(FishingLogDB.version, 3)
  eq(FishingLogDB.records.catches, 0)
  eq(FishingLogDB.zones.Stormwind.catches, 2)
end)

test("broken saved records are repaired", function(wow)
  FishingLogDB = { version = 3, zones = {}, fish = {}, records = { rate = "fast", catches = 7.6, zones = {
    Dornogal = { rate = -3, catches = 4 }, [5] = { catches = 1 }, Junk = "junk", [""] = { catches = 2 },
    Hallowfall = { rate = SECRET },
  } } }
  local ns = boot(wow)
  local r = FishingLogDB.records
  eq(r.rate, 0)
  eq(r.catches, 7)
  eq(r.zones.Dornogal.rate, 0)
  eq(r.zones.Dornogal.catches, 4)
  eq(r.zones[5], nil)
  eq(r.zones.Junk, nil)
  eq(r.zones[""], nil)
  eq(r.zones.Hallowfall.rate, 0)
  eq(r.zones.Hallowfall.catches, 0)
  eq(ns.CleanRecords("junk").catches, 0)
  eq(type(ns.CleanRecords({ zones = "junk" }).zones), "table")
  eq(fishFor(wow, 5, 10, "Dornogal"), P .. "New record in Dornogal: 5 catches in one session (was 4).")
end)

test("German client: records announced and listed in German, commands stay English", function(wow)
  germanClient(wow)
  FishingLogDB = { records = { rate = 10, catches = 1, zones = { Unknown = { rate = 0, catches = 1 } } } }
  local ns = boot(wow, { zone = "Heilsturz" })
  eq(fishFor(wow, 2, 10), P .. "Neuer Rekord: 2 Fänge in einer Sitzung (bisher 1).")
  game.zone = nil
  fishFor(wow, 1, 10)
  eq(fishFor(wow, 1, 10), P .. "Neuer Rekord in Unbekannt: 2 Fänge in einer Sitzung (bisher 1).")
  wow.clock = wow.clock + 900
  eq(fishFor(wow, 1, 0), P .. "Neuer Rekord: 19 Fänge pro Stunde (bisher 10).")
  wow.slash("/fl records")
  local n = #wow.chat
  eq(wow.chat[n - 5], P .. "Deine Rekorde (alle Charaktere dieses Accounts):")
  eq(wow.chat[n - 4], P .. "  Fänge pro Stunde: 19")
  eq(wow.chat[n - 3], P .. "  Fänge in einer Sitzung: 5")
  eq(wow.chat[n - 2], P .. "Bestwerte pro Zone:")
  eq(wow.chat[n - 1], P .. "  Unbekannt: – pro Stunde, 3 in einer Sitzung")
  eq(wow.chat[n], P .. "  Heilsturz: – pro Stunde, 2 in einer Sitzung")
  wow.slash("/fl rekorde")
  eq(wow.chat[n + 1], P .. "/fl zeigt diese Sitzung, /fl zones listet alle Fänge pro Zone auf, /fl fish listet sie nach Art auf, /fl records zeigt deine Rekorde, /fl reset startet eine neue Sitzung.",
    "the command word stays English")
end)
