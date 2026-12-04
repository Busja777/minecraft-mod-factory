local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client itself, not from this file:
--   zone names: C_Map.GetMapInfo and GetRealZoneText, in the client's language at the time the zone
--   was seen (a saved name follows the newest name the game gave).
-- No GlobalStrings constant is spliced into a sentence: the German sentence needs its own article
-- and case. Game terms inside sentences are written as the German client names them: Zone, Notiz
-- (note, as in LABEL_NOTE), Chat, Fenster (window), Kategorie (category).
-- The export text has no words of any language (ZoneNotes:1;Z,...;N,...;E,...), so an export from a German
-- client imports on an English one and back.
-- The category words of /zn cat (quest, gather, danger, ...) are command words and stay English; their
-- labels in brackets ([Gefahr]) are German.
-- Slash commands and their words stay English: players type them as they are (/zn add, /zn popup off,
-- /zn quiet on); only the hints in angle brackets are German (<Text>, <Nummer>).
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Zone Notes"] = "Zone Notes",
  ["Unknown zone"] = "Unbekannte Zone", ["%d. %s"] = "%d. %s", ["%s: %d"] = "%s: %d",
  ["Your notes for %s:"] = "Deine Notizen für %s:",
  ["No notes for %s yet. Add one with /zn add <text>."] = "Noch keine Notizen für %s. Füge eine mit /zn add <Text> hinzu.",
  ["No notes for this zone yet. Add one with /zn add <text>."] =
    "Noch keine Notizen für diese Zone. Füge eine mit /zn add <Text> hinzu.",
  ["You have no notes yet. Add one with /zn add <text>."] = "Du hast noch keine Notizen. Füge eine mit /zn add <Text> hinzu.",
  ["The game does not tell which zone you are in right now. Try again in a moment."] =
    "Das Spiel verrät gerade nicht, in welcher Zone du bist. Versuch es gleich noch einmal.",
  ["This zone already has %d notes. Remove one with /zn remove <number> first."] =
    "Diese Zone hat schon %d Notizen. Lösche zuerst eine mit /zn remove <Nummer>.",
  ["Type the note after the command: /zn add <text>."] = "Schreib die Notiz hinter den Befehl: /zn add <Text>.",
  ["Note %d for %s saved."] = "Notiz %d für %s gespeichert.",
  ["Notes are kept to %d characters, the rest was cut."] = "Notizen haben höchstens %d Zeichen, der Rest wurde abgeschnitten.",
  ["Use /zn remove <number> with a number from 1 to %d, see /zn list."] =
    "Nutze /zn remove <Nummer> mit einer Zahl von 1 bis %d, siehe /zn list.",
  ["Removed: %s"] = "Gelöscht: %s",
  ["Zones with notes: %d"] = "Zonen mit Notizen: %d",
  ["Use /zn popup on or /zn popup off."] = "Nutze /zn popup on oder /zn popup off.",
  ["The notes window opens when you enter a zone with notes."] =
    "Das Notizfenster öffnet sich, wenn du eine Zone mit Notizen betrittst.",
  ["The notes window stays closed when you enter a zone."] = "Das Notizfenster bleibt geschlossen, wenn du eine Zone betrittst.",
  ["Use /zn quiet on or /zn quiet off."] = "Nutze /zn quiet on oder /zn quiet off.",
  ["No chat lines when you enter a zone."] = "Keine Chatzeilen, wenn du eine Zone betrittst.",
  ["Your notes show in chat when you enter a zone."] = "Deine Notizen erscheinen im Chat, wenn du eine Zone betrittst.",
  ["/zn add <text> notes something for this zone, /zn list shows its notes, /zn remove <number> deletes one, /zn all lists every zone with notes, /zn window opens the notes window, /zn popup on or off switches the window on arrival, /zn quiet on or off switches the chat lines on arrival."] =
    "/zn add <Text> notiert etwas für diese Zone, /zn list zeigt ihre Notizen, /zn remove <Nummer> löscht eine, /zn all zeigt alle Zonen mit Notizen, /zn window öffnet das Notizfenster, /zn popup on oder off schaltet das Fenster beim Betreten einer Zone ein oder aus, /zn quiet on oder off schaltet die Chatzeilen beim Betreten aus oder ein.",
  -- 1.2: categories
  ["Quest"] = "Quest", ["Gathering"] = "Sammeln", ["Danger"] = "Gefahr",
  ["Vendor"] = "Händler", ["Travel"] = "Reise", ["Treasure"] = "Schatz",
  ["%s (%s)"] = "%s (%s)", ["%d. [%s] %s"] = "%d. [%s] %s", ["%s: %s"] = "%s: %s",
  ["/zn cat <number> <category> puts a note into a category (%s), /zn cat <number> none takes it out again, /zn list <category> shows only those notes of this zone, /zn find <category> shows them from every zone."] =
    "/zn cat <Nummer> <Kategorie> ordnet eine Notiz einer Kategorie zu (%s), /zn cat <Nummer> none nimmt sie wieder heraus, /zn list <Kategorie> zeigt nur diese Notizen der Zone, /zn find <Kategorie> zeigt sie aus allen Zonen.",
  ["Unknown category. Choose one of: %s."] = "Unbekannte Kategorie. Wähle eine davon: %s.",
  ["Categories: %s. Use /zn cat <number> <category>."] = "Kategorien: %s. Nutze /zn cat <Nummer> <Kategorie>.",
  ["Use /zn cat <number> <category> with a number from 1 to %d, see /zn list."] =
    "Nutze /zn cat <Nummer> <Kategorie> mit einer Zahl von 1 bis %d, siehe /zn list.",
  ["Note %d is now in the category %s."] = "Notiz %d gehört jetzt zur Kategorie %s.",
  ["Note %d has no category now."] = "Notiz %d hat jetzt keine Kategorie mehr.",
  ["Your %s notes for %s:"] = "Deine Notizen der Kategorie %s für %s:",
  ["No %s notes for %s. Set one with /zn cat <number> <category>."] =
    "Keine Notizen der Kategorie %s für %s. Ordne eine mit /zn cat <Nummer> <Kategorie> zu.",
  ["You have no %s notes yet. Set one with /zn cat <number> <category>."] =
    "Du hast noch keine Notizen der Kategorie %s. Ordne eine mit /zn cat <Nummer> <Kategorie> zu.",
  ["Your %s notes in every zone: %d"] = "Deine Notizen der Kategorie %s in allen Zonen: %d",
  -- 1.3: export and import
  ["Export"] = "Exportieren", ["Import"] = "Importieren", ["Import notes"] = "Notizen importieren",
  ["/zn export shows all your notes as one text to copy, /zn export zone only those of this zone, /zn import opens a box to paste such a text and add its notes."] =
    "/zn export zeigt alle deine Notizen als einen Text zum Kopieren, /zn export zone nur die dieser Zone, /zn import öffnet ein Feld, um so einen Text einzufügen und seine Notizen hinzuzufügen.",
  ["Use /zn export or /zn export zone."] = "Nutze /zn export oder /zn export zone.",
  ["Press Ctrl+C (Cmd+C on a Mac) to copy, then paste it into /zn import on any character."] =
    "Kopiere mit Strg+C (Mac: Cmd+C) und füge es bei einem beliebigen Charakter mit /zn import ein.",
  ["Notes ready to copy: %d."] = "Notizen zum Kopieren bereit: %d.",
  ["Paste an export here and press Import notes. Your own notes are never changed or deleted."] =
    "Füge hier einen Export ein und klicke auf Notizen importieren. Deine eigenen Notizen werden nie geändert oder gelöscht.",
  ["There is nothing to import. Paste an export into the box first."] =
    "Es gibt nichts zu importieren. Füge zuerst einen Export in das Feld ein.",
  ["This is not a Zone Notes export. Nothing was imported."] = "Das ist kein Export von Zone Notes. Es wurde nichts importiert.",
  ["This export comes from a newer version of Zone Notes. Update the addon, then try again."] =
    "Dieser Export stammt aus einer neueren Version von Zone Notes. Aktualisiere das Addon und versuch es dann noch einmal.",
  ["The text is broken or incomplete. Nothing was imported. Copy the whole export again."] =
    "Der Text ist beschädigt oder unvollständig. Es wurde nichts importiert. Kopiere den ganzen Export noch einmal.",
  ["Notes imported: %d. Zones with new notes: %d."] = "Importierte Notizen: %d. Zonen mit neuen Notizen: %d.",
  ["Already there, skipped: %d."] = "Schon vorhanden, übersprungen: %d.",
  ["Skipped because the zone already has %d notes: %d."] = "Übersprungen, weil die Zone schon %d Notizen hat: %d.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
