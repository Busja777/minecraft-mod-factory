local _, ns = ...
local L = ns.L

-- /lw add, /lw remove, /lw list, /lw sound and /lw help; since 1.2 the lists: /lw lists, /lw new,
-- /lw use, /lw rename and /lw dellist; since 1.3 /lw source.

local function help()
  ns.Print(L["/lw add <item> puts an item on your wish list (shift-click the item into the chat line, or type its item ID), /lw remove <item or number> takes it off, /lw list shows the list, /lw sound on or off switches the alert sound."])
  ns.Print(L["Several lists: /lw new <name> starts one, /lw use <name> switches to it, /lw add <name> <item> adds to a chosen list, /lw lists shows them all, /lw rename <name> <new name> and /lw dellist <name> change them."])
  ns.Print(L["/lw source <item or number> <text> notes where an item drops, for example Mythic+ Ara-Kara or a vendor, /lw source <item or number> clear removes the note."])
end

local function badName()
  ns.Print(string.format(L["A list name is one word of up to %d characters, not only digits."], ns.MAX_NAME))
end

local function unknownList(name)
  ns.Print(string.format(L["There is no wish list called %s. /lw lists shows yours."], name))
end

local function nowUsing()
  ns.Print(string.format(L["New items now go on wish list %s."], ns.db.active))
end

-- The list a command means: a list name in front of the rest, else the list in use.
-- → list, rest; nil when the first word names no list although an item follows (already reported).
local function target(rest)
  local list, after, unknown = ns.SplitTarget(ns.db.lists, rest)
  if unknown and #ns.ParseItems(after) > 0 then
    unknownList(unknown)
    return nil
  end
  return list or ns.db.active, after
end

local function add(rest)
  local list, after = target(rest)
  if not list then return end
  local items = ns.ParseItems(after)
  if #items == 0 then
    ns.Print(L["Shift-click an item into the chat line after /lw add, or type its item ID: /lw add 19019."])
    return
  end
  for _, item in ipairs(items) do
    local name, link = ns.ItemInfo(item.id)
    local result, w = ns.AddWish(ns.db.wishes, item.id, name, item.link or link, ns.Read(time) or 0, list)
    if result == "full" then
      ns.Print(string.format(L["Your wish list is full (%d items). Remove one with /lw remove first."], ns.MAX_WISHES))
      return
    elseif result == "known" then
      ns.Print(ns.WithList(ns.db, w, string.format(L["%s is already on your wish list."], ns.WishText(w))))
    elseif result == "moved" then
      ns.Print(string.format(L["%s is now on wish list %s."], ns.WishText(w), list))
    elseif w.name or w.link or not ns.RequestItem(item.id) then
      ns.Print(ns.WithList(ns.db, w, string.format(L["Added to your wish list: %s"], ns.WishText(w))))
    end
    -- otherwise reported once the game has loaded the item, and taken off again if it does not exist
  end
end

local function remove(rest)
  local list, after = target(rest)
  if not list then return end
  local found = ns.FindWishes(ns.db.wishes, after, ns.ListWishes(ns.db, list))
  if #found == 0 then
    ns.Print(L["That item is not on your wish list. See /lw list for the numbers."])
    return
  end
  for _, w in ipairs(found) do
    ns.db.wishes[w.id] = nil
    ns.Print(ns.WithList(ns.db, w, string.format(L["Removed from your wish list: %s"], ns.WishText(w))))
  end
end

local function list(rest)
  local name, _, unknown = ns.SplitTarget(ns.db.lists, rest)
  if unknown then return unknownList(unknown) end
  name = name or ns.db.active
  local rows = ns.Sorted(ns.ListWishes(ns.db, name))
  local several = #ns.db.lists > 1
  if #rows == 0 then
    if several then
      ns.Print(string.format(L["Wish list %s is empty. Add an item with /lw add and shift-click it into the chat line."], name))
    else
      ns.Print(L["Your wish list is empty. Add an item with /lw add and shift-click it into the chat line."])
    end
    return
  end
  local now = ns.Read(time) or 0
  if several then
    ns.Print(string.format(L["Wish list %s (%d items):"], name, #rows))
  else
    ns.Print(string.format(L["Your wish list (%d items):"], #rows))
  end
  for i, w in ipairs(rows) do ns.Print(ns.ListText(i, w, now)) end
end

local function lists()
  ns.Print(L["Your wish lists:"])
  for i = 1, #ns.db.lists do ns.Print(ns.ListsLine(ns.db, i)) end
end

local function new(rest)
  local name = strtrim(rest)
  local result = ns.NewList(ns.db, name)
  if result == "added" then
    ns.db.active = name
    nowUsing()
  elseif result == "full" then
    ns.Print(string.format(L["You have %d wish lists, the most there can be. Delete one with /lw dellist first."], ns.MAX_LISTS))
  elseif result == "taken" then
    ns.Print(string.format(L["There is already a wish list called %s."], name))
  else
    badName()
  end
end

local function use(rest)
  local name = strtrim(rest)
  if name == "" then return lists() end
  local i = ns.FindList(ns.db.lists, name)
  if not i then return unknownList(name) end
  ns.db.active = ns.db.lists[i]
  nowUsing()
end

local function rename(rest)
  local old, new = strtrim(rest):match("^(%S+)%s+(.-)$")
  if not old then old, new = ns.db.active, strtrim(rest) end -- one word: the list in use gets it
  if new == "" then
    ns.Print(L["Use /lw rename <name> <new name>."])
    return
  end
  local result, was = ns.RenameList(ns.db, old, new)
  if result == "renamed" then
    ns.Print(string.format(L["Wish list %s is now called %s."], was, new))
  elseif result == "unknown" then
    unknownList(old)
  elseif result == "taken" then
    ns.Print(string.format(L["There is already a wish list called %s."], new))
  else
    badName()
  end
end

local function dellist(rest)
  local name, word = strtrim(rest):match("^(%S*)%s*(.-)$")
  if name == "" then
    ns.Print(L["Use /lw dellist <name>."])
    return
  end
  local wasActive = ns.FindList(ns.db.lists, name) == ns.FindList(ns.db.lists, ns.db.active)
  local result, info = ns.DeleteList(ns.db, name, word:lower() == "confirm")
  if result == "deleted" then
    ns.Print(string.format(L["Deleted wish list %s."], info))
    if wasActive then nowUsing() end
  elseif result == "items" then
    local saved = ns.db.lists[ns.FindList(ns.db.lists, name)]
    ns.Print(string.format(L["Wish list %s still holds %d items. /lw dellist %s confirm deletes it together with them."], saved, info, saved))
  elseif result == "last" then
    ns.Print(L["Your only wish list cannot be deleted. Give it another name with /lw rename instead."])
  else
    unknownList(name)
  end
end

-- /lw source [list] <item or number> [text | clear]: notes, shows or clears where a wish drops.
local function source(rest)
  local list, after = target(rest)
  if not list then return end
  local item, text = ns.SplitItem(after)
  if item == "" or #ns.ParseItems(item) == 0 then
    ns.Print(L["/lw source <item or number> <text> notes where an item drops, for example Mythic+ Ara-Kara or a vendor, /lw source <item or number> clear removes the note."])
    return
  end
  local w = ns.FindWishes(ns.db.wishes, item, ns.ListWishes(ns.db, list))[1]
  if not w then
    ns.Print(L["That item is not on your wish list. See /lw list for the numbers."])
    return
  end
  if text == "" then -- show what is noted
    if w.source then
      ns.Print(string.format(L["Source of %s: %s"], ns.WishText(w), w.source))
    else
      ns.Print(string.format(L["No source noted for %s. Add one with /lw source and the item or its number, then the text."], ns.WishText(w)))
    end
    return
  end
  if text:lower() == "clear" then text = "" end
  local result = ns.SetSource(w, text)
  if result == "set" then
    ns.Print(string.format(L["Source of %s: %s"], ns.WishText(w), w.source))
  elseif result == "cleared" then
    ns.Print(string.format(L["Source of %s cleared."], ns.WishText(w)))
  else
    ns.Print(string.format(L["A source note is up to %d characters."], ns.MAX_SOURCE))
  end
end

local function sound(rest)
  local word = strtrim(rest):lower()
  if word == "on" then
    ns.db.settings.sound = true
    ns.Print(L["An alert sound plays when a wished item shows up."])
  elseif word == "off" then
    ns.db.settings.sound = false
    ns.Print(L["No sound, only the chat line."])
  else
    ns.Print(L["Use /lw sound on or /lw sound off."])
  end
end

SLASH_LOOTWISHES1 = "/lootwishes"
SLASH_LOOTWISHES2 = "/lw"
SlashCmdList.LOOTWISHES = function(msg)
  if not ns.db then return end
  msg = msg or ""
  local cmd, rest = strtrim(msg):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "add" then
    add(rest)
  elseif cmd == "remove" or cmd == "rem" or cmd == "del" then
    remove(rest)
  elseif cmd == "list" or cmd == "" then
    list(rest)
    if cmd == "" then help() end
  elseif cmd == "lists" then
    lists()
  elseif cmd == "new" then
    new(rest)
  elseif cmd == "use" then
    use(rest)
  elseif cmd == "rename" then
    rename(rest)
  elseif cmd == "dellist" then
    dellist(rest)
  elseif cmd == "source" or cmd == "src" then
    source(rest)
  elseif cmd == "sound" then
    sound(rest)
  elseif msg:find("|Hitem:", 1, true) then
    add(msg) -- /lw [item] works like /lw add [item]
  else
    help()
  end
end
