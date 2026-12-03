local _, ns = ...
local L = ns.L

-- Pure bookkeeping: no frames, no events. Everything here runs outside the game in the tests.

ns.MAX_ENTRIES = 500 -- deaths kept per character, the oldest go first
ns.REPEAT = 5        -- seconds in which a second death event counts as the same death
ns.BRACKET = 10      -- levels per bracket: 1-10, 11-20, ...
ns.TOP_ZONES = 5     -- zones in the chat summary
ns.LAST = 10         -- deaths listed by /dd last

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- 1.1: a word the game itself has (a GlobalStrings constant such as LEVEL), in the client's language;
-- the English word when the client lacks it.
function ns.GameText(global, english)
  local text = _G[global]
  if type(text) ~= "string" or text == "" then return english end
  return text
end

-- A text read from the game; nil when it is secret, missing or empty.
function ns.CleanText(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "string" then return nil end
  local s = value:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

-- A level read from the game; nil when it is secret, missing or not a positive whole number.
function ns.CleanLevel(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "number" then return nil end
  if value ~= value or value < 1 or value > 1000 then return nil end
  return math.floor(value)
end

-- "Name-Realm", or nil while the game does not know one of the two.
function ns.MakeCharKey(name, realm)
  name, realm = ns.CleanText(name), ns.CleanText(realm)
  if not name or not realm then return nil end
  return name .. "-" .. realm
end

-- One death. The sub-zone is left out when it is the zone itself.
function ns.NewEntry(zone, subZone, level, when)
  zone, subZone = ns.CleanText(zone), ns.CleanText(subZone)
  if subZone and subZone == zone then subZone = nil end
  local t = nil
  if type(when) == "number" and not ns.IsSecret(when) then t = when end
  return { t = t, zone = zone, sub = subZone, level = ns.CleanLevel(level) }
end

-- guard = { at = seconds of the last counted death, waiting = true until the player is alive again }
-- Returns true when a death event at `now` is a new death.
function ns.IsNewDeath(guard, now)
  if guard.waiting and guard.at and now >= guard.at and now - guard.at < ns.REPEAT then return false end
  return true
end

function ns.Push(list, entry, cap)
  list[#list + 1] = entry
  local over = #list - (cap or ns.MAX_ENTRIES)
  if over > 0 then
    for _ = 1, over do table.remove(list, 1) end
  end
end

function ns.ZoneName(entry)
  return entry.zone or L["Unknown zone"]
end

-- Deaths per zone, most deaths first, then by name.
function ns.ByZone(list)
  local counts, rows = {}, {}
  for _, e in ipairs(list) do
    local name = ns.ZoneName(e)
    if not counts[name] then
      counts[name] = { name = name, count = 0 }
      rows[#rows + 1] = counts[name]
    end
    counts[name].count = counts[name].count + 1
  end
  table.sort(rows, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.name < b.name
  end)
  return rows
end

-- The bracket of a level: 1-10 -> 1, 11-20 -> 11, ...
function ns.BracketStart(level, size)
  size = size or ns.BRACKET
  return math.floor((level - 1) / size) * size + 1
end

-- Deaths per level bracket, lowest bracket first; deaths without a level are counted apart.
function ns.ByBracket(list, size)
  size = size or ns.BRACKET
  local counts, rows, unknown = {}, {}, 0
  for _, e in ipairs(list) do
    if e.level then
      local from = ns.BracketStart(e.level, size)
      if not counts[from] then
        counts[from] = { from = from, to = from + size - 1, count = 0 }
        rows[#rows + 1] = counts[from]
      end
      counts[from].count = counts[from].count + 1
    else
      unknown = unknown + 1
    end
  end
  table.sort(rows, function(a, b) return a.from < b.from end)
  return rows, unknown
end

-- The newest `n` deaths, newest first.
function ns.Last(list, n)
  local out = {}
  for i = #list, math.max(1, #list - (n or ns.LAST) + 1), -1 do out[#out + 1] = list[i] end
  return out
end

function ns.PlaceText(entry)
  if entry.sub then return string.format(L["%s, %s"], ns.ZoneName(entry), entry.sub) end
  return ns.ZoneName(entry)
end

function ns.LevelText(level)
  if not level then return L["unknown level"] end
  return string.format(L["level %d"], level)
end

function ns.WhenText(t)
  if not t then return L["unknown time"] end
  return date(L["%b %d %H:%M"], t)
end

-- "Nov 20 18:00: Elwynn Forest, Goldshire, level 12"
function ns.EntryText(entry)
  return string.format(L["%s: %s, %s"], ns.WhenText(entry.t), ns.PlaceText(entry), ns.LevelText(entry.level))
end

function ns.BracketText(row)
  return string.format(L["Levels %d-%d: %d"], row.from, row.to, row.count)
end

-- The chat summary as a list of lines.
function ns.SummaryLines(list)
  if #list == 0 then return { L["No deaths noted for this character yet."] } end
  local lines = { string.format(L["Deaths noted for this character: %d."], #list) }
  local zones = ns.ByZone(list)
  local top = {}
  for i = 1, math.min(ns.TOP_ZONES, #zones) do
    top[#top + 1] = string.format(L["%s (%d)"], zones[i].name, zones[i].count)
  end
  lines[#lines + 1] = L["Top zones: "] .. table.concat(top, ", ") .. "."
  local brackets, unknown = ns.ByBracket(list)
  local parts = {}
  for _, row in ipairs(brackets) do parts[#parts + 1] = ns.BracketText(row) end
  if unknown > 0 then parts[#parts + 1] = string.format(L["unknown level: %d"], unknown) end
  lines[#lines + 1] = L["By level: "] .. table.concat(parts, ", ") .. "."
  return lines
end

-- The note in chat right after a death.
function ns.DeathNote(entry, count)
  return string.format(L["Death %d noted: %s, %s."], count, ns.PlaceText(entry), ns.LevelText(entry.level))
end

-- 1.2: your own note on a death ----------------------------------------------------------------------

ns.NOTE_MAX = 80     -- characters per note (UTF-8 characters, not bytes)

-- A note typed by the player, made safe to keep and to print: no "|" (the game's colour and link
-- codes start with it), no control characters, single spaces, at most NOTE_MAX characters without
-- cutting a German umlaut in half. nil when nothing is left.
function ns.CleanNote(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "string" then return nil end
  local s = value:gsub("|", ""):gsub("%c", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if s == "" then return nil end
  local chars, cut = 0, #s
  for i = 1, #s do
    local b = s:byte(i)
    if b < 0x80 or b >= 0xC0 then -- the first byte of a character
      chars = chars + 1
      if chars > ns.NOTE_MAX then cut = i - 1 break end
    end
  end
  s = s:sub(1, cut):gsub(" $", "")
  return s
end

-- The note of a death; nil for deaths without one (all deaths noted by 1.0 and 1.1).
function ns.NoteOf(entry)
  if type(entry) ~= "table" or type(entry.note) ~= "string" or entry.note == "" then return nil end
  return entry.note
end

-- Sets (or with nil removes) the note of the newest death. Returns that death, or nil when the
-- list is empty.
function ns.SetNote(list, note)
  local entry = list[#list]
  if not entry then return nil end
  entry.note = ns.CleanNote(note)
  return entry
end

-- The deaths that have a note, newest first, at most `n`.
function ns.WithNotes(list, n)
  local out = {}
  for i = #list, 1, -1 do
    if #out >= (n or ns.LAST) then break end
    if ns.NoteOf(list[i]) then out[#out + 1] = list[i] end
  end
  return out
end

-- How many deaths have a note.
function ns.NoteCount(list)
  local n = 0
  for _, e in ipairs(list) do if ns.NoteOf(e) then n = n + 1 end end
  return n
end

-- A death with its note behind it: 'Nov 20 18:00: Elwynn Forest, level 12 - "pulled two packs"'.
function ns.EntryNoteText(entry)
  local text = ns.EntryText(entry)
  local note = ns.NoteOf(entry)
  if not note then return text end
  return string.format(L["%s - \"%s\""], text, note)
end

-- 1.0 and 1.1 saved deaths without notes; a note that is not a clean text (edited by hand) is dropped.
function ns.MigrateNotes(chars)
  for _, char in pairs(chars) do
    if type(char) == "table" and type(char.deaths) == "table" then
      for _, e in ipairs(char.deaths) do
        if type(e) == "table" and e.note ~= nil then e.note = ns.CleanNote(e.note) end
      end
    end
  end
end

-- 1.3: statistics per character -------------------------------------------------------------------
-- Only what the diary already holds (zone, level, time of each death); nothing new is read or saved.
-- /dd already lists all top zones and level brackets, so /dd stats picks the highlights instead:
-- recent deaths, the most deadly zone and level bracket with their share, and the time span.

ns.RECENT_DAYS = 7   -- "deaths in the last 7 days"
ns.DAY = 86400       -- seconds per day
ns.STATS_CHARS = 20  -- characters listed by /dd stats all, the rest are counted in one line

-- The current time from the game; nil when it is missing or secret.
function ns.CleanTime(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "number" or value ~= value then return nil end
  return value
end

-- Deaths in the last `days` days before `now`. Deaths without a time do not count; nil when `now`
-- is not known.
function ns.RecentCount(list, now, days)
  now = ns.CleanTime(now)
  if not now then return nil end
  local from = now - (days or ns.RECENT_DAYS) * ns.DAY
  local n = 0
  for _, e in ipairs(list) do
    if type(e) == "table" and type(e.t) == "number" and e.t > from then n = n + 1 end
  end
  return n
end

-- The level bracket with the most deaths, the lower one on a tie; nil when no death has a level.
function ns.TopBracket(list)
  local rows = ns.ByBracket(list)
  local best = nil
  for _, row in ipairs(rows) do
    if not best or row.count > best.count then best = row end
  end
  return best
end

-- The oldest and newest time in the list (deaths without a time are skipped).
function ns.TimeSpan(list)
  local first, last = nil, nil
  for _, e in ipairs(list) do
    if type(e) == "table" and type(e.t) == "number" then
      if not first or e.t < first then first = e.t end
      if not last or e.t > last then last = e.t end
    end
  end
  return first, last
end

-- Rounded share in percent.
function ns.Percent(part, total)
  if not total or total <= 0 then return 0 end
  return math.floor(part * 100 / total + 0.5)
end

-- The lines of /dd stats for one character's deaths.
function ns.StatsLines(list, now)
  if #list == 0 then return { L["No deaths noted for this character yet."] } end
  local total = #list
  local lines = {}
  local recent = ns.RecentCount(list, now)
  if recent then
    lines[1] = string.format(L["Deaths of this character: %d, %d of them in the last 7 days."], total, recent)
  else
    lines[1] = string.format(L["Deaths noted for this character: %d."], total)
  end
  local zone = ns.ByZone(list)[1]
  lines[#lines + 1] = string.format(L["Most deadly zone: %s, %d of %d deaths (%d%%)."], zone.name, zone.count, total,
    ns.Percent(zone.count, total))
  local bracket = ns.TopBracket(list)
  if bracket then
    lines[#lines + 1] = string.format(L["Most deadly levels: %d-%d, %d of %d deaths (%d%%)."], bracket.from, bracket.to,
      bracket.count, total, ns.Percent(bracket.count, total))
  end
  local first, last = ns.TimeSpan(list)
  if first then
    lines[#lines + 1] = string.format(L["Noted from %s to %s."], ns.WhenText(first), ns.WhenText(last))
  end
  return lines
end

-- One row per character of the account: key, deaths, recent deaths, most deadly zone. Most deaths
-- first, then by name. Entries that are not a diary (edited by hand) are skipped.
function ns.AccountRows(chars, now)
  local rows = {}
  for key, char in pairs(chars or {}) do
    if type(key) == "string" and type(char) == "table" and type(char.deaths) == "table" then
      local list = char.deaths
      rows[#rows + 1] = { key = key, count = #list, recent = ns.RecentCount(list, now), zone = ns.ByZone(list)[1] }
    end
  end
  table.sort(rows, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.key < b.key
  end)
  return rows
end

function ns.AccountRowText(row)
  if row.count == 0 then return string.format(L["%s: no deaths noted."], row.key) end
  if row.recent then
    return string.format(L["%s: %d deaths, %d in the last 7 days, most deadly zone %s (%d)."], row.key, row.count,
      row.recent, row.zone.name, row.zone.count)
  end
  return string.format(L["%s: %d deaths, most deadly zone %s (%d)."], row.key, row.count, row.zone.name, row.zone.count)
end

-- The lines of /dd stats all.
function ns.AccountLines(chars, now)
  local rows = ns.AccountRows(chars, now)
  local total, recent = 0, 0
  for _, row in ipairs(rows) do
    total = total + row.count
    recent = recent + (row.recent or 0)
  end
  if total == 0 then return { L["No deaths noted on this account yet."] } end
  local lines = {}
  if ns.CleanTime(now) then
    lines[1] = string.format(L["All characters: %d deaths, %d of them in the last 7 days."], total, recent)
  else
    lines[1] = string.format(L["All characters: %d deaths."], total)
  end
  for i = 1, math.min(#rows, ns.STATS_CHARS) do lines[#lines + 1] = ns.AccountRowText(rows[i]) end
  if #rows > ns.STATS_CHARS then
    lines[#lines + 1] = string.format(L["%d more characters."], #rows - ns.STATS_CHARS)
  end
  return lines
end
