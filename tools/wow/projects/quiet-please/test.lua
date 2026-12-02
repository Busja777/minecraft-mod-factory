-- Tests for Quiet Please, run by tools/wow/client/run.lua.

-- The stand-in client has no sound system; these are the game functions the addon calls.
-- game.muted counts mutes per file, game.calls records every call in order.
local game

local function client(g)
  game = { muted = {}, calls = {}, playable = {}, cvars = {
    Sound_EnableErrorSpeech = "1", Sound_EnableEmoteSounds = "1", Sound_EnablePetSounds = "1",
  } }
  for k, v in pairs(g or {}) do game[k] = v end
  MuteSoundFile = function(id)
    table.insert(game.calls, "mute " .. id)
    game.muted[id] = (game.muted[id] or 0) + 1
  end
  UnmuteSoundFile = function(id)
    table.insert(game.calls, "unmute " .. id)
    game.muted[id] = nil
  end
  PlaySoundFile = function(id, channel)
    table.insert(game.calls, "play " .. id .. " " .. channel)
    return game.playable[id] == true
  end
  C_CVar = {
    GetCVar = function(name) return game.cvars[name] end,
    SetCVar = function(name, value)
      if game.locked or game.cvars[name] == nil then return false end
      game.cvars[name] = value
      return true
    end,
  }
end

local function boot(wow, saved, g)
  client(g)
  QuietPleaseDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "QuietPlease")
  wow.fire("PLAYER_LOGIN")
  return ns
end

local function last(wow) return wow.chat[#wow.chat] end
local function said(wow, pattern)
  for _, line in ipairs(wow.chat) do
    if line:find(pattern, 1, true) then return true end
  end
  return false
end

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow)
  wow.slash("/quiet add 1 2")
  wow.slash("/quiet list")
  local allowed = { QuietPleaseDB = true, SLASH_QUIETPLEASE1 = true, SLASH_QUIETPLEASE2 = true }
  local standIn = { MuteSoundFile = true, UnmuteSoundFile = true, PlaySoundFile = true, C_CVar = true }
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] and not standIn[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("first login creates an empty list, switched on, shared by the account", function(wow)
  local ns = boot(wow)
  eq(type(QuietPleaseDB), "table")
  eq(QuietPleaseDB.version, 1)
  eq(QuietPleaseDB.enabled, true)
  eq(ns.Count(QuietPleaseDB.ids), 0)
  eq(#game.calls, 0)
  eq(#wow.chat, 0, "a quiet addon says nothing at login")
end)

test("every login mutes the saved list again", function(wow)
  local ns = boot(wow, { ids = { [569772] = true, [1234] = "Murloc cry" }, enabled = true })
  eq(game.muted[569772], 1)
  eq(game.muted[1234], 1)
  eq(ns.applied[1234], true)
  eq(#wow.chat, 0)
end)

test("a list switched off stays unmuted after login", function(wow)
  local ns = boot(wow, { ids = { [5] = true }, enabled = false })
  eq(game.muted[5], nil)
  eq(#game.calls, 0)
  wow.slash("/quiet on")
  eq(game.muted[5], 1)
  eq(QuietPleaseDB.enabled, true)
end)

test("parsing file IDs: positive whole numbers only", function(wow)
  local ns = boot(wow)
  local ids, bad = ns.ParseIDs("123 456,789;  123")
  eq(#ids, 3, "duplicates once")
  eq(ids[3], 789)
  eq(#bad, 0)
  ids, bad = ns.ParseIDs("0 -5 1.5 abc 12e3 0x10 99999999999 2147483647 007")
  eq(#ids, 2)
  eq(ids[1], 2147483647)
  eq(ids[2], 7)
  eq(#bad, 7)
  eq(bad[1], "0")
  eq(bad[7], "99999999999")
  eq(ns.ParseID(nil), nil)
  eq(ns.ParseID("2147483648"), nil)
  eq(#ns.ParseIDs(""), 0)
end)

test("/quiet add mutes several files at once and saves them", function(wow)
  local ns = boot(wow)
  wow.slash("/quiet add 111 222, 333")
  eq(game.muted[111], 1)
  eq(game.muted[333], 1)
  eq(QuietPleaseDB.ids[222], true)
  eq(last(wow):match("Muted: 111, 222, 333%.") ~= nil, true)
  wow.slash("/quiet add 222 444")
  eq(game.muted[222], 1, "not muted twice")
  eq(said(wow, "Muted: 444."), true)
  eq(said(wow, "Already on your list: 222."), true)
end)

test("/quiet add rejects what is not a file ID and keeps the valid ones", function(wow)
  local ns = boot(wow)
  wow.slash("/quiet add 10 abc -3 20")
  eq(said(wow, "Not a sound file ID: abc, -3."), true)
  eq(QuietPleaseDB.ids[10], true)
  eq(QuietPleaseDB.ids[20], true)
  eq(ns.Count(QuietPleaseDB.ids), 2)
  wow.chat = {}
  wow.slash("/quiet add murloc")
  eq(#wow.chat, 1, "only the error, no help")
  eq(ns.Count(QuietPleaseDB.ids), 2)
  wow.chat = {}
  wow.slash("/quiet add")
  eq(wow.chat[1]:match("/quiet add 12345 67890") ~= nil, true, "no IDs shows the help")
end)

test("/quiet remove unmutes and forgets, reports what was not listed", function(wow)
  local ns = boot(wow, { ids = { [1] = true, [2] = "Bell", [3] = true } })
  wow.slash("/quiet remove 2 3 9")
  eq(game.muted[2], nil)
  eq(game.muted[3], nil)
  eq(game.muted[1], 1)
  eq(QuietPleaseDB.ids[2], nil)
  eq(said(wow, "Removed and unmuted: 2, 3."), true)
  eq(said(wow, "Not on your list: 9."), true)
end)

test("/quiet off unmutes everything, /quiet on mutes it again, both are saved", function(wow)
  local ns = boot(wow, { ids = { [1] = true, [2] = true } })
  wow.slash("/quiet off")
  eq(game.muted[1], nil)
  eq(game.muted[2], nil)
  eq(QuietPleaseDB.enabled, false)
  wow.slash("/quiet off")
  eq(last(wow):match("already switched off") ~= nil, true)
  wow.slash("/quiet add 3")
  eq(game.muted[3], nil, "added while off: saved, not muted")
  eq(said(wow, "They are muted when you type /quiet on."), true)
  wow.slash("/quiet remove 1")
  eq(game.calls[#game.calls], "unmute 2", "nothing to unmute for a file that is not muted")
  wow.slash("/quiet on")
  eq(game.muted[2], 1)
  eq(game.muted[3], 1)
  eq(game.muted[1], nil)
  eq(last(wow), "|cffffd100Quiet Please:|r Muted 2 sound files again.")
  wow.slash("/quiet on")
  eq(last(wow):match("already muted") ~= nil, true)
end)

test("/quiet list: labelled files on their own line, the rest grouped", function(wow)
  local ns = boot(wow, { ids = { [30] = true, [10] = true, [20] = "Bell" } })
  wow.slash("/quiet list")
  eq(wow.chat[1]:match("3 sound files on your list, muted%.") ~= nil, true)
  -- 1.1: the option names as the game's sound settings write them (ENABLE_ERROR_SPEECH and kin)
  eq(wow.chat[2]:match("Error Speech: on, Emote Sounds: on, Enable Pet Sounds: on") ~= nil, true)
  eq(wow.chat[3]:match("10$") ~= nil, true)
  eq(wow.chat[4]:match("20 %- Bell$") ~= nil, true)
  eq(wow.chat[5]:match("30$") ~= nil, true)
  local many = {}
  for i = 1, 20 do many[i] = true end
  local lines = ns.ListLines(many, 8)
  eq(#lines, 3)
  eq(lines[1], "1, 2, 3, 4, 5, 6, 7, 8")
  eq(lines[3], "17, 18, 19, 20")
end)

test("/quiet list on an empty list explains how to start", function(wow)
  boot(wow)
  wow.slash("/quiet list")
  eq(#wow.chat, 1)
  eq(wow.chat[1]:match("Your list is empty") ~= nil, true)
end)

test("/quiet label names a file, no text removes the label", function(wow)
  local ns = boot(wow, { ids = { [42] = true } })
  wow.slash("/quiet label 42   Loud   |cffff0000guild|r bell  ")
  eq(QuietPleaseDB.ids[42], "Loud guild bell")
  wow.slash("/quiet label 42")
  eq(QuietPleaseDB.ids[42], true)
  eq(last(wow):match("Label of 42 removed%.") ~= nil, true)
  wow.slash("/quiet label 43 nope")
  eq(last(wow):match("Not on your list: 43%.") ~= nil, true)
  eq(QuietPleaseDB.ids[43], nil)
  eq(#ns.CleanLabel(string.rep("x", 100)), ns.MAX_LABEL)
end)

test("/quiet play plays an unlisted file once and says when it cannot", function(wow)
  local ns = boot(wow, { ids = { [7] = true } }, { playable = { [8] = true } })
  wow.slash("/quiet play 8")
  eq(game.calls[#game.calls], "play 8 Master")
  eq(last(wow):match("Playing 8%.") ~= nil, true)
  wow.slash("/quiet play 9")
  eq(last(wow):match("could not play 9") ~= nil, true)
  local before = #game.calls
  wow.slash("/quiet play 7")
  eq(#game.calls, before, "a muted file is not played")
  eq(last(wow):match("7 is muted") ~= nil, true)
end)

test("sound categories: toggle, on and off through the game's settings", function(wow)
  local ns = boot(wow)
  wow.slash("/quiet errors")
  eq(game.cvars.Sound_EnableErrorSpeech, "0")
  eq(last(wow), "|cffffd100Quiet Please:|r Error Speech: off")
  wow.slash("/quiet errors")
  eq(game.cvars.Sound_EnableErrorSpeech, "1")
  wow.slash("/quiet emotes off")
  wow.slash("/quiet emotes off")
  eq(game.cvars.Sound_EnableEmoteSounds, "0")
  wow.slash("/quiet pets on")
  eq(game.cvars.Sound_EnablePetSounds, "1")
  eq(QuietPleaseDB.cvars, nil, "the game keeps these settings itself")
end)

test("sound categories the client does not know or will not change", function(wow)
  local ns = boot(wow, nil, { cvars = { Sound_EnableErrorSpeech = "1" } })
  wow.slash("/quiet pets")
  eq(last(wow):match("Enable Pet Sounds cannot be switched on this client") ~= nil, true)
  wow.slash("/quiet list")
  eq(said(wow, "Pet Sounds"), true)
  wow.chat = {}
  wow.slash("/quiet")
  eq(wow.chat[3], "|cffffd100Quiet Please:|r Error Speech: on", "status lists only known categories")
  game.locked = true
  wow.slash("/quiet errors")
  eq(last(wow):match("could not be changed right now") ~= nil, true)
  eq(game.cvars.Sound_EnableErrorSpeech, "1")
end)

test("a damaged saved list is cleaned at login", function(wow)
  local ns = boot(wow, { ids = { [5] = true, ["17"] = "Old", [-1] = true, [1.5] = true, x = true, [6] = 3 }, enabled = true })
  eq(ns.Count(QuietPleaseDB.ids), 3)
  eq(QuietPleaseDB.ids[17], "Old")
  eq(QuietPleaseDB.ids[6], true)
  eq(game.muted[17], 1)
  QuietPleaseDB = nil
  local ns2 = boot(wow, "garbage")
  eq(type(QuietPleaseDB), "table")
end)

test("a client without MuteSoundFile keeps the list and says so", function(wow)
  client()
  MuteSoundFile = nil
  UnmuteSoundFile = nil
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  wow.slash("/quiet add 5")
  eq(QuietPleaseDB.ids[5], true)
  eq(said(wow, "cannot mute sound files"), true)
  wow.slash("/quiet off")
  wow.slash("/quiet on")
end)

test("commands before login do nothing, unknown words show the help", function(wow)
  client()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/quiet add 5")
  eq(#wow.chat, 0)
  eq(#game.calls, 0)
  wow.fire("PLAYER_LOGIN")
  wow.slash("/quietplease whatever")
  eq(wow.chat[1]:match("^|cffffd100Quiet Please:|r /quiet add 12345 67890") ~= nil, true)
  eq(wow.chat[2]:match("0 sound files on your list, muted%.") ~= nil, true)
  wow.slash("/quiet ADD 77")
  eq(game.muted[77], 1, "command words ignore case")
end)

test("a reload in the same session mutes the list again without errors", function(wow)
  local ns = boot(wow, { ids = { [9] = true } })
  local saved = QuietPleaseDB
  local ns2 = boot(wow, saved)
  eq(QuietPleaseDB.ids[9], true)
  eq(ns2.applied[9], true)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

local GP = "|cffffd100Quiet Please:|r "

-- The names of the sound options in the game's own GlobalStrings of 12.1.5.
local OPTION_NAMES = {
  deDE = { ENABLE_ERROR_SPEECH = "Audiofehlermeldungen", ENABLE_EMOTE_SOUNDS = "Emote-Sounds", ENABLE_PET_SOUNDS = "Begleiter-Sounds" },
  enUS = { ENABLE_ERROR_SPEECH = "Error Speech", ENABLE_EMOTE_SOUNDS = "Emote Sounds", ENABLE_PET_SOUNDS = "Enable Pet Sounds" },
}
local function client(wow, locale)
  wow.locale = locale
  for k, v in pairs(OPTION_NAMES[locale]) do _G[k] = v end
end

test("German client: the list, adding, removing and labels in German", function(wow)
  client(wow, "deDE")
  boot(wow, { ids = { [10] = true } }, { playable = { [8] = true } })
  wow.slash("/quiet add 20 30 x 10")
  eq(wow.chat[1], GP .. "Keine Sounddatei-ID: x. Datei-IDs sind ganze Zahlen über 0.")
  eq(wow.chat[2], GP .. "Stummgeschaltet: 20, 30.")
  eq(wow.chat[3], GP .. "Schon auf deiner Liste: 10.")
  wow.slash("/quiet remove 30 31")
  eq(wow.chat[4], GP .. "Entfernt und wieder hörbar: 30.")
  eq(wow.chat[5], GP .. "Nicht auf deiner Liste: 31.")
  wow.slash("/quiet label 20 Gildenglocke")
  eq(last(wow), GP .. "20 trägt jetzt die Bezeichnung: Gildenglocke")
  wow.slash("/quiet label 21 nein")
  eq(last(wow), GP .. "Nicht auf deiner Liste: 21.")
  wow.chat = {}
  wow.slash("/quiet list")
  eq(wow.chat[1], GP .. "2 Sounddateien auf deiner Liste, stummgeschaltet.")
  eq(wow.chat[2], GP .. "Audiofehlermeldungen: an, Emote-Sounds: an, Begleiter-Sounds: an", "the names of the game's sound settings")
  eq(wow.chat[3], GP .. "10")
  eq(wow.chat[4], GP .. "20 - Gildenglocke")
  wow.slash("/quiet label 20")
  eq(last(wow), GP .. "Bezeichnung von 20 entfernt.")
  wow.slash("/quiet play 8")
  eq(last(wow), GP .. "Spiele 8 ab.")
  wow.slash("/quiet play 9")
  eq(last(wow), GP .. "Das Spiel konnte 9 nicht abspielen. Vielleicht ist die Datei stummgeschaltet oder keine Sounddatei.")
  wow.slash("/quiet play 10")
  eq(last(wow), GP .. "10 ist stummgeschaltet. Mit /quiet remove hörst du sie wieder.")
  wow.slash("/quiet remove 10 20")
  wow.slash("/quiet list")
  eq(last(wow), GP .. "Deine Liste ist leer. Füge eine Sounddatei mit /quiet add und ihrer Datei-ID hinzu.")
end)

test("German client: switching the list and the sound options in German", function(wow)
  client(wow, "deDE")
  boot(wow, { ids = { [10] = true, [11] = true } })
  wow.slash("/quiet on")
  eq(last(wow), GP .. "Deine Liste ist schon stummgeschaltet.")
  wow.slash("/quiet off")
  eq(last(wow), GP .. "Alle Sounddateien auf deiner Liste sind wieder hörbar, bis du /quiet on eingibst.")
  wow.slash("/quiet off")
  eq(last(wow), GP .. "Deine Liste ist schon ausgeschaltet.")
  wow.slash("/quiet add 12")
  eq(last(wow), GP .. "Hinzugefügt: 12. Sie werden stummgeschaltet, sobald du /quiet on eingibst.")
  wow.slash("/quiet list")
  eq(wow.chat[#wow.chat - 2], GP .. "3 Sounddateien auf deiner Liste, ausgeschaltet (/quiet on schaltet sie wieder stumm).")
  wow.slash("/quiet on")
  eq(last(wow), GP .. "3 Sounddateien wieder stummgeschaltet.")
  wow.slash("/quiet errors")
  eq(last(wow), GP .. "Audiofehlermeldungen: aus")
  eq(game.cvars.Sound_EnableErrorSpeech, "0")
  wow.slash("/quiet emotes off")
  eq(last(wow), GP .. "Emote-Sounds: aus")
  wow.slash("/quiet pets an")
  eq(last(wow), GP .. "Begleiter-Sounds: aus", "a German word is no on: it toggles, like any other word")
  wow.slash("/quiet pets on")
  eq(last(wow), GP .. "Begleiter-Sounds: an")
  game.locked = true
  wow.slash("/quiet pets off")
  eq(last(wow), GP .. "„Begleiter-Sounds“ ließ sich gerade nicht ändern.")
  game.cvars.Sound_EnableEmoteSounds = nil
  wow.slash("/quiet emotes")
  eq(last(wow), GP .. "„Emote-Sounds“ lässt sich auf diesem Client nicht umschalten.")
  wow.slash("/quiet stumm 5")
  eq(QuietPleaseDB.ids[5], nil, "a German command word adds nothing")
  eq(last(wow), GP .. "Audiofehlermeldungen: aus, Begleiter-Sounds: an")
  eq(wow.chat[#wow.chat - 2], GP .. "/quiet add 12345 67890 schaltet Sounddateien über ihre Datei-ID stumm, /quiet remove 12345 macht sie wieder hörbar, /quiet list zeigt deine Liste, /quiet label 12345 Text benennt eine Datei, /quiet play 12345 spielt eine Datei einmal ab, /quiet off macht alle wieder hörbar, /quiet on schaltet sie wieder stumm, /quiet errors, /quiet emotes und /quiet pets schalten diese Sounds ein oder aus."
    -- 1.2: the help names the lists in the same line
    .. " Eigene Listen: /quiet list new Name legt eine an, /quiet add Name 12345 setzt Dateien darauf, /quiet list Name zeigt sie, /quiet off Name und /quiet on Name schalten sie aus und ein, /quiet list delete Name löscht sie.")
  MuteSoundFile = nil
  wow.slash("/quiet add 13")
  eq(last(wow), GP .. "Dieser Client kann keine Sounddateien stummschalten, die Liste wird nur gespeichert.")
end)

test("the option names come from the game, English when the client lacks them", function(wow)
  client(wow, "deDE")
  local ns = boot(wow)
  eq(ns.ToggleName(ns.FindToggle("errors")), "Audiofehlermeldungen")
  eq(ns.ToggleName(ns.FindToggle("emotes")), "Emote-Sounds")
  eq(ns.ToggleName(ns.FindToggle("pets")), "Begleiter-Sounds")
  ENABLE_PET_SOUNDS = nil
  ENABLE_ERROR_SPEECH = ""
  ENABLE_EMOTE_SOUNDS = { secret = true }
  eq(ns.ToggleName(ns.FindToggle("pets")), "Enable Pet Sounds")
  eq(ns.ToggleName(ns.FindToggle("errors")), "Error Speech")
  eq(ns.ToggleName(ns.FindToggle("emotes")), "Emote Sounds")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
    eq(select(2, key:gsub("/quiet", "")), select(2, text:gsub("/quiet", "")), "the commands stay: " .. key)
    eq(text:find("|", 1, true), nil, "no | in a German text: " .. key)
  end
  eq(n, 48, "every text on screen has its German one") -- 1.2: 22 texts for the named lists
end)

test("an English client keeps the English texts, with the game's option names", function(wow)
  client(wow, "enUS")
  local ns = boot(wow, { ids = { [10] = true } })
  eq(next(ns.L), nil)
  wow.slash("/quiet list")
  eq(wow.chat[1], GP .. "1 sound files on your list, muted.")
  eq(wow.chat[2], GP .. "Error Speech: on, Emote Sounds: on, Enable Pet Sounds: on")
  wow.slash("/quiet pets off")
  eq(last(wow), GP .. "Enable Pet Sounds: off")
  wow.slash("/quiet add 11")
  eq(last(wow), GP .. "Muted: 11.")
end)

-- 1.2: named lists -------------------------------------------------------------------------------------

test("saved data of 1.0 and 1.1 is kept: the old list becomes the main list, no named lists", function(wow)
  local saved = { version = 1, ids = { [10] = "Bell", [11] = true }, enabled = true }
  local ns = boot(wow, saved)
  eq(QuietPleaseDB, saved, "the same table, nothing replaced")
  eq(QuietPleaseDB.version, 1, "the new field needs no conversion")
  eq(QuietPleaseDB.ids[10], "Bell")
  eq(QuietPleaseDB.ids[11], true)
  eq(QuietPleaseDB.enabled, true)
  eq(type(QuietPleaseDB.lists), "table")
  eq(next(QuietPleaseDB.lists), nil)
  eq(game.muted[10], 1)
  eq(game.muted[11], 1)
  eq(#wow.chat, 0)
  local off = boot(wow, { ids = { [12] = true }, enabled = false })
  eq(game.muted[12], nil, "switched off in 1.1, still off")
  eq(next(QuietPleaseDB.lists), nil)
end)

test("list names: one word, a letter first, lower case, not a command word", function(wow)
  local ns = boot(wow)
  eq(ns.ListName("Raid"), "raid")
  eq(ns.ListName("pvp-2_x"), "pvp-2_x")
  eq(ns.ListName("2raid"), nil)
  eq(ns.ListName("-raid"), nil)
  eq(ns.ListName("raid!"), nil)
  eq(ns.ListName("Gilde-Ä"), nil, "letters a-z only")
  eq(ns.ListName("new"), nil)
  eq(ns.ListName("DELETE"), nil)
  eq(ns.ListName(""), nil)
  eq(ns.ListName(nil), nil)
  eq(ns.ListName(string.rep("a", 20)), string.rep("a", 20))
  eq(ns.ListName(string.rep("a", 21)), nil)
end)

test("/quiet list new starts a list, refuses doubles, bad names and more than 20", function(wow)
  local ns = boot(wow)
  wow.slash("/quiet list new Raid")
  eq(last(wow), GP .. "List raid started. Add sound files with /quiet add raid 12345.")
  eq(QuietPleaseDB.lists.raid.on, true)
  eq(next(QuietPleaseDB.lists.raid.ids), nil)
  wow.slash("/quiet list new RAID")
  eq(last(wow), GP .. "There is already a list named raid.")
  wow.slash("/quiet list new 5x")
  eq(last(wow):match("A list name is one word of up to 20") ~= nil, true)
  wow.slash("/quiet list new delete")
  eq(last(wow):match("new and delete cannot be names") ~= nil, true)
  eq(ns.Count(QuietPleaseDB.lists), 1)
  wow.chat = {}
  wow.slash("/quiet list new")
  eq(wow.chat[1]:match("/quiet add 12345 67890") ~= nil, true, "no name shows the help")
  for i = 2, 20 do wow.slash("/quiet list new l" .. i) end
  eq(ns.Count(QuietPleaseDB.lists), 20)
  wow.slash("/quiet list new one-more")
  eq(last(wow), GP .. "You have 20 lists, the most there can be. Delete one with /quiet list delete followed by its name.")
  eq(QuietPleaseDB.lists["one-more"], nil)
end)

test("/quiet add <list> mutes files on that list only, and says so", function(wow)
  local ns = boot(wow, { ids = { [1] = true } })
  wow.slash("/quiet list new raid")
  wow.slash("/quiet add Raid 100 200 x")
  eq(said(wow, "Not a sound file ID: x."), true)
  eq(last(wow), GP .. "Muted on list raid: 100, 200.")
  eq(QuietPleaseDB.lists.raid.ids[100], true)
  eq(QuietPleaseDB.ids[100], nil, "not on the main list")
  eq(game.muted[100], 1)
  eq(game.muted[200], 1)
  wow.slash("/quiet add raid 200 1")
  eq(said(wow, "Muted on list raid: 1."), true)
  eq(last(wow), GP .. "Already on list raid: 200.")
  eq(game.muted[1], 1, "a file on two lists is muted once")
  wow.chat = {}
  wow.slash("/quiet add pvp 300")
  eq(wow.chat[1], GP .. "There is no list named pvp. Start one with /quiet list new pvp.")
  eq(#wow.chat, 1)
  eq(game.muted[300], nil, "nothing added to a list that does not exist")
  eq(QuietPleaseDB.ids[300], nil)
  wow.chat = {}
  wow.slash("/quiet add raid")
  eq(wow.chat[1]:match("/quiet add 12345 67890") ~= nil, true, "a list without IDs shows the help")
  wow.chat = {}
  wow.slash("/quiet add murloc")
  eq(wow.chat[1], GP .. "Not a sound file ID: murloc. File IDs are whole numbers above 0.", "as in 1.1")
  eq(#wow.chat, 1)
end)

test("/quiet off <list> and /quiet on <list> switch one list, kept after logout", function(wow)
  local ns = boot(wow, { ids = { [1] = true }, lists = { raid = { ids = { [1] = true, [2] = "Gong", [3] = true } } } })
  eq(QuietPleaseDB.lists.raid.on, true, "a saved list without on is on")
  eq(game.muted[2], 1)
  wow.slash("/quiet off RAID")
  eq(wow.chat[1], GP .. "List raid is off.")
  eq(wow.chat[2], GP .. "Can be heard again: 2, 3.")
  eq(game.muted[1], 1, "still on the main list")
  eq(game.muted[2], nil)
  eq(QuietPleaseDB.lists.raid.on, false)
  eq(QuietPleaseDB.enabled, true, "the rest stays muted")
  wow.slash("/quiet off raid")
  eq(last(wow), GP .. "List raid is already off.")
  local saved = QuietPleaseDB
  boot(wow, saved)
  eq(game.muted[2], nil, "an off list stays unmuted after login")
  eq(game.muted[1], 1)
  wow.slash("/quiet add raid 4")
  eq(last(wow), GP .. "Added to list raid: 4. The list is off, /quiet on raid mutes it.")
  eq(game.muted[4], nil)
  wow.slash("/quiet on raid")
  eq(last(wow), GP .. "List raid is on: 4 sound files muted.")
  eq(game.muted[2], 1)
  eq(game.muted[4], 1)
  wow.slash("/quiet on raid")
  eq(last(wow), GP .. "List raid is already on.")
  wow.slash("/quiet on nothing")
  eq(last(wow), GP .. "There is no list named nothing. Start one with /quiet list new nothing.")
  wow.slash("/quiet off 5")
  eq(last(wow), GP .. "There is no list named 5. Start one with /quiet list new 5.")
  eq(QuietPleaseDB.enabled, true, "/quiet off with a word is never the main switch")
end)

test("/quiet off still switches everything, named lists included", function(wow)
  local ns = boot(wow, { ids = { [1] = true }, lists = { raid = { ids = { [2] = true }, on = true }, pvp = { ids = { [3] = true }, on = false } } })
  eq(game.muted[3], nil)
  wow.slash("/quiet off")
  eq(game.muted[1], nil)
  eq(game.muted[2], nil)
  eq(QuietPleaseDB.lists.raid.on, true, "each list keeps its own switch")
  wow.slash("/quiet add raid 5")
  eq(last(wow), GP .. "Added to list raid: 5. They are muted when you type /quiet on.")
  wow.slash("/quiet on pvp")
  eq(last(wow), GP .. "List pvp is on. It is muted when you type /quiet on.")
  eq(game.muted[3], nil, "nothing is muted while everything is off")
  wow.slash("/quiet on")
  eq(last(wow), GP .. "Muted 4 sound files again.")
  eq(game.muted[1], 1)
  eq(game.muted[2], 1)
  eq(game.muted[3], 1)
  eq(game.muted[5], 1)
end)

test("removing a file another list still holds keeps it muted", function(wow)
  local ns = boot(wow, { ids = { [1] = true, [2] = true }, lists = { raid = { ids = { [1] = true, [7] = true }, on = true } } })
  wow.slash("/quiet remove 1 2 9")
  eq(wow.chat[1], GP .. "Removed and unmuted: 2.")
  eq(wow.chat[2], GP .. "Removed, still muted by another list: 1.")
  eq(wow.chat[3], GP .. "Not on your list: 9.")
  eq(game.muted[1], 1)
  eq(game.muted[2], nil)
  wow.slash("/quiet remove raid 1 7 8")
  eq(said(wow, "Removed from list raid and unmuted: 1, 7."), true)
  eq(last(wow), GP .. "Not on list raid: 8.")
  eq(game.muted[1], nil)
  eq(next(QuietPleaseDB.lists.raid.ids), nil)
  wow.slash("/quiet remove nope 1")
  eq(last(wow), GP .. "There is no list named nope. Start one with /quiet list new nope.")
end)

test("/quiet list delete unmutes what no other list holds", function(wow)
  local ns = boot(wow, { ids = { [1] = true }, lists = { raid = { ids = { [1] = true, [2] = true, [3] = true }, on = true }, pvp = { ids = { [3] = true }, on = true } } })
  wow.slash("/quiet list delete Raid")
  eq(wow.chat[1], GP .. "List raid deleted.")
  eq(wow.chat[2], GP .. "Can be heard again: 2.")
  eq(QuietPleaseDB.lists.raid, nil)
  eq(game.muted[1], 1, "on the main list")
  eq(game.muted[3], 1, "on list pvp")
  eq(game.muted[2], nil)
  wow.slash("/quiet off pvp")
  wow.chat = {}
  wow.slash("/quiet list delete pvp")
  eq(#wow.chat, 1, "an off list has nothing to unmute")
  wow.slash("/quiet list delete pvp")
  eq(last(wow), GP .. "There is no list named pvp. Start one with /quiet list new pvp.")
  wow.chat = {}
  wow.slash("/quiet list delete")
  eq(wow.chat[1]:match("/quiet add 12345 67890") ~= nil, true)
  eq(ns.Count(QuietPleaseDB.lists), 0)
end)

test("/quiet list shows the named lists, /quiet list <name> one of them", function(wow)
  local ns = boot(wow, { lists = { raid = { ids = { [30] = true, [10] = "Gong" }, on = false }, pvp = { ids = {}, on = true } } })
  wow.slash("/quiet list")
  eq(wow.chat[1], GP .. "0 sound files on your list, muted.", "an empty main list but named lists: the overview")
  eq(wow.chat[2], GP .. "Error Speech: on, Emote Sounds: on, Enable Pet Sounds: on")
  eq(wow.chat[3], GP .. "List pvp: 0 sound files, on.")
  eq(wow.chat[4], GP .. "List raid: 2 sound files, off.")
  eq(#wow.chat, 4)
  wow.chat = {}
  wow.slash("/quiet list RAID")
  eq(wow.chat[1], GP .. "List raid: 2 sound files, off.")
  eq(wow.chat[2], GP .. "10 - Gong")
  eq(wow.chat[3], GP .. "30")
  wow.slash("/quiet list pvp")
  eq(last(wow), GP .. "List pvp is empty. Add a sound file with /quiet add pvp followed by its file ID.")
  wow.slash("/quiet list nope")
  eq(last(wow), GP .. "There is no list named nope. Start one with /quiet list new nope.")
  wow.chat = {}
  wow.slash("/quiet")
  eq(last(wow), GP .. "List raid: 2 sound files, off.", "the help ends with the lists")
end)

test("labels and play work on named lists", function(wow)
  local ns = boot(wow, { lists = { raid = { ids = { [42] = true }, on = true } } }, { playable = { [42] = true } })
  wow.slash("/quiet label raid 42 Boss gong")
  eq(QuietPleaseDB.lists.raid.ids[42], "Boss gong")
  eq(last(wow), GP .. "42 is now labelled: Boss gong")
  wow.slash("/quiet label raid 43 x")
  eq(last(wow), GP .. "Not on list raid: 43.")
  wow.slash("/quiet label 42 main")
  eq(last(wow), GP .. "Not on your list: 42.", "without a name: the main list")
  wow.slash("/quiet label raid 42")
  eq(QuietPleaseDB.lists.raid.ids[42], true)
  wow.slash("/quiet label pvp 42 x")
  eq(last(wow), GP .. "There is no list named pvp. Start one with /quiet list new pvp.")
  local calls = #game.calls
  wow.slash("/quiet play 42")
  eq(#game.calls, calls, "a file muted by a named list is not played")
  eq(last(wow), GP .. "42 is muted. Use /quiet remove to hear it again.")
  wow.slash("/quiet off raid")
  wow.slash("/quiet play 42")
  eq(game.calls[#game.calls], "play 42 Master")
end)

test("damaged named lists are cleaned at login", function(wow)
  local saved = { ids = {}, lists = {
    Raid = { ids = { [5] = "Gong", ["6"] = true, [-1] = true, x = true }, on = false },
    ["2bad"] = { ids = { [7] = true } },
    new = { ids = { [8] = true } },
    broken = "text",
    empty = {},
    [3] = { ids = { [9] = true } },
  } }
  local ns = boot(wow, saved)
  eq(ns.Count(QuietPleaseDB.lists), 2)
  eq(QuietPleaseDB.lists.raid.on, false)
  eq(QuietPleaseDB.lists.raid.ids[5], "Gong")
  eq(QuietPleaseDB.lists.raid.ids[6], true)
  eq(ns.Count(QuietPleaseDB.lists.raid.ids), 2)
  eq(QuietPleaseDB.lists.empty.on, true)
  eq(next(QuietPleaseDB.lists.empty.ids), nil)
  eq(next(game.muted), nil, "the only files are on an off list")
  local many = {}
  for i = 1, 25 do many[string.format("l%02d", i)] = { ids = { [i] = true } } end
  boot(wow, { lists = many })
  eq(ns.Count(QuietPleaseDB.lists), 20, "at most 20 lists")
  eq(QuietPleaseDB.lists.l20 ~= nil, true)
  eq(QuietPleaseDB.lists.l21, nil)
  boot(wow, { lists = "garbage" })
  eq(next(QuietPleaseDB.lists), nil)
end)

test("what should be muted: main list and the lists that are on, nothing while switched off", function(wow)
  local ns = boot(wow)
  local db = { enabled = true, ids = { [1] = true }, lists = { a = { ids = { [2] = true, [1] = true }, on = true }, b = { ids = { [3] = true }, on = false } } }
  local w = ns.Wanted(db)
  eq(w[1], true)
  eq(w[2], true)
  eq(w[3], nil)
  eq(ns.Count(w), 2)
  db.enabled = false
  eq(next(ns.Wanted(db)), nil)
  eq(ns.Count(ns.Wanted({ enabled = true, ids = { [4] = true } })), 1, "data without lists")
end)

test("a reload mutes the named lists again, nothing twice", function(wow)
  local ns = boot(wow, { lists = { raid = { ids = { [9] = true }, on = true } } })
  local saved = QuietPleaseDB
  local ns2 = boot(wow, saved)
  eq(ns2.applied[9], true)
  eq(game.muted[9], 1)
end)

test("German client: the named lists in German, the names as typed", function(wow)
  client(wow, "deDE")
  boot(wow, { ids = { [1] = true } })
  wow.slash("/quiet list new Raid")
  eq(last(wow), GP .. "Liste raid angelegt. Füge Sounddateien mit /quiet add raid 12345 hinzu.")
  wow.slash("/quiet list new raid")
  eq(last(wow), GP .. "Es gibt schon eine Liste namens raid.")
  wow.slash("/quiet list new 1x")
  eq(last(wow), GP .. "Ein Listenname ist ein Wort aus bis zu 20 Buchstaben (a-z), Ziffern, - oder _ und beginnt mit einem Buchstaben; new und delete sind keine Namen.")
  wow.slash("/quiet list raid")
  eq(last(wow), GP .. "Liste raid ist leer. Füge eine Sounddatei mit /quiet add raid und ihrer Datei-ID hinzu.")
  wow.slash("/quiet add raid 1 2")
  eq(last(wow), GP .. "Auf Liste raid stummgeschaltet: 1, 2.")
  wow.slash("/quiet add raid 2")
  eq(last(wow), GP .. "Schon auf Liste raid: 2.")
  wow.slash("/quiet remove 1")
  eq(last(wow), GP .. "Entfernt, bleibt aber durch eine andere Liste stummgeschaltet: 1.")
  wow.slash("/quiet remove raid 1 3")
  eq(wow.chat[#wow.chat - 1], GP .. "Von Liste raid entfernt und wieder hörbar: 1.")
  eq(last(wow), GP .. "Nicht auf Liste raid: 3.")
  wow.slash("/quiet off raid")
  eq(wow.chat[#wow.chat - 1], GP .. "Liste raid ist aus.")
  eq(last(wow), GP .. "Wieder hörbar: 2.")
  wow.slash("/quiet off raid")
  eq(last(wow), GP .. "Liste raid ist schon aus.")
  wow.slash("/quiet add raid 4")
  eq(last(wow), GP .. "Zu Liste raid hinzugefügt: 4. Die Liste ist aus, /quiet on raid schaltet sie stumm.")
  wow.slash("/quiet list")
  eq(last(wow), GP .. "Liste raid: 2 Sounddateien, aus.")
  wow.slash("/quiet off")
  wow.slash("/quiet on raid")
  eq(last(wow), GP .. "Liste raid ist an. Sie wird stummgeschaltet, sobald du /quiet on eingibst.")
  wow.slash("/quiet on raid")
  eq(last(wow), GP .. "Liste raid ist schon an.")
  wow.slash("/quiet add raid 5")
  eq(last(wow), GP .. "Zu Liste raid hinzugefügt: 5. Sie werden stummgeschaltet, sobald du /quiet on eingibst.")
  wow.slash("/quiet on")
  wow.slash("/quiet off raid")
  wow.slash("/quiet on raid")
  eq(last(wow), GP .. "Liste raid ist an: 3 Sounddateien stummgeschaltet.")
  wow.slash("/quiet add pvp 1")
  eq(last(wow), GP .. "Es gibt keine Liste namens pvp. Mit /quiet list new pvp legst du sie an.")
  wow.slash("/quiet list delete raid")
  eq(wow.chat[#wow.chat - 1], GP .. "Liste raid gelöscht.")
  eq(last(wow), GP .. "Wieder hörbar: 2, 4, 5.")
  for i = 1, 20 do wow.slash("/quiet list new l" .. i) end
  wow.slash("/quiet list new zu-viel")
  eq(last(wow), GP .. "Du hast 20 Listen, mehr geht nicht. Lösche eine mit /quiet list delete und ihrem Namen.")
end)
