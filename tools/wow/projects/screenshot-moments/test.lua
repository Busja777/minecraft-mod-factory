-- Tests for Screenshot Moments, run by tools/wow/client/run.lua.

-- The stand-in client has no timers, screenshots, combat lockdown, achievements, items or loot texts;
-- these are the game functions and GlobalStrings the addon reads. UIParent is the client's own, with
-- Hide and Show blocked during combat lockdown like in the game.
local STAND_IN = { "C_Timer", "Screenshot", "InCombatLockdown", "GetAchievementInfo", "C_Item", "GetItemInfo", "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE" }
local game

local EPIC_LINK = "|cnIQ4:|Hitem:212395::::::::80:::::|h[Fang of the Deep]|h|r"
local RARE_LINK = "|cff0070dd|Hitem:190001::::::::80:::::|h[Plain Blade]|h|r"
local LEGENDARY_LINK = "|cffff8000|Hitem:19019::::::::80:::::|h[Thunderfury]|h|r"
local UNCACHED_LINK = "|cnIQ4:|Hitem:999999::::::::80:::::|h[Unknown Thing]|h|r"

local function client(g)
  game = {
    timers = {}, shots = 0, fail = false,
    combat = false, blocked = 0, hides = 0, shows = 0, uiAtShot = {},
    achievements = { [6] = "Level 10", [46] = "Explore Elwynn Forest" },
    quality = { [212395] = 4, [190001] = 3, [19019] = 5 },
    infoQuality = {}, -- items only C_Item.GetItemInfo knows
  }
  for k, v in pairs(g or {}) do game[k] = v end
  C_Timer = { After = function(seconds, fn) table.insert(game.timers, { seconds = seconds, fn = fn }) end }
  Screenshot = function()
    if game.fail then error("no screenshot") end
    game.shots = game.shots + 1
    game.uiAtShot[game.shots] = UIParent:IsShown()
  end
  InCombatLockdown = function() return game.combat end
  local ui = UIParent
  ui.Hide = function(self)
    if game.combat then game.blocked = game.blocked + 1 return end
    game.hides = game.hides + 1
    self.shown = false
  end
  ui.Show = function(self)
    if game.combat then game.blocked = game.blocked + 1 return end
    game.shows = game.shows + 1
    self.shown = true
  end
  GetAchievementInfo = function(id)
    if game.achievements[id] == nil then return nil end
    return id, game.achievements[id], 10, true
  end
  local function id(link) return tonumber(tostring(link):match("item:(%d+)")) end
  C_Item = {
    GetItemQualityByID = function(link) return game.quality[id(link)] end,
    GetItemInfo = function(link)
      local q = game.infoQuality[id(link)]
      if q == nil then return nil end
      return "Name", link, q
    end,
  }
  LOOT_ITEM_SELF = game.lootSelf or "You receive loot: %s"
  LOOT_ITEM_SELF_MULTIPLE = game.lootSelfMultiple or "You receive loot: %sx%d"
end

local function boot(wow, g, saved)
  client(g)
  ScreenshotMomentsDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "ScreenshotMoments")
  wow.fire("PLAYER_LOGIN")
  return ns
end

-- Lets the planned timers run, then the game answers the screenshot.
local function settle(wow, answer)
  local timers = game.timers
  game.timers = {}
  for _, t in ipairs(timers) do t.fn() end
  if answer ~= false then wow.fire(answer or "SCREENSHOT_SUCCEEDED") end
end

local function later(wow, seconds) wow.clock = wow.clock + seconds end
local function lastChat(wow) return wow.chat[#wow.chat] end
local function has(text, part) return text ~= nil and text:find(part, 1, true) ~= nil end

local P = "|cffffd100Screenshot Moments:|r "
local SECRET = { secret = true }

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow)
  wow.fire("PLAYER_LEVEL_UP", 12)
  settle(wow)
  wow.slash("/smo")
  wow.slash("/smo off")
  wow.slash("/smo test")
  settle(wow)
  wow.slash("/shotmoments on")
  wow.slash("/smo noui on")
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 13)
  settle(wow)
  wow.fire("PLAYER_REGEN_DISABLED")
  wow.fire("PLAYER_REGEN_ENABLED")
  local allowed = { ScreenshotMomentsDB = true, SLASH_SHOTMOMENTS1 = true, SLASH_SHOTMOMENTS2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("login creates the account-wide settings, switched on", function(wow)
  local ns = boot(wow)
  eq(ScreenshotMomentsDB.version, 3)
  eq(ScreenshotMomentsDB.settings.on, true)
  eq(ScreenshotMomentsDB.settings.moments.level, true)
  eq(ScreenshotMomentsDB.settings.moments.achievement, true)
  eq(ScreenshotMomentsDB.settings.moments.loot, true)
  eq(ScreenshotMomentsDB.settings.noui, false, "screenshots keep the interface until the player says so")
  eq(ns.db, ScreenshotMomentsDB)
  eq(#wow.chat, 0, "nothing in chat at login")
end)

test("a level up takes one screenshot a second later and names the level", function(wow)
  boot(wow)
  wow.fire("PLAYER_LEVEL_UP", 42, 100, 0, 0)
  eq(#game.timers, 1)
  eq(game.timers[1].seconds, 1, "after a second")
  eq(game.shots, 0, "not at once")
  settle(wow)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "Screenshot saved: level 42.")
end)

test("an achievement takes one screenshot and names the achievement", function(wow)
  boot(wow)
  wow.fire("ACHIEVEMENT_EARNED", 46, false)
  settle(wow)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "Screenshot saved: achievement Explore Elwynn Forest.")
  later(wow, 20)
  wow.fire("ACHIEVEMENT_EARNED", 6)
  settle(wow)
  eq(game.shots, 2, "without the second value as well")
  eq(lastChat(wow), P .. "Screenshot saved: achievement Level 10.")
end)

test("an achievement the account had already earned takes no screenshot", function(wow)
  boot(wow)
  wow.fire("ACHIEVEMENT_EARNED", 46, true)
  settle(wow, false)
  eq(game.shots, 0)
  eq(#wow.chat, 0)
end)

test("epic loot of the player takes one screenshot and names the item", function(wow)
  boot(wow)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. EPIC_LINK .. ".", "Yubi")
  settle(wow)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "Screenshot saved: epic loot " .. EPIC_LINK .. ".")
  later(wow, 10)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. LEGENDARY_LINK .. "x2", "Yubi")
  settle(wow)
  eq(game.shots, 2, "several at once, legendary counts")
  eq(lastChat(wow), P .. "Screenshot saved: epic loot " .. LEGENDARY_LINK .. ".")
end)

test("loot below epic, other players' loot and other lines take no screenshot", function(wow)
  boot(wow)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. RARE_LINK .. ".")
  wow.fire("CHAT_MSG_LOOT", "Ohm receives loot: " .. EPIC_LINK .. ".")
  wow.fire("CHAT_MSG_LOOT", "You receive item: " .. EPIC_LINK .. ".")
  wow.fire("CHAT_MSG_LOOT", "You receive loot: Fang of the Deep.")
  wow.fire("CHAT_MSG_LOOT", nil)
  settle(wow, false)
  eq(game.shots, 0)
  eq(#game.timers, 0)
  eq(#wow.chat, 0)
end)

test("a German client: the German loot line counts, the English one is not a German line", function(wow)
  boot(wow, { lootSelf = "Ihr erhaltet Beute: %s", lootSelfMultiple = "Ihr erhaltet Beute: %sx%d" })
  wow.fire("CHAT_MSG_LOOT", "Ohm erhält Beute: " .. EPIC_LINK .. ".")
  wow.fire("CHAT_MSG_LOOT", "Ihr erhaltet Beute: " .. RARE_LINK .. ".")
  settle(wow, false)
  eq(game.shots, 0)
  wow.fire("CHAT_MSG_LOOT", "Ihr erhaltet Beute: " .. EPIC_LINK .. "x3.")
  settle(wow)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "Screenshot saved: epic loot " .. EPIC_LINK .. ".")
end)

test("the loot lines fall back to English when the client has no text", function(wow)
  local ns = boot(wow)
  LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = nil, SECRET
  local patterns = ns.LootPatterns()
  eq(ns.SelfLootLink("You receive loot: " .. EPIC_LINK, patterns), EPIC_LINK)
  eq(ns.SelfLootLink("You receive loot: " .. EPIC_LINK .. "x2.", patterns), EPIC_LINK)
  eq(ns.SelfLootLink("You receive loot: nothing", patterns), nil)
end)

test("secret loot texts and secret qualities are skipped", function(wow)
  local ns = boot(wow)
  wow.fire("CHAT_MSG_LOOT", SECRET)
  game.quality[212395] = SECRET
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. EPIC_LINK .. ".")
  settle(wow, false)
  eq(game.shots, 0)
  eq(ns.IsEpic(SECRET), false)
  eq(ns.IsEpic(nil), false)
  eq(ns.IsEpic(3), false)
  eq(ns.IsEpic(4), true)
  eq(ns.SelfLootLink(SECRET, ns.LootPatterns()), nil)
end)

test("the quality comes from C_Item.GetItemInfo when the first answer is missing, unknown items are skipped", function(wow)
  boot(wow)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. UNCACHED_LINK .. ".")
  settle(wow, false)
  eq(game.shots, 0, "quality unknown")
  game.infoQuality[999999] = 4
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. UNCACHED_LINK .. ".")
  settle(wow)
  eq(game.shots, 1)
  C_Item = nil
  GetItemInfo = function(link) return "Name", link, 5 end
  later(wow, 10)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. RARE_LINK .. ".")
  settle(wow)
  eq(game.shots, 2, "the old GetItemInfo without C_Item")
end)

test("at most one screenshot in 10 seconds", function(wow)
  boot(wow)
  wow.fire("PLAYER_LEVEL_UP", 20)
  settle(wow)
  later(wow, 5)
  wow.fire("ACHIEVEMENT_EARNED", 46, false)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. EPIC_LINK .. ".")
  settle(wow, false)
  eq(game.shots, 1, "too soon")
  eq(#game.timers, 0)
  later(wow, 4)
  wow.fire("PLAYER_LEVEL_UP", 21)
  settle(wow, false)
  eq(game.shots, 1, "still too soon after 9 seconds")
  later(wow, 1)
  wow.fire("PLAYER_LEVEL_UP", 22)
  settle(wow)
  eq(game.shots, 2, "10 seconds after the last one")
  eq(lastChat(wow), P .. "Screenshot saved: level 22.")
end)

test("moments within the second before the screenshot share it and are all named", function(wow)
  boot(wow)
  wow.fire("PLAYER_LEVEL_UP", 10)
  later(wow, 0.5)
  wow.fire("ACHIEVEMENT_EARNED", 6, false)
  wow.fire("ACHIEVEMENT_EARNED", 6, false)
  eq(#game.timers, 1, "one screenshot planned")
  settle(wow)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "Screenshot saved: level 10, achievement Level 10.")
end)

test("entering the world also ends the loading block", function(wow)
  boot(wow)
  wow.fire("LOADING_SCREEN_ENABLED")
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  wow.fire("PLAYER_LEVEL_UP", 40)
  settle(wow)
  eq(game.shots, 1, "no LOADING_SCREEN_DISABLED, but the world is there")
end)

test("no screenshot during a loading screen", function(wow)
  boot(wow)
  wow.fire("LOADING_SCREEN_ENABLED")
  wow.fire("PLAYER_LEVEL_UP", 30)
  settle(wow, false)
  eq(game.shots, 0, "moment during the loading screen")
  wow.fire("LOADING_SCREEN_DISABLED")
  wow.fire("PLAYER_LEVEL_UP", 31)
  wow.fire("LOADING_SCREEN_ENABLED")
  settle(wow, false)
  eq(game.shots, 0, "loading screen came up during the second")
  wow.fire("LOADING_SCREEN_DISABLED")
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 32)
  settle(wow)
  eq(game.shots, 1, "after the loading screen")
  eq(#wow.chat, 1)
end)

test("/smo off stops every moment, is saved, and /smo on brings them back", function(wow)
  boot(wow)
  wow.slash("/smo off")
  eq(ScreenshotMomentsDB.settings.on, false)
  eq(lastChat(wow), P .. "Screenshots at special moments are off.")
  local from = #wow.chat
  wow.fire("PLAYER_LEVEL_UP", 40)
  wow.fire("ACHIEVEMENT_EARNED", 46, false)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. EPIC_LINK .. ".")
  settle(wow, false)
  eq(game.shots, 0)
  eq(#wow.chat, from)
  wow.slash("/shotmoments ON")
  eq(ScreenshotMomentsDB.settings.on, true)
  eq(lastChat(wow), P .. "Screenshots at a level up, an achievement and epic loot are on.")
  wow.fire("PLAYER_LEVEL_UP", 41)
  settle(wow)
  eq(game.shots, 1)
end)

test("the off switch survives a reload", function(wow)
  boot(wow, nil, { version = 1, settings = { on = false } })
  eq(ScreenshotMomentsDB.settings.on, false)
  wow.fire("PLAYER_LEVEL_UP", 50)
  settle(wow, false)
  eq(game.shots, 0)
end)

test("/smo shows the state and the commands, without a | in the help", function(wow)
  boot(wow)
  wow.slash("/smo")
  eq(wow.chat[1], P .. "Screenshots at a level up, an achievement and epic loot are on.")
  eq(wow.chat[2], P .. "Level up (/smo level): on")
  eq(wow.chat[3], P .. "Achievement (/smo achievement): on")
  eq(wow.chat[4], P .. "Epic loot (/smo loot): on")
  eq(wow.chat[5], P .. "Without the interface (/smo noui): off")
  eq(wow.chat[6], P .. "/smo on or /smo off switches the screenshots, /smo test takes a test screenshot. They are saved in the Screenshots folder of the game.")
  eq(wow.chat[7], P .. "/smo level, /smo achievement or /smo loot with on or off after it switches one moment, for example /smo loot off.")
  eq(wow.chat[8], P .. "/smo noui on takes the screenshots without the interface, /smo noui off with it. In combat the interface always stays in the picture.")
  for i = 1, 8 do eq(has(wow.chat[i]:sub(#P + 1), "|"), false, "no | in line " .. i) end
  wow.slash("/shotmoments whatever")
  eq(#wow.chat, 16, "unknown words show the state and the help")
end)

test("/smo test takes a screenshot even while switched off, but keeps the 10 seconds", function(wow)
  boot(wow)
  wow.slash("/smo off")
  wow.slash("/smo test")
  eq(lastChat(wow), P .. "A test screenshot follows in a second.")
  settle(wow)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "Screenshot saved: test.")
  later(wow, 3)
  wow.slash("/smo test")
  settle(wow, false)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "The last screenshot was just taken. Try again in 7 seconds.")
  wow.fire("LOADING_SCREEN_ENABLED")
  later(wow, 10)
  wow.slash("/smo test")
  eq(lastChat(wow), P .. "Not during a loading screen.")
end)

test("a failed screenshot says so in chat", function(wow)
  boot(wow, { fail = true })
  wow.fire("PLAYER_LEVEL_UP", 60)
  settle(wow, false)
  eq(lastChat(wow), P .. "The screenshot did not work: level 60.")
  game.fail = false
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 61)
  settle(wow, "SCREENSHOT_FAILED")
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "The screenshot did not work: level 61.", "the game's own answer")
  Screenshot = nil
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 62)
  settle(wow, false)
  eq(lastChat(wow), P .. "The screenshot did not work: level 62.", "no Screenshot function")
end)

test("screenshots the player takes by key get no chat line", function(wow)
  boot(wow)
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(#wow.chat, 0)
  wow.fire("PLAYER_LEVEL_UP", 70)
  settle(wow)
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(#wow.chat, 1, "only one line for ours")
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 71)
  settle(wow, false)
  later(wow, 6)
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(#wow.chat, 1, "an answer long after ours is not ours")
end)

test("secret or missing level and achievement values still take the screenshot", function(wow)
  local ns = boot(wow)
  wow.fire("PLAYER_LEVEL_UP", SECRET)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot saved: new level.")
  later(wow, 10)
  wow.fire("ACHIEVEMENT_EARNED", SECRET, SECRET)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot saved: achievement.")
  later(wow, 10)
  GetAchievementInfo = function() return 1, SECRET end
  wow.fire("ACHIEVEMENT_EARNED", 46, false)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot saved: achievement.")
  later(wow, 10)
  GetAchievementInfo = nil
  wow.fire("ACHIEVEMENT_EARNED", 999, false)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot saved: achievement.")
  eq(game.shots, 4)
  eq(ns.LevelOccasion(0), "new level")
  eq(ns.LevelOccasion(80.0), "level 80")
end)

test("without C_Timer the screenshot is taken at once", function(wow)
  boot(wow)
  C_Timer = nil
  wow.fire("PLAYER_LEVEL_UP", 15)
  eq(game.shots, 1)
end)

test("events before login change nothing", function(wow)
  client()
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LEVEL_UP", 5)
  wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. EPIC_LINK .. ".")
  wow.slash("/smo test")
  settle(wow, false)
  eq(ScreenshotMomentsDB, nil)
  eq(game.shots, 0)
  eq(#wow.chat, 0)
end)

test("game format strings become anchored patterns", function(wow)
  local ns = boot(wow)
  eq(ns.FormatPattern("You receive loot: %s"), "^You receive loot: (.+)%.?$")
  eq(ns.FormatPattern("You receive loot: %sx%d."), "^You receive loot: (.+)x(%d+)%.?$")
  eq(ns.FormatPattern("%1$s (100%%)"), "^(.+) %(100%%%)%.?$", "a doubled % is one % on screen")
  eq(("Fang (100%)"):find(ns.FormatPattern("%1$s (100%%)")) ~= nil, true)
  eq(ns.FirstLink("a " .. RARE_LINK .. " b"), RARE_LINK)
  eq(ns.FirstLink("a |Hitem:5|h[X]|h b"), "|Hitem:5|h[X]|h", "a link without colour")
  eq(ns.FirstLink("no link"), nil)
  local state = {}
  eq(ns.Offer(state, 100, "a"), "shoot")
  eq(ns.Offer(state, 100.5, "b"), "join")
  eq(#ns.Take(state), 2)
  eq(ns.Offer(state, 105, "c"), "wait")
  eq(ns.WaitLeft(state, 105), 5)
  eq(ns.Offer(state, 110, "d"), "shoot")
  state.loading = true
  eq(ns.Take(state), nil, "a loading screen drops the waiting screenshot")
  eq(ns.Offer(state, 200, "e"), "loading")
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- Every command in a text with its words: "/smo on, /smo off, /smo test".
local WORDS = { on = true, off = true, test = true, level = true, achievement = true, loot = true, noui = true }
local function commands(text)
  local out = {}
  for cmd, rest in text:gmatch("(/s%a+)([^,%.%(%)/]*)") do
    if cmd == "/smo" or cmd == "/shotmoments" then
      local word = rest:match("^ (%a+)")
      out[#out + 1] = (word and WORDS[word]) and (cmd .. " " .. word) or cmd
    end
  end
  return table.concat(out, ", ")
end

local function german(wow, g, saved)
  wow.locale = "deDE"
  return boot(wow, g or { lootSelf = "Ihr erhaltet Beute: %s", lootSelfMultiple = "Ihr erhaltet Beute: %sx%d" }, saved)
end

test("German client: the chat lines of the moments are German", function(wow)
  german(wow, { lootSelf = "Ihr erhaltet Beute: %s", lootSelfMultiple = "Ihr erhaltet Beute: %sx%d",
    achievements = { [6] = "Stufe 10", [46] = "Erkundet den Wald von Elwynn" } })
  wow.fire("PLAYER_LEVEL_UP", 42)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot gespeichert: Stufe 42.")
  later(wow, 10)
  wow.fire("ACHIEVEMENT_EARNED", 46, false)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot gespeichert: Erfolg Erkundet den Wald von Elwynn.", "the achievement name from the game")
  later(wow, 10)
  wow.fire("CHAT_MSG_LOOT", "Ihr erhaltet Beute: " .. EPIC_LINK .. ".")
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot gespeichert: epische Beute " .. EPIC_LINK .. ".")
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 43)
  wow.fire("ACHIEVEMENT_EARNED", 6, false)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot gespeichert: Stufe 43, Erfolg Stufe 10.", "shared screenshot")
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", SECRET)
  wow.fire("ACHIEVEMENT_EARNED", SECRET)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot gespeichert: neue Stufe, Erfolg.")
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 44)
  settle(wow, "SCREENSHOT_FAILED")
  eq(lastChat(wow), P .. "Der Screenshot hat nicht geklappt: Stufe 44.")
  eq(game.shots, 6)
end)

test("German client: every answer to a command in German", function(wow)
  german(wow)
  wow.slash("/smo")
  eq(wow.chat[1], P .. "Screenshots bei einem Stufenaufstieg, einem Erfolg und epischer Beute sind an.")
  eq(wow.chat[2], P .. "Stufenaufstieg (/smo level): an")
  eq(wow.chat[5], P .. "Ohne Interface (/smo noui): aus")
  eq(wow.chat[6], P .. "/smo on oder /smo off schaltet die Screenshots ein oder aus, /smo test macht einen Test-Screenshot. Sie landen im Ordner Screenshots des Spiels.")
  wow.slash("/smo off")
  eq(lastChat(wow), P .. "Screenshots bei besonderen Momenten sind aus.")
  wow.slash("/smo test")
  eq(lastChat(wow), P .. "Ein Test-Screenshot folgt in einer Sekunde.")
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot gespeichert: Test.")
  later(wow, 3)
  wow.slash("/smo test")
  eq(lastChat(wow), P .. "Der letzte Screenshot wurde gerade gemacht. Versuch es in 7 Sekunden noch mal.")
  wow.fire("LOADING_SCREEN_ENABLED")
  later(wow, 10)
  wow.slash("/shotmoments test")
  eq(lastChat(wow), P .. "Nicht während eines Ladebildschirms.")
  wow.slash("/smo on")
  eq(lastChat(wow), P .. "Screenshots bei einem Stufenaufstieg, einem Erfolg und epischer Beute sind an.", "the commands stay English")
end)

test("German client: the off switch saved in 1.0 is kept", function(wow)
  german(wow, nil, { version = 1, settings = { on = false } })
  eq(ScreenshotMomentsDB.settings.on, false)
  wow.fire("PLAYER_LEVEL_UP", 50)
  settle(wow, false)
  eq(game.shots, 0)
  eq(#wow.chat, 0)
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
  eq(n, 28, "every text on screen has its German one")
  eq(commands("/smo on or /smo off switches, /shotmoments shows."), "/smo on, /smo off, /shotmoments")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enUS"
  local ns = boot(wow)
  eq(next(ns.L), nil)
  wow.fire("PLAYER_LEVEL_UP", 12)
  settle(wow)
  eq(lastChat(wow), P .. "Screenshot saved: level 12.")
  wow.slash("/smo off")
  eq(lastChat(wow), P .. "Screenshots at special moments are off.")
end)

-- 1.2: each moment on its own --------------------------------------------------------------------------

-- Fires all three moments 10 seconds apart; → how many screenshots each one took.
local function allMoments(wow)
  local out = {}
  for _, m in ipairs({
    { "level", function() wow.fire("PLAYER_LEVEL_UP", 33) end },
    { "achievement", function() wow.fire("ACHIEVEMENT_EARNED", 46, false) end },
    { "loot", function() wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. EPIC_LINK .. ".") end },
  }) do
    later(wow, 10)
    local before = game.shots
    m[2]()
    settle(wow)
    out[m[1]] = game.shots - before
  end
  return out
end

test("/smo level off stops only the level screenshots, is saved, and /smo level on brings them back", function(wow)
  boot(wow)
  wow.slash("/smo level off")
  eq(lastChat(wow), P .. "Level up (/smo level): off")
  eq(ScreenshotMomentsDB.settings.moments.level, false)
  eq(ScreenshotMomentsDB.settings.on, true, "the global switch stays")
  local shots = allMoments(wow)
  eq(shots.level, 0)
  eq(shots.achievement, 1)
  eq(shots.loot, 1)
  wow.slash("/smo level on")
  eq(lastChat(wow), P .. "Level up (/smo level): on")
  eq(ScreenshotMomentsDB.settings.moments.level, true)
  shots = allMoments(wow)
  eq(shots.level, 1)
end)

test("achievement and loot can each be switched off on their own", function(wow)
  boot(wow)
  wow.slash("/smo achievement off")
  eq(lastChat(wow), P .. "Achievement (/smo achievement): off")
  local shots = allMoments(wow)
  eq(shots.level, 1)
  eq(shots.achievement, 0)
  eq(shots.loot, 1)
  wow.slash("/smo achievement on")
  wow.slash("/smo loot off")
  eq(lastChat(wow), P .. "Epic loot (/smo loot): off")
  shots = allMoments(wow)
  eq(shots.level, 1)
  eq(shots.achievement, 1)
  eq(shots.loot, 0)
end)

test("the state lists every moment, and the global line never promises a moment that is off", function(wow)
  boot(wow)
  wow.slash("/smo loot off")
  local from = #wow.chat
  wow.slash("/smo")
  eq(wow.chat[from + 1], P .. "Screenshots at special moments are on, but not at every moment:")
  eq(wow.chat[from + 2], P .. "Level up (/smo level): on")
  eq(wow.chat[from + 3], P .. "Achievement (/smo achievement): on")
  eq(wow.chat[from + 4], P .. "Epic loot (/smo loot): off")
  from = #wow.chat
  wow.slash("/smo on")
  eq(#wow.chat, from + 4, "/smo on lists the moments when one is off")
  eq(wow.chat[from + 1], P .. "Screenshots at special moments are on, but not at every moment:")
  eq(lastChat(wow), P .. "Epic loot (/smo loot): off")
  wow.slash("/smo loot on")
  from = #wow.chat
  wow.slash("/smo on")
  eq(#wow.chat, from + 1, "all on: the one line of 1.0")
  eq(lastChat(wow), P .. "Screenshots at a level up, an achievement and epic loot are on.")
end)

test("every moment off: no screenshot, a clear state, /smo test still works", function(wow)
  boot(wow)
  wow.slash("/smo level off")
  wow.slash("/smo achievement off")
  wow.slash("/smo loot off")
  local shots = allMoments(wow)
  eq(shots.level + shots.achievement + shots.loot, 0)
  wow.slash("/smo on")
  eq(wow.chat[#wow.chat - 3], P .. "Screenshots are on, but every moment is switched off:")
  later(wow, 10)
  wow.slash("/smo test")
  settle(wow)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "Screenshot saved: test.")
end)

test("switching a moment while all screenshots are off says so, and the choice counts after /smo on", function(wow)
  boot(wow)
  wow.slash("/smo off")
  wow.slash("/smo loot off")
  eq(wow.chat[#wow.chat - 1], P .. "Epic loot (/smo loot): off")
  eq(lastChat(wow), P .. "All screenshots are still off, /smo on switches them back on.")
  local shots = allMoments(wow)
  eq(shots.level + shots.achievement + shots.loot, 0, "the global off still wins")
  wow.slash("/smo on")
  shots = allMoments(wow)
  eq(shots.level, 1)
  eq(shots.achievement, 1)
  eq(shots.loot, 0)
end)

test("moment words forgive case, plurals and short forms; unknown words change nothing", function(wow)
  boot(wow)
  wow.slash("/smo LEVEL Off")
  eq(ScreenshotMomentsDB.settings.moments.level, false)
  wow.slash("/shotmoments achievements off")
  eq(ScreenshotMomentsDB.settings.moments.achievement, false)
  wow.slash("/smo   lvl   on  ")
  eq(ScreenshotMomentsDB.settings.moments.level, true)
  local from = #wow.chat
  wow.slash("/smo loot")
  eq(#wow.chat, from + 1, "the word alone shows the moment")
  eq(lastChat(wow), P .. "Epic loot (/smo loot): on")
  eq(ScreenshotMomentsDB.settings.moments.loot, true)
  from = #wow.chat
  wow.slash("/smo loot maybe")
  eq(ScreenshotMomentsDB.settings.moments.loot, true, "nothing changed")
  eq(wow.chat[#wow.chat - 1], P .. "/smo level, /smo achievement or /smo loot with on or off after it switches one moment, for example /smo loot off.")
  eq(#wow.chat, from + 8, "the state and the help")
  wow.slash("/smo epic off")
  eq(ScreenshotMomentsDB.settings.moments.loot, true, "no moment called epic")
end)

test("saved data of 1.0 and 1.1 is kept and gets the moments, all on", function(wow)
  local ns = boot(wow, nil, { version = 1, settings = { on = false } })
  eq(ScreenshotMomentsDB.version, 3)
  eq(ScreenshotMomentsDB.settings.on, false, "the off switch of 1.0 stays")
  eq(ScreenshotMomentsDB.settings.moments.level, true)
  eq(ScreenshotMomentsDB.settings.moments.achievement, true)
  eq(ScreenshotMomentsDB.settings.moments.loot, true)
  eq(ns.db, ScreenshotMomentsDB)
  wow.slash("/smo on")
  eq(lastChat(wow), P .. "Screenshots at a level up, an achievement and epic loot are on.")
end)

test("1.1 data switched on keeps working, other saved fields stay", function(wow)
  boot(wow, nil, { version = 1, settings = { on = true }, extra = "kept" })
  eq(ScreenshotMomentsDB.settings.on, true)
  eq(ScreenshotMomentsDB.extra, "kept")
  wow.fire("PLAYER_LEVEL_UP", 22)
  settle(wow)
  eq(game.shots, 1)
end)

test("the moment choices survive a reload", function(wow)
  boot(wow, nil, { version = 2, settings = { on = true, moments = { level = true, achievement = false, loot = false } } })
  eq(ScreenshotMomentsDB.settings.moments.achievement, false)
  eq(ScreenshotMomentsDB.settings.moments.loot, false)
  local shots = allMoments(wow)
  eq(shots.level, 1)
  eq(shots.achievement, 0)
  eq(shots.loot, 0)
end)

test("moments switched off do not join a shared screenshot", function(wow)
  boot(wow)
  wow.slash("/smo achievement off")
  wow.fire("PLAYER_LEVEL_UP", 10)
  wow.fire("ACHIEVEMENT_EARNED", 6, false)
  settle(wow)
  eq(game.shots, 1)
  eq(lastChat(wow), P .. "Screenshot saved: level 10.")
end)

test("migration, moment switches and command reading as pure logic", function(wow)
  local ns = boot(wow)
  local s = ns.Migrate(nil)
  eq(s.on, true)
  eq(s.moments.loot, true)
  s = ns.Migrate({ on = false, moments = "broken" })
  eq(s.on, false)
  eq(type(s.moments), "table")
  s = ns.Migrate({ on = true, moments = { level = false, achievement = "no", other = 1 } })
  eq(s.moments.level, false, "a saved choice stays")
  eq(s.moments.achievement, true, "a broken value starts on")
  eq(s.moments.other, 1, "unknown saved fields are not deleted")
  eq(ns.MomentOn(s, "level"), false)
  eq(ns.MomentOn(s, "loot"), true)
  eq(ns.MomentOn({ on = false, moments = {} }, "loot"), false)
  eq(ns.MomentOn({ on = true }, "loot"), true, "settings without moments")
  eq(ns.MomentOn(nil, "loot"), false)
  eq(ns.MomentsState({ moments = {} }), "all")
  eq(ns.MomentsState({ moments = { loot = false } }), "some")
  eq(ns.MomentsState({ moments = { level = false, achievement = false, loot = false } }), "none")
  local a, k, v = ns.ParseCommand("level off")
  eq(a, "moment"); eq(k, "level"); eq(v, false)
  a, k, v = ns.ParseCommand("Achievement ON")
  eq(a, "moment"); eq(k, "achievement"); eq(v, true)
  a, k, v = ns.ParseCommand("loot")
  eq(a, "moment"); eq(k, "loot"); eq(v, nil)
  eq(ns.ParseCommand("loot sometimes"), "help")
  eq(ns.ParseCommand("on please"), "on", "1.0 read only the first word")
  eq(ns.ParseCommand(""), "help")
  eq(ns.ParseCommand(nil), "help")
  eq(ns.ParseCommand("test"), "test")
end)

test("German client: the moment switches and the list answer in German", function(wow)
  german(wow)
  wow.slash("/smo loot off")
  eq(lastChat(wow), P .. "Epische Beute (/smo loot): aus")
  wow.slash("/smo")
  eq(wow.chat[2], P .. "Screenshots bei besonderen Momenten sind an, aber nicht bei jedem:")
  eq(wow.chat[3], P .. "Stufenaufstieg (/smo level): an")
  eq(wow.chat[4], P .. "Erfolg (/smo achievement): an")
  eq(wow.chat[5], P .. "Epische Beute (/smo loot): aus")
  eq(wow.chat[6], P .. "Ohne Interface (/smo noui): aus")
  eq(wow.chat[#wow.chat - 1], P .. "/smo level, /smo achievement oder /smo loot mit on oder off dahinter schaltet einen Moment ein oder aus, zum Beispiel /smo loot off.")
  wow.slash("/smo off")
  wow.slash("/smo level off")
  eq(lastChat(wow), P .. "Alle Screenshots sind noch aus, /smo on schaltet sie wieder ein.")
  wow.slash("/smo achievement off")
  wow.slash("/smo on")
  eq(wow.chat[#wow.chat - 3], P .. "Screenshots sind an, aber jeder Moment ist ausgeschaltet:")
end)

-- 1.3: screenshots without the interface ---------------------------------------------------------------

-- Runs the timers planned so far (the second before the screenshot), without the game's answer.
local function runTimers()
  local timers = game.timers
  game.timers = {}
  for _, t in ipairs(timers) do t.fn() end
end

local function noui(wow, g, saved)
  local ns = boot(wow, g, saved)
  wow.slash("/smo noui on")
  return ns
end

test("by default the screenshot keeps the interface, as before", function(wow)
  boot(wow)
  wow.fire("PLAYER_LEVEL_UP", 42)
  settle(wow)
  eq(game.shots, 1)
  eq(game.uiAtShot[1], true)
  eq(game.hides, 0)
  eq(game.shows, 0)
  eq(#game.timers, 0, "no safety timer")
end)

test("/smo noui on hides the interface right before the screenshot, success brings it back", function(wow)
  local ns = noui(wow)
  eq(ScreenshotMomentsDB.settings.noui, true)
  eq(wow.chat[1], P .. "Without the interface (/smo noui): on")
  eq(wow.chat[2], P .. "The interface is hidden for each screenshot and comes back right after. In combat it stays in the picture.")
  wow.fire("PLAYER_LEVEL_UP", 42)
  eq(UIParent:IsShown(), true, "not hidden during the second before")
  runTimers()
  eq(game.shots, 1)
  eq(game.uiAtShot[1], false, "the picture has no interface")
  eq(UIParent:IsShown(), false)
  eq(ns.uiHidden, true)
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(UIParent:IsShown(), true, "back on the game's answer")
  eq(ns.uiHidden, false)
  eq(lastChat(wow), P .. "Screenshot saved: level 42.")
  eq(game.hides, 1)
  eq(game.shows, 1)
  runTimers()
  eq(game.shows, 1, "the safety timer finds nothing to do")
end)

test("SCREENSHOT_FAILED brings the interface back", function(wow)
  noui(wow)
  wow.fire("ACHIEVEMENT_EARNED", 46, false)
  runTimers()
  eq(UIParent:IsShown(), false)
  wow.fire("SCREENSHOT_FAILED")
  eq(UIParent:IsShown(), true)
  eq(lastChat(wow), P .. "The screenshot did not work: achievement Explore Elwynn Forest.")
end)

test("a Screenshot call that fails brings the interface back at once", function(wow)
  noui(wow, { fail = true })
  wow.fire("PLAYER_LEVEL_UP", 60)
  runTimers()
  eq(game.hides, 1)
  eq(UIParent:IsShown(), true)
  eq(lastChat(wow), P .. "The screenshot did not work: level 60.")
  Screenshot = nil
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 61)
  runTimers()
  eq(game.hides, 1, "no Screenshot function: the interface is not touched")
  eq(UIParent:IsShown(), true)
end)

test("without an answer of the game the safety timer brings the interface back", function(wow)
  local ns = noui(wow)
  wow.fire("PLAYER_LEVEL_UP", 42)
  runTimers()
  eq(UIParent:IsShown(), false)
  eq(#game.timers, 1, "one safety timer")
  eq(game.timers[1].seconds, ns.UI_BACK)
  eq(ns.UI_BACK, 2)
  runTimers()
  eq(UIParent:IsShown(), true)
  eq(ns.uiHidden, false)
  later(wow, 1)
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(game.shows, 1, "a late answer shows nothing twice")
  eq(lastChat(wow), P .. "Screenshot saved: level 42.")
end)

test("an interface the player hides again after ours came back stays hidden", function(wow)
  noui(wow)
  wow.fire("PLAYER_LEVEL_UP", 42)
  runTimers()
  wow.fire("SCREENSHOT_SUCCEEDED")
  UIParent.shown = false -- the player hides the interface by key
  runTimers()
  wow.fire("PLAYER_REGEN_DISABLED")
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(UIParent:IsShown(), false, "the player's choice")
end)

test("in combat the screenshot keeps the interface, nothing is blocked", function(wow)
  noui(wow)
  game.combat = true
  wow.fire("PLAYER_LEVEL_UP", 42)
  runTimers()
  eq(game.shots, 1)
  eq(game.uiAtShot[1], true, "with the interface, as before")
  eq(game.hides, 0)
  eq(game.blocked, 0, "no blocked action")
  eq(#game.timers, 0)
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(game.shows, 0)
  eq(game.blocked, 0)
  eq(lastChat(wow), P .. "Screenshot saved: level 42.")
  game.combat = false
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 43)
  runTimers()
  eq(game.uiAtShot[2], false, "out of combat again: without the interface")
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(UIParent:IsShown(), true)
end)

test("combat starting while the interface is hidden: it comes back before the lockdown", function(wow)
  noui(wow)
  wow.fire("PLAYER_LEVEL_UP", 42)
  runTimers()
  eq(UIParent:IsShown(), false)
  wow.fire("PLAYER_REGEN_DISABLED") -- the lockdown follows this event
  eq(UIParent:IsShown(), true)
  game.combat = true
  wow.fire("SCREENSHOT_SUCCEEDED")
  runTimers()
  eq(game.blocked, 0)
  eq(game.shows, 1)
end)

test("combat lockdown already on: no blocked call, the interface comes back when combat ends", function(wow)
  local ns = noui(wow)
  wow.fire("PLAYER_LEVEL_UP", 42)
  runTimers()
  game.combat = true
  wow.fire("PLAYER_REGEN_DISABLED")
  wow.fire("SCREENSHOT_SUCCEEDED")
  runTimers()
  eq(UIParent:IsShown(), false)
  eq(game.blocked, 0, "no Show during the lockdown")
  eq(ns.uiHidden, true, "still owed")
  eq(lastChat(wow), P .. "Screenshot saved: level 42.")
  game.combat = false
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(UIParent:IsShown(), true)
  eq(ns.uiHidden, false)
end)

test("an interface the player hid himself is left alone", function(wow)
  local ns = noui(wow)
  UIParent.shown = false
  wow.fire("PLAYER_LEVEL_UP", 42)
  runTimers()
  eq(game.shots, 1)
  eq(game.hides, 0)
  eq(ns.uiHidden, false)
  eq(#game.timers, 0, "no safety timer")
  wow.fire("SCREENSHOT_SUCCEEDED")
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(UIParent:IsShown(), false, "not shown by the addon")
  eq(game.shows, 0)
end)

test("/smo test honours /smo noui", function(wow)
  noui(wow)
  wow.slash("/smo test")
  eq(lastChat(wow), P .. "A test screenshot without the interface follows in a second.")
  runTimers()
  eq(game.uiAtShot[1], false)
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(UIParent:IsShown(), true)
  eq(lastChat(wow), P .. "Screenshot saved: test.")
  wow.slash("/smo noui off")
  eq(lastChat(wow), P .. "Without the interface (/smo noui): off")
  eq(ScreenshotMomentsDB.settings.noui, false)
  later(wow, 10)
  wow.slash("/smo test")
  eq(lastChat(wow), P .. "A test screenshot follows in a second.")
  settle(wow)
  eq(game.uiAtShot[2], true)
end)

test("without C_Timer or InCombatLockdown the interface is never hidden", function(wow)
  noui(wow)
  C_Timer = nil
  wow.fire("PLAYER_LEVEL_UP", 15)
  eq(game.shots, 1)
  eq(game.uiAtShot[1], true, "no safety timer, no hiding")
  client({ timers = {} })
  InCombatLockdown = nil
  later(wow, 10)
  wow.fire("PLAYER_LEVEL_UP", 16)
  runTimers()
  eq(game.shots, 1)
  eq(game.uiAtShot[1], true, "combat state unknown, no hiding")
  eq(game.hides, 0)
end)

test("/smo noui alone shows the switch, unknown words show the help", function(wow)
  boot(wow)
  wow.slash("/smo noui")
  eq(#wow.chat, 1)
  eq(lastChat(wow), P .. "Without the interface (/smo noui): off")
  wow.slash("/smo NOUI On")
  eq(ScreenshotMomentsDB.settings.noui, true)
  local from = #wow.chat
  wow.slash("/smo noui maybe")
  eq(ScreenshotMomentsDB.settings.noui, true, "nothing changed")
  eq(#wow.chat, from + 8, "the state and the help")
  eq(wow.chat[from + 5], P .. "Without the interface (/smo noui): on")
  wow.slash("/smo off")
  eq(ScreenshotMomentsDB.settings.noui, true, "the global switch leaves it alone")
end)

test("saved data of 1.2 keeps working and gets the interface switch, off", function(wow)
  local ns = boot(wow, nil, { version = 2, settings = { on = true, moments = { level = true, achievement = false, loot = true } }, extra = "kept" })
  eq(ScreenshotMomentsDB.version, 3)
  eq(ScreenshotMomentsDB.settings.noui, false)
  eq(ScreenshotMomentsDB.settings.moments.achievement, false, "the moment choices of 1.2 stay")
  eq(ScreenshotMomentsDB.extra, "kept")
  eq(ns.db, ScreenshotMomentsDB)
  local shots = allMoments(wow)
  eq(shots.level, 1)
  eq(shots.achievement, 0)
  eq(game.uiAtShot[1], true, "the picture as in 1.2")
end)

test("the interface switch survives a reload", function(wow)
  boot(wow, nil, { version = 3, settings = { on = true, noui = true } })
  eq(ScreenshotMomentsDB.settings.noui, true)
  wow.fire("PLAYER_LEVEL_UP", 42)
  runTimers()
  eq(game.uiAtShot[1], false)
  wow.fire("SCREENSHOT_SUCCEEDED")
  eq(UIParent:IsShown(), true)
end)

test("interface switch and command reading as pure logic", function(wow)
  local ns = boot(wow)
  eq(ns.Migrate({ noui = "yes" }).noui, false)
  eq(ns.Migrate({ noui = true }).noui, true)
  eq(ns.Migrate(nil).noui, false)
  local on = { noui = true }
  eq(ns.HideForShot(on, false, true), true)
  eq(ns.HideForShot(on, true, true), false, "combat")
  eq(ns.HideForShot(on, nil, true), false, "combat unknown")
  eq(ns.HideForShot(on, false, false), false, "already hidden")
  eq(ns.HideForShot(on, false, nil), false, "unknown")
  eq(ns.HideForShot({ noui = false }, false, true), false)
  eq(ns.HideForShot(nil, false, true), false)
  local a, k, v = ns.ParseCommand("noui on")
  eq(a, "noui"); eq(k, nil); eq(v, true)
  a, k, v = ns.ParseCommand("noui off")
  eq(a, "noui"); eq(v, false)
  a, k, v = ns.ParseCommand("noui")
  eq(a, "noui"); eq(v, nil)
  eq(ns.ParseCommand("noui sometimes"), "help")
end)

test("German client: the interface switch answers in German", function(wow)
  german(wow)
  wow.slash("/smo noui on")
  eq(wow.chat[1], P .. "Ohne Interface (/smo noui): an")
  eq(wow.chat[2], P .. "Das Interface wird für jeden Screenshot ausgeblendet und kommt gleich danach zurück. Im Kampf bleibt es im Bild.")
  wow.slash("/smo test")
  eq(lastChat(wow), P .. "Ein Test-Screenshot ohne Interface folgt in einer Sekunde.")
  wow.slash("/smo")
  eq(wow.chat[#wow.chat - 3], P .. "Ohne Interface (/smo noui): an")
  eq(lastChat(wow), P .. "/smo noui on macht die Screenshots ohne Interface, /smo noui off mit Interface. Im Kampf bleibt das Interface immer im Bild.")
  wow.slash("/smo noui off")
  eq(lastChat(wow), P .. "Ohne Interface (/smo noui): aus")
end)
