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
  wow.slash("/quiet export") -- 1.3: the share window has no global name
  wow.slash("/quiet import")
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
    .. " Eigene Listen: /quiet list new Name legt eine an, /quiet add Name 12345 setzt Dateien darauf, /quiet list Name zeigt sie, /quiet off Name und /quiet on Name schalten sie aus und ein, /quiet list delete Name löscht sie."
    -- 1.3: and sharing lists
    .. " Listen teilen: /quiet export zeigt deine Hauptliste als einen Text zum Kopieren, /quiet export Name eine deiner Listen, /quiet import öffnet ein Feld, um so einen Text einzufügen, /quiet import Name setzt seine Dateien auf die Liste dieses Namens.")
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
  eq(n, 67, "every text on screen has its German one") -- 1.2: 22 texts for the named lists, 1.3: 19 for sharing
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

-- 1.3: sharing lists -----------------------------------------------------------------------------------

local RAID_TEXT = "QuietPlease:1;L,raid;F,100,Boss gong;F,200,;F,569772,Murloc\\c loud;E,3"

-- Saved data as 1.2 writes it: a main list and two named lists, one of them off.
local function saved12()
  return { version = 1, enabled = true, ids = { [10] = "Bell", [11] = true },
    lists = { raid = { ids = { [100] = "Boss gong", [200] = true, [569772] = "Murloc, loud" }, on = true },
      city = { ids = { [7] = true }, on = false } } }
end

-- Pastes text into the import box and presses "Import list"; returns the chat lines it printed.
local function importText(wow, ns, text, name)
  wow.slash("/quiet import" .. (name and (" " .. name) or ""))
  local f = ns.ShareWindow()
  f.box:SetText(text)
  local from = #wow.chat
  f.import:Click()
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  return out
end

test("share fields: \\, ; , and | are escaped and come back exactly", function(wow)
  local ns = boot(wow)
  eq(ns.EscapeField([[a\b;c,d|e]]), [[a\bb\sc\cd\pe]])
  eq(ns.UnescapeField([[a\bb\sc\cd\pe]]), [[a\b;c,d|e]])
  for _, s in ipairs({ "", "plain", [[\\]], ";;,,", "\\b", "Glocke, laut; sehr", "|cffff0000|r" }) do
    eq(ns.UnescapeField(ns.EscapeField(s)), s, s)
    eq(ns.EscapeField(s):find("[;,|]"), nil, "no separator survives: " .. s)
  end
  eq(ns.UnescapeField([[a\x]]), nil, "unknown escape")
  eq(ns.UnescapeField([[a\]]), nil, "a \\ at the end")
  eq(ns.UnescapeField([[\S]]), nil, "escapes are lower case")
end)

test("the shared text: name, files in order, labels escaped; empty and too long lists refused", function(wow)
  local ns = boot(wow)
  local db = saved12()
  eq(ns.EncodeShare(db.lists.raid.ids, "raid"), RAID_TEXT)
  eq(select(2, ns.EncodeShare(db.lists.raid.ids, "raid")), 3)
  eq(ns.EncodeShare(db.ids), "QuietPlease:1;L,;F,10,Bell;F,11,;E,2", "the main list has no name")
  eq(ns.EncodeShare({ [5] = "a\\b;c|d" }, "x"), "QuietPlease:1;L,x;F,5,a\\bb\\scd;E,1", "a | never reaches a label")
  local text, why, n = ns.EncodeShare({})
  eq(text, nil); eq(why, "empty"); eq(n, 0)
  eq(select(2, ns.EncodeShare({ [1.5] = true, x = true })), "empty", "damaged entries are left out")
  local many = {}
  for i = 1, 500 do many[i] = string.rep("x", 60) end
  text = ns.EncodeShare(many, "big")
  eq(select(2, ns.EncodeShare(many, "big")), 500, "500 files fit")
  eq(#text <= ns.MAX_SHARE_TEXT, true, "the longest list stays below the text limit")
  eq(ns.DecodeShare(text).count, 500)
  many[501] = true
  text, why, n = ns.EncodeShare(many, "big")
  eq(text, nil); eq(why, "toomany"); eq(n, 501)
end)

test("share round trip: names, files and labels come back, and export again gives the same text", function(wow)
  local ns = boot(wow)
  local ids = { [1] = "Semi; colon", [2] = "Back\\slash, comma", [3] = true, [2147483647] = "Largest ID", [42] = string.rep("y", 60) }
  local text = ns.EncodeShare(ids, "pvp-2_x")
  local decoded = ns.DecodeShare(text)
  eq(decoded.name, "pvp-2_x")
  eq(decoded.count, 5)
  for id, label in pairs(ids) do eq(decoded.ids[id], label, tostring(id)) end
  local lists = {}
  local report = ns.MergeShare(lists, decoded)
  eq(report.name, "pvp-2_x"); eq(report.created, true); eq(report.added, 5); eq(report.same, 0)
  eq(lists["pvp-2_x"].on, true, "a new list is on")
  eq(ns.EncodeShare(lists["pvp-2_x"].ids, "pvp-2_x"), text, "exporting the copy gives the same text")
  local main = ns.DecodeShare(ns.EncodeShare({ [9] = true }))
  eq(main.name, nil, "a shared main list has no name")
  eq(ns.MergeShare(lists, main).name, "shared", "it goes to list shared")
  eq(ns.MergeShare(lists, main, "Mine").name, "mine", "or to the name given")
end)

test("import refuses empty, foreign, newer, cut-off and changed texts as a whole", function(wow)
  local ns = boot(wow)
  local function why(text) return select(2, ns.DecodeShare(text)) end
  eq(why(nil), "empty"); eq(why(""), "empty"); eq(why("  \n "), "empty"); eq(why({ secret = true }), "empty")
  eq(why("hello"), "foreign")
  eq(why("ZoneNotes:1;Z,m37,Elwynn Forest;N,-,1,Herbs;E,1"), "foreign", "another addon's export")
  eq(why("quietplease:1;L,;F,1,;E,1"), "foreign", "the prefix is exact")
  eq(why("QuietPlease:2;whatever comes in 2"), "newer")
  eq(why("QuietPlease:10;"), "newer")
  local broken = {
    "QuietPlease:", "QuietPlease:1", "QuietPlease:1;", "QuietPlease:x;L,;F,1,;E,1", "QuietPlease:0;L,;F,1,;E,1",
    RAID_TEXT:sub(1, -5), RAID_TEXT:sub(1, 30), RAID_TEXT:gsub("E,3", "E,2"), RAID_TEXT:gsub("E,3", "E,4"),
    RAID_TEXT .. ";", RAID_TEXT .. ";E,3", RAID_TEXT .. ";F,300,", RAID_TEXT:gsub(";E,3", ""),
    RAID_TEXT:gsub("F,200", "F,100"), RAID_TEXT:gsub("L,raid;", ""), RAID_TEXT:gsub("L,raid", "L,raid;L,pvp"),
    "QuietPlease:1;L,;E,0", "QuietPlease:1;F,1,;L,;E,1", "QuietPlease:1;L;F,1,;E,1", "QuietPlease:1;L,,x;F,1,;E,1",
    "QuietPlease:1;L,Raid;F,1,;E,1", "QuietPlease:1;L,2raid;F,1,;E,1", "QuietPlease:1;L,new;F,1,;E,1",
    "QuietPlease:1;L," .. string.rep("a", 21) .. ";F,1,;E,1", "QuietPlease:1;L,a b;F,1,;E,1",
    "QuietPlease:1;L,;F,0,;E,1", "QuietPlease:1;L,;F,-5,;E,1", "QuietPlease:1;L,;F,007,;E,1", "QuietPlease:1;L,;F,1.5,;E,1",
    "QuietPlease:1;L,;F,abc,;E,1", "QuietPlease:1;L,;F,2147483648,;E,1", "QuietPlease:1;L,;F,12345678901,;E,1",
    "QuietPlease:1;L,;F,,;E,1", "QuietPlease:1;L,;F,1;E,1", "QuietPlease:1;L,;F,1,a,b;E,1", "QuietPlease:1;L,;X,1;E,0",
    "QuietPlease:1;L,;F,1,a\\x;E,1", [[QuietPlease:1;L,;F,1,a\;E,1]], "QuietPlease:1;L,;F,1,|cffff0000red|r;E,1",
    "QuietPlease:1;L,;F,1,\\pcffff0000red;E,1", "QuietPlease:1;L,;F,1,   ;E,1", "QuietPlease:1;L,;F,1, padded;E,1",
    "QuietPlease:1;L,;F,1,two  spaces;E,1", "QuietPlease:1;L,;F,1,tab\there;E,1",
    "QuietPlease:1;L,;F,1," .. string.rep("z", 61) .. ";E,1",
    "QuietPlease:1;L,;F,1,;E,x", "QuietPlease:1;L,;F,1,;E,", "QuietPlease:1;L,;F,1,;E,1,1",
  }
  local many = { "QuietPlease:1;L,big" }
  for i = 1, 501 do many[#many + 1] = "F," .. i .. "," end
  many[#many + 1] = "E,501"
  broken[#broken + 1] = table.concat(many, ";")
  broken[#broken + 1] = "QuietPlease:1;L,;F,1," .. string.rep("\\c", 40000) .. ";E,1"
  for _, text in ipairs(broken) do eq(why(text), "broken", text) end
  local lists = saved12().lists
  eq(ns.ImportShare(lists, RAID_TEXT:sub(1, -5) .. "F,300,Hacked;E,5"), nil, "nothing half-read")
  eq(ns.Count(lists.raid.ids), 3)
  eq(ns.Count(lists), 2, "no list was added")
end)

test("import reads line breaks from wrapping, labels exactly as shared", function(wow)
  local ns = boot(wow)
  local decoded = ns.DecodeShare("\n  " .. RAID_TEXT:sub(1, 25) .. "\r\n" .. RAID_TEXT:sub(26) .. "  \n")
  eq(decoded.count, 3)
  eq(decoded.name, "raid")
  eq(decoded.ids[569772], "Murloc, loud")
  eq(decoded.ids[200], true, "an empty label is no label")
  eq(ns.DecodeShare("QuietPlease:1;L,;F," .. ns.MAX_ID .. "," .. string.rep("z", 60) .. ";E,1").ids[ns.MAX_ID], string.rep("z", 60))
end)

test("import merges: the player's files, labels and switches stay, only missing files are added", function(wow)
  local ns = boot(wow)
  local lists = saved12().lists
  local report = ns.ImportShare(lists, "QuietPlease:1;L,raid;F,100,Other name;F,300,New one;F,200,Now labelled;E,3")
  eq(report.name, "raid"); eq(report.created, false); eq(report.added, 1); eq(report.same, 2)
  eq(lists.raid.ids[100], "Boss gong", "a label is never changed")
  eq(lists.raid.ids[200], true, "nor given to a file the player has")
  eq(lists.raid.ids[300], "New one")
  report = ns.ImportShare(lists, "QuietPlease:1;L,raid;F,400,;E,1", "city")
  eq(report.name, "city"); eq(report.added, 1)
  eq(lists.city.on, false, "an off list stays off")
  eq(lists.raid.ids[400], nil, "the name given wins over the name in the text")
  for i = 1, 18 do lists["l" .. i] = { ids = {}, on = true } end
  local before = ns.Count(lists)
  eq(before, 20)
  eq(select(2, ns.ImportShare(lists, "QuietPlease:1;L,pvp;F,1,;E,1")), "full")
  eq(ns.Count(lists), 20, "never more than 20 lists")
  eq(lists.pvp, nil)
  eq(ns.ImportShare(lists, "QuietPlease:1;L,pvp;F,1,;E,1", "l3").added, 1, "an existing list still takes files")
  eq(select(2, ns.MergeShare({}, { ids = {} }, "new")), "name")
end)

test("/quiet export shows the main list as one selected text, read only", function(wow)
  local ns = boot(wow, saved12())
  wow.slash("/quiet export")
  local f = ns.ShareWindow()
  eq(f:IsShown(), true)
  eq(f.title:GetText(), "Quiet Please: Export")
  eq(f.box:GetText(), "QuietPlease:1;L,;F,10,Bell;F,11,;E,2")
  eq(f.import:IsShown(), false)
  eq(f.hint:GetText(), "Press Ctrl+C (Cmd+C on a Mac) to copy, then paste it into /quiet import on any account.")
  eq(last(wow), GP .. "Your main list is ready to copy: 2 sound files.")
  eq(f.status:GetText(), "Your main list is ready to copy: 2 sound files.")
  f.box:SetText("typed over")
  f.box.scripts.OnTextChanged(f.box, true)
  eq(f.box:GetText(), "QuietPlease:1;L,;F,10,Bell;F,11,;E,2", "typing does not change the export")
  f.box:SetText("set by the game")
  f.box.scripts.OnTextChanged(f.box, false)
  eq(f.box:GetText(), "set by the game", "only typing is undone")
  f.box.scripts.OnEscapePressed(f.box)
  eq(f:IsShown(), false, "Escape closes it")
  wow.slash("/quiet export")
  f.scripts.OnMouseUp(f, "RightButton")
  eq(f:IsShown(), false, "a right-click closes it")
  eq(f.template, "BasicFrameTemplateWithInset", "with the game's close button")
  eq(rawget(f, "name"), nil, "the window has no global name")
  eq(#game.calls, 5, "exporting mutes or unmutes nothing (5 files muted at login)")
end)

test("/quiet export <list>: one named list, and the refusals", function(wow)
  local ns = boot(wow, saved12())
  wow.slash("/quiet export RAID")
  eq(ns.ShareWindow().box:GetText(), RAID_TEXT)
  eq(last(wow), GP .. "List raid is ready to copy: 3 sound files.")
  wow.slash("/quiet export city")
  eq(ns.ShareWindow().box:GetText(), "QuietPlease:1;L,city;F,7,;E,1", "an off list can be shared")
  wow.slash("/quiet export pvp")
  eq(last(wow), GP .. "There is no list named pvp. Start one with /quiet list new pvp.")
  wow.slash("/quiet list new pvp")
  wow.slash("/quiet export pvp")
  eq(last(wow), GP .. "List pvp is empty. Add a sound file with /quiet add pvp followed by its file ID.")
  for i = 1, 501 do QuietPleaseDB.lists.pvp.ids[i] = true end
  wow.slash("/quiet export pvp")
  eq(last(wow), GP .. "501 sound files are too many to share at once; a shared list holds at most 500.")
  eq(ns.ShareWindow().box:GetText(), "QuietPlease:1;L,city;F,7,;E,1", "the window is unchanged")
end)

test("/quiet export with an empty main list opens no window", function(wow)
  local ns = boot(wow)
  wow.slash("/quiet export")
  eq(last(wow), GP .. "Your list is empty. Add a sound file with /quiet add followed by its file ID.")
  eq(ns.ShareWindow(), nil)
end)

test("/quiet import: paste, press Import list, a new list is muted, a second press adds nothing", function(wow)
  local ns = boot(wow, { ids = { [10] = true } })
  wow.slash("/quiet import")
  local f = ns.ShareWindow()
  eq(f:IsShown(), true)
  eq(f.title:GetText(), "Quiet Please: Import")
  eq(f.box:GetText(), "")
  eq(f.import:IsShown(), true)
  eq(f.import:GetText(), "Import list")
  eq(f.hint:GetText(), "Paste a shared list here and press Import list. Your own files and labels are never changed or deleted.")
  f.box:SetText("my own words")
  f.box.scripts.OnTextChanged(f.box, true)
  eq(f.box:GetText(), "my own words", "the import box takes typing")
  local out = importText(wow, ns, RAID_TEXT)
  eq(#out, 2)
  eq(out[1], GP .. "List raid started with 3 sound files.")
  eq(out[2], GP .. "List raid is on: 3 sound files muted.")
  eq(f.status:GetText(), "List raid started with 3 sound files. List raid is on: 3 sound files muted.")
  eq(QuietPleaseDB.lists.raid.ids[569772], "Murloc, loud", "labels travel with the files")
  eq(QuietPleaseDB.ids[100], nil, "the main list is never touched")
  eq(game.muted[100], 1); eq(game.muted[569772], 1)
  f.import:Click()
  eq(wow.chat[#wow.chat - 1], GP .. "Added to list raid: 0 sound files.")
  eq(last(wow), GP .. "Already on list raid, skipped: 3.", "the text stays, a second press adds nothing")
  eq(game.muted[100], 1, "nothing muted twice")
  wow.slash("/quiet list raid")
  eq(wow.chat[#wow.chat - 3], GP .. "List raid: 3 sound files, on.")
  eq(wow.chat[#wow.chat - 2], GP .. "100 - Boss gong")
end)

test("/quiet import <list>: files go to that list; off lists and /quiet off mute nothing", function(wow)
  local ns = boot(wow, saved12())
  local out = importText(wow, ns, "QuietPlease:1;L,raid;F,7,;F,8,Horn;E,2", "City")
  eq(ns.ShareWindow().hint:GetText(), "Paste a shared list here and press Import list. The files go to list city. Your own files and labels are never changed or deleted.")
  eq(out[1], GP .. "Added to list city: 1 sound files.")
  eq(out[2], GP .. "Already on list city, skipped: 1.")
  eq(out[3], GP .. "List city is off, /quiet on city mutes it.")
  eq(game.muted[8], nil, "the list is off")
  eq(QuietPleaseDB.lists.raid.ids[8], nil)
  wow.slash("/quiet on city")
  eq(game.muted[8], 1)
  wow.slash("/quiet off")
  out = importText(wow, ns, "QuietPlease:1;L,;F,9,;E,1")
  eq(out[1], GP .. "List shared started with 1 sound files.")
  eq(out[2], GP .. "List shared is on. It is muted when you type /quiet on.")
  eq(game.muted[9], nil, "everything is switched off")
  wow.slash("/quiet on")
  eq(game.muted[9], 1)
  wow.chat = {}
  wow.slash("/quiet import 2bad")
  eq(wow.chat[1], GP .. "A list name is one word of up to 20 letters (a-z), digits, - or _, starting with a letter; new and delete cannot be names.")
  eq(ns.ShareWindow():IsShown(), true, "the window from before stays as it was")
  eq(ns.ImportTarget(), nil, "the last /quiet import had no name")
end)

test("/quiet import tells why nothing was imported and changes nothing", function(wow)
  local ns = boot(wow, saved12())
  local before = ns.EncodeShare(QuietPleaseDB.lists.raid.ids, "raid")
  eq(importText(wow, ns, "   ")[1], GP .. "There is nothing to import. Paste a shared list into the box first.")
  eq(importText(wow, ns, "!WA:2!abc")[1], GP .. "This is not a list from Quiet Please. Nothing was imported.")
  eq(importText(wow, ns, "QuietPlease:2;new things")[1], GP .. "This list comes from a newer version of Quiet Please. Update the addon, then try again.")
  local out = importText(wow, ns, RAID_TEXT:sub(1, -4) .. "F,300,;E,5", "pvp")
  eq(#out, 1)
  eq(out[1], GP .. "The text is broken or incomplete. Nothing was imported. Copy the whole text again.")
  eq(ns.ShareWindow().status:GetText(), "The text is broken or incomplete. Nothing was imported. Copy the whole text again.")
  eq(ns.EncodeShare(QuietPleaseDB.lists.raid.ids, "raid"), before)
  for i = 1, 18 do wow.slash("/quiet list new l" .. i) end
  out = importText(wow, ns, "QuietPlease:1;L,pvp;F,5,;E,1")
  eq(out[1], GP .. "You have 20 lists, the most there can be. Nothing was imported; delete a list, or import onto one of yours with /quiet import followed by its name.")
  eq(QuietPleaseDB.lists.pvp, nil)
  eq(game.muted[5], nil)
  eq(importText(wow, ns, "QuietPlease:1;L,pvp;F,5,;E,1", "l1")[1], GP .. "Added to list l1: 1 sound files.")
end)

test("a list moves to another account: export on one, import on the other", function(wow)
  local ns = boot(wow, saved12())
  wow.slash("/quiet export raid")
  local text = ns.ShareWindow().box:GetText()
  local other = { version = 1, enabled = true, ids = { [100] = true }, lists = { raid = { ids = { [200] = "Mine" }, on = true } } }
  ns = boot(wow, other)
  importText(wow, ns, text)
  eq(QuietPleaseDB, other, "the other account's saved table")
  eq(QuietPleaseDB.lists.raid.ids[200], "Mine")
  eq(QuietPleaseDB.lists.raid.ids[100], "Boss gong")
  eq(QuietPleaseDB.ids[100], true)
  eq(QuietPleaseDB.version, 1, "the saved table keeps its version")
  eq(QuietPleaseDB.share, nil, "nothing about sharing is saved")
end)

test("saved data of 1.2 exports as it is and keeps working", function(wow)
  local ns = boot(wow, saved12())
  eq(game.muted[100], 1); eq(game.muted[7], nil)
  wow.slash("/quiet export raid")
  eq(ns.ShareWindow().box:GetText(), RAID_TEXT)
  wow.slash("/quiet off raid")
  eq(game.muted[100], nil)
  wow.chat = {}
  wow.slash("/quiet")
  eq(wow.chat[1]:find("Share a list: /quiet export shows your main list as one text to copy", 1, true) ~= nil, true, "the help names sharing")
end)

test("commands before login: export and import do nothing", function(wow)
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/quiet export")
  wow.slash("/quiet import")
  eq(#wow.chat, 0)
  eq(ns.ShareWindow(), nil)
  ns.ImportFromBox()
  eq(#wow.chat, 0)
end)

test("German client: sharing in German, the shared text in no language", function(wow)
  client(wow, "deDE")
  local ns = boot(wow, saved12())
  wow.slash("/quiet export raid")
  local f = ns.ShareWindow()
  eq(f.box:GetText(), RAID_TEXT, "the same text as on an English client")
  eq(f.title:GetText(), "Quiet Please: Exportieren")
  eq(f.hint:GetText(), "Kopiere mit Strg+C (Mac: Cmd+C) und füge es auf einem beliebigen Account mit /quiet import ein.")
  eq(last(wow), GP .. "Liste raid ist bereit zum Kopieren: 3 Sounddateien.")
  wow.slash("/quiet export")
  eq(last(wow), GP .. "Deine Hauptliste ist bereit zum Kopieren: 2 Sounddateien.")
  local out = importText(wow, ns, "QuietPlease:1;L,pvp;F,5,Horn;F,7,;E,2")
  eq(f.title:GetText(), "Quiet Please: Importieren")
  eq(f.import:GetText(), "Liste importieren")
  eq(f.hint:GetText(), "Füge hier eine geteilte Liste ein und klicke auf Liste importieren. Deine eigenen Dateien und Bezeichnungen werden nie geändert oder gelöscht.")
  eq(out[1], GP .. "Liste pvp mit 2 Sounddateien angelegt.")
  eq(out[2], GP .. "Liste pvp ist an: 2 Sounddateien stummgeschaltet.")
  out = importText(wow, ns, "QuietPlease:1;L,pvp;F,5,Horn;F,8,;E,2", "city")
  eq(f.hint:GetText(), "Füge hier eine geteilte Liste ein und klicke auf Liste importieren. Die Dateien kommen auf Liste city. Deine eigenen Dateien und Bezeichnungen werden nie geändert oder gelöscht.")
  eq(out[1], GP .. "Zu Liste city hinzugefügt: 2 Sounddateien.")
  eq(out[2], GP .. "Liste city ist aus, /quiet on city schaltet sie stumm.")
  out = importText(wow, ns, "QuietPlease:1;L,pvp;F,5,;E,1", "pvp")
  eq(out[2], GP .. "Schon auf Liste pvp, übersprungen: 1.")
  eq(importText(wow, ns, "")[1], GP .. "Es gibt nichts zu importieren. Füge zuerst eine geteilte Liste in das Feld ein.")
  eq(importText(wow, ns, "hallo")[1], GP .. "Das ist keine Liste von Quiet Please. Es wurde nichts importiert.")
  eq(importText(wow, ns, "QuietPlease:9;x")[1], GP .. "Diese Liste stammt aus einer neueren Version von Quiet Please. Aktualisiere das Addon und versuche es dann noch einmal.")
  eq(importText(wow, ns, "QuietPlease:1;L,;E,0")[1], GP .. "Der Text ist beschädigt oder unvollständig. Es wurde nichts importiert. Kopiere den ganzen Text noch einmal.")
  for i = 1, 17 do wow.slash("/quiet list new l" .. i) end
  eq(importText(wow, ns, "QuietPlease:1;L,neu;F,1,;E,1")[1], GP .. "Du hast 20 Listen, mehr geht nicht. Es wurde nichts importiert; lösche eine Liste oder importiere mit /quiet import und ihrem Namen auf eine deiner Listen.")
  QuietPleaseDB.lists.l1.ids = {}
  for i = 1, 501 do QuietPleaseDB.lists.l1.ids[i] = true end
  wow.slash("/quiet export l1")
  eq(last(wow), GP .. "501 Sounddateien sind zu viele, um sie auf einmal zu teilen; eine geteilte Liste fasst höchstens 500.")
end)
