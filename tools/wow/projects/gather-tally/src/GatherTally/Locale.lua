local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client itself, not from this file:
--   item names and links (loot window, tooltip, /gt).
-- No GlobalStrings constant is used: the game has no word for "Herbs" and "Ores" as this addon counts
-- them. Its item subclass names are singular in English ("Herb") and lump ore with stone
-- ("Metal & Stone"), so the two kinds are this addon's own words. In German they are written as the
-- German client names the items: Kräuter (its subclass name for herbs), Erze (ores).
-- Game terms inside sentences: Sitzung (session), Anzeige (display); "pro Stunde" and "/Std." for
-- per hour. The "x4" after an item stays as it is: the German client writes stack counts the same way.
-- 1.2: Ziel (goal), erreicht (reached), geschafft (done on the display). "[Gegenstand]" in the help
-- stands for the shift-clicked item; "off" stays English because it is typed.
-- 1.3: Wert (value), Händlerpreis (vendor price: the German client says Händler for merchants),
-- dein Preis (your price), Auktionshaus. Money is shown with the client's coin icons; the plain
-- fallback and the typed prices keep g, s and c, so what is shown is what can be typed.
-- Slash commands and their words stay English: players type them as they are (/gt reset, /gt hide).
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Gather Tally"] = "Gather Tally",
  ["Herbs"] = "Kräuter", ["Ores"] = "Erze",
  ["%s: none yet"] = "%s: noch keine",
  ["%s: %d (%d per hour)"] = "%s: %d (%d pro Stunde)",
  ["%s: %d (per hour after 5 minutes)"] = "%s: %d (pro Stunde nach 5 Minuten)",
  ["%s %d  |cff9d9d9d%d/h|r"] = "%s %d  |cff9d9d9d%d/Std.|r",
  ["%s %d"] = "%s %d", ["%s x%d"] = "%s x%d",
  ["Most gathered:"] = "Am meisten gesammelt:",
  ["Drag to move. /gt reset starts a new session."] = "Zum Verschieben ziehen. /gt reset startet eine neue Sitzung.",
  ["New session started."] = "Neue Sitzung gestartet.",
  ["The display is hidden. /gt show brings it back."] = "Die Anzeige ist ausgeblendet. /gt show holt sie zurück.",
  ["The display is shown while you have gathered something this session or have an open goal."] =
    "Die Anzeige erscheint, sobald du in dieser Sitzung etwas gesammelt oder ein offenes Ziel hast.",
  ["/gt reset starts a new session, /gt hide and /gt show hide or show the display, /gt goal sets a goal, /gt price sets your own price."] =
    "/gt reset startet eine neue Sitzung, /gt hide und /gt show blenden die Anzeige aus oder ein, /gt goal setzt ein Ziel, /gt price setzt deinen eigenen Preis.",
  ["/gt shows this session, /gt reset starts a new one, /gt hide and /gt show hide or show the display, /gt goal sets a goal, /gt price sets your own price."] =
    "/gt zeigt diese Sitzung, /gt reset startet eine neue, /gt hide und /gt show blenden die Anzeige aus oder ein, /gt goal setzt ein Ziel, /gt price setzt deinen eigenen Preis.",
  -- 1.2: goals
  ["Goals:"] = "Ziele:",
  ["%s %d/%d"] = "%s %d/%d", ["%d/%d"] = "%d/%d",
  ["%s %d/%d (reached)"] = "%s %d/%d (erreicht)",
  ["%s %d/%d  |cff40ff40done|r"] = "%s %d/%d  |cff40ff40geschafft|r",
  ["Goal reached: %s"] = "Ziel erreicht: %s",
  ["New goal: %s. Everything you loot from now on counts, on any of your characters."] =
    "Neues Ziel: %s. Alles, was du ab jetzt plünderst, zählt mit, auch auf deinen anderen Charakteren.",
  ["Goal changed: %s"] = "Ziel geändert: %s",
  ["Goal removed: %s"] = "Ziel entfernt: %s",
  ["There is no goal for this item."] = "Für diesen Gegenstand gibt es kein Ziel.",
  ["All goals removed (%d)."] = "Alle Ziele entfernt (%d).",
  ["You already have %d goals. /gt goal [item] off removes one."] =
    "Du hast schon %d Ziele. /gt goal [Gegenstand] off entfernt eins.",
  ["The amount is a whole number from 1 to %d, or off."] = "Die Menge ist eine ganze Zahl von 1 bis %d, oder off.",
  ["Only herbs and ores can be goals: Gather Tally counts nothing else."] =
    "Nur Kräuter und Erze können Ziele sein: Gather Tally zählt nichts anderes.",
  ["Gather Tally does not know this item. Shift-click it into chat, or gather it once first."] =
    "Gather Tally kennt diesen Gegenstand nicht. Füg ihn per Shift-Klick in den Chat ein oder sammle ihn erst einmal.",
  ["No goals yet. /gt goal, then shift-click a herb or ore into chat and add the amount, for example 200."] =
    "Noch keine Ziele. Tippe /gt goal, füg ein Kraut oder Erz per Shift-Klick in den Chat ein und häng die Menge an, zum Beispiel 200.",
  ["/gt goal [item] 200 sets a goal, /gt goal [item] off removes it, /gt goals lists them, /gt goals clear removes all."] =
    "/gt goal [Gegenstand] 200 setzt ein Ziel, /gt goal [Gegenstand] off entfernt es, /gt goals listet sie auf, /gt goals clear entfernt alle.",
  -- 1.3: value in gold
  ["%dg"] = "%dg", ["%ds"] = "%ds", ["%dc"] = "%dc",
  ["Value: %s (%s per hour)"] = "Wert: %s (%s pro Stunde)",
  ["Value: %s (per hour after 5 minutes)"] = "Wert: %s (pro Stunde nach 5 Minuten)",
  ["vendor prices"] = "Händlerpreise",
  ["your prices"] = "deine Preise",
  ["vendor prices %s, your prices %s"] = "Händlerpreise %s, deine Preise %s",
  ["%d without a price"] = "%d ohne Preis",
  ["Value"] = "Wert", ["Per hour"] = "Pro Stunde", ["after 5 minutes"] = "nach 5 Minuten",
  ["from vendor prices"] = "aus Händlerpreisen", ["from your prices"] = "aus deinen Preisen",
  ["Vendor price: what a merchant pays, not the auction house."] =
    "Händlerpreis: was ein Händler zahlt, nicht das Auktionshaus.",
  ["%s: %s"] = "%s: %s",
  ["Your prices (for one, they replace the vendor price):"] = "Deine Preise (für eins, sie ersetzen den Händlerpreis):",
  ["No own prices yet. Gather Tally uses vendor prices: what a merchant pays, not the auction house."] =
    "Noch keine eigenen Preise. Gather Tally nimmt Händlerpreise: was ein Händler zahlt, nicht das Auktionshaus.",
  ["/gt price [item] 12g 50s sets your own price for one, /gt price [item] off removes it, /gt prices lists them, /gt prices clear removes all."] =
    "/gt price [Gegenstand] 12g 50s setzt deinen eigenen Preis für eins, /gt price [Gegenstand] off entfernt ihn, /gt prices listet sie auf, /gt prices clear entfernt alle.",
  ["The price is gold, silver and copper, for example 12g 50s or 75s, or off."] =
    "Der Preis ist Gold, Silber und Kupfer, zum Beispiel 12g 50s oder 75s, oder off.",
  ["Your price for %s is removed, the vendor price counts again."] =
    "Dein Preis für %s ist entfernt, der Händlerpreis zählt wieder.",
  ["You have no own price for this item."] = "Für diesen Gegenstand hast du keinen eigenen Preis.",
  ["Only herbs and ores can have a price: Gather Tally counts nothing else."] =
    "Nur Kräuter und Erze können einen Preis haben: Gather Tally zählt nichts anderes.",
  ["Your price for %s: %s for one. It replaces the vendor price, on all your characters."] =
    "Dein Preis für %s: %s für eins. Er ersetzt den Händlerpreis, auf all deinen Charakteren.",
  ["All own prices removed (%d)."] = "Alle eigenen Preise entfernt (%d).",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
