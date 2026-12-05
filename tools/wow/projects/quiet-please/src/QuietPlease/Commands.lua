local _, ns = ...
local L = ns.L

-- /quiet add, remove, list, label, play, on, off, the sound category switches and help.
-- 1.2: named lists. add, remove and label take a list name before the file IDs, /quiet list new,
-- /quiet list delete and /quiet list <name> keep the lists, /quiet on <name> and /quiet off <name>
-- switch one list. Without a name every command works on the main list, as in 1.1.
-- 1.3: /quiet export [name] shows a list as one text to copy, /quiet import [name] opens a box to paste one.

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Quiet Please"] .. ":|r " .. msg)
end

local function onOff(on) return on and L["on"] or L["off"] end

local function listLine(name, list)
  return string.format(L["List %s: %d sound files, %s."], name, ns.Count(list.ids), onOff(list.on))
end

local function status()
  local n = ns.Count(ns.db.ids)
  if not ns.db.enabled then
    ns.Print(string.format(L["%d sound files on your list, switched off (/quiet on mutes them again)."], n))
  else
    ns.Print(string.format(L["%d sound files on your list, muted."], n))
  end
  local parts = {}
  for _, t in ipairs(ns.TOGGLES) do
    local on = ns.ToggleState(t)
    if on ~= nil then
      parts[#parts + 1] = string.format(L["%s: %s"], ns.ToggleName(t), onOff(on))
    end
  end
  if #parts > 0 then ns.Print(table.concat(parts, ", ")) end
  for _, name in ipairs(ns.ListNames(ns.db.lists)) do
    ns.Print(listLine(name, ns.db.lists[name]))
  end
end

local function help()
  ns.Print(L["/quiet add 12345 67890 mutes sound files by their file ID, /quiet remove 12345 unmutes them, /quiet list shows your list, /quiet label 12345 text names a file, /quiet play 12345 plays a file once, /quiet off unmutes all, /quiet on mutes them again, /quiet errors, /quiet emotes and /quiet pets switch those sounds on or off."]
    .. " " .. L["Your own lists: /quiet list new name starts one, /quiet add name 12345 puts files on it, /quiet list name shows it, /quiet off name and /quiet on name switch it, /quiet list delete name deletes it."]
    .. " " .. L["Share a list: /quiet export shows your main list as one text to copy, /quiet export name one of your lists, /quiet import opens a box to paste such a text, /quiet import name puts its files on the list of that name."])
  status()
end

local function noList(name)
  ns.Print(string.format(L["There is no list named %s. Start one with /quiet list new %s."], name, name))
end

-- The list a command works on. A first word that names an existing list picks that list; a first word
-- that could be a list name (not a number), followed by more text, is a list that does not exist.
-- Otherwise the main list, as in 1.1 (so /quiet add murloc still says murloc is no file ID). Returns list ids, name (nil for the main list), the
-- rest of the text; nil when a named list was meant that does not exist (and says so).
local function target(rest)
  local word, more = rest:match("^(%S+)%s*(.-)$")
  if word and not word:match("^%d") then
    local name = ns.ListName(word)
    if name and ns.db.lists[name] then return ns.db.lists[name].ids, name, more end
    if name and more ~= "" then
      noList(name)
      return nil
    end
  end
  return ns.db.ids, nil, rest
end

-- Whether the files of a list are muted now: the addon is on, and a named list is on as well.
local function active(name)
  if not ns.db.enabled then return false end
  return name == nil or ns.db.lists[name].on
end

-- Parses the IDs after a command; prints what was not a file ID. Returns nil when nothing usable was typed.
local function readIDs(rest)
  local ids, bad = ns.ParseIDs(rest)
  if #bad > 0 then
    ns.Print(string.format(L["Not a sound file ID: %s. File IDs are whole numbers above 0."], table.concat(bad, ", ")))
  end
  if #ids == 0 then
    if #bad == 0 then help() end
    return nil
  end
  return ids
end

local function add(rest)
  local list, name, more = target(rest)
  if not list then return end
  local ids = readIDs(more)
  if not ids then return end
  local added, known = ns.AddIDs(list, ids)
  ns.Sync()
  if #added > 0 then
    if name == nil and active(name) then
      ns.Print(string.format(L["Muted: %s."], ns.Join(added)))
    elseif name == nil then
      ns.Print(string.format(L["Added: %s. They are muted when you type /quiet on."], ns.Join(added)))
    elseif active(name) then
      ns.Print(string.format(L["Muted on list %s: %s."], name, ns.Join(added)))
    elseif ns.db.lists[name].on then
      ns.Print(string.format(L["Added to list %s: %s. They are muted when you type /quiet on."], name, ns.Join(added)))
    else
      ns.Print(string.format(L["Added to list %s: %s. The list is off, /quiet on %s mutes it."], name, ns.Join(added), name))
    end
  end
  if #known > 0 then
    if name then
      ns.Print(string.format(L["Already on list %s: %s."], name, ns.Join(known)))
    else
      ns.Print(string.format(L["Already on your list: %s."], ns.Join(known)))
    end
  end
  if not ns.CanMute() then ns.Print(L["This client cannot mute sound files, the list is only saved."]) end
end

local function notOn(name, ids)
  if name then
    ns.Print(string.format(L["Not on list %s: %s."], name, ns.Join(ids)))
  else
    ns.Print(string.format(L["Not on your list: %s."], ns.Join(ids)))
  end
end

local function remove(rest)
  local list, name, more = target(rest)
  if not list then return end
  local ids = readIDs(more)
  if not ids then return end
  local removed, missing = ns.RemoveIDs(list, ids)
  ns.Sync()
  -- A file another list that is on still holds stays muted.
  local heard, kept = {}, {}
  for _, id in ipairs(removed) do
    if ns.applied[id] then kept[#kept + 1] = id else heard[#heard + 1] = id end
  end
  if #heard > 0 then
    if name then
      ns.Print(string.format(L["Removed from list %s and unmuted: %s."], name, ns.Join(heard)))
    else
      ns.Print(string.format(L["Removed and unmuted: %s."], ns.Join(heard)))
    end
  end
  if #kept > 0 then ns.Print(string.format(L["Removed, still muted by another list: %s."], ns.Join(kept))) end
  if #missing > 0 then notOn(name, missing) end
end

local function showLines(list)
  for _, line in ipairs(ns.ListLines(list)) do ns.Print(line) end
end

local function newList(word)
  if word == "" then return help() end
  local list, why = ns.NewList(ns.db.lists, word)
  if list then
    ns.Print(string.format(L["List %s started. Add sound files with /quiet add %s 12345."], why, why))
  elseif why == "exists" then
    ns.Print(string.format(L["There is already a list named %s."], word:lower()))
  elseif why == "full" then
    ns.Print(string.format(L["You have %d lists, the most there can be. Delete one with /quiet list delete followed by its name."], ns.MAX_LISTS))
  else
    ns.Print(L["A list name is one word of up to 20 letters (a-z), digits, - or _, starting with a letter; new and delete cannot be names."])
  end
end

local function deleteList(word)
  if word == "" then return help() end
  local name = ns.ListName(word)
  if not name or not ns.db.lists[name] then return noList(word:lower()) end
  ns.db.lists[name] = nil
  local unmuted = ns.Sync()
  ns.Print(string.format(L["List %s deleted."], name))
  if #unmuted > 0 then ns.Print(string.format(L["Can be heard again: %s."], ns.Join(unmuted))) end
end

local function showList(word)
  local name = ns.ListName(word)
  if not name or not ns.db.lists[name] then return noList(word:lower()) end
  local list = ns.db.lists[name]
  if ns.Count(list.ids) == 0 then
    ns.Print(string.format(L["List %s is empty. Add a sound file with /quiet add %s followed by its file ID."], name, name))
    return
  end
  ns.Print(listLine(name, list))
  showLines(list.ids)
end

local function list(rest)
  local word, more = rest:match("^(%S*)%s*(.-)$")
  local sub = word:lower()
  if sub == "new" then return newList((more:match("^(%S*)"))) end
  if sub == "delete" then return deleteList((more:match("^(%S*)"))) end
  if word ~= "" then return showList(word) end
  if ns.Count(ns.db.ids) == 0 and ns.Count(ns.db.lists) == 0 then
    ns.Print(L["Your list is empty. Add a sound file with /quiet add followed by its file ID."])
    return
  end
  status()
  showLines(ns.db.ids)
end

local function label(rest)
  local ids, name, more = target(rest)
  if not ids then return end
  local token, text = more:match("^(%S+)%s*(.-)$")
  local id = ns.ParseID(token)
  if not id then return help() end
  local result = ns.SetLabel(ids, id, text)
  if result == false then
    notOn(name, { id })
  elseif result then
    ns.Print(string.format(L["%d is now labelled: %s"], id, result))
  else
    ns.Print(string.format(L["Label of %d removed."], id))
  end
end

local function play(rest)
  local id = ns.ParseID(strtrim(rest))
  if not id then return help() end
  if ns.applied[id] then
    ns.Print(string.format(L["%d is muted. Use /quiet remove to hear it again."], id))
    return
  end
  if not PlaySoundFile then return end
  if PlaySoundFile(id, "Master") then
    ns.Print(string.format(L["Playing %d."], id))
  else
    ns.Print(string.format(L["The game could not play %d. It may be muted, or not a sound file."], id))
  end
end

local function switchAll(on)
  if on == ns.db.enabled then
    ns.Print(on and L["Your list is already muted."] or L["Your list is already switched off."])
    return
  end
  ns.db.enabled = on
  ns.Sync()
  if on then
    ns.Print(string.format(L["Muted %d sound files again."], ns.Count(ns.Wanted(ns.db))))
  else
    ns.Print(L["All sound files on your list can be heard again until you type /quiet on."])
  end
end

-- /quiet on <name>, /quiet off <name>: one named list.
local function switchList(word, on)
  local name = ns.ListName(word)
  local list = name and ns.db.lists[name]
  if not list then return noList(word:lower()) end
  if list.on == on then
    ns.Print(string.format(on and L["List %s is already on."] or L["List %s is already off."], name))
    return
  end
  list.on = on
  local unmuted = ns.Sync()
  if not on then
    ns.Print(string.format(L["List %s is off."], name))
    if #unmuted > 0 then ns.Print(string.format(L["Can be heard again: %s."], ns.Join(unmuted))) end
  elseif ns.db.enabled then
    ns.Print(string.format(L["List %s is on: %d sound files muted."], name, ns.Count(list.ids)))
  else
    ns.Print(string.format(L["List %s is on. It is muted when you type /quiet on."], name))
  end
end

local function toggle(t, word)
  local current = ns.ToggleState(t)
  local name = ns.ToggleName(t)
  if current == nil then
    ns.Print(string.format(L["%s cannot be switched on this client."], name))
    return
  end
  local wanted
  if word == "on" then wanted = true elseif word == "off" then wanted = false else wanted = not current end
  local now = ns.SetToggle(t, wanted)
  if now == nil or now ~= wanted then
    ns.Print(string.format(L["%s could not be changed right now."], name))
  else
    ns.Print(string.format(L["%s: %s"], name, onOff(now)))
  end
end

-- 1.3: /quiet export (the main list) or /quiet export <name> (a named list).
local function export(rest)
  local word = rest:match("^(%S*)")
  local ids, name = ns.db.ids, nil
  if word ~= "" then
    name = ns.ListName(word)
    if not name or not ns.db.lists[name] then return noList(word:lower()) end
    ids = ns.db.lists[name].ids
  end
  local text, count, total = ns.EncodeShare(ids, name)
  if not text then
    if count == "toomany" then
      ns.Print(string.format(L["%d sound files are too many to share at once; a shared list holds at most %d."], total, ns.MAX_SHARE))
    elseif name then
      ns.Print(string.format(L["List %s is empty. Add a sound file with /quiet add %s followed by its file ID."], name, name))
    else
      ns.Print(L["Your list is empty. Add a sound file with /quiet add followed by its file ID."])
    end
    return
  end
  local msg
  if name then
    msg = string.format(L["List %s is ready to copy: %d sound files."], name, count)
  else
    msg = string.format(L["Your main list is ready to copy: %d sound files."], count)
  end
  ns.ShowExport(text, msg)
end

-- 1.3: /quiet import, or /quiet import <name> to put the files on the list of that name.
local function import(rest)
  local word = rest:match("^(%S*)")
  local name
  if word ~= "" then
    name = ns.ListName(word)
    if not name then
      ns.Print(L["A list name is one word of up to 20 letters (a-z), digits, - or _, starting with a letter; new and delete cannot be names."])
      return
    end
  end
  ns.ShowImport(name)
end

SLASH_QUIETPLEASE1 = "/quietplease"
SLASH_QUIETPLEASE2 = "/quiet"
SlashCmdList.QUIETPLEASE = function(msg)
  if not ns.db then return end
  local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "add" then
    add(rest)
  elseif cmd == "remove" then
    remove(rest)
  elseif cmd == "list" then
    list(rest)
  elseif cmd == "label" then
    label(rest)
  elseif cmd == "play" then
    play(rest)
  elseif cmd == "export" then
    export(rest)
  elseif cmd == "import" then
    import(rest)
  elseif cmd == "on" or cmd == "off" then
    local word = rest:match("^(%S*)")
    if word == "" then switchAll(cmd == "on") else switchList(word, cmd == "on") end
  elseif ns.FindToggle(cmd) then
    toggle(ns.FindToggle(cmd), rest:lower())
  else
    help()
  end
end
