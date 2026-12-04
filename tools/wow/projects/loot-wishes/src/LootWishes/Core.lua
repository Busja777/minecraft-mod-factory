local _, ns = ...
local L = ns.L

-- Pure bookkeeping: no frames, no events. Everything here runs outside the game in the tests.
--
-- wishes = { [itemID] = { id = 12345, name = "...", link = "|c...|Hitem:12345:...|h[...]|h|r",
--                         added = t, hits = n, last = t, got = t, list = "raid",
--                         source = "Mythic+ Ara-Kara" } }
-- An item matches by its item ID alone: every difficulty, upgrade level and bonus of it counts.
--
-- Since 1.2 there are several named lists: db.lists = { "main", "raid", ... } in the order they were
-- made, db.active = the list /lw add, /lw list and /lw remove <number> use. Each wish sits on one list
-- (w.list); a wish without a known list (saved by 1.0 or 1.1) belongs to the first list. All wishes stay
-- in the one table db.wishes, so 1.0 and 1.1 data needs no moving and an older version still reads it.
--
-- Since 1.3 a wish can carry the player's own note where it drops (w.source, free text). It is never read
-- from game data. A wish without a note (all wishes saved by 1.0 to 1.2) simply has no source.

ns.MAX_WISHES = 500
ns.MAX_LISTS = 10
ns.MAX_NAME = 20 -- characters of a list name
ns.MAX_SOURCE = 40 -- characters of a source note

-- Game texts of a loot chat line, each with the English text as fallback for a client without it.
-- Lines about the player: "You receive loot: %s." and its kin.
ns.SELF_LOOT = {
  { "LOOT_ITEM_SELF_MULTIPLE", "You receive loot: %sx%d." },
  { "LOOT_ITEM_SELF", "You receive loot: %s." },
  { "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "You receive item: %sx%d." },
  { "LOOT_ITEM_PUSHED_SELF", "You receive item: %s." },
  { "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE", "You receive bonus loot: %sx%d." },
  { "LOOT_ITEM_BONUS_ROLL_SELF", "You receive bonus loot: %s." },
  { "LOOT_ITEM_CREATED_SELF_MULTIPLE", "You create: %sx%d." },
  { "LOOT_ITEM_CREATED_SELF", "You create: %s." },
}
-- Lines about another player: "%s receives loot: %s." and its kin; the name is the capture without a link.
ns.OTHER_LOOT = {
  { "LOOT_ITEM_MULTIPLE", "%s receives loot: %sx%d." },
  { "LOOT_ITEM", "%s receives loot: %s." },
  { "LOOT_ITEM_PUSHED_MULTIPLE", "%s receives item: %sx%d." },
  { "LOOT_ITEM_PUSHED", "%s receives item: %s." },
  { "LOOT_ITEM_BONUS_ROLL_MULTIPLE", "%s receives bonus loot: %sx%d." },
  { "LOOT_ITEM_BONUS_ROLL", "%s receives bonus loot: %s." },
}

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A value read from the game, or nil when it is secret.
function ns.Plain(value)
  if ns.IsSecret(value) then return nil end
  return value
end

-- A text the game has in the player's language (a GlobalStrings constant); the English one otherwise.
function ns.GameText(global, english)
  local text = _G[global]
  if type(text) ~= "string" or text == "" or ns.IsSecret(text) then return english end
  return text
end

-- A format string of the game ("%s receives loot: %s.", also "%1$s") as an anchored Lua pattern.
function ns.FormatPattern(fmt)
  local s = fmt:gsub("%%%d*%$?s", "\1"):gsub("%%%d*%$?d", "\2")
  s = s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  s = s:gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
  return "^" .. s .. "$"
end

-- { self = { patterns }, other = { patterns } } from the game texts above.
function ns.LootPatterns()
  local p = { self = {}, other = {} }
  for _, t in ipairs(ns.SELF_LOOT) do p.self[#p.self + 1] = ns.FormatPattern(ns.GameText(t[1], t[2])) end
  for _, t in ipairs(ns.OTHER_LOOT) do p.other[#p.other + 1] = ns.FormatPattern(ns.GameText(t[1], t[2])) end
  return p
end

-- Who a loot chat line is about: "self", the other player's name, or nil when it is no loot line.
function ns.Looter(text, patterns)
  if type(text) ~= "string" then return nil end
  for _, pattern in ipairs(patterns.self) do
    if text:find(pattern) then return "self" end
  end
  for _, pattern in ipairs(patterns.other) do
    local caps = { text:match(pattern) }
    for _, c in ipairs(caps) do
      if not c:find("|H", 1, true) and not c:match("^%d+$") then return c end
    end
  end
  return nil
end

-- Every item in a text, links first: { { id = 12345, link = "..." or nil } }, each item once.
-- Without a link the text may hold item IDs: "12345", "item:12345" or "item=12345" (as in web addresses).
function ns.ParseItems(text)
  local items, seen = {}, {}
  local function add(id, link)
    id = tonumber(id)
    if not id or id <= 0 or seen[id] then return end
    seen[id] = true
    items[#items + 1] = { id = id, link = link }
  end
  if type(text) ~= "string" then return items end
  if text:find("|Hitem:", 1, true) then
    local links = {}
    for link, id in text:gmatch("(|c[^|]*|Hitem:(%d+)[^|]*|h.-|h|r)") do links[tonumber(id)] = link end
    for id in text:gmatch("|Hitem:(%d+)") do add(id, links[tonumber(id)]) end
    return items
  end
  for word in text:gmatch("%S+") do
    local id = word:match("^item[:=](%d+)") or word:match("[?&/]item=(%d+)") or word:match("^#?(%d+)$")
    if id then add(id) end
  end
  return items
end

-- The item ID of one link, or nil.
function ns.LinkID(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("|Hitem:(%d+)"))
end

-- The item name inside a link: "|c...|Hitem:1|h[Thunderfury]|h|r" -> "Thunderfury".
function ns.LinkName(link)
  if type(link) ~= "string" then return nil end
  return link:match("|h%[(.-)%]|h")
end

function ns.Count(wishes)
  local n = 0
  for _ in pairs(wishes) do n = n + 1 end
  return n
end

-- Adds an item to a list (nil: no list noted). → "added", "known" (already wished on that list; a missing
-- name or link is filled in), "moved" (it was on another list and now sits on this one) or "full".
function ns.AddWish(wishes, id, name, link, now, list)
  local w = wishes[id]
  if w then
    w.name = w.name or name
    w.link = w.link or link
    if list and w.list ~= list then
      w.list = list
      return "moved", w
    end
    return "known", w
  end
  if ns.Count(wishes) >= ns.MAX_WISHES then return "full" end
  w = { id = id, name = name or ns.LinkName(link), link = link, added = now, hits = 0, list = list }
  wishes[id] = w
  return "added", w
end

-- The wish list in the order the items were added.
function ns.Sorted(wishes)
  local list = {}
  for _, w in pairs(wishes) do list[#list + 1] = w end
  table.sort(list, function(a, b)
    local x, y = a.added or 0, b.added or 0
    if x ~= y then return x < y end
    return a.id < b.id
  end)
  return list
end

-- The wishes a /lw remove text means: links and item IDs (on any list), or a position on the list
-- (/lw remove 3) that /lw list shows; inList: the wishes of that list (default: all).
function ns.FindWishes(wishes, text, inList)
  local found = {}
  local list = ns.Sorted(inList or wishes)
  for _, item in ipairs(ns.ParseItems(text)) do
    local w = wishes[item.id]
    if not w and not item.link and item.id <= #list then w = list[item.id] end
    if w then found[#found + 1] = w end
  end
  return found
end

-- The wished items among a list of item IDs, each once.
function ns.Matches(wishes, ids)
  local hits, seen = {}, {}
  for _, id in ipairs(ids) do
    local w = type(id) == "number" and wishes[id]
    if w and not seen[id] then
      seen[id] = true
      hits[#hits + 1] = w
    end
  end
  return hits
end

-- Notes a hit on a wish. kind: "loot", "roll", "got", "other", "merchant".
function ns.Record(w, kind, now)
  w.hits = (w.hits or 0) + 1
  w.last = now
  if kind == "got" then w.got = now end
end

-- How a wish shows in chat: the link of the hit, the saved link, the name or the item ID.
function ns.WishText(w, link)
  if link then return link end
  if w.link then return w.link end
  if w.name then return "[" .. w.name .. "]" end
  return string.format(L["item %d"], w.id)
end

function ns.HitText(kind, text, who)
  if kind == "loot" then return string.format(L["%s is in this loot."], text) end
  if kind == "roll" then return string.format(L["%s is up for a roll."], text) end
  if kind == "got" then return string.format(L["You got %s."], text) end
  if kind == "other" then return string.format(L["%s got %s."], who or "?", text) end
  if kind == "merchant" then return string.format(L["This merchant sells %s."], text) end
  return text
end

function ns.AgoText(seconds)
  if type(seconds) ~= "number" or seconds < 3600 then return L["just now"] end
  local days = math.floor(seconds / 86400)
  if days == 1 then return L["1 day ago"] end
  if days > 1 then return string.format(L["%d days ago"], days) end
  local hours = math.floor(seconds / 3600)
  if hours == 1 then return L["1 hour ago"] end
  return string.format(L["%d hours ago"], hours)
end

-- One line of /lw list: "3. [Thunderfury] (ID 19019) - seen 2 times, last 1 day ago, you got it".
function ns.ListText(i, w, now)
  local text = string.format(L["%d. %s (ID %d)"], i, ns.WishText(w), w.id)
  local hits = w.hits or 0
  if hits == 1 then
    text = text .. string.format(L[" - seen once, %s"], ns.AgoText(now - (w.last or now)))
  elseif hits > 1 then
    text = text .. string.format(L[" - seen %d times, last %s"], hits, ns.AgoText(now - (w.last or now)))
  else
    text = text .. L[" - not seen yet"]
  end
  if w.got then text = text .. L[", you got it"] end
  if w.source then text = text .. string.format(L[" - source: %s"], w.source) end
  return text
end

-- ── several lists (1.2) ───────────────────────────────────────────────────────────────────────

-- The position of a list name in lists (any capitals), or nil.
function ns.FindList(lists, name)
  if type(name) ~= "string" then return nil end
  name = name:lower()
  for i, n in ipairs(lists) do
    if n:lower() == name then return i end
  end
  return nil
end

-- Characters of a text, umlauts counted once.
local function length(text)
  return #(text:gsub("[\128-\191]", ""))
end

-- Whether a list name can be used: nil when it can, else "bad" (not one word of up to MAX_NAME
-- characters, only digits, or characters that would read as an item) or "taken". except: the position
-- of a list that may keep its own name (renaming "raid" to "Raid").
function ns.CheckName(lists, name, except)
  if type(name) ~= "string" or name == "" or length(name) > ns.MAX_NAME then return "bad" end
  if name:find("[%s|:=/#?&%[%]%%]") or name:match("^%d+$") then return "bad" end
  local i = ns.FindList(lists, name)
  if i and i ~= except then return "taken" end
  return nil
end

-- Makes db.lists and db.active usable, from whatever was saved: a missing or broken list table gets the
-- first list firstName, every wish without a known list joins the first list. Nothing is taken away.
function ns.SetupLists(db, firstName)
  local lists = {}
  if type(db.lists) == "table" then
    for _, n in ipairs(db.lists) do
      if type(n) == "string" and n ~= "" and not ns.FindList(lists, n) then lists[#lists + 1] = n end
    end
  end
  if #lists == 0 then lists[1] = firstName end
  db.lists = lists
  local active = ns.FindList(lists, db.active)
  db.active = lists[active or 1]
  for _, w in pairs(db.wishes) do
    local i = ns.FindList(lists, w.list)
    w.list = lists[i or 1]
  end
end

-- The list a wish is on: its own when known, else the first list.
function ns.ListOf(db, w)
  local i = ns.FindList(db.lists, w.list)
  return db.lists[i or 1]
end

-- The wishes on one list, as a table like db.wishes.
function ns.ListWishes(db, name)
  local out = {}
  for id, w in pairs(db.wishes) do
    if ns.ListOf(db, w) == name then out[id] = w end
  end
  return out
end

-- Starts a list. → "added", "full", "bad" or "taken".
function ns.NewList(db, name)
  local problem = ns.CheckName(db.lists, name)
  if problem then return problem end
  if #db.lists >= ns.MAX_LISTS then return "full" end
  db.lists[#db.lists + 1] = name
  return "added"
end

-- Renames a list and moves its wishes along. → "renamed" (and the old name as saved), "unknown", "bad"
-- or "taken".
function ns.RenameList(db, old, new)
  local i = ns.FindList(db.lists, old)
  if not i then return "unknown" end
  local problem = ns.CheckName(db.lists, new, i)
  if problem then return problem end
  old = db.lists[i]
  local moving = ns.ListWishes(db, old)
  db.lists[i] = new
  for _, w in pairs(moving) do w.list = new end
  if db.active == old then db.active = new end
  return "renamed", old
end

-- Deletes a list. A list that still holds items is only deleted with confirm, together with its items.
-- → "deleted" (and the name as saved), "unknown", "last" (the only list stays) or "items" (and the count).
function ns.DeleteList(db, name, confirm)
  local i = ns.FindList(db.lists, name)
  if not i then return "unknown" end
  if #db.lists == 1 then return "last" end
  name = db.lists[i]
  local n = ns.Count(ns.ListWishes(db, name))
  if n > 0 and not confirm then return "items", n end
  for id, w in pairs(ns.ListWishes(db, name)) do db.wishes[id] = nil end
  table.remove(db.lists, i)
  if db.active == name then db.active = db.lists[1] end
  return "deleted", name
end

-- A command text that may start with a list name: "/lw add raid [item]".
-- → the list (as saved) or nil, the rest of the text, and the first word when it looked like a list
-- name but no list has it (nil otherwise).
function ns.SplitTarget(lists, text)
  text = type(text) == "string" and text or ""
  local first, rest = text:match("^%s*(%S+)%s*(.-)%s*$")
  if not first or first:find("|", 1, true) or #ns.ParseItems(first) > 0 then return nil, text, nil end
  local i = ns.FindList(lists, first)
  if i then return lists[i], rest, nil end
  return nil, text, first
end

-- A chat text with the list of the wish behind it, once there is more than one list.
function ns.WithList(db, w, text)
  if #db.lists < 2 then return text end
  return text .. " " .. string.format(L["(list: %s)"], ns.ListOf(db, w))
end

-- One line of /lw lists: "2. raid (3 items) - new items go here".
function ns.ListsLine(db, i)
  local name = db.lists[i]
  local text = string.format(L["%d. %s (%d items)"], i, name, ns.Count(ns.ListWishes(db, name)))
  if name == db.active then text = text .. L[" - new items go here"] end
  return text
end

-- ── where an item drops (1.3) ─────────────────────────────────────────────────────────────────

-- A source note as it is kept: trimmed, inner spaces shortened to one, no control characters and no "|"
-- (it would read as a chat code). → the text, nil when nothing is left, and true when it is longer than
-- MAX_SOURCE characters.
function ns.CleanSource(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("[%c|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
  if text == "" then return nil end
  return text, length(text) > ns.MAX_SOURCE
end

-- Notes or clears the source of a wish. → "set", "cleared" or "long" (nothing changed).
function ns.SetSource(w, text)
  local clean, long = ns.CleanSource(text)
  if not clean then
    w.source = nil
    return "cleared"
  end
  if long then return "long" end
  w.source = clean
  return "set"
end

-- Keeps only usable saved notes: a note that is no text, empty or too long (edited by hand) is dropped.
function ns.SetupSources(db)
  for _, w in pairs(db.wishes) do
    local clean, long = ns.CleanSource(w.source)
    if long then clean = nil end
    w.source = clean
  end
end

-- A chat text with the source of the wish behind it, when one is noted.
function ns.WithSource(w, text)
  if not w.source then return text end
  return text .. " " .. string.format(L["(source: %s)"], w.source)
end

-- The item a /lw source text starts with and the rest: a shift-clicked link (its name may hold spaces) or
-- the first word (an item ID, item:ID, a web address or a position on the list). → item text, rest.
function ns.SplitItem(text)
  text = type(text) == "string" and text or ""
  local item, rest = text:match("^%s*(|c[^|]*|Hitem:%d+[^|]*|h.-|h|r)%s*(.-)%s*$")
  if item then return item, rest end
  item, rest = text:match("^%s*(%S+)%s*(.-)%s*$")
  return item or "", rest or ""
end
