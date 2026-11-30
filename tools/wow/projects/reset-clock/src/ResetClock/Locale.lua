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
  ["/resetclock timer 10m tea starts a timer with a label (up to 5 at once), /resetclock timer lists them, /resetclock cancel stops one (cancel 2, cancel tea or cancel all), /resetclock window opens the window."] =
    "/resetclock timer 10m Tee startet einen Timer mit Namen (bis zu 5 gleichzeitig), /resetclock timer zeigt alle, /resetclock cancel beendet einen (cancel 2, cancel Tee oder cancel all), /resetclock window öffnet das Fenster.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
