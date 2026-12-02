local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- The game has no single word for the two resets, so they are written here as the German client
-- names them in its own texts: "tägliche Zurücksetzung" (DAILY_RESET_INSTANCE_WELCOME) and
-- "wöchentliche Zurücksetzung" (CONDUIT_INSTALL_CONFIRM, CONFIRM_RELIC_CHOICE).
-- Short times keep the letters d, h, m and s: the German client writes them the same way
-- (DAY_ONELETTER_ABBR, HOUR_ONELETTER_ABBR, MINUTE_ONELETTER_ABBR, SECOND_ONELETTER_ABBR), and the
-- timer lengths players type (10m, 1h30m, 90s) stay the same in every language.
-- Other game terms inside sentences: Timer, Fenster (window).
-- Slash commands and their words stay English: players type them as they are (/resetclock timer, /resetclock cancel,
-- /resetclock window, and the word all in /resetclock cancel all); the label of a timer is free text, so the example label is German (Tee).
-- 1.3: the weekday in /resetclock remind is accepted in English and German on every client (wed,
-- mi, Mittwoch, ...), so the German examples use mi and fr; remind, remove, sound, on, off stay English.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Reset Clock"] = "Reset Clock",
  ["Daily reset"] = "Tägliche Zurücksetzung", ["Weekly reset"] = "Wöchentliche Zurücksetzung",
  ["%dd %dh"] = "%dd %dh", ["%dh %dm"] = "%dh %dm", ["%dm %ds"] = "%dm %ds", ["%ds"] = "%ds",
  ["%s in %s."] = "%s in %s.", ["%s: not available."] = "%s: nicht verfügbar.",
  ["Timer"] = "Timer", ["Timer \"%s\""] = "Timer „%s“",
  ["%s: %s left of %s."] = "%s: noch %s von %s.",
  ["%s started: %s."] = "%s gestartet: %s.",
  ["%s is up!"] = "%s ist abgelaufen!",
  ["%s ran out while you were away."] = "%s ist abgelaufen, während du weg warst.",
  ["Timer \"%s\" stopped."] = "Timer „%s“ beendet.", ["Timer stopped."] = "Timer beendet.",
  ["No timer is running."] = "Es läuft kein Timer.",
  ["No timer running. /resetclock timer 10m starts one."] = "Es läuft kein Timer. /resetclock timer 10m startet einen.",
  ["A timer needs at least one second."] = "Ein Timer braucht mindestens eine Sekunde.",
  ["A timer can run at most 24 hours."] = "Ein Timer läuft höchstens 24 Stunden.",
  ["Give the time like 10m, 1h30m, 90s or 15 (minutes), for example /resetclock timer 10m tea."] =
    "Gib die Zeit so an: 10m, 1h30m, 90s oder 15 (Minuten), zum Beispiel /resetclock timer 10m Tee.",
  -- 1.2: several timers at once.
  ["%d. %s"] = "%d. %s",
  ["%d timers are running now."] = "Jetzt laufen %d Timer.",
  ["%d timers stopped."] = "%d Timer beendet.",
  ["%d timers are running: /resetclock cancel 1 to %d stops one, /resetclock cancel all stops all."] =
    "Es laufen %d Timer: /resetclock cancel 1 bis %d beendet einen, /resetclock cancel all beendet alle.",
  ["There is no timer %s. /resetclock timer lists them."] = "Es gibt keinen Timer %s. /resetclock timer zeigt alle.",
  ["No timer is called \"%s\". /resetclock timer lists them."] = "Kein Timer heißt „%s“. /resetclock timer zeigt alle.",
  ["At most %d timers can run at once. /resetclock cancel stops one."] =
    "Es laufen höchstens %d Timer gleichzeitig. /resetclock cancel beendet einen.",
  -- 1.3: weekday reminders.
  ["Sunday"] = "Sonntag", ["Monday"] = "Montag", ["Tuesday"] = "Dienstag", ["Wednesday"] = "Mittwoch",
  ["Thursday"] = "Donnerstag", ["Friday"] = "Freitag", ["Saturday"] = "Samstag",
  ["Reminder: %s (%s)."] = "Erinnerung: %s (%s).",
  ["Reminder: %s (%s, earlier today)."] = "Erinnerung: %s (%s, heute schon fällig).",
  ["Reminder for %s."] = "Erinnerung für %s.",
  ["Reminder for %s (earlier today)."] = "Erinnerung für %s (heute schon fällig).",
  ["%s: %s"] = "%s: %s",
  ["%s (next in %s)"] = "%s (nächste in %s)",
  ["Next reminder: %s (in %s)."] = "Nächste Erinnerung: %s (in %s).",
  ["Reminder \"%s\" set for every %s."] = "Erinnerung „%s“ gesetzt für jeden %s.",
  ["Reminder set for every %s."] = "Erinnerung gesetzt für jeden %s.",
  ["No reminder set. /resetclock remind wed 20:00 raid sets one."] =
    "Keine Erinnerung gesetzt. /resetclock remind mi 20:00 Raid setzt eine.",
  ["Give the time from 0:00 to 23:59, for example 20:00 or 8:30."] =
    "Gib die Uhrzeit von 0:00 bis 23:59 an, zum Beispiel 20:00 oder 8:30.",
  ["Start with a weekday, for example /resetclock remind wed 20:00 raid or /resetclock remind fri reset."] =
    "Beginne mit einem Wochentag, zum Beispiel /resetclock remind mi 20:00 Raid oder /resetclock remind fr Reset.",
  ["At most %d reminders can be set. /resetclock remind remove takes one off."] =
    "Höchstens %d Erinnerungen sind möglich. /resetclock remind remove entfernt eine.",
  ["Reminder \"%s\" removed."] = "Erinnerung „%s“ entfernt.", ["Reminder removed."] = "Erinnerung entfernt.",
  ["%d reminders removed."] = "%d Erinnerungen entfernt.",
  ["No reminder is set."] = "Es ist keine Erinnerung gesetzt.",
  ["%d reminders are set: /resetclock remind remove 1 to %d removes one, /resetclock remind remove all removes all."] =
    "Es sind %d Erinnerungen gesetzt: /resetclock remind remove 1 bis %d entfernt eine, /resetclock remind remove all entfernt alle.",
  ["There is no reminder %s. /resetclock remind lists them."] = "Es gibt keine Erinnerung %s. /resetclock remind zeigt alle.",
  ["No reminder is called \"%s\". /resetclock remind lists them."] = "Keine Erinnerung heißt „%s“. /resetclock remind zeigt alle.",
  ["Reminder sound on."] = "Ton für Erinnerungen an.", ["Reminder sound off."] = "Ton für Erinnerungen aus.",
  ["/resetclock remind wed 20:00 raid sets a reminder for a weekday (time and label are optional, up to 10), /resetclock remind lists them, /resetclock remind remove 2 removes one, /resetclock remind sound off mutes them."] =
    "/resetclock remind mi 20:00 Raid setzt eine Erinnerung für einen Wochentag (Uhrzeit und Name sind freiwillig, bis zu 10), /resetclock remind zeigt alle, /resetclock remind remove 2 entfernt eine, /resetclock remind sound off schaltet ihren Ton aus.",
  ["/resetclock timer 10m tea starts a timer with a label (up to 5 at once), /resetclock timer lists them, /resetclock cancel stops one (cancel 2, cancel tea or cancel all), /resetclock window opens the window."] =
    "/resetclock timer 10m Tee startet einen Timer mit Namen (bis zu 5 gleichzeitig), /resetclock timer zeigt alle, /resetclock cancel beendet einen (cancel 2, cancel Tee oder cancel all), /resetclock window öffnet das Fenster.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
