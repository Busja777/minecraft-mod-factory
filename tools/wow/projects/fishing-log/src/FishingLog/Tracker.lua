local _, ns = ...

-- Watches loot windows. A loot window the game marks as fishing loot is one catch.
-- LOOT_READY and LOOT_OPENED can both fire for one window (and LOOT_READY sometimes twice), so each
-- window counts once until LOOT_CLOSED. With autoloot the slots empty quickly: the first event counts.

ns.session = ns.NewSession(0)

local counted = false

local ITEM_SLOT = (Enum and Enum.LootSlotType and Enum.LootSlotType.Item) or LOOT_SLOT_ITEM or 1

local function isItemSlot(i, currencyID)
  if GetLootSlotType then
    local kind = GetLootSlotType(i)
    if kind == nil or ns.IsSecret(kind) then return false end
    return kind == ITEM_SLOT
  end
  return currencyID == nil -- money slots report a quantity of 0 and add nothing anyway
end

-- The loot window as plain data for ns.CountItems.
function ns.ReadSlots()
  local slots = {}
  local n = GetNumLootItems and ns.Number(GetNumLootItems()) or 0
  for i = 1, n do
    local _, name, quantity, currencyID = GetLootSlotInfo(i)
    local link = GetLootSlotLink and GetLootSlotLink(i) -- 1.2: the kind of the catch
    slots[#slots + 1] = { item = isItemSlot(i, currencyID), quantity = quantity, name = name, link = link }
  end
  return slots
end

local function isFishing()
  if not IsFishingLoot then return false end
  local fishing = IsFishingLoot()
  if ns.IsSecret(fishing) then return false end
  return fishing and true or false
end

local function onLoot()
  if counted or not ns.db then return end
  counted = true
  if not isFishing() then return end
  local zone = ns.ZoneName(GetRealZoneText and GetRealZoneText())
  local slots = ns.ReadSlots()
  ns.AddCatch(ns.session, ns.db.zones, zone, ns.CountItems(slots), GetTime())
  ns.AddFish(ns.session.fish, slots)
  ns.AddFish(ns.db.fish, slots)
  -- 1.3: records, announced in the player's own chat window
  local news = ns.CheckRecords(ns.db.records, ns.session, zone, GetTime())
  if ns.Announce then
    for _, record in ipairs(news) do ns.Announce(record) end
  end
end

function ns.NewSessionNow()
  ns.session = ns.NewSession(GetTime())
end

local function onLogin()
  FishingLogDB = FishingLogDB or {}
  local db = FishingLogDB
  db.version = 3 -- 1.2 adds fish, 1.3 records; zones from 1.0/1.1 and fish from 1.2 stay as they are
  db.zones = db.zones or {}
  db.fish = ns.CleanFish(db.fish)
  db.records = ns.CleanRecords(db.records)
  ns.db = db
  ns.NewSessionNow()
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame

frame:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    onLogin()
  elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
    onLoot()
  elseif event == "LOOT_CLOSED" then
    counted = false
  end
end)

local function listen(event)
  pcall(frame.RegisterEvent, frame, event)
end

listen("PLAYER_LOGIN")
listen("LOOT_READY")
listen("LOOT_OPENED")
listen("LOOT_CLOSED")
