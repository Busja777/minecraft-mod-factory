local _, ns = ...

-- English text is the key itself; other languages override single keys.
--
-- Terms the game already has in the player's language come from the client itself, not from this file:
--   the level in the menu and the list (UNIT_LEVEL_TEMPLATE "Stufe %d") and the faction names
--   (FACTION_ALLIANCE, FACTION_HORDE), see ns.GameText in Core.lua, since 1.0. Character and realm
--   names come from the game as they are.
-- No GlobalStrings constant is spliced into a sentence: every game term here sits inside a sentence,
-- and the German sentence needs its own article and case. They are written as the German client
-- names them: Charakter/Charaktere (CHARACTER), Briefkasten (mailbox), Empfänger (recipient),
-- Realm (the German client keeps the English word), Schaltfläche (button).
-- The Send Mail tab is not named in German (its tab text is not a constant we could check); the
-- help says "beim Verschicken von Post" instead.
-- Slash commands and their words stay English: players type them as they are (/twinkpost,
-- /twinkpost forget, /tp). "Name-Realm" stays as written: it is the form the recipient box expects.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local T = {}

T.deDE = {
  ["Twink Post"] = "Twink Post",
  -- the button and the menu
  ["Click to pick one of your characters as the recipient."] = "Klicken, um einen deiner Charaktere als Empfänger zu wählen.",
  ["No other character known here yet. Log in once with each of your characters."] =
    "Hier ist noch kein anderer Charakter bekannt. Melde dich einmal mit jedem deiner Charaktere an.",
  -- /twinkpost
  ["Known characters: %d"] = "Bekannte Charaktere: %d",
  ["(this character)"] = "(dieser Charakter)",
  -- /twinkpost forget
  ["%s forgotten."] = "%s vergessen.",
  ["You cannot forget the character you are playing."] = "Den Charakter, den du gerade spielst, kannst du nicht vergessen.",
  ["Several characters are called %s. Use Name-Realm."] = "Mehrere Charaktere heißen %s. Gib Name-Realm an.",
  ["No character called %s."] = "Kein Charakter heißt %s.",
  -- favourites (1.2)
  ["Favourites come first. Mark one with /twinkpost fav Name."] = "Favoriten stehen ganz oben. Markiere einen mit /twinkpost fav Name.",
  ["/twinkpost fav Name marks or unmarks a favourite, /twinkpost unfav Name unmarks one. Favourites come first in the menu at the mailbox."] =
    "/twinkpost fav Name markiert einen Favoriten oder nimmt die Markierung zurück, /twinkpost unfav Name nimmt sie zurück. Favoriten stehen am Briefkasten ganz oben in der Auswahl.",
  ["%s is now a favourite and comes first in the menu at the mailbox."] = "%s ist jetzt ein Favorit und steht am Briefkasten ganz oben in der Auswahl.",
  ["%s is no longer a favourite."] = "%s ist kein Favorit mehr.",
  ["%s is already a favourite."] = "%s ist schon ein Favorit.",
  ["%s is not a favourite."] = "%s ist kein Favorit.",
  ["Favourites: %s"] = "Favoriten: %s",
  ["No favourites yet."] = "Noch keine Favoriten.",
  -- recently mailed (1.3)
  ["Recent"] = "Zuletzt angeschrieben",
  ["Then come the characters you mailed last."] = "Danach folgen die Charaktere, denen du zuletzt Post geschickt hast.",
  ["Recently mailed: %s"] = "Zuletzt angeschrieben: %s",
  ["You have not mailed any of your characters yet."] = "Du hast noch keinem deiner Charaktere Post geschickt.",
  ["The list of recent recipients is cleared."] = "Die Liste der zuletzt angeschriebenen Charaktere ist geleert.",
  ["/twinkpost recent lists the characters you mailed last, /twinkpost recent clear clears the list. They come right after the favourites in the menu at the mailbox."] =
    "/twinkpost recent zeigt die Charaktere, denen du zuletzt Post geschickt hast, /twinkpost recent clear leert die Liste. Sie stehen am Briefkasten direkt nach den Favoriten in der Auswahl.",
  -- help
  ["/twinkpost lists your characters, /twinkpost forget Name or Name-Realm removes one. At a mailbox, the button next to the recipient box on the Send Mail tab fills in one of them."] =
    "/twinkpost zeigt deine Charaktere, /twinkpost forget Name oder Name-Realm entfernt einen. Am Briefkasten trägt die Schaltfläche neben dem Empfängerfeld beim Verschicken von Post einen davon ein.",
}

local own = GetLocale and T[GetLocale()]
if own then
  for key, text in pairs(own) do rawset(L, key, text) end
end
