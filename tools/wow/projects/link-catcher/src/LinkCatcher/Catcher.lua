local addonName, ns = ...
local L = ns.L

-- Chat events whose text players write themselves. System and combat messages are left alone.
ns.EVENTS = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE",
  "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
  "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
  "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
  "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
  "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_CHANNEL",
  "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
  "CHAT_MSG_COMMUNITIES_CHANNEL",
}

ns.store = ns.NewStore()

local PREFIX = "|c" .. ns.COLOR .. L["Link Catcher"] .. ":|r "
function ns.Print(text)
  DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. text)
end

function ns.Enabled()
  return ns.db ~= nil and ns.db.enabled ~= false
end

-- Every chat window runs the filter for the same message; the last result is reused.
local lastIn, lastOut
function ns.Filter(_, _, msg, ...)
  if not ns.Enabled() then return false end
  -- In instances the text can be secret: it is never read or changed, only passed on.
  if ns.IsSecret(msg) or type(msg) ~= "string" then return false end
  if msg ~= lastIn then
    lastIn = msg
    local from = ns.store.last
    lastOut = ns.Linkify(msg, ns.store)
    for id = from + 1, ns.store.last do ns.Record(ns.store.urls[id]) end
  end
  if lastOut == msg then return false end
  return false, lastOut, ...
end

-- 1.3: every caught address goes to the top of the saved link history, unless the player turned it off.
function ns.HistoryOn()
  return ns.db ~= nil and ns.db.keepHistory ~= false
end

function ns.Record(url)
  if ns.HistoryOn() then ns.AddHistory(ns.db.history, url) end
end

-- The chat filter moved into ChatFrameUtil in newer clients; the old global may still be there.
local function addFilter(event, fn)
  if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
    ChatFrameUtil.AddMessageEventFilter(event, fn)
    return true
  elseif ChatFrame_AddMessageEventFilter then
    ChatFrame_AddMessageEventFilter(event, fn)
    return true
  end
  return false
end

-- A click on one of our links. Both click paths below may report the same click; it opens once.
local lastLink, lastTime
function ns.OnClick(link, text)
  local id = ns.LinkId(link)
  if not id then return end
  local now = GetTime()
  if link == lastLink and now == lastTime then return end
  lastLink, lastTime = link, now
  local url = ns.store.urls[id] or ns.UrlFromText(text)
  if url then ns.ShowUrl(url) else ns.Print(L["This link is too old, it cannot be opened any more."]) end
end

local installed = false
function ns.Install()
  if installed then return end
  installed = true
  ns.filters = true
  for _, event in ipairs(ns.EVENTS) do
    if not addFilter(event, ns.Filter) then ns.filters = false end
  end
  -- Links of the type "addon" are reported through EventRegistry; SetItemRef is the older path.
  if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("SetItemRef", function(...) ns.OnClick(ns.PickLink(...)) end, ns)
  end
  if SetItemRef and hooksecurefunc then
    hooksecurefunc("SetItemRef", function(...) ns.OnClick(ns.PickLink(...)) end)
  end
end

local HISTORY_HELP = L["/linkcatcher history shows the last web links from chat, newest first (/linkcatcher history 2 opens the second one alone), /linkcatcher history clear forgets them, /linkcatcher history off stops keeping them. The history stays on your computer."]
local PRESS = L["Press Ctrl+C (Cmd+C on a Mac) to copy, Escape to close."]

local HELP = L["/linkcatcher copy shows the last lines of your main chat window to copy (/linkcatcher copy 50 for 50 lines), /linkcatcher tab the whole chat tab you have open (/linkcatcher tab 2 for the second tab), /linkcatcher on and /linkcatcher off switch the clickable links on and off. Click a link in chat to copy it."]

-- Opens the copy box with lines read from a chat window, or says why there is nothing to show.
local function showLines(title, lines, skipped)
  if not lines then return ns.Print(L["The chat window cannot be read."]) end
  if #lines == 0 then return ns.Print(L["There is nothing to copy."]) end
  local hint = PRESS
  if skipped > 0 then hint = string.format(L["%d hidden lines left out. "], skipped) .. hint end
  ns.ShowText(title, table.concat(lines, "\n"), hint)
end

function ns.Copy(arg)
  local lines, skipped = ns.CollectLines(DEFAULT_CHAT_FRAME, ns.LineCount(arg))
  showLines(L["Copy chat"], lines, skipped)
end

-- Name, shown and docked of a chat window as the game reports them. FCF_GetChatWindowInfo also
-- knows temporary whisper windows; GetChatWindowInfo only the numbered ones.
local function windowInfo(frame)
  local id = frame.GetID and frame:GetID()
  local info = FCF_GetChatWindowInfo or GetChatWindowInfo
  if ns.IsSecret(id) or type(id) ~= "number" or not info then return frame.name end
  local name, _, _, _, _, _, shown, _, docked = info(id)
  return name, shown, docked
end

function ns.MaxTabs()
  local n = NUM_CHAT_WINDOWS
  if ns.IsSecret(n) or type(n) ~= "number" then return 10 end
  return n
end

-- Every line of a chat tab: the one you are looking at, or the numbered one (ChatFrame<n>).
function ns.CopyTab(arg)
  local max = ns.MaxTabs()
  local n = ns.TabNumber(arg, max)
  if not n then return ns.Print(string.format(L["Chat tabs are numbered 1 to %d."], max)) end
  local frame
  if n == 0 then
    frame = SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME
  else
    frame = _G["ChatFrame" .. n]
    if type(frame) ~= "table" or not ns.TabInUse(windowInfo(frame)) then
      return ns.Print(string.format(L["Chat tab %d is not in use."], n))
    end
  end
  if type(frame) ~= "table" then return ns.Print(L["The chat window cannot be read."]) end
  local lines, skipped = ns.CollectLines(frame, nil)
  showLines(ns.TabTitle((windowInfo(frame))), lines, skipped)
end

-- The whole history in the copy box, newest first, or one link of it alone ("/linkcatcher history 2").
function ns.ShowHistory(arg)
  if not ns.HistoryOn() then return ns.Print(L["The link history is off right now."]) end
  local list = ns.db.history
  if #list == 0 then return ns.Print(L["The link history is empty."]) end
  arg = arg or ""
  if arg ~= "" then
    local n = ns.HistoryIndex(arg, #list)
    if not n then return ns.Print(string.format(L["Links in the history are numbered 1 to %d."], #list)) end
    return ns.ShowUrl(list[n])
  end
  ns.ShowText(L["Link history"], table.concat(list, "\n"), L["Newest first. "] .. PRESS, true)
end

-- Forgets every saved link. The box closes when it shows the history.
function ns.ClearHistory(text)
  local list = ns.db.history
  for i = #list, 1, -1 do list[i] = nil end
  local f = ns.Window()
  if f and f.history then f:Hide() end
  ns.Print(text or L["The link history is cleared."])
end

function ns.HistoryCommand(arg)
  local word = (arg or ""):lower()
  if word == "clear" then
    ns.ClearHistory()
  elseif word == "off" then
    ns.db.keepHistory = false
    ns.ClearHistory(L["The link history is off and cleared."])
  elseif word == "on" then
    ns.db.keepHistory = true
    ns.Print(L["Web links from chat are kept in the link history."])
  elseif word == "" or word:find("^%d+$") then
    ns.ShowHistory(word)
  else
    ns.Print(HISTORY_HELP)
  end
end

function ns.Command(input)
  local cmd, rest = strtrim(input or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "copy" then
    ns.Copy(rest)
  elseif cmd == "tab" then
    ns.CopyTab(rest)
  elseif cmd == "history" then
    ns.HistoryCommand(rest)
  elseif cmd == "on" or cmd == "off" then
    ns.db.enabled = cmd == "on"
    ns.Print(cmd == "on" and L["Web links in chat are clickable."] or L["Web links in chat stay plain text."])
  else
    ns.Print(HELP)
    ns.Print(HISTORY_HELP)
    if not ns.Enabled() then ns.Print(L["Clickable links are off right now."]) end
    if ns.filters == false then ns.Print(L["This game version does not let addons change chat lines, so links stay plain text."]) end
  end
end

SLASH_LINKCATCHER1 = "/linkcatcher"
SlashCmdList.LINKCATCHER = function(input) ns.Command(input) end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
  if name ~= addonName then return end
  self:UnregisterEvent("ADDON_LOADED")
  if type(LinkCatcherDB) ~= "table" then LinkCatcherDB = {} end
  if LinkCatcherDB.enabled == nil then LinkCatcherDB.enabled = true end
  -- 1.3: the history is new; saved data of 1.0 to 1.2 has none. A broken one is cleaned, not lost.
  if LinkCatcherDB.keepHistory == nil then LinkCatcherDB.keepHistory = true end
  LinkCatcherDB.history = LinkCatcherDB.keepHistory ~= false and ns.CleanHistory(LinkCatcherDB.history) or {}
  ns.db = LinkCatcherDB
  ns.Install()
end)
