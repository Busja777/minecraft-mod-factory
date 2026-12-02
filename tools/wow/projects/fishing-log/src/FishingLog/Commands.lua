local _, ns = ...
local L = ns.L

-- Chat commands. Everything is printed to the chat window; there is no window of its own yet.
-- 1.2: /fl fish lists all-time catches per kind, the session summary names the most caught kinds.
-- 1.3: /fl records lists the records; a new record is announced once per session in the chat window.

local GREY = "|cff9d9d9d"

local function print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Fishing Log"] .. ":|r " .. msg)
end

local function zoneList(list)
  local parts = {}
  for _, z in ipairs(list) do
    parts[#parts + 1] = ns.ZoneLabel(z.zone) .. " " .. z.catches
  end
  return table.concat(parts, ", ")
end

-- 1.2: the game's current name of an item kind, in the client's language, when it has it cached.
local function gameName(key)
  local id = ns.FishID(key)
  if not id or not C_Item or not C_Item.GetItemNameByID then return nil end
  local ok, name = pcall(C_Item.GetItemNameByID, id)
  if ok then return name end
  return nil
end

local function fishList(list)
  local parts = {}
  for _, e in ipairs(list) do
    parts[#parts + 1] = ns.FishLabel(e, gameName(e.key)) .. " " .. e.count
  end
  return table.concat(parts, ", ")
end

function ns.Summary()
  local s = ns.session
  if s.catches == 0 then
    return { L["No catches yet this session."] }
  end
  local lines = {
    string.format(L["This session: %d catches, %d items, %s per hour."], s.catches, s.items, ns.RateText(ns.PerHour(s, GetTime()))),
    string.format(L["Top zones: %s."], zoneList(ns.SortedZones(s.zones, ns.TOP_ZONES))),
  }
  local top = ns.SortedFish(s.fish, ns.TOP_FISH)
  if #top > 0 then
    lines[#lines + 1] = string.format(L["Most caught: %s."], fishList(top))
  end
  if not ns.PerHour(s, GetTime()) then
    lines[#lines + 1] = GREY .. L["The rate shows after two catches and five minutes of fishing."] .. "|r"
  end
  return lines
end

function ns.ZoneLines()
  local list = ns.SortedZones(ns.db.zones)
  if #list == 0 then return { L["No catches recorded yet."] } end
  local catches, items = ns.Totals(ns.db.zones)
  local lines = { string.format(L["All-time catches per zone (%d catches, %d items):"], catches, items) }
  for _, z in ipairs(list) do
    lines[#lines + 1] = string.format(L["  %s: %d catches, %d items"], ns.ZoneLabel(z.zone), z.catches, z.items)
  end
  return lines
end

function ns.FishLines()
  local list = ns.SortedFish(ns.db.fish)
  if #list == 0 then
    return { L["Nothing recorded per kind yet. Fishing Log counts what you fish up per kind since version 1.2."] }
  end
  local lines = { string.format(L["All-time catches per kind, most first (%d kinds):"], #list) }
  for _, e in ipairs(list) do
    lines[#lines + 1] = string.format("  %s: %d", ns.FishLabel(e, gameName(e.key)), e.count)
  end
  return lines
end

-- 1.3: records -----------------------------------------------------------------------------------------

function ns.Announce(record)
  local text
  if record.kind == "rate" then
    if record.zone then
      text = string.format(L["New record in %s: %d catches per hour (was %d)."], ns.ZoneLabel(record.zone), record.value, record.old)
    else
      text = string.format(L["New record: %d catches per hour (was %d)."], record.value, record.old)
    end
  elseif record.zone then
    text = string.format(L["New record in %s: %d catches in one session (was %d)."], ns.ZoneLabel(record.zone), record.value, record.old)
  else
    text = string.format(L["New record: %d catches in one session (was %d)."], record.value, record.old)
  end
  print(text)
end

local function rateOrDash(rate)
  return ns.RateText(rate > 0 and rate or nil)
end

function ns.RecordLines()
  local r = ns.db.records
  if r.catches == 0 then
    return { L["No records yet. Fishing Log keeps your records since version 1.3."] }
  end
  local lines = {
    L["Your records (all characters on this account):"],
    string.format(L["  Catches per hour: %s"], rateOrDash(r.rate)),
    string.format(L["  Catches in one session: %d"], r.catches),
  }
  local zones = ns.SortedRecordZones(r)
  if #zones > 0 then
    lines[#lines + 1] = L["Best per zone:"]
    for _, z in ipairs(zones) do
      lines[#lines + 1] = string.format(L["  %s: %s per hour, %d in one session"], ns.ZoneLabel(z.zone), rateOrDash(z.rate), z.catches)
    end
  end
  if r.rate == 0 then
    lines[#lines + 1] = GREY .. L["Catches per hour count as a record after five catches and 15 minutes in one session."] .. "|r"
  end
  return lines
end

SLASH_FISHINGLOG1 = "/fishinglog"
SLASH_FISHINGLOG2 = "/fl"
SlashCmdList.FISHINGLOG = function(msg)
  if not ns.db then return end
  local cmd = strtrim(msg or ""):lower()
  local lines
  if cmd == "" then
    lines = ns.Summary()
  elseif cmd == "reset" then
    ns.NewSessionNow()
    lines = { L["Session started again."] }
  elseif cmd == "zones" then
    lines = ns.ZoneLines()
  elseif cmd == "fish" then
    lines = ns.FishLines()
  elseif cmd == "records" then
    lines = ns.RecordLines()
  else
    lines = { L["/fl shows this session, /fl zones lists all catches per zone, /fl fish lists them per kind, /fl records shows your records, /fl reset starts a new session."] }
  end
  for _, line in ipairs(lines) do print(line) end
end
