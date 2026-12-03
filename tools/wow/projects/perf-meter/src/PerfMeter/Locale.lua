local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client itself, not from this file
-- (ns.GameText / ns.GameFormat, each with the English text as fallback, since 1.0):
--   tooltip lines: MAINMENUBAR_FPS_LABEL ("Framerate: %.0f fps"), MAINMENUBAR_LATENCY_LABEL
--   ("Latency:\n%.0f ms (home)\n%.0f ms (world)"), TOTAL_MEM_MB_ABBR / TOTAL_MEM_KB_ABBR ("AddOn Memory: ..."),
--   ADDON_MEM_MB_ABBR / ADDON_MEM_KB_ABBR ("(%.2f MB) %s"), the same lines as the game's own performance tooltip.
--   on the meter: ADDONS ("AddOns"), MILLISECONDS_ABBR ("ms").
-- Numbers keep the decimal point of 1.0 (31.2 MB): the game's own memory lines above write it the same way,
-- so the meter and the tooltip never mix two styles.
-- No GlobalStrings constant is spliced into a sentence here: every game term sits inside a sentence with its
-- own German article and case. They are written as the German client names them: Anzeige (the meter),
-- sperren/entsperren (LOCK "Sperren", UNLOCK_FRAME "Fenster entsperren"), Kampf (COMBAT "Kampf"),
-- Speicher (memory), FPS (frames per second), einblenden/ausblenden (show/hide).
-- Slash commands and their words stay English: players type them as they are (/perfmeter lock,
-- /perfmeter unlock, /perfmeter reset, /perfmeter lag 300, /perfmeter lag off, /pm).
-- 1.2: "Lag" stays as it is (German players say Lag), Latenz as the German client names latency,
-- Grenze for the player's limit.
-- 1.3: the top list says Speicher like the tooltip lines of 1.1; "top" stays English as a command word.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Perf Meter"] = "Perf Meter",
  -- the meter and its tooltip
  ["%d fps"] = "%d FPS",
  ["Memory scan: %d s ago."] = "Speichermessung: vor %d s.",
  ["Addon memory is measured outside of combat."] = "Der Speicher der Addons wird außerhalb des Kampfes gemessen.",
  ["Memory is not measured during combat."] = "Im Kampf wird kein Speicher gemessen.",
  ["Drag to move. /perfmeter lock keeps it in place."] = "Zum Verschieben ziehen. /perfmeter lock hält die Anzeige fest.",
  -- answers to commands
  ["The meter is locked."] = "Die Anzeige ist gesperrt.",
  ["The meter is unlocked. Drag it to move it."] = "Die Anzeige ist entsperrt. Zieh sie, um sie zu verschieben.",
  ["The meter is back at the top of the screen."] = "Die Anzeige ist wieder oben am Bildschirm.",
  ["/perfmeter shows or hides the meter, /perfmeter lock or unlock fixes or frees it, /perfmeter reset puts it back at the top."] =
    "/perfmeter blendet die Anzeige ein oder aus, /perfmeter lock oder unlock sperrt oder entsperrt sie, /perfmeter reset setzt sie wieder nach oben.",
  -- 1.2: lag warning
  ["Lag warning: latency at %d ms or more."] = "Lag-Warnung: Latenz ab %d ms.",
  ["Lag warning: your latency is %d ms, at or above your limit of %d ms."] =
    "Lag-Warnung: Deine Latenz liegt bei %d ms, deine Grenze ist %d ms.",
  ["The lag warning is on, at %d ms or more."] = "Die Lag-Warnung ist an, ab %d ms.",
  ["The lag warning is off. /perfmeter lag on turns it back on."] = "Die Lag-Warnung ist aus. /perfmeter lag on schaltet sie wieder ein.",
  ["The lag warning takes a number from %d to %d ms, for example /perfmeter lag 300."] =
    "Die Lag-Warnung braucht eine Zahl von %d bis %d ms, zum Beispiel /perfmeter lag 300.",
  ["/perfmeter lag 300 warns you in chat at 300 ms latency or more, /perfmeter lag off turns the warning off."] =
    "/perfmeter lag 300 warnt dich im Chat ab 300 ms Latenz, /perfmeter lag off schaltet die Warnung aus.",
  -- 1.3: top list in chat
  ["Addons using the most memory (%d of %d), measured %d s ago:"] =
    "Addons mit dem meisten Speicher (%d von %d), gemessen vor %d s:",
  ["All %d addons together: %s."] = "Alle %d Addons zusammen: %s.",
  ["No addon memory could be measured."] = "Der Speicher der Addons konnte nicht gemessen werden.",
  ["/perfmeter top takes a number from %d to %d, for example /perfmeter top 5."] =
    "/perfmeter top braucht eine Zahl von %d bis %d, zum Beispiel /perfmeter top 5.",
  ["/perfmeter top lists the 10 addons using the most memory in your chat, /perfmeter top 5 only five."] =
    "/perfmeter top zeigt dir im Chat die 10 Addons mit dem meisten Speicher, /perfmeter top 5 nur fünf.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
