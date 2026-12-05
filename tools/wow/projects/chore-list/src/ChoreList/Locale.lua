local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client's own GlobalStrings,
-- not from this file (ns.GameText, each with the English word as fallback for a client without it):
--   the headings of the two lists in the window (UI.lua, Core.lua ns.KIND_HEADING): DAILY (Daily),
--   WEEKLY (Weekly). The tasks themselves are the player's own text and stay as typed.
-- No GlobalStrings constant is spliced into a sentence: the German sentence needs its own article
-- and case. Game terms inside sentences are written as the German client names them: tägliche und
-- wöchentliche Zurücksetzung (CONDUIT_INSTALL_CONFIRM, CONFIRM_RELIC_CHOICE; the same words as Reset
-- Clock), Aufgaben (the chores), Liste, Chat. Short times keep the letters d, h and m: the German
-- client writes them the same way (DAY_ONELETTER_ABBR, HOUR_ONELETTER_ABBR, MINUTE_ONELETTER_ABBR).
-- Slash commands and their words stay English: players type them as they are (/chores add daily,
-- /chores done weekly 2, /chores remove, /chores list); the task in the examples is free text, so it
-- is German (Haustier füttern). 1.2: a template is a Vorlage; its name in the examples (Main) is
-- free text and stays, so the English and German examples read the same. 1.3: the reminder is the
-- Erinnerung, switched an/aus; counts take the singular for one task (1 tägliche Aufgabe) and the
-- plural otherwise (3 tägliche Aufgaben, 0 never shows), the adjective is the same in both.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Chore List"] = "Chore List",
  -- the window
  ["resets in %s"] = "Zurücksetzung in %s",
  ["Nothing on this list yet."] = "Noch nichts auf dieser Liste.",
  ["Add with /chores add daily or weekly, then the task."] = "Neu: /chores add daily oder weekly, dann die Aufgabe.",
  ["%dd %dh"] = "%dd %dh", ["%dh %dm"] = "%dh %dm", ["%dm"] = "%dm",
  -- the resets
  ["Daily reset: your daily chores are open again."] = "Tägliche Zurücksetzung: Deine täglichen Aufgaben sind wieder offen.",
  ["Weekly reset: your weekly chores are open again."] = "Wöchentliche Zurücksetzung: Deine wöchentlichen Aufgaben sind wieder offen.",
  ["The daily reset came while you were away: your daily chores are open again."] =
    "Die tägliche Zurücksetzung kam, während du weg warst: Deine täglichen Aufgaben sind wieder offen.",
  ["The weekly reset came while you were away: your weekly chores are open again."] =
    "Die wöchentliche Zurücksetzung kam, während du weg warst: Deine wöchentlichen Aufgaben sind wieder offen.",
  -- the commands
  ["Added to your daily chores: %s"] = "Zu deinen täglichen Aufgaben hinzugefügt: %s",
  ["Added to your weekly chores: %s"] = "Zu deinen wöchentlichen Aufgaben hinzugefügt: %s",
  ["Your daily list is full (%d tasks)."] = "Deine tägliche Liste ist voll (%d Aufgaben).",
  ["Your weekly list is full (%d tasks)."] = "Deine wöchentliche Liste ist voll (%d Aufgaben).",
  ["That task is already on the list."] = "Diese Aufgabe steht schon auf der Liste.",
  ["Write the task after the list, for example /chores add daily Feed the pet."] =
    "Schreib die Aufgabe hinter die Liste, zum Beispiel /chores add daily Haustier füttern.",
  ["No such task. /chores list shows the numbers."] = "Diese Aufgabe gibt es nicht. /chores list zeigt die Nummern.",
  ["Done: %s"] = "Erledigt: %s", ["Open again: %s"] = "Wieder offen: %s", ["Removed: %s"] = "Entfernt: %s",
  ["Daily chores: %d of %d done."] = "Tägliche Aufgaben: %d von %d erledigt.",
  ["Weekly chores: %d of %d done."] = "Wöchentliche Aufgaben: %d von %d erledigt.",
  ["[done] "] = "[erledigt] ",
  -- help
  ["/chores opens the list, /chores add daily Feed the pet adds a task (or weekly), /chores done daily 2 ticks a task off, /chores remove weekly 1 removes one, /chores list shows both lists in chat."] =
    "/chores öffnet die Liste, /chores add daily Haustier füttern fügt eine Aufgabe hinzu (oder weekly), /chores done daily 2 hakt eine Aufgabe ab, /chores remove weekly 1 entfernt eine, /chores list zeigt beide Listen im Chat.",
  -- 1.2: templates (Vorlagen)
  ["Templates for all your characters: /chores save Main saves both lists, /chores load Main adds them on another character, /chores templates lists them, /chores delete Main deletes one."] =
    "Vorlagen für alle deine Charaktere: /chores save Main speichert beide Listen, /chores load Main fügt sie bei einem anderen Charakter hinzu, /chores templates zeigt alle, /chores delete Main löscht eine.",
  ["Templates: /chores save, load or templates."] = "Vorlagen: /chores save, load oder templates.",
  ["Saved template %s: %d daily and %d weekly tasks."] = "Vorlage %s gespeichert: %d tägliche und %d wöchentliche Aufgaben.",
  ["Template %s replaced: %d daily and %d weekly tasks."] = "Vorlage %s ersetzt: %d tägliche und %d wöchentliche Aufgaben.",
  ["Both lists are empty: there is nothing to save yet."] = "Beide Listen sind leer: Es gibt noch nichts zu speichern.",
  ["You have %d templates already. Delete one first with /chores delete."] =
    "Du hast schon %d Vorlagen. Lösche zuerst eine mit /chores delete.",
  ["Give the template a name, for example /chores save Main."] = "Gib der Vorlage einen Namen, zum Beispiel /chores save Main.",
  ["No such template. /chores templates shows them all."] = "Diese Vorlage gibt es nicht. /chores templates zeigt alle.",
  ["Loaded template %s: %d new tasks, %d already on your lists."] =
    "Vorlage %s geladen: %d neue Aufgaben, %d standen schon auf deinen Listen.",
  ["%d tasks did not fit: a list holds at most %d tasks."] = "%d Aufgaben passten nicht mehr: Eine Liste fasst höchstens %d Aufgaben.",
  ["Deleted template: %s"] = "Vorlage gelöscht: %s",
  ["No templates yet. /chores save Main saves both lists as a template."] =
    "Noch keine Vorlagen. /chores save Main speichert beide Listen als Vorlage.",
  ["Templates for all your characters:"] = "Vorlagen für alle deine Charaktere:",
  ["%d. %s: %d daily, %d weekly tasks"] = "%d. %s: %d tägliche, %d wöchentliche Aufgaben",
  ["(from %s)"] = "(von %s)",
  -- 1.3: the reminder (Erinnerung)
  ["%d daily task"] = "%d tägliche Aufgabe", ["%d daily tasks"] = "%d tägliche Aufgaben",
  ["%d weekly task"] = "%d wöchentliche Aufgabe", ["%d weekly tasks"] = "%d wöchentliche Aufgaben",
  ["%s and %s"] = "%s und %s",
  ["Still open: %s. /chores opens the list."] = "Noch offen: %s. /chores öffnet die Liste.",
  ["Daily reset in %s. Still open: %s."] = "Tägliche Zurücksetzung in %s. Noch offen: %s.",
  ["Weekly reset in %s. Still open: %s."] = "Wöchentliche Zurücksetzung in %s. Noch offen: %s.",
  ["Reminder on: at login and %d minutes before each reset, the chat names your open tasks."] =
    "Erinnerung an: Beim Einloggen und %d Minuten vor jeder Zurücksetzung nennt der Chat deine offenen Aufgaben.",
  ["Reminder off. /chores remind on turns it back on."] = "Erinnerung aus. /chores remind on schaltet sie wieder an.",
  ["/chores remind on or off: at login and %d minutes before each reset, the chat names your open tasks. Now: %s."] =
    "/chores remind on oder off: Beim Einloggen und %d Minuten vor jeder Zurücksetzung nennt der Chat deine offenen Aufgaben. Jetzt: %s.",
  ["on"] = "an", ["off"] = "aus",
  ["Reminder on: /chores remind off"] = "Erinnerung an: /chores remind off",
  ["Reminder off: /chores remind on"] = "Erinnerung aus: /chores remind on",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
