local _, ns = ...
local L = ns.L

-- /chores opens the window; add, done, remove and list work from chat as well.
-- 1.2: save, load, templates and delete handle the account-wide templates.
-- 1.3: remind on/off switches the reminder of this character.

local function help()
  ns.Print(L["/chores opens the list, /chores add daily Feed the pet adds a task (or weekly), /chores done daily 2 ticks a task off, /chores remove weekly 1 removes one, /chores list shows both lists in chat."])
  ns.Print(L["Templates for all your characters: /chores save Main saves both lists, /chores load Main adds them on another character, /chores templates lists them, /chores delete Main deletes one."])
  ns.Print(string.format(L["/chores remind on or off: at login and %d minutes before each reset, the chat names your open tasks. Now: %s."],
    ns.WARN_BEFORE / 60, ns.db.remind and L["on"] or L["off"]))
end

-- "on" or "off" switches the reminder; anything else shows whether it is on.
local function remind(rest)
  local w = rest:lower()
  if w == "on" then ns.db.remind = true elseif w == "off" then ns.db.remind = false end
  ns.Print(ns.RemindStateText(ns.db.remind))
  ns.Refresh()
end

local function add(rest)
  local word, task = rest:match("^(%S*)%s*(.-)$")
  local kind = ns.ParseKind(word)
  if not kind then return help() end
  local added, why = ns.AddTask(ns.List(kind), task)
  if not added then return ns.Print(ns.AddFailText(why, kind)) end
  ns.Print(string.format(kind == "daily" and L["Added to your daily chores: %s"] or L["Added to your weekly chores: %s"], added.text))
  ns.Refresh()
end

-- "daily 2" -> list kind and the task number, or nil when either is missing.
local function target(rest)
  local word, number = rest:match("^(%S*)%s*(.-)$")
  local kind = ns.ParseKind(word)
  local list = kind and ns.List(kind)
  local index = tonumber(number)
  if not list or not index or not list[index] then return nil end
  return kind, list, index
end

local function done(rest)
  local kind, list, index = target(rest)
  if not kind then return ns.Print(L["No such task. /chores list shows the numbers."]) end
  local task = ns.ToggleTask(list, index)
  ns.Print(string.format(task.done and L["Done: %s"] or L["Open again: %s"], task.text))
  ns.Refresh()
end

local function remove(rest)
  local kind, list, index = target(rest)
  if not kind then return ns.Print(L["No such task. /chores list shows the numbers."]) end
  local task = ns.RemoveTask(list, index)
  ns.Print(string.format(L["Removed: %s"], task.text))
  ns.Refresh()
end

local function show()
  for _, kind in ipairs(ns.KINDS) do
    local list = ns.List(kind)
    local done, total = ns.Counts(list)
    local head = kind == "daily" and L["Daily chores: %d of %d done."] or L["Weekly chores: %d of %d done."]
    ns.Print(string.format(head, done, total))
    for i, task in ipairs(list) do
      ns.Print(string.format("%d. %s%s", i, task.done and L["[done] "] or "", task.text))
    end
  end
end

local function saveTemplate(name)
  local template, info = ns.SaveTemplate(ns.store, name, ns.db, ns.CharacterName())
  if not template then return ns.Print(ns.SaveFailText(info)) end
  local text = info and L["Template %s replaced: %d daily and %d weekly tasks."] or L["Saved template %s: %d daily and %d weekly tasks."]
  ns.Print(string.format(text, template.name, #template.daily, #template.weekly))
end

local function loadTemplate(name)
  local _, template = ns.FindTemplate(ns.store, name)
  if not template then return ns.Print(L["No such template. /chores templates shows them all."]) end
  local added, already, full = ns.LoadTemplate(ns.db, template)
  ns.Print(string.format(L["Loaded template %s: %d new tasks, %d already on your lists."], template.name, added, already))
  if full > 0 then ns.Print(string.format(L["%d tasks did not fit: a list holds at most %d tasks."], full, ns.MAX_TASKS)) end
  ns.Refresh()
end

local function deleteTemplate(name)
  local template = ns.DeleteTemplate(ns.store, name)
  if not template then return ns.Print(L["No such template. /chores templates shows them all."]) end
  ns.Print(string.format(L["Deleted template: %s"], template.name))
end

local function listTemplates()
  local list = ns.SortedTemplates(ns.store)
  if #list == 0 then return ns.Print(L["No templates yet. /chores save Main saves both lists as a template."]) end
  ns.Print(L["Templates for all your characters:"])
  for i, t in ipairs(list) do
    local line = string.format(L["%d. %s: %d daily, %d weekly tasks"], i, t.name, #t.daily, #t.weekly)
    if t.from then line = line .. " " .. string.format(L["(from %s)"], t.from) end
    ns.Print(line)
  end
end

SLASH_CHORELIST1 = "/chores"
SLASH_CHORELIST2 = "/chorelist"
SlashCmdList.CHORELIST = function(msg)
  if not ns.db then return end
  local word, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  word = word:lower()
  if word == "" then
    ns.Toggle()
  elseif word == "add" then
    add(rest)
  elseif word == "done" then
    done(rest)
  elseif word == "remove" then
    remove(rest)
  elseif word == "list" then
    show()
  elseif word == "save" then
    saveTemplate(rest)
  elseif word == "load" then
    loadTemplate(rest)
  elseif word == "delete" then
    deleteTemplate(rest)
  elseif word == "templates" then
    listTemplates()
  elseif word == "remind" then
    remind(rest)
  else
    help()
  end
end
