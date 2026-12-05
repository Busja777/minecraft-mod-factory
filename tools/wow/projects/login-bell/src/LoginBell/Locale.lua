local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client itself, not from this file:
--   the online message in chat is read with the client's own GlobalStrings (Core.lua ns.ONLINE_TEXT:
--   ERR_FRIEND_ONLINE_SS, since 1.0), so a German client's "ist jetzt online." is understood as well.
--   Player names and Battle.net names come from the game.
-- No GlobalStrings constant is spliced into a line: the English lines would change with them
-- ("Guild Member", "Friends"). Game terms are written as the German client names them: Freund (FRIEND),
-- Freunde (FRIENDS), Gilde (GUILD), Gildenmitglied (LFG_LIST_GUILD_MEMBER), Sound (SOUND),
-- an / aus (SLASH_TEXTTOSPEECH_ON / SLASH_TEXTTOSPEECH_OFF).
-- Slash commands and their words stay English: players type them as they are (/lb sound off,
-- /lb friends, /lb guild on, /lb test, and since 1.2 /lb fav add Name, /lb only on).
-- "Favorit" / "Favoriten" as the German client names favourites (FAVORITE / FAVORITES).
-- 1.3: "Ruhezeit" for the quiet hours; the times are written as the player typed the command (23:00).
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Login Bell"] = "Login Bell",
  ["Friend online: %s"] = "Freund online: %s",
  ["Guild member online: %s"] = "Gildenmitglied online: %s",
  -- the settings
  ["on"] = "an", ["off"] = "aus",
  ["Sound: %s, friends: %s, guild: %s, favourites: %d, only favourites: %s."] = "Sound: %s, Freunde: %s, Gilde: %s, Favoriten: %d, nur Favoriten: %s.",
  -- help and the bell test
  ["/lb sound, /lb friends and /lb guild switch the sound, friends and guild members on or off (add on or off to set it), /lb test plays the bell."] =
    "/lb sound, /lb friends und /lb guild schalten den Sound, Freunde und Gildenmitglieder ein oder aus (mit on oder off dahinter legst du es fest), /lb test spielt die Glocke ab.",
  ["This is the bell."] = "So klingt die Glocke.",
  ["This is the bell. The sound is off, /lb sound switches it on."] =
    "So klingt die Glocke. Der Sound ist aus, /lb sound schaltet ihn ein.",
  -- 1.2: favourites
  ["Favourite online: %s"] = "Favorit online: %s",
  ["/lb fav add Name and /lb fav remove Name change your favourites, /lb fav lists them, /lb only on lets only favourites ring, /lb test fav plays their bell."] =
    "/lb fav add Name und /lb fav remove Name ändern deine Favoriten, /lb fav listet sie auf, mit /lb only on klingelt die Glocke nur für Favoriten, /lb test fav spielt ihre Glocke ab.",
  ["Only favourites ring, but your list is empty. /lb fav add Name adds one."] =
    "Nur Favoriten klingeln, aber deine Liste ist leer. /lb fav add Name fügt einen hinzu.",
  ["You have no favourites yet. /lb fav add Name adds one."] =
    "Du hast noch keine Favoriten. /lb fav add Name fügt einen hinzu.",
  ["Your favourites (%d): %s."] = "Deine Favoriten (%d): %s.",
  ["Added to your favourites: %s."] = "Zu deinen Favoriten hinzugefügt: %s.",
  ["%s is already a favourite."] = "%s ist schon ein Favorit.",
  ["Your favourites are full (%d names). /lb fav remove Name makes room."] =
    "Deine Favoritenliste ist voll (%d Namen). /lb fav remove Name schafft Platz.",
  ["/lb fav add needs a name, for example /lb fav add Ohm or, for one realm only, /lb fav add Ohm-Silvermoon."] =
    "/lb fav add braucht einen Namen, zum Beispiel /lb fav add Ohm oder, nur für einen Realm, /lb fav add Ohm-Silvermoon.",
  ["%s is not on your favourites."] = "%s ist nicht unter deinen Favoriten.",
  ["Removed from your favourites: %s."] = "Von deinen Favoriten entfernt: %s.",
  ["This is the favourite bell."] = "So klingt die Glocke für Favoriten.",
  ["This is the favourite bell. The sound is off, /lb sound switches it on."] =
    "So klingt die Glocke für Favoriten. Der Sound ist aus, /lb sound schaltet ihn ein.",
  -- 1.3: quiet hours
  ["/lb quiet 23:00-07:00 sets daily quiet hours without sound in your computer's time, /lb quiet off removes them, /lb quiet fav on lets favourites ring then."] =
    "/lb quiet 23:00-07:00 legt eine tägliche Ruhezeit ohne Sound fest (Uhrzeit deines Computers), /lb quiet off entfernt sie, mit /lb quiet fav on klingeln Favoriten trotzdem.",
  ["Quiet hours: %s to %s."] = "Ruhezeit: %s bis %s.",
  ["Quiet hours: %s to %s, active now."] = "Ruhezeit: %s bis %s, gerade aktiv.",
  ["Write quiet hours as start-end in your computer's time, for example /lb quiet 23:00-07:00 or /lb quiet 22-6. /lb quiet off removes them."] =
    "Gib die Ruhezeit als Beginn-Ende in der Uhrzeit deines Computers an, zum Beispiel /lb quiet 23:00-07:00 oder /lb quiet 22-6. /lb quiet off entfernt sie.",
  ["Favourites ring during quiet hours: %s."] = "Favoriten klingeln in der Ruhezeit: %s.",
  ["No quiet hours set. /lb quiet 23:00-07:00 sets them."] = "Keine Ruhezeit festgelegt. /lb quiet 23:00-07:00 legt eine fest.",
  ["Quiet hours removed. The bell rings at any time again."] = "Ruhezeit entfernt. Die Glocke klingelt wieder zu jeder Zeit.",
  ["Quiet hours set: %s to %s. The bell stays silent then, the chat line still appears."] =
    "Ruhezeit festgelegt: %s bis %s. Dann bleibt die Glocke stumm, die Zeile im Chat erscheint trotzdem.",
  ["Start and end are the same (%s). Quiet hours need two different times."] =
    "Beginn und Ende sind gleich (%s). Eine Ruhezeit braucht zwei verschiedene Uhrzeiten.",
  ["Quiet hours run now (%s to %s), but favourites still ring."] =
    "Gerade läuft die Ruhezeit (%s bis %s), aber Favoriten klingeln trotzdem.",
  ["Quiet hours run now (%s to %s): people coming online show in chat without this sound."] =
    "Gerade läuft die Ruhezeit (%s bis %s): Wer online kommt, erscheint ohne diesen Sound im Chat.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
