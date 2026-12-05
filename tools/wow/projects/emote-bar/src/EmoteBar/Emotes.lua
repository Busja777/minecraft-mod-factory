local _, ns = ...
local L = ns.L

-- The game side: reads the game's emote list, runs an emote and loads the saved settings at login.
--
-- Running an emote: C_ChatInfo.PerformEmote(token) is the Retail 12.x API (the chat box and the chat
-- menu's emote list call it). The old global DoEmote is only a deprecated wrapper around it that exists
-- while the "loadDeprecationFallbacks" setting is on, so it is used only when PerformEmote is missing.
-- Emotes are not protected: an addon may run them from a plain button, also in combat. The game may
-- still refuse one at times (chat lockdown in encounters, Mythic+ and rated PvP), so the call is guarded.

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Emote Bar"] .. ":|r " .. msg)
end

-- The game's emote list, read once it has entries (the constants are there before any addon loads).
function ns.Index()
  if ns.index and ns.index.count > 0 then return ns.index end
  local max = ns.MIN_SCAN
  if type(MAXEMOTEINDEX) == "number" and MAXEMOTEINDEX > max then max = MAXEMOTEINDEX end
  ns.index = ns.BuildIndex(function(name) return _G[name] end, max)
  return ns.index
end

-- Runs one emote at your target (or at nobody without a target), like typing its command in chat.
-- Returns true when the game took the call.
function ns.Perform(token)
  if type(token) ~= "string" then return false end
  local api = C_ChatInfo and C_ChatInfo.PerformEmote
  if type(api) ~= "function" then api = DoEmote end
  if type(api) ~= "function" then return false end
  local ok = pcall(api, token)
  return ok
end

-- The page on show (a list of tokens); page 1 is db.emotes itself.
function ns.Page()
  if not ns.pages then return nil end
  return ns.pages[ns.db.page] or ns.pages[1]
end

-- Shows page n (clamped), saves it and redraws the bar.
function ns.SetPage(n)
  if not ns.db then return end
  ns.db.page = ns.ClampPage(n, #ns.pages)
  if ns.Refresh then ns.Refresh() end
end

-- After pages were added or deleted: saves them and keeps the page on show valid.
function ns.SavePages()
  ns.StorePages(ns.db, ns.pages)
  ns.db.page = ns.ClampPage(ns.db.page, #ns.pages)
end

-- Button i of the page on show was clicked.
function ns.Click(i)
  if not ns.db then return end
  local token = ns.Page()[i]
  if not token then return end
  if not ns.Perform(token) then
    ns.Print(string.format(L["The game did not run %s right now."], ns.Command(ns.Index(), token)))
  end
end

-- 1.3: runs a random emote of the page on show, never the one picked the time before (while the page has
-- two or more). The same way as a button, so it works in combat too. Returns the token, or nil and
-- "empty" when the page has no emote. The last pick is kept for the session only.
function ns.RandomEmote()
  if not ns.db then return nil end
  local token = ns.PickRandom(ns.Page(), ns.lastRandom, ns.Random)
  if not token then
    if #ns.pages > 1 then
      ns.Print(string.format(L["Page %d is empty."], ns.db.page))
    else
      ns.Print(L["The bar is empty. Add an emote with /emotebar add wave."])
    end
    return nil, "empty"
  end
  if ns.Perform(token) then
    ns.lastRandom = token
  else
    ns.Print(string.format(L["The game did not run %s right now."], ns.Command(ns.Index(), token)))
  end
  return token
end

local function onLogin()
  if type(EmoteBarDB) ~= "table" then EmoteBarDB = {} end
  local db = EmoteBarDB
  db.version = 1 -- the format of 1.0 is unchanged; 1.2 only adds morePages and page, 1.3 adds dice
  ns.pages = ns.CleanPages(db.emotes, db.morePages, ns.Index())
  ns.StorePages(db, ns.pages)
  db.page = ns.ClampPage(db.page, #ns.pages)
  db.locked = db.locked == true
  db.hidden = db.hidden == true
  if type(db.dice) ~= "boolean" then db.dice = true end -- 1.3: the dice button, shown unless turned off
  if type(db.point) ~= "table" then db.point = nil end
  ns.db = db
  if ns.CreateBar then ns.CreateBar() end
  if ns.Refresh then ns.Refresh() end
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame
frame:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then onLogin() end
end)
frame:RegisterEvent("PLAYER_LOGIN")
