-- Tests for Gather Tally, run by tools/wow/client/run.lua.

-- The parts of the game the stand-in client lacks: the loot window and the item cache.
-- w.slots = { { kind = "item"|"coin"|"currency", id, qty, name } }; ITEMS[id] = { name, classID, subclassID }.
local ITEMS = {
  [2447] = { "Peacebloom", 7, 9 },
  [765] = { "Silverleaf", 7, 9 },
  [2770] = { "Copper Ore", 7, 7 },
  [2589] = { "Linen Cloth", 7, 5 },
  [6948] = { "Hearthstone", 15, 0 },
}
local SELL = { [2447] = 4, [765] = 5, [2770] = 5 } -- vendor prices in copper (1.3)
local SLOT_TYPE = { item = 1, coin = 2, currency = 3 }

local function linkOf(id) return "|cffffffff|Hitem:" .. id .. "::::::::80:::::|h[" .. ITEMS[id][1] .. "]|h|r" end

local function world()
  local w = { slots = {}, infoCalls = 0 }
  GetNumLootItems = function() return w.num or #w.slots end
  GetLootSlotType = function(slot)
    local s = w.slots[slot]
    return s and (s.slotType or SLOT_TYPE[s.kind or "item"]) or 0
  end
  GetLootSlotInfo = function(slot)
    local s = w.slots[slot]
    if not s then return nil end
    local name = s.name or (s.id and ITEMS[s.id] and ITEMS[s.id][1]) or "Coins"
    return 133784, name, s.qty or 1, nil, 1, false, false, nil, false, s.kind == "coin"
  end
  GetLootSlotLink = function(slot)
    local s = w.slots[slot]
    if not s or (s.kind and s.kind ~= "item") then return nil end
    if s.link ~= nil then return s.link end
    return linkOf(s.id)
  end
  C_Item = {
    GetItemInfoInstant = function(link)
      w.infoCalls = w.infoCalls + 1
      local id = type(link) == "number" and link or tonumber(tostring(link):match("item:(%d+)"))
      local it = id and ITEMS[id]
      if not it then return nil end
      local sub = w.secretSubclass and { secret = true } or it[3]
      return id, "Tradeskill", "Herb", "", 133939, it[2], sub
    end,
    -- 1.3: full item info only for items the client has loaded (w.info[id] = true); the 11th value is
    -- the vendor price from SELL (nil: not for sale to merchants, which the client reports as 0).
    GetItemInfo = function(id)
      if not (w.info and w.info[id]) or not ITEMS[id] then return nil end
      local sell = w.secretSell and { secret = true } or SELL[id] or 0
      return ITEMS[id][1], linkOf(id), 1, 1, 1, "Tradeskill", "Herb", 1000, "", 133939, sell, ITEMS[id][2], ITEMS[id][3]
    end,
    -- 1.2: names the client knows already (w.cached[id] = true); nil for the rest, as for uncached items.
    GetItemNameByID = function(id)
      if w.secretName then return { secret = true } end
      if w.cached and w.cached[id] and ITEMS[id] then return ITEMS[id][1] end
      return nil
    end,
  }
  return w
end

local function boot(wow, db)
  local w = world()
  GatherTallyDB = db
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  return ns, w
end

-- One loot window with these slots; autoloot empties it and closes it right away.
local function loot(wow, w, slots, keepOpen)
  w.slots = slots
  wow.fire("LOOT_READY", true)
  wow.fire("LOOT_OPENED", true)
  if not keepOpen then
    w.slots = {}
    wow.fire("LOOT_CLOSED")
  end
end

local function lastChat(wow, back) return wow.chat[#wow.chat - (back or 0)] end

test("addon defines only its own globals", function(wow, installed, before)
  local ns, w = boot(wow)
  loot(wow, w, { { id = 2447, qty = 3 } })
  wow.slash("/gt")
  ns.ShowTooltip(GatherTallyFrame)
  local stand = { GetNumLootItems = true, GetLootSlotType = true, GetLootSlotInfo = true, GetLootSlotLink = true, C_Item = true }
  local allowed = { GatherTallyDB = true, GatherTallyFrame = true, SLASH_GATHERTALLY1 = true, SLASH_GATHERTALLY2 = true }
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] and not stand[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("herbs and ores are told apart from other items", function(wow)
  local ns = boot(wow)
  eq(ns.KindOf(7, 9), "herb")
  eq(ns.KindOf(7, 7), "ore")
  eq(ns.KindOf(7, 5), nil, "cloth")
  eq(ns.KindOf(15, 9), nil, "another item class")
  eq(ns.KindOf(nil, 9), nil)
  eq(ns.KindOf({ secret = true }, 9), nil, "secret class")
  eq(ns.KindOf(7, { secret = true }), nil, "secret subclass")
end)

test("the client's enums are used when they exist", function(wow)
  world()
  Enum.ItemClass = { Tradegoods = 7 }
  Enum.ItemTradeGoodsSubclass = { Herb = 90, MetalAndStone = 70 }
  Enum.LootSlotType = { Item = 1 }
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  eq(ns.SUBCLASS_HERB, 90)
  eq(ns.KindOf(7, 90), "herb")
  eq(ns.KindOf(7, 9), nil)
  eq(ns.KindOf(7, 70), "ore")
end)

test("a loot slot becomes a plain record, or nothing", function(wow)
  local ns = boot(wow)
  local link = linkOf(2447)
  local e = ns.LootEntry(1, link, "Peacebloom", 4, 2447, 7, 9)
  eq(e.kind, "herb"); eq(e.itemID, 2447); eq(e.count, 4); eq(e.link, link); eq(e.name, "Peacebloom")
  eq(ns.LootEntry(2, nil, "Coins", 1, nil, nil, nil), nil, "coin slot")
  eq(ns.LootEntry(1, link, "Peacebloom", 0, 2447, 7, 9), nil, "empty slot")
  eq(ns.LootEntry(1, link, "Peacebloom", 1.5, 2447, 7, 9), nil, "odd quantity")
  eq(ns.LootEntry(1, link, "Peacebloom", { secret = true }, 2447, 7, 9), nil, "secret quantity")
  eq(ns.LootEntry({ secret = true }, link, "Peacebloom", 1, 2447, 7, 9), nil, "secret slot type")
  eq(ns.LootEntry(1, link, nil, 2, nil, 7, 7).itemID, 2447, "item id from the link")
  eq(ns.LootEntry(1, link, nil, 2, nil, 7, 7).name, "Peacebloom", "name from the link")
  eq(ns.LootEntry(1, nil, nil, 2, nil, 7, 7), nil, "no item id at all")
  eq(ns.LootEntry(1, { secret = true }, "X", 2, 2770, 7, 7).link, nil, "a secret link is dropped")
end)

test("per hour starts after 5 minutes and rounds", function(wow)
  local ns = boot(wow)
  eq(ns.PerHour(10, 299), nil)
  eq(ns.PerHour(10, nil), nil)
  eq(ns.PerHour(0, 3600), nil)
  eq(ns.PerHour(10, 300), 120)
  eq(ns.PerHour(7, 3600), 7)
  eq(ns.PerHour(1, 7200), 1, "0.5 rounds up")
  eq(ns.PerHour(25, 1800), 50)
end)

test("the rate is measured from the first herb or ore, not from login", function(wow)
  local ns, w = boot(wow)
  wow.clock = wow.clock + 3600 -- an hour of questing first
  loot(wow, w, { { id = 2447, qty = 10 } })
  eq(ns.Rate(ns.session, "herb", GetTime()), nil, "too early")
  wow.clock = wow.clock + 1800
  loot(wow, w, { { id = 2447, qty = 20 } })
  eq(ns.session.totals.herb, 30)
  eq(ns.Rate(ns.session, "herb", GetTime()), 60)
  eq(ns.Rate(ns.session, "ore", GetTime()), nil, "no ore, no rate")
end)

test("a loot window counts herbs and ores and skips everything else", function(wow)
  local ns, w = boot(wow)
  loot(wow, w, {
    { kind = "coin", qty = 1 },
    { id = 2447, qty = 3 },
    { id = 2770, qty = 2 },
    { id = 2589, qty = 5 },
    { kind = "currency", qty = 4, name = "Resonance Crystals" },
    { id = 6948, qty = 1 },
  })
  eq(ns.session.totals.herb, 3)
  eq(ns.session.totals.ore, 2)
  eq(ns.session.items[2589], nil)
  eq(ns.session.items[2447].count, 3)
  eq(ns.session.items[2770].link, linkOf(2770))
  eq(ns.session.first, GetTime())
end)

test("each loot window counts only once until it closes", function(wow)
  local ns, w = boot(wow)
  w.slots = { { id = 2770, qty = 2 } }
  wow.fire("LOOT_READY", true)
  wow.fire("LOOT_READY", true)
  wow.fire("LOOT_OPENED", true)
  eq(ns.session.totals.ore, 2)
  wow.fire("LOOT_CLOSED")
  wow.fire("LOOT_READY", false)
  eq(ns.session.totals.ore, 4, "next window")
  wow.fire("LOOT_CLOSED")
  wow.fire("LOOT_CLOSED")
  eq(ns.session.totals.ore, 4)
end)

test("an empty window does not block the count of the same window", function(wow)
  local ns, w = boot(wow)
  w.num = 0
  wow.fire("LOOT_READY", true)
  w.num = nil
  w.slots = { { id = 765, qty = 1 } }
  wow.fire("LOOT_OPENED", true)
  eq(ns.session.totals.herb, 1)
end)

test("secret values in the loot window are skipped", function(wow)
  local ns, w = boot(wow)
  loot(wow, w, { { id = 2447, qty = { secret = true } }, { id = 2770, qty = 1 } })
  eq(ns.session.totals.herb, 0)
  eq(ns.session.totals.ore, 1)
  w.secretSubclass = true
  loot(wow, w, { { id = 2770, qty = 5 } })
  eq(ns.session.totals.ore, 1, "secret subclass")
  w.secretSubclass = nil
  w.num = { secret = true }
  loot(wow, w, { { id = 2770, qty = 5 } })
  eq(ns.session.totals.ore, 1, "secret slot count")
  w.num = nil
  loot(wow, w, { { id = 2770, qty = 5, slotType = { secret = true } } })
  eq(ns.session.totals.ore, 1, "secret slot type")
end)

test("the same item in several slots adds up, the top list is sorted", function(wow)
  local ns, w = boot(wow)
  loot(wow, w, { { id = 2447, qty = 2 }, { id = 2447, qty = 3 }, { id = 765, qty = 5 }, { id = 2770, qty = 9 } })
  eq(ns.session.items[2447].count, 5)
  local top = ns.Top(ns.session)
  eq(#top, 3)
  eq(top[1].itemID, 2770)
  eq(top[2].name, "Peacebloom", "ties sorted by name")
  eq(top[3].name, "Silverleaf")
  eq(#ns.Top(ns.session, "herb"), 2)
  eq(#ns.Top(ns.session, nil, 1), 1)
  eq(ns.Total(ns.session), 19)
end)

test("without the item API or the loot API nothing is counted and nothing breaks", function(wow)
  local ns, w = boot(wow)
  C_Item = nil
  GetItemInfoInstant = function(link) return 2770, "", "", "", 0, 7, 7 end
  loot(wow, w, { { id = 2770, qty = 2 } })
  eq(ns.session.totals.ore, 2, "falls back to the old global")
  GetItemInfoInstant = nil
  loot(wow, w, { { id = 2770, qty = 2 } })
  eq(ns.session.totals.ore, 2)
  GetLootSlotLink = nil
  loot(wow, w, { { id = 2770, qty = 2 } })
  eq(ns.session.totals.ore, 2)
end)

test("/gt prints the session with rates and the top items", function(wow)
  local ns, w = boot(wow)
  wow.slash("/gt")
  eq(lastChat(wow, 1):find("Herbs: none yet, Ores: none yet.", 1, true) ~= nil, true, lastChat(wow, 1))
  loot(wow, w, { { id = 2447, qty = 4 }, { id = 2770, qty = 1 } })
  wow.slash("/gathertally")
  eq(lastChat(wow, 2):find("Herbs: 4 (per hour after 5 minutes), Ores: 1 (per hour after 5 minutes).", 1, true) ~= nil, true, lastChat(wow, 2))
  eq(lastChat(wow, 1):find("Most gathered: " .. linkOf(2447) .. " x4, " .. linkOf(2770) .. " x1", 1, true) ~= nil, true, lastChat(wow, 1))
  wow.clock = wow.clock + 600
  wow.slash("/gt ")
  eq(lastChat(wow, 2):find("Herbs: 4 (24 per hour), Ores: 1 (6 per hour).", 1, true) ~= nil, true, lastChat(wow, 2))
  eq(lastChat(wow):find("/gt reset", 1, true) ~= nil, true, "help follows")
end)

test("/gt reset starts a new session and hides the display", function(wow)
  local ns, w = boot(wow)
  loot(wow, w, { { id = 2447, qty = 4 } })
  eq(GatherTallyFrame:IsShown(), true)
  wow.clock = wow.clock + 50
  wow.slash("/gt reset")
  eq(ns.Total(ns.session), 0)
  eq(ns.session.first, nil)
  eq(ns.session.start, GetTime())
  eq(GatherTallyFrame:IsShown(), false)
  eq(lastChat(wow):find("New session started.", 1, true) ~= nil, true)
  loot(wow, w, { { id = 2770, qty = 1 } })
  eq(ns.session.first, GetTime())
  eq(GatherTallyFrame:IsShown(), true)
end)

test("the display appears with the first herb or ore and shows the rate", function(wow)
  local ns, w = boot(wow)
  eq(GatherTallyFrame:IsShown(), false, "nothing gathered yet")
  loot(wow, w, { { id = 2589, qty = 3 } })
  eq(GatherTallyFrame:IsShown(), false, "cloth does not count")
  loot(wow, w, { { id = 2447, qty = 6 } })
  eq(GatherTallyFrame:IsShown(), true)
  eq(GatherTallyFrame.herb:GetText(), "Herbs 6")
  eq(GatherTallyFrame.ore:GetText(), "Ores 0")
  wow.clock = wow.clock + 3600
  GatherTallyFrame:GetScript("OnUpdate")(GatherTallyFrame, 5)
  eq(GatherTallyFrame.herb:GetText(), "Herbs 6  |cff9d9d9d6/h|r")
end)

test("hide and show are saved, the position is remembered", function(wow)
  local ns, w = boot(wow)
  wow.slash("/gt hide")
  loot(wow, w, { { id = 2447, qty = 1 } })
  eq(GatherTallyFrame:IsShown(), false)
  eq(GatherTallyDB.settings.hidden, true)
  wow.slash("/gt show")
  eq(GatherTallyFrame:IsShown(), true)
  eq(GatherTallyDB.settings.hidden, false)
  GatherTallyFrame:SetPoint("LEFT", 40, 12)
  GatherTallyFrame:GetScript("OnDragStop")(GatherTallyFrame)
  local p = GatherTallyDB.settings.point
  eq(p[1], "LEFT"); eq(p[3], 40); eq(p[4], 12)
end)

test("a saved position and hidden setting are used after a reload", function(wow)
  local ns, w = boot(wow, { settings = { point = { "BOTTOMLEFT", "BOTTOMLEFT", 100, 200 }, hidden = true } })
  local point, rel, relPoint, x, y = GatherTallyFrame:GetPoint()
  eq(point, "BOTTOMLEFT"); eq(rel, UIParent); eq(x, 100); eq(y, 200)
  loot(wow, w, { { id = 2447, qty = 1 } })
  eq(GatherTallyFrame:IsShown(), false)
  eq(GatherTallyDB.version, 3, "1.3 saves version 3")
end)

test("login starts a fresh session", function(wow)
  local ns, w = boot(wow)
  loot(wow, w, { { id = 2447, qty = 1 } })
  wow.clock = wow.clock + 100
  wow.fire("PLAYER_LOGIN")
  eq(ns.Total(ns.session), 0)
  eq(ns.session.start, GetTime())
end)

test("the tooltip lists the top items of each kind", function(wow)
  local ns, w = boot(wow)
  loot(wow, w, { { id = 2447, qty = 2 }, { id = 2770, qty = 8 } })
  GatherTallyFrame:GetScript("OnEnter")(GatherTallyFrame)
  local lines = wow.tooltip.lines
  eq(wow.tooltip.shown, true)
  eq(lines[1], "Gather Tally")
  eq(lines[2], "Herbs: 2 (per hour after 5 minutes)")
  eq(lines[3], linkOf(2447) .. " = 2")
  eq(lines[4], "Ores: 8 (per hour after 5 minutes)")
  eq(lines[5], linkOf(2770) .. " = 8")
  GatherTallyFrame:GetScript("OnLeave")(GatherTallyFrame)
  eq(wow.tooltip.shown, false)
end)

test("slash commands before login and unknown words", function(wow)
  world()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/gt")
  eq(#wow.chat, 0, "nothing before login")
  wow.fire("PLAYER_LOGIN")
  wow.slash("/gt what")
  eq(lastChat(wow):find("/gt shows this session", 1, true) ~= nil, true)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

local P = "|cffffd100Gather Tally:|r "

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

test("German client: chat, help and the command answers in German, the command words stay English", function(wow)
  wow.locale = "deDE"
  local ns, w = boot(wow)
  wow.slash("/gt")
  eq(wow.chat[1], P .. "Kräuter: noch keine, Erze: noch keine.")
  eq(wow.chat[2], P .. "/gt reset startet eine neue Sitzung, /gt hide und /gt show blenden die Anzeige aus oder ein, /gt goal setzt ein Ziel, /gt price setzt deinen eigenen Preis.")
  loot(wow, w, { { id = 2447, qty = 4 }, { id = 2770, qty = 1 } })
  wow.slash("/gt")
  eq(wow.chat[3], P .. "Kräuter: 4 (pro Stunde nach 5 Minuten), Erze: 1 (pro Stunde nach 5 Minuten).")
  eq(wow.chat[4], P .. "Am meisten gesammelt: " .. linkOf(2447) .. " x4, " .. linkOf(2770) .. " x1")
  wow.clock = wow.clock + 600
  wow.slash("/gt")
  eq(wow.chat[6], P .. "Kräuter: 4 (24 pro Stunde), Erze: 1 (6 pro Stunde).")
  wow.slash("/gt hide")
  eq(wow.chat[9], P .. "Die Anzeige ist ausgeblendet. /gt show holt sie zurück.")
  wow.slash("/gt show")
  eq(wow.chat[10], P .. "Die Anzeige erscheint, sobald du in dieser Sitzung etwas gesammelt oder ein offenes Ziel hast.")
  wow.slash("/gt reset")
  eq(wow.chat[11], P .. "Neue Sitzung gestartet.")
  wow.slash("/gt ausblenden")
  eq(wow.chat[12], P .. "/gt zeigt diese Sitzung, /gt reset startet eine neue, /gt hide und /gt show blenden die Anzeige aus oder ein, /gt goal setzt ein Ziel, /gt price setzt deinen eigenen Preis.",
    "German command words are not commands")
  eq(GatherTallyDB.settings.hidden, false)
end)

test("German client: the display and its tooltip in German", function(wow)
  wow.locale = "deDE"
  local ns, w = boot(wow)
  loot(wow, w, { { id = 2447, qty = 6 } })
  eq(GatherTallyFrame.herb:GetText(), "Kräuter 6")
  eq(GatherTallyFrame.ore:GetText(), "Erze 0")
  wow.clock = wow.clock + 3600
  GatherTallyFrame:GetScript("OnUpdate")(GatherTallyFrame, 5)
  eq(GatherTallyFrame.herb:GetText(), "Kräuter 6  |cff9d9d9d6/Std.|r")
  GatherTallyFrame:GetScript("OnEnter")(GatherTallyFrame)
  local lines = wow.tooltip.lines
  eq(lines[1], "Gather Tally")
  eq(lines[2], "Kräuter: 6 (6 pro Stunde)")
  eq(lines[3], linkOf(2447) .. " = 6")
  eq(lines[4], "Erze: noch keine")
  eq(lines[5], "Zum Verschieben ziehen. /gt reset startet eine neue Sitzung.")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
  end
  eq(n, 58, "every text on screen has its German one")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enGB"
  local ns, w = boot(wow)
  eq(next(ns.L), nil)
  loot(wow, w, { { id = 2770, qty = 2 } })
  eq(GatherTallyFrame.herb:GetText(), "Herbs 0")
  eq(GatherTallyFrame.ore:GetText(), "Ores 2")
  wow.slash("/gt")
  eq(wow.chat[1], P .. "Herbs: none yet, Ores: 2 (per hour after 5 minutes).")
end)

-- 1.2: goals -------------------------------------------------------------------------------------------

local function goal(ns, id) return (ns.FindGoal(GatherTallyDB.goals, id)) end

test("goal amounts: whole numbers from 1 to 9999, or off", function(wow)
  local ns = boot(wow)
  eq(ns.ParseAmount("200"), 200)
  eq(ns.ParseAmount("1"), 1)
  eq(ns.ParseAmount("9999"), 9999)
  eq(ns.ParseAmount("10000"), nil, "too many")
  eq(ns.ParseAmount("0"), 0, "0 removes")
  eq(ns.ParseAmount("OFF"), 0)
  eq(ns.ParseAmount("-5"), nil)
  eq(ns.ParseAmount("2.5"), nil)
  eq(ns.ParseAmount("lots"), nil)
  eq(ns.ParseAmount(nil), nil)
  local item, amount = ns.ParseGoal("  " .. linkOf(2770) .. "   50 ")
  eq(item, linkOf(2770)); eq(amount, 50)
  item, amount = ns.ParseGoal("Copper Ore 50")
  eq(item, "Copper Ore", "a name with a space"); eq(amount, 50)
  eq(ns.ParseGoal("200"), nil, "no item")
  eq(ns.ParseGoal(""), nil)
end)

test("the item of a goal comes from a link, an ID or a name of this session", function(wow)
  local ns, w = boot(wow)
  local id, name, link = ns.ResolveItem(linkOf(2770), ns.session, {})
  eq(id, 2770); eq(name, "Copper Ore"); eq(link, linkOf(2770))
  id, name, link = ns.ResolveItem("2447", ns.session, {})
  eq(id, 2447); eq(name, nil); eq(link, nil)
  eq(ns.ResolveItem("Silverleaf", ns.session, {}), nil, "not gathered, no goal")
  loot(wow, w, { { id = 765, qty = 1 } })
  id, name, link = ns.ResolveItem("silverleaf", ns.session, {})
  eq(id, 765, "case does not matter"); eq(link, linkOf(765))
  eq(ns.ResolveItem("[Silverleaf]", ns.session, {}), 765, "brackets typed by hand")
  eq(ns.ResolveItem("Copper Ore", ns.session, { { itemID = 2770, name = "Copper Ore" } }), 2770, "name of a goal")
  eq(ns.ResolveItem("", ns.session, {}), nil)
end)

test("/gt goal with a shift-clicked link sets a goal and the display shows it", function(wow)
  local ns, w = boot(wow)
  eq(GatherTallyFrame:IsShown(), false)
  wow.slash("/gt goal " .. linkOf(2447) .. " 200")
  local g = goal(ns, 2447)
  eq(g.target, 200); eq(g.done, 0); eq(g.kind, "herb"); eq(g.link, linkOf(2447)); eq(g.name, "Peacebloom")
  eq(lastChat(wow), P .. "New goal: " .. linkOf(2447) .. " 0/200. Everything you loot from now on counts, on any of your characters.")
  eq(GatherTallyFrame:IsShown(), true, "an open goal shows the display")
  eq(GatherTallyFrame.goals[1]:GetText(), "Peacebloom 0/200")
  loot(wow, w, { { id = 2447, qty = 7 }, { id = 2770, qty = 3 } })
  eq(g.done, 7, "only its own item counts")
  eq(GatherTallyFrame.goals[1]:GetText(), "Peacebloom 7/200")
end)

test("/gt goal by item ID or by name, names from the client when it knows them", function(wow)
  local ns, w = boot(wow)
  w.cached = { [2770] = true }
  wow.slash("/gt goal 2770 50")
  eq(goal(ns, 2770).name, "Copper Ore", "name the client knows")
  eq(goal(ns, 2770).kind, "ore")
  wow.slash("/gt goal 765 20")
  eq(goal(ns, 765).name, "item:765", "uncached: a stand-in until it is looted")
  loot(wow, w, { { id = 765, qty = 2 } })
  eq(goal(ns, 765).name, "Silverleaf", "the loot brings the name")
  eq(goal(ns, 765).link, linkOf(765))
  loot(wow, w, { { id = 2447, qty = 1 } })
  wow.slash("/gt goal PEACEBLOOM 10")
  eq(goal(ns, 2447).target, 10, "name of an item of this session")
  w.secretName = true
  wow.slash("/gt goals clear")
  wow.slash("/gt goal 2770 5")
  eq(goal(ns, 2770).name, "item:2770", "a secret name is skipped")
end)

test("goals refuse items that are not herbs or ores, unknown items and bad amounts", function(wow)
  local ns = boot(wow)
  wow.slash("/gt goal " .. linkOf(2589) .. " 20")
  eq(lastChat(wow), P .. "Only herbs and ores can be goals: Gather Tally counts nothing else.")
  wow.slash("/gt goal 6948 1")
  eq(#GatherTallyDB.goals, 0)
  wow.slash("/gt goal 99999 5")
  eq(lastChat(wow), P .. "Only herbs and ores can be goals: Gather Tally counts nothing else.", "the client has no such item")
  wow.slash("/gt goal Mageroyal 5")
  eq(lastChat(wow), P .. "Gather Tally does not know this item. Shift-click it into chat, or gather it once first.")
  wow.slash("/gt goal " .. linkOf(2447) .. " many")
  eq(lastChat(wow), P .. "The amount is a whole number from 1 to 9999, or off.")
  wow.slash("/gt goal " .. linkOf(2447) .. " 12000")
  eq(lastChat(wow), P .. "The amount is a whole number from 1 to 9999, or off.")
  eq(#GatherTallyDB.goals, 0)
  C_Item = nil
  wow.slash("/gt goal 2447 5")
  eq(#GatherTallyDB.goals, 0, "without the item API the kind is unknown")
end)

test("reaching a goal is said once, more loot keeps counting", function(wow)
  local ns, w = boot(wow)
  wow.slash("/gt goal " .. linkOf(2770) .. " 10")
  loot(wow, w, { { id = 2770, qty = 6 } })
  local before = #wow.chat
  loot(wow, w, { { id = 2770, qty = 2 }, { id = 2770, qty = 3 } })
  eq(#wow.chat, before + 1, "one line for the window that reached it")
  eq(lastChat(wow), P .. "Goal reached: " .. linkOf(2770) .. " 11/10 (reached)")
  eq(goal(ns, 2770).reached, true)
  loot(wow, w, { { id = 2770, qty = 4 } })
  eq(#wow.chat, before + 1, "no second message")
  eq(goal(ns, 2770).done, 15)
  eq(GatherTallyFrame.goals[1]:GetText(), "Copper Ore 15/10  |cff40ff40done|r")
end)

test("changing the amount keeps the progress, off removes a goal", function(wow)
  local ns, w = boot(wow)
  wow.slash("/gt goal " .. linkOf(2770) .. " 5")
  loot(wow, w, { { id = 2770, qty = 5 } })
  eq(goal(ns, 2770).reached, true)
  wow.slash("/gt goal Copper Ore 20")
  eq(lastChat(wow), P .. "Goal changed: " .. linkOf(2770) .. " 5/20")
  eq(goal(ns, 2770).done, 5); eq(goal(ns, 2770).reached, false, "a higher amount opens it again")
  loot(wow, w, { { id = 2770, qty = 15 } })
  eq(lastChat(wow), P .. "Goal reached: " .. linkOf(2770) .. " 20/20 (reached)")
  wow.slash("/gt goal Copper Ore off")
  eq(lastChat(wow), P .. "Goal removed: " .. linkOf(2770))
  eq(#GatherTallyDB.goals, 0)
  wow.slash("/gt goal Copper Ore 0")
  eq(lastChat(wow), P .. "There is no goal for this item.")
end)

test("at most five goals, /gt goals lists them, /gt goals clear removes all", function(wow)
  local ns = boot(wow)
  wow.slash("/gt goals")
  eq(lastChat(wow), P .. "No goals yet. /gt goal, then shift-click a herb or ore into chat and add the amount, for example 200.")
  for _, id in ipairs({ 2447, 765, 2770 }) do wow.slash("/gt goal " .. id .. " 10") end
  GatherTallyDB.goals[4] = { itemID = 1, kind = "herb", name = "A", target = 1, done = 0 }
  GatherTallyDB.goals[5] = { itemID = 2, kind = "herb", name = "B", target = 1, done = 1, reached = true }
  wow.slash("/gt goal 2447 30")
  eq(goal(ns, 2447).target, 30, "changing one is fine when full")
  ITEMS[3] = { "Mageroyal", 7, 9 }
  wow.slash("/gt goal 3 10")
  ITEMS[3] = nil
  eq(lastChat(wow), P .. "You already have 5 goals. /gt goal [item] off removes one.")
  eq(#GatherTallyDB.goals, 5)
  wow.slash("/gt goals")
  eq(lastChat(wow), P .. "Goals: item:2447 0/30, item:765 0/10, item:2770 0/10, A 0/1, B 1/1 (reached)")
  wow.slash("/gt goal")
  eq(lastChat(wow), P .. "/gt goal [item] 200 sets a goal, /gt goal [item] off removes it, /gt goals lists them, /gt goals clear removes all.")
  eq(lastChat(wow, 1):find("Goals: ", 1, true) ~= nil, true, "/gt goal alone lists too")
  wow.slash("/gt goals clear")
  eq(lastChat(wow), P .. "All goals removed (5).")
  eq(#GatherTallyDB.goals, 0)
  eq(GatherTallyFrame:IsShown(), false, "no goal, nothing gathered")
end)

test("goals survive /gt reset and a reload, the session does not", function(wow)
  local ns, w = boot(wow)
  wow.slash("/gt goal " .. linkOf(2447) .. " 100")
  loot(wow, w, { { id = 2447, qty = 30 } })
  wow.slash("/gt reset")
  eq(goal(ns, 2447).done, 30)
  eq(GatherTallyFrame:IsShown(), true, "the open goal keeps the display")
  eq(GatherTallyFrame.herb:GetText(), "Herbs 0")
  local saved = GatherTallyDB
  wow.fire("PLAYER_LOGIN")
  eq(GatherTallyDB, saved)
  eq(goal(ns, 2447).done, 30)
  loot(wow, w, { { id = 2447, qty = 5 } })
  eq(goal(ns, 2447).done, 35)
  eq(ns.session.totals.herb, 5)
end)

test("saved data of 1.1 is kept and gets an empty goal list", function(wow)
  local ns, w = boot(wow, { version = 1, settings = { point = { "LEFT", "LEFT", 10, 20 }, hidden = true } })
  eq(GatherTallyDB.version, 3)
  eq(GatherTallyDB.settings.hidden, true)
  eq(GatherTallyDB.settings.point[3], 10)
  eq(type(GatherTallyDB.goals), "table"); eq(#GatherTallyDB.goals, 0)
  wow.slash("/gt goal 2770 10")
  eq(GatherTallyFrame:IsShown(), false, "hidden stays hidden")
  ns = boot(wow, { version = 1 })
  eq(type(GatherTallyDB.settings), "table", "1.0 data without settings")
  ns = boot(wow, { version = 1, settings = "broken", goals = "broken" })
  eq(type(GatherTallyDB.settings), "table"); eq(#GatherTallyDB.goals, 0)
end)

test("broken goal records are left out, good ones are repaired", function(wow)
  local ns = boot(wow)
  local db = ns.Migrate({ version = 2, goals = {
    { itemID = 2447, kind = "herb", name = "Peacebloom", target = 10, done = 12 },
    { itemID = "x", target = 10 },
    { itemID = 765, target = 0 },
    { itemID = 2770, target = 5, done = { secret = true }, kind = "gem", name = "" },
    "junk",
  } })
  eq(#db.goals, 2)
  eq(db.goals[1].reached, true, "done above target counts as reached")
  eq(db.goals[2].done, 0); eq(db.goals[2].kind, "herb"); eq(db.goals[2].name, "item:2770")
  eq(ns.Migrate(nil).version, 3)
end)

test("/gt and the tooltip show the goals", function(wow)
  local ns, w = boot(wow)
  wow.slash("/gt goal " .. linkOf(2447) .. " 50")
  wow.slash("/gt goal " .. linkOf(2770) .. " 2")
  loot(wow, w, { { id = 2447, qty = 4 }, { id = 2770, qty = 2 } })
  wow.slash("/gt")
  eq(lastChat(wow, 1), P .. "Goals: " .. linkOf(2447) .. " 4/50, " .. linkOf(2770) .. " 2/2 (reached)")
  GatherTallyFrame:GetScript("OnEnter")(GatherTallyFrame)
  local lines = wow.tooltip.lines
  eq(lines[6], "Goals:")
  eq(lines[7], linkOf(2447) .. " = 4/50")
  eq(lines[8], linkOf(2770) .. " = 2/2")
  eq(GatherTallyFrame.goals[2]:GetText(), "Copper Ore 2/2  |cff40ff40done|r")
  wow.slash("/gt goal Copper Ore off")
  eq(GatherTallyFrame.goals[2]:IsShown(), false, "the line of a removed goal goes away")
end)

test("goals count nothing from secret loot values", function(wow)
  local ns, w = boot(wow)
  wow.slash("/gt goal " .. linkOf(2770) .. " 10")
  loot(wow, w, { { id = 2770, qty = { secret = true } } })
  w.secretSubclass = true
  loot(wow, w, { { id = 2770, qty = 3 } })
  eq(goal(ns, 2770).done, 0)
end)

test("German client: goals in German, the command words stay English", function(wow)
  wow.locale = "deDE"
  local ns, w = boot(wow)
  wow.slash("/gt goals")
  eq(lastChat(wow), P .. "Noch keine Ziele. Tippe /gt goal, füg ein Kraut oder Erz per Shift-Klick in den Chat ein und häng die Menge an, zum Beispiel 200.")
  wow.slash("/gt goal " .. linkOf(2447) .. " 5")
  eq(lastChat(wow), P .. "Neues Ziel: " .. linkOf(2447) .. " 0/5. Alles, was du ab jetzt plünderst, zählt mit, auch auf deinen anderen Charakteren.")
  loot(wow, w, { { id = 2447, qty = 5 } })
  eq(lastChat(wow), P .. "Ziel erreicht: " .. linkOf(2447) .. " 5/5 (erreicht)")
  eq(GatherTallyFrame.goals[1]:GetText(), "Peacebloom 5/5  |cff40ff40geschafft|r")
  wow.slash("/gt goal Peacebloom 8")
  eq(lastChat(wow), P .. "Ziel geändert: " .. linkOf(2447) .. " 5/8")
  wow.slash("/gt goal Peacebloom viele")
  eq(lastChat(wow), P .. "Die Menge ist eine ganze Zahl von 1 bis 9999, oder off.")
  wow.slash("/gt goal Peacebloom aus")
  eq(goal(ns, 2447).target, 8, "German words are not commands")
  wow.slash("/gt goal " .. linkOf(2589) .. " 5")
  eq(lastChat(wow), P .. "Nur Kräuter und Erze können Ziele sein: Gather Tally zählt nichts anderes.")
  wow.slash("/gt goal Mageroyal 5")
  eq(lastChat(wow), P .. "Gather Tally kennt diesen Gegenstand nicht. Füg ihn per Shift-Klick in den Chat ein oder sammle ihn erst einmal.")
  wow.slash("/gt goals")
  eq(lastChat(wow), P .. "Ziele: " .. linkOf(2447) .. " 5/8")
  wow.slash("/gt goal")
  eq(lastChat(wow), P .. "/gt goal [Gegenstand] 200 setzt ein Ziel, /gt goal [Gegenstand] off entfernt es, /gt goals listet sie auf, /gt goals clear entfernt alle.")
  wow.slash("/gt goal Peacebloom off")
  eq(lastChat(wow), P .. "Ziel entfernt: " .. linkOf(2447))
  wow.slash("/gt goal Peacebloom off")
  eq(lastChat(wow), P .. "Für diesen Gegenstand gibt es kein Ziel.")
  for _, id in ipairs({ 2447, 765, 2770 }) do wow.slash("/gt goal " .. id .. " 10") end
  GatherTallyDB.goals[4] = { itemID = 1, kind = "herb", name = "A", target = 1, done = 0 }
  GatherTallyDB.goals[5] = { itemID = 2, kind = "herb", name = "B", target = 1, done = 0 }
  ITEMS[3] = { "Mageroyal", 7, 9 }
  wow.slash("/gt goal 3 10")
  ITEMS[3] = nil
  eq(lastChat(wow), P .. "Du hast schon 5 Ziele. /gt goal [Gegenstand] off entfernt eins.")
  GatherTallyFrame:GetScript("OnEnter")(GatherTallyFrame)
  local found = false
  for _, l in ipairs(wow.tooltip.lines) do if l == "Ziele:" then found = true end end
  eq(found, true, "tooltip heading")
  wow.slash("/gt goals clear")
  eq(lastChat(wow), P .. "Alle Ziele entfernt (5).")
end)

-- 1.3: value in gold -----------------------------------------------------------------------------------

local function allInfo(w) w.info = { [2447] = true, [765] = true, [2770] = true, [2589] = true } end

test("prices are read as gold, silver and copper", function(wow)
  local ns = boot(wow)
  eq(ns.ParseMoney("12g 50s"), 125000)
  eq(ns.ParseMoney("12G50S"), 125000, "no space, capitals")
  eq(ns.ParseMoney("75s"), 7500)
  eq(ns.ParseMoney("3s 20c"), 320)
  eq(ns.ParseMoney("1c"), 1)
  eq(ns.ParseMoney("99999g"), 999990000, "the highest gold")
  eq(ns.ParseMoney("100000g"), nil, "too much")
  eq(ns.ParseMoney("150s"), nil, "silver below 100")
  eq(ns.ParseMoney("5g 5g"), nil, "a coin twice")
  eq(ns.ParseMoney("0g"), nil, "nothing")
  eq(ns.ParseMoney("12"), nil, "a bare number is not a price")
  eq(ns.ParseMoney("12k"), nil)
  eq(ns.ParseMoney("-5g"), nil)
  eq(ns.ParseMoney(""), nil)
  eq(ns.ParseMoney(nil), nil)
end)

test("the price command splits the item from the price", function(wow)
  local ns = boot(wow)
  local item, copper = ns.ParsePrice(" " .. linkOf(2447) .. " 12g 50s ")
  eq(item, linkOf(2447)); eq(copper, 125000)
  item, copper = ns.ParsePrice("Copper Ore 1g 2s 3c")
  eq(item, "Copper Ore", "a name with a space"); eq(copper, 10203)
  item, copper = ns.ParsePrice("2447 5g")
  eq(item, "2447", "an item ID stays the item"); eq(copper, 50000)
  item, copper = ns.ParsePrice("Peacebloom OFF")
  eq(item, "Peacebloom"); eq(copper, 0)
  item, copper = ns.ParsePrice("Peacebloom lots")
  eq(item, "Peacebloom"); eq(copper, nil, "unreadable price")
  item, copper = ns.ParsePrice("Peacebloom 5g 150s")
  eq(item, "Peacebloom"); eq(copper, nil)
  eq(ns.ParsePrice("12g"), nil, "no item")
  eq(ns.ParsePrice(""), nil)
end)

test("an own price wins over the vendor price, unknown items are counted apart", function(wow)
  local ns = boot(wow)
  local session = ns.NewSession(0)
  ns.Add(session, { kind = "herb", itemID = 2447, name = "Peacebloom", count = 10 }, 0)
  ns.Add(session, { kind = "ore", itemID = 2770, name = "Copper Ore", count = 4 }, 0)
  ns.Add(session, { kind = "herb", itemID = 765, name = "Silverleaf", count = 2 }, 0)
  local vendor = { [2447] = 4, [2770] = 5 }
  local function vendorOf(id) return vendor[id] end
  local v = ns.SessionValue(session, {}, vendorOf)
  eq(v.total, 60); eq(v.vendor, 60); eq(v.own, 0); eq(v.unpriced, 1, "Silverleaf has no price")
  local prices = { [2770] = { copper = 2000, name = "Copper Ore" } }
  v = ns.SessionValue(session, prices, vendorOf)
  eq(v.own, 8000); eq(v.vendor, 40); eq(v.total, 8040)
  eq(ns.UnitPrice(2770, prices, vendorOf), 2000)
  eq(select(2, ns.UnitPrice(2447, prices, vendorOf)), "vendor")
  eq(ns.UnitPrice(765, prices, vendorOf), nil)
  eq(ns.UnitPrice(2447, nil, function() return { secret = true } end), nil, "a secret vendor price is skipped")
  eq(ns.UnitPrice(2447, nil, function() return 0 end), nil, "0 means no vendor price")
  eq(ns.SessionValue(ns.NewSession(0), nil, nil).total, 0)
end)

test("money is written as gold, silver and copper, with coin icons when the client has them", function(wow)
  local ns = boot(wow)
  eq(ns.PlainMoney(125000), "12g 50s")
  eq(ns.PlainMoney(10203), "1g 2s 3c")
  eq(ns.PlainMoney(7), "7c")
  eq(ns.PlainMoney(0), "0c")
  eq(ns.Money(125000), "12g 50s", "the stand-in has no coin icons")
  GetCoinTextureString = function(c) return "<" .. c .. ">" end
  eq(ns.Money(125000), "<125000>")
  eq(ns.Money(0), "0c", "zero is never handed to the client")
  GetCoinTextureString = function() error("broken") end
  eq(ns.Money(300), "3s", "an error falls back to text")
  GetCoinTextureString = function() return { secret = true } end
  eq(ns.Money(300), "3s")
end)

test("the value line says where the value comes from", function(wow)
  local ns = boot(wow)
  eq(ns.ValueLine({ total = 0, vendor = 0, own = 0, unpriced = 3 }, 3600), nil, "no price, no line")
  eq(ns.ValueLine({ total = 120, vendor = 120, own = 0, unpriced = 0 }, 60), "Value: 1s 20c (per hour after 5 minutes), vendor prices")
  eq(ns.ValueLine({ total = 50000, vendor = 0, own = 50000, unpriced = 2 }, 1800),
    "Value: 5g (10g per hour), your prices, 2 without a price")
  eq(ns.ValueLine({ total = 50040, vendor = 40, own = 50000, unpriced = 0 }, 3600),
    "Value: 5g 40c (5g 40c per hour), vendor prices 40c, your prices 5g")
end)

test("/gt shows the vendor value of the session, items the client does not know yet are skipped", function(wow)
  local ns, w = boot(wow)
  loot(wow, w, { { id = 2447, qty = 10 }, { id = 2770, qty = 4 } })
  wow.slash("/gt")
  eq(lastChat(wow, 1):find("Value", 1, true), nil, "nothing known yet: no value line")
  w.info = { [2447] = true }
  wow.slash("/gt")
  eq(lastChat(wow, 1), P .. "Value: 40c (per hour after 5 minutes), vendor prices, 1 without a price")
  allInfo(w)
  wow.clock = wow.clock + 1800
  wow.slash("/gt")
  eq(lastChat(wow, 1), P .. "Value: 60c (1s 20c per hour), vendor prices")
  w.secretSell = true
  wow.slash("/gt")
  eq(lastChat(wow, 1):find("Value", 1, true), nil, "secret vendor prices count as unknown")
end)

test("the tooltip shows the value, per hour and both kinds of price", function(wow)
  local ns, w = boot(wow)
  allInfo(w)
  loot(wow, w, { { id = 2447, qty = 10 }, { id = 2770, qty = 4 } })
  wow.slash("/gt price " .. linkOf(2770) .. " 20s")
  GatherTallyFrame:GetScript("OnEnter")(GatherTallyFrame)
  local lines = wow.tooltip.lines
  eq(lines[6], "Value = 80s 40c")
  eq(lines[7], "Per hour = after 5 minutes")
  eq(lines[8], "from vendor prices = 40c")
  eq(lines[9], "from your prices = 80s")
  eq(lines[10], "Vendor price: what a merchant pays, not the auction house.")
  eq(lines[11], "Drag to move. /gt reset starts a new session.")
  wow.clock = wow.clock + 3600
  wow.slash("/gt prices clear")
  w.info = { [2770] = true }
  GatherTallyFrame:GetScript("OnEnter")(GatherTallyFrame)
  lines = wow.tooltip.lines
  eq(lines[6], "Value = 20c"); eq(lines[7], "Per hour = 20c")
  eq(lines[8], "from vendor prices = 20c")
  eq(lines[9], "1 without a price")
end)

test("/gt price sets, changes and removes an own price, saved for the account", function(wow)
  local ns, w = boot(wow)
  wow.slash("/gt price " .. linkOf(2447) .. " 12g 50s")
  eq(lastChat(wow), P .. "Your price for " .. linkOf(2447) .. ": 12g 50s for one. It replaces the vendor price, on all your characters.")
  local p = GatherTallyDB.prices[2447]
  eq(p.copper, 125000); eq(p.kind, "herb"); eq(p.name, "Peacebloom")
  loot(wow, w, { { id = 2447, qty = 2 } })
  wow.slash("/gt")
  eq(lastChat(wow, 1), P .. "Value: 25g (per hour after 5 minutes), your prices")
  wow.slash("/gt price peacebloom 1g")
  eq(GatherTallyDB.prices[2447].copper, 10000, "a name of the session")
  wow.slash("/gt price Peacebloom off")
  eq(lastChat(wow), P .. "Your price for " .. linkOf(2447) .. " is removed, the vendor price counts again.")
  eq(GatherTallyDB.prices[2447], nil)
  wow.slash("/gt price Peacebloom off")
  eq(lastChat(wow), P .. "You have no own price for this item.")
  w.cached = { [2770] = true }
  wow.slash("/gt price 2770 3s")
  wow.fire("PLAYER_LOGIN")
  eq(GatherTallyDB.prices[2770].copper, 300, "kept after a reload")
  wow.slash("/gt reset")
  wow.slash("/gt price Copper Ore off")
  eq(GatherTallyDB.prices[2770], nil, "the name of a saved price works after a reset")
end)

test("/gt price refuses bad prices, unknown items and items that are not herbs or ores", function(wow)
  local ns = boot(wow)
  wow.slash("/gt price " .. linkOf(2447) .. " 12")
  eq(lastChat(wow), P .. "The price is gold, silver and copper, for example 12g 50s or 75s, or off.")
  wow.slash("/gt price " .. linkOf(2447) .. " 1g 200s")
  eq(lastChat(wow), P .. "The price is gold, silver and copper, for example 12g 50s or 75s, or off.")
  wow.slash("/gt price " .. linkOf(2589) .. " 1g")
  eq(lastChat(wow), P .. "Only herbs and ores can have a price: Gather Tally counts nothing else.")
  wow.slash("/gt price Mageroyal 1g")
  eq(lastChat(wow), P .. "Gather Tally does not know this item. Shift-click it into chat, or gather it once first.")
  wow.slash("/gt price 12g")
  eq(lastChat(wow), P .. "/gt price [item] 12g 50s sets your own price for one, /gt price [item] off removes it, /gt prices lists them, /gt prices clear removes all.")
  eq(next(GatherTallyDB.prices), nil)
end)

test("/gt prices lists the own prices by name, /gt prices clear removes all", function(wow)
  local ns = boot(wow)
  wow.slash("/gt prices")
  eq(lastChat(wow), P .. "No own prices yet. Gather Tally uses vendor prices: what a merchant pays, not the auction house.")
  wow.slash("/gt price " .. linkOf(2770) .. " 2s")
  wow.slash("/gt price " .. linkOf(765) .. " 1g 5c")
  local before = #wow.chat
  wow.slash("/gt prices")
  eq(#wow.chat, before + 3)
  eq(lastChat(wow, 2), P .. "Your prices (for one, they replace the vendor price):")
  eq(lastChat(wow, 1), P .. linkOf(2770) .. ": 2s", "Copper Ore before Silverleaf")
  eq(lastChat(wow), P .. linkOf(765) .. ": 1g 5c")
  wow.slash("/gt price")
  eq(lastChat(wow):find("/gt price [item] 12g 50s", 1, true) ~= nil, true, "/gt price alone lists and helps")
  wow.slash("/gt prices clear")
  eq(lastChat(wow), P .. "All own prices removed (2).")
  eq(next(GatherTallyDB.prices), nil)
end)

test("saved data of 1.2 keeps its goals and settings and gets an empty price list", function(wow)
  local ns, w = boot(wow, { version = 2, settings = { hidden = true },
    goals = { { itemID = 2447, kind = "herb", name = "Peacebloom", target = 50, done = 20, reached = false } } })
  eq(GatherTallyDB.version, 3)
  eq(GatherTallyDB.settings.hidden, true)
  eq(GatherTallyDB.goals[1].done, 20)
  eq(type(GatherTallyDB.prices), "table"); eq(next(GatherTallyDB.prices), nil)
  local db = ns.Migrate({ version = 3, prices = {
    [2447] = { copper = 500, kind = "herb", name = "Peacebloom" },
    [765] = { copper = 0 },
    [2770] = { copper = 2.5 },
    [3] = { copper = 100, kind = "gem", name = "" },
    x = { copper = 100 },
    [4] = "junk",
  } })
  eq(db.prices[2447].copper, 500)
  eq(db.prices[765], nil); eq(db.prices[2770], nil); eq(db.prices.x, nil); eq(db.prices[4], nil)
  eq(db.prices[3].kind, "herb"); eq(db.prices[3].name, "item:3")
  eq(type(ns.Migrate({ prices = "broken" }).prices), "table")
end)

test("without the item info API the value is simply left out", function(wow)
  local ns, w = boot(wow)
  allInfo(w)
  C_Item.GetItemInfo = nil
  loot(wow, w, { { id = 2447, qty = 3 } })
  wow.slash("/gt")
  eq(lastChat(wow, 1):find("Value", 1, true), nil)
  GetItemInfo = function(id) return "Peacebloom", nil, 1, 1, 1, "", "", 1, "", 1, 7 end
  wow.slash("/gt")
  eq(lastChat(wow, 1), P .. "Value: 21c (per hour after 5 minutes), vendor prices", "falls back to the old global")
  GetItemInfo = function() error("gone") end
  wow.slash("/gt")
  eq(lastChat(wow, 1):find("Value", 1, true), nil, "an error is not passed on")
end)

test("German client: value and prices in German, the command words stay English", function(wow)
  wow.locale = "deDE"
  local ns, w = boot(wow)
  allInfo(w)
  loot(wow, w, { { id = 2447, qty = 10 } })
  wow.slash("/gt")
  eq(lastChat(wow, 1), P .. "Wert: 40c (pro Stunde nach 5 Minuten), Händlerpreise")
  wow.slash("/gt prices")
  eq(lastChat(wow), P .. "Noch keine eigenen Preise. Gather Tally nimmt Händlerpreise: was ein Händler zahlt, nicht das Auktionshaus.")
  wow.slash("/gt price " .. linkOf(2770) .. " 2s")
  eq(lastChat(wow), P .. "Dein Preis für " .. linkOf(2770) .. ": 2s für eins. Er ersetzt den Händlerpreis, auf all deinen Charakteren.")
  loot(wow, w, { { id = 2770, qty = 1 } })
  wow.clock = wow.clock + 3600
  wow.slash("/gt")
  eq(lastChat(wow, 1), P .. "Wert: 2s 40c (2s 40c pro Stunde), Händlerpreise 40c, deine Preise 2s")
  GatherTallyFrame:GetScript("OnEnter")(GatherTallyFrame)
  local lines = wow.tooltip.lines
  eq(lines[6], "Wert = 2s 40c"); eq(lines[7], "Pro Stunde = 2s 40c")
  eq(lines[8], "aus Händlerpreisen = 40c"); eq(lines[9], "aus deinen Preisen = 2s")
  eq(lines[10], "Händlerpreis: was ein Händler zahlt, nicht das Auktionshaus.")
  wow.slash("/gt price " .. linkOf(2770) .. " 2 Silber")
  eq(lastChat(wow), P .. "Der Preis ist Gold, Silber und Kupfer, zum Beispiel 12g 50s oder 75s, oder off.")
  wow.slash("/gt price " .. linkOf(2589) .. " 1g")
  eq(lastChat(wow), P .. "Nur Kräuter und Erze können einen Preis haben: Gather Tally zählt nichts anderes.")
  wow.slash("/gt price")
  eq(lastChat(wow), P .. "/gt price [Gegenstand] 12g 50s setzt deinen eigenen Preis für eins, /gt price [Gegenstand] off entfernt ihn, /gt prices listet sie auf, /gt prices clear entfernt alle.")
  wow.slash("/gt price Copper Ore aus")
  eq(GatherTallyDB.prices[2770].copper, 200, "German words are not commands")
  wow.slash("/gt price Copper Ore off")
  eq(lastChat(wow), P .. "Dein Preis für " .. linkOf(2770) .. " ist entfernt, der Händlerpreis zählt wieder.")
  wow.slash("/gt price Copper Ore off")
  eq(lastChat(wow), P .. "Für diesen Gegenstand hast du keinen eigenen Preis.")
  wow.slash("/gt price " .. linkOf(2770) .. " 1c")
  wow.slash("/gt prices")
  eq(lastChat(wow, 1), P .. "Deine Preise (für eins, sie ersetzen den Händlerpreis):")
  wow.slash("/gt prices clear")
  eq(lastChat(wow), P .. "Alle eigenen Preise entfernt (1).")
  ns.Print(ns.ValueLine({ total = 5, vendor = 5, own = 0, unpriced = 2 }, 0))
  eq(lastChat(wow), P .. "Wert: 5c (pro Stunde nach 5 Minuten), Händlerpreise, 2 ohne Preis")
end)
