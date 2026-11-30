local _, ns = ...

-- Pure bookkeeping: no frames, no events. Everything here runs outside the game in the tests.
-- A catch is one fishing loot window. Its items are the summed stack sizes of its item slots.
-- Zone totals look like { catches = n, items = n }, so later versions can add fields beside them.

ns.UNKNOWN_ZONE = "Unknown"
ns.RATE_MIN_CATCHES = 2    -- a rate from a single catch says nothing
ns.RATE_MIN_SECONDS = 300  -- nor does one from the first few minutes: two quick catches are not 400 an hour
ns.TOP_ZONES = 3           -- zones the session summary names
ns.NO_RATE = "–"
ns.TOP_FISH = 3            -- 1.2: kinds of catch the session summary names

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A number read from the game that may be used for arithmetic: not secret, a real number.
function ns.Number(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "number" or value ~= value then return nil end
  return value
end

function ns.ZoneName(text)
  if text == nil or ns.IsSecret(text) or type(text) ~= "string" or text == "" then return ns.UNKNOWN_ZONE end
  return text
end

-- 1.1: a word the game itself has (a GlobalStrings constant such as UNKNOWN), in the client's language;
-- the English word when the client lacks it.
function ns.GameText(global, english)
  local text = _G[global]
  if type(text) ~= "string" or text == "" then return english end
  return text
end

-- 1.1: a zone as it is shown. The saved key of a catch without a zone stays "Unknown"; on screen it
-- reads like the game's own word for it.
function ns.ZoneLabel(zone)
  if zone == ns.UNKNOWN_ZONE then return ns.GameText("UNKNOWN", ns.UNKNOWN_ZONE) end
  return zone
end

function ns.NewSession(now)
  return { start = now, first = nil, last = nil, catches = 0, items = 0, zones = {}, fish = {} }
end

-- slots: { { item = true|false, quantity = n }, ... } as read from the loot window.
-- Money and currency slots, empty slots and unreadable quantities add nothing.
function ns.CountItems(slots)
  local total = 0
  for _, slot in ipairs(slots) do
    local q = slot.item and ns.Number(slot.quantity)
    if q and q > 0 then total = total + math.floor(q) end
  end
  return total
end

local function addTo(zones, zone, items)
  local z = zones[zone]
  if not z then
    z = { catches = 0, items = 0 }
    zones[zone] = z
  end
  z.catches = (z.catches or 0) + 1
  z.items = (z.items or 0) + items
end

-- Books one catch into the session and into the all-time zone totals.
function ns.AddCatch(session, allTime, zone, items, now)
  session.catches = session.catches + 1
  session.items = session.items + items
  session.first = session.first or now
  session.last = now
  addTo(session.zones, zone, items)
  if allTime then addTo(allTime, zone, items) end
end

-- Catches per hour since the first catch of the session, or nil while that would be guesswork.
function ns.PerHour(session, now)
  if not session.first or session.catches < ns.RATE_MIN_CATCHES then return nil end
  local seconds = now - session.first
  if seconds < ns.RATE_MIN_SECONDS then return nil end
  return math.floor(session.catches * 3600 / seconds + 0.5)
end

function ns.RateText(rate)
  if not rate then return ns.NO_RATE end
  return tostring(rate)
end

-- Zones with the most catches first, ties by name. n limits the list.
function ns.SortedZones(zones, n)
  local list = {}
  for name, z in pairs(zones) do
    list[#list + 1] = { zone = name, catches = z.catches or 0, items = z.items or 0 }
  end
  table.sort(list, function(a, b)
    if a.catches ~= b.catches then return a.catches > b.catches end
    return a.zone < b.zone
  end)
  if n then
    for i = #list, n + 1, -1 do list[i] = nil end
  end
  return list
end

function ns.Totals(zones)
  local catches, items = 0, 0
  for _, z in pairs(zones) do
    catches = catches + (z.catches or 0)
    items = items + (z.items or 0)
  end
  return catches, items
end

-- 1.2: catches per kind ----------------------------------------------------------------------------------
-- What came out of the water, per kind: fish, and everything else a fishing loot window holds.
-- Saved as fish[key] = { count = n, name = "last name the game gave" }. The key is "item:<itemID>" from the
-- item link, so a kind stays one entry when the client language changes; without a readable link the
-- item name is the key. A slot with neither still counts as an item of the catch, just under no kind.

local function text(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "string" or value == "" then return nil end
  return value
end
ns.Text = text

function ns.FishKey(link, name)
  local l = text(link)
  local id = l and l:match("item:(%d+)")
  if id then return "item:" .. id end
  return text(name)
end

-- The item ID of a key, or nil for a key that is a name.
function ns.FishID(key)
  local id = type(key) == "string" and key:match("^item:(%d+)$")
  return id and tonumber(id) or nil
end

-- Books the item slots of one loot window into a kind table (session or all time).
function ns.AddFish(store, slots)
  for _, slot in ipairs(slots) do
    local q = slot.item and ns.Number(slot.quantity)
    local key = q and q > 0 and ns.FishKey(slot.link, slot.name)
    if key then
      local e = store[key]
      if type(e) ~= "table" then
        e = { count = 0 }
        store[key] = e
      end
      e.count = (ns.Number(e.count) or 0) + math.floor(q)
      e.name = text(slot.name) or e.name
    end
  end
end

-- Saved kinds as they may come back: drops what is not an entry, repairs a broken count. Keeps the rest.
function ns.CleanFish(store)
  if type(store) ~= "table" then return {} end
  for key, e in pairs(store) do
    if type(key) ~= "string" or type(e) ~= "table" then
      store[key] = nil
    else
      local c = ns.Number(e.count)
      e.count = c and c > 0 and math.floor(c) or 0
      if e.name ~= nil and not text(e.name) then e.name = nil end
    end
  end
  return store
end

-- Kinds with the most caught first, ties by name. n limits the list.
function ns.SortedFish(store, n)
  local list = {}
  for key, e in pairs(store) do
    if type(e) == "table" then
      list[#list + 1] = { key = key, name = text(e.name), count = ns.Number(e.count) or 0 }
    end
  end
  table.sort(list, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    local an, bn = a.name or a.key, b.name or b.key
    if an ~= bn then return an < bn end
    return a.key < b.key
  end)
  if n then
    for i = #list, n + 1, -1 do list[i] = nil end
  end
  return list
end

-- A kind as it is shown: the game's current name for the item (client language), else the saved name,
-- else the game's word for "Unknown".
function ns.FishLabel(entry, gameName)
  return text(gameName) or entry.name or ns.GameText("UNKNOWN", ns.UNKNOWN_ZONE)
end
