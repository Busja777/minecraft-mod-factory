local _, ns = ...
local L = ns.L

-- Pure bookkeeping: no frames, no events. Everything here runs outside the game in the tests.

ns.KINDS = { "herb", "ore" }
ns.KIND_LABEL = { herb = "Herbs", ore = "Ores" }

ns.MIN_RATE_SECONDS = 300 -- a rate is shown once 5 minutes have passed since the first item
ns.TOP = 5                -- items listed in chat and in the tooltip

-- Item classes from the client's own enums, with the numbers they have always had as fallback.
local function enum(group, key, fallback)
  local t = Enum and Enum[group]
  local v = t and t[key]
  if type(v) == "number" then return v end
  return fallback
end

ns.CLASS_TRADEGOODS = enum("ItemClass", "Tradegoods", 7)
ns.SUBCLASS_HERB = enum("ItemTradeGoodsSubclass", "Herb", 9)
ns.SUBCLASS_ORE = enum("ItemTradeGoodsSubclass", "MetalAndStone", 7)
ns.LOOT_SLOT_ITEM = enum("LootSlotType", "Item", LOOT_SLOT_ITEM or 1)

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A value read from the game; nil when it is missing or must not be used.
function ns.Plain(value)
  if value == nil or ns.IsSecret(value) then return nil end
  return value
end

-- "herb", "ore" or nil for anything else.
function ns.KindOf(classID, subclassID)
  classID, subclassID = ns.Plain(classID), ns.Plain(subclassID)
  if type(classID) ~= "number" or type(subclassID) ~= "number" then return nil end
  if classID ~= ns.CLASS_TRADEGOODS then return nil end
  if subclassID == ns.SUBCLASS_HERB then return "herb" end
  if subclassID == ns.SUBCLASS_ORE then return "ore" end
  return nil
end

function ns.ItemIDFromLink(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

function ns.NameFromLink(link)
  if type(link) ~= "string" then return nil end
  local name = link:match("%[(.-)%]")
  if name and name ~= "" then return name end
  return nil
end

-- One loot slot as a plain record { kind, itemID, name, link, count }, or nil when it is not a
-- herb or ore, or when any value needed is unknown or secret.
function ns.LootEntry(slotType, link, name, quantity, itemID, classID, subclassID)
  slotType, link, name, quantity = ns.Plain(slotType), ns.Plain(link), ns.Plain(name), ns.Plain(quantity)
  itemID = ns.Plain(itemID)
  if slotType ~= ns.LOOT_SLOT_ITEM then return nil end
  if type(quantity) ~= "number" or quantity < 1 or quantity ~= math.floor(quantity) then return nil end
  local kind = ns.KindOf(classID, subclassID)
  if not kind then return nil end
  if type(itemID) ~= "number" then itemID = ns.ItemIDFromLink(link) end
  if not itemID then return nil end
  if type(link) ~= "string" or link == "" then link = nil end
  if type(name) ~= "string" or name == "" then name = ns.NameFromLink(link) end
  return { kind = kind, itemID = itemID, name = name or ("item:" .. itemID), link = link, count = quantity }
end

-- A session: what was gathered since login, a reload or /gt reset. first is the time of the first
-- herb or ore, the start of the per-hour rate.
function ns.NewSession(now)
  return { start = now, first = nil, items = {}, totals = { herb = 0, ore = 0 } }
end

function ns.Add(session, entry, now)
  if not entry then return end
  local item = session.items[entry.itemID]
  if not item then
    item = { itemID = entry.itemID, kind = entry.kind, name = entry.name, link = entry.link, count = 0 }
    session.items[entry.itemID] = item
  end
  if entry.link then item.link = entry.link end
  item.count = item.count + entry.count
  session.totals[entry.kind] = (session.totals[entry.kind] or 0) + entry.count
  session.first = session.first or now
end

function ns.Total(session)
  return (session.totals.herb or 0) + (session.totals.ore or 0)
end

-- Seconds since the first herb or ore of the session, nil before it.
function ns.Elapsed(session, now)
  if not session.first then return nil end
  local s = now - session.first
  return s > 0 and s or 0
end

-- Items per hour, nil while there is nothing or less than MIN_RATE_SECONDS to measure:
-- one node in the first minute would otherwise read as hundreds per hour.
function ns.PerHour(count, seconds)
  if not count or count <= 0 then return nil end
  if not seconds or seconds < ns.MIN_RATE_SECONDS then return nil end
  return math.floor(count * 3600 / seconds + 0.5)
end

function ns.Rate(session, kind, now)
  return ns.PerHour(session.totals[kind] or 0, ns.Elapsed(session, now))
end

-- The items of one kind (or of both when kind is nil), most gathered first.
function ns.Top(session, kind, n)
  local list = {}
  for _, item in pairs(session.items) do
    if not kind or item.kind == kind then list[#list + 1] = item end
  end
  table.sort(list, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    if a.name ~= b.name then return a.name < b.name end
    return a.itemID < b.itemID
  end)
  if n then
    for i = #list, n + 1, -1 do list[i] = nil end
  end
  return list
end

-- "Herbs: 42 (120 per hour)" for chat.
function ns.KindLine(session, kind, now)
  local total = session.totals[kind] or 0
  local label = L[ns.KIND_LABEL[kind]]
  if total == 0 then return string.format(L["%s: none yet"], label) end
  local rate = ns.Rate(session, kind, now)
  if rate then return string.format(L["%s: %d (%d per hour)"], label, total, rate) end
  return string.format(L["%s: %d (per hour after 5 minutes)"], label, total)
end

-- "Herbs 42  ·  120/h" for the small display.
function ns.ShortLine(session, kind, now)
  local total = session.totals[kind] or 0
  local rate = ns.Rate(session, kind, now)
  local label = L[ns.KIND_LABEL[kind]]
  if rate then return string.format(L["%s %d  |cff9d9d9d%d/h|r"], label, total, rate) end
  return string.format(L["%s %d"], label, total)
end

function ns.ItemText(item)
  return string.format(L["%s x%d"], item.link or item.name, item.count)
end

-- 1.2: goals ---------------------------------------------------------------------------------------
-- A goal is "gather 200 of this herb or ore". It is saved for the whole account and counts every
-- matching item looted after it was set, across sessions; /gt reset does not touch it.
-- Record: { itemID, kind, name, link, target, done, reached }. reached is set once, when done first
-- reaches target, so "Goal reached" is said only once.

ns.MAX_GOALS = 5
ns.MAX_TARGET = 9999

local function wholeNumber(v)
  return type(v) == "number" and v == math.floor(v) and v >= 0 and v < math.huge
end

-- Makes saved data of any older version usable for this one. Never drops settings; only goal records
-- that cannot be used (no item, no amount) are left out.
function ns.Migrate(db)
  if type(db) ~= "table" then db = {} end
  if type(db.settings) ~= "table" then db.settings = {} end
  local goals = {}
  if type(db.goals) == "table" then
    for _, g in ipairs(db.goals) do
      if type(g) == "table" and wholeNumber(g.itemID) and g.itemID > 0 and wholeNumber(g.target) and g.target >= 1
        and #goals < ns.MAX_GOALS then
        if g.kind ~= "herb" and g.kind ~= "ore" then g.kind = "herb" end
        if not wholeNumber(g.done) then g.done = 0 end
        if type(g.name) ~= "string" or g.name == "" then g.name = "item:" .. g.itemID end
        if type(g.link) ~= "string" or g.link == "" then g.link = nil end
        g.reached = g.done >= g.target
        goals[#goals + 1] = g
      end
    end
  end
  db.goals = goals
  ns.MigratePrices(db) -- 1.3: own prices; data of 1.0 to 1.2 has none yet
  db.version = 3
  return db
end

function ns.FindGoal(goals, itemID)
  for i, g in ipairs(goals) do
    if g.itemID == itemID then return g, i end
  end
  return nil
end

-- The amount typed after the item: a whole number from 1 to MAX_TARGET, "off" (0), or nil when it is
-- something else.
function ns.ParseAmount(text)
  if type(text) ~= "string" then return nil end
  text = text:lower()
  if text == "off" or text == "0" then return 0 end
  if not text:match("^%d+$") then return nil end
  local n = tonumber(text)
  if n < 1 or n > ns.MAX_TARGET then return nil end
  return n
end

-- "/gt goal <item> <amount>" without "goal": the item part as typed and the amount, or nil.
-- The item may be a shift-clicked link (which can hold spaces), an item ID or a name.
function ns.ParseGoal(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  local item, amount = text:match("^(.-)%s+(%S+)$")
  if not item or item == "" then return nil end
  return item, ns.ParseAmount(amount)
end

-- What the typed item part names: itemID, name and link, from a link, an ID, or the name of an item
-- of this session, of a goal or of an own price (case does not matter). nil when it names nothing known.
function ns.ResolveItem(text, session, goals, prices)
  if type(text) ~= "string" or text == "" then return nil end
  local id = ns.ItemIDFromLink(text)
  if id then
    local link = text:find("|H", 1, true) and text or nil -- a shift-clicked link is the whole item part
    return id, ns.NameFromLink(text), link
  end
  if text:match("^%d+$") then return tonumber(text), nil, nil end
  local want = text:gsub("^%[", ""):gsub("%]$", ""):lower()
  local found
  for _, item in pairs(session and session.items or {}) do
    if type(item.name) == "string" and item.name:lower() == want then
      if not found or item.itemID < found.itemID then found = item end
    end
  end
  if not found then
    for _, g in ipairs(goals or {}) do
      if type(g.name) == "string" and g.name:lower() == want then found = g; break end
    end
  end
  if not found then
    for itemID, p in pairs(prices or {}) do
      if type(p.name) == "string" and p.name:lower() == want and (not found or itemID < found.itemID) then
        found = { itemID = itemID, name = p.name, link = p.link }
      end
    end
  end
  if found then return found.itemID, found.name, found.link end
  return nil
end

-- Sets or changes a goal. Changing the amount keeps what was already gathered towards it.
-- Returns the goal and "new" or "changed", or nil and "full" when there are MAX_GOALS already.
function ns.SetGoal(goals, itemID, kind, name, link, target)
  local g = ns.FindGoal(goals, itemID)
  if g then
    g.target = target
    if name then g.name = name end
    if link then g.link = link end
    g.reached = g.done >= target
    return g, "changed"
  end
  if #goals >= ns.MAX_GOALS then return nil, "full" end
  g = { itemID = itemID, kind = kind, name = name or ("item:" .. itemID), link = link, target = target, done = 0, reached = false }
  goals[#goals + 1] = g
  return g, "new"
end

function ns.RemoveGoal(goals, itemID)
  local g, i = ns.FindGoal(goals, itemID)
  if not g then return nil end
  table.remove(goals, i)
  return g
end

-- Counts one loot record towards its goal. Returns the goal when this record reached it.
function ns.CountGoal(goals, entry)
  if not entry or not goals then return nil end
  local g = ns.FindGoal(goals, entry.itemID)
  if not g then return nil end
  g.done = g.done + entry.count
  if entry.link then
    g.link = entry.link
    g.name = ns.NameFromLink(entry.link) or g.name
  end
  if not g.reached and g.done >= g.target then
    g.reached = true
    return g
  end
  return nil
end

function ns.OpenGoals(goals)
  local n = 0
  for _, g in ipairs(goals or {}) do
    if not g.reached then n = n + 1 end
  end
  return n
end

-- "[Peacebloom] 120/200" for chat and the tooltip; a reached goal says so.
function ns.GoalText(g)
  local item = g.link or g.name
  if g.reached then return string.format(L["%s %d/%d (reached)"], item, g.done, g.target) end
  return string.format(L["%s %d/%d"], item, g.done, g.target)
end

-- "Peacebloom 120/200" for the small display: the plain name keeps the line short.
function ns.GoalShort(g)
  if g.reached then return string.format(L["%s %d/%d  |cff40ff40done|r"], g.name, g.done, g.target) end
  return string.format(L["%s %d/%d"], g.name, g.done, g.target)
end

-- 1.3: value in gold -----------------------------------------------------------------------------
-- What the herbs and ores of the session are worth. The game tells addons only the vendor price (what
-- a merchant pays), never auction prices, so that is the default. A player can set an own price per
-- item; it is saved for the whole account and replaces the vendor price of that item.
-- Saved record: prices[itemID] = { copper, kind, name, link }.

ns.MAX_PRICE = 99999 * 10000 -- 99,999 gold, the most one item can be worth here

-- Makes the saved prices usable: anything without a whole positive price is left out.
function ns.MigratePrices(db)
  local prices = {}
  if type(db.prices) == "table" then
    for itemID, p in pairs(db.prices) do
      if wholeNumber(itemID) and itemID > 0 and type(p) == "table" and wholeNumber(p.copper)
        and p.copper >= 1 and p.copper <= ns.MAX_PRICE then
        if p.kind ~= "herb" and p.kind ~= "ore" then p.kind = "herb" end
        if type(p.name) ~= "string" or p.name == "" then p.name = "item:" .. itemID end
        if type(p.link) ~= "string" or p.link == "" then p.link = nil end
        prices[itemID] = p
      end
    end
  end
  db.prices = prices
  return db
end

-- "12g 50s", "12g50s", "3s 20c", "75c" (case does not matter) as whole copper; nil for anything else.
-- Each coin at most once, silver and copper below 100, at least 1 copper in all.
function ns.ParseMoney(text)
  if type(text) ~= "string" then return nil end
  text = text:lower():gsub("%s+", "")
  if text == "" or text:gsub("%d+[gsc]", "") ~= "" then return nil end
  local seen, copper = {}, 0
  for digits, coin in text:gmatch("(%d+)([gsc])") do
    if seen[coin] or #digits > 6 then return nil end
    seen[coin] = true
    local n = tonumber(digits)
    if coin ~= "g" and n > 99 then return nil end
    copper = copper + n * (coin == "g" and 10000 or coin == "s" and 100 or 1)
  end
  if copper < 1 or copper > ns.MAX_PRICE then return nil end
  return copper
end

local function moneyWord(word)
  word = word:lower()
  return word:gsub("%d+[gsc]", "") == ""
end

-- "/gt price <item> <money>" without "price": the item part as typed and the price in copper
-- (0 for off), or the item part and nil when the price is not readable, or nil without an item.
function ns.ParsePrice(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  local item, last = text:match("^(.-)%s+(%S+)$")
  if not item or item == "" then return nil end
  local low = last:lower()
  if low == "off" or low == "0" then return item, 0 end
  if not moneyWord(last) then return item, nil end
  local words = { last }
  while true do
    local head, word = item:match("^(.-)%s+(%S+)$")
    if not head or head == "" or not moneyWord(word) then break end
    table.insert(words, 1, word)
    item = head
  end
  return item, ns.ParseMoney(table.concat(words, " "))
end

function ns.SetPrice(prices, itemID, kind, name, link, copper)
  local p = prices[itemID]
  local how = p and "changed" or "new"
  p = p or {}
  p.copper, p.kind = copper, kind
  p.name = name or p.name or ("item:" .. itemID)
  p.link = link or p.link
  prices[itemID] = p
  return p, how
end

function ns.RemovePrice(prices, itemID)
  local p = prices[itemID]
  prices[itemID] = nil
  return p
end

-- The own prices, sorted by name, as { itemID, copper, name, link }.
function ns.PriceList(prices)
  local list = {}
  for itemID, p in pairs(prices or {}) do
    list[#list + 1] = { itemID = itemID, copper = p.copper, name = p.name, link = p.link }
  end
  table.sort(list, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.itemID < b.itemID
  end)
  return list
end

-- The price of one item in copper and where it comes from ("own" or "vendor"), or nil when there is
-- none. vendorOf(itemID) returns the vendor price or nil.
function ns.UnitPrice(itemID, prices, vendorOf)
  local p = prices and prices[itemID]
  if p and wholeNumber(p.copper) and p.copper > 0 then return p.copper, "own" end
  local v = vendorOf and ns.Plain(vendorOf(itemID))
  if wholeNumber(v) and v > 0 then return v, "vendor" end
  return nil
end

-- The session's value: { total, vendor, own, unpriced } in copper; unpriced counts the items that have
-- no price at all (not sold to merchants, or not known to the client yet).
function ns.SessionValue(session, prices, vendorOf)
  local v = { total = 0, vendor = 0, own = 0, unpriced = 0 }
  for itemID, item in pairs(session.items) do
    local copper, source = ns.UnitPrice(itemID, prices, vendorOf)
    if copper then
      local worth = copper * item.count
      v[source] = v[source] + worth
      v.total = v.total + worth
    else
      v.unpriced = v.unpriced + 1
    end
  end
  return v
end

-- "12g 50s 3c" without coin icons; 0 is "0c".
function ns.PlainMoney(copper)
  local g = math.floor(copper / 10000)
  local s = math.floor(copper / 100) % 100
  local c = copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = string.format(L["%dg"], g) end
  if s > 0 then parts[#parts + 1] = string.format(L["%ds"], s) end
  if c > 0 or #parts == 0 then parts[#parts + 1] = string.format(L["%dc"], c) end
  return table.concat(parts, " ")
end

-- Money as the game shows it (coin icons) when it can, else the plain text.
function ns.Money(copper)
  if copper > 0 and GetCoinTextureString then
    local ok, text = pcall(GetCoinTextureString, copper)
    if ok and type(text) == "string" and text ~= "" and not ns.IsSecret(text) then return text end
  end
  return ns.PlainMoney(copper)
end

-- Where a value comes from, for the end of a line: "vendor prices", "your prices" or both amounts.
function ns.ValueSource(v)
  if v.own > 0 and v.vendor > 0 then
    return string.format(L["vendor prices %s, your prices %s"], ns.Money(v.vendor), ns.Money(v.own))
  end
  if v.own > 0 then return L["your prices"] end
  return L["vendor prices"]
end

-- "Value: 3g 40s (2g per hour), vendor prices" for chat and the tooltip; nil while no herb or ore of
-- the session has a price.
function ns.ValueLine(v, seconds)
  if v.total <= 0 then return nil end
  local rate = ns.PerHour(v.total, seconds)
  local line
  if rate then
    line = string.format(L["Value: %s (%s per hour)"], ns.Money(v.total), ns.Money(rate))
  else
    line = string.format(L["Value: %s (per hour after 5 minutes)"], ns.Money(v.total))
  end
  line = line .. ", " .. ns.ValueSource(v)
  if v.unpriced > 0 then line = line .. ", " .. string.format(L["%d without a price"], v.unpriced) end
  return line
end
