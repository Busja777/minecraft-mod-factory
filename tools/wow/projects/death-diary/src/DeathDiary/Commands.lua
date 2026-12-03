local _, ns = ...
local L = ns.L

-- /dd shows the summary of this character; last, note, notes, stats, window, quiet and reset do the rest.

local function help()
  ns.Print(L["/dd last lists your last 10 deaths, /dd window opens the window, /dd quiet on or off switches the note after a death, /dd reset confirm clears this character's diary."])
  ns.Print(L["/dd note <text> adds your own note to your last death, /dd notes lists your deaths with a note, /dd note clear removes the note."])
  ns.Print(L["/dd stats shows the statistics of this character, /dd stats all one line for each character of your account."])
end

local function summary()
  for _, line in ipairs(ns.SummaryLines(ns.Deaths())) do ns.Print(line) end
end

local function last()
  local list = ns.Deaths()
  if #list == 0 then
    ns.Print(L["No deaths noted for this character yet."])
    return
  end
  local entries = ns.Last(list, ns.LAST)
  ns.Print(string.format(L["Your last %d deaths, newest first:"], #entries))
  for _, e in ipairs(entries) do ns.Print(ns.EntryNoteText(e)) end
end

-- 1.2: your own note on the newest death. The text keeps its capital letters.
local function note(text)
  local list = ns.Deaths()
  local entry = list[#list]
  if not entry then
    ns.Print(L["No deaths noted for this character yet."])
    return
  end
  if text == "" then
    local own = ns.NoteOf(entry)
    if own then
      ns.Print(string.format(L["Note on your last death: %s"], own))
    else
      ns.Print(L["Your last death has no note yet. Type /dd note and your text, for example /dd note pulled two packs."])
    end
    return
  end
  if text:lower() == "clear" then
    ns.SetNote(list, nil)
    ns.Print(L["The note on your last death is removed."])
  else
    local clean = ns.CleanNote(text)
    if not clean then
      ns.Print(L["Your last death has no note yet. Type /dd note and your text, for example /dd note pulled two packs."])
      return
    end
    ns.SetNote(list, clean)
    ns.Print(string.format(L["Note saved on your last death: %s"], clean))
  end
  ns.Refresh()
end

local function notes()
  local list = ns.Deaths()
  local entries = ns.WithNotes(list, ns.LAST)
  if #entries == 0 then
    ns.Print(L["None of your deaths has a note yet. /dd note <text> adds one to your last death."])
    return
  end
  ns.Print(string.format(L["Your last %d deaths with a note, newest first (%d in all):"], #entries, ns.NoteCount(list)))
  for _, e in ipairs(entries) do ns.Print(ns.EntryNoteText(e)) end
end

-- 1.3: statistics of this character, or of every character of the account.
local function stats(rest)
  local now = nil
  if time then
    local ok, t = pcall(time)
    if ok then now = ns.CleanTime(t) end
  end
  local lines
  if rest == "" then
    lines = ns.StatsLines(ns.Deaths(), now)
  elseif rest == "all" then
    lines = ns.AccountLines(ns.db.chars, now)
  else
    ns.Print(L["Use /dd stats or /dd stats all."])
    return
  end
  for _, line in ipairs(lines) do ns.Print(line) end
end

local function quiet(rest)
  local s = ns.db.settings
  if rest == "on" then
    s.quiet = true
  elseif rest == "off" then
    s.quiet = false
  elseif rest ~= "" then
    ns.Print(L["Use /dd quiet on or /dd quiet off."])
    return
  end
  ns.Print(s.quiet and L["No note in chat after a death."] or L["A note in chat after each death."])
end

local function reset(rest)
  local char = ns.Char()
  if not char then return end
  if rest ~= "confirm" then
    ns.Print(string.format(L["This clears all %d deaths of this character. Type /dd reset confirm to do it."], #char.deaths))
    return
  end
  char.deaths = {}
  ns.Print(L["The diary of this character is empty now."])
  ns.Refresh()
end

SLASH_DEATHDIARY1 = "/deathdiary"
SLASH_DEATHDIARY2 = "/dd"
SlashCmdList.DEATHDIARY = function(msg)
  if not ns.db then return end
  if type(msg) ~= "string" or ns.IsSecret(msg) then msg = "" end
  local cmd, text = strtrim(msg):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  local rest = text:lower()
  if cmd == "last" then
    last()
  elseif cmd == "note" then
    note(text)
  elseif cmd == "notes" then
    notes()
  elseif cmd == "stats" then
    stats(rest)
  elseif cmd == "window" then
    ns.Toggle()
  elseif cmd == "quiet" then
    quiet(rest)
  elseif cmd == "reset" then
    reset(rest)
  else
    summary()
    help()
  end
end
