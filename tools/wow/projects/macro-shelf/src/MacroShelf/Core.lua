local _, ns = ...
local L = ns.L

-- Pure logic: no frames, no events. Everything here runs outside the game in the tests.
--
-- A macro is { scope = "account" | "character", name = "...", icon = 134400 | "TEXTURE_NAME", body = "..." }.
--
-- The text format of an export (and of an import):
--   # Macro Shelf export          comment lines start with #, blank lines between macros are ignored
--   [macro] account 134400 Pull   scope, icon and name of one macro
--   >/cast Fireball               every line of the macro text starts with >
--   >/say Pulling!
--   [end]                         closes the macro
-- In names and macro lines, \! stands for | and \\ for \ (a text box in the game turns | into codes).
--
-- Rules an import never breaks:
--   * text with any mistake creates nothing at all; the mistakes are listed with their line numbers.
--   * a name has 1 to 16 characters, a macro text at most 255 characters (the game's limits).
--   * an existing macro is never changed: a macro whose name already exists in the same place
--     (account or character) is skipped and named in the report, the identical macro counts as "already there".
--   * only as many macros are created as free slots allow; the rest is named in the report.

ns.MAX_NAME = 16
ns.MAX_BODY = 255
ns.DEFAULT_ICON = 134400 -- the question mark icon (the game then shows the spell's own icon)
ns.FALLBACK_ACCOUNT = 120 -- MAX_ACCOUNT_MACROS of Retail, used only when the client lacks the constant
ns.FALLBACK_CHARACTER = 18 -- MAX_CHARACTER_MACROS of Retail
ns.SCOPES = { "account", "character" }

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A plain number from the game, or nil when it is secret or missing.
function ns.Number(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "number" then return nil end
  return value
end

-- A plain string from the game, or nil when it is secret or missing.
function ns.String(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "string" then return nil end
  return value
end

-- Characters, not bytes: "Ängste" is 6 characters.
function ns.Length(s)
  local _, n = s:gsub("[^\128-\191]", "")
  return n
end

function ns.Trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function ns.Escape(s)
  return (s:gsub("\\", "\\\\"):gsub("|", "\\!"))
end

-- The text back, or nil and a reason.
function ns.Unescape(s)
  if s:find("|", 1, true) then return nil, L["write \\! instead of |"] end
  local bad
  local out = s:gsub("\\(.?)", function(c)
    if c == "\\" then return "\\" end
    if c == "!" then return "|" end
    bad = true
    return ""
  end)
  if bad then return nil, L["a \\ must be followed by \\ or !"] end
  return out
end

-- An icon the text format can carry: a file number or a texture name without spaces.
function ns.CleanIcon(icon)
  if type(icon) == "number" and icon > 0 and icon == math.floor(icon) then return icon end
  if type(icon) == "string" then
    if icon:match("^%d+$") then
      local n = tonumber(icon)
      if n > 0 then return n end
      return nil
    end
    if #icon <= 200 and icon:match("^%a[%w_%.\\/%-]*$") then return icon end
  end
  return nil
end

-- nil when the macro can be created as it is, otherwise the reason.
function ns.Problem(m)
  if type(m) ~= "table" then return L["not a macro"] end
  if m.scope ~= "account" and m.scope ~= "character" then return L["the place must be account or character"] end
  if type(m.name) ~= "string" or ns.Trim(m.name) == "" then return L["the name is empty"] end
  if m.name:find("[\r\n]") then return L["the name has a line break"] end
  if ns.Length(m.name) > ns.MAX_NAME then return string.format(L["the name is longer than %d characters"], ns.MAX_NAME) end
  if type(m.body) ~= "string" then return L["the macro text is missing"] end
  if m.body:find("\r", 1, true) then return L["the macro text has a stray line break"] end
  if ns.Length(m.body) > ns.MAX_BODY then return string.format(L["the macro text is longer than %d characters"], ns.MAX_BODY) end
  if not ns.CleanIcon(m.icon) then return L["the icon is not valid"] end
  return nil
end

local function countOf(macros)
  local n = 0
  for _ in ipairs(macros) do n = n + 1 end
  return n
end

function ns.ExportText(macros)
  local lines = { string.format(L["# Macro Shelf export, %d macros. Paste it into /macroshelf import."], countOf(macros)) }
  for _, m in ipairs(macros) do
    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format("[macro] %s %s %s", m.scope, tostring(ns.CleanIcon(m.icon) or ns.DEFAULT_ICON), ns.Escape(m.name))
    for line in ((m.body or "") .. "\n"):gmatch("(.-)\n") do
      lines[#lines + 1] = ">" .. ns.Escape(line)
    end
    lines[#lines + 1] = "[end]"
  end
  return table.concat(lines, "\n")
end

-- The macros in an export text, or nil and a list of mistakes ("Line 4: ...").
-- Nothing half-read is ever returned: one mistake and the whole text is refused.
function ns.Parse(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return nil, { L["There is no text to read."] } end
  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  local macros, errors = {}, {}
  local function fail(n, why) errors[#errors + 1] = string.format(L["Line %d: %s."], n, why) end
  local cur
  local n = 0
  for line in (text .. "\n"):gmatch("(.-)\n") do
    n = n + 1
    if cur then
      local rest = line:match("^%s*>(.*)$")
      if rest then
        local plain, why = ns.Unescape(rest)
        if plain then cur.lines[#cur.lines + 1] = plain else fail(n, why); cur.broken = true end
      elseif ns.Trim(line) == "[end]" then
        local m = { scope = cur.scope, icon = cur.icon, name = cur.name, body = table.concat(cur.lines, "\n") }
        if not cur.broken then
          local why = ns.Problem(m)
          if why then fail(cur.at, why) else macros[#macros + 1] = m end
        end
        cur = nil
      else
        fail(n, L["every line of a macro starts with >, and [end] closes the macro"])
        cur.broken = true
      end
    else
      local trimmed = ns.Trim(line)
      if trimmed == "" or trimmed:sub(1, 1) == "#" then
        -- blank line or comment
      elseif trimmed:match("^%[macro%]") then
        local scope, icon, name = trimmed:match("^%[macro%]%s+(%S+)%s+(%S+)%s+(.+)$")
        cur = { at = n, lines = {} }
        if not scope then
          fail(n, L["a macro starts with [macro], the place, the icon and the name"])
          cur.broken = true
        else
          cur.scope = scope:lower()
          cur.icon = ns.CleanIcon(icon)
          local plain, why = ns.Unescape(name)
          cur.name = plain
          if not plain then fail(n, why); cur.broken = true end
          if not cur.icon then fail(n, L["the icon is not valid"]); cur.broken = true end
          if cur.scope ~= "account" and cur.scope ~= "character" then
            fail(n, L["the place must be account or character"])
            cur.broken = true
          end
        end
      else
        fail(n, L["this line is not part of a macro"])
      end
    end
  end
  if cur then fail(cur.at, L["the macro is not closed with [end]"]) end
  if #errors > 0 then return nil, errors end
  if #macros == 0 then return nil, { L["The text holds no macros."] } end
  return macros
end

-- What would happen when these macros are created next to the existing ones.
--   existing = { account = { macro, ... }, character = { macro, ... } }
--   free     = { account = n, character = n }
-- → { create = {...}, same = {...}, clash = {...}, full = {...}, bad = { { macro, why }, ... } }
function ns.Plan(macros, existing, free)
  local names = { account = {}, character = {} }
  for _, scope in ipairs(ns.SCOPES) do
    for _, m in ipairs(existing and existing[scope] or {}) do
      if type(m.name) == "string" then
        local bodies = names[scope][m.name] or {}
        bodies[#bodies + 1] = m.body
        names[scope][m.name] = bodies
      end
    end
  end
  local left = { account = free and free.account or 0, character = free and free.character or 0 }
  local plan = { create = {}, same = {}, clash = {}, full = {}, bad = {} }
  for _, m in ipairs(macros) do
    local why = ns.Problem(m)
    if why then
      plan.bad[#plan.bad + 1] = { macro = m, why = why }
    else
      local bodies = names[m.scope][m.name]
      if bodies then
        local same = false
        for _, body in ipairs(bodies) do if body == m.body then same = true end end
        local list = same and plan.same or plan.clash
        list[#list + 1] = m
      elseif left[m.scope] <= 0 then
        plan.full[#plan.full + 1] = m
      else
        left[m.scope] = left[m.scope] - 1
        names[m.scope][m.name] = { m.body }
        plan.create[#plan.create + 1] = m
      end
    end
  end
  return plan
end

local function nameList(list)
  local names = {}
  for i, m in ipairs(list) do
    if i > 10 then
      names[#names + 1] = string.format(L["and %d more"], #list - 10)
      break
    end
    names[#names + 1] = (m.macro or m).name
  end
  return table.concat(names, ", ")
end

ns.NameList = nameList -- 1.3: the undo report names macros the same way

-- The lines that tell the player what a plan did.
function ns.Report(plan)
  local lines = {}
  local made = #plan.create
  if made == 1 then
    lines[#lines + 1] = L["Created 1 macro."]
  else
    lines[#lines + 1] = string.format(L["Created %d macros."], made)
  end
  if plan.replaced and #plan.replaced > 0 then
    lines[#lines + 1] = string.format(L["Changed to the set's text and icon: %s."], nameList(plan.replaced))
  end
  if #plan.same > 0 then
    lines[#lines + 1] = string.format(L["Already there: %s."], nameList(plan.same))
  end
  if #plan.clash > 0 then
    lines[#lines + 1] = string.format(L["Skipped, a different macro with this name exists (rename one to keep both): %s."], nameList(plan.clash))
  end
  if #plan.full > 0 then
    lines[#lines + 1] = string.format(L["No free macro slot left for: %s."], nameList(plan.full))
  end
  if #plan.bad > 0 then
    lines[#lines + 1] = string.format(L["Not valid: %s (%s)."], nameList(plan.bad), plan.bad[1].why)
  end
  if plan.failed and #plan.failed > 0 then
    lines[#lines + 1] = string.format(L["The game refused: %s."], nameList(plan.failed))
  end
  return lines
end

-- Copy of a macro list as plain tables for the saved backup.
function ns.CopyList(list, scope)
  local out = {}
  for _, m in ipairs(list or {}) do
    out[#out + 1] = { scope = scope or m.scope, name = m.name, icon = m.icon, body = m.body }
  end
  return out
end

-- ── named sets (1.2) ──────────────────────────────────────────────────────────────────────────
--
-- db.sets = { { name = "raid", at = t, by = "Name-Realm", macros = { macro, ... } }, ... } in the order
-- they were first saved. Names are compared without regard to capitals and keep the capitals they were
-- typed with. A set is only replaced or deleted with the word confirm; loading a set creates its
-- missing macros like a restore and changes an existing macro only with confirm (see ns.Create).

ns.MAX_SETS = 20
ns.MAX_SET_NAME = 20
ns.CONFIRM = "confirm"

-- The position of a set (any capitals), or nil.
function ns.FindSet(sets, name)
  if type(name) ~= "string" or type(sets) ~= "table" then return nil end
  name = name:lower()
  for i, s in ipairs(sets) do
    if s.name:lower() == name then return i end
  end
  return nil
end

-- Whether a set name can be used: one word of 1 to MAX_SET_NAME characters, no | or \, not "confirm".
function ns.GoodSetName(name)
  if type(name) ~= "string" or name == "" or ns.Length(name) > ns.MAX_SET_NAME then return false end
  if name:find("[%s|\\]") or name:lower() == ns.CONFIRM then return false end
  return true
end

-- Makes db.sets usable from whatever was saved: 1.0 and 1.1 have no sets, broken entries and names
-- given twice are dropped, broken macros inside a set stay (a load names them as not valid).
function ns.CleanSets(sets)
  local out = {}
  if type(sets) ~= "table" then return out end
  for _, s in ipairs(sets) do
    if type(s) == "table" and ns.GoodSetName(s.name) and type(s.macros) == "table" and not ns.FindSet(out, s.name) then
      local macros = {}
      for _, m in ipairs(s.macros) do
        if type(m) == "table" then macros[#macros + 1] = m end
      end
      if #macros > 0 then
        out[#out + 1] = { name = s.name, at = type(s.at) == "number" and s.at or nil,
          by = type(s.by) == "string" and s.by or nil, macros = macros }
      end
    end
  end
  return out
end

-- Saves macros as a set. → "saved", "replaced", "bad" (name), "empty" (no macros), "full" (MAX_SETS),
-- or "exists" (a set of this name and no confirm); the set (as saved, or the existing one) comes second.
function ns.SaveSet(sets, name, macros, at, by, confirm)
  if not ns.GoodSetName(name) then return "bad" end
  if type(macros) ~= "table" or #macros == 0 then return "empty" end
  local i = ns.FindSet(sets, name)
  if i and not confirm then return "exists", sets[i] end
  if not i and #sets >= ns.MAX_SETS then return "full" end
  local set = { name = i and sets[i].name or name, at = at, by = by, macros = ns.CopyList(macros) }
  if i then
    sets[i] = set
    return "replaced", set
  end
  sets[#sets + 1] = set
  return "saved", set
end

-- Deletes a set, only with confirm. Never touches a macro of the game.
-- → "deleted", "unknown" or "confirm"; the set comes second.
function ns.DeleteSet(sets, name, confirm)
  local i = ns.FindSet(sets, name)
  if not i then return "unknown" end
  local set = sets[i]
  if not confirm then return "confirm", set end
  table.remove(sets, i)
  return "deleted", set
end

-- "raid confirm" → "raid", true. "raid" → "raid", false. "" → nil. More words → nil, false, "extra".
function ns.SplitName(text)
  local words = {}
  for w in (type(text) == "string" and text or ""):gmatch("%S+") do words[#words + 1] = w end
  if #words == 0 then return nil, false end
  local confirm = #words == 2 and words[2]:lower() == ns.CONFIRM
  if #words > 2 or (#words == 2 and not confirm) then return nil, false, "extra" end
  return words[1], confirm
end

-- ── undo (1.3) ────────────────────────────────────────────────────────────────────────────────
--
-- Before Macro Shelf changes anything it notes what was there, so /macroshelf undo can take it back.
-- db.undo = { ["Name-Realm"] = { entry, ... } }, oldest first, at most MAX_UNDO entries per character
-- (character macros and the character backup belong to one character, so each keeps its own list).
-- entry = { action = "import" | "restore" | "load" | "backup" | "save" | "delset", set = "raid" (sets only),
--           at = t, items = { item, ... } }
-- item, one thing that was written, with what was there before and what Macro Shelf left there:
--   { what = "macro", scope = "account" | "character", name = "Pull", before = nil (created) or { icon, body },
--     after = { body } }                                     read back from the game after the change
--   { what = "backup", place = "account" | "Name-Realm", before = backup or nil, after = backup or nil }
--   { what = "set", name = "raid", index = n, before = set or nil, after = set or nil }
-- An undo only writes "before" back when the target still holds exactly "after"; anything changed or
-- removed since is left alone and named. That check is also why the list may stay across reloads.

ns.MAX_UNDO = 10

-- A deep copy of plain saved data.
function ns.Copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = ns.Copy(v) end
  return out
end

-- Whether two pieces of plain saved data hold the same (nil equals only nil).
function ns.Same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do
    if not ns.Same(v, b[k]) then return false end
  end
  for k in pairs(b) do
    if a[k] == nil then return false end
  end
  return true
end

-- Adds an entry on top; the oldest falls off beyond MAX_UNDO. An entry without items is not kept.
function ns.Push(stack, entry)
  if type(entry) ~= "table" or type(entry.items) ~= "table" or #entry.items == 0 then return false end
  stack[#stack + 1] = entry
  while #stack > ns.MAX_UNDO do table.remove(stack, 1) end
  return true
end

local ACTIONS = { import = true, restore = true, load = true, backup = true, save = true, delset = true }

local function goodItem(item)
  if type(item) ~= "table" then return false end
  if item.what == "macro" then
    return (item.scope == "account" or item.scope == "character") and type(item.name) == "string"
      and type(item.after) == "table" and type(item.after.body) == "string"
      and (item.before == nil or (type(item.before) == "table" and type(item.before.body) == "string"))
  elseif item.what == "backup" then
    return type(item.place) == "string" and (item.before == nil or type(item.before) == "table")
      and (item.after == nil or type(item.after) == "table")
  elseif item.what == "set" then
    return type(item.name) == "string" and (item.before == nil or type(item.before) == "table")
      and (item.after == nil or type(item.after) == "table")
  end
  return false
end

-- Makes db.undo usable from whatever was saved: 1.2 and older have none, broken entries are dropped.
function ns.CleanUndo(undo)
  local out = {}
  if type(undo) ~= "table" then return out end
  for key, stack in pairs(undo) do
    if type(key) == "string" and type(stack) == "table" then
      local list = {}
      for _, entry in ipairs(stack) do
        if type(entry) == "table" and ACTIONS[entry.action] and type(entry.items) == "table" then
          local items = {}
          for _, item in ipairs(entry.items) do
            if goodItem(item) then items[#items + 1] = item end
          end
          if #items > 0 then
            list[#list + 1] = { action = entry.action, set = type(entry.set) == "string" and entry.set or nil,
              at = type(entry.at) == "number" and entry.at or nil, items = items }
          end
        end
      end
      while #list > ns.MAX_UNDO do table.remove(list, 1) end
      if #list > 0 then out[key] = list end
    end
  end
  return out
end

-- Whether an entry changes macros of the game (its undo then needs the macro functions, not in combat).
function ns.TouchesMacros(entry)
  for _, item in ipairs(entry.items) do
    if item.what == "macro" then return true end
  end
  return false
end

-- What an entry did, for the undo report: "import", "load set raid".
function ns.ActionLabel(entry)
  local set = (entry.set or "?"):gsub("|", "||")
  if entry.action == "import" then return L["import"] end
  if entry.action == "restore" then return L["restore"] end
  if entry.action == "backup" then return L["backup"] end
  if entry.action == "load" then return string.format(L["load set %s"], set) end
  if entry.action == "save" then return string.format(L["save set %s"], set) end
  return string.format(L["delete set %s"], set)
end
