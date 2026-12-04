local _, ns = ...
local L = ns.L

-- 1.3: /macroshelf undo takes back the newest noted action of this character (see Core.lua for the
-- list). Every step first checks that the target still holds exactly what Macro Shelf left there;
-- anything changed or removed since is left alone and named. Steps on macros need the game's macro
-- functions, so an action that touched macros is not undone in combat. A step the game refuses
-- stays on the list for the next try; everything else of the action is taken off.

local function undoMacro(item, out)
  local index, now = ns.FindMacro(item.scope, item.name)
  if not index or now.body ~= item.after.body then
    out.changed[#out.changed + 1] = item
    return true
  end
  local ok
  if item.before == nil then
    ok = DeleteMacro ~= nil and pcall(DeleteMacro, index)
  else
    ok = EditMacro ~= nil and pcall(EditMacro, index, item.name,
      ns.CleanIcon(item.before.icon) or ns.DEFAULT_ICON, item.before.body)
  end
  if not ok then
    out.failed[#out.failed + 1] = item
    return false
  end
  local list = item.before == nil and out.deleted or out.putBack
  list[#list + 1] = item
  return true
end

local function undoBackup(item, out)
  local mine = item.place == "account"
  local current = mine and ns.db.account or ns.db.chars[item.place]
  if not ns.Same(current, item.after) then
    out.lines[#out.lines + 1] = mine and L["The account backup was changed since, so it was left as it is."]
      or L["The character backup was changed since, so it was left as it is."]
    return true
  end
  if mine then ns.db.account = ns.Copy(item.before) else ns.db.chars[item.place] = ns.Copy(item.before) end
  out.lines[#out.lines + 1] = mine and L["Account backup put back as it was."] or L["Character backup put back as it was."]
  return true
end

local function undoSet(item, out)
  local sets = ns.db.sets
  local i = ns.FindSet(sets, item.name)
  local name = item.name:gsub("|", "||")
  local free = item.before == nil or i or #sets < ns.MAX_SETS
  if not ns.Same(i and sets[i], item.after) or not free then
    out.lines[#out.lines + 1] = string.format(L["Set %s was changed since, so it was left as it is."], name)
    return true
  end
  if item.before == nil then
    table.remove(sets, i)
  elseif i then
    sets[i] = ns.Copy(item.before)
  else
    local at = type(item.index) == "number" and item.index or #sets + 1
    table.insert(sets, math.max(1, math.min(at, #sets + 1)), ns.Copy(item.before))
  end
  out.lines[#out.lines + 1] = string.format(L["Set %s is as it was before."], name)
  return true
end

local STEPS = { macro = undoMacro, backup = undoBackup, set = undoSet }

local function when(at)
  return at and date(L["%Y-%m-%d %H:%M"], at) or "?"
end

-- /macroshelf undo: the report lines.
function ns.Undo()
  local key = ns.CharKey()
  local stack = ns.UndoStack()
  local entry = stack[#stack]
  if not entry then return { L["There is nothing to undo."] } end
  if ns.TouchesMacros(entry) then
    if InCombatLockdown and InCombatLockdown() then
      return { L["Undo is refused in combat, macros cannot be changed there. Try again after the fight."] }
    end
    if not ns.CanRead() then return { L["This game client does not let addons change macros."] } end
  end
  local out = { lines = {}, deleted = {}, putBack = {}, changed = {}, failed = {} }
  local keep = {}
  for i = #entry.items, 1, -1 do -- newest change first
    local item = entry.items[i]
    if not STEPS[item.what](item, out) then table.insert(keep, 1, item) end
  end
  local lines = { string.format(L["Undo: %s."], ns.ActionLabel(entry)) }
  if #out.deleted > 0 then lines[#lines + 1] = string.format(L["Deleted again: %s."], ns.NameList(out.deleted)) end
  if #out.putBack > 0 then lines[#lines + 1] = string.format(L["Text and icon put back: %s."], ns.NameList(out.putBack)) end
  for _, line in ipairs(out.lines) do lines[#lines + 1] = line end
  if #out.changed > 0 then
    lines[#lines + 1] = string.format(L["Left as it is, changed or removed since: %s."], ns.NameList(out.changed))
  end
  if #out.failed > 0 then lines[#lines + 1] = string.format(L["The game refused: %s."], ns.NameList(out.failed)) end
  if #keep > 0 then
    entry.items = keep -- the refused steps stay for the next try
  else
    table.remove(stack)
  end
  if #stack == 0 then ns.db.undo[key] = nil end
  local nextEntry = stack[#stack]
  if nextEntry then
    lines[#lines + 1] = string.format(L["Next undo: %s from %s."], ns.ActionLabel(nextEntry), when(nextEntry.at))
  else
    lines[#lines + 1] = L["Nothing more to undo."]
  end
  return lines
end
