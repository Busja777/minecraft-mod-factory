-- Tests for Link Catcher, run by tools/wow/client/run.lua.

-- The stand-in client has no chat filters, no link clicks and no chat history; this models them
-- the way the game's chat frame code calls them.
local game

local function client(opts)
  opts = opts or {}
  game = { filters = {}, callbacks = {}, lines = {}, itemRefs = 0 }
  local function add(event, fn)
    game.filters[event] = game.filters[event] or {}
    table.insert(game.filters[event], fn)
  end
  if opts.util then
    ChatFrameUtil = { AddMessageEventFilter = add }
  elseif not opts.noFilters then
    ChatFrame_AddMessageEventFilter = add
  end
  if not opts.noRegistry then
    EventRegistry = {
      RegisterCallback = function(_, event, fn, owner)
        game.callbacks[event] = game.callbacks[event] or {}
        table.insert(game.callbacks[event], { fn = fn, owner = owner })
      end,
    }
  end
  if not opts.noItemRef then
    SetItemRef = function(link, text, button, chatFrame)
      game.itemRefs = game.itemRefs + 1
      if link:sub(1, 6) == "addon:" and EventRegistry then
        for _, cb in ipairs(game.callbacks.SetItemRef or {}) do cb.fn(cb.owner, link, text, button, chatFrame) end
      end
    end
  end
  DEFAULT_CHAT_FRAME.GetNumMessages = function() return #game.lines end
  DEFAULT_CHAT_FRAME.GetMessageInfo = function(_, i) return game.lines[i], 1, 1, 1 end
end

local function boot(wow, opts, saved)
  client(opts)
  LinkCatcherDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "LinkCatcher")
  return ns
end

-- A chat message through every filter of its event, like the chat frame does it.
-- Returns the text that would be shown and the other arguments.
local function say(event, msg, author)
  local args = { msg, author or "Mira-Silvermoon", "", "", "", "", "", 0 }
  for _, fn in ipairs(game.filters[event] or {}) do
    local res = { fn({}, event, unpack(args)) }
    if res[1] then return nil end
    if res[2] ~= nil then args = { unpack(res, 2) } end
  end
  return args[1], args
end

-- The link of the n-th clickable address in a shown text.
local function linkOf(text, n)
  if type(n) ~= "number" then n = 1 end -- say() also returns its arguments
  local i = 0
  for data in text:gmatch("|H(addon:LinkCatcher:%d+)|h") do
    i = i + 1
    if i == n then return data end
  end
end

local function lastChat(wow) return wow.chat[#wow.chat] end

test("addon defines only its own globals", function(wow, installed, before)
  client()
  local mine = {}
  for k in pairs(_G) do mine[k] = true end
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "LinkCatcher")
  game.lines = { "hello" }
  wow.slash("/linkcatcher copy") -- creates the window
  local allowed = { LinkCatcherDB = true, LinkCatcherFrame = true, SLASH_LINKCATCHER1 = true }
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not mine[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
  eq(LinkCatcherFrame ~= nil, true, "the window exists")
end)

test("/lc stays with Level Clock, only /linkcatcher is registered", function(wow)
  boot(wow)
  eq(SLASH_LINKCATCHER1, "/linkcatcher")
  eq(SLASH_LINKCATCHER2, nil, "no second alias")
  for key in pairs(SlashCmdList) do
    for i = 1, 9 do
      local alias = _G["SLASH_" .. key .. i]
      if not alias then break end
      if alias:lower() == "/lc" then error("/lc is registered by " .. key) end
    end
  end
  eq(pcall(wow.slash, "/lc"), false, "/lc does not reach the addon")
end)

test("finds addresses with a scheme, with www. and bare ones with a known ending", function(wow)
  local ns = boot(wow)
  local function urls(text)
    local out = {}
    for _, hit in ipairs(ns.FindUrls(text)) do out[#out + 1] = hit[3] end
    return table.concat(out, " ")
  end
  eq(urls("see https://example.com/guide?a=1&b=2#top now"), "https://example.com/guide?a=1&b=2#top")
  eq(urls("HTTP://Example.COM"), "HTTP://Example.COM")
  eq(urls("www.wowhead.com/item=19019"), "www.wowhead.com/item=19019")
  eq(urls("join discord.gg/abc123 or raider.io"), "discord.gg/abc123 raider.io")
  eq(urls("two: a.com and https://b.org/x"), "a.com https://b.org/x")
  eq(urls("(see www.example.com/wiki/Foo_(bar))."), "www.example.com/wiki/Foo_(bar)")
  eq(urls("check example.com, then example.net!"), "example.com example.net")
end)

test("numbers, abbreviations, e-mails and odd words stay plain", function(wow)
  local ns = boot(wow)
  for _, text in ipairs({ "patch 1.5", "12.0.5 is out", "e.g. this", "lol.wtf", "mail me at someone@mail.com",
    "3.com", "https://", "www.", "http://localhost", "...", "word.x", "a..com", "ftp.example" }) do
    eq(#ns.FindUrls(text), 0, text)
  end
end)

test("a message becomes clickable, the rest of it stays as it was", function(wow)
  boot(wow)
  local shown = say("CHAT_MSG_SAY", "guide at www.example.com/guide, enjoy")
  eq(shown, "guide at |cff3fa9f5|Haddon:LinkCatcher:1|h[www.example.com/guide]|h|r, enjoy")
end)

test("item links, colours and textures in a message are not broken", function(wow)
  local ns = boot(wow)
  local item = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury, www.fake.com]|h|r"
  local msg = item .. " |TInterface\\Icons\\x.com:0|t |cffff0000red.com|r"
  local out = ns.Linkify(msg, ns.NewStore())
  eq(out:sub(1, #item), item, "item link untouched")
  eq(out:find("|TInterface\\Icons\\x.com:0|t", 1, true) ~= nil, true, "texture untouched")
  eq(out:find("|cffff0000|cff3fa9f5|Haddon:LinkCatcher:1|h[red.com]|h|r|r", 1, true) ~= nil, true, "address inside colour")
  eq(select(2, ns.Linkify("|Haddon:LinkCatcher:7|h[www.example.com]|h", ns.NewStore())), 0, "own links are not wrapped again")
end)

test("a message without an address is passed on untouched", function(wow)
  boot(wow)
  local msg, args = say("CHAT_MSG_GUILD", "lfg 1.5k gold", "Mira")
  eq(msg, "lfg 1.5k gold")
  eq(args[2], "Mira")
end)

test("the filter keeps the author and every other argument", function(wow)
  boot(wow)
  local msg, args = say("CHAT_MSG_WHISPER", "raider.io", "Mira-Silvermoon")
  eq(linkOf(msg) ~= nil, true)
  eq(args[2], "Mira-Silvermoon")
  eq(#args, 8)
end)

test("secret messages are never read or changed", function(wow)
  local ns = boot(wow)
  local secret = { secret = true }
  local calls = 0
  setmetatable(secret, { __index = function() calls = calls + 1 end, __eq = function() error("compared a secret") end })
  local res = { ns.Filter({}, "CHAT_MSG_INSTANCE_CHAT", secret, "Mira") }
  eq(#res, 1)
  eq(res[1], false)
  eq(calls, 0)
  local msg = say("CHAT_MSG_PARTY", secret)
  eq(msg, secret)
end)

test("every player chat event is filtered", function(wow)
  local ns = boot(wow)
  for _, event in ipairs(ns.EVENTS) do
    eq(#(game.filters[event] or {}), 1, event)
  end
  eq(game.filters.CHAT_MSG_SYSTEM, nil, "system messages are left alone")
  eq(linkOf(say("CHAT_MSG_BN_WHISPER", "www.example.com")) ~= nil, true)
end)

test("ChatFrameUtil is used when the client has it", function(wow)
  local ns = boot(wow, { util = true })
  eq(#game.filters.CHAT_MSG_SAY, 1)
  eq(ns.filters, true)
  eq(linkOf(say("CHAT_MSG_SAY", "example.com")) ~= nil, true)
end)

test("without a chat filter function nothing breaks and help says why", function(wow)
  local ns = boot(wow, { noFilters = true })
  eq(ns.filters, false)
  wow.slash("/linkcatcher")
  eq(lastChat(wow):find("does not let addons change chat lines", 1, true) ~= nil, true)
end)

test("the same message in several chat windows gets the same link", function(wow)
  boot(wow)
  local a = say("CHAT_MSG_CHANNEL", "www.example.com")
  local b = say("CHAT_MSG_CHANNEL", "www.example.com")
  eq(a, b)
  local c = say("CHAT_MSG_CHANNEL", "now raider.io")
  eq(linkOf(c), "addon:LinkCatcher:2")
end)

test("clicking a link opens the box with the address selected", function(wow)
  local ns = boot(wow)
  local msg = say("CHAT_MSG_SAY", "go https://example.com/a")
  local link = linkOf(msg)
  SetItemRef(link, msg, "LeftButton", DEFAULT_CHAT_FRAME)
  local f = ns.Window()
  eq(f:IsShown(), true)
  eq(f.box:GetText(), "https://example.com/a")
  eq(f.title:GetText(), "Link Catcher")
  eq(f.hint:GetText():find("Ctrl+C", 1, true) ~= nil, true)
end)

test("a click reported by both paths opens once; other links are ignored", function(wow)
  local ns = boot(wow)
  local opened = 0
  local show = ns.ShowUrl
  ns.ShowUrl = function(url) opened = opened + 1; show(url) end
  local link = linkOf(say("CHAT_MSG_SAY", "www.example.com"))
  SetItemRef(link, "", "LeftButton") -- the EventRegistry callback and the SetItemRef hook both run
  eq(opened, 1)
  wow.clock = wow.clock + 2
  SetItemRef(link, "", "LeftButton")
  eq(opened, 2, "a second click later opens again")
  SetItemRef("item:19019", "[Thunderfury]", "LeftButton")
  SetItemRef("addon:OtherAddon:1", "[x]", "LeftButton")
  eq(opened, 2)
end)

test("works with only the SetItemRef hook or only EventRegistry", function(wow)
  local ns = boot(wow, { noRegistry = true })
  local link = linkOf(say("CHAT_MSG_SAY", "www.example.com"))
  SetItemRef(link, "", "LeftButton")
  eq(ns.Window().box:GetText(), "www.example.com")
end)

test("only EventRegistry: the callback finds the link whatever comes first", function(wow)
  local ns = boot(wow, { noItemRef = true })
  local link = linkOf(say("CHAT_MSG_SAY", "www.example.com"))
  local cb = game.callbacks.SetItemRef[1]
  cb.fn(cb.owner, link, "", "LeftButton")
  eq(ns.Window().box:GetText(), "www.example.com")
  wow.clock = wow.clock + 1
  ns.Window():Hide()
  cb.fn(link, "", "LeftButton") -- without the owner in front
  eq(ns.Window():IsShown(), true)
end)

test("old links fall back to the address in the link text", function(wow)
  local ns = boot(wow)
  for i = 1, ns.MAX_URLS + 5 do say("CHAT_MSG_SAY", "site" .. i .. ".com") end
  eq(ns.store.urls[1], nil, "oldest forgotten")
  eq(ns.store.urls[ns.MAX_URLS + 5], "site505.com")
  SetItemRef("addon:LinkCatcher:1", "|cff3fa9f5|Haddon:LinkCatcher:1|h[site1.com]|h|r", "LeftButton")
  eq(ns.Window().box:GetText(), "site1.com")
  wow.clock = wow.clock + 1
  ns.Window():Hide()
  SetItemRef("addon:LinkCatcher:2", nil, "LeftButton")
  eq(ns.Window():IsShown(), false)
  eq(lastChat(wow):find("too old", 1, true) ~= nil, true)
end)

test("the box stays read only and Escape closes it", function(wow)
  local ns = boot(wow)
  ns.ShowUrl("www.example.com")
  local box = ns.Window().box
  box:SetText("typed")
  box.scripts.OnTextChanged(box, true)
  eq(box:GetText(), "www.example.com")
  box.scripts.OnEscapePressed(box)
  eq(ns.Window():IsShown(), false)
  eq(UISpecialFrames[1], "LinkCatcherFrame")
end)

test("codes are stripped for copying", function(wow)
  local ns = boot(wow)
  eq(ns.StripCodes("|cffa335ee|Hitem:19019|h[Thunderfury]|h|r drops"), "[Thunderfury] drops")
  eq(ns.StripCodes("go |cff3fa9f5|Haddon:LinkCatcher:3|h[www.example.com]|h|r now"), "go www.example.com now")
  eq(ns.StripCodes("|TInterface\\Icons\\x:0|t|A:raidicon:0:0|ahi|nthere"), "hi\nthere")
  eq(ns.StripCodes("a || b |cnIQ4:epic|r"), "a || b epic")
  eq(ns.StripCodes("[|Kq12|k]: hey"), "[(name)]: hey")
  eq(ns.StripCodes("plain 1.5"), "plain 1.5")
end)

test("/linkcatcher copy shows the last lines without codes and skips secret ones", function(wow)
  local ns = boot(wow)
  game.lines = { "one", "|cffff0000two|r", { secret = true }, "[Mira]: www.example.com" }
  wow.slash("/linkcatcher copy")
  local f = ns.Window()
  eq(f:IsShown(), true)
  eq(f.title:GetText(), "Copy chat")
  eq(f.box:GetText(), "one\ntwo\n[Mira]: www.example.com")
  eq(f.hint:GetText():find("1 hidden lines left out", 1, true) ~= nil, true)
  wow.slash("/linkcatcher copy 2")
  eq(f.box:GetText(), "[Mira]: www.example.com")
end)

test("line counts are clamped", function(wow)
  local ns = boot(wow)
  eq(ns.LineCount(""), 100)
  eq(ns.LineCount("abc"), 100)
  eq(ns.LineCount("0"), 1)
  eq(ns.LineCount("20.7"), 20)
  eq(ns.LineCount("9999"), 500)
end)

test("/linkcatcher copy with an empty or unreadable chat window", function(wow)
  local ns = boot(wow)
  wow.slash("/linkcatcher copy")
  eq(lastChat(wow):find("nothing to copy", 1, true) ~= nil, true)
  DEFAULT_CHAT_FRAME.GetMessageInfo = nil
  wow.slash("/linkcatcher copy")
  eq(lastChat(wow):find("cannot be read", 1, true) ~= nil, true)
  eq(ns.Window(), nil, "no window opened")
end)

test("/linkcatcher off and on switch the links and are saved", function(wow)
  boot(wow)
  eq(LinkCatcherDB.enabled, true)
  wow.slash("/linkcatcher OFF")
  eq(LinkCatcherDB.enabled, false)
  eq(say("CHAT_MSG_SAY", "www.example.com"), "www.example.com")
  wow.slash("/linkcatcher")
  eq(lastChat(wow):find("off right now", 1, true) ~= nil, true)
  wow.slash("/linkcatcher on")
  eq(LinkCatcherDB.enabled, true)
  eq(linkOf(say("CHAT_MSG_SAY", "www.example.com")) ~= nil, true)
end)

test("saved settings are kept, broken ones replaced", function(wow)
  local ns = boot(wow, nil, { enabled = false })
  eq(ns.Enabled(), false)
  eq(say("CHAT_MSG_SAY", "www.example.com"), "www.example.com")
  local ns2 = boot(wow, nil, "garbage")
  eq(type(LinkCatcherDB), "table")
  eq(ns2.Enabled(), true)
end)

test("help lists the commands", function(wow)
  boot(wow)
  wow.slash("/linkcatcher help")
  eq(wow.chat[#wow.chat - 1]:find("/linkcatcher copy", 1, true) ~= nil, true)
  eq(wow.chat[#wow.chat - 1]:find("/linkcatcher off", 1, true) ~= nil, true)
  eq(lastChat(wow):find("/linkcatcher history clear", 1, true) ~= nil, true, "1.3: the history line follows")
end)

-- 1.1: German ------------------------------------------------------------------------------------------

local P = "|c" .. "ff3fa9f5" .. "Link Catcher:|r "

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

local function german(wow, opts, saved)
  wow.locale = "deDE"
  return boot(wow, opts, saved)
end

test("German client: the help and the switches in German, the command words stay English", function(wow)
  german(wow)
  wow.slash("/linkcatcher")
  eq(wow.chat[#wow.chat - 1], P .. "/linkcatcher copy zeigt die letzten Zeilen deines Hauptchatfensters zum Kopieren (/linkcatcher copy 50 für 50 Zeilen), /linkcatcher tab den ganzen Chat-Tab, den du offen hast (/linkcatcher tab 2 für den zweiten Tab), /linkcatcher on und /linkcatcher off schalten die anklickbaren Links ein und aus. Klicke auf einen Link im Chat, um ihn zu kopieren.")
  wow.slash("/linkcatcher aus")
  eq(LinkCatcherDB.enabled, true, "German command words are not commands")
  wow.slash("/linkcatcher off")
  eq(lastChat(wow), P .. "Weblinks im Chat bleiben einfacher Text.")
  wow.slash("/linkcatcher")
  eq(lastChat(wow), P .. "Anklickbare Links sind gerade ausgeschaltet.")
  wow.slash("/linkcatcher on")
  eq(lastChat(wow), P .. "Weblinks im Chat sind anklickbar.")
  ChatFrame_AddMessageEventFilter = nil -- a client without chat filters
  german(wow, { noFilters = true })
  wow.slash("/linkcatcher")
  eq(lastChat(wow), P .. "Diese Spielversion lässt Addons keine Chatzeilen ändern, deshalb bleiben Links einfacher Text.")
end)

test("German client: the link box and an old link in German", function(wow)
  local ns = german(wow)
  local msg = say("CHAT_MSG_SAY", "schau auf www.example.de nach")
  eq(msg, "schau auf " .. ns.Link(1, "www.example.de") .. " nach", "German messages get their links too")
  SetItemRef(linkOf(msg), msg, "LeftButton")
  local f = ns.Window()
  eq(f.title:GetText(), "Link Catcher")
  eq(f.box:GetText(), "www.example.de")
  eq(f.hint:GetText(), "Drücke Strg+C (Cmd+C am Mac) zum Kopieren, Esc zum Schließen.")
  wow.clock = wow.clock + 1
  SetItemRef("addon:LinkCatcher:99", nil, "LeftButton")
  eq(lastChat(wow), P .. "Dieser Link ist zu alt, er lässt sich nicht mehr öffnen.")
end)

test("German client: copying the chat in German", function(wow)
  local ns = german(wow)
  wow.slash("/linkcatcher copy")
  eq(lastChat(wow), P .. "Es gibt nichts zu kopieren.")
  game.lines = { "eins", { secret = true }, "[|Kq12|k]: hallo" }
  wow.slash("/linkcatcher copy")
  local f = ns.Window()
  eq(f.title:GetText(), "Chat kopieren")
  eq(f.box:GetText(), "eins\n[(Name)]: hallo")
  eq(f.hint:GetText(), "1 verborgene Zeilen ausgelassen. Drücke Strg+C (Cmd+C am Mac) zum Kopieren, Esc zum Schließen.")
  DEFAULT_CHAT_FRAME.GetMessageInfo = nil
  wow.slash("/linkcatcher copy")
  eq(lastChat(wow), P .. "Das Chatfenster lässt sich nicht lesen.")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  local ns = german(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
  end
  eq(n, 27, "every text on screen has its German one")
  eq(ns.L["%d hidden lines left out. "]:sub(-1), " ", "the hint after it keeps its space")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enUS"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  game.lines = { "one", { secret = true } }
  wow.slash("/linkcatcher copy")
  eq(ns.Window().title:GetText(), "Copy chat")
  eq(ns.Window().hint:GetText(), "1 hidden lines left out. Press Ctrl+C (Cmd+C on a Mac) to copy, Escape to close.")
  wow.slash("/linkcatcher off")
  eq(lastChat(wow), P .. "Web links in chat stay plain text.")
end)

-- 1.2: the whole chat tab -------------------------------------------------------------------------------

-- Chat windows as the game has them: ChatFrame1..n with their lines, GetChatWindowInfo per window
-- (name, fontSize, r, g, b, alpha, shown, locked, docked) and the tab the player looks at.
local function tabs(list, selected)
  NUM_CHAT_WINDOWS = 10
  game.windows = {}
  for i, w in ipairs(list) do
    local frame = i == 1 and DEFAULT_CHAT_FRAME or {}
    frame.GetID = function() return i end
    frame.GetNumMessages = function() return #w.lines end
    frame.GetMessageInfo = function(_, k) return w.lines[k], 1, 1, 1 end
    _G["ChatFrame" .. i] = frame
    game.windows[i] = w
  end
  GetChatWindowInfo = function(id)
    local w = game.windows[id]
    if not w then return "", 14, 0, 0, 0, 0, false, false, nil end
    return w.name, 14, 0, 0, 0, 0, w.shown ~= false, false, w.docked
  end
  SELECTED_CHAT_FRAME = _G["ChatFrame" .. (selected or 1)]
end

local function many(n, word)
  local out = {}
  for i = 1, n do out[i] = word .. " " .. i end
  return out
end

test("/linkcatcher tab copies every line of the tab you have open, not only the last 100", function(wow)
  local ns = boot(wow)
  tabs({ { name = "General", lines = many(30, "general"), docked = 1 },
         { name = "Guild", lines = many(700, "guild"), docked = 2 } }, 2)
  wow.slash("/linkcatcher tab")
  local f = ns.Window()
  eq(f:IsShown(), true)
  eq(f.title:GetText(), "Copy tab: Guild")
  local text = f.box:GetText()
  eq(select(2, text:gsub("\n", "")) + 1, 700, "all 700 lines, more than /linkcatcher copy allows")
  eq(text:sub(1, 8), "guild 1\n", "starts with the oldest line")
  eq(text:sub(-9), "guild 700", "ends with the newest line")
  eq(f.hint:GetText(), "Press Ctrl+C (Cmd+C on a Mac) to copy, Escape to close.")
end)

test("/linkcatcher copy still reads the main chat window, not the open tab", function(wow)
  local ns = boot(wow)
  tabs({ { name = "General", lines = many(150, "general"), docked = 1 },
         { name = "Guild", lines = { "guild 1" }, docked = 2 } }, 2)
  wow.slash("/linkcatcher copy")
  local text = ns.Window().box:GetText()
  eq(ns.Window().title:GetText(), "Copy chat")
  eq(select(2, text:gsub("\n", "")) + 1, 100)
  eq(text:sub(1, 10), "general 51")
end)

test("/linkcatcher tab 2 copies a numbered tab, whichever is open", function(wow)
  local ns = boot(wow)
  tabs({ { name = "General", lines = { "hello" }, docked = 1 },
         { name = "Trade", lines = { "|cffa335ee|Hitem:19019|h[Thunderfury]|h|r wts", "[Mira]: |cff3fa9f5|Haddon:LinkCatcher:4|h[raider.io]|h|r" }, docked = 2 } }, 1)
  wow.slash("/linkcatcher tab 2")
  eq(ns.Window().title:GetText(), "Copy tab: Trade")
  eq(ns.Window().box:GetText(), "[Thunderfury] wts\n[Mira]: raider.io", "codes stripped like in /linkcatcher copy")
  wow.slash("/linkcatcher TAB 1")
  eq(ns.Window().box:GetText(), "hello", "command word in any case")
end)

test("/linkcatcher tab skips secret lines and says how many", function(wow)
  local ns = boot(wow)
  tabs({ { name = "Instance", lines = { "pull now", { secret = true }, { secret = true }, "gg" }, docked = 1 } })
  wow.slash("/linkcatcher tab")
  eq(ns.Window().box:GetText(), "pull now\ngg")
  eq(ns.Window().hint:GetText():sub(1, 26), "2 hidden lines left out. P")
end)

test("/linkcatcher tab with a wrong number, an unused tab or an empty tab", function(wow)
  local ns = boot(wow)
  tabs({ { name = "General", lines = {}, docked = 1 },
         { name = "Old", lines = { "x" }, shown = false } })
  for _, arg in ipairs({ "0", "11", "abc", "2.5", "-1" }) do
    wow.slash("/linkcatcher tab " .. arg)
    eq(lastChat(wow), P .. "Chat tabs are numbered 1 to 10.", arg)
  end
  wow.slash("/linkcatcher tab 2")
  eq(lastChat(wow), P .. "Chat tab 2 is not in use.", "closed tab")
  wow.slash("/linkcatcher tab 5")
  eq(lastChat(wow), P .. "Chat tab 5 is not in use.", "never created")
  wow.slash("/linkcatcher tab")
  eq(lastChat(wow), P .. "There is nothing to copy.")
  eq(ns.Window(), nil, "no window opened")
end)

test("/linkcatcher tab without the client's tab functions falls back to the main window", function(wow)
  local ns = boot(wow)
  game.lines = { "one", "two" }
  wow.slash("/linkcatcher tab")
  eq(ns.Window().title:GetText(), "Copy tab", "no name known")
  eq(ns.Window().box:GetText(), "one\ntwo")
  wow.slash("/linkcatcher tab 3")
  eq(lastChat(wow), P .. "Chat tab 3 is not in use.", "no ChatFrame3")
  DEFAULT_CHAT_FRAME.GetNumMessages = nil
  wow.slash("/linkcatcher tab")
  eq(lastChat(wow), P .. "The chat window cannot be read.")
end)

test("a temporary whisper window: FCF_GetChatWindowInfo names it", function(wow)
  local ns = boot(wow)
  tabs({ { name = "General", lines = { "a" }, docked = 1 } })
  local whisper = { GetID = function() return 11 end, GetNumMessages = function() return 1 end,
    GetMessageInfo = function() return "Mira whispers: hi", 1, 1, 1 end }
  SELECTED_CHAT_FRAME = whisper
  FCF_GetChatWindowInfo = function(id) if id == 11 then return "Mira", 14, 0, 0, 0, 0, true, false, 1 end end
  wow.slash("/linkcatcher tab")
  eq(ns.Window().title:GetText(), "Copy tab: Mira")
  eq(ns.Window().box:GetText(), "Mira whispers: hi")
end)

test("pure tab helpers: numbers, tabs in use and titles", function(wow)
  local ns = boot(wow)
  eq(ns.TabNumber("", 10), 0)
  eq(ns.TabNumber(nil, 10), 0)
  eq(ns.TabNumber("10", 10), 10)
  eq(ns.TabNumber("010", 10), 10)
  eq(ns.TabNumber("11", 10), nil)
  eq(ns.TabNumber("1 2", 10), nil)
  local secret = { secret = true }
  eq(ns.TabInUse("Guild", true, nil), true)
  eq(ns.TabInUse("Guild", false, 3), true, "docked counts")
  eq(ns.TabInUse("", false, nil), false)
  eq(ns.TabInUse("Old", false, nil), false)
  eq(ns.TabInUse(nil, nil, nil), true, "nothing known: try it")
  eq(ns.TabInUse(secret, false, nil), true, "secret values are never compared")
  eq(ns.TabTitle("  Guild "), "Copy tab: Guild")
  eq(ns.TabTitle("|cffff0000Raid|r"), "Copy tab: Raid")
  eq(ns.TabTitle("100%s"), "Copy tab: 100%s")
  eq(ns.TabTitle(""), "Copy tab")
  eq(ns.TabTitle(secret), "Copy tab")
  eq(ns.TabTitle(nil), "Copy tab")
  local lines = ns.CollectLines({ GetNumMessages = function() return secret end, GetMessageInfo = function() end })
  eq(lines, nil, "a secret line count is not read")
end)

test("German client: the whole tab in German", function(wow)
  local ns = german(wow)
  tabs({ { name = "Allgemein", lines = { "hallo", { secret = true } }, docked = 1 } })
  wow.slash("/linkcatcher tab")
  eq(ns.Window().title:GetText(), "Tab kopieren: Allgemein")
  eq(ns.Window().hint:GetText(), "1 verborgene Zeilen ausgelassen. Drücke Strg+C (Cmd+C am Mac) zum Kopieren, Esc zum Schließen.")
  wow.slash("/linkcatcher tab 12")
  eq(lastChat(wow), P .. "Chat-Tabs sind von 1 bis 10 nummeriert.")
  wow.slash("/linkcatcher tab 4")
  eq(lastChat(wow), P .. "Chat-Tab 4 wird nicht benutzt.")
  GetChatWindowInfo = nil
  ChatFrame1.GetID = nil
  wow.slash("/linkcatcher tab")
  eq(ns.Window().title:GetText(), "Tab kopieren")
end)

test("1.0 and 1.1 settings are kept by 1.2 and help names the new command", function(wow)
  local ns = boot(wow, nil, { enabled = false, extra = "kept" })
  eq(ns.Enabled(), false)
  eq(LinkCatcherDB.extra, "kept", "nothing unknown is deleted")
  wow.slash("/linkcatcher tab")
  eq(LinkCatcherDB.enabled, false, "copying a tab changes no setting")
  wow.slash("/linkcatcher")
  eq(wow.chat[#wow.chat - 2]:find("/linkcatcher tab 2", 1, true) ~= nil, true)
  eq(lastChat(wow):find("off right now", 1, true) ~= nil, true)
end)

-- 1.3: the link history ---------------------------------------------------------------------------------

local function list(t) return table.concat(t, " ") end

test("pure history: newest first, each address once, at most 50", function(wow)
  local ns = boot(wow)
  local h = {}
  eq(ns.AddHistory(h, "a.com"), true)
  ns.AddHistory(h, "b.com")
  ns.AddHistory(h, "c.com")
  eq(list(h), "c.com b.com a.com")
  ns.AddHistory(h, "a.com")
  eq(list(h), "a.com c.com b.com", "a link seen again moves to the top instead of appearing twice")
  ns.AddHistory(h, "A.com")
  eq(#h, 4, "addresses are kept as written, paths can depend on case")
  for i = 1, 60 do ns.AddHistory(h, "site" .. i .. ".com") end
  eq(#h, ns.MAX_HISTORY)
  eq(ns.MAX_HISTORY, 50)
  eq(h[1], "site60.com")
  eq(h[50], "site11.com", "the oldest fall out")
  local secret = { secret = true }
  for _, bad in ipairs({ "", 5, nil, "a|b.com", secret }) do eq(ns.AddHistory(h, bad), false, tostring(bad)) end
  eq(#h, 50)
end)

test("pure history: saved lists are cleaned, not lost", function(wow)
  local ns = boot(wow)
  eq(#ns.CleanHistory(nil), 0)
  eq(#ns.CleanHistory("garbage"), 0)
  eq(#ns.CleanHistory({ secret = true }), 0, "a secret value is not walked")
  eq(list(ns.CleanHistory({ "new.com", 7, "", "x|cffff0000.com", "old.com", "new.com", { "t" } })), "new.com old.com",
    "broken entries and doubles go, the newer double stays")
  local long = {}
  for i = 1, 80 do long[i] = "site" .. i .. ".com" end
  local clean = ns.CleanHistory(long)
  eq(#clean, 50)
  eq(clean[50], "site50.com", "the newest 50 stay")
  eq(ns.HistoryIndex("2", 3), 2)
  eq(ns.HistoryIndex("03", 3), 3)
  for _, bad in ipairs({ "0", "4", "-1", "1.5", "x", "", nil }) do eq(ns.HistoryIndex(bad, 3), nil, tostring(bad)) end
end)

test("caught links are saved in the history, newest first, each once", function(wow)
  boot(wow)
  say("CHAT_MSG_SAY", "see a.com and www.b.org/x")
  say("CHAT_MSG_GUILD", "https://c.net/guide")
  say("CHAT_MSG_GUILD", "https://c.net/guide") -- the same line in a second chat window
  eq(list(LinkCatcherDB.history), "https://c.net/guide www.b.org/x a.com")
  say("CHAT_MSG_PARTY", "again a.com")
  eq(list(LinkCatcherDB.history), "a.com https://c.net/guide www.b.org/x", "seen again: moves up")
  say("CHAT_MSG_SAY", "no address, 1.5k gold")
  eq(#LinkCatcherDB.history, 3)
  local saved = LinkCatcherDB
  eq(saved.author, nil)
  for k in pairs(saved) do
    if k ~= "enabled" and k ~= "history" and k ~= "keepHistory" then error("saves more than it needs: " .. k) end
  end
end)

test("secret messages and switched-off links never reach the history", function(wow)
  local ns = boot(wow)
  local secret = { secret = true }
  setmetatable(secret, { __index = function() error("read a secret") end })
  say("CHAT_MSG_INSTANCE_CHAT", secret)
  eq(#LinkCatcherDB.history, 0)
  wow.slash("/linkcatcher off")
  say("CHAT_MSG_SAY", "www.example.com")
  eq(#LinkCatcherDB.history, 0)
  eq(ns.HistoryOn(), true, "switching the links off leaves the history setting alone")
end)

test("the history survives a reload and opens in the box", function(wow)
  boot(wow)
  say("CHAT_MSG_SAY", "old.com")
  say("CHAT_MSG_SAY", "https://new.com/a")
  local saved = LinkCatcherDB
  local ns = boot(wow, nil, saved) -- the next session reads what the last one saved
  eq(list(LinkCatcherDB.history), "https://new.com/a old.com")
  wow.slash("/linkcatcher history")
  local f = ns.Window()
  eq(f:IsShown(), true)
  eq(f.title:GetText(), "Link history")
  eq(f.box:GetText(), "https://new.com/a\nold.com")
  eq(f.hint:GetText(), "Newest first. Press Ctrl+C (Cmd+C on a Mac) to copy, Escape to close.")
  eq(f.clearButton:IsShown(), true, "clear button with the history")
  wow.slash("/linkcatcher HISTORY 2")
  eq(f.title:GetText(), "Link Catcher")
  eq(f.box:GetText(), "old.com", "one link alone, selected to copy")
  eq(f.clearButton:IsShown(), false, "no clear button for a single link")
end)

test("/linkcatcher history with a wrong number or an empty history", function(wow)
  local ns = boot(wow)
  wow.slash("/linkcatcher history")
  eq(lastChat(wow), P .. "The link history is empty.")
  wow.slash("/linkcatcher history 1")
  eq(lastChat(wow), P .. "The link history is empty.")
  eq(ns.Window(), nil, "no window opened")
  say("CHAT_MSG_SAY", "a.com b.com")
  for _, arg in ipairs({ "0", "3", "10" }) do
    wow.slash("/linkcatcher history " .. arg)
    eq(lastChat(wow), P .. "Links in the history are numbered 1 to 2.", arg)
  end
  wow.slash("/linkcatcher history what")
  eq(lastChat(wow):find("/linkcatcher history clear forgets them", 1, true) ~= nil, true, "unknown word: the history help")
  eq(ns.Window(), nil)
end)

test("/linkcatcher history clear forgets every link and closes the history box", function(wow)
  local ns = boot(wow)
  say("CHAT_MSG_SAY", "a.com")
  wow.slash("/linkcatcher history")
  wow.slash("/linkcatcher history clear")
  eq(#LinkCatcherDB.history, 0)
  eq(ns.Window():IsShown(), false)
  eq(lastChat(wow), P .. "The link history is cleared.")
  say("CHAT_MSG_SAY", "b.com")
  eq(list(LinkCatcherDB.history), "b.com", "new links are kept again")
  ns.ShowUrl("b.com")
  wow.slash("/linkcatcher history clear")
  eq(ns.Window():IsShown(), true, "a single link box stays open")
  eq(LinkCatcherDB.keepHistory, true)
end)

test("the window's buttons open and clear the history", function(wow)
  local ns = boot(wow)
  say("CHAT_MSG_SAY", "go www.example.com")
  SetItemRef(linkOf(say("CHAT_MSG_SAY", "and raider.io")), "", "LeftButton")
  local f = ns.Window()
  eq(f.box:GetText(), "raider.io")
  eq(f.historyButton:GetText(), "Link history")
  eq(f.clearButton:IsShown(), false)
  f.historyButton:Click()
  eq(f.title:GetText(), "Link history")
  eq(f.box:GetText(), "raider.io\nwww.example.com")
  eq(f.clearButton:GetText(), "Clear history")
  f.clearButton:Click()
  eq(#LinkCatcherDB.history, 0)
  eq(f:IsShown(), false)
  f:Show()
  f.historyButton:Click()
  eq(lastChat(wow), P .. "The link history is empty.")
end)

test("/linkcatcher history off clears and stops keeping links, on starts again; the choice is saved", function(wow)
  local ns = boot(wow)
  say("CHAT_MSG_SAY", "a.com")
  wow.slash("/linkcatcher history off")
  eq(LinkCatcherDB.keepHistory, false)
  eq(#LinkCatcherDB.history, 0)
  eq(lastChat(wow), P .. "The link history is off and cleared.")
  eq(linkOf(say("CHAT_MSG_SAY", "b.com")) ~= nil, true, "links stay clickable")
  eq(#LinkCatcherDB.history, 0, "nothing kept")
  wow.slash("/linkcatcher history")
  eq(lastChat(wow), P .. "The link history is off right now.")
  eq(ns.Window(), nil)
  boot(wow, nil, { enabled = true, keepHistory = false, history = { "left.com" } })
  eq(LinkCatcherDB.keepHistory, false, "off is kept after a reload")
  eq(#LinkCatcherDB.history, 0, "an off history holds nothing")
  wow.slash("/linkcatcher history on")
  eq(lastChat(wow), P .. "Web links from chat are kept in the link history.")
  say("CHAT_MSG_SAY", "c.com")
  eq(list(LinkCatcherDB.history), "c.com")
end)

test("1.2 saved data works in 1.3: settings kept, an empty history added, a broken one cleaned", function(wow)
  local ns = boot(wow, nil, { enabled = false, extra = "kept" })
  eq(ns.Enabled(), false)
  eq(LinkCatcherDB.extra, "kept")
  eq(LinkCatcherDB.keepHistory, true, "the history is on for players coming from 1.2")
  eq(type(LinkCatcherDB.history), "table")
  eq(#LinkCatcherDB.history, 0)
  boot(wow, nil, { enabled = true, history = "garbage" })
  eq(#LinkCatcherDB.history, 0)
  boot(wow, nil, { history = { "a.com", 3, "a.com", "b|r.com", "b.com" }, keepHistory = "yes" })
  eq(list(LinkCatcherDB.history), "a.com b.com")
  eq(LinkCatcherDB.enabled, true)
  say("CHAT_MSG_SAY", "c.com")
  eq(list(LinkCatcherDB.history), "c.com a.com b.com", "an odd saved switch counts as on")
end)

test("German client: the link history in German", function(wow)
  local ns = german(wow)
  wow.slash("/linkcatcher history")
  eq(lastChat(wow), P .. "Der Link-Verlauf ist leer.")
  say("CHAT_MSG_SAY", "a.de b.de")
  wow.slash("/linkcatcher history")
  local f = ns.Window()
  eq(f.title:GetText(), "Link-Verlauf")
  eq(f.hint:GetText(), "Neueste zuerst. Drücke Strg+C (Cmd+C am Mac) zum Kopieren, Esc zum Schließen.")
  eq(f.historyButton:GetText(), "Link-Verlauf")
  eq(f.clearButton:GetText(), "Verlauf löschen")
  wow.slash("/linkcatcher history 5")
  eq(lastChat(wow), P .. "Die Links im Verlauf sind von 1 bis 2 nummeriert.")
  wow.slash("/linkcatcher history clear")
  eq(lastChat(wow), P .. "Der Link-Verlauf ist gelöscht.")
  wow.slash("/linkcatcher history off")
  eq(lastChat(wow), P .. "Der Link-Verlauf ist ausgeschaltet und gelöscht.")
  wow.slash("/linkcatcher history")
  eq(lastChat(wow), P .. "Der Link-Verlauf ist gerade ausgeschaltet.")
  wow.slash("/linkcatcher history on")
  eq(lastChat(wow), P .. "Weblinks aus dem Chat werden im Link-Verlauf behalten.")
  wow.slash("/linkcatcher")
  eq(lastChat(wow), P .. "/linkcatcher history zeigt die letzten Weblinks aus dem Chat, die neuesten zuerst (/linkcatcher history 2 öffnet den zweiten einzeln), /linkcatcher history clear vergisst sie, /linkcatcher history off hört auf, sie zu behalten. Der Verlauf bleibt auf deinem Computer.")
end)
