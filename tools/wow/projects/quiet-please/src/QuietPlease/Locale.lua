local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client's own GlobalStrings,
-- not from this file (Core.lua ns.TOGGLES, each with the English name as fallback for a client
-- without it): the names of the three sound options exactly as the game's sound settings show them,
-- ENABLE_ERROR_SPEECH (Error Speech), ENABLE_EMOTE_SOUNDS (Emote Sounds), ENABLE_PET_SOUNDS
-- (Enable Pet Sounds). In German sentences such a name stands in quotes („%s“), so the sentence
-- needs no article or case for it.
-- Other game terms inside sentences are written as the German client names them: Sound/Sounds
-- (SOUND, "Emote-Sounds"), stummschalten (mute, ADD_MUTE_LABEL), Client.
-- Slash commands and their words stay English: players type them as they are (/quiet add 12345,
-- /quiet off, /quiet pets on); only the word for the label text in the help is German (Text).
-- 1.2: list names are the player's own words and stay as typed (lower case); in the help the word for
-- a name is German (Name). "Liste" stands without article before the name ("auf Liste raid").
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Quiet Please"] = "Quiet Please",
  ["%s: %s"] = "%s: %s", ["on"] = "an", ["off"] = "aus",
  ["%d sound files on your list, switched off (/quiet on mutes them again)."] =
    "%d Sounddateien auf deiner Liste, ausgeschaltet (/quiet on schaltet sie wieder stumm).",
  ["%d sound files on your list, muted."] = "%d Sounddateien auf deiner Liste, stummgeschaltet.",
  ["/quiet add 12345 67890 mutes sound files by their file ID, /quiet remove 12345 unmutes them, /quiet list shows your list, /quiet label 12345 text names a file, /quiet play 12345 plays a file once, /quiet off unmutes all, /quiet on mutes them again, /quiet errors, /quiet emotes and /quiet pets switch those sounds on or off."] =
    "/quiet add 12345 67890 schaltet Sounddateien über ihre Datei-ID stumm, /quiet remove 12345 macht sie wieder hörbar, /quiet list zeigt deine Liste, /quiet label 12345 Text benennt eine Datei, /quiet play 12345 spielt eine Datei einmal ab, /quiet off macht alle wieder hörbar, /quiet on schaltet sie wieder stumm, /quiet errors, /quiet emotes und /quiet pets schalten diese Sounds ein oder aus.",
  ["Not a sound file ID: %s. File IDs are whole numbers above 0."] =
    "Keine Sounddatei-ID: %s. Datei-IDs sind ganze Zahlen über 0.",
  ["Muted: %s."] = "Stummgeschaltet: %s.",
  ["Added: %s. They are muted when you type /quiet on."] =
    "Hinzugefügt: %s. Sie werden stummgeschaltet, sobald du /quiet on eingibst.",
  ["Already on your list: %s."] = "Schon auf deiner Liste: %s.",
  ["This client cannot mute sound files, the list is only saved."] =
    "Dieser Client kann keine Sounddateien stummschalten, die Liste wird nur gespeichert.",
  ["Removed and unmuted: %s."] = "Entfernt und wieder hörbar: %s.",
  ["Not on your list: %s."] = "Nicht auf deiner Liste: %s.",
  ["Your list is empty. Add a sound file with /quiet add followed by its file ID."] =
    "Deine Liste ist leer. Füge eine Sounddatei mit /quiet add und ihrer Datei-ID hinzu.",
  ["%d is now labelled: %s"] = "%d trägt jetzt die Bezeichnung: %s",
  ["Label of %d removed."] = "Bezeichnung von %d entfernt.",
  ["%d is muted. Use /quiet remove to hear it again."] = "%d ist stummgeschaltet. Mit /quiet remove hörst du sie wieder.",
  ["Playing %d."] = "Spiele %d ab.",
  ["The game could not play %d. It may be muted, or not a sound file."] =
    "Das Spiel konnte %d nicht abspielen. Vielleicht ist die Datei stummgeschaltet oder keine Sounddatei.",
  ["Your list is already muted."] = "Deine Liste ist schon stummgeschaltet.",
  ["Your list is already switched off."] = "Deine Liste ist schon ausgeschaltet.",
  ["Muted %d sound files again."] = "%d Sounddateien wieder stummgeschaltet.",
  ["All sound files on your list can be heard again until you type /quiet on."] =
    "Alle Sounddateien auf deiner Liste sind wieder hörbar, bis du /quiet on eingibst.",
  ["%s cannot be switched on this client."] = "„%s“ lässt sich auf diesem Client nicht umschalten.",
  ["%s could not be changed right now."] = "„%s“ ließ sich gerade nicht ändern.",
  -- 1.2: named lists
  ["Your own lists: /quiet list new name starts one, /quiet add name 12345 puts files on it, /quiet list name shows it, /quiet off name and /quiet on name switch it, /quiet list delete name deletes it."] =
    "Eigene Listen: /quiet list new Name legt eine an, /quiet add Name 12345 setzt Dateien darauf, /quiet list Name zeigt sie, /quiet off Name und /quiet on Name schalten sie aus und ein, /quiet list delete Name löscht sie.",
  ["List %s: %d sound files, %s."] = "Liste %s: %d Sounddateien, %s.",
  ["There is no list named %s. Start one with /quiet list new %s."] =
    "Es gibt keine Liste namens %s. Mit /quiet list new %s legst du sie an.",
  ["Muted on list %s: %s."] = "Auf Liste %s stummgeschaltet: %s.",
  ["Added to list %s: %s. They are muted when you type /quiet on."] =
    "Zu Liste %s hinzugefügt: %s. Sie werden stummgeschaltet, sobald du /quiet on eingibst.",
  ["Added to list %s: %s. The list is off, /quiet on %s mutes it."] =
    "Zu Liste %s hinzugefügt: %s. Die Liste ist aus, /quiet on %s schaltet sie stumm.",
  ["Already on list %s: %s."] = "Schon auf Liste %s: %s.",
  ["Not on list %s: %s."] = "Nicht auf Liste %s: %s.",
  ["Removed from list %s and unmuted: %s."] = "Von Liste %s entfernt und wieder hörbar: %s.",
  ["Removed, still muted by another list: %s."] = "Entfernt, bleibt aber durch eine andere Liste stummgeschaltet: %s.",
  ["List %s started. Add sound files with /quiet add %s 12345."] =
    "Liste %s angelegt. Füge Sounddateien mit /quiet add %s 12345 hinzu.",
  ["There is already a list named %s."] = "Es gibt schon eine Liste namens %s.",
  ["You have %d lists, the most there can be. Delete one with /quiet list delete followed by its name."] =
    "Du hast %d Listen, mehr geht nicht. Lösche eine mit /quiet list delete und ihrem Namen.",
  ["A list name is one word of up to 20 letters (a-z), digits, - or _, starting with a letter; new and delete cannot be names."] =
    "Ein Listenname ist ein Wort aus bis zu 20 Buchstaben (a-z), Ziffern, - oder _ und beginnt mit einem Buchstaben; new und delete sind keine Namen.",
  ["List %s deleted."] = "Liste %s gelöscht.",
  ["Can be heard again: %s."] = "Wieder hörbar: %s.",
  ["List %s is empty. Add a sound file with /quiet add %s followed by its file ID."] =
    "Liste %s ist leer. Füge eine Sounddatei mit /quiet add %s und ihrer Datei-ID hinzu.",
  ["List %s is already on."] = "Liste %s ist schon an.",
  ["List %s is already off."] = "Liste %s ist schon aus.",
  ["List %s is off."] = "Liste %s ist aus.",
  ["List %s is on: %d sound files muted."] = "Liste %s ist an: %d Sounddateien stummgeschaltet.",
  ["List %s is on. It is muted when you type /quiet on."] =
    "Liste %s ist an. Sie wird stummgeschaltet, sobald du /quiet on eingibst.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
