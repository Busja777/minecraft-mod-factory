local _, ns = ...
local L = ns.L

-- Pure logic: no frames, no events. Everything here runs outside the game in the tests.

ns.KINDS = { "daily", "weekly" }
-- 1.1: the window's headings are words the game itself has (GlobalStrings), in the client's language:
-- { global, English }.
ns.KIND_HEADING = { daily = { "DAILY", "Daily" }, weekly = { "WEEKLY", "Weekly" } }
ns.MAX_TASKS = 30  -- tasks per kind
ns.MAX_TEXT = 100  -- characters of one task
-- Two readings of the same reset can differ by a moment. A next reset closer than this to the one
-- that just happened is the same reset, read a second late, and never clears the list twice.
ns.SAME_RESET = 60

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- 1.1: a word the game itself has (a GlobalStrings constant such as DAILY), in the client's language;
-- the English word when the client lacks it.
function ns.GameText(global, english)
  local text = _G[global]
  if ns.IsSecret(text) or type(text) ~= "string" or text == "" then return english end
  return text
end

-- The heading of a list in the window: "Daily" or "Weekly", as the client writes it.
function ns.Heading(kind)
  local g = ns.KIND_HEADING[kind]
  return ns.GameText(g[1], g[2])
end

-- "daily"/"weekly" (also "day"/"week"), any case; nil for anything else.
function ns.ParseKind(word)
  local w = tostring(word or ""):lower()
  if w == "daily" or w == "day" then return "daily" end
  if w == "weekly" or w == "week" then return "weekly" end
  return nil
end

-- A task is plain text: no chat escape codes, no line breaks, at most MAX_TEXT characters
-- (1.2: or max characters, for the name of a template).
function ns.CleanText(text, max)
  max = max or ns.MAX_TEXT
  local s = tostring(text or ""):gsub("|", ""):gsub("[%c]", " "):gsub("%s+", " ")
  s = s:gsub("^ ", ""):gsub(" $", "")
  if #s > max then
    -- Cut on a whole character: never inside the bytes of a UTF-8 letter.
    local cut = max
    while cut > 0 and (s:byte(cut + 1) or 0) >= 128 and s:byte(cut + 1) < 192 do cut = cut - 1 end
    s = s:sub(1, cut):gsub(" $", "")
  end
  if s == "" then return nil end
  return s
end

-- Saved data as the addon expects it; anything broken or beyond the limits is dropped.
-- db = { version, daily = { { text, done } }, weekly = { ... }, due = { daily, weekly }, last = { ... }, point }
function ns.Normalize(db)
  if type(db) ~= "table" then db = {} end
  db.version = 1
  for _, kind in ipairs(ns.KINDS) do
    local clean = {}
    if type(db[kind]) == "table" then
      for _, task in ipairs(db[kind]) do
        local text = type(task) == "table" and type(task.text) == "string" and ns.CleanText(task.text)
        if text and #clean < ns.MAX_TASKS then clean[#clean + 1] = { text = text, done = task.done == true } end
      end
    end
    db[kind] = clean
  end
  for _, field in ipairs({ "due", "last" }) do
    local t = type(db[field]) == "table" and db[field] or {}
    for _, kind in ipairs(ns.KINDS) do
      if type(t[kind]) ~= "number" then t[kind] = nil end
    end
    db[field] = t
  end
  if type(db.point) ~= "table" then db.point = nil end
  -- 1.3: the reminder is on unless the player turned it off; absent before 1.3, so it starts on.
  db.remind = db.remind ~= false
  local warned = type(db.warned) == "table" and db.warned or {}
  for _, kind in ipairs(ns.KINDS) do
    if type(warned[kind]) ~= "number" then warned[kind] = nil end
  end
  db.warned = warned
  return db
end

-- Adds a task to the end of a list. Returns the task, or nil and why: "empty", "full", "duplicate".
function ns.AddTask(list, text)
  local clean = ns.CleanText(text)
  if not clean then return nil, "empty" end
  if #list >= ns.MAX_TASKS then return nil, "full" end
  for _, task in ipairs(list) do
    if task.text:lower() == clean:lower() then return nil, "duplicate" end
  end
  local task = { text = clean, done = false }
  list[#list + 1] = task
  return task
end

-- index may be a number or the text of a number; returns the removed task or nil.
function ns.RemoveTask(list, index)
  index = tonumber(index)
  if not index or index ~= math.floor(index) or not list[index] then return nil end
  return table.remove(list, index)
end

-- Ticks a task off, or back on. Returns the task or nil.
function ns.ToggleTask(list, index)
  index = tonumber(index)
  local task = index and list[index]
  if not task then return nil end
  task.done = not task.done
  return task
end

-- Unchecks every task of a list; returns how many were ticked off.
function ns.Uncheck(list)
  local n = 0
  for _, task in ipairs(list) do
    if task.done then n = n + 1 end
    task.done = false
  end
  return n
end

function ns.Counts(list)
  local done = 0
  for _, task in ipairs(list) do
    if task.done then done = done + 1 end
  end
  return done, #list
end

-- Seconds until a reset, read through the given game function. nil when the function is missing,
-- fails, or answers with something that is not a usable number (a secret value included).
function ns.ResetSeconds(fn)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn)
  if not ok or ns.IsSecret(value) or type(value) ~= "number" or value ~= value or value < 0 then return nil end
  return value
end

-- The reset check for one kind. now is the server time, left the game's seconds until the next
-- reset (nil when unknown). db.due[kind] is the next reset as last read, so a reset that passed
-- while the player was offline is found at the next login. Returns true when the reset is due:
-- the caller then unchecks the list.
function ns.CheckReset(db, kind, now, left)
  local due, fired = db.due[kind], false
  if due and now >= due then
    fired = true
    db.last[kind] = due
    db.due[kind] = nil
  end
  if left and left > 0 then
    local nextDue = now + left
    local last = db.last[kind]
    if not last or nextDue > last + ns.SAME_RESET then db.due[kind] = nextDue end
  end
  return fired
end

-- "2d 5h", "3h 12m", "12m"; below one minute reads "1m". nil stays nil.
function ns.FormatLeft(seconds)
  if not seconds then return nil end
  seconds = math.floor(seconds)
  local d = math.floor(seconds / 86400)
  local h = math.floor(seconds / 3600) % 24
  local m = math.floor(seconds / 60) % 60
  if d > 0 then return string.format(L["%dd %dh"], d, h) end
  if h > 0 then return string.format(L["%dh %dm"], h, m) end
  return string.format(L["%dm"], m > 0 and m or 1)
end

function ns.AddFailText(why, kind)
  if why == "full" then
    local text = kind == "weekly" and L["Your weekly list is full (%d tasks)."] or L["Your daily list is full (%d tasks)."]
    return string.format(text, ns.MAX_TASKS)
  end
  if why == "duplicate" then return L["That task is already on the list."] end
  return L["Write the task after the list, for example /chores add daily Feed the pet."]
end

-- 1.2: why a template could not be saved.
function ns.SaveFailText(why)
  if why == "empty" then return L["Both lists are empty: there is nothing to save yet."] end
  if why == "many" then return string.format(L["You have %d templates already. Delete one first with /chores delete."], ns.MAX_TEMPLATES) end
  return L["Give the template a name, for example /chores save Main."]
end

-- 1.2: templates ----------------------------------------------------------------------------------
-- A template is a named copy of a character's two lists, kept account-wide in ChoreListDB so another
-- character can load it. It holds the task texts only: ticks belong to the character who made them.
-- store = { version, templates = { [key] = { name, daily = { text }, weekly = { text }, from } } },
-- key is the name in lower case, so "Main" and "main" are the same template.

ns.MAX_TEMPLATES = 20
ns.MAX_NAME = 30 -- characters of a template name

function ns.TemplateKey(name)
  return name:lower()
end

-- The account-wide data as the addon expects it. A missing ChoreListDB (every character before 1.2)
-- becomes an empty store; broken templates and broken tasks in them are dropped.
function ns.NormalizeAccount(store)
  if type(store) ~= "table" then store = {} end
  store.version = 1
  local clean = {}
  if type(store.templates) == "table" then
    for _, t in pairs(store.templates) do
      local name = type(t) == "table" and type(t.name) == "string" and ns.CleanText(t.name, ns.MAX_NAME)
      if name then
        local template = { name = name, from = type(t.from) == "string" and ns.CleanText(t.from) or nil }
        for _, kind in ipairs(ns.KINDS) do
          local list = {}
          for _, text in ipairs(type(t[kind]) == "table" and t[kind] or {}) do
            local task = type(text) == "string" and ns.CleanText(text)
            if task and #list < ns.MAX_TASKS then list[#list + 1] = task end
          end
          template[kind] = list
        end
        clean[ns.TemplateKey(name)] = template
      end
    end
  end
  store.templates = clean
  return store
end

-- Templates sorted by name: the numbers /chores templates shows.
function ns.SortedTemplates(store)
  local out = {}
  for key, t in pairs(store.templates) do out[#out + 1] = { key = key, template = t } end
  table.sort(out, function(a, b) return a.key < b.key end)
  for i, entry in ipairs(out) do out[i] = entry.template end
  return out
end

-- A template by its name (any case) or by its number in SortedTemplates. Returns key, template.
function ns.FindTemplate(store, word)
  local name = ns.CleanText(word, ns.MAX_NAME)
  if not name then return nil end
  local key = ns.TemplateKey(name)
  if store.templates[key] then return key, store.templates[key] end
  local index = tonumber(name)
  local t = index and ns.SortedTemplates(store)[index]
  if t then return ns.TemplateKey(t.name), t end
  return nil
end

-- Saves the character's lists (db) as a template. A template of the same name is replaced.
-- Returns the template and true when it replaced one, or nil and why: "name", "empty", "many".
function ns.SaveTemplate(store, word, db, from)
  local name = ns.CleanText(word, ns.MAX_NAME)
  if not name then return nil, "name" end
  if #db.daily + #db.weekly == 0 then return nil, "empty" end
  local key = ns.TemplateKey(name)
  local replaced = store.templates[key] ~= nil
  if not replaced then
    local n = 0
    for _ in pairs(store.templates) do n = n + 1 end
    if n >= ns.MAX_TEMPLATES then return nil, "many" end
  end
  local template = { name = name, from = from }
  for _, kind in ipairs(ns.KINDS) do
    local list = {}
    for i, task in ipairs(db[kind]) do list[i] = task.text end
    template[kind] = list
  end
  store.templates[key] = template
  return template, replaced
end

-- Whether a list has this task already (any case).
function ns.HasTask(list, text)
  local clean = ns.CleanText(text)
  if not clean then return false end
  for _, task in ipairs(list) do
    if task.text:lower() == clean:lower() then return true end
  end
  return false
end

-- Loads a template onto the character's lists: adds every task that is not on them yet, open, at the
-- end of its list. Nothing on the lists is removed or unticked.
-- Returns how many were added, how many were there already, how many did not fit (list full).
function ns.LoadTemplate(db, template)
  local added, already, full = 0, 0, 0
  for _, kind in ipairs(ns.KINDS) do
    for _, text in ipairs(template[kind]) do
      if ns.HasTask(db[kind], text) then
        already = already + 1 -- also on a full list: it is there, nothing is missing
      elseif ns.AddTask(db[kind], text) then
        added = added + 1
      else
        full = full + 1
      end
    end
  end
  return added, already, full
end

-- Removes a template by name or number; returns it, or nil.
function ns.DeleteTemplate(store, word)
  local key, t = ns.FindTemplate(store, word)
  if not key then return nil end
  store.templates[key] = nil
  return t
end

-- 1.3: reminders ---------------------------------------------------------------------------------
-- After login the chat names the tasks still open on this character, and WARN_BEFORE seconds before
-- a reset it names the open tasks of the list that resets. db.remind switches both, db.warned[kind]
-- is the reset that was warned about already (saved, so a /reload never warns twice).

ns.REMIND_DELAY = 5        -- seconds after login before the reminder, so it is not lost in the login lines
ns.WARN_BEFORE = 30 * 60   -- seconds before a reset

function ns.OpenCount(list)
  local done, total = ns.Counts(list)
  return total - done
end

-- "1 daily task", "3 weekly tasks": singular for one, plural otherwise, in both languages.
function ns.TaskCount(kind, n)
  if kind == "daily" then return string.format(n == 1 and L["%d daily task"] or L["%d daily tasks"], n) end
  return string.format(n == 1 and L["%d weekly task"] or L["%d weekly tasks"], n)
end

-- "3 daily tasks and 1 weekly task"; nil when nothing is open.
function ns.OpenText(daily, weekly)
  if daily > 0 and weekly > 0 then
    return string.format(L["%s and %s"], ns.TaskCount("daily", daily), ns.TaskCount("weekly", weekly))
  end
  if daily > 0 then return ns.TaskCount("daily", daily) end
  if weekly > 0 then return ns.TaskCount("weekly", weekly) end
  return nil
end

-- The line after login; nil when every task is done or both lists are empty.
function ns.LoginText(db)
  local open = ns.OpenText(ns.OpenCount(db.daily), ns.OpenCount(db.weekly))
  return open and string.format(L["Still open: %s. /chores opens the list."], open) or nil
end

-- Whether to warn now that the reset of kind is near: left seconds until it (nil when unknown), open
-- tasks on that list. Records the reset it warns about, so it warns once per reset. Two readings of
-- the same reset can differ by a moment (SAME_RESET).
function ns.ShouldWarn(db, kind, now, left, open)
  if not left or left <= 0 or left > ns.WARN_BEFORE or open <= 0 then return false end
  local due, warned = now + left, db.warned[kind]
  if warned and math.abs(due - warned) < ns.SAME_RESET then return false end
  db.warned[kind] = due
  return true
end

function ns.WarnText(kind, left, open)
  local text = kind == "daily" and L["Daily reset in %s. Still open: %s."] or L["Weekly reset in %s. Still open: %s."]
  return string.format(text, ns.FormatLeft(left), ns.TaskCount(kind, open))
end

function ns.RemindStateText(on)
  if on then return string.format(L["Reminder on: at login and %d minutes before each reset, the chat names your open tasks."], ns.WARN_BEFORE / 60) end
  return L["Reminder off. /chores remind on turns it back on."]
end
