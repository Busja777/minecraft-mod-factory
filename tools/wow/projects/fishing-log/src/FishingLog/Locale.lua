local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client itself, not from this file
-- (each with the English word as fallback for a client without it):
--   UNKNOWN (Unknown): the zone of a catch the game named no zone for (Core.lua ns.ZoneLabel). The
--   saved key stays "Unknown", only the text on screen comes from the client.
--   Zone names come from the game (GetRealZoneText), in the client's language.
-- No GlobalStrings constant is spliced into a sentence: the German sentence needs its own article
-- and case. Game terms inside sentences are written as the German client names them: Angeln (fishing,
-- PROFESSIONS_FISHING), Gegenstände (items, ITEMS), Zone (ZONE), Sitzung (session).
-- The rate keeps its "–" while there is none, the top zones their "Dornogal 4".
-- Slash commands and their words stay English: players type them as they are (/fl zones, /fl reset).
-- 1.2: item names of the catches come from the game (GetLootSlotInfo, C_Item.GetItemNameByID), in the
-- client's language. "Art" for kind (Fischart, but the list also holds everything else fished up),
-- geangelt for fished up.
-- 1.3: Rekord (record), "bisher" for the earlier best, Account as the German client says it.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Fishing Log"] = "Fishing Log",
  ["No catches yet this session."] = "In dieser Sitzung noch keine Fänge.",
  ["This session: %d catches, %d items, %s per hour."] = "Diese Sitzung: %d Fänge, %d Gegenstände, %s pro Stunde.",
  ["Top zones: %s."] = "Häufigste Zonen: %s.",
  ["The rate shows after two catches and five minutes of fishing."] =
    "Die Fänge pro Stunde erscheinen nach zwei Fängen und fünf Minuten Angeln.",
  ["No catches recorded yet."] = "Noch keine Fänge notiert.",
  ["All-time catches per zone (%d catches, %d items):"] = "Alle bisherigen Fänge pro Zone (%d Fänge, %d Gegenstände):",
  ["  %s: %d catches, %d items"] = "  %s: %d Fänge, %d Gegenstände",
  ["Session started again."] = "Neue Sitzung gestartet.",
  -- 1.2: catches per kind
  ["Most caught: %s."] = "Am häufigsten gefangen: %s.",
  ["Nothing recorded per kind yet. Fishing Log counts what you fish up per kind since version 1.2."] =
    "Noch nichts nach Art notiert. Fishing Log zählt deine Fänge nach Art seit Version 1.2.",
  ["All-time catches per kind, most first (%d kinds):"] = "Alle bisherigen Fänge nach Art, die häufigsten zuerst (%d Arten):",
  ["/fl shows this session, /fl zones lists all catches per zone, /fl fish lists them per kind, /fl records shows your records, /fl reset starts a new session."] =
    "/fl zeigt diese Sitzung, /fl zones listet alle Fänge pro Zone auf, /fl fish listet sie nach Art auf, /fl records zeigt deine Rekorde, /fl reset startet eine neue Sitzung.",
  -- 1.3: records
  ["New record: %d catches per hour (was %d)."] = "Neuer Rekord: %d Fänge pro Stunde (bisher %d).",
  ["New record: %d catches in one session (was %d)."] = "Neuer Rekord: %d Fänge in einer Sitzung (bisher %d).",
  ["New record in %s: %d catches per hour (was %d)."] = "Neuer Rekord in %s: %d Fänge pro Stunde (bisher %d).",
  ["New record in %s: %d catches in one session (was %d)."] = "Neuer Rekord in %s: %d Fänge in einer Sitzung (bisher %d).",
  ["No records yet. Fishing Log keeps your records since version 1.3."] =
    "Noch keine Rekorde. Fishing Log notiert deine Rekorde seit Version 1.3.",
  ["Your records (all characters on this account):"] = "Deine Rekorde (alle Charaktere dieses Accounts):",
  ["  Catches per hour: %s"] = "  Fänge pro Stunde: %s",
  ["  Catches in one session: %d"] = "  Fänge in einer Sitzung: %d",
  ["Best per zone:"] = "Bestwerte pro Zone:",
  ["  %s: %s per hour, %d in one session"] = "  %s: %s pro Stunde, %d in einer Sitzung",
  ["Catches per hour count as a record after five catches and 15 minutes in one session."] =
    "Fänge pro Stunde zählen als Rekord nach fünf Fängen und 15 Minuten in einer Sitzung.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
