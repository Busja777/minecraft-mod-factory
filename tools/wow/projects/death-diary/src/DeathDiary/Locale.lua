local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client's own GlobalStrings,
-- not from this file (ns.GameText, each with the English word as fallback for a client without it):
--   column headings of the window (UI.lua): ZONE (Zone), LEVEL (Level);
--   the row for deaths without a level: UNKNOWN (Unknown).
--   Zone and sub-zone names come from the game (GetRealZoneText, GetSubZoneText), in the client's
--   language at the time of the death.
-- No GlobalStrings constant is spliced into a sentence: the German sentence needs its own article
-- and case. Game terms inside sentences are written as the German client names them: Stufe (level),
-- Zone, Tode (deaths, DEATHS), Charakter, Chat.
-- Dates are written the German way: 20.11. 18:00.
-- Slash commands and their words stay English: players type them as they are (/dd quiet on,
-- /dd reset confirm, /dd note clear, /dd stats all).
-- 1.2: the player's own note on a death is "deine eigene Notiz" / "Notiz zu deinem letzten Tod"; the line in
-- chat after a death stays "Notiz im Chat". The note itself is kept as typed, in any language, and quoted
-- the German way: „...“. <text> in a command reads <Text>.
-- 1.3: statistics are "Statistik", the most deadly zone is "tödlichste Zone", percent is written "42 %",
-- the account is "Account" as in the German client.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Death Diary"] = "Death Diary",
  ["Unknown zone"] = "Unbekannte Zone", ["unknown level"] = "Stufe unbekannt", ["unknown time"] = "Zeit unbekannt",
  ["level %d"] = "Stufe %d", ["Levels %d-%d: %d"] = "Stufe %d-%d: %d", ["unknown level: %d"] = "Stufe unbekannt: %d",
  ["%b %d %H:%M"] = "%d.%m. %H:%M",
  ["%s, %s"] = "%s, %s", ["%s: %s, %s"] = "%s: %s, %s", ["%s (%d)"] = "%s (%d)", ["%d-%d"] = "%d-%d",
  ["No deaths noted for this character yet."] = "Für diesen Charakter sind noch keine Tode notiert.",
  ["Deaths noted for this character: %d."] = "Notierte Tode dieses Charakters: %d.",
  ["Top zones: "] = "Häufigste Zonen: ", ["By level: "] = "Nach Stufe: ",
  ["Death %d noted: %s, %s."] = "Tod %d notiert: %s, %s.",
  ["%d other zones"] = "%d weitere Zonen", ["Deaths: %d"] = "Tode: %d", ["Last: "] = "Zuletzt: ",
  ["Your last %d deaths, newest first:"] = "Deine letzten %d Tode, neueste zuerst:",
  ["Use /dd quiet on or /dd quiet off."] = "Nutze /dd quiet on oder /dd quiet off.",
  ["No note in chat after a death."] = "Keine Notiz im Chat nach einem Tod.",
  ["A note in chat after each death."] = "Eine Notiz im Chat nach jedem Tod.",
  ["This clears all %d deaths of this character. Type /dd reset confirm to do it."] =
    "Damit löschst du alle %d Tode dieses Charakters. Gib /dd reset confirm ein, um es zu tun.",
  ["The diary of this character is empty now."] = "Das Tagebuch dieses Charakters ist jetzt leer.",
  ["/dd last lists your last 10 deaths, /dd window opens the window, /dd quiet on or off switches the note after a death, /dd reset confirm clears this character's diary."] =
    "/dd last zeigt deine letzten 10 Tode, /dd window öffnet das Fenster, /dd quiet on oder off schaltet die Notiz nach einem Tod aus oder ein, /dd reset confirm leert das Tagebuch dieses Charakters.",
  -- 1.2: your own note on a death
  ["%s - \"%s\""] = "%s – „%s“",
  ["/dd note <text> adds your own note to your last death, /dd notes lists your deaths with a note, /dd note clear removes the note."] =
    "/dd note <Text> schreibt deine eigene Notiz zu deinem letzten Tod, /dd notes zeigt deine Tode mit Notiz, /dd note clear entfernt die Notiz.",
  ["Note on your last death: %s"] = "Notiz zu deinem letzten Tod: %s",
  ["Note saved on your last death: %s"] = "Notiz zu deinem letzten Tod gespeichert: %s",
  ["The note on your last death is removed."] = "Die Notiz zu deinem letzten Tod ist entfernt.",
  ["Your last death has no note yet. Type /dd note and your text, for example /dd note pulled two packs."] =
    "Dein letzter Tod hat noch keine Notiz. Gib /dd note und deinen Text ein, zum Beispiel /dd note zwei Gruppen gezogen.",
  ["None of your deaths has a note yet. /dd note <text> adds one to your last death."] =
    "Noch keiner deiner Tode hat eine Notiz. /dd note <Text> fügt deinem letzten Tod eine hinzu.",
  ["Your last %d deaths with a note, newest first (%d in all):"] = "Deine letzten %d Tode mit Notiz, neueste zuerst (insgesamt %d):",
  -- 1.3: statistics per character
  ["/dd stats shows the statistics of this character, /dd stats all one line for each character of your account."] =
    "/dd stats zeigt die Statistik dieses Charakters, /dd stats all eine Zeile für jeden Charakter deines Accounts.",
  ["Use /dd stats or /dd stats all."] = "Nutze /dd stats oder /dd stats all.",
  ["Deaths of this character: %d, %d of them in the last 7 days."] = "Tode dieses Charakters: %d, davon %d in den letzten 7 Tagen.",
  ["Most deadly zone: %s, %d of %d deaths (%d%%)."] = "Tödlichste Zone: %s, %d von %d Toden (%d %%).",
  ["Most deadly levels: %d-%d, %d of %d deaths (%d%%)."] = "Tödlichste Stufen: %d-%d, %d von %d Toden (%d %%).",
  ["Noted from %s to %s."] = "Notiert vom %s bis %s.",
  ["%s: no deaths noted."] = "%s: keine Tode notiert.",
  ["%s: %d deaths, %d in the last 7 days, most deadly zone %s (%d)."] =
    "%s: %d Tode, %d in den letzten 7 Tagen, tödlichste Zone %s (%d).",
  ["%s: %d deaths, most deadly zone %s (%d)."] = "%s: %d Tode, tödlichste Zone %s (%d).",
  ["No deaths noted on this account yet."] = "Auf diesem Account sind noch keine Tode notiert.",
  ["All characters: %d deaths, %d of them in the last 7 days."] = "Alle Charaktere: %d Tode, davon %d in den letzten 7 Tagen.",
  ["All characters: %d deaths."] = "Alle Charaktere: %d Tode.",
  ["%d more characters."] = "%d weitere Charaktere.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
