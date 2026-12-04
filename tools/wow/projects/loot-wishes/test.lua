-- Tests for Loot Wishes, run by tools/wow/client/run.lua.

-- The stand-in client has no items, loot, rolls, merchants, sounds or tooltip data; these are the game
-- functions the addon reads.
local STAND_IN = {
  "C_Item", "GetNumLootItems", "GetLootSlotLink", "GetLootRollItemLink", "GetMerchantNumItems",
  "GetMerchantItemLink", "GetMerchantItemID", "PlaySound", "SOUNDKIT", "TooltipDataProcessor",
  "LOOT_ITEM_SELF", "LOOT_ITEM", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_MULTIPLE",
}
local game

local SECRET = { secret = true }

local function link(id, name, quality)
  return "|cnIQ" .. (quality or 4) .. ":|Hitem:" .. id .. "::::::::80:::::|h[" .. name .. "]|h|r"
end

local SWORD = link(19019, "Thunderfury, Blessed Blade of the Windseeker", 5)
local CLOAK = link(212446, "Silken Cloak")
local BREAD = link(4540, "Tough Hunk of Bread", 1)

-- cache = { [id] = { name, link } } items the client knows; loot = { links }; rolls = { [rollID] = link };
-- merchant = { { id, link } }; missing = { [id] = true } IDs that do not exist.
local function client(g)
  game = { cache = {}, loot = {}, rolls = {}, merchant = {}, missing = {}, sounds = {}, requests = {}, posts = {} }
  for k, v in pairs(g or {}) do game[k] = v end
  game.cache[19019] = game.cache[19019] or { "Thunderfury, Blessed Blade of the Windseeker", SWORD }
  C_Item = {
    GetItemInfo = function(id)
      local c = game.cache[id]
      if not c then return nil end
      return c[1], c[2]
    end,
    RequestLoadItemDataByID = function(id) table.insert(game.requests, id) end,
  }
  GetNumLootItems = function() return game.lootCount or #game.loot end
  GetLootSlotLink = function(slot) return game.loot[slot] end
  GetLootRollItemLink = function(rollID) return game.rolls[rollID] end
  GetMerchantNumItems = function() return #game.merchant end
  GetMerchantItemLink = function(i) return game.merchant[i] and game.merchant[i][2] end
  GetMerchantItemID = function(i) return game.merchant[i] and game.merchant[i][1] end
  SOUNDKIT = { RAID_WARNING = 8959 }
  PlaySound = function(id) table.insert(game.sounds, id) end
  LOOT_ITEM_SELF = "You receive loot: %s."
  LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
  LOOT_ITEM = "%s receives loot: %s."
  LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
  Enum.TooltipDataType = { Item = 0, Unit = 2 }
  TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, fn) table.insert(game.posts, { kind = kind, fn = fn }) end,
  }
end

local function boot(wow, g, saved)
  client(g)
  LootWishesDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "LootWishes")
  wow.fire("PLAYER_LOGIN")
  return ns
end

local function wishes() return LootWishesDB.wishes end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function lastChat(wow) return wow.chat[#wow.chat] or "" end
local function chatSince(wow, from)
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  return table.concat(out, "\n")
end
local function has(text, part) return text:find(part, 1, true) ~= nil end
local P = "|cffffd100Loot Wishes:|r "

-- A fake tooltip; returns its lines.
local function hover(data, itemLink)
  local tip = { lines = {} }
  function tip:AddLine(text) table.insert(self.lines, text) end
  function tip:GetItem() return "x", itemLink end
  for _, post in ipairs(game.posts) do
    if post.kind == Enum.TooltipDataType.Item then post.fn(tip, data) end
  end
  return tip.lines
end

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow)
  wow.slash("/lw")
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw add 4540")
  wow.fire("GET_ITEM_INFO_RECEIVED", 4540, true)
  wow.slash("/lootwishes list")
  wow.slash("/lw sound off")
  game.loot = { SWORD }
  wow.fire("LOOT_READY")
  wow.fire("LOOT_CLOSED")
  game.rolls[1] = SWORD
  wow.fire("START_LOOT_ROLL", 1, 60000)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SWORD .. ".")
  game.merchant = { { 19019, SWORD } }
  wow.fire("MERCHANT_SHOW")
  wow.fire("MERCHANT_CLOSED")
  hover({ id = 19019 })
  wow.slash("/lw remove 1")
  wow.slash("/lw new raid")
  wow.slash("/lw add main " .. CLOAK)
  wow.slash("/lw lists")
  wow.slash("/lw use main")
  wow.slash("/lw rename raid tmog")
  wow.slash("/lw dellist tmog")
  wow.slash("/lw source 1 Mythic+ Ara-Kara")
  wow.slash("/lw source 1")
  wow.slash("/lw source 1 clear")
  local allowed = { LootWishesDB = true, SLASH_LOOTWISHES1 = true, SLASH_LOOTWISHES2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("login creates the saved table with the sound on and keeps what was there", function(wow)
  local saved = { wishes = { [4540] = { id = 4540, name = "Tough Hunk of Bread", added = 1, hits = 2 } }, settings = { sound = false } }
  local ns = boot(wow, nil, saved)
  eq(LootWishesDB.version, 3)
  eq(wishes()[4540].hits, 2)
  eq(LootWishesDB.settings.sound, false, "a saved choice stays")
  eq(ns.db, LootWishesDB)
  boot(wow)
  eq(LootWishesDB.settings.sound, true, "new players get the sound")
  eq(count(wishes()), 0)
end)

test("items in a text: links first, else item IDs, item:ID and web addresses", function(wow)
  local ns = boot(wow)
  local items = ns.ParseItems("/lw add " .. SWORD .. " and " .. CLOAK .. SWORD)
  eq(#items, 2, "each item once")
  eq(items[1].id, 19019); eq(items[1].link, SWORD)
  eq(items[2].id, 212446); eq(items[2].link, CLOAK)
  local old = "|cffa335ee|Hitem:12345::::::::70:::::|h[Old Style]|h|r"
  eq(ns.ParseItems(old)[1].link, old, "classic colour codes")
  items = ns.ParseItems("19019 item:4540 https://www.wowhead.com/item=212446/silken-cloak #7 abc 0")
  eq(#items, 4)
  eq(items[1].id, 19019); eq(items[2].id, 4540); eq(items[3].id, 212446); eq(items[4].id, 7)
  eq(items[1].link, nil)
  eq(#ns.ParseItems("Thunderfury"), 0, "names alone are not items")
  eq(#ns.ParseItems(nil), 0)
  eq(ns.LinkID(CLOAK), 212446)
  eq(ns.LinkName(CLOAK), "Silken Cloak")
  eq(ns.LinkID(SECRET), nil)
end)

test("/lw add with a shift-clicked link puts the item on the list", function(wow)
  boot(wow)
  wow.now = wow.now + 5
  wow.slash("/lw add " .. CLOAK)
  local w = wishes()[212446]
  eq(w.link, CLOAK)
  eq(w.name, "Silken Cloak")
  eq(w.added, wow.now)
  eq(w.hits, 0)
  eq(lastChat(wow), P .. "Added to your wish list: " .. CLOAK)
  wow.slash("/lw add " .. CLOAK)
  eq(lastChat(wow), P .. CLOAK .. " is already on your wish list.")
  eq(count(wishes()), 1)
  wow.slash("/lw " .. SWORD)
  eq(wishes()[19019].link, SWORD, "/lw [item] works without the word add")
  wow.slash("/lw add")
  eq(has(lastChat(wow), "Shift-click an item"), true)
end)

test("/lw add with an item ID: known items at once, unknown ones once the game has loaded them", function(wow)
  boot(wow)
  wow.slash("/lw add 19019")
  eq(wishes()[19019].link, SWORD, "the link comes from the item cache")
  eq(lastChat(wow), P .. "Added to your wish list: " .. SWORD)
  local before = #wow.chat
  wow.slash("/lw add 4540")
  eq(wishes()[4540].name, nil)
  eq(game.requests[1], 4540, "the game is asked to load the item")
  eq(#wow.chat, before, "nothing said yet")
  wow.fire("GET_ITEM_INFO_RECEIVED", 999, true)
  eq(#wow.chat, before, "other items do not matter")
  game.cache[4540] = { "Tough Hunk of Bread", BREAD }
  wow.fire("GET_ITEM_INFO_RECEIVED", 4540, true)
  eq(wishes()[4540].link, BREAD)
  eq(wishes()[4540].name, "Tough Hunk of Bread")
  eq(lastChat(wow), P .. "Added to your wish list: " .. BREAD)
  wow.fire("GET_ITEM_INFO_RECEIVED", 4540, true)
  eq(#wow.chat, before + 1, "reported once")
end)

test("an item ID that does not exist is taken off again", function(wow)
  boot(wow)
  wow.slash("/lw add 99999999")
  eq(wishes()[99999999] ~= nil, true)
  wow.fire("GET_ITEM_INFO_RECEIVED", 99999999, false)
  eq(wishes()[99999999], nil)
  eq(lastChat(wow), P .. "There is no item with the ID 99999999, it was not added.")
end)

test("without the load request the item is added under its ID", function(wow)
  boot(wow)
  C_Item.RequestLoadItemDataByID = nil
  wow.slash("/lw add 4540")
  eq(lastChat(wow), P .. "Added to your wish list: item 4540")
  wow.slash("/lw list")
  eq(lastChat(wow), P .. "1. item 4540 (ID 4540) - not seen yet")
end)

test("/lw remove by link, by item ID and by position; /lw list in the order added", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.now = wow.now + 1
  wow.slash("/lw add " .. CLOAK)
  wow.now = wow.now + 1
  game.cache[4540] = { "Tough Hunk of Bread", BREAD }
  wow.slash("/lw add 4540")
  local from = #wow.chat
  wow.slash("/lw list")
  eq(chatSince(wow, from), table.concat({
    P .. "Your wish list (3 items):",
    P .. "1. " .. SWORD .. " (ID 19019) - not seen yet",
    P .. "2. " .. CLOAK .. " (ID 212446) - not seen yet",
    P .. "3. " .. BREAD .. " (ID 4540) - not seen yet",
  }, "\n"))
  wow.slash("/lw remove 2")
  eq(wishes()[212446], nil, "position 2")
  eq(lastChat(wow), P .. "Removed from your wish list: " .. CLOAK)
  wow.slash("/lw remove " .. SWORD)
  eq(wishes()[19019], nil, "by link")
  wow.slash("/lw remove 4540")
  eq(wishes()[4540], nil, "by item ID")
  wow.slash("/lw remove 4540")
  eq(has(lastChat(wow), "not on your wish list"), true)
  wow.slash("/lw list")
  eq(has(lastChat(wow), "Your wish list is empty"), true)
end)

test("the list holds at most 500 items", function(wow)
  local ns = boot(wow)
  for i = 1, 500 do wishes()[100000 + i] = { id = 100000 + i, added = i, hits = 0 } end
  wow.slash("/lw add " .. SWORD)
  eq(wishes()[19019], nil)
  eq(lastChat(wow), P .. "Your wish list is full (500 items). Remove one with /lw remove first.")
  eq(ns.AddWish(wishes(), 100001, "x", nil, 0), "known", "a known item is not 'full'")
end)

test("a wished item in the loot window is reported once per window, with sound", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  local from = #wow.chat
  local dropped = link(19019, "Thunderfury, Blessed Blade of the Windseeker", 5) .. ""
  game.loot = { BREAD, dropped, CLOAK }
  wow.fire("LOOT_READY")
  wow.fire("LOOT_OPENED")
  wow.fire("LOOT_READY")
  eq(chatSince(wow, from), P .. dropped .. " is in this loot.")
  eq(#game.sounds, 1)
  eq(game.sounds[1], 8959)
  eq(wishes()[19019].hits, 1)
  eq(wishes()[19019].last, wow.now)
  wow.fire("LOOT_CLOSED")
  wow.clock = wow.clock + 10
  wow.fire("LOOT_OPENED")
  eq(wishes()[19019].hits, 2, "a new window reports again")
  eq(#game.sounds, 2)
end)

test("nothing wished, an empty or secret loot window reports nothing", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  local from = #wow.chat
  game.loot = { BREAD, CLOAK }
  wow.fire("LOOT_READY")
  wow.fire("LOOT_CLOSED")
  game.loot = { SECRET }
  wow.fire("LOOT_READY")
  wow.fire("LOOT_CLOSED")
  game.loot, game.lootCount = { SWORD }, SECRET
  wow.fire("LOOT_READY")
  wow.fire("LOOT_CLOSED")
  game.lootCount = nil
  GetLootSlotLink = function() error("not available") end
  wow.fire("LOOT_READY")
  eq(#wow.chat, from)
  eq(#game.sounds, 0)
  eq(wishes()[19019].hits, 0)
end)

test("a loot roll on a wished item is reported once", function(wow)
  boot(wow)
  wow.slash("/lw add " .. CLOAK)
  game.rolls = { [7] = CLOAK, [8] = BREAD }
  wow.fire("START_LOOT_ROLL", 7, 60000)
  wow.fire("START_LOOT_ROLL", 7, 60000)
  wow.fire("START_LOOT_ROLL", 8, 60000)
  wow.fire("START_LOOT_ROLL", SECRET, 60000)
  game.rolls[9] = SECRET
  wow.fire("START_LOOT_ROLL", 9, 60000)
  eq(lastChat(wow), P .. CLOAK .. " is up for a roll.")
  eq(wishes()[212446].hits, 1)
end)

test("loot lines in chat: you got it, or another player got it", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw add " .. CLOAK)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SWORD .. ".", "Yubi")
  eq(lastChat(wow), P .. "You got " .. SWORD .. ".")
  eq(wishes()[19019].got, wow.now)
  wow.fire("CHAT_MSG_LOOT", "Grumbash receives loot: " .. CLOAK .. "x2.", "Grumbash")
  eq(lastChat(wow), P .. "Grumbash got " .. CLOAK .. ".")
  eq(wishes()[212446].got, nil, "another player's loot is not yours")
  eq(wishes()[212446].hits, 1)
  local from = #wow.chat
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. BREAD .. ".")
  wow.fire("CHAT_MSG_LOOT", "Grumbash: 19019 anyone?")
  wow.fire("CHAT_MSG_LOOT", "Someone links " .. SWORD .. " in a strange line")
  wow.fire("CHAT_MSG_LOOT", SECRET)
  eq(#wow.chat, from, "other items, typed numbers, unknown lines and secret lines say nothing")
end)

test("loot lines use the game's own texts, positional ones included, English when missing", function(wow)
  local ns = boot(wow)
  LOOT_ITEM_SELF = "Ihr erhaltet Beute: %s."
  LOOT_ITEM = "%1$s erhält Beute: %2$s."
  LOOT_ITEM_PUSHED_SELF = nil
  local p = ns.LootPatterns()
  eq(ns.Looter("Ihr erhaltet Beute: " .. SWORD .. ".", p), "self")
  eq(ns.Looter("Grumbash-Argent Dawn erhält Beute: " .. SWORD .. ".", p), "Grumbash-Argent Dawn")
  eq(ns.Looter("You receive item: " .. SWORD .. ".", p), "self", "English fallback for a missing text")
  eq(ns.Looter("You receive loot: " .. SWORD .. ".", p), nil, "the client's own text replaces the English one")
  eq(ns.FormatPattern("%s (x) [y]."), "^(.+) %(x%) %[y%]%.$")
  eq(("a (x) [y]."):find(ns.FormatPattern("%s (x) [y].")) ~= nil, true)
  eq(ns.Looter(nil, p), nil)
end)

test("a merchant selling a wished item is reported once per visit, late items too", function(wow)
  boot(wow)
  wow.slash("/lw add " .. BREAD)
  wow.slash("/lw add " .. CLOAK)
  local from = #wow.chat
  game.merchant = { { 117, link(117, "Tough Jerky", 1) }, { 4540, BREAD } }
  wow.fire("MERCHANT_SHOW")
  wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Merchant)
  wow.fire("MERCHANT_UPDATE")
  eq(chatSince(wow, from), P .. "This merchant sells " .. BREAD .. ".")
  game.merchant[3] = { SECRET, CLOAK } -- the ID is secret, the link still tells
  wow.fire("MERCHANT_UPDATE")
  eq(lastChat(wow), P .. "This merchant sells " .. CLOAK .. ".")
  eq(wishes()[4540].hits, 1)
  wow.fire("MERCHANT_CLOSED")
  wow.fire("MERCHANT_UPDATE")
  eq(wishes()[4540].hits, 1, "no merchant open, no scan")
  wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Merchant)
  eq(wishes()[4540].hits, 2, "the next visit reports again")
  wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Merchant)
  wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Banker)
  eq(wishes()[4540].hits, 2, "a bank is no merchant")
end)

test("/lw sound on and off is saved; sounds are spaced out", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw sound off")
  eq(LootWishesDB.settings.sound, false)
  eq(lastChat(wow), P .. "No sound, only the chat line.")
  game.loot = { SWORD }
  wow.fire("LOOT_READY")
  eq(#game.sounds, 0)
  eq(has(lastChat(wow), "is in this loot"), true, "the chat line still comes")
  wow.slash("/lw sound maybe")
  eq(lastChat(wow), P .. "Use /lw sound on or /lw sound off.")
  wow.slash("/lw sound ON")
  eq(LootWishesDB.settings.sound, true)
  wow.fire("LOOT_CLOSED")
  wow.fire("LOOT_READY")
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SWORD .. ".")
  eq(#game.sounds, 1, "two hits within 2 seconds, one sound")
  wow.clock = wow.clock + 3
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SWORD .. ".")
  eq(#game.sounds, 2)
  SOUNDKIT = nil
  wow.clock = wow.clock + 3
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SWORD .. ".")
  eq(#game.sounds, 2, "no sound kit, no sound, no error")
end)

test("the tooltip of a wished item says so", function(wow)
  boot(wow)
  eq(#game.posts, 1)
  eq(game.posts[1].kind, Enum.TooltipDataType.Item)
  wow.slash("/lw add " .. SWORD)
  eq(hover({ id = 19019 })[1], "On your wish list")
  eq(#hover({ id = 4540 }), 0)
  eq(hover({}, SWORD)[1], "On your wish list", "the link of the tooltip when the data has no ID")
  eq(#hover({ id = SECRET }, nil), 0)
  eq(#hover(nil, nil), 0)
end)

test("/lw list shows hits, when and whether you got it", function(wow)
  local ns = boot(wow)
  local w = { id = 19019, link = SWORD, hits = 0 }
  eq(ns.ListText(1, w, 0), "1. " .. SWORD .. " (ID 19019) - not seen yet")
  ns.Record(w, "loot", 1000)
  eq(ns.ListText(1, w, 1000 + 60), "1. " .. SWORD .. " (ID 19019) - seen once, just now")
  ns.Record(w, "merchant", 1000)
  eq(ns.ListText(2, w, 1000 + 2 * 3600), "2. " .. SWORD .. " (ID 19019) - seen 2 times, last 2 hours ago")
  ns.Record(w, "got", 1000)
  eq(w.got, 1000)
  eq(ns.ListText(2, w, 1000 + 86400), "2. " .. SWORD .. " (ID 19019) - seen 3 times, last 1 day ago, you got it")
  eq(ns.AgoText(5 * 86400), "5 days ago")
  eq(ns.AgoText(3600), "1 hour ago")
  eq(ns.WishText({ id = 5, name = "Bread" }), "[Bread]")
  eq(ns.WishText({ id = 5 }), "item 5")
end)

test("help, unknown commands and commands before login", function(wow)
  client()
  LootWishesDB = nil
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/lw add " .. SWORD)
  eq(#wow.chat, 0, "nothing before login")
  wow.fire("LOOT_READY")
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SWORD .. ".")
  wow.fire("MERCHANT_SHOW")
  eq(#wow.chat, 0)
  wow.fire("PLAYER_LOGIN")
  wow.slash("/lw what")
  eq(has(wow.chat[#wow.chat - 2], "/lw add <item>"), true)
  wow.slash("/lw")
  eq(has(wow.chat[#wow.chat - 3], "Your wish list is empty"), true)
  eq(has(wow.chat[#wow.chat - 2], "/lw add <item>"), true, "/lw alone shows the list and the help")
  eq(has(wow.chat[#wow.chat - 1], "/lw new <name>"), true, "and the help for several lists")
  eq(has(lastChat(wow), "/lw source <item or number>"), true, "and the help for source notes")
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- A German client: its language and its own loot lines (deDE GlobalStrings of 12.1.5).
local function germanClient(wow)
  wow.locale = "deDE"
end
local function germanLootLines()
  LOOT_ITEM_SELF = "Ihr erhaltet Beute: %s"
  LOOT_ITEM_SELF_MULTIPLE = "Ihr erhaltet Beute: %sx%d"
  LOOT_ITEM = "%s bekommt Beute: %s."
  LOOT_ITEM_MULTIPLE = "%s erhält Beute: %sx%d."
end
local GP = "|cffffd100Loot Wishes:|r "

test("German client: adding, listing and removing wishes in German", function(wow)
  germanClient(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  eq(lastChat(wow), GP .. "Auf deine Wunschliste gesetzt: " .. SWORD)
  wow.slash("/lw add " .. SWORD)
  eq(lastChat(wow), GP .. SWORD .. " steht schon auf deiner Wunschliste.")
  C_Item.RequestLoadItemDataByID = nil
  wow.now = wow.now + 1
  wow.slash("/lw add 4540")
  eq(lastChat(wow), GP .. "Auf deine Wunschliste gesetzt: Gegenstand 4540")
  wow.slash("/lw add")
  eq(lastChat(wow), GP .. "Umschalt-klicke einen Gegenstand hinter /lw add in die Chateingabe oder gib seine Gegenstands-ID ein: /lw add 19019.")
  local from = #wow.chat
  wow.slash("/lw list")
  eq(chatSince(wow, from), table.concat({
    GP .. "Deine Wunschliste (2 Gegenstände):",
    GP .. "1. " .. SWORD .. " (ID 19019) - noch nicht gesehen",
    GP .. "2. Gegenstand 4540 (ID 4540) - noch nicht gesehen",
  }, "\n"))
  wow.slash("/lw remove 2")
  eq(lastChat(wow), GP .. "Von deiner Wunschliste genommen: Gegenstand 4540")
  wow.slash("/lw remove 2")
  eq(lastChat(wow), GP .. "Dieser Gegenstand steht nicht auf deiner Wunschliste. Die Nummern zeigt /lw list.")
  wow.slash("/lw remove 1")
  wow.slash("/lw list")
  eq(lastChat(wow), GP .. "Deine Wunschliste ist leer. Füge einen Gegenstand mit /lw add hinzu und umschalt-klicke ihn in die Chateingabe.")
  for i = 1, 500 do wishes()[100000 + i] = { id = 100000 + i, added = i, hits = 0 } end
  wow.slash("/lw add " .. CLOAK)
  eq(lastChat(wow), GP .. "Deine Wunschliste ist voll (500 Gegenstände). Nimm zuerst einen mit /lw remove herunter.")
end)

test("German client: hits in the loot window, rolls, German loot lines and at the merchant", function(wow)
  germanClient(wow)
  boot(wow)
  germanLootLines()
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw add " .. CLOAK)
  game.loot = { SWORD }
  wow.fire("LOOT_READY")
  eq(lastChat(wow), GP .. SWORD .. " ist in dieser Beute.")
  game.rolls[3] = CLOAK
  wow.fire("START_LOOT_ROLL", 3, 60000)
  eq(lastChat(wow), GP .. "Um " .. CLOAK .. " wird gewürfelt.")
  wow.fire("CHAT_MSG_LOOT", "Ihr erhaltet Beute: " .. SWORD)
  eq(lastChat(wow), GP .. "Du hast " .. SWORD .. " bekommen.", "the German client's own loot line")
  eq(wishes()[19019].got, wow.now)
  wow.fire("CHAT_MSG_LOOT", "Grumbash bekommt Beute: " .. CLOAK .. ".")
  eq(lastChat(wow), GP .. "Grumbash hat " .. CLOAK .. " bekommen.")
  wow.fire("CHAT_MSG_LOOT", "Grumbash erhält Beute: " .. CLOAK .. "x2.")
  eq(lastChat(wow), GP .. "Grumbash hat " .. CLOAK .. " bekommen.", "the German line with a count")
  eq(wishes()[212446].got, nil)
  game.merchant = { { 212446, CLOAK } }
  wow.fire("MERCHANT_SHOW")
  eq(lastChat(wow), GP .. "Dieser Händler verkauft " .. CLOAK .. ".")
  wow.slash("/lw sound off")
  eq(lastChat(wow), GP .. "Kein Ton, nur die Zeile im Chat.")
  wow.slash("/lw sound aus")
  eq(lastChat(wow), GP .. "Nutze /lw sound on oder /lw sound off.", "German command words are not commands")
  eq(LootWishesDB.settings.sound, false)
  wow.slash("/lw sound on")
  eq(lastChat(wow), GP .. "Ein Alarmton erklingt, wenn ein gewünschter Gegenstand auftaucht.")
  eq(hover({ id = 19019 })[1], "Auf deiner Wunschliste")
end)

test("German client: the list with hits and times, unknown IDs and the help", function(wow)
  germanClient(wow)
  local ns = boot(wow)
  local w = { id = 19019, link = SWORD, hits = 0 }
  ns.Record(w, "loot", 1000)
  eq(ns.ListText(1, w, 1000 + 60), "1. " .. SWORD .. " (ID 19019) - einmal gesehen, gerade eben")
  ns.Record(w, "merchant", 1000)
  eq(ns.ListText(1, w, 1000 + 3600), "1. " .. SWORD .. " (ID 19019) - 2-mal gesehen, zuletzt vor 1 Stunde")
  eq(ns.ListText(1, w, 1000 + 5 * 3600), "1. " .. SWORD .. " (ID 19019) - 2-mal gesehen, zuletzt vor 5 Stunden")
  ns.Record(w, "got", 1000)
  eq(ns.ListText(1, w, 1000 + 86400), "1. " .. SWORD .. " (ID 19019) - 3-mal gesehen, zuletzt vor 1 Tag, du hast ihn bekommen")
  eq(ns.AgoText(3 * 86400), "vor 3 Tagen")
  wow.slash("/lw add 99999999")
  wow.fire("GET_ITEM_INFO_RECEIVED", 99999999, false)
  eq(lastChat(wow), GP .. "Es gibt keinen Gegenstand mit der ID 99999999, er wurde nicht hinzugefügt.")
  wow.slash("/lw hinzufügen 19019")
  eq(wow.chat[#wow.chat - 2], GP .. "/lw add <Gegenstand> setzt einen Gegenstand auf deine Wunschliste (umschalt-klicke ihn in die Chateingabe oder gib seine Gegenstands-ID ein), /lw remove <Gegenstand oder Nummer> nimmt ihn herunter, /lw list zeigt die Liste, /lw sound on oder off schaltet den Alarmton ein oder aus.")
  eq(wishes()[19019], nil, "a German command word adds nothing")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
    eq(select(2, key:gsub("<", "")), select(2, text:gsub("<", "")), "the hints in brackets stay: " .. key)
    eq(text:find("|", 1, true), nil, "no | in a German text: " .. key)
  end
  eq(n, 60, "every text on screen has its German one")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enUS"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  wow.slash("/lw add " .. SWORD)
  eq(lastChat(wow), P .. "Added to your wish list: " .. SWORD)
  game.loot = { SWORD }
  wow.fire("LOOT_READY")
  eq(lastChat(wow), P .. SWORD .. " is in this loot.")
  eq(hover({ id = 19019 })[1], "On your wish list")
  eq(ns.AgoText(2 * 86400), "2 days ago")
end)

-- 1.2: several lists --------------------------------------------------------------------------------------

local function lists() return LootWishesDB.lists end

test("1.2: the list of 1.0 and 1.1 becomes the first list, with every wish, hit and setting", function(wow)
  local saved = { version = 1, settings = { sound = false }, wishes = {
    [19019] = { id = 19019, link = SWORD, added = 1, hits = 3, last = wow.now, got = 40 },
    [4540] = { id = 4540, name = "Tough Hunk of Bread", added = 2, hits = 0 },
  } }
  boot(wow, nil, saved)
  eq(LootWishesDB.version, 3)
  eq(#lists(), 1); eq(lists()[1], "main")
  eq(LootWishesDB.active, "main")
  eq(wishes()[19019].list, "main"); eq(wishes()[4540].list, "main")
  eq(wishes()[19019].hits, 3); eq(wishes()[19019].got, 40); eq(wishes()[19019].last, wow.now)
  eq(LootWishesDB.settings.sound, false)
  local from = #wow.chat
  wow.slash("/lw list")
  eq(chatSince(wow, from), table.concat({
    P .. "Your wish list (2 items):",
    P .. "1. " .. SWORD .. " (ID 19019) - seen 3 times, last just now, you got it",
    P .. "2. [Tough Hunk of Bread] (ID 4540) - not seen yet",
  }, "\n"), "with one list everything reads as in 1.1")
  game.loot = { SWORD }
  wow.fire("LOOT_READY")
  eq(lastChat(wow), P .. SWORD .. " is in this loot.", "no list name while there is only one list")
  eq(hover({ id = 19019 })[1], "On your wish list")
end)

test("1.2: a German player's old list becomes the list \"haupt\"", function(wow)
  germanClient(wow)
  boot(wow, nil, { version = 1, wishes = { [4540] = { id = 4540, added = 1, hits = 0 } } })
  eq(lists()[1], "haupt", "a German player's first list")
  eq(wishes()[4540].list, "haupt")
end)

test("1.2: broken or partly known saved lists are repaired without losing a wish", function(wow)
  boot(wow, nil, { lists = { "raid", 5, "RAID", "", "tmog" }, active = "gone", wishes = {
    [1] = { id = 1, list = "gone", added = 1, hits = 0 },
    [2] = { id = 2, list = "tmog", added = 2, hits = 0 },
    [3] = { id = 3, added = 3, hits = 0 },
  } })
  eq(#lists(), 2); eq(lists()[1], "raid"); eq(lists()[2], "tmog")
  eq(LootWishesDB.active, "raid")
  eq(wishes()[1].list, "raid", "an unknown list joins the first one")
  eq(wishes()[2].list, "tmog")
  eq(wishes()[3].list, "raid")
  eq(count(wishes()), 3)
  boot(wow, nil, { lists = {}, active = "tmog", wishes = {} })
  eq(lists()[1], "main"); eq(LootWishesDB.active, "main")
end)

test("1.2: /lw new starts a list and switches to it, /lw use switches, /lw lists shows them", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw new raid")
  eq(lastChat(wow), P .. "New items now go on wish list raid.")
  eq(lists()[2], "raid"); eq(LootWishesDB.active, "raid")
  wow.slash("/lw add " .. CLOAK)
  eq(wishes()[212446].list, "raid")
  eq(lastChat(wow), P .. "Added to your wish list: " .. CLOAK .. " (list: raid)")
  local from = #wow.chat
  wow.slash("/lw lists")
  eq(chatSince(wow, from), table.concat({
    P .. "Your wish lists:",
    P .. "1. main (1 items)",
    P .. "2. raid (1 items) - new items go here",
  }, "\n"))
  wow.slash("/lw use MAIN")
  eq(LootWishesDB.active, "main", "any capitals")
  eq(lastChat(wow), P .. "New items now go on wish list main.")
  wow.slash("/lw use nope")
  eq(lastChat(wow), P .. "There is no wish list called nope. /lw lists shows yours.")
  eq(LootWishesDB.active, "main")
  from = #wow.chat
  wow.slash("/lw use")
  eq(wow.chat[from + 1], P .. "Your wish lists:", "/lw use alone shows the lists")
  wow.slash("/lw new Raid")
  eq(lastChat(wow), P .. "There is already a wish list called Raid.")
  eq(#lists(), 2)
end)

test("1.2: list names are one word, not only digits, up to 20 characters; at most 10 lists", function(wow)
  local ns = boot(wow)
  local bad = P .. "A list name is one word of up to 20 characters, not only digits."
  for _, name in ipairs({ "", "2024", "item:5", "a|b", "[x]", "abcdefghijklmnopqrstu" }) do
    wow.slash("/lw new " .. name)
    eq(lastChat(wow), bad, "'" .. name .. "'")
  end
  wow.slash("/lw new two words")
  eq(lastChat(wow), bad)
  eq(#lists(), 1)
  eq(ns.CheckName(lists(), "Schätze-Übergänge-xy"), nil, "umlauts count as one character each")
  eq(ns.CheckName(lists(), "abcdefghijklmnopqrst"), nil, "20 characters")
  eq(ns.CheckName(lists(), "MAIN"), "taken")
  eq(ns.CheckName(lists(), "MAIN", 1), nil, "a list may keep its own name")
  eq(ns.CheckName(lists(), "tmog2"), nil, "digits with letters are fine")
  for i = 2, 10 do wow.slash("/lw new list" .. i) end
  eq(#lists(), 10)
  wow.slash("/lw new eleven")
  eq(lastChat(wow), P .. "You have 10 wish lists, the most there can be. Delete one with /lw dellist first.")
  eq(#lists(), 10)
  eq(LootWishesDB.active, "list10")
end)

test("1.2: /lw add <list> <item> picks a list without switching; an item moves between lists", function(wow)
  boot(wow)
  wow.slash("/lw new raid")
  wow.slash("/lw use main")
  wow.slash("/lw add raid " .. SWORD)
  eq(wishes()[19019].list, "raid")
  eq(LootWishesDB.active, "main", "the list in use stays")
  eq(lastChat(wow), P .. "Added to your wish list: " .. SWORD .. " (list: raid)")
  wow.slash("/lw add RAID " .. SWORD)
  eq(lastChat(wow), P .. SWORD .. " is already on your wish list. (list: raid)")
  wow.slash("/lw add " .. SWORD)
  eq(wishes()[19019].list, "main")
  eq(lastChat(wow), P .. SWORD .. " is now on wish list main.")
  eq(wishes()[19019].hits, 0, "a move keeps the wish as it was")
  local before = count(wishes())
  wow.slash("/lw add tmog " .. CLOAK)
  eq(lastChat(wow), P .. "There is no wish list called tmog. /lw lists shows yours.")
  eq(count(wishes()), before, "nothing added to an unknown list")
  wow.slash("/lw add raid")
  eq(has(lastChat(wow), "Shift-click an item"), true)
  wow.slash("/lw add Thunderfury")
  eq(has(lastChat(wow), "Shift-click an item"), true, "a word without an item stays the old hint")
  wow.slash("/lw add raid https://www.wowhead.com/item=212446/silken-cloak")
  eq(wishes()[212446].list, "raid", "a web address after the list name")
  wow.slash("/lw add 4540 raid")
  eq(wishes()[4540].list, "main", "a list name counts only in front")
  for i = 1, 497 do wishes()[100000 + i] = { id = 100000 + i, added = i, hits = 0, list = "main" } end
  wow.slash("/lw add raid 777")
  eq(has(lastChat(wow), "full (500 items)"), true, "500 items over all lists together")
end)

test("1.2: /lw list <name>, numbers per list and /lw remove on any list", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw new raid")
  wow.now = wow.now + 1
  wow.slash("/lw add " .. CLOAK)
  wow.now = wow.now + 1
  game.cache[4540] = { "Tough Hunk of Bread", BREAD }
  wow.slash("/lw add 4540")
  local from = #wow.chat
  wow.slash("/lw list")
  eq(chatSince(wow, from), table.concat({
    P .. "Wish list raid (2 items):",
    P .. "1. " .. CLOAK .. " (ID 212446) - not seen yet",
    P .. "2. " .. BREAD .. " (ID 4540) - not seen yet",
  }, "\n"))
  from = #wow.chat
  wow.slash("/lw list main")
  eq(chatSince(wow, from), P .. "Wish list main (1 items):\n" .. P .. "1. " .. SWORD .. " (ID 19019) - not seen yet")
  wow.slash("/lw list nope")
  eq(lastChat(wow), P .. "There is no wish list called nope. /lw lists shows yours.")
  wow.slash("/lw remove main 1")
  eq(wishes()[19019], nil, "position 1 of main")
  eq(lastChat(wow), P .. "Removed from your wish list: " .. SWORD .. " (list: main)")
  wow.slash("/lw list main")
  eq(lastChat(wow), P .. "Wish list main is empty. Add an item with /lw add and shift-click it into the chat line.")
  wow.slash("/lw use main")
  wow.slash("/lw remove " .. CLOAK)
  eq(wishes()[212446], nil, "a link works on any list")
  wow.slash("/lw remove 1")
  eq(wishes()[4540] ~= nil, true, "a number counts on the list in use only")
  eq(has(lastChat(wow), "not on your wish list"), true)
end)

test("1.2: alerts and the tooltip name the list of the item", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw new raid")
  wow.slash("/lw add " .. CLOAK)
  game.loot = { CLOAK, SWORD }
  local from = #wow.chat
  wow.fire("LOOT_READY")
  eq(chatSince(wow, from), table.concat({
    P .. CLOAK .. " is in this loot. (list: raid)",
    P .. SWORD .. " is in this loot. (list: main)",
  }, "\n"))
  game.rolls[4] = CLOAK
  wow.fire("START_LOOT_ROLL", 4, 60000)
  eq(lastChat(wow), P .. CLOAK .. " is up for a roll. (list: raid)")
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. CLOAK .. ".")
  eq(lastChat(wow), P .. "You got " .. CLOAK .. ". (list: raid)")
  wow.fire("CHAT_MSG_LOOT", "Grumbash receives loot: " .. SWORD .. ".")
  eq(lastChat(wow), P .. "Grumbash got " .. SWORD .. ". (list: main)")
  game.merchant = { { 212446, CLOAK } }
  wow.fire("MERCHANT_SHOW")
  eq(lastChat(wow), P .. "This merchant sells " .. CLOAK .. ". (list: raid)")
  eq(hover({ id = 212446 })[1], "On your wish list: raid")
  eq(hover({ id = 19019 })[1], "On your wish list: main")
  eq(#hover({ id = 4540 }), 0)
  C_Item.RequestLoadItemDataByID = function(id) table.insert(game.requests, id) end
  wow.slash("/lw add 4540")
  game.cache[4540] = { "Tough Hunk of Bread", BREAD }
  wow.fire("GET_ITEM_INFO_RECEIVED", 4540, true)
  eq(lastChat(wow), P .. "Added to your wish list: " .. BREAD .. " (list: raid)", "late item data names the list too")
end)

test("1.2: /lw rename renames a list, its items and the list in use go along", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw new raid")
  wow.slash("/lw add " .. CLOAK)
  wow.slash("/lw rename RAID tmog")
  eq(lastChat(wow), P .. "Wish list raid is now called tmog.")
  eq(lists()[2], "tmog"); eq(LootWishesDB.active, "tmog")
  eq(wishes()[212446].list, "tmog")
  eq(wishes()[19019].list, "main", "other lists stay")
  wow.slash("/lw rename Tmog")
  eq(lists()[2], "Tmog", "one word renames the list in use, other capitals are fine")
  eq(wishes()[212446].list, "Tmog")
  wow.slash("/lw rename main tmog")
  eq(lastChat(wow), P .. "There is already a wish list called tmog.")
  wow.slash("/lw rename nope x")
  eq(lastChat(wow), P .. "There is no wish list called nope. /lw lists shows yours.")
  wow.slash("/lw rename main 123")
  eq(lastChat(wow), P .. "A list name is one word of up to 20 characters, not only digits.")
  wow.slash("/lw rename")
  eq(lastChat(wow), P .. "Use /lw rename <name> <new name>.")
  eq(lists()[1], "main"); eq(#lists(), 2)
end)

test("1.2: /lw dellist deletes an empty list at once, a full one only with confirm", function(wow)
  boot(wow)
  wow.slash("/lw dellist main")
  eq(lastChat(wow), P .. "Your only wish list cannot be deleted. Give it another name with /lw rename instead.")
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw new raid")
  wow.slash("/lw add " .. CLOAK)
  wow.slash("/lw add " .. BREAD)
  wow.slash("/lw new tmog")
  wow.slash("/lw use raid")
  wow.slash("/lw dellist Raid")
  eq(lastChat(wow), P .. "Wish list raid still holds 2 items. /lw dellist raid confirm deletes it together with them.")
  eq(#lists(), 3); eq(wishes()[212446] ~= nil, true)
  local from = #wow.chat
  wow.slash("/lw dellist raid confirm")
  eq(chatSince(wow, from), P .. "Deleted wish list raid.\n" .. P .. "New items now go on wish list main.")
  eq(wishes()[212446], nil); eq(wishes()[4540], nil)
  eq(wishes()[19019].list, "main", "other lists keep their items")
  eq(LootWishesDB.active, "main")
  eq(lists()[1], "main"); eq(lists()[2], "tmog")
  wow.slash("/lw dellist tmog")
  eq(lastChat(wow), P .. "Deleted wish list tmog.", "an empty list needs no confirm; the list in use stays")
  eq(#lists(), 1)
  wow.slash("/lw dellist nope")
  eq(lastChat(wow), P .. "There is no wish list called nope. /lw lists shows yours.")
  wow.slash("/lw dellist")
  eq(lastChat(wow), P .. "Use /lw dellist <name>.")
  wow.slash("/lw list")
  eq(lastChat(wow), P .. "1. " .. SWORD .. " (ID 19019) - not seen yet", "back to one list, back to the 1.1 look")
end)

test("1.2: a list name in front of a command, read without the game", function(wow)
  local ns = boot(wow)
  local L = { "main", "raid" }
  local list, rest, unknown = ns.SplitTarget(L, "RAID " .. SWORD)
  eq(list, "raid"); eq(rest, SWORD); eq(unknown, nil)
  list, rest, unknown = ns.SplitTarget(L, SWORD)
  eq(list, nil); eq(rest, SWORD); eq(unknown, nil)
  list, rest, unknown = ns.SplitTarget(L, "19019 raid")
  eq(list, nil); eq(unknown, nil)
  list, rest, unknown = ns.SplitTarget(L, "tmog 19019")
  eq(list, nil); eq(unknown, "tmog")
  list, rest, unknown = ns.SplitTarget(L, nil)
  eq(list, nil); eq(rest, ""); eq(unknown, nil)
  eq(ns.FindList(L, "Main"), 1); eq(ns.FindList(L, "x"), nil); eq(ns.FindList(L, SECRET), nil)
  local db = { lists = { "main" }, wishes = {} }
  eq(ns.NewList(db, "raid"), "added")
  eq(ns.DeleteList(db, "main"), "deleted", "the first list can go when another is left")
  eq(db.lists[1], "raid")
  eq(ns.RenameList(db, "raid", "main"), "renamed")
end)

test("1.2: German client: the list commands in German", function(wow)
  germanClient(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  eq(lastChat(wow), GP .. "Auf deine Wunschliste gesetzt: " .. SWORD, "one list: as in 1.1")
  wow.slash("/lw new raid")
  eq(lastChat(wow), GP .. "Neue Gegenstände kommen jetzt auf die Wunschliste raid.")
  wow.slash("/lw add " .. CLOAK)
  eq(lastChat(wow), GP .. "Auf deine Wunschliste gesetzt: " .. CLOAK .. " (Liste: raid)")
  wow.slash("/lw add " .. SWORD)
  eq(lastChat(wow), GP .. SWORD .. " steht jetzt auf der Wunschliste raid.")
  local from = #wow.chat
  wow.slash("/lw lists")
  eq(chatSince(wow, from), table.concat({
    GP .. "Deine Wunschlisten:",
    GP .. "1. haupt (0 Gegenstände)",
    GP .. "2. raid (2 Gegenstände) - neue Gegenstände kommen hierher",
  }, "\n"))
  wow.slash("/lw list")
  eq(wow.chat[#wow.chat - 2], GP .. "Wunschliste raid (2 Gegenstände):")
  wow.slash("/lw list haupt")
  eq(lastChat(wow), GP .. "Die Wunschliste haupt ist leer. Füge einen Gegenstand mit /lw add hinzu und umschalt-klicke ihn in die Chateingabe.")
  game.loot = { CLOAK }
  wow.fire("LOOT_READY")
  eq(lastChat(wow), GP .. CLOAK .. " ist in dieser Beute. (Liste: raid)")
  eq(hover({ id = 212446 })[1], "Auf deiner Wunschliste: raid")
  wow.slash("/lw rename raid schlachtzug")
  eq(lastChat(wow), GP .. "Die Wunschliste raid heißt jetzt schlachtzug.")
  wow.slash("/lw dellist schlachtzug")
  eq(lastChat(wow), GP .. "Die Wunschliste schlachtzug enthält noch 2 Gegenstände. /lw dellist schlachtzug confirm löscht sie samt ihren Gegenständen.")
  wow.slash("/lw use weg")
  eq(lastChat(wow), GP .. "Es gibt keine Wunschliste namens weg. Deine Listen zeigt /lw lists.")
  wow.slash("/lw new 42")
  eq(lastChat(wow), GP .. "Ein Listenname ist ein Wort mit bis zu 20 Zeichen, nicht nur aus Ziffern.")
  wow.slash("/lw rename")
  eq(lastChat(wow), GP .. "Nutze /lw rename <Name> <neuer Name>.")
  wow.slash("/lw dellist")
  eq(lastChat(wow), GP .. "Nutze /lw dellist <Name>.")
  wow.slash("/lw dellist schlachtzug confirm")
  eq(wow.chat[#wow.chat - 1], GP .. "Wunschliste schlachtzug gelöscht.")
  wow.slash("/lw dellist haupt")
  eq(lastChat(wow), GP .. "Deine einzige Wunschliste kann nicht gelöscht werden. Gib ihr stattdessen mit /lw rename einen anderen Namen.")
  for i = 2, 10 do wow.slash("/lw new l" .. i) end
  wow.slash("/lw new elf")
  eq(lastChat(wow), GP .. "Du hast 10 Wunschlisten, mehr gehen nicht. Lösche zuerst eine mit /lw dellist.")
  wow.slash("/lw new l2")
  eq(lastChat(wow), GP .. "Es gibt schon eine Wunschliste namens l2.")
  wow.slash("/lw")
  eq(wow.chat[#wow.chat - 1], GP .. "Mehrere Listen: /lw new <Name> legt eine an, /lw use <Name> wechselt zu ihr, /lw add <Name> <Gegenstand> setzt auf eine bestimmte Liste, /lw lists zeigt alle, /lw rename <Name> <neuer Name> und /lw dellist <Name> ändern sie.")
end)

-- 1.3: where an item drops ------------------------------------------------------------------------------

test("1.3: /lw source notes where an item drops, by number, by link and by item ID", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.now = wow.now + 1
  wow.slash("/lw add " .. CLOAK)
  wow.slash("/lw source 2 Mythic+ Ara-Kara")
  eq(wishes()[212446].source, "Mythic+ Ara-Kara")
  eq(lastChat(wow), P .. "Source of " .. CLOAK .. ": Mythic+ Ara-Kara")
  wow.slash("/lw source " .. SWORD .. "   Vendor   in  Dornogal  ")
  eq(wishes()[19019].source, "Vendor in Dornogal", "trimmed, inner spaces shortened")
  wow.slash("/lw source item:212446 Raid, Mythic 10")
  eq(wishes()[212446].source, "Raid, Mythic 10", "numbers in the text are no items")
  wow.slash("/lw src 19019 World boss")
  eq(wishes()[19019].source, "World boss", "/lw src is short for /lw source")
  local from = #wow.chat
  wow.slash("/lw list")
  eq(chatSince(wow, from), table.concat({
    P .. "Your wish list (2 items):",
    P .. "1. " .. SWORD .. " (ID 19019) - not seen yet - source: World boss",
    P .. "2. " .. CLOAK .. " (ID 212446) - not seen yet - source: Raid, Mythic 10",
  }, "\n"))
end)

test("1.3: /lw source alone shows the note, clear removes it, unknown items and the hint", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw source 1")
  eq(lastChat(wow), P .. "No source noted for " .. SWORD .. ". Add one with /lw source and the item or its number, then the text.")
  wow.slash("/lw source 1 Molten Core")
  wow.slash("/lw source 1")
  eq(lastChat(wow), P .. "Source of " .. SWORD .. ": Molten Core")
  wow.slash("/lw source 1 CLEAR")
  eq(wishes()[19019].source, nil)
  eq(lastChat(wow), P .. "Source of " .. SWORD .. " cleared.")
  wow.slash("/lw source 1 clear")
  eq(lastChat(wow), P .. "Source of " .. SWORD .. " cleared.", "clearing twice is fine")
  wow.slash("/lw list")
  eq(lastChat(wow), P .. "1. " .. SWORD .. " (ID 19019) - not seen yet", "no note, the line of 1.2")
  wow.slash("/lw source 5 Somewhere")
  eq(lastChat(wow), P .. "That item is not on your wish list. See /lw list for the numbers.")
  wow.slash("/lw source " .. CLOAK .. " Somewhere")
  eq(lastChat(wow), P .. "That item is not on your wish list. See /lw list for the numbers.")
  eq(wishes()[212446], nil, "/lw source adds nothing")
  local hint = P .. "/lw source <item or number> <text> notes where an item drops, for example Mythic+ Ara-Kara or a vendor, /lw source <item or number> clear removes the note."
  wow.slash("/lw source")
  eq(lastChat(wow), hint)
  wow.slash("/lw source Thunderfury Molten Core")
  eq(lastChat(wow), hint, "a name is no item")
  wow.slash("/lw source main")
  eq(lastChat(wow), hint, "a list name without an item")
end)

test("1.3: a source note is cleaned and at most 40 characters; a too long one changes nothing", function(wow)
  local ns = boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw source 1 Molten Core")
  local long = string.rep("x", 41)
  wow.slash("/lw source 1 " .. long)
  eq(lastChat(wow), P .. "A source note is up to 40 characters.")
  eq(wishes()[19019].source, "Molten Core", "the old note stays")
  wow.slash("/lw source 1 " .. string.rep("x", 40))
  eq(wishes()[19019].source, string.rep("x", 40), "40 characters")
  eq(select(2, ns.CleanSource(string.rep("ü", 40))), false, "umlauts count as one character each")
  eq(select(2, ns.CleanSource(string.rep("ü", 41))), true)
  eq(ns.CleanSource("  a||b\tc\n "), "a b c", "no chat codes, no control characters")
  eq(ns.CleanSource(" || \t "), nil, "nothing left")
  eq(ns.CleanSource(nil), nil); eq(ns.CleanSource(SECRET), nil)
  local w = { id = 1 }
  eq(ns.SetSource(w, " Dornogal "), "set"); eq(w.source, "Dornogal")
  eq(ns.SetSource(w, "   "), "cleared"); eq(w.source, nil)
  local item, rest = ns.SplitItem(SWORD .. " Molten Core ")
  eq(item, SWORD, "a link with spaces in its name"); eq(rest, "Molten Core")
  item, rest = ns.SplitItem("2")
  eq(item, "2"); eq(rest, "")
  item, rest = ns.SplitItem(nil)
  eq(item, ""); eq(rest, "")
end)

test("1.3: alerts and the tooltip show the source", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw add " .. CLOAK)
  wow.slash("/lw source " .. CLOAK .. " Vendor in Dornogal")
  game.loot = { SWORD, CLOAK }
  local from = #wow.chat
  wow.fire("LOOT_READY")
  eq(chatSince(wow, from), table.concat({
    P .. SWORD .. " is in this loot.",
    P .. CLOAK .. " is in this loot. (source: Vendor in Dornogal)",
  }, "\n"), "only a noted source is shown")
  game.rolls[2] = CLOAK
  wow.fire("START_LOOT_ROLL", 2, 60000)
  eq(lastChat(wow), P .. CLOAK .. " is up for a roll. (source: Vendor in Dornogal)")
  wow.fire("CHAT_MSG_LOOT", "Grumbash receives loot: " .. CLOAK .. ".")
  eq(lastChat(wow), P .. "Grumbash got " .. CLOAK .. ". (source: Vendor in Dornogal)")
  game.merchant = { { 212446, CLOAK } }
  wow.fire("MERCHANT_SHOW")
  eq(lastChat(wow), P .. "This merchant sells " .. CLOAK .. ". (source: Vendor in Dornogal)")
  local lines = hover({ id = 212446 })
  eq(#lines, 2); eq(lines[1], "On your wish list"); eq(lines[2], "Source: Vendor in Dornogal")
  eq(#hover({ id = 19019 }), 1, "no note, one line")
  wow.slash("/lw new raid")
  wow.slash("/lw add " .. CLOAK)
  wow.fire("LOOT_CLOSED")
  wow.fire("LOOT_READY")
  eq(lastChat(wow), P .. CLOAK .. " is in this loot. (list: raid) (source: Vendor in Dornogal)", "a move keeps the note")
  lines = hover({ id = 212446 })
  eq(lines[1], "On your wish list: raid"); eq(lines[2], "Source: Vendor in Dornogal")
end)

test("1.3: /lw source <list> <number> picks the number on that list", function(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw new raid")
  wow.slash("/lw add " .. CLOAK)
  wow.slash("/lw source main 1 Molten Core")
  eq(wishes()[19019].source, "Molten Core")
  eq(wishes()[212446].source, nil)
  wow.slash("/lw source 1 Nerub-ar Palace")
  eq(wishes()[212446].source, "Nerub-ar Palace", "a number counts on the list in use")
  wow.slash("/lw source tmog 1 x")
  eq(lastChat(wow), P .. "There is no wish list called tmog. /lw lists shows yours.")
  wow.slash("/lw source 2 raid")
  eq(lastChat(wow), P .. "That item is not on your wish list. See /lw list for the numbers.")
  wow.slash("/lw source 1 raid")
  eq(wishes()[212446].source, "raid", "a list name after the item is just text")
  wow.slash("/lw remove 1")
  wow.slash("/lw add " .. CLOAK)
  eq(wishes()[212446].source, nil, "removing an item drops its note")
end)

test("1.3: data saved by 1.2 keeps working; broken notes are dropped", function(wow)
  local saved = { version = 2, lists = { "main", "raid" }, active = "raid", settings = { sound = false }, wishes = {
    [19019] = { id = 19019, link = SWORD, added = 1, hits = 3, last = wow.now, got = 40, list = "main" },
    [212446] = { id = 212446, link = CLOAK, added = 2, hits = 0, list = "raid" },
    [4540] = { id = 4540, added = 3, hits = 0, list = "raid", source = 7 },
    [117] = { id = 117, added = 4, hits = 0, list = "raid", source = string.rep("y", 41) },
    [118] = { id = 118, added = 5, hits = 0, list = "raid", source = "  Dornogal  " },
    [119] = { id = 119, added = 6, hits = 0, list = "raid", source = "" },
  } }
  boot(wow, nil, saved)
  eq(LootWishesDB.version, 3)
  eq(#lists(), 2); eq(LootWishesDB.active, "raid")
  eq(wishes()[19019].hits, 3); eq(wishes()[19019].got, 40); eq(wishes()[19019].list, "main")
  eq(wishes()[19019].source, nil)
  eq(wishes()[4540].source, nil, "no text")
  eq(wishes()[117].source, nil, "too long")
  eq(wishes()[118].source, "Dornogal", "cleaned")
  eq(wishes()[119].source, nil, "empty")
  eq(count(wishes()), 6, "no wish lost")
  eq(LootWishesDB.settings.sound, false)
  wow.slash("/lw list main")
  eq(lastChat(wow), P .. "1. " .. SWORD .. " (ID 19019) - seen 3 times, last just now, you got it", "as in 1.2")
  eq(#hover({ id = 19019 }), 1)
  wow.slash("/lw source main 1 Molten Core")
  eq(wishes()[19019].source, "Molten Core")
end)

test("1.3: German client: source notes in German, the note itself stays as typed", function(wow)
  germanClient(wow)
  boot(wow)
  wow.slash("/lw add " .. SWORD)
  wow.slash("/lw source 1")
  eq(lastChat(wow), GP .. "Für " .. SWORD .. " ist keine Quelle notiert. Notiere eine mit /lw source, dem Gegenstand oder seiner Nummer und dann dem Text.")
  wow.slash("/lw source 1 Mythisch+ Ara-Kara")
  eq(lastChat(wow), GP .. "Quelle von " .. SWORD .. ": Mythisch+ Ara-Kara")
  wow.slash("/lw list")
  eq(lastChat(wow), GP .. "1. " .. SWORD .. " (ID 19019) - noch nicht gesehen - Quelle: Mythisch+ Ara-Kara")
  game.loot = { SWORD }
  wow.fire("LOOT_READY")
  eq(lastChat(wow), GP .. SWORD .. " ist in dieser Beute. (Quelle: Mythisch+ Ara-Kara)")
  eq(hover({ id = 19019 })[2], "Quelle: Mythisch+ Ara-Kara")
  wow.slash("/lw source 1 " .. string.rep("ä", 41))
  eq(lastChat(wow), GP .. "Eine Quelle hat höchstens 40 Zeichen.")
  wow.slash("/lw source 1 clear")
  eq(lastChat(wow), GP .. "Quelle von " .. SWORD .. " gelöscht.")
  wow.slash("/lw source")
  eq(lastChat(wow), GP .. "/lw source <Gegenstand oder Nummer> <Text> notiert, woher ein Gegenstand kommt, zum Beispiel Mythisch+ Ara-Kara oder ein Händler, /lw source <Gegenstand oder Nummer> clear löscht die Notiz.")
end)
