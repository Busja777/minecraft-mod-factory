local _, ns = ...
local L = ns.L

-- /twinkpost lists the characters Twink Post knows, /twinkpost forget removes one,
-- /twinkpost fav and unfav mark and unmark favourites (since 1.2), /twinkpost recent lists or clears
-- the characters mailed last (since 1.3).

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Twink Post"] .. ":|r " .. msg)
end

local function line(text)
  DEFAULT_CHAT_FRAME:AddMessage("  " .. text)
end

local function help()
  ns.Print(L["/twinkpost lists your characters, /twinkpost forget Name or Name-Realm removes one. At a mailbox, the button next to the recipient box on the Send Mail tab fills in one of them."])
end

-- Every known character with level, realm and faction; the one being played is marked.
local function list()
  local all = ns.AllCharacters(ns.db.chars)
  ns.Print(string.format(L["Known characters: %d"], #all))
  for _, entry in ipairs(all) do
    local c = entry.c
    local text = ns.ClassColored(c.name, c.class) .. " - " .. c.realm
    if c.favorite == true then text = ns.FAVORITE_MARK .. text end
    local level, faction = ns.LevelText(c.level), ns.FactionName(c.faction)
    if level then text = text .. ", " .. level end
    if faction then text = text .. ", " .. faction end
    if entry.key == ns.me then text = text .. " " .. L["(this character)"] end
    line(text)
  end
  ns.Print(L["/twinkpost recent lists the characters you mailed last, /twinkpost recent clear clears the list. They come right after the favourites in the menu at the mailbox."])
  ns.Print(L["/twinkpost fav Name marks or unmarks a favourite, /twinkpost unfav Name unmarks one. Favourites come first in the menu at the mailbox."])
end

-- The menu in chat, for a client without the game's menu system.
function ns.PrintCandidates()
  local me = ns.Me()
  local candidates = ns.CurrentCandidates()
  if #candidates == 0 then
    ns.Print(L["No other character known here yet. Log in once with each of your characters."])
    return
  end
  local favs, recent, rest = ns.ArrangeMenu(candidates, ns.db.recent)
  for _, entry in ipairs(favs) do line(ns.Label(entry, me.realmKey, me.faction)) end
  if #recent > 0 then
    line("|cffffd100" .. L["Recent"] .. "|r")
    for _, entry in ipairs(recent) do line(ns.Label(entry, me.realmKey, me.faction)) end
  end
  for _, entry in ipairs(rest) do line(ns.Label(entry, me.realmKey, me.faction)) end
end

local function forget(wanted)
  local result, key = ns.Forget(ns.db.chars, wanted, ns.me)
  if result == "forgotten" then
    ns.db.recent = ns.CleanRecent(ns.db.recent, ns.db.chars)
    ns.Print(string.format(L["%s forgotten."], key))
  elseif result == "self" then
    ns.Print(L["You cannot forget the character you are playing."])
  elseif result == "several" then
    ns.Print(string.format(L["Several characters are called %s. Use Name-Realm."], wanted))
  else
    ns.Print(string.format(L["No character called %s."], wanted))
  end
end

-- on = true marks, false unmarks, nil toggles. Without a name the favourites are listed.
local function favorite(wanted, on)
  if wanted == "" then
    local keys = ns.Favorites(ns.db.chars)
    if #keys == 0 then
      ns.Print(L["No favourites yet."])
    else
      ns.Print(string.format(L["Favourites: %s"], table.concat(keys, ", ")))
    end
    return
  end
  local result, key = ns.SetFavorite(ns.db.chars, wanted, on)
  if result == "added" then
    ns.Print(string.format(L["%s is now a favourite and comes first in the menu at the mailbox."], key))
  elseif result == "removed" then
    ns.Print(string.format(L["%s is no longer a favourite."], key))
  elseif result == "already" then
    ns.Print(string.format(L["%s is already a favourite."], key))
  elseif result == "notfavorite" then
    ns.Print(string.format(L["%s is not a favourite."], key))
  elseif result == "several" then
    ns.Print(string.format(L["Several characters are called %s. Use Name-Realm."], wanted))
  else
    ns.Print(string.format(L["No character called %s."], wanted))
  end
end

-- Without a word the characters mailed last, most recent first; "clear" empties the list.
local function recent(word)
  word = word:lower()
  if word == "clear" then
    ns.db.recent = {}
    ns.Print(L["The list of recent recipients is cleared."])
  elseif word ~= "" then
    help()
  elseif #ns.db.recent == 0 then
    ns.Print(L["You have not mailed any of your characters yet."])
  else
    ns.Print(string.format(L["Recently mailed: %s"], table.concat(ns.db.recent, ", ")))
  end
end

local FAV = { fav = true, favorite = true, favourite = true }

SLASH_TWINKPOST1 = "/twinkpost"
SLASH_TWINKPOST2 = "/tp"
SlashCmdList.TWINKPOST = function(msg)
  if not ns.db then return end
  local text = strtrim(msg or "")
  local cmd, rest = text:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "" or cmd == "list" then
    list()
    help()
  elseif cmd == "forget" and rest ~= "" then
    forget(rest)
  elseif FAV[cmd] then
    favorite(rest, nil)
  elseif cmd == "unfav" and rest ~= "" then
    favorite(rest, false)
  elseif cmd == "recent" then
    recent(rest)
  else
    help()
  end
end
