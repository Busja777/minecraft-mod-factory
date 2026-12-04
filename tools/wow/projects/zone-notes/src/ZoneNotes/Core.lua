local _, ns = ...
local L = ns.L

-- Pure bookkeeping: no frames, no events. Everything here runs outside the game in the tests.
--
-- Saved notes: zones[key] = { name = "Elwynn Forest", notes = { { text = "...", t = time, cat = "danger" } } }
-- cat (since 1.2) is one of ns.CATEGORIES or missing (no category); notes from 1.0 and 1.1 have none.
-- The key is the zone's uiMapID (a number). When the game gives no map, the zone name (a string)
-- is the key; such an entry moves to the map ID as soon as the same zone is seen with one.

ns.MAX_LEN = 200    -- characters (bytes) per note
ns.MAX_NOTES = 10   -- notes per zone
ns.MAX_UP = 5       -- steps from a small map (a cave, a building) up to its zone

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A text read from the game; nil when it is secret, missing or empty.
function ns.CleanText(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "string" then return nil end
  local s = value:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

-- A map ID read from the game; nil when it is secret, missing or not a positive whole number.
function ns.CleanMapID(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "number" then return nil end
  if value ~= value or value < 1 or value ~= math.floor(value) then return nil end
  return value
end

local function microType()
  local t = Enum and Enum.UIMapType and Enum.UIMapType.Micro
  if type(t) == "number" then return t end
  return 5
end

-- The zone the player is in: (key, name).
-- mapID is the best map for the player, getInfo(id) returns { name, mapType, parentMapID } or nil,
-- fallbackName is the zone text of the game. Small maps inside a zone (mapType Micro) count as
-- their zone. Returns nil when neither a map nor a name is known.
function ns.ZoneOf(mapID, getInfo, fallbackName)
  local id = ns.CleanMapID(mapID)
  local name
  if id and getInfo then
    local info = getInfo(id)
    for _ = 1, ns.MAX_UP do
      if type(info) ~= "table" or ns.IsSecret(info.mapType) or info.mapType ~= microType() then break end
      local parent = ns.CleanMapID(info.parentMapID)
      if not parent then break end
      local up = getInfo(parent)
      if type(up) ~= "table" then break end
      id, info = parent, up
    end
    if type(info) == "table" then name = ns.CleanText(info.name) end
  end
  name = name or ns.CleanText(fallbackName)
  if id then return id, name end
  if name then return name, name end
  return nil
end

-- A note as typed: trimmed, inner whitespace folded, no "|" (the game's escape character), cut to
-- MAX_LEN without splitting a letter. Returns (text, cut) or nil when nothing is left.
function ns.CleanNote(text)
  if type(text) ~= "string" then return nil end
  local s = text:gsub("|", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if s == "" then return nil end
  if #s <= ns.MAX_LEN then return s, false end
  local stop = ns.MAX_LEN
  -- step back over UTF-8 continuation bytes so a letter is not cut in half
  while stop > 0 and s:byte(stop + 1) and s:byte(stop + 1) >= 128 and s:byte(stop + 1) < 192 do stop = stop - 1 end
  s = s:sub(1, stop):gsub(" $", "")
  return s, true
end

-- The saved entry of a zone. A name-keyed entry of the same zone moves to its map ID.
-- With create, a missing entry is made. The stored name follows the newest name the game gave.
function ns.Entry(zones, key, name, create)
  if key == nil then return nil end
  local entry = zones[key]
  if not entry and type(key) == "number" and name and type(zones[name]) == "table" then
    entry = zones[name]
    zones[name] = nil
    zones[key] = entry
  end
  if not entry and create then
    entry = { notes = {} }
    zones[key] = entry
  end
  if entry then
    entry.notes = entry.notes or {}
    if name then entry.name = name end
  end
  return entry
end

function ns.ZoneName(entry, key)
  if entry and entry.name then return entry.name end
  if type(key) == "string" then return key end
  return L["Unknown zone"]
end

-- Adds a note. Returns (index, cut) or (nil, reason) with reason "empty", "full" or "nozone".
function ns.AddNote(zones, key, name, text, when)
  if key == nil then return nil, "nozone" end
  local clean, cut = ns.CleanNote(text)
  if not clean then return nil, "empty" end
  local entry = ns.Entry(zones, key, name, false)
  if entry and #entry.notes >= ns.MAX_NOTES then return nil, "full" end
  entry = entry or ns.Entry(zones, key, name, true)
  local t = nil
  if type(when) == "number" and not ns.IsSecret(when) then t = when end
  entry.notes[#entry.notes + 1] = { text = clean, t = t }
  return #entry.notes, cut
end

-- Removes note n of a zone; a zone without notes is dropped. Returns the removed text or nil.
function ns.RemoveNote(zones, key, name, n)
  local entry = ns.Entry(zones, key, name, false)
  n = tonumber(n)
  if not entry or not n or n ~= math.floor(n) or n < 1 or n > #entry.notes then return nil end
  local removed = table.remove(entry.notes, n)
  if #entry.notes == 0 then zones[key] = nil end
  return removed.text
end

-- The notes of a zone (an empty list when it has none).
function ns.NotesOf(zones, key, name)
  local entry = ns.Entry(zones, key, name, false)
  return entry and entry.notes or {}
end

-- Every zone with notes: { { key, name, count } }, by name.
function ns.ZoneList(zones)
  local rows = {}
  for key, entry in pairs(zones) do
    if type(entry) == "table" and type(entry.notes) == "table" and #entry.notes > 0 then
      rows[#rows + 1] = { key = key, name = ns.ZoneName(entry, key), count = #entry.notes }
    end
  end
  table.sort(rows, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return tostring(a.key) < tostring(b.key)
  end)
  return rows
end

-- 1.2: categories. The words are typed in slash commands and stay English; the labels are shown.
ns.CATEGORIES = { "quest", "gather", "danger", "vendor", "travel", "treasure" }
ns.CATEGORY_LABEL = {
  quest = "Quest", gather = "Gathering", danger = "Danger",
  vendor = "Vendor", travel = "Travel", treasure = "Treasure",
}
ns.DB_VERSION = 2

-- The category a player typed: its word, false for "none" (no category), nil when unknown.
function ns.ParseCategory(word)
  if type(word) ~= "string" then return nil end
  word = word:lower():gsub("^%s+", ""):gsub("%s+$", "")
  if word == "none" then return false end
  if ns.CATEGORY_LABEL[word] then return word end
  return nil
end

-- The label shown for a category word, in the client's language; nil for no or an unknown category.
function ns.CategoryLabel(cat)
  local label = type(cat) == "string" and ns.CATEGORY_LABEL[cat]
  if not label then return nil end
  return L[label]
end

-- "quest (Quest), gather (Gathering), ..." for the help and the messages.
function ns.CategoryWords()
  local out = {}
  for i, cat in ipairs(ns.CATEGORIES) do out[i] = string.format(L["%s (%s)"], cat, ns.CategoryLabel(cat)) end
  return table.concat(out, ", ")
end

-- Sets or clears (cat false) the category of note n. Returns true or (nil, reason) with reason
-- "nonotes" (the zone has no notes) or "number" (no note with that number).
function ns.SetCategory(zones, key, name, n, cat)
  local entry = ns.Entry(zones, key, name, false)
  if not entry or #entry.notes == 0 then return nil, "nonotes" end
  n = tonumber(n)
  if not n or n ~= math.floor(n) or n < 1 or n > #entry.notes then return nil, "number" end
  entry.notes[n].cat = cat or nil
  return true
end

-- One note as a line: "1. Herbs behind the inn" or "2. [Danger] Kobolds in the mine".
function ns.NoteLine(i, note)
  local label = ns.CategoryLabel(note.cat)
  if label then return string.format(L["%d. [%s] %s"], i, label, note.text) end
  return string.format(L["%d. %s"], i, note.text)
end

-- The lines of every note; with cat only the notes of that category, under their own numbers
-- (so /zn remove and /zn cat still find them).
function ns.NumberedLines(notes, cat)
  local out = {}
  for i, note in ipairs(notes) do
    if not cat or note.cat == cat then out[#out + 1] = ns.NoteLine(i, note) end
  end
  return out
end

-- Every note of one category in every zone: { { name, line } }, by zone name, then number.
function ns.CategoryNotes(zones, cat)
  local out = {}
  for _, row in ipairs(ns.ZoneList(zones)) do
    for _, line in ipairs(ns.NumberedLines(zones[row.key].notes, cat)) do
      out[#out + 1] = { name = row.name, line = line }
    end
  end
  return out
end

-- Brings saved data of any older version up to date without losing a note: 1.0 and 1.1 notes keep
-- their text and time and get no category; a category this version does not know is dropped.
function ns.Migrate(db)
  if type(db.zones) ~= "table" then db.zones = {} end
  for _, entry in pairs(db.zones) do
    if type(entry) == "table" and type(entry.notes) == "table" then
      for _, note in ipairs(entry.notes) do
        if type(note) == "table" and note.cat ~= nil and not ns.CATEGORY_LABEL[note.cat] then note.cat = nil end
      end
    end
  end
  db.version = ns.DB_VERSION
  return db
end

-- True when (key, name) is the place shown last, so a second event for the same arrival is quiet.
function ns.SamePlace(last, key, name)
  if not last then return false end
  if key ~= nil and last.key == key then return true end
  if type(key) == "number" and type(last.key) == "number" then return false end -- two maps, one name
  return name ~= nil and last.name == name
end

-- 1.3: export and import ------------------------------------------------------------------------------
-- An export is one line of plain text, the same in every language, for example
--   ZoneNotes:1;Z,m37,Elwynn Forest;N,danger,1732100000,Kobolds in the mine;E,1
-- "ZoneNotes:<format>" comes first, then records split by ";" with their fields split by ",":
--   Z,m<mapID>,<name>       a zone saved under its map ID (the name may be empty)
--   Z,n,<name>              a zone saved under its name (the game gave no map)
--   N,<cat>,<time>,<text>   a note of the zone before it; "-" for no category or no time
--   E,<count>               the end and the number of notes, so a cut-off copy is noticed
-- Inside a field \b stands for \, \s for ;, \c for , and \p for |; nothing else may follow a \.
-- The text is only ever read as data: nothing in it is run, and one broken part refuses all of it.
ns.EXPORT_PREFIX = "ZoneNotes:"
ns.EXPORT_FORMAT = 1
ns.MAX_NAME = 100 -- characters (bytes) of a zone name in an import

local ESCAPE = { ["\\"] = "\\b", [";"] = "\\s", [","] = "\\c", ["|"] = "\\p" }
local UNESCAPE = { b = "\\", s = ";", c = ",", p = "|" }

function ns.EscapeField(s)
  return (s:gsub("[\\;,|]", ESCAPE))
end

-- The plain text of a field, or nil when a \ is followed by anything but b, s, c or p.
function ns.UnescapeField(s)
  local bad = false
  local out = s:gsub("\\(.?)", function(c)
    local plain = UNESCAPE[c]
    if not plain then bad = true return "" end
    return plain
  end)
  if bad then return nil end
  return out
end

local function cleanTime(t)
  if type(t) ~= "number" or ns.IsSecret(t) or t ~= t or t < 0 or t >= 1e10 or t ~= math.floor(t) then return nil end
  return t
end

-- The export text of every zone with notes, or with onlyKey of that one zone: (text, notes, zones),
-- or nil when there is nothing to export. Zones come by name, notes in their own order.
function ns.EncodeExport(zones, onlyKey)
  local parts = { ns.EXPORT_PREFIX .. ns.EXPORT_FORMAT }
  local count, zoneCount = 0, 0
  for _, row in ipairs(ns.ZoneList(zones)) do
    local key, entry = row.key, zones[row.key]
    local head
    if type(key) == "number" and ns.CleanMapID(key) then
      head = "Z,m" .. string.format("%d", key) .. "," .. ns.EscapeField(ns.CleanText(entry.name) or "")
    elseif type(key) == "string" and ns.CleanText(key) then
      head = "Z,n," .. ns.EscapeField(ns.CleanText(key))
    end
    if head and (onlyKey == nil or key == onlyKey) then
      local lines = {}
      for _, note in ipairs(entry.notes) do
        local text = type(note) == "table" and ns.CleanNote(note.text)
        if text and #lines < ns.MAX_NOTES then
          local cat = type(note.cat) == "string" and ns.CATEGORY_LABEL[note.cat] and note.cat or "-"
          local t = cleanTime(note.t)
          lines[#lines + 1] = "N," .. cat .. "," .. (t and string.format("%d", t) or "-") .. "," .. ns.EscapeField(text)
        end
      end
      if #lines > 0 then
        parts[#parts + 1] = head
        for _, line in ipairs(lines) do parts[#parts + 1] = line end
        count, zoneCount = count + #lines, zoneCount + 1
      end
    end
  end
  if count == 0 then return nil, 0, 0 end
  parts[#parts + 1] = "E," .. count
  return table.concat(parts, ";"), count, zoneCount
end

local function split(s, sep)
  local out = {}
  for part in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = part end
  return out
end

-- One Z record: { key, name, notes = {} } or nil.
local function readZone(f)
  if #f ~= 3 then return nil end
  local name = ns.UnescapeField(f[3])
  if not name then return nil end
  name = ns.CleanText((name:gsub("|", "")))
  if name and (#name > ns.MAX_NAME or name:find("%c")) then return nil end
  local key
  if f[2] == "n" then
    key = name
  else
    local digits = f[2]:match("^m(%d+)$")
    if digits and #digits <= 9 then key = ns.CleanMapID(tonumber(digits)) end
  end
  if key == nil then return nil end
  return { key = key, name = name, notes = {} }
end

-- One N record: { text, cat, t } or nil. An unknown category word (of a newer version) is dropped.
local function readNote(f)
  if #f ~= 4 then return nil end
  local cat, t
  if f[2] ~= "-" then
    if not f[2]:match("^%l+$") then return nil end
    cat = ns.CATEGORY_LABEL[f[2]] and f[2] or nil
  end
  if f[3] ~= "-" then
    if not f[3]:match("^%d+$") or #f[3] > 10 then return nil end
    t = tonumber(f[3])
  end
  local plain = ns.UnescapeField(f[4])
  if not plain then return nil end
  local text, cut = ns.CleanNote(plain)
  if not text or cut then return nil end
  return { text = text, cat = cat, t = t }
end

-- The zones and notes of an export text: { { key, name, notes = { { text, cat, t } } } }, or nil and
-- the reason: "empty" (no text), "foreign" (not an export of Zone Notes), "newer" (a newer format)
-- or "broken" (damaged, cut off or changed by hand).
function ns.DecodeExport(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return nil, "empty" end
  text = text:gsub("[\r\n]+", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return nil, "empty" end
  if text:sub(1, #ns.EXPORT_PREFIX) ~= ns.EXPORT_PREFIX then return nil, "foreign" end
  local version = tonumber(text:match("^ZoneNotes:(%d+);") or "")
  if not version or version < 1 then return nil, "broken" end
  if version > ns.EXPORT_FORMAT then return nil, "newer" end
  if text:find("|", 1, true) then return nil, "broken" end -- the format never has a bare |
  local records = split(text, ";")
  local out, zone, count, ended = {}, nil, 0, false
  for i = 2, #records do
    if ended then return nil, "broken" end
    local f = split(records[i], ",")
    if f[1] == "Z" then
      zone = readZone(f)
      if not zone then return nil, "broken" end
      out[#out + 1] = zone
    elseif f[1] == "N" then
      if not zone or #zone.notes >= ns.MAX_NOTES then return nil, "broken" end
      local note = readNote(f)
      if not note then return nil, "broken" end
      zone.notes[#zone.notes + 1] = note
      count = count + 1
    elseif f[1] == "E" and #f == 2 and f[2]:match("^%d+$") and tonumber(f[2]) == count then
      ended = true
    else
      return nil, "broken"
    end
  end
  if not ended then return nil, "broken" end
  return out
end

-- Where an imported zone goes. A map ID finds the saved zone of that map, or takes over a zone saved
-- under the same name (like ns.Entry). A zone without a map ID joins the one saved zone of that name.
local function importKey(zones, z)
  if type(z.key) == "number" then
    if type(zones[z.key]) ~= "table" and z.name and type(zones[z.name]) == "table" then
      zones[z.key] = zones[z.name]
      zones[z.name] = nil
    end
    return z.key
  end
  if type(zones[z.key]) == "table" then return z.key end
  local found
  for key, entry in pairs(zones) do
    if type(key) == "number" and type(entry) == "table" and entry.name == z.key then
      if found then return z.key end -- two maps of that name: keep it apart
      found = key
    end
  end
  return found or z.key
end

local function hasNote(entry, text)
  for _, note in ipairs(entry.notes) do
    if type(note) == "table" and note.text == text then return true end
  end
  return false
end

-- Adds decoded zones to the saved ones. Saved notes are never changed or removed; a note whose text the
-- zone already has is skipped, and so is every note beyond MAX_NOTES per zone.
-- Returns { added, zones (that got new notes), same (already there), full (no room) }.
function ns.MergeImport(zones, decoded)
  local report = { added = 0, zones = 0, same = 0, full = 0 }
  local touched = {}
  for _, z in ipairs(decoded) do
    local key = importKey(zones, z)
    local entry = zones[key]
    if type(entry) ~= "table" then entry = nil end
    if entry and type(entry.notes) ~= "table" then entry.notes = {} end
    for _, note in ipairs(z.notes) do
      if entry and hasNote(entry, note.text) then
        report.same = report.same + 1
      elseif entry and #entry.notes >= ns.MAX_NOTES then
        report.full = report.full + 1
      else
        if not entry then
          entry = { name = z.name, notes = {} }
          zones[key] = entry
        end
        if not entry.name then entry.name = z.name end
        entry.notes[#entry.notes + 1] = { text = note.text, t = note.t, cat = note.cat }
        report.added = report.added + 1
        if not touched[key] then
          touched[key] = true
          report.zones = report.zones + 1
        end
      end
    end
  end
  return report
end

-- Decodes and merges in one step: the report, or nil and the reason of ns.DecodeExport.
function ns.ImportText(zones, text)
  local decoded, why = ns.DecodeExport(text)
  if not decoded then return nil, why end
  return ns.MergeImport(zones, decoded)
end
