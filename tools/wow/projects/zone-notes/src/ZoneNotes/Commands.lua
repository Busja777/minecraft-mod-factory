local _, ns = ...
local L = ns.L

-- /zn shows the notes of the zone you are in; add, list, remove, all, cat, find, window, popup, quiet,
-- export, import and help do the rest.

local function help()
  ns.Print(L["/zn add <text> notes something for this zone, /zn list shows its notes, /zn remove <number> deletes one, /zn all lists every zone with notes, /zn window opens the notes window, /zn popup on or off switches the window on arrival, /zn quiet on or off switches the chat lines on arrival."])
  ns.Print(string.format(L["/zn cat <number> <category> puts a note into a category (%s), /zn cat <number> none takes it out again, /zn list <category> shows only those notes of this zone, /zn find <category> shows them from every zone."], ns.CategoryWords()))
  ns.Print(L["/zn export shows all your notes as one text to copy, /zn export zone only those of this zone, /zn import opens a box to paste such a text and add its notes."])
end

local function unknownCategory()
  ns.Print(string.format(L["Unknown category. Choose one of: %s."], ns.CategoryWords()))
end

local function noZone()
  ns.Print(L["The game does not tell which zone you are in right now. Try again in a moment."])
end

local function noNotes(key, name)
  ns.Print(string.format(L["No notes for %s yet. Add one with /zn add <text>."], name or ns.ZoneName(nil, key)))
end

-- /zn list, or /zn list <category> for only the notes of that category.
local function list(key, name, rest)
  local cat
  if rest and rest ~= "" then
    cat = ns.ParseCategory(rest)
    if not cat then return unknownCategory() end
  end
  if key == nil then return noZone() end
  local notes = ns.NotesOf(ns.Zones(), key, name)
  if #notes == 0 then return noNotes(key, name) end
  if cat and #ns.NumberedLines(notes, cat) == 0 then
    local label = ns.ZoneName(ns.Entry(ns.Zones(), key, name, false), key)
    ns.Print(string.format(L["No %s notes for %s. Set one with /zn cat <number> <category>."], ns.CategoryLabel(cat), label))
    return
  end
  ns.PrintNotes(key, name, cat)
end

-- /zn cat <number> <category>: sorts a note into a category; "none" takes it out again.
local function category(key, name, rest)
  local n, word = rest:match("^(%S+)%s+(%S+)$")
  local cat = ns.ParseCategory(word)
  if cat == nil then
    if word == nil then
      ns.Print(string.format(L["Categories: %s. Use /zn cat <number> <category>."], ns.CategoryWords()))
    else
      unknownCategory()
    end
    return
  end
  if key == nil then return noZone() end
  local ok, why = ns.SetCategory(ns.Zones(), key, name, n, cat)
  if not ok then
    if why == "nonotes" then return noNotes(key, name) end
    ns.Print(string.format(L["Use /zn cat <number> <category> with a number from 1 to %d, see /zn list."], #ns.NotesOf(ns.Zones(), key, name)))
    return
  end
  if cat then
    ns.Print(string.format(L["Note %d is now in the category %s."], tonumber(n), ns.CategoryLabel(cat)))
  else
    ns.Print(string.format(L["Note %d has no category now."], tonumber(n)))
  end
  ns.Refresh(key)
end

-- /zn find <category>: the notes of one category from every zone.
local function find(rest)
  local cat = ns.ParseCategory(rest)
  if not cat then return unknownCategory() end
  local rows = ns.CategoryNotes(ns.Zones(), cat)
  local label = ns.CategoryLabel(cat)
  if #rows == 0 then
    ns.Print(string.format(L["You have no %s notes yet. Set one with /zn cat <number> <category>."], label))
    return
  end
  ns.Print(string.format(L["Your %s notes in every zone: %d"], label, #rows))
  for _, row in ipairs(rows) do ns.Print(string.format(L["%s: %s"], row.name, row.line)) end
end

local function add(key, name, rest)
  local index, why = ns.AddNote(ns.Zones(), key, name, rest, time())
  if not index then
    if why == "nozone" then
      noZone()
    elseif why == "full" then
      ns.Print(string.format(L["This zone already has %d notes. Remove one with /zn remove <number> first."], ns.MAX_NOTES))
    else
      ns.Print(L["Type the note after the command: /zn add <text>."])
    end
    return
  end
  local label = ns.ZoneName(ns.Entry(ns.Zones(), key, name, false), key)
  ns.Print(string.format(L["Note %d for %s saved."], index, label))
  if why then ns.Print(string.format(L["Notes are kept to %d characters, the rest was cut."], ns.MAX_LEN)) end
  ns.Refresh(key)
end

local function remove(key, name, rest)
  if key == nil then return noZone() end
  local count = #ns.NotesOf(ns.Zones(), key, name)
  if count == 0 then return noNotes(key, name) end
  local removed = ns.RemoveNote(ns.Zones(), key, name, rest)
  if not removed then
    ns.Print(string.format(L["Use /zn remove <number> with a number from 1 to %d, see /zn list."], count))
    return
  end
  ns.Print(string.format(L["Removed: %s"], removed))
  ns.Refresh(key)
end

-- 1.3: /zn export (every zone) or /zn export zone (the zone you are in).
local function export(key, name, rest)
  rest = rest:lower()
  local only
  if rest == "zone" then
    if key == nil then return noZone() end
    only = key
  elseif rest ~= "" then
    ns.Print(L["Use /zn export or /zn export zone."])
    return
  end
  if only ~= nil then ns.Entry(ns.Zones(), key, name, false) end -- a zone saved under its name moves to its map
  local text, count = ns.EncodeExport(ns.Zones(), only)
  if not text then
    if only ~= nil then return noNotes(key, name) end
    ns.Print(L["You have no notes yet. Add one with /zn add <text>."])
    return
  end
  ns.ShowExport(text, count)
end

local function all()
  local rows = ns.ZoneList(ns.Zones())
  if #rows == 0 then
    ns.Print(L["You have no notes yet. Add one with /zn add <text>."])
    return
  end
  ns.Print(string.format(L["Zones with notes: %d"], #rows))
  for _, row in ipairs(rows) do ns.Print(string.format(L["%s: %d"], row.name, row.count)) end
end

-- /zn popup and /zn quiet: "on" sets the setting, "off" clears it, nothing just tells its state.
local function onOff(setting, rest, usage, onText, offText)
  local s = ns.db.settings
  if rest == "on" then
    s[setting] = true
  elseif rest == "off" then
    s[setting] = false
  elseif rest ~= "" then
    ns.Print(usage)
    return
  end
  ns.Print(s[setting] and onText or offText)
end

SLASH_ZONENOTES1 = "/zonenotes"
SLASH_ZONENOTES2 = "/zn"
SlashCmdList.ZONENOTES = function(msg)
  if not ns.db then return end
  local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  rest = rest or ""
  local key, name = ns.CurrentZone()
  if cmd == "add" then
    add(key, name, rest)
  elseif cmd == "list" then
    list(key, name, rest)
  elseif cmd == "cat" then
    category(key, name, rest)
  elseif cmd == "find" then
    find(rest)
  elseif cmd == "remove" then
    remove(key, name, rest)
  elseif cmd == "all" then
    all()
  elseif cmd == "window" then
    ns.Toggle(key, name)
  elseif cmd == "popup" then
    onOff("popup", rest:lower(), L["Use /zn popup on or /zn popup off."],
      L["The notes window opens when you enter a zone with notes."],
      L["The notes window stays closed when you enter a zone."])
  elseif cmd == "quiet" then
    onOff("quiet", rest:lower(), L["Use /zn quiet on or /zn quiet off."],
      L["No chat lines when you enter a zone."],
      L["Your notes show in chat when you enter a zone."])
  elseif cmd == "export" then
    export(key, name, rest)
  elseif cmd == "import" then
    ns.ShowImport()
  elseif cmd == "help" then
    help()
  else
    list(key, name)
    help()
  end
end
