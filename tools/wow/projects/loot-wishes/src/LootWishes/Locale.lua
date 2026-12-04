local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client itself, not from this file:
--   the loot lines in chat are read with the client's own GlobalStrings (Core.lua ns.SELF_LOOT and
--   ns.OTHER_LOOT: LOOT_ITEM_SELF, LOOT_ITEM and their kin, since 1.0), so a German client's
--   "Ihr erhaltet Beute: %s" is understood as well. Item names and links come from the game.
-- No GlobalStrings constant is spliced into a sentence: every game term here sits inside one, and the
-- German sentence needs its own article and case. They are written as the German client names them:
-- Beute (LOOT), Händler (MERCHANT), Gegenstand (item, ITEMS "Gegenstände"), gewürfelt (ROLL "Würfeln"),
-- umschalt-klicken (shift-click), Chateingabe (the chat line), Wunschliste (wish list), Liste (list),
-- Mythisch+ (Mythic+), Quelle (source, the note where an item comes from).
-- Slash commands and their words stay English: players type them as they are (/lw add, /lw sound off);
-- only the hints in angle brackets are German (<Gegenstand>, <Gegenstand oder Nummer>).
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Loot Wishes"] = "Loot Wishes",
  ["item %d"] = "Gegenstand %d", ["%d. %s (ID %d)"] = "%d. %s (ID %d)",
  ["%s is in this loot."] = "%s ist in dieser Beute.",
  ["%s is up for a roll."] = "Um %s wird gewürfelt.",
  ["You got %s."] = "Du hast %s bekommen.",
  ["%s got %s."] = "%s hat %s bekommen.",
  ["This merchant sells %s."] = "Dieser Händler verkauft %s.",
  ["just now"] = "gerade eben",
  ["1 day ago"] = "vor 1 Tag", ["%d days ago"] = "vor %d Tagen",
  ["1 hour ago"] = "vor 1 Stunde", ["%d hours ago"] = "vor %d Stunden",
  [" - seen once, %s"] = " - einmal gesehen, %s",
  [" - seen %d times, last %s"] = " - %d-mal gesehen, zuletzt %s",
  [" - not seen yet"] = " - noch nicht gesehen",
  [", you got it"] = ", du hast ihn bekommen",
  ["There is no item with the ID %d, it was not added."] =
    "Es gibt keinen Gegenstand mit der ID %d, er wurde nicht hinzugefügt.",
  ["Added to your wish list: %s"] = "Auf deine Wunschliste gesetzt: %s",
  ["On your wish list"] = "Auf deiner Wunschliste",
  ["/lw add <item> puts an item on your wish list (shift-click the item into the chat line, or type its item ID), /lw remove <item or number> takes it off, /lw list shows the list, /lw sound on or off switches the alert sound."] =
    "/lw add <Gegenstand> setzt einen Gegenstand auf deine Wunschliste (umschalt-klicke ihn in die Chateingabe oder gib seine Gegenstands-ID ein), /lw remove <Gegenstand oder Nummer> nimmt ihn herunter, /lw list zeigt die Liste, /lw sound on oder off schaltet den Alarmton ein oder aus.",
  ["Shift-click an item into the chat line after /lw add, or type its item ID: /lw add 19019."] =
    "Umschalt-klicke einen Gegenstand hinter /lw add in die Chateingabe oder gib seine Gegenstands-ID ein: /lw add 19019.",
  ["Your wish list is full (%d items). Remove one with /lw remove first."] =
    "Deine Wunschliste ist voll (%d Gegenstände). Nimm zuerst einen mit /lw remove herunter.",
  ["%s is already on your wish list."] = "%s steht schon auf deiner Wunschliste.",
  ["That item is not on your wish list. See /lw list for the numbers."] =
    "Dieser Gegenstand steht nicht auf deiner Wunschliste. Die Nummern zeigt /lw list.",
  ["Removed from your wish list: %s"] = "Von deiner Wunschliste genommen: %s",
  ["Your wish list is empty. Add an item with /lw add and shift-click it into the chat line."] =
    "Deine Wunschliste ist leer. Füge einen Gegenstand mit /lw add hinzu und umschalt-klicke ihn in die Chateingabe.",
  ["Your wish list (%d items):"] = "Deine Wunschliste (%d Gegenstände):",
  ["An alert sound plays when a wished item shows up."] =
    "Ein Alarmton erklingt, wenn ein gewünschter Gegenstand auftaucht.",
  ["No sound, only the chat line."] = "Kein Ton, nur die Zeile im Chat.",
  ["Use /lw sound on or /lw sound off."] = "Nutze /lw sound on oder /lw sound off.",
  -- 1.2: several lists. List names are the player's own words; the first list of a German player is "haupt".
  ["main"] = "haupt",
  ["Several lists: /lw new <name> starts one, /lw use <name> switches to it, /lw add <name> <item> adds to a chosen list, /lw lists shows them all, /lw rename <name> <new name> and /lw dellist <name> change them."] =
    "Mehrere Listen: /lw new <Name> legt eine an, /lw use <Name> wechselt zu ihr, /lw add <Name> <Gegenstand> setzt auf eine bestimmte Liste, /lw lists zeigt alle, /lw rename <Name> <neuer Name> und /lw dellist <Name> ändern sie.",
  ["A list name is one word of up to %d characters, not only digits."] =
    "Ein Listenname ist ein Wort mit bis zu %d Zeichen, nicht nur aus Ziffern.",
  ["There is no wish list called %s. /lw lists shows yours."] =
    "Es gibt keine Wunschliste namens %s. Deine Listen zeigt /lw lists.",
  ["New items now go on wish list %s."] = "Neue Gegenstände kommen jetzt auf die Wunschliste %s.",
  ["%s is now on wish list %s."] = "%s steht jetzt auf der Wunschliste %s.",
  ["Wish list %s is empty. Add an item with /lw add and shift-click it into the chat line."] =
    "Die Wunschliste %s ist leer. Füge einen Gegenstand mit /lw add hinzu und umschalt-klicke ihn in die Chateingabe.",
  ["Wish list %s (%d items):"] = "Wunschliste %s (%d Gegenstände):",
  ["Your wish lists:"] = "Deine Wunschlisten:",
  ["You have %d wish lists, the most there can be. Delete one with /lw dellist first."] =
    "Du hast %d Wunschlisten, mehr gehen nicht. Lösche zuerst eine mit /lw dellist.",
  ["There is already a wish list called %s."] = "Es gibt schon eine Wunschliste namens %s.",
  ["Use /lw rename <name> <new name>."] = "Nutze /lw rename <Name> <neuer Name>.",
  ["Wish list %s is now called %s."] = "Die Wunschliste %s heißt jetzt %s.",
  ["Use /lw dellist <name>."] = "Nutze /lw dellist <Name>.",
  ["Deleted wish list %s."] = "Wunschliste %s gelöscht.",
  ["Wish list %s still holds %d items. /lw dellist %s confirm deletes it together with them."] =
    "Die Wunschliste %s enthält noch %d Gegenstände. /lw dellist %s confirm löscht sie samt ihren Gegenständen.",
  ["Your only wish list cannot be deleted. Give it another name with /lw rename instead."] =
    "Deine einzige Wunschliste kann nicht gelöscht werden. Gib ihr stattdessen mit /lw rename einen anderen Namen.",
  ["(list: %s)"] = "(Liste: %s)",
  ["%d. %s (%d items)"] = "%d. %s (%d Gegenstände)",
  [" - new items go here"] = " - neue Gegenstände kommen hierher",
  ["On your wish list: %s"] = "Auf deiner Wunschliste: %s",
  -- 1.3: where an item drops. The note is the player's own text and is never translated.
  ["/lw source <item or number> <text> notes where an item drops, for example Mythic+ Ara-Kara or a vendor, /lw source <item or number> clear removes the note."] =
    "/lw source <Gegenstand oder Nummer> <Text> notiert, woher ein Gegenstand kommt, zum Beispiel Mythisch+ Ara-Kara oder ein Händler, /lw source <Gegenstand oder Nummer> clear löscht die Notiz.",
  ["Source of %s: %s"] = "Quelle von %s: %s",
  ["No source noted for %s. Add one with /lw source and the item or its number, then the text."] =
    "Für %s ist keine Quelle notiert. Notiere eine mit /lw source, dem Gegenstand oder seiner Nummer und dann dem Text.",
  ["Source of %s cleared."] = "Quelle von %s gelöscht.",
  ["A source note is up to %d characters."] = "Eine Quelle hat höchstens %d Zeichen.",
  ["(source: %s)"] = "(Quelle: %s)",
  [" - source: %s"] = " - Quelle: %s",
  ["Source: %s"] = "Quelle: %s",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
