-- Tests for Emote Bar, run by tools/wow/client/run.lua.

-- The game's emote constants, a part of the real list (Retail 12.1.5): EMOTE<i>_TOKEN from
-- Blizzard_ChatFrameBase/Mainline/ChatEmoteConstants.lua, EMOTE<i>_CMD<j> from GlobalStrings (enUS, deDE).
local ENGLISH = {
  [1] = { "AGREE", "/agree", "/agree" },
  [2] = { "AMAZE", "/amaze", "/amaze" },
  [3] = { "ANGRY", "/angry", "/mad", "/angry", "/mad" },
  [4] = { "APOLOGIZE", "/apologize", "/sorry", "/apologize", "/sorry" },
  [5] = { "APPLAUD", "/applaud", "/bravo", "/applause", "/applaud", "/bravo", "/applause" },
  [17] = { "BOW", "/bow", "/bow" },
  [19] = { "BYE", "/bye", "/goodbye", "/farewell", "/bye", "/goodbye", "/farewell" },
  [21] = { "CHEER", "/cheer", "/cheer", "/woot", "/woot" },
  [35] = { "DANCE", "/dance", "/dance" },
  [56] = { "HELLO", "/hello", "/hi", "/hello", "/hi" },
  [57] = { "HUG", "/hug", "/hug", "/hug" },
  [61] = { "LAUGH", "/laugh", "/lol", "/laugh", "/lol" },
  [98] = { "THANK", "/thank", "/thanks", "/ty", "/thank", "/thanks", "/ty" },
  [102] = { "WAVE", "/wave", "/wave" },
  [454] = { "FORTHEALLIANCE", "/forthealliance", "/forthealliance" },
  [628] = { "LEAN", "/lean", "/lean" },
}

-- The German client: the first command is German, the English ones still work.
local GERMAN = {
  [1] = { "AGREE", "/zustimmen", "/agree" },
  [17] = { "BOW", "/verbeugen", "/bow" },
  [19] = { "BYE", "/tschüss", "/lebtwohl", "/verabschieden", "/bye", "/goodbye", "/farewell" },
  [21] = { "CHEER", "/jubeln", "/cheer", "/woot", "/woot" },
  [35] = { "DANCE", "/tanzen", "/dance" },
  [56] = { "HELLO", "/hallo", "/hi", "/hello", "/hi" },
  [61] = { "LAUGH", "/lachen", "/lol", "/laugh", "/lol" },
  [98] = { "THANK", "/danken", "/Danke", "/ds", "/thank", "/thanks", "/ty" },
  [102] = { "WAVE", "/winken", "/wave" },
}

-- The parts of the game the stand-in client lacks: the emote constants, MAXEMOTEINDEX,
-- C_ChatInfo.PerformEmote and DoEmote. game.performed records every emote the addon runs.
local game

local function model(opts)
  opts = opts or {}
  game = { performed = {}, old = {} }
  local list = opts.list or ENGLISH
  if not opts.noEmotes then
    for i, e in pairs(list) do
      _G["EMOTE" .. i .. "_TOKEN"] = e[1]
      for j = 2, #e do _G["EMOTE" .. i .. "_CMD" .. (j - 1)] = e[j] end
    end
    MAXEMOTEINDEX = 628
  end
  if not opts.noPerform then
    C_ChatInfo = {
      PerformEmote = function(emote, target, suppress)
        if opts.refuse then error("restricted") end
        game.performed[#game.performed + 1] = { emote = emote, target = target, suppress = suppress }
        return true
      end,
    }
  end
  if opts.doEmote then
    DoEmote = function(emote) game.old[#game.old + 1] = emote end
  end
end

local function boot(wow, opts)
  model(opts)
  if opts and opts.saved then EmoteBarDB = opts.saved end
  if opts and opts.locale then wow.locale = opts.locale end
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "EmoteBar")
  wow.fire("PLAYER_LOGIN")
  return ns
end

local PREFIX = "|cffffd100Emote Bar:|r "
local function last(wow)
  local line = wow.chat[#wow.chat] or ""
  if line:sub(1, #PREFIX) == PREFIX then return line:sub(#PREFIX + 1) end
  return line
end

-- The labels of the visible buttons, in order.
local function labels(ns)
  local out = {}
  for _, b in ipairs(ns.Buttons()) do
    if b:IsShown() then out[#out + 1] = b:GetText() end
  end
  return table.concat(out, ",")
end

local function list(ns) return table.concat(ns.db.emotes, ",") end

test("addon defines only its own globals", function(wow, installed, before)
  local ns = boot(wow, { doEmote = true })
  wow.slash("/emotebar add bow")
  wow.slash("/emotebar remove 1")
  wow.slash("/emotebar list")
  wow.slash("/emotebar lock")
  wow.slash("/eb")
  wow.slash("/eb help")
  ns.Buttons()[1]:Click()
  EmoteBarFrame.scripts.OnEnter(EmoteBarFrame)
  ns.Buttons()[1].scripts.OnEnter(ns.Buttons()[1])
  local allowed = { EmoteBarDB = true, EmoteBarFrame = true, SLASH_EMOTEBAR1 = true, SLASH_EMOTEBAR2 = true,
    C_ChatInfo = true, DoEmote = true, MAXEMOTEINDEX = true } -- the last three are the test's model
  for k in pairs(_G) do
    local fake = type(k) == "string" and k:match("^EMOTE%d+_[A-Z]+%d*$")
    if not before[k] and not installed[k] and not allowed[k] and not fake then error("unexpected global " .. tostring(k)) end
  end
end)

test("core: the emote list is read from the game's constants", function(wow)
  local ns = boot(wow)
  local index = ns.Index()
  eq(index.count, 16)
  eq(index.byCommand["wave"], "WAVE")
  eq(index.byCommand["hi"], "HELLO")
  eq(index.byCommand["ty"], "THANK")
  eq(index.byCommand["woot"], "CHEER")
  eq(index.byCommand["lean"], "LEAN", "the last index of 12.1.5 is read")
  eq(index.label["THANK"], "thank", "the label is the first command")
  eq(index.label["APPLAUD"], "applaud")
  -- holes between indices, a token without commands, a secret value and MAXEMOTEINDEX above the scan
  local g = {
    EMOTE1_TOKEN = "AGREE", EMOTE1_CMD1 = "/agree",
    EMOTE5_TOKEN = "NOCOMMAND",
    EMOTE7_TOKEN = { secret = true }, EMOTE7_CMD1 = "/secret",
    EMOTE1200_TOKEN = "LATE", EMOTE1200_CMD1 = "/late",
  }
  local small = ns.BuildIndex(function(name) return g[name] end, 1200)
  eq(small.count, 2)
  eq(small.label["NOCOMMAND"], nil, "a token without a command is not an emote you can type")
  eq(small.byCommand["secret"], nil, "a secret value is skipped")
  eq(small.byCommand["late"], "LATE")
  eq(ns.BuildIndex(nil, 10).count, 0)
end)

test("core: emotes are found by command, with or without slash, or by token", function(wow)
  local ns = boot(wow)
  local index = ns.Index()
  eq(ns.Resolve(index, "wave"), "WAVE")
  eq(ns.Resolve(index, "/wave"), "WAVE")
  eq(ns.Resolve(index, "  /Wave "), "WAVE")
  eq(ns.Resolve(index, "WAVE"), "WAVE")
  eq(ns.Resolve(index, "/hi"), "HELLO")
  eq(ns.Resolve(index, "thanks"), "THANK")
  eq(ns.Resolve(index, "forthealliance"), "FORTHEALLIANCE")
  eq(ns.Resolve(index, "fly"), nil)
  eq(ns.Resolve(index, ""), nil)
  eq(ns.Resolve(index, "/"), nil)
  eq(ns.Resolve(index, "wave hello"), nil)
  eq(ns.Resolve(index, nil), nil)
  eq(ns.Label(index, "HELLO"), "hello")
  eq(ns.Command(index, "LAUGH"), "/laugh")
  eq(ns.Label(index, "GONE"), "gone", "a token the game lacks is shown by its name")
end)

test("german client: german and english commands are accepted, the token is stored", function(wow)
  local ns = boot(wow, { list = GERMAN, locale = "deDE" })
  local index = ns.Index()
  eq(ns.Resolve(index, "/winken"), "WAVE")
  eq(ns.Resolve(index, "wave"), "WAVE")
  eq(ns.Resolve(index, "Danke"), "THANK")
  eq(ns.Resolve(index, "/danke"), "THANK")
  eq(ns.Resolve(index, "tschüss"), "BYE")
  eq(labels(ns), "winken,hallo,danken,jubeln,tanzen,lachen", "the buttons show the client's own commands")
  wow.slash("/emotebar add verbeugen")
  eq(list(ns), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH,BOW")
  eq(last(wow), "/verbeugen als Schaltfläche 7 hinzugefügt.", "1.1: the answer in German")
  wow.slash("/emotebar remove winken")
  eq(list(ns), "HELLO,THANK,CHEER,DANCE,LAUGH,BOW")
end)

test("first login: the friendly defaults, saved for the account", function(wow)
  local ns = boot(wow)
  eq(list(ns), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH")
  eq(labels(ns), "wave,hello,thank,cheer,dance,laugh")
  eq(EmoteBarDB.emotes, ns.db.emotes)
  eq(EmoteBarDB.version, 1)
  eq(EmoteBarDB.locked, false)
  eq(EmoteBarDB.hidden, false)
  eq(EmoteBarFrame:IsShown(), true)
  eq(EmoteBarFrame.empty:IsShown(), false)
  eq(EmoteBarFrame.point[1], "BOTTOM")
end)

test("core: saved lists are cleaned", function(wow)
  local ns = boot(wow)
  local index = ns.Index()
  eq(table.concat(ns.CleanList(nil, index), ","), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH")
  eq(table.concat(ns.CleanList({}, index), ","), "", "an emptied bar stays empty")
  eq(table.concat(ns.CleanList({ "wave", "WAVE", 5, "GONE", "bow", "bad token", {} }, index), ","), "WAVE,BOW")
  local many = { "AGREE", "AMAZE", "ANGRY", "APOLOGIZE", "APPLAUD", "BOW", "BYE", "CHEER", "DANCE", "HELLO", "HUG", "LAUGH", "THANK", "WAVE" }
  eq(#ns.CleanList(many, index), 12, "at most twelve")
  local unknown = ns.BuildIndex(function() return nil end, 10)
  eq(table.concat(ns.CleanList({ "GONE", "WAVE" }, unknown), ","), "GONE,WAVE", "without the game's list nothing is dropped")
  -- a client without CHEER leaves it out of the defaults
  local g = { EMOTE1_TOKEN = "WAVE", EMOTE1_CMD1 = "/wave", EMOTE2_TOKEN = "DANCE", EMOTE2_CMD1 = "/dance" }
  eq(table.concat(ns.CleanList(nil, ns.BuildIndex(function(n) return g[n] end, 5)), ","), "WAVE,DANCE")
end)

test("saved settings: list, lock, hidden state and position come back at the next login", function(wow)
  local ns = boot(wow, { saved = { emotes = { "bow", "HUG", "GONE", "HUG" }, locked = true, hidden = true, point = { "TOPLEFT", "TOPLEFT", 120, -80 } } })
  eq(list(ns), "BOW,HUG")
  eq(labels(ns), "bow,hug")
  eq(ns.db.locked, true)
  eq(EmoteBarFrame:IsShown(), false)
  local p = EmoteBarFrame.point
  eq(p[1], "TOPLEFT")
  eq(p[2], UIParent)
  eq(p[3], "TOPLEFT")
  eq(p[4], 120)
  eq(p[5], -80)
end)

test("a broken saved file starts fresh", function(wow)
  local ns = boot(wow, { saved = { emotes = "WAVE", locked = "yes", point = "here" } })
  eq(list(ns), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH")
  eq(ns.db.locked, false)
  eq(ns.db.point, nil)
  eq(EmoteBarFrame.point[1], "BOTTOM")
end)

test("a button runs its emote token through C_ChatInfo.PerformEmote", function(wow)
  local ns = boot(wow)
  ns.Buttons()[1]:Click()
  ns.Buttons()[3]:Click()
  eq(#game.performed, 2)
  eq(game.performed[1].emote, "WAVE")
  eq(game.performed[1].target, nil, "no target name: the game uses your target")
  eq(game.performed[2].emote, "THANK")
  eq(#wow.chat, 0, "nothing is printed")
end)

test("german client: the button still sends the language-independent token", function(wow)
  local ns = boot(wow, { list = GERMAN, locale = "deDE" })
  ns.Buttons()[1]:Click()
  eq(game.performed[1].emote, "WAVE")
end)

test("without PerformEmote the old DoEmote is used, without both nothing breaks", function(wow)
  local ns = boot(wow, { noPerform = true, doEmote = true })
  ns.Buttons()[2]:Click()
  eq(game.old[1], "HELLO")
  DoEmote = nil
  ns.Buttons()[2]:Click()
  eq(last(wow), "The game did not run /hello right now.")
end)

test("a refused emote is reported, not a Lua error", function(wow)
  local ns = boot(wow, { refuse = true })
  ns.Buttons()[4]:Click()
  eq(last(wow), "The game did not run /cheer right now.")
end)

test("/emotebar add: adds a valid emote once, refuses unknown ones", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar add bow")
  eq(last(wow), "/bow added as button 7.")
  eq(list(ns), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH,BOW")
  eq(labels(ns), "wave,hello,thank,cheer,dance,laugh,bow")
  eq(EmoteBarDB.emotes[7], "BOW", "saved at once")
  wow.slash("/emotebar add /hi")
  eq(last(wow), "/hello is on the bar already, as button 2.")
  wow.slash("/emotebar ADD Fly")
  eq(last(wow), "Fly is not an emote of the game. Use its chat command, for example /emotebar add wave.")
  wow.slash("/emotebar add")
  eq(last(wow), "Name the emote, for example /emotebar add wave.")
  eq(#ns.db.emotes, 7)
  ns.Buttons()[7]:Click()
  eq(game.performed[1].emote, "BOW")
end)

test("/emotebar add: at most twelve buttons", function(wow)
  local ns = boot(wow)
  for _, e in ipairs({ "agree", "amaze", "angry", "apologize", "applaud", "bow" }) do wow.slash("/emotebar add " .. e) end
  eq(#ns.db.emotes, 12)
  wow.slash("/emotebar add hug")
  eq(last(wow), "The bar is full with 12 emotes. Remove one first with /emotebar remove <emote or number>.")
  eq(#ns.db.emotes, 12)
  eq(ns.Position(ns.db.emotes, "HUG"), nil)
  local w, h = ns.BarSize(12)
  eq(w, 4 * 2 + 6 * 72 + 5 * 2)
  eq(h, 4 * 2 + 2 * 22 + 2)
  local x, y = ns.ButtonOffset(7)
  eq(x, 4)
  eq(y, -(4 + 24), "button 7 starts the second row")
end)

test("/emotebar remove: by emote, by number, in any form", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar remove /thanks")
  eq(last(wow), "/thank removed.")
  eq(list(ns), "WAVE,HELLO,CHEER,DANCE,LAUGH")
  wow.slash("/emotebar remove 1")
  eq(last(wow), "/wave removed.")
  eq(list(ns), "HELLO,CHEER,DANCE,LAUGH")
  eq(labels(ns), "hello,cheer,dance,laugh", "the buttons move up, the extra ones are hidden")
  wow.slash("/emotebar remove 9")
  eq(last(wow), "There is no button 9. The bar has 4.")
  wow.slash("/emotebar remove 0")
  eq(last(wow), "There is no button 0. The bar has 4.")
  wow.slash("/emotebar remove bow")
  eq(last(wow), "/bow is not on the bar.")
  wow.slash("/emotebar remove fly")
  eq(last(wow), "fly is not an emote of the game.")
  wow.slash("/emotebar remove")
  eq(last(wow), "Name the emote or its button number, for example /emotebar remove wave or /emotebar remove 2.")
  eq(list(ns), "HELLO,CHEER,DANCE,LAUGH")
  ns.Buttons()[1]:Click()
  eq(game.performed[1].emote, "HELLO", "button 1 runs the emote now in first place")
end)

test("core: a token the game dropped can still be removed", function(wow)
  local ns = boot(wow)
  local l = { "WAVE", "GONE" }
  eq(ns.Remove(l, "gone", ns.Index()), "GONE")
  eq(table.concat(l, ","), "WAVE")
  local r, why = ns.Remove(l, nil, ns.Index())
  eq(r, nil)
  eq(why, "unknown")
end)

test("an empty bar keeps a small handle with its name", function(wow)
  local ns = boot(wow, { saved = { emotes = { "WAVE" } } })
  wow.slash("/emotebar remove wave")
  eq(#ns.db.emotes, 0)
  eq(labels(ns), "")
  eq(EmoteBarFrame.empty:IsShown(), true)
  eq(EmoteBarFrame.empty:GetText(), "Emote Bar")
  local w, h = ns.BarSize(0)
  eq(w, 4 * 2 + 72)
  EmoteBarFrame.scripts.OnEnter(EmoteBarFrame)
  eq(wow.tooltip.lines[2], "Add an emote with /emotebar add wave.")
  wow.slash("/emotebar list")
  eq(last(wow), "The bar is empty. Add an emote with /emotebar add wave.")
  wow.slash("/emotebar add wave")
  eq(EmoteBarFrame.empty:IsShown(), false)
end)

test("/emotebar shows and hides the bar, /eb is the short form", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar")
  eq(EmoteBarFrame:IsShown(), false)
  eq(EmoteBarDB.hidden, true)
  eq(last(wow), "The bar is hidden. /emotebar shows it again.")
  wow.slash("/eb")
  eq(EmoteBarFrame:IsShown(), true)
  eq(EmoteBarDB.hidden, false)
  eq(last(wow), "The bar is shown.")
  wow.slash("/eb list")
  eq(last(wow), "On the bar: 1 /wave, 2 /hello, 3 /thank, 4 /cheer, 5 /dance, 6 /laugh.")
end)

test("lock: a locked bar does not move, an unlocked one saves where it was dropped", function(wow)
  local ns = boot(wow)
  local moved = 0
  EmoteBarFrame.StartMoving = function() moved = moved + 1 end
  local b = ns.Buttons()[2]
  b.scripts.OnEnter(b)
  eq(wow.tooltip.lines[1], "/hello")
  eq(wow.tooltip.lines[3], "Drag to move. /emotebar lock locks it.")
  b.scripts.OnDragStart(b) -- dragging a button moves the whole bar
  EmoteBarFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 300, -40)
  b.scripts.OnDragStop(b)
  eq(moved, 1)
  eq(table.concat(EmoteBarDB.point, ","), "TOPLEFT,TOPLEFT,300,-40")
  wow.slash("/emotebar lock")
  eq(last(wow), "The bar is locked.")
  eq(EmoteBarDB.locked, true)
  EmoteBarFrame.scripts.OnDragStart(EmoteBarFrame)
  EmoteBarFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  EmoteBarFrame.scripts.OnDragStop(EmoteBarFrame)
  eq(moved, 1, "locked: no move")
  eq(EmoteBarDB.point[1], "TOPLEFT", "locked: position unchanged")
  b.scripts.OnEnter(b)
  eq(wow.tooltip.lines[3], "Locked. /emotebar lock unlocks it.")
  wow.slash("/eb lock")
  eq(last(wow), "The bar can be dragged.")
end)

test("help: unknown words show the commands, help texts never use |", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar help")
  local text = last(wow)
  assert(text:find("/emotebar add <emote>", 1, true), "help lists add")
  assert(text:find("/emotebar remove <emote or number>", 1, true), "help lists remove")
  wow.slash("/emotebar dance")
  eq(last(wow), text)
  wow.slash("/emotebar add fly")
  wow.slash("/emotebar remove 7")
  wow.slash("/emotebar remove")
  wow.slash("/emotebar add")
  wow.slash("/emotebar list")
  for i = 1, 6 do wow.slash("/emotebar add hug") end
  for _, line in ipairs(wow.chat) do
    local body = line:sub(#PREFIX + 1)
    eq(line:sub(1, #PREFIX), PREFIX)
    eq(body:find("|", 1, true), nil, "no | in: " .. body)
  end
end)

test("without the game's emote list nothing can be added and the saved list is kept", function(wow)
  local ns = boot(wow, { noEmotes = true, saved = { emotes = { "WAVE", "BOW" } } })
  eq(list(ns), "WAVE,BOW")
  eq(labels(ns), "wave,bow")
  wow.slash("/emotebar add dance")
  eq(last(wow), "The game's emote list could not be read, so no emote can be added right now.")
  eq(list(ns), "WAVE,BOW")
  ns.Buttons()[2]:Click()
  eq(game.performed[1].emote, "BOW", "a saved token still runs")
end)

test("commands before login do nothing", function(wow)
  model()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/emotebar add bow")
  wow.slash("/emotebar")
  eq(#wow.chat, 0)
  eq(ns.db, nil)
  eq(EmoteBarFrame, nil)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- Every command in a text with its words: "/emotebar add, /emotebar remove, /eb".
local WORDS = { add = true, remove = true, list = true, lock = true, page = true, random = true }
local function commands(text)
  local out = {}
  for cmd, rest in text:gmatch("(/e[mb]%a*)([^,%.%(%)]*)") do
    if cmd == "/emotebar" or cmd == "/eb" then
      local word = rest:match("^ (%a+)")
      out[#out + 1] = (word and WORDS[word]) and (cmd .. " " .. word) or cmd
    end
  end
  return table.concat(out, ", ")
end

local function german(wow, opts)
  opts = opts or {}
  opts.list, opts.locale = GERMAN, "deDE"
  return boot(wow, opts)
end

test("German client: every answer to a command in German, the emotes are the client's own", function(wow)
  local ns = german(wow)
  wow.slash("/emotebar add /wave")
  eq(last(wow), "/winken ist schon auf der Leiste, als Schaltfläche 1.", "the English command still works")
  wow.slash("/emotebar add Fliegen")
  eq(last(wow), "Fliegen ist kein Emote des Spiels. Nimm seinen Chatbefehl, zum Beispiel /emotebar add winken.")
  wow.slash("/emotebar add")
  eq(last(wow), "Nenne das Emote, zum Beispiel /emotebar add winken.")
  wow.slash("/emotebar add bow")
  eq(last(wow), "/verbeugen als Schaltfläche 7 hinzugefügt.")
  for _, e in ipairs({ "zustimmen", "tschüss" }) do wow.slash("/emotebar add " .. e) end
  eq(last(wow), "/tschüss als Schaltfläche 9 hinzugefügt.", "letters outside A-Z as in 1.0")
  wow.slash("/eb list")
  eq(last(wow), "Auf der Leiste: 1 /winken, 2 /hallo, 3 /danken, 4 /jubeln, 5 /tanzen, 6 /lachen, 7 /verbeugen, 8 /zustimmen, 9 /tschüss.")
  wow.slash("/emotebar remove danke")
  eq(last(wow), "/danken entfernt.")
  wow.slash("/emotebar remove 12")
  eq(last(wow), "Es gibt keine Schaltfläche 12. Die Leiste hat 8.")
  wow.slash("/emotebar remove thank")
  eq(last(wow), "/danken ist nicht auf der Leiste.")
  wow.slash("/emotebar remove fliegen")
  eq(last(wow), "fliegen ist kein Emote des Spiels.")
  wow.slash("/emotebar remove")
  eq(last(wow), "Nenne das Emote oder die Nummer seiner Schaltfläche, zum Beispiel /emotebar remove winken oder /emotebar remove 2.")
  for _, e in ipairs({ "danken", "agree", "lol", "wave" }) do wow.slash("/emotebar add " .. e) end
  eq(#ns.db.emotes, 9, "agree, lol and wave are on the bar already")
  wow.slash("/emotebar add Danke")
  eq(last(wow), "/danken ist schon auf der Leiste, als Schaltfläche 9.")
  -- four more emotes of the German client (deDE GlobalStrings of 12.1.5)
  EMOTE3_TOKEN, EMOTE3_CMD1, EMOTE3_CMD2, EMOTE3_CMD3 = "ANGRY", "/wütend", "/sauer", "/angry"
  EMOTE4_TOKEN, EMOTE4_CMD1, EMOTE4_CMD2, EMOTE4_CMD3 = "APOLOGIZE", "/entschuldigen", "/apologize", "/sorry"
  EMOTE5_TOKEN, EMOTE5_CMD1, EMOTE5_CMD2 = "APPLAUD", "/applaudieren", "/applaud"
  EMOTE57_TOKEN, EMOTE57_CMD1, EMOTE57_CMD2 = "HUG", "/umarmen", "/hug"
  ns.index = nil
  wow.slash("/emotebar add umarmen")
  eq(last(wow), "/umarmen als Schaltfläche 10 hinzugefügt.")
  wow.slash("/emotebar add angry")
  eq(last(wow), "/wütend als Schaltfläche 11 hinzugefügt.")
  wow.slash("/emotebar add applaudieren")
  eq(#ns.db.emotes, 12)
  wow.slash("/emotebar add sorry")
  eq(last(wow), "Die Leiste ist mit 12 Emotes voll. Entferne zuerst eins mit /emotebar remove <Emote oder Nummer>.")
end)

test("German client: show, hide, lock, tooltips and the empty bar in German", function(wow)
  local ns = german(wow)
  wow.slash("/emotebar")
  eq(last(wow), "Die Leiste ist ausgeblendet. /emotebar blendet sie wieder ein.")
  eq(EmoteBarFrame:IsShown(), false)
  wow.slash("/eb")
  eq(last(wow), "Die Leiste ist eingeblendet.")
  local b = ns.Buttons()[1]
  b.scripts.OnEnter(b)
  eq(wow.tooltip.lines[1], "/winken")
  eq(wow.tooltip.lines[2], "Klicken, um dieses Emote bei deinem Ziel auszuführen.")
  eq(wow.tooltip.lines[3], "Zum Verschieben ziehen. /emotebar lock sperrt die Leiste.")
  wow.slash("/emotebar lock")
  eq(last(wow), "Die Leiste ist gesperrt.")
  b.scripts.OnEnter(b)
  eq(wow.tooltip.lines[3], "Gesperrt. /emotebar lock entsperrt die Leiste.")
  wow.slash("/emotebar lock")
  eq(last(wow), "Die Leiste lässt sich verschieben.")
  for _ = 1, 6 do wow.slash("/emotebar remove 1") end
  eq(EmoteBarFrame.empty:GetText(), "Emote Bar")
  EmoteBarFrame.scripts.OnEnter(EmoteBarFrame)
  eq(wow.tooltip.lines[1], "Emote Bar")
  eq(wow.tooltip.lines[2], "Füge ein Emote mit /emotebar add winken hinzu.")
  wow.slash("/emotebar list")
  eq(last(wow), "Die Leiste ist leer. Füge ein Emote mit /emotebar add winken hinzu.")
end)

test("German client: help, refused emotes and a missing emote list in German, commands stay English", function(wow)
  local ns = german(wow, { refuse = true })
  local help = "/emotebar blendet die Leiste ein oder aus, /emotebar add <Emote> fügt eine Schaltfläche hinzu (zum Beispiel /emotebar add winken), /emotebar remove <Emote oder Nummer> entfernt eine, /emotebar list zeigt alle, /emotebar lock sperrt oder entsperrt die Leiste. Kurzform: /eb."
  wow.slash("/emotebar hilfe")
  eq(last(wow), help)
  local before = #ns.db.emotes
  wow.slash("/emotebar hinzufügen verbeugen")
  eq(last(wow), help, "a German command word is no command word")
  wow.slash("/emotebar sperren")
  eq(last(wow), help)
  eq(ns.db.locked, false)
  eq(#ns.db.emotes, before)
  ns.Buttons()[2]:Click()
  eq(last(wow), "Das Spiel hat /hallo gerade nicht ausgeführt.")
  for _, line in ipairs(wow.chat) do
    eq(line:sub(1, #PREFIX), PREFIX)
    eq(line:find("|", #PREFIX + 1, true), nil, "no | in: " .. line)
  end
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  EmoteBarDB = nil
  ns = boot(wow, { noEmotes = true, locale = "deDE", saved = { emotes = { "WAVE" } } })
  for i = 1, 102 do _G["EMOTE" .. i .. "_TOKEN"], _G["EMOTE" .. i .. "_CMD1"], _G["EMOTE" .. i .. "_CMD2"] = nil, nil, nil end
  ns.index = nil
  wow.slash("/emotebar add winken")
  eq(last(wow), "Die Emote-Liste des Spiels ließ sich nicht lesen, darum kann gerade kein Emote hinzugefügt werden.")
end)

test("German client: emotes, lock, hidden state and position saved in 1.0 are kept", function(wow)
  local ns = german(wow, { saved = { version = 1, emotes = { "BOW", "WAVE", "THANK" }, locked = true, hidden = false, point = { "TOPLEFT", "TOPLEFT", 120, -80 } } })
  eq(list(ns), "BOW,WAVE,THANK")
  eq(labels(ns), "verbeugen,winken,danken", "the buttons show the German commands")
  eq(ns.db.locked, true)
  eq(EmoteBarFrame.point[4], 120)
  ns.Buttons()[2]:Click()
  eq(game.performed[1].emote, "WAVE", "the button sends the same token as in English")
end)

test("German texts keep every placeholder and command of the English text, in order", function(wow)
  local ns = german(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
    eq(commands(text), commands(key), "the commands stay: " .. key)
    eq(text:find("|", 1, true), nil, "no | in a German text: " .. key)
  end
  eq(n, 49, "every text on screen has its German one (24 in 1.1, 19 more for pages in 1.2, 6 for the random emote in 1.3)")
  eq(commands("/emotebar add <emote> adds, /emotebar list lists. Short form: /eb."), "/emotebar add, /emotebar list, /eb")
end)

test("an English client keeps the English texts", function(wow)
  local ns = boot(wow, { locale = "enUS" })
  eq(next(ns.L), nil)
  wow.slash("/emotebar add bow")
  eq(last(wow), "/bow added as button 7.")
  wow.slash("/emotebar")
  eq(last(wow), "The bar is hidden. /emotebar shows it again.")
  wow.slash("/emotebar help")
  assert(last(wow):find("/emotebar add <emote> adds a button (for example /emotebar add wave)", 1, true), "English help")
  local b = ns.Buttons()[1]
  b.scripts.OnEnter(b)
  eq(wow.tooltip.lines[2], "Click to use this emote on your target.")
end)

-- 1.2: pages -------------------------------------------------------------------------------------------

-- A copy as the game writes the saved file: plain values, no shared tables.
local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

-- Logs out and in again: the saved file is written, the addon loads anew and reads it.
local function relog(wow, ns, opts)
  local saved = copy(EmoteBarDB)
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  EmoteBarDB = nil
  opts = opts or {}
  opts.saved = saved
  return boot(wow, opts)
end

local function pageText(ns, n) return table.concat(ns.pages[n], ",") end

test("1.2: the bar of 1.0 and 1.1 becomes page 1, a single page looks as before", function(wow)
  local ns = boot(wow, { saved = { version = 1, emotes = { "BOW", "WAVE", "THANK" }, locked = true, hidden = false, point = { "TOPLEFT", "TOPLEFT", 120, -80 } } })
  eq(#ns.pages, 1)
  eq(pageText(ns, 1), "BOW,WAVE,THANK")
  eq(ns.pages[1], EmoteBarDB.emotes, "page 1 is the list of 1.0 itself")
  eq(EmoteBarDB.page, 1)
  eq(#EmoteBarDB.morePages, 0)
  eq(EmoteBarDB.version, 1, "the format of 1.0 stays")
  eq(ns.Pager(), nil, "no page button with one page")
  eq(labels(ns), "bow,wave,thank")
  local w, h = ns.BarSize(3)
  local bw, bh = ns.BarSize(3, false)
  eq(bw, w)
  eq(bh, h)
  wow.slash("/eb list")
  eq(last(wow), "On the bar: 1 /bow, 2 /wave, 3 /thank.", "the answers of 1.1")
  wow.slash("/emotebar add hug")
  eq(last(wow), "/hug added as button 4.")
  wow.slash("/emotebar remove 9")
  eq(last(wow), "There is no button 9. The bar has 4.")
  EmoteBarFrame.scripts.OnEnter(EmoteBarFrame)
  eq(wow.tooltip.lines[2], "Locked. /emotebar lock unlocks it.")
  eq(wow.tooltip.lines[3], "/emotebar page new starts another page of emotes.", "the bar tells about pages")
end)

test("1.2: /emotebar page new starts an empty page, shows it and adds the page button", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar page new")
  eq(last(wow), "Page 2 started. Add emotes to it with /emotebar add <emote>.")
  eq(#ns.pages, 2)
  eq(EmoteBarDB.page, 2)
  eq(labels(ns), "", "the new page is empty")
  eq(EmoteBarFrame.empty:IsShown(), true)
  eq(ns.Pager():IsShown(), true)
  eq(ns.Pager():GetText(), "2/2")
  eq(ns.Pager().point[1], "TOPRIGHT")
  local w = ns.BarSize(6, true)
  eq(w, ns.BarSize(6) + 2 + 34, "the bar keeps the size of its fullest page and gets room for the page button")
  wow.slash("/emotebar add bow")
  eq(last(wow), "/bow added as button 1 on page 2.")
  wow.slash("/emotebar add wave")
  eq(last(wow), "/wave added as button 2 on page 2.", "an emote may be on two pages")
  eq(labels(ns), "bow,wave")
  eq(table.concat(EmoteBarDB.morePages[1], ","), "BOW,WAVE", "saved at once")
  eq(table.concat(EmoteBarDB.emotes, ","), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH", "page 1 is untouched")
  ns.Buttons()[1]:Click()
  eq(game.performed[1].emote, "BOW", "the buttons run the emotes of the page on show")
  eq(ns.Buttons()[3]:IsShown(), false)
  ns.Buttons()[3]:Click()
  eq(#game.performed, 1, "a hidden button of page 1 runs nothing")
end)

test("1.2: the page button pages forward on click, back on right-click, round the end", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add bow")
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add hug")
  local p = ns.Pager()
  local chat = #wow.chat
  p:Click()
  eq(ns.db.page, 1, "from the last page to the first")
  eq(p:GetText(), "1/3")
  eq(labels(ns), "wave,hello,thank,cheer,dance,laugh")
  p:Click()
  eq(labels(ns), "bow")
  p.scripts.OnClick(p, "RightButton")
  eq(ns.db.page, 1)
  p.scripts.OnClick(p, "RightButton")
  eq(ns.db.page, 3, "back from the first to the last")
  eq(labels(ns), "hug")
  eq(EmoteBarDB.page, 3, "the page on show is saved")
  eq(#wow.chat, chat, "paging with the button prints nothing")
  p.scripts.OnEnter(p)
  eq(wow.tooltip.lines[1], "Page 3 of 3")
  eq(wow.tooltip.lines[2], "Click for the next page, right-click for the page before.")
  eq(wow.tooltip.lines[3], "Drag to move. /emotebar lock locks it.")
  -- the tooltip follows a click while the mouse stays on the button
  GameTooltip.IsOwned = function(_, owner) return wow.tooltip.owner == owner end
  p:Click()
  eq(wow.tooltip.lines[1], "Page 1 of 3")
  local b = ns.Buttons()[1]
  b.scripts.OnEnter(b)
  p:Click()
  eq(wow.tooltip.lines[1], "/wave", "another owner's tooltip is left alone")
  -- the page button moves the bar like the rest
  local moved = 0
  EmoteBarFrame.StartMoving = function() moved = moved + 1 end
  p.scripts.OnDragStart(p)
  EmoteBarFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 50, -60)
  p.scripts.OnDragStop(p)
  eq(moved, 1)
  eq(table.concat(EmoteBarDB.point, ","), "TOPLEFT,TOPLEFT,50,-60")
end)

test("1.2: /emotebar page goes to the next page, /emotebar page <number> to that page", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar page")
  eq(last(wow), "There is only one page. /emotebar page new starts a second one.")
  eq(ns.db.page, 1)
  wow.slash("/emotebar page 2")
  eq(last(wow), "There is no page 2. The bar has 1.")
  wow.slash("/emotebar page new")
  wow.slash("/emotebar page new")
  eq(ns.db.page, 3)
  wow.slash("/emotebar page")
  eq(last(wow), "Page 1 of 3.")
  wow.slash("/eb PAGE")
  eq(last(wow), "Page 2 of 3.", "/eb and any case work")
  wow.slash("/emotebar page 3")
  eq(last(wow), "Page 3 of 3.")
  eq(ns.Pager():GetText(), "3/3")
  wow.slash("/emotebar page 0")
  eq(last(wow), "There is no page 0. The bar has 3.")
  wow.slash("/emotebar page 4")
  eq(last(wow), "There is no page 4. The bar has 3.")
  eq(ns.db.page, 3, "a wrong number keeps the page")
  wow.slash("/emotebar page -1")
  assert(wow.chat[#wow.chat - 1]:find("/emotebar page <number> shows that page", 1, true), "an unknown page word shows the help")
end)

test("1.2: at most five pages of twelve emotes", function(wow)
  local ns = boot(wow)
  for _ = 1, 4 do wow.slash("/emotebar page new") end
  eq(#ns.pages, 5)
  eq(last(wow), "Page 5 started. Add emotes to it with /emotebar add <emote>.")
  wow.slash("/emotebar page new")
  eq(last(wow), "The bar has 5 pages already, the most it holds.")
  eq(#ns.pages, 5)
  eq(ns.db.page, 5)
  EmoteBarFrame.scripts.OnEnter(EmoteBarFrame)
  for _, line in ipairs(wow.tooltip.lines) do
    eq(line:find("page new", 1, true), nil, "with five pages the bar no longer offers a new one")
  end
  for _, e in ipairs({ "agree", "amaze", "angry", "apologize", "applaud", "bow", "bye", "cheer", "dance", "hello", "hug", "laugh" }) do
    wow.slash("/emotebar add " .. e)
  end
  eq(#ns.pages[5], 12)
  wow.slash("/emotebar add wave")
  eq(last(wow), "Page 5 is full with 12 emotes. Remove one with /emotebar remove <emote or number> or start a page with /emotebar page new.")
  eq(#ns.pages[5], 12)
  local size
  EmoteBarFrame.SetSize = function(_, w, h) size = { w, h } end
  wow.slash("/emotebar page 1")
  local bw, bh = ns.BarSize(12, true, true)
  eq(size[1], bw, "page 1 with six emotes keeps the width of the full page 5")
  eq(size[2], bh)
end)

test("1.2: /emotebar page delete removes the page on show, a full one only with confirm", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar page delete")
  eq(last(wow), "The only page cannot be deleted.")
  eq(#ns.pages, 1)
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add bow")
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add hug")
  wow.slash("/emotebar page 2")
  wow.slash("/emotebar page delete")
  eq(last(wow), "Page 2 is not empty. /emotebar page delete confirm deletes it with its emotes.")
  eq(#ns.pages, 3)
  wow.slash("/emotebar page delete please")
  eq(#ns.pages, 3, "only the word confirm deletes a page with emotes")
  wow.slash("/emotebar page delete CONFIRM")
  eq(last(wow), "Page 2 deleted, now on page 1 of 2.")
  eq(pageText(ns, 2), "HUG", "the pages after it move up")
  eq(#EmoteBarDB.morePages, 1)
  eq(table.concat(EmoteBarDB.morePages[1], ","), "HUG")
  eq(ns.Pager():GetText(), "1/2")
  -- deleting page 1 makes the next page the first one, also in the saved list of 1.0
  wow.slash("/emotebar page delete confirm")
  eq(last(wow), "Page 1 deleted, now on page 1 of 1.")
  eq(table.concat(EmoteBarDB.emotes, ","), "HUG")
  eq(#EmoteBarDB.morePages, 0)
  eq(ns.Pager():IsShown(), false, "one page again: the page button goes")
  eq(labels(ns), "hug")
  local w = ns.BarSize(1)
  eq(w, 4 * 2 + 72, "and the bar has the size of 1.1 again")
  wow.slash("/emotebar add wave")
  eq(last(wow), "/wave added as button 2.", "the answers of 1.1 again")
  -- an empty page goes without confirm
  wow.slash("/emotebar page new")
  wow.slash("/emotebar page delete")
  eq(last(wow), "Page 2 deleted, now on page 1 of 1.")
end)

test("1.2: add, remove and list name the page when there are several", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add bow")
  wow.slash("/emotebar add /bow")
  eq(last(wow), "/bow is on page 2 already, as button 1.")
  wow.slash("/emotebar remove 3")
  eq(last(wow), "There is no button 3 on page 2. It has 1.")
  wow.slash("/emotebar remove dance")
  eq(last(wow), "/dance is not on page 2.", "remove works on the page on show")
  wow.slash("/emotebar remove fly")
  eq(last(wow), "fly is not an emote of the game.")
  wow.slash("/emotebar page new")
  local chat = #wow.chat
  wow.slash("/emotebar list")
  eq(#wow.chat, chat + 3, "one line per page")
  eq(wow.chat[chat + 1], PREFIX .. "Page 1: 1 /wave, 2 /hello, 3 /thank, 4 /cheer, 5 /dance, 6 /laugh.")
  eq(wow.chat[chat + 2], PREFIX .. "Page 2: 1 /bow.")
  eq(wow.chat[chat + 3], PREFIX .. "Page 3 is empty.")
  wow.slash("/emotebar page 1")
  wow.slash("/emotebar remove 2")
  eq(last(wow), "/hello removed.")
  eq(pageText(ns, 1), "WAVE,THANK,CHEER,DANCE,LAUGH")
  eq(pageText(ns, 2), "BOW")
  ns.Buttons()[2]:Click()
  eq(game.performed[1].emote, "THANK")
  EmoteBarFrame.scripts.OnEnter(EmoteBarFrame)
  eq(wow.tooltip.lines[2], "Drag to move. /emotebar lock locks it.", "no add hint on a page with emotes")
  wow.slash("/emotebar page 3")
  EmoteBarFrame.scripts.OnEnter(EmoteBarFrame)
  eq(wow.tooltip.lines[2], "Add an emote with /emotebar add wave.", "the empty page asks for an emote")
  local b = ns.Buttons()[1]
  b.scripts.OnEnter(b)
  eq(wow.tooltip.lines[1], "Emote Bar", "a hidden button of another page shows no tooltip")
end)

test("1.2: pages and the page on show come back at the next login", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add bow")
  wow.slash("/emotebar add hug")
  wow.slash("/emotebar page new")
  wow.slash("/emotebar page 2")
  ns = relog(wow, ns)
  eq(#ns.pages, 3)
  eq(pageText(ns, 1), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH")
  eq(pageText(ns, 2), "BOW,HUG")
  eq(pageText(ns, 3), "", "an empty page is kept")
  eq(ns.db.page, 2)
  eq(labels(ns), "bow,hug")
  eq(ns.Pager():GetText(), "2/3")
  eq(ns.pages[1], EmoteBarDB.emotes)
  eq(ns.pages[2], EmoteBarDB.morePages[1], "changes go straight into the saved tables")
  wow.slash("/emotebar remove hug")
  eq(table.concat(EmoteBarDB.morePages[1], ","), "BOW")
end)

test("1.2: what 1.0 and 1.1 read stays a plain list; their changes to it are kept by 1.2", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add bow")
  local saved = copy(EmoteBarDB)
  eq(table.concat(saved.emotes, ","), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH", "1.1 finds its bar as page 1")
  eq(saved.version, 1)
  -- a player goes back to 1.1 for a while: it changes db.emotes and leaves morePages and page alone
  saved.emotes = { "DANCE", "WAVE" }
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  EmoteBarDB = nil
  ns = boot(wow, { saved = saved })
  eq(pageText(ns, 1), "DANCE,WAVE")
  eq(pageText(ns, 2), "BOW")
  eq(ns.db.page, 2)
end)

test("1.2: broken saved pages are repaired, never more than five", function(wow)
  local ns = boot(wow, { saved = { emotes = { "WAVE" }, morePages = { "BOW", { "bow", "BOW", "GONE", 7 }, {}, { "HUG" }, { "LAUGH" }, { "DANCE" }, { "CHEER" } }, page = 9 } })
  eq(#ns.pages, 5, "page 1 and four more")
  eq(pageText(ns, 2), "BOW", "cleaned like the list of 1.0")
  eq(pageText(ns, 3), "")
  eq(pageText(ns, 5), "LAUGH")
  eq(ns.db.page, 1, "a page that is not there shows page 1")
  eq(#EmoteBarDB.morePages, 4, "the repaired pages are saved")
  ns = relog(wow, ns)
  eq(#ns.pages, 5)
  -- no saved list: the defaults on page 1; a broken page number and morePages that is no list
  for _, bad in ipairs({ "2", 1.5, -1, 0, {} }) do
    ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
    EmoteBarDB = nil
    ns = boot(wow, { saved = { morePages = { { "BOW" } }, page = bad } })
    eq(pageText(ns, 1), "WAVE,HELLO,THANK,CHEER,DANCE,LAUGH")
    eq(ns.db.page, 1, "page " .. tostring(bad))
  end
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  EmoteBarDB = nil
  ns = boot(wow, { saved = { emotes = { "BOW" }, morePages = "HUG", page = 2 } })
  eq(#ns.pages, 1)
  eq(ns.db.page, 1)
  eq(type(EmoteBarDB.morePages), "table")
  eq(ns.Pager(), nil)
end)

test("1.2: core: page numbers, stepping round, new and deleted pages", function(wow)
  local ns = boot(wow)
  eq(ns.ClampPage(2, 3), 2)
  eq(ns.ClampPage(4, 3), 1)
  eq(ns.ClampPage(0, 3), 1)
  eq(ns.ClampPage(1.5, 3), 1)
  eq(ns.ClampPage("2", 3), 1)
  eq(ns.ClampPage(nil, 3), 1)
  eq(ns.StepPage(1, 3), 2)
  eq(ns.StepPage(3, 3, 1), 1)
  eq(ns.StepPage(1, 3, -1), 3)
  eq(ns.StepPage(1, 1, 1), 1)
  eq(ns.StepPage(1, 0, 1), 1)
  local pages = { { "WAVE" } }
  eq(ns.DeletePage(pages, 1), "last")
  eq(select(2, ns.NewPage(pages)), 2)
  eq(ns.MostOnAPage(pages), 1)
  eq(ns.MostOnAPage({ {}, { "A", "B" }, { "C" } }), 2)
  eq(ns.DeletePage(pages, 3), "number")
  eq(ns.DeletePage(pages, 0), "number")
  eq(ns.DeletePage(pages, "1"), "number")
  eq(ns.DeletePage(pages, 1), "deleted")
  eq(#pages, 1)
  eq(#pages[1], 0, "page 2 moved up")
  for _ = 1, 4 do ns.NewPage(pages) end
  eq(ns.NewPage(pages), "full")
  eq(#pages, 5)
  local db = {}
  ns.StorePages(db, { { "A" }, { "B" }, { "C" } })
  eq(table.concat(db.emotes, ","), "A")
  eq(#db.morePages, 2)
  eq(#ns.CleanPages(nil, nil, ns.Index()), 1)
end)

test("1.2: paging works in combat: the bar uses no secure frames", function(wow)
  local ns = boot(wow)
  InCombatLockdown = function() return true end
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add bow")
  ns.Pager():Click()
  eq(labels(ns), "wave,hello,thank,cheer,dance,laugh")
  ns.Buttons()[6]:Click()
  eq(game.performed[1].emote, "LAUGH")
  ns.Pager():Click()
  ns.Buttons()[1]:Click()
  eq(game.performed[2].emote, "BOW")
  for _, f in ipairs(wow.frames) do
    eq(tostring(f.template or ""):find("Secure", 1, true), nil, "no secure template")
  end
end)

test("1.2: German client: pages, the page button and every page answer in German", function(wow)
  local ns = german(wow)
  wow.slash("/emotebar page")
  eq(last(wow), "Es gibt nur eine Seite. /emotebar page new beginnt eine zweite.")
  wow.slash("/emotebar page delete")
  eq(last(wow), "Die einzige Seite lässt sich nicht löschen.")
  EmoteBarFrame.scripts.OnEnter(EmoteBarFrame)
  eq(wow.tooltip.lines[3], "/emotebar page new beginnt eine weitere Seite mit Emotes.")
  wow.slash("/emotebar page new")
  eq(last(wow), "Seite 2 begonnen. Füge mit /emotebar add <Emote> Emotes hinzu.")
  wow.slash("/emotebar add verbeugen")
  eq(last(wow), "/verbeugen als Schaltfläche 1 auf Seite 2 hinzugefügt.")
  wow.slash("/emotebar add bow")
  eq(last(wow), "/verbeugen ist schon auf Seite 2, als Schaltfläche 1.")
  wow.slash("/emotebar remove 4")
  eq(last(wow), "Es gibt keine Schaltfläche 4 auf Seite 2. Sie hat 1.")
  wow.slash("/emotebar remove winken")
  eq(last(wow), "/winken ist nicht auf Seite 2.")
  wow.slash("/emotebar page 7")
  eq(last(wow), "Es gibt keine Seite 7. Die Leiste hat 2.")
  wow.slash("/emotebar page")
  eq(last(wow), "Seite 1 von 2.")
  local p = ns.Pager()
  p.scripts.OnEnter(p)
  eq(wow.tooltip.lines[1], "Seite 1 von 2")
  eq(wow.tooltip.lines[2], "Klicken für die nächste Seite, Rechtsklick für die vorige Seite.")
  wow.slash("/emotebar page new")
  local chat = #wow.chat
  wow.slash("/emotebar list")
  eq(wow.chat[chat + 1], PREFIX .. "Seite 1: 1 /winken, 2 /hallo, 3 /danken, 4 /jubeln, 5 /tanzen, 6 /lachen.")
  eq(wow.chat[chat + 2], PREFIX .. "Seite 2: 1 /verbeugen.")
  eq(wow.chat[chat + 3], PREFIX .. "Seite 3 ist leer.")
  for _ = 1, 2 do wow.slash("/emotebar page new") end
  wow.slash("/emotebar page new")
  eq(last(wow), "Die Leiste hat schon 5 Seiten, mehr gehen nicht.")
  for _, e in ipairs({ "zustimmen", "verbeugen", "tschüss", "jubeln", "tanzen", "hallo", "lachen", "danken", "winken" }) do
    wow.slash("/emotebar add " .. e)
  end
  EMOTE3_TOKEN, EMOTE3_CMD1 = "ANGRY", "/wütend"
  EMOTE4_TOKEN, EMOTE4_CMD1 = "APOLOGIZE", "/entschuldigen"
  EMOTE5_TOKEN, EMOTE5_CMD1 = "APPLAUD", "/applaudieren"
  EMOTE57_TOKEN, EMOTE57_CMD1 = "HUG", "/umarmen"
  ns.index = nil
  for _, e in ipairs({ "wütend", "entschuldigen", "applaudieren" }) do wow.slash("/emotebar add " .. e) end
  eq(#ns.Page(), 12)
  wow.slash("/emotebar add umarmen")
  eq(last(wow), "Seite 5 ist mit 12 Emotes voll. Entferne eins mit /emotebar remove <Emote oder Nummer> oder beginne eine Seite mit /emotebar page new.")
  wow.slash("/emotebar page 2")
  wow.slash("/emotebar page delete")
  eq(last(wow), "Seite 2 ist nicht leer. /emotebar page delete confirm löscht sie samt ihren Emotes.")
  wow.slash("/emotebar page delete confirm")
  eq(last(wow), "Seite 2 gelöscht, jetzt ist Seite 1 von 4 zu sehen.")
  for _, line in ipairs(wow.chat) do
    eq(line:find("|", #PREFIX + 1, true), nil, "no | in: " .. line)
  end
end)

test("1.2: help lists the page commands before the others, in both languages", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar help")
  eq(wow.chat[#wow.chat - 1], PREFIX .. "/emotebar page shows the next page, /emotebar page <number> shows that page, /emotebar page new starts a page (up to 5), /emotebar page delete deletes the page on show.")
  assert(last(wow):find("/emotebar add <emote> adds a button", 1, true), "the help of 1.1 follows")
  wow.slash("/emotebar seite")
  assert(wow.chat[#wow.chat - 1]:find("/emotebar page new", 1, true), "a German command word is no command word")
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  EmoteBarDB = nil
  ns = german(wow)
  wow.slash("/eb page neu")
  eq(wow.chat[#wow.chat - 1], PREFIX .. "/emotebar page zeigt die nächste Seite, /emotebar page <Nummer> zeigt diese Seite, /emotebar page new beginnt eine Seite (bis zu 5), /emotebar page delete löscht die gezeigte Seite.")
  eq(#ns.pages, 1, "page words stay English")
end)

test("1.2: addon defines only its own globals, also with pages", function(wow, installed, before)
  local ns = boot(wow)
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add bow")
  wow.slash("/emotebar page")
  wow.slash("/emotebar page 2")
  wow.slash("/emotebar list")
  ns.Pager():Click()
  ns.Pager().scripts.OnEnter(ns.Pager())
  wow.slash("/emotebar page delete confirm")
  local allowed = { EmoteBarDB = true, EmoteBarFrame = true, SLASH_EMOTEBAR1 = true, SLASH_EMOTEBAR2 = true,
    C_ChatInfo = true, MAXEMOTEINDEX = true }
  for k in pairs(_G) do
    local fake = type(k) == "string" and k:match("^EMOTE%d+_[A-Z]+%d*$")
    if not before[k] and not installed[k] and not allowed[k] and not fake then error("unexpected global " .. tostring(k)) end
  end
end)

-- 1.3: a random emote ----------------------------------------------------------------------------------

-- A random source that answers from a fixed list and records every n it was asked for.
local function dice(ns, answers)
  local asked = {}
  local i = 0
  ns.Random = function(n)
    asked[#asked + 1] = n
    i = i + 1
    return answers[(i - 1) % #answers + 1]
  end
  return asked
end

local function emotes()
  local out = {}
  for _, p in ipairs(game.performed) do out[#out + 1] = p.emote end
  return table.concat(out, ",")
end

test("1.3: core: a random pick never repeats the last one while there is another", function(wow)
  local ns = boot(wow)
  local list = { "WAVE", "HELLO", "THANK", "CHEER" }
  local function always(r) return function() return r end end
  eq(ns.PickRandom({}, nil, always(1)), nil, "an empty page gives nothing")
  eq(ns.PickRandom(nil, nil, always(1)), nil)
  eq(ns.PickRandom({ "WAVE" }, "WAVE", always(1)), "WAVE", "one emote: that one, every time")
  eq(select(2, ns.PickRandom(list, nil, always(4))), 4, "without a last pick all four can come")
  local asked
  ns.PickRandom(list, "HELLO", function(n) asked = n; return 1 end)
  eq(asked, 3, "the last pick is left out of the draw")
  eq(ns.PickRandom(list, "HELLO", always(1)), "WAVE")
  eq(ns.PickRandom(list, "HELLO", always(2)), "THANK", "positions after the last pick move up by one")
  eq(ns.PickRandom(list, "HELLO", always(3)), "CHEER")
  eq(ns.PickRandom(list, "CHEER", always(3)), "THANK")
  eq(ns.PickRandom(list, "GONE", always(4)), "CHEER", "a last pick that is not on the page leaves out nothing")
  for _, bad in ipairs({ 0, 5, 1.5, "2", false }) do
    eq(ns.PickRandom(list, nil, always(bad)), "WAVE", "a wrong answer counts as 1: " .. tostring(bad))
  end
  eq(ns.PickRandom(list, "WAVE", always(0)), "HELLO")
  eq(ns.PickRandom(list, nil, nil), "WAVE", "without a random source the first")
  -- every emote can come, the last one never does
  for last = 1, 4 do
    local seen = {}
    for r = 1, 3 do seen[ns.PickRandom(list, list[last], always(r))] = true end
    eq(seen[list[last]], nil)
    local n = 0
    for _ in pairs(seen) do n = n + 1 end
    eq(n, 3)
  end
  -- the game's own random source answers in 1..n
  ns.Random = nil
  boot(wow)
  for n = 1, 5 do
    local r = select(2, ns.PickRandom({ "A", "B", "C", "D", "E", "F" }, nil, function(k) return math.random(k) end))
    assert(r >= 1 and r <= 6)
  end
end)

test("1.3: /emotebar random runs a random emote of the bar, never the same twice in a row", function(wow)
  local ns = boot(wow)
  local asked = dice(ns, { 1, 1, 1, 5, 4, 2 })
  for _ = 1, 6 do wow.slash("/emotebar random") end
  eq(emotes(), "WAVE,HELLO,WAVE,LAUGH,CHEER,HELLO")
  eq(table.concat(asked, ","), "6,5,5,5,5,5", "first all six, then all but the last")
  eq(game.performed[1].target, nil, "at your target, like a button")
  eq(#wow.chat, 0, "the emote shows in chat by itself, the addon prints nothing")
  wow.slash("/eb RANDOM")
  eq(#game.performed, 7, "/eb and any case work")
  -- with the game's own random source: many picks, never twice the same in a row
  ns.Random = function(n) return math.random(n) end
  game.performed = {}
  for _ = 1, 200 do wow.slash("/emotebar random") end
  local seen = {}
  for i, p in ipairs(game.performed) do
    seen[p.emote] = true
    if i > 1 then assert(p.emote ~= game.performed[i - 1].emote, "twice in a row: " .. p.emote) end
  end
  for _, token in ipairs(ns.db.emotes) do eq(seen[token], true, token .. " comes up") end
end)

test("1.3: the random emote comes from the page on show only", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar page new")
  wow.slash("/emotebar add bow")
  wow.slash("/emotebar add hug")
  dice(ns, { 1 })
  wow.slash("/emotebar random")
  wow.slash("/emotebar random")
  wow.slash("/emotebar random")
  eq(emotes(), "BOW,HUG,BOW", "page 2: bow and hug take turns")
  ns.Pager():Click()
  wow.slash("/emotebar random")
  eq(game.performed[4].emote, "WAVE", "page 1 now")
  wow.slash("/emotebar random")
  eq(game.performed[5].emote, "HELLO", "the last pick counts across pages")
end)

test("1.3: an empty page and a single emote", function(wow)
  local ns = boot(wow, { saved = { emotes = { "WAVE" } } })
  local asked = dice(ns, { 1 })
  for _ = 1, 3 do ns.Dice():Click() end
  eq(emotes(), "WAVE,WAVE,WAVE", "one emote comes every time")
  eq(#asked, 0, "nothing to draw")
  eq(#wow.chat, 0)
  wow.slash("/emotebar remove wave")
  wow.slash("/emotebar random")
  eq(last(wow), "The bar is empty. Add an emote with /emotebar add wave.")
  ns.Dice():Click()
  eq(last(wow), "The bar is empty. Add an emote with /emotebar add wave.", "the dice button says so too")
  eq(#game.performed, 3)
  eq(ns.Dice():IsShown(), true, "the dice button stays, so the bar does not jump")
  wow.slash("/emotebar add hug")
  wow.slash("/emotebar page new")
  wow.slash("/emotebar random")
  eq(last(wow), "Page 2 is empty.")
  eq(#game.performed, 3)
end)

test("1.3: the dice button sits at the end of the bar, left of the page button, and the bar makes room", function(wow)
  local ns = boot(wow)
  local d = ns.Dice()
  eq(d:IsShown(), true, "shown from the start")
  eq(d.template, "UIPanelButtonTemplate", "a plain button, no secure template")
  eq(d.point[1], "TOPRIGHT")
  eq(d.point[4], -4, "at the right end of the top row")
  eq(d.point[5], -4)
  eq(d.icon.kind, "Texture")
  local sizes = {}
  EmoteBarFrame.SetSize = function(_, w, h) sizes[#sizes + 1] = { w, h } end
  ns.Refresh()
  eq(sizes[#sizes][1], 4 * 2 + 6 * 72 + 5 * 2 + 2 + 26, "six buttons and the dice button")
  eq(sizes[#sizes][2], 4 * 2 + 22)
  eq(ns.BarSize(6, false, true), sizes[#sizes][1])
  local w = ns.BarSize(12, true, true)
  eq(w, 4 * 2 + 6 * 72 + 5 * 2 + 2 + 34 + 2 + 26, "page button and dice button side by side")
  eq(select(2, ns.BarSize(12, true, true)), select(2, ns.BarSize(12)), "the height stays")
  wow.slash("/emotebar page new")
  eq(d.point[4], -(4 + 34 + 2), "with pages: left of the page button")
  eq(ns.Pager().point[4], -4, "the page button keeps its place of 1.2")
  eq(sizes[#sizes][1], ns.BarSize(6, true, true))
  eq(EmoteBarFrame.empty.point[4], (4 * 2 + 6 * 72 + 5 * 2) / 2, "the name of an empty page sits over the emote room")
  wow.slash("/emotebar page delete")
  eq(d.point[4], -4, "one page again: back to the right end")
  -- an empty bar: the name stays clear of the dice button
  ns.pages[1] = {}
  ns.db.emotes = ns.pages[1]
  ns.Refresh()
  eq(sizes[#sizes][1], 4 * 2 + 72 + 2 + 26)
  eq(EmoteBarFrame.empty.point[4], (4 * 2 + 72) / 2)
  eq(EmoteBarFrame.empty.point[5], -(4 * 2 + 22) / 2)
end)

test("1.3: the dice button runs a random emote, drags the bar and explains itself", function(wow)
  local ns = boot(wow)
  dice(ns, { 3, 3 })
  local d = ns.Dice()
  d:Click()
  d:Click()
  eq(emotes(), "THANK,CHEER")
  eq(#wow.chat, 0)
  d.scripts.OnEnter(d)
  eq(wow.tooltip.owner, d)
  eq(wow.tooltip.lines[1], "Random emote")
  eq(wow.tooltip.lines[2], "Click for a random emote from the buttons on show, never the same one twice in a row.")
  eq(wow.tooltip.lines[3], "Drag to move. /emotebar lock locks it.")
  eq(wow.tooltip.lines[4], "/emotebar random off hides this button.")
  d.scripts.OnLeave(d)
  eq(wow.tooltip.shown, false)
  local moved = 0
  EmoteBarFrame.StartMoving = function() moved = moved + 1 end
  d.scripts.OnDragStart(d)
  EmoteBarFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -20)
  d.scripts.OnDragStop(d)
  eq(moved, 1)
  eq(table.concat(EmoteBarDB.point, ","), "TOPLEFT,TOPLEFT,10,-20")
  wow.slash("/emotebar lock")
  d.scripts.OnEnter(d)
  eq(wow.tooltip.lines[3], "Locked. /emotebar lock unlocks it.")
  d.scripts.OnDragStart(d)
  eq(moved, 1, "locked: no move")
end)

test("1.3: /emotebar random off hides the dice button, on shows it, saved for the next login", function(wow)
  local ns = boot(wow)
  local sizes = {}
  EmoteBarFrame.SetSize = function(_, w) sizes[#sizes + 1] = w end
  wow.slash("/emotebar random off")
  eq(last(wow), "The dice button is hidden. /emotebar random still runs a random emote.")
  eq(ns.Dice():IsShown(), false)
  eq(EmoteBarDB.dice, false)
  eq(sizes[#sizes], ns.BarSize(6), "the bar of 1.2 again")
  dice(ns, { 2 })
  wow.slash("/emotebar random")
  eq(emotes(), "HELLO", "the command still works")
  ns = relog(wow, ns)
  eq(ns.db.dice, false)
  eq(ns.Dice(), nil, "a hidden dice button is not even made")
  EmoteBarFrame.SetSize = function(_, w) sizes[#sizes + 1] = w end
  wow.slash("/eb random ON")
  eq(last(wow), "The dice button is shown. A click on it runs a random emote from the buttons on show.")
  eq(ns.Dice():IsShown(), true)
  eq(sizes[#sizes], ns.BarSize(6, false, true))
  ns = relog(wow, ns)
  eq(ns.Dice():IsShown(), true)
  local chat = #wow.chat
  wow.slash("/emotebar random please")
  eq(#wow.chat, chat + 3, "an unknown word shows the help")
  eq(ns.db.dice, true)
  eq(#game.performed, 0, "and runs no emote (the login started a fresh record)")
end)

test("1.3: settings of 1.2 are kept, the dice button comes on top", function(wow)
  local saved = { version = 1, emotes = { "BOW", "WAVE" }, morePages = { { "HUG" }, {} }, page = 2, locked = true, hidden = true, point = { "TOPLEFT", "TOPLEFT", 120, -80 } }
  local ns = boot(wow, { saved = saved })
  eq(#ns.pages, 3)
  eq(pageText(ns, 1), "BOW,WAVE")
  eq(pageText(ns, 2), "HUG")
  eq(pageText(ns, 3), "")
  eq(ns.db.page, 2)
  eq(ns.db.locked, true)
  eq(EmoteBarFrame:IsShown(), false, "a hidden bar stays hidden")
  eq(EmoteBarFrame.point[4], 120)
  eq(EmoteBarDB.version, 1, "1.0 to 1.2 still read the file")
  eq(EmoteBarDB.dice, true, "the new button is on")
  eq(ns.Dice():IsShown(), true)
  wow.slash("/emotebar random")
  eq(emotes(), "HUG", "a random emote of page 2")
  for _, bad in ipairs({ "no", 0, {} }) do
    ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
    EmoteBarDB = nil
    ns = boot(wow, { saved = { emotes = { "WAVE" }, dice = bad } })
    eq(ns.db.dice, true, "a broken value: " .. tostring(bad))
  end
end)

test("1.3: the random emote works in combat and a refused one is reported", function(wow)
  local ns = boot(wow)
  InCombatLockdown = function() return true end
  dice(ns, { 6, 5 })
  ns.Dice():Click()
  wow.slash("/emotebar random")
  eq(emotes(), "LAUGH,DANCE")
  for _, f in ipairs(wow.frames) do
    eq(tostring(f.template or ""):find("Secure", 1, true), nil, "no secure template")
  end
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  EmoteBarDB = nil
  ns = boot(wow, { refuse = true })
  dice(ns, { 2 })
  ns.Dice():Click()
  eq(last(wow), "The game did not run /hello right now.")
  eq(ns.lastRandom, nil, "a refused emote does not count as the last one")
end)

test("1.3: help lists the random command first, in both languages", function(wow)
  local ns = boot(wow)
  wow.slash("/emotebar help")
  eq(wow.chat[#wow.chat - 2], PREFIX .. "/emotebar random runs a random emote from the buttons on show, never the same one twice in a row. /emotebar random off hides the dice button, /emotebar random on shows it.")
  assert(wow.chat[#wow.chat - 1]:find("/emotebar page new", 1, true), "the page help follows")
  assert(last(wow):find("/emotebar add <emote>", 1, true), "the help of 1.1 last")
  ns.eventFrame.events, ns.eventFrame.scripts = {}, {}
  EmoteBarDB = nil
  ns = german(wow)
  wow.slash("/eb zufall")
  eq(wow.chat[#wow.chat - 2], PREFIX .. "/emotebar random führt ein zufälliges Emote der gezeigten Schaltflächen aus, nie zweimal hintereinander dasselbe. /emotebar random off blendet die Würfel-Schaltfläche aus, /emotebar random on blendet sie ein.")
  wow.slash("/eb random aus")
  eq(ns.db.dice, true, "the words on and off stay English")
end)

test("1.3: German client: the dice button and the random answers in German", function(wow)
  local ns = german(wow, { saved = { emotes = {} } })
  local d = ns.Dice()
  d.scripts.OnEnter(d)
  eq(wow.tooltip.lines[1], "Zufalls-Emote")
  eq(wow.tooltip.lines[2], "Klicken für ein zufälliges Emote der gezeigten Schaltflächen, nie zweimal hintereinander dasselbe.")
  eq(wow.tooltip.lines[3], "Zum Verschieben ziehen. /emotebar lock sperrt die Leiste.")
  eq(wow.tooltip.lines[4], "/emotebar random off blendet diese Schaltfläche aus.")
  d:Click()
  eq(last(wow), "Die Leiste ist leer. Füge ein Emote mit /emotebar add winken hinzu.")
  wow.slash("/emotebar random off")
  eq(last(wow), "Die Würfel-Schaltfläche ist ausgeblendet. /emotebar random führt weiterhin ein zufälliges Emote aus.")
  wow.slash("/emotebar random on")
  eq(last(wow), "Die Würfel-Schaltfläche ist eingeblendet. Ein Klick darauf führt ein zufälliges Emote der gezeigten Schaltflächen aus.")
  wow.slash("/emotebar add winken")
  wow.slash("/emotebar page new")
  wow.slash("/emotebar random")
  eq(last(wow), "Seite 2 ist leer.")
  wow.slash("/emotebar page 1")
  wow.slash("/emotebar random")
  eq(game.performed[1].emote, "WAVE", "the token, as with the buttons")
  for _, line in ipairs(wow.chat) do
    eq(line:find("|", #PREFIX + 1, true), nil, "no | in: " .. line)
  end
end)

test("1.3: addon defines only its own globals, also with the random emote", function(wow, installed, before)
  local ns = boot(wow)
  wow.slash("/emotebar random")
  ns.Dice():Click()
  ns.Dice().scripts.OnEnter(ns.Dice())
  wow.slash("/emotebar random off")
  wow.slash("/emotebar random on")
  wow.slash("/emotebar random x")
  local allowed = { EmoteBarDB = true, EmoteBarFrame = true, SLASH_EMOTEBAR1 = true, SLASH_EMOTEBAR2 = true,
    C_ChatInfo = true, MAXEMOTEINDEX = true }
  for k in pairs(_G) do
    local fake = type(k) == "string" and k:match("^EMOTE%d+_[A-Z]+%d*$")
    if not before[k] and not installed[k] and not allowed[k] and not fake then error("unexpected global " .. tostring(k)) end
  end
end)
