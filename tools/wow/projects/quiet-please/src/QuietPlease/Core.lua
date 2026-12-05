local _, ns = ...

-- Pure list keeping: no frames, no events. Everything here runs outside the game in the tests.
--
-- ids = { [fileID] = true | "label" }: the sound files the player wants muted, shared by all
--       characters of the account. A label is the player's own reminder of what the file is.
-- 1.2: lists = { [name] = { ids = { same as above }, on = true | false } }: the player's own named
--       lists beside the main list (ids), each switched on or off by itself. The field is new and
--       optional: saved data of 1.0 and 1.1 has none and is read unchanged; ids stays the main list.

ns.MAX_ID = 2147483647 -- file IDs are positive 32-bit numbers
ns.MAX_LABEL = 60      -- characters of a label
ns.PER_LINE = 8        -- file IDs per chat line in /quiet list
ns.MAX_LISTS = 20      -- named lists beside the main list
ns.MAX_NAME = 20       -- characters of a list name
-- Words after /quiet list that are commands, so no list can be called that.
ns.RESERVED = { new = true, delete = true }

-- Sound categories the game itself can switch off (settings saved by the game, not by the addon).
-- key is the word after /quiet; name is the option's name in chat.
-- 1.1: the name is the one the game's own sound settings give the option (a GlobalStrings constant,
-- in the player's language), with the English name for a client without it.
ns.TOGGLES = {
  { key = "errors", cvar = "Sound_EnableErrorSpeech", name = { "ENABLE_ERROR_SPEECH", "Error Speech" } },
  { key = "emotes", cvar = "Sound_EnableEmoteSounds", name = { "ENABLE_EMOTE_SOUNDS", "Emote Sounds" } },
  { key = "pets", cvar = "Sound_EnablePetSounds", name = { "ENABLE_PET_SOUNDS", "Enable Pet Sounds" } },
}

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A text the game has in the player's language (a GlobalStrings constant); the English one otherwise.
function ns.GameText(global, english)
  local text = _G[global]
  if type(text) ~= "string" or text == "" or ns.IsSecret(text) then return english end
  return text
end

-- The name of a sound category, as the game's sound settings write it.
function ns.ToggleName(toggle)
  return ns.GameText(toggle.name[1], toggle.name[2])
end

function ns.FindToggle(key)
  for _, t in ipairs(ns.TOGGLES) do
    if t.key == key then return t end
  end
  return nil
end

-- One file ID from typed text: digits only, greater than zero, not larger than MAX_ID.
function ns.ParseID(token)
  if type(token) ~= "string" or not token:match("^%d+$") or #token > 10 then return nil end
  local n = tonumber(token)
  if not n or n < 1 or n > ns.MAX_ID then return nil end
  return n
end

-- "123 456, 789" -> { 123, 456, 789 }, { bad tokens }. Duplicates are listed once, in typed order.
function ns.ParseIDs(text)
  local ids, bad, seen = {}, {}, {}
  for token in tostring(text or ""):gmatch("[^%s,;]+") do
    local id = ns.ParseID(token)
    if not id then
      bad[#bad + 1] = token
    elseif not seen[id] then
      seen[id] = true
      ids[#ids + 1] = id
    end
  end
  return ids, bad
end

-- Adds file IDs to the list. Returns the new ones and the ones already on it.
function ns.AddIDs(list, ids)
  local added, known = {}, {}
  for _, id in ipairs(ids) do
    if list[id] then
      known[#known + 1] = id
    else
      list[id] = true
      added[#added + 1] = id
    end
  end
  return added, known
end

-- Removes file IDs from the list. Returns the removed ones and the ones that were not on it.
function ns.RemoveIDs(list, ids)
  local removed, missing = {}, {}
  for _, id in ipairs(ids) do
    if list[id] then
      list[id] = nil
      removed[#removed + 1] = id
    else
      missing[#missing + 1] = id
    end
  end
  return removed, missing
end

-- A label as it is stored: trimmed, no colour or link codes, at most MAX_LABEL characters; nil when empty.
function ns.CleanLabel(text)
  if type(text) ~= "string" then return nil end
  local s = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if s == "" then return nil end
  if #s > ns.MAX_LABEL then s = s:sub(1, ns.MAX_LABEL):gsub(" $", "") end
  return s
end

-- Sets or (without text) clears the label of a file ID on the list. Returns the stored label, or false
-- when the ID is not on the list.
function ns.SetLabel(list, id, text)
  if not list[id] then return false end
  local label = ns.CleanLabel(text)
  list[id] = label or true
  return label
end

function ns.Count(list)
  local n = 0
  for _ in pairs(list) do n = n + 1 end
  return n
end

-- File IDs of the list in ascending order.
function ns.Sorted(list)
  local out = {}
  for id in pairs(list) do
    if type(id) == "number" then out[#out + 1] = id end
  end
  table.sort(out)
  return out
end

-- Chat lines for /quiet list: every labelled ID on its own line ("123 - label"), the others
-- grouped PER_LINE to a line ("1, 2, 3").
function ns.ListLines(list, perLine)
  perLine = perLine or ns.PER_LINE
  local lines, group = {}, {}
  local function flush()
    if #group > 0 then
      lines[#lines + 1] = table.concat(group, ", ")
      group = {}
    end
  end
  for _, id in ipairs(ns.Sorted(list)) do
    local label = list[id]
    if type(label) == "string" then
      flush()
      lines[#lines + 1] = id .. " - " .. label
    else
      group[#group + 1] = tostring(id)
      if #group >= perLine then flush() end
    end
  end
  flush()
  return lines
end

-- Keeps only valid entries of a saved list (a hand-edited or damaged file must not break the login).
function ns.CleanList(list)
  local clean = {}
  if type(list) ~= "table" then return clean end
  for id, value in pairs(list) do
    local n = type(id) == "number" and id or ns.ParseID(id)
    if n and n == math.floor(n) and n >= 1 and n <= ns.MAX_ID then
      clean[n] = type(value) == "string" and ns.CleanLabel(value) or true
    end
  end
  return clean
end

function ns.Join(ids)
  local parts = {}
  for i, id in ipairs(ids) do parts[i] = tostring(id) end
  return table.concat(parts, ", ")
end

-- 1.2: named lists ------------------------------------------------------------------------------------

-- A list name as it is stored: one word, lower case, starting with a letter (a-z), then letters,
-- digits, - or _, at most MAX_NAME characters, not a reserved word. nil when the text is no list name.
function ns.ListName(text)
  if type(text) ~= "string" then return nil end
  local s = text:lower()
  if #s > ns.MAX_NAME or not s:match("^%a[%w_%-]*$") or ns.RESERVED[s] then return nil end
  return s
end

-- Names of the named lists in alphabetical order.
function ns.ListNames(lists)
  local out = {}
  for name in pairs(lists) do out[#out + 1] = name end
  table.sort(out)
  return out
end

-- Starts an empty named list, switched on. Returns the list, or nil and "name", "exists" or "full".
function ns.NewList(lists, text)
  local name = ns.ListName(text)
  if not name then return nil, "name" end
  if lists[name] then return nil, "exists" end
  if ns.Count(lists) >= ns.MAX_LISTS then return nil, "full" end
  local list = { ids = {}, on = true }
  lists[name] = list
  return list, name
end

-- Keeps only valid named lists of saved data: valid names (lower case), valid file IDs, on unless
-- saved as false, at most MAX_LISTS of them (alphabetically first). Missing or damaged data gives {}.
function ns.CleanLists(saved)
  local clean = {}
  if type(saved) ~= "table" then return clean end
  local keys = {}
  for key, value in pairs(saved) do
    if type(key) == "string" and type(value) == "table" then keys[#keys + 1] = key end
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local name = ns.ListName(key)
    if name and not clean[name] and ns.Count(clean) < ns.MAX_LISTS then
      clean[name] = { ids = ns.CleanList(saved[key].ids), on = saved[key].on ~= false }
    end
  end
  return clean
end

-- The set of file IDs that should be muted now: nothing while everything is switched off, otherwise
-- the main list and every named list that is on. A file on several lists counts once.
function ns.Wanted(db)
  local wanted = {}
  if not db.enabled then return wanted end
  for id in pairs(db.ids) do wanted[id] = true end
  for _, list in pairs(db.lists or {}) do
    if list.on then
      for id in pairs(list.ids) do wanted[id] = true end
    end
  end
  return wanted
end

-- 1.3: sharing a list -----------------------------------------------------------------------------------
-- A shared list is one line of plain text, the same in every language, for example
--   QuietPlease:1;L,raid;F,569772,Boss gong;F,1234567,;E,2
-- "QuietPlease:<format>" comes first, then records split by ";" with their fields split by ",":
--   L,<name>          the list's name, empty for the main list; exactly once, right after the format
--   F,<id>,<label>    a sound file: its file ID (digits, no leading 0) and its label (may be empty)
--   E,<count>         the end and the number of files, so a cut-off copy is noticed
-- Inside a label \b stands for \, \s for ;, \c for , and \p for |; nothing else may follow a \.
-- The text is only ever read as data: nothing in it is run, and one broken part refuses all of it.
ns.SHARE_PREFIX = "QuietPlease:"
ns.SHARE_FORMAT = 1
ns.MAX_SHARE = 500        -- sound files in one shared list
ns.MAX_SHARE_TEXT = 80000 -- characters of a shared text (500 files with the longest labels fit)
ns.SHARE_DEFAULT = "shared" -- the list a shared main list goes to when no name is given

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

-- The shared text of a list (ids as in db.ids) under name (nil for the main list): (text, count), or
-- nil and "empty" (no files) or "toomany" (more than MAX_SHARE files) with the count.
function ns.EncodeShare(ids, name)
  local sorted = ns.Sorted(ids)
  local good = {}
  for _, id in ipairs(sorted) do
    if id == math.floor(id) and id >= 1 and id <= ns.MAX_ID then good[#good + 1] = id end
  end
  if #good == 0 then return nil, "empty", 0 end
  if #good > ns.MAX_SHARE then return nil, "toomany", #good end
  local parts = { ns.SHARE_PREFIX .. ns.SHARE_FORMAT, "L," .. (name and ns.ListName(name) or "") }
  for _, id in ipairs(good) do
    local label = type(ids[id]) == "string" and ns.CleanLabel(ids[id]) or ""
    parts[#parts + 1] = "F," .. string.format("%d", id) .. "," .. ns.EscapeField(label)
  end
  parts[#parts + 1] = "E," .. #good
  return table.concat(parts, ";"), #good
end

local function split(s, sep)
  local out = {}
  for part in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = part end
  return out
end

-- One F record: id, label (false for none), or nil.
local function readFile(f)
  if #f ~= 3 or not f[2]:match("^[1-9]%d*$") then return nil end
  local id = ns.ParseID(f[2])
  if not id then return nil end
  local plain = ns.UnescapeField(f[3])
  if not plain then return nil end
  if plain == "" then return id, false end
  if plain ~= ns.CleanLabel(plain) then return nil end -- no colour codes, no extra spaces, not too long
  return id, plain
end

-- The list of a shared text: { name = name or nil (main list), ids = { [id] = true | "label" }, count },
-- or nil and the reason: "empty" (no text), "foreign" (not from Quiet Please), "newer" (a newer format)
-- or "broken" (damaged, cut off, changed by hand or too long).
function ns.DecodeShare(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return nil, "empty" end
  text = text:gsub("[\r\n]+", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return nil, "empty" end
  if text:sub(1, #ns.SHARE_PREFIX) ~= ns.SHARE_PREFIX then return nil, "foreign" end
  local version = tonumber(text:match("^QuietPlease:(%d+);") or "")
  if not version or version < 1 then return nil, "broken" end
  if version > ns.SHARE_FORMAT then return nil, "newer" end
  if #text > ns.MAX_SHARE_TEXT or text:find("|", 1, true) then return nil, "broken" end
  local records = split(text, ";")
  local head = split(records[2] or "", ",")
  if #head ~= 2 or head[1] ~= "L" then return nil, "broken" end
  local name
  if head[2] ~= "" then
    name = ns.ListName(head[2])
    if name ~= head[2] then return nil, "broken" end -- exactly as an export writes it
  end
  local out = { name = name, ids = {}, count = 0 }
  local ended = false
  for i = 3, #records do
    if ended then return nil, "broken" end
    local f = split(records[i], ",")
    if f[1] == "F" then
      if out.count >= ns.MAX_SHARE then return nil, "broken" end
      local id, label = readFile(f)
      if not id or out.ids[id] then return nil, "broken" end
      out.ids[id] = label or true
      out.count = out.count + 1
    elseif f[1] == "E" and #f == 2 and f[2]:match("^%d+$") and tonumber(f[2]) == out.count and out.count > 0 then
      ended = true
    else
      return nil, "broken"
    end
  end
  if not ended then return nil, "broken" end
  return out
end

-- Puts a decoded list on the named lists: on the list called name (or the name in the text, or
-- SHARE_DEFAULT for a shared main list). A list of that name gets the files it lacks, with their labels;
-- its own files, labels and switch stay as they are. Otherwise a new list is started, switched on.
-- Returns { name, created, added, same }, or nil and "full" (MAX_LISTS lists, none of that name) or
-- "name" (no valid list name).
function ns.MergeShare(lists, decoded, name)
  name = ns.ListName(name or decoded.name or ns.SHARE_DEFAULT)
  if not name then return nil, "name" end
  local list, created = lists[name], false
  if not list then
    if ns.Count(lists) >= ns.MAX_LISTS then return nil, "full" end
    list = { ids = {}, on = true }
    lists[name] = list
    created = true
  end
  local report = { name = name, created = created, added = 0, same = 0 }
  for _, id in ipairs(ns.Sorted(decoded.ids)) do
    if list.ids[id] then
      report.same = report.same + 1
    else
      list.ids[id] = decoded.ids[id]
      report.added = report.added + 1
    end
  end
  return report
end

-- Decodes and merges in one step: the report, or nil and the reason of ns.DecodeShare or ns.MergeShare.
function ns.ImportShare(lists, text, name)
  local decoded, why = ns.DecodeShare(text)
  if not decoded then return nil, why end
  return ns.MergeShare(lists, decoded, name)
end
