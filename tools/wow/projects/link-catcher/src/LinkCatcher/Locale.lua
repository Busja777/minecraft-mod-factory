local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- No game words are needed from the client: the addon shows no channel, zone or item names of its own
-- (links and names inside chat lines are copied as the game wrote them).
-- No GlobalStrings constant is spliced into a sentence: the German sentence needs its own article
-- and case. Keys are written as on a German keyboard and in the German client's key bindings:
-- Strg (CTRL_KEY_TEXT "STRG"), Esc (KEY_ESCAPE "ESC"); Cmd stays Cmd on a Mac. Other terms as the
-- German client names them: Chat, Chatfenster (chat window), Link, Addons.
-- Slash commands and their words stay English: players type them as they are (/linkcatcher copy 50, /linkcatcher off).
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Link Catcher"] = "Link Catcher",
  ["Copy chat"] = "Chat kopieren", ["(name)"] = "(Name)",
  ["Press Ctrl+C (Cmd+C on a Mac) to copy, Escape to close."] = "Drücke Strg+C (Cmd+C am Mac) zum Kopieren, Esc zum Schließen.",
  ["%d hidden lines left out. "] = "%d verborgene Zeilen ausgelassen. ",
  ["This link is too old, it cannot be opened any more."] = "Dieser Link ist zu alt, er lässt sich nicht mehr öffnen.",
  ["The chat window cannot be read."] = "Das Chatfenster lässt sich nicht lesen.",
  ["There is nothing to copy."] = "Es gibt nichts zu kopieren.",
  ["Web links in chat are clickable."] = "Weblinks im Chat sind anklickbar.",
  ["Web links in chat stay plain text."] = "Weblinks im Chat bleiben einfacher Text.",
  ["Clickable links are off right now."] = "Anklickbare Links sind gerade ausgeschaltet.",
  ["This game version does not let addons change chat lines, so links stay plain text."] =
    "Diese Spielversion lässt Addons keine Chatzeilen ändern, deshalb bleiben Links einfacher Text.",
  ["/linkcatcher copy shows the last lines of your main chat window to copy (/linkcatcher copy 50 for 50 lines), /linkcatcher tab the whole chat tab you have open (/linkcatcher tab 2 for the second tab), /linkcatcher on and /linkcatcher off switch the clickable links on and off. Click a link in chat to copy it."] =
    "/linkcatcher copy zeigt die letzten Zeilen deines Hauptchatfensters zum Kopieren (/linkcatcher copy 50 für 50 Zeilen), /linkcatcher tab den ganzen Chat-Tab, den du offen hast (/linkcatcher tab 2 für den zweiten Tab), /linkcatcher on und /linkcatcher off schalten die anklickbaren Links ein und aus. Klicke auf einen Link im Chat, um ihn zu kopieren.",
  -- 1.2: whole chat tab. "Tab" as the German client calls the chat tabs.
  ["Copy tab"] = "Tab kopieren",
  ["Copy tab: %s"] = "Tab kopieren: %s",
  ["Chat tabs are numbered 1 to %d."] = "Chat-Tabs sind von 1 bis %d nummeriert.",
  ["Chat tab %d is not in use."] = "Chat-Tab %d wird nicht benutzt.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
