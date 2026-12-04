local _, ns = ...
local L = ns.L

-- Reads the game's macros, keeps the backup in MacroShelfDB and creates macros.
-- MacroShelfDB = { version = 1, account = { at = t, macros = {...} },
--                  chars = { ["Name-Realm"] = { at = t, macros = {...} } } }
--                  sets = { { name = "raid", at = t, by = "Name-Realm", macros = {...} }, ... } }  (1.2)
--                  undo = { ["Name-Realm"] = { entry, ... } }  (1.3, see Core.lua and Undo.lua)
-- Existing macros are never deleted. They are only edited when the player loads a set with confirm,
-- and then only their text and icon. Creating and editing are refused in combat.
-- 1.3: every change made here is noted first (ns.Remember), so /macroshelf undo can take it back.

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Macro Shelf"] .. ":|r " .. msg)
end

function ns.CharKey()
  return (ns.String(UnitName("player")) or "?") .. "-" .. (ns.String(GetRealmName()) or "?")
end

-- 1.3: this character's undo list, oldest first (empty when there is none).
function ns.UndoStack()
  return ns.db.undo[ns.CharKey()] or {}
end

-- 1.3: notes one action with what it wrote; nothing is noted when it wrote nothing.
function ns.Remember(action, set, items)
  local key = ns.CharKey()
  local stack = ns.db.undo[key] or {}
  if ns.Push(stack, { action = action, set = set, at = time(), items = items }) then ns.db.undo[key] = stack end
end

-- Slots per place. The game's constants when it has them, Retail's numbers otherwise.
function ns.Limits()
  local account = ns.Number(MAX_ACCOUNT_MACROS) or ns.FALLBACK_ACCOUNT
  local character = ns.Number(MAX_CHARACTER_MACROS) or ns.FALLBACK_CHARACTER
  return account, character
end

function ns.CanRead()
  return GetNumMacros ~= nil and GetMacroInfo ~= nil
end

-- The player's macros right now: { account = {...}, character = {...} } plus the counts.
function ns.ReadMacros()
  local out = { account = {}, character = {} }
  if not ns.CanRead() then return out, 0, 0 end
  local okCount, numAccount, numCharacter = pcall(GetNumMacros)
  numAccount = okCount and ns.Number(numAccount) or 0
  numCharacter = okCount and ns.Number(numCharacter) or 0
  local maxAccount = ns.Limits()
  local function read(index, scope)
    local ok, name, icon, body = pcall(GetMacroInfo, index)
    name, body = ok and ns.String(name), ok and ns.String(body)
    if not name then return end
    if ns.IsSecret(icon) then icon = nil end
    out[scope][#out[scope] + 1] = { scope = scope, name = name, icon = ns.CleanIcon(icon) or ns.DEFAULT_ICON, body = body or "", index = index }
  end
  for i = 1, numAccount do read(i, "account") end
  for i = maxAccount + 1, maxAccount + numCharacter do read(i, "character") end
  return out, numAccount, numCharacter
end

function ns.FreeSlots(numAccount, numCharacter)
  local maxAccount, maxCharacter = ns.Limits()
  return {
    account = math.max(0, maxAccount - numAccount),
    character = math.max(0, maxCharacter - numCharacter),
  }
end

function ns.CurrentList()
  local now = ns.ReadMacros()
  local list = {}
  for _, scope in ipairs(ns.SCOPES) do
    for _, m in ipairs(now[scope]) do list[#list + 1] = m end
  end
  return list
end

-- Saves the macros of the account and of this character. An empty place never replaces a
-- backup that holds macros (the game may not have loaded them yet). Returns the report lines.
function ns.Backup()
  local now = ns.ReadMacros()
  local at = time()
  local lines = {}
  local key = ns.CharKey()
  local beforeAccount, beforeChar = ns.Copy(ns.db.account), ns.Copy(ns.db.chars[key]) -- 1.3, for undo
  -- 1.1: one whole sentence per place instead of "account"/"character" spliced into one, so each
  -- language can word it its own way (German: allgemeine Makros, Charaktermakros). English is unchanged.
  local function save(old, list, keptText, savedText)
    if #list == 0 and old and #(old.macros or {}) > 0 then
      lines[#lines + 1] = string.format(keptText, #old.macros)
      return old
    end
    lines[#lines + 1] = string.format(savedText, #list)
    return { at = at, macros = ns.CopyList(list) }
  end
  ns.db.account = save(ns.db.account, now.account,
    L["No account macros found right now, the older backup of %d was kept."], L["Saved %d account macros."])
  ns.db.chars[key] = save(ns.db.chars[key], now.character,
    L["No character macros found right now, the older backup of %d was kept."], L["Saved %d character macros."])
  local items = {}
  if not ns.Same(beforeAccount, ns.db.account) then
    items[#items + 1] = { what = "backup", place = "account", before = beforeAccount, after = ns.Copy(ns.db.account) }
  end
  if not ns.Same(beforeChar, ns.db.chars[key]) then
    items[#items + 1] = { what = "backup", place = key, before = beforeChar, after = ns.Copy(ns.db.chars[key]) }
  end
  ns.Remember("backup", nil, items)
  return lines
end

-- The game's index of the one macro with this name in this place, or nil when there is none or more than one.
-- 1.3: the macro itself (with its index) as the second value.
local function indexOf(scope, name, macros)
  local found
  for _, m in ipairs((macros or ns.ReadMacros())[scope]) do
    if m.name == name then
      if found then return nil end
      found = m
    end
  end
  return found and found.index, found
end
ns.FindMacro = indexOf

-- 1.2, only for a set loaded with confirm: gives each existing macro that clashes the text and icon of
-- the macro in the set. Its name and place stay, nothing is deleted. A name that exists twice in the same
-- place is left alone (which one would be meant?), and so is a name given twice in the set.
local function replace(plan, existing, befores)
  local kept, done = {}, { account = {}, character = {} }
  plan.replaced = {}
  for _, m in ipairs(plan.clash) do
    local before, old = 0, nil
    for _, e in ipairs(existing[m.scope]) do
      if e.name == m.name then before, old = before + 1, e end
    end
    local index = EditMacro and before == 1 and not done[m.scope][m.name] and indexOf(m.scope, m.name)
    if index then
      done[m.scope][m.name] = true
      local ok = pcall(EditMacro, index, m.name, ns.CleanIcon(m.icon), m.body)
      if ok then
        plan.replaced[#plan.replaced + 1] = m
        befores[m] = { icon = old.icon, body = old.body } -- 1.3: what undo puts back
      else
        plan.failed[#plan.failed + 1] = m
      end
    else
      kept[#kept + 1] = m
    end
  end
  plan.clash = kept
end

local undoItems
-- 1.3: the undo items of a plan. The text each macro holds now is read back from the game, so an undo
-- compares the game with the game. A macro that cannot be found once by its name is not noted.
undoItems = function(plan, befores)
  local now = ns.ReadMacros()
  local items = {}
  local function add(m, before)
    local _, found = indexOf(m.scope, m.name, now)
    if found then
      items[#items + 1] = { what = "macro", scope = m.scope, name = m.name, before = before, after = { body = found.body } }
    end
  end
  for _, m in ipairs(plan.replaced or {}) do add(m, befores[m]) end
  for _, m in ipairs(plan.create) do add(m, nil) end
  return items
end

-- Creates the given macros where nothing is in the way. nil and a reason when nothing may happen.
-- 1.2: with change = true (a set loaded with confirm) an existing macro of the same name gets the new text.
function ns.Create(macros, change)
  if InCombatLockdown and InCombatLockdown() then
    return nil, L["Macros cannot be created in combat. Try again after the fight."]
  end
  if not CreateMacro or not ns.CanRead() then
    return nil, L["This game client does not let addons create macros."]
  end
  local existing, numAccount, numCharacter = ns.ReadMacros()
  local plan = ns.Plan(macros, existing, ns.FreeSlots(numAccount, numCharacter))
  local made, befores = {}, {}
  plan.failed = {}
  if change then replace(plan, existing, befores) end
  for _, m in ipairs(plan.create) do
    local ok, id = pcall(CreateMacro, m.name, ns.CleanIcon(m.icon), m.body, m.scope == "character")
    if ok and id then made[#made + 1] = m else plan.failed[#plan.failed + 1] = m end
  end
  plan.create = made
  plan.undo = undoItems(plan, befores)
  return plan
end

-- The backed-up macros of the account and of this character.
function ns.BackupList()
  local list = {}
  for _, m in ipairs(ns.db.account and ns.db.account.macros or {}) do
    list[#list + 1] = { scope = "account", name = m.name, icon = m.icon, body = m.body }
  end
  local mine = ns.db.chars[ns.CharKey()]
  for _, m in ipairs(mine and mine.macros or {}) do
    list[#list + 1] = { scope = "character", name = m.name, icon = m.icon, body = m.body }
  end
  return list
end

-- Report lines of a restore or an import.
function ns.Restore()
  local list = ns.BackupList()
  if #list == 0 then return { L["There is no backup yet. Type /macroshelf backup first."] } end
  local plan, why = ns.Create(list)
  if not plan then return { why } end
  ns.Remember("restore", nil, plan.undo)
  return ns.Report(plan)
end

function ns.Import(text)
  local macros, errors = ns.Parse(text)
  if not macros then
    local lines = { L["Nothing was imported:"] }
    for i, e in ipairs(errors) do
      if i > 5 then
        lines[#lines + 1] = string.format(L["and %d more"], #errors - 5)
        break
      end
      lines[#lines + 1] = e
    end
    return lines, false
  end
  local plan, why = ns.Create(macros)
  if not plan then return { why }, false end
  ns.Remember("import", nil, plan.undo)
  return ns.Report(plan), true
end

-- "12 account macros from 2026-11-20 18:00" for the help and the window.
-- 1.1: one text per place, and the date written the way the player's language writes it.
function ns.BackupStatus()
  local function one(b, noneText, fromText)
    if not b or not b.at then return noneText end
    return string.format(fromText, #(b.macros or {}), date(L["%Y-%m-%d %H:%M"], b.at))
  end
  return string.format(L["Backup: %s, %s."],
    one(ns.db.account, L["no account backup"], L["%d account macros from %s"]),
    one(ns.db.chars[ns.CharKey()], L["no character backup"], L["%d character macros from %s"]))
end

-- ── named sets (1.2) ──────────────────────────────────────────────────────────────────────────

local function when(at)
  return at and date(L["%Y-%m-%d %H:%M"], at) or "?"
end

-- /macroshelf sets: one line per set.
function ns.SetLines()
  local sets = ns.db.sets
  if #sets == 0 then return { L["You have no sets yet. /macroshelf save <name> saves your macros as one."] } end
  local lines = { string.format(L["Your sets (%d of %d):"], #sets, ns.MAX_SETS) }
  for _, s in ipairs(sets) do
    lines[#lines + 1] = string.format(L["%s: %d macros from %s"], s.name, #s.macros, when(s.at))
  end
  return lines
end

local function badName()
  return string.format(L["A set name is one word of up to %d characters."], ns.MAX_SET_NAME)
end

local function unknown(name)
  return string.format(L["There is no set called %s. /macroshelf sets shows yours."], (name:gsub("|", "||")))
end

-- /macroshelf save <name> [confirm]: the macros of the account and of this character as a set.
function ns.SaveSetNow(name, confirm)
  if not name then return { L["Give the set a name, for example /macroshelf save raid."] } end
  local at = ns.FindSet(ns.db.sets, name)
  local old = at and ns.Copy(ns.db.sets[at]) -- 1.3, for undo
  local result, set = ns.SaveSet(ns.db.sets, name, ns.CurrentList(), time(), ns.CharKey(), confirm)
  if result == "saved" or result == "replaced" then
    ns.Remember("save", set.name, { { what = "set", name = set.name, index = at or #ns.db.sets,
      before = result == "replaced" and old or nil, after = ns.Copy(set) } })
  end
  if result == "bad" then return { badName() } end
  if result == "empty" then return { L["No macros found right now, so no set was saved."] } end
  if result == "full" then
    return { string.format(L["You already have %d sets. Delete one with /macroshelf delset <name> first."], ns.MAX_SETS) }
  end
  if result == "exists" then
    return { string.format(L["Set %s already holds %d macros from %s. /macroshelf save %s confirm replaces them with your macros now."],
      set.name, #set.macros, when(set.at), set.name) }
  end
  if result == "replaced" then return { string.format(L["Set %s replaced, it now holds %d macros."], set.name, #set.macros) } end
  return { string.format(L["Set %s saved with %d macros."], set.name, #set.macros) }
end

-- /macroshelf load <name> [confirm]: creates the missing macros of a set; with confirm the macros of the
-- same name also get the set's text and icon. Nothing is ever deleted.
function ns.LoadSet(name, confirm)
  if not name then return { L["Name the set to load, for example /macroshelf load raid."] } end
  local i = ns.FindSet(ns.db.sets, name)
  if not i then return { unknown(name) } end
  local set = ns.db.sets[i]
  local plan, why = ns.Create(set.macros, confirm)
  if not plan then return { why } end
  ns.Remember("load", set.name, plan.undo)
  local lines = ns.Report(plan)
  table.insert(lines, 1, string.format(L["Set %s:"], set.name))
  if not confirm and #plan.clash > 0 then
    lines[#lines + 1] = string.format(L["/macroshelf load %s confirm gives these macros the set's text and icon instead. Nothing is deleted."], set.name)
  end
  return lines
end

-- /macroshelf delset <name> [confirm]: forgets a set. The macros in the game stay as they are.
function ns.DeleteSetNow(name, confirm)
  if not name then return { L["Name the set to delete, for example /macroshelf delset raid."] } end
  local at = ns.FindSet(ns.db.sets, name)
  local result, set = ns.DeleteSet(ns.db.sets, name, confirm)
  if result == "deleted" then
    ns.Remember("delset", set.name, { { what = "set", name = set.name, index = at, before = ns.Copy(set), after = nil } })
  end
  if result == "unknown" then return { unknown(name) } end
  if result == "confirm" then
    return { string.format(L["Set %s holds %d macros. /macroshelf delset %s confirm deletes the set, your macros stay."],
      set.name, #set.macros, set.name) }
  end
  return { string.format(L["Set %s deleted. Your macros are unchanged."], set.name) }
end

local function onLogin()
  MacroShelfDB = type(MacroShelfDB) == "table" and MacroShelfDB or {}
  local db = MacroShelfDB
  db.version = 1
  if type(db.chars) ~= "table" then db.chars = {} end
  if db.account ~= nil and type(db.account) ~= "table" then db.account = nil end
  db.sets = ns.CleanSets(db.sets) -- 1.2; 1.0 and 1.1 have none and leave this field alone
  db.undo = ns.CleanUndo(db.undo) -- 1.3; older versions have none and leave this field alone
  ns.db = db
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then onLogin() end
end)
frame:RegisterEvent("PLAYER_LOGIN")
