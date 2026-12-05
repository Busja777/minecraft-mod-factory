local _, ns = ...
local L = ns.L

-- /emotebar (alias /eb): shows or hides the bar; add, remove, list and lock manage it.
-- Emotes are typed as their chat command in the client's language, with or without the slash.
-- 1.2: /emotebar page switches pages and starts or deletes one; add, remove and the buttons work on the
-- page on show. With a single page every answer reads as in 1.0 and 1.1.
-- 1.3: /emotebar random runs a random emote of the page on show (like the dice button), never the same
-- one twice in a row; /emotebar random off and on hide and show the dice button.

local function paged() return #ns.pages > 1 end

local function help()
  ns.Print(L["/emotebar random runs a random emote from the buttons on show, never the same one twice in a row. /emotebar random off hides the dice button, /emotebar random on shows it."])
  ns.Print(string.format(L["/emotebar page shows the next page, /emotebar page <number> shows that page, /emotebar page new starts a page (up to %d), /emotebar page delete deletes the page on show."], ns.MAX_PAGES))
  ns.Print(L["/emotebar shows or hides the bar, /emotebar add <emote> adds a button (for example /emotebar add wave), /emotebar remove <emote or number> removes one, /emotebar list lists them, /emotebar lock locks or unlocks the bar. Short form: /eb."])
end

local function add(rest)
  if rest == "" then
    ns.Print(L["Name the emote, for example /emotebar add wave."])
    return
  end
  local index = ns.Index()
  if index.count == 0 then
    ns.Print(L["The game's emote list could not be read, so no emote can be added right now."])
    return
  end
  local token = ns.Resolve(index, rest)
  if not token then
    ns.Print(string.format(L["%s is not an emote of the game. Use its chat command, for example /emotebar add wave."], rest))
    return
  end
  local result, at = ns.Add(ns.Page(), token)
  if result == "full" then
    if paged() then
      ns.Print(string.format(L["Page %d is full with %d emotes. Remove one with /emotebar remove <emote or number> or start a page with /emotebar page new."], ns.db.page, ns.MAX_BUTTONS))
    else
      ns.Print(string.format(L["The bar is full with %d emotes. Remove one first with /emotebar remove <emote or number>."], ns.MAX_BUTTONS))
    end
    return
  end
  if result == "already" then
    if paged() then
      ns.Print(string.format(L["%s is on page %d already, as button %d."], ns.Command(index, token), ns.db.page, at))
    else
      ns.Print(string.format(L["%s is on the bar already, as button %d."], ns.Command(index, token), at))
    end
    return
  end
  ns.Refresh()
  if paged() then
    ns.Print(string.format(L["%s added as button %d on page %d."], ns.Command(index, token), at, ns.db.page))
  else
    ns.Print(string.format(L["%s added as button %d."], ns.Command(index, token), at))
  end
end

local function remove(rest)
  if rest == "" then
    ns.Print(L["Name the emote or its button number, for example /emotebar remove wave or /emotebar remove 2."])
    return
  end
  local index = ns.Index()
  local page = ns.Page()
  local token, reason, detail = ns.Remove(page, rest, index)
  if token then
    ns.Refresh()
    ns.Print(string.format(L["%s removed."], ns.Command(index, token)))
  elseif reason == "number" and paged() then
    ns.Print(string.format(L["There is no button %d on page %d. It has %d."], detail, ns.db.page, #page))
  elseif reason == "number" then
    ns.Print(string.format(L["There is no button %d. The bar has %d."], detail, #page))
  elseif reason == "missing" and paged() then
    ns.Print(string.format(L["%s is not on page %d."], ns.Command(index, detail), ns.db.page))
  elseif reason == "missing" then
    ns.Print(string.format(L["%s is not on the bar."], ns.Command(index, detail)))
  else
    ns.Print(string.format(L["%s is not an emote of the game."], rest))
  end
end

local function list()
  local index = ns.Index()
  if paged() then
    for n, page in ipairs(ns.pages) do
      if #page == 0 then
        ns.Print(string.format(L["Page %d is empty."], n))
      else
        ns.Print(string.format(L["Page %d: %s."], n, ns.ListText(page, index)))
      end
    end
    return
  end
  if #ns.Page() == 0 then
    ns.Print(L["The bar is empty. Add an emote with /emotebar add wave."])
    return
  end
  ns.Print(string.format(L["On the bar: %s."], ns.ListText(ns.Page(), index)))
end

local function showPage(n)
  ns.SetPage(n)
  ns.Print(string.format(L["Page %d of %d."], ns.db.page, #ns.pages))
end

local function page(rest)
  local word, more = rest:match("^(%S*)%s*(.-)$")
  word = word:lower()
  if word == "" then
    if not paged() then
      ns.Print(L["There is only one page. /emotebar page new starts a second one."])
      return
    end
    showPage(ns.StepPage(ns.db.page, #ns.pages, 1))
  elseif word:match("^%d+$") then
    local n = tonumber(word)
    if n < 1 or n > #ns.pages then
      ns.Print(string.format(L["There is no page %d. The bar has %d."], n, #ns.pages))
      return
    end
    showPage(n)
  elseif word == "new" then
    local result, n = ns.NewPage(ns.pages)
    if result == "full" then
      ns.Print(string.format(L["The bar has %d pages already, the most it holds."], ns.MAX_PAGES))
      return
    end
    ns.SavePages()
    ns.SetPage(n)
    ns.Print(string.format(L["Page %d started. Add emotes to it with /emotebar add <emote>."], n))
  elseif word == "delete" then
    local n = ns.db.page
    if not paged() then
      ns.Print(L["The only page cannot be deleted."])
      return
    end
    if #ns.Page() > 0 and more:lower() ~= "confirm" then
      ns.Print(string.format(L["Page %d is not empty. /emotebar page delete confirm deletes it with its emotes."], n))
      return
    end
    ns.DeletePage(ns.pages, n)
    ns.SavePages()
    ns.SetPage(math.max(n - 1, 1))
    ns.Print(string.format(L["Page %d deleted, now on page %d of %d."], n, ns.db.page, #ns.pages))
  else
    help()
  end
end

local function random(rest)
  local word = rest:lower()
  if word == "" then
    ns.RandomEmote() -- like a button: a run emote shows in chat by itself, only a problem is printed
  elseif word == "on" then
    ns.db.dice = true
    ns.Refresh()
    ns.Print(L["The dice button is shown. A click on it runs a random emote from the buttons on show."])
  elseif word == "off" then
    ns.db.dice = false
    ns.Refresh()
    ns.Print(L["The dice button is hidden. /emotebar random still runs a random emote."])
  else
    help()
  end
end

SLASH_EMOTEBAR1 = "/emotebar"
SLASH_EMOTEBAR2 = "/eb"
SlashCmdList.EMOTEBAR = function(msg)
  if not ns.db then return end
  local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "" then
    ns.db.hidden = not ns.db.hidden
    ns.Refresh()
    ns.Print(ns.db.hidden and L["The bar is hidden. /emotebar shows it again."] or L["The bar is shown."])
  elseif cmd == "add" then
    add(rest)
  elseif cmd == "remove" then
    remove(rest)
  elseif cmd == "list" then
    list()
  elseif cmd == "page" then
    page(rest)
  elseif cmd == "random" then
    random(rest)
  elseif cmd == "lock" then
    ns.db.locked = not ns.db.locked
    ns.Print(ns.db.locked and L["The bar is locked."] or L["The bar can be dragged."])
  else
    help()
  end
end
