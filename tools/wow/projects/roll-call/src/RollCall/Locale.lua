local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client itself, not from this file:
--   the roll lines are read with the client's own GlobalStrings (Core.lua ns.ROLL_TEXT: RANDOM_ROLL_RESULT,
--   since 1.0), so a German client's "würfelt. Ergebnis:" is understood. Player names come from the game.
-- No GlobalStrings constant is spliced into a sentence: every game term here sits inside a sentence, and
-- the German sentence needs its own article and case. They are written as the German client names them:
--   würfeln / Wurf (RANDOM_ROLL_RESULT "würfelt. Ergebnis"), Gewinner, Gleichstand, Sekunden.
-- The addon's name stays "Roll Call" (title and chat prefix), like the names of the other addons.
-- Slash commands and their words stay English: players type them as they are (/rollcall start,
-- /rollcall stop, /rollcall range, /rollcall tiebreak, /rolls, and the game's own /roll).
-- "Stechen" (1.3) is the German word for a tie-break round.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Roll Call"] = "Roll Call",
  -- the result
  ["Winner: %s with %d (%s)."] = "Gewinner: %s mit %d (%s).",
  ["Winner: %s with %d (%s, not 1-100)."] = "Gewinner: %s mit %d (%s, nicht 1-100).",
  ["Tie at %d: %s."] = "Gleichstand bei %d: %s.",
  ["No rolls were seen."] = "Es wurden keine Würfe gesehen.",
  ["No roll in the range %s was seen."] = "Es wurde kein Wurf im Bereich %s gesehen.",
  -- the window
  ["No roll call yet."] = "Noch keine Würfelrunde.",
  ["Collecting rolls: %d seconds left"] = "Würfe werden gesammelt: noch %d Sekunden",
  ["tie"] = "gleich",
  ["and %d more"] = "und %d weitere",
  ["Some lines could not be read here, rolls may be missing."] =
    "Einige Zeilen ließen sich hier nicht lesen, es können Würfe fehlen.",
  ["Orange ranges are not 1-100."] = "Orange Bereiche sind nicht 1-100.",
  ["Only rolls of %s count, orange ones cannot win."] = "Nur Würfe von %s zählen, orange können nicht gewinnen.",
  ["Only the first roll counts: %d more ignored."] = "Nur der erste Wurf zählt: %d weitere ignoriert.",
  ["Waiting for /roll ..."] = "Warte auf /roll ...",
  ["Stop"] = "Beenden",
  ["Start (%d s)"] = "Starten (%d s)",
  -- commands
  ["No roll call yet. Type /rollcall start to begin one."] =
    "Noch keine Würfelrunde. Mit /rollcall start beginnst du eine.",
  ["A roll call is already running. /rollcall stop ends it."] =
    "Es läuft schon eine Würfelrunde. /rollcall stop beendet sie.",
  ["Roll call started for %d seconds (between 5 and 120). Everyone can /roll now."] =
    "Würfelrunde für %d Sekunden gestartet (zwischen 5 und 120). Jetzt kann jeder mit /roll würfeln.",
  ["Roll call started for %d seconds. Everyone can /roll now."] =
    "Würfelrunde für %d Sekunden gestartet. Jetzt kann jeder mit /roll würfeln.",
  ["No roll call is running."] = "Es läuft keine Würfelrunde.",
  -- the range filter (1.2)
  ["Only rolls of %s count in this roll call (%s)."] = "In dieser Würfelrunde zählen nur Würfe von %s (%s).",
  ["From the next roll call on, only rolls of %s count (%s). /rollcall range off counts every range again."] =
    "Ab der nächsten Würfelrunde zählen nur Würfe von %s (%s). Mit /rollcall range off zählt wieder jeder Bereich.",
  ["Only rolls of %s count (%s). /rollcall range off counts every range again."] =
    "Es zählen nur Würfe von %s (%s). Mit /rollcall range off zählt wieder jeder Bereich.",
  ["Every range counts; ranges other than 1-100 are shown in orange."] =
    "Jeder Bereich zählt, Bereiche außer 1-100 werden orange angezeigt.",
  ["The range must look like 1-100: whole numbers from 0 to 1000000, the first lower than the second."] =
    "Der Bereich muss wie 1-100 aussehen: ganze Zahlen von 0 bis 1000000, die erste kleiner als die zweite.",
  -- the tie-break (1.3)
  ["Tie-break winner: %s with %d (%s)."] = "Gewinner des Stechens: %s mit %d (%s).",
  ["Tie-break winner: %s with %d (%s, not 1-100)."] = "Gewinner des Stechens: %s mit %d (%s, nicht 1-100).",
  ["Tie again at %d: %s."] = "Wieder Gleichstand bei %d: %s.",
  ["None of the tied players rolled: %s."] = "Keiner der Spieler mit Gleichstand hat gewürfelt: %s.",
  ["Tie-break: only %s can win, other rolls do not count."] = "Stechen: nur %s können gewinnen, andere Würfe zählen nicht.",
  ["/rollcall tiebreak lets only %s roll again."] = "Mit /rollcall tiebreak würfeln nur %s noch einmal.",
  ["The last roll call did not end in a tie, there is nothing to break."] =
    "Die letzte Würfelrunde endete nicht mit einem Gleichstand, es gibt kein Stechen.",
  ["Tie-break started for %d seconds (between 5 and 120). Only %s can win."] =
    "Stechen für %d Sekunden gestartet (zwischen 5 und 120). Nur %s können gewinnen.",
  ["Tie-break started for %d seconds. Only %s can win."] =
    "Stechen für %d Sekunden gestartet. Nur %s können gewinnen.",
  -- help
  ["/rollcall start 30 collects rolls for 30 seconds (5 to 120), /rollcall stop ends it early, /rollcall shows the last result."] =
    "/rollcall start 30 sammelt 30 Sekunden lang Würfe (5 bis 120), /rollcall stop beendet die Runde vorzeitig, /rollcall zeigt das letzte Ergebnis.",
  ["/rollcall start 30 1-100 counts only rolls of 1-100, /rollcall range 1-100 keeps that for every roll call, /rollcall range off counts every range again."] =
    "/rollcall start 30 1-100 zählt nur Würfe von 1-100, /rollcall range 1-100 behält das für jede Würfelrunde bei, /rollcall range off zählt wieder jeden Bereich.",
  ["After a tie, /rollcall tiebreak 20 lets only the tied players roll again for 20 seconds."] =
    "Nach einem Gleichstand lässt /rollcall tiebreak 20 nur die Spieler mit Gleichstand 20 Sekunden lang erneut würfeln.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
