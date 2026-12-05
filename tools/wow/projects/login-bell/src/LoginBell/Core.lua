local _, ns = ...

-- Pure decisions: no frames, no events. Everything here runs outside the game in the tests.
--
-- state = { quietUntil = seconds, last = { [key] = seconds of the last bell }, lastSound = seconds }
-- key = "char:<name-realm in lower case>" for a character, "bn:<account id>" for a Battle.net friend.

ns.QUIET = 15       -- seconds without a bell after login or a reload, while the game fills its lists
ns.COOLDOWN = 300   -- seconds before the same person rings again (a disconnect and reconnect)
ns.SOUND_GAP = 2    -- seconds between two sounds when several people come online at once

-- The game's SOUNDKIT names, tried in this order: the Battle.net friend toast, then the whisper sound.
ns.SOUND_KITS = { "UI_BNET_TOAST", "TELL_MESSAGE" }

-- 1.2: the louder bell for a favourite (the ready check, then the raid warning), the normal bell otherwise.
ns.FAV_SOUND_KITS = { "READY_CHECK", "RAID_WARNING" }

ns.FAV_MAX = 50     -- names on the favourites list
ns.FAV_LENGTH = 60  -- characters of one favourite (a name with its realm, or a Battle.net name)

-- only (1.2): only favourites ring; everyone else stays quiet.
-- quietFav (1.3): favourites still ring during the quiet hours; off by default, so quiet hours are quiet.
ns.DEFAULTS = { sound = true, friends = true, guild = true, only = false, quietFav = false }

-- The system message the game shows when a friend or guild member logs in, as a GlobalStrings
-- constant (in the player's language) with the English text as fallback.
ns.ONLINE_TEXT = { "ERR_FRIEND_ONLINE_SS", "|Hplayer:%s|h[%s]|h has come online." }

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A text the game has in the player's language (a GlobalStrings constant); the English one otherwise.
function ns.GameText(global, english)
  local text = _G[global]
  if type(text) ~= "string" or text == "" or ns.IsSecret(text) then return english end
  return text
end

-- A format string of the game ("%s has come online.", also "%1$s") as an anchored Lua pattern.
function ns.FormatPattern(fmt)
  local s = fmt:gsub("%%%d*%$?s", "\1"):gsub("%%%d*%$?d", "\2")
  s = s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  s = s:gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
  return "^" .. s .. "$"
end

function ns.OnlinePattern()
  return ns.FormatPattern(ns.GameText(ns.ONLINE_TEXT[1], ns.ONLINE_TEXT[2]))
end

-- The player named in an online message: the full name from the link and the name shown in
-- brackets. nil for every other line and for secret text.
function ns.ParseOnline(text, pattern)
  if type(text) ~= "string" or ns.IsSecret(text) then return nil end
  local full, shown = text:match(pattern)
  if not full or full == "" or full:find("|", 1, true) then return nil end
  if not shown or shown == "" then shown = full end
  return full, shown
end

-- "Ohm-Argent Dawn" -> "ohm-argentdawn": case and spaces do not matter when names are compared.
function ns.NameKey(name)
  if type(name) ~= "string" then return nil end
  return (name:lower():gsub("[%s']", ""))
end

-- Two character names are the same person. A name without a realm matches the same name on any realm.
function ns.SameName(a, b)
  a, b = ns.NameKey(a), ns.NameKey(b)
  if not a or not b or a == "" or b == "" then return false end
  if a == b then return true end
  local shortA, realmA = a:match("^([^%-]+)%-?(.*)$")
  local shortB, realmB = b:match("^([^%-]+)%-?(.*)$")
  if shortA ~= shortB then return false end
  if realmA == "" or realmB == "" then return true end
  -- "Azjol-Nerub" as typed and "AzjolNerub" as the game writes it in a name.
  return (realmA:gsub("%-", "")) == (realmB:gsub("%-", ""))
end

-- "friend" when the name is on the friend list, otherwise "guild" while the player is in a guild.
-- The game only announces friends and guild members, so a name on neither list is a friend whose
-- entry the list has not loaded yet.
function ns.KindOf(name, friendNames, inGuild)
  for _, friend in ipairs(friendNames or {}) do
    if ns.SameName(name, friend) then return "friend" end
  end
  if inGuild then return "guild" end
  return "friend"
end

-- The name of a Battle.net friend from C_BattleNet.GetAccountInfoByID: the account name the
-- friends list shows, or the BattleTag without its number. nil when nothing usable is there.
function ns.BNetName(info)
  if type(info) ~= "table" then return nil end
  local name = info.accountName
  if type(name) == "string" and not ns.IsSecret(name) and name ~= "" then return name end
  local tag = info.battleTag
  if type(tag) == "string" and not ns.IsSecret(tag) and tag ~= "" then
    return tag:match("^([^#]+)") or tag
  end
  return nil
end

-- Fills in what is missing and keeps what the player chose.
function ns.Settings(settings)
  if type(settings) ~= "table" then settings = {} end
  for key, value in pairs(ns.DEFAULTS) do
    if type(settings[key]) ~= "boolean" then settings[key] = value end
  end
  return settings
end

-- The word after /lb sound (friends, guild): "on", "off" or nothing to switch. nil for anything else.
function ns.Switch(word, current)
  word = (word or ""):lower()
  if word == "" then return not current end
  if word == "on" then return true end
  if word == "off" then return false end
  return nil
end

function ns.NewState()
  return { quietUntil = 0, last = {}, lastSound = nil }
end

-- No bell until now + seconds. A later start never shortens a quiet time already running.
function ns.Quiet(state, now, seconds)
  local untilAt = now + (seconds or ns.QUIET)
  if untilAt > state.quietUntil then state.quietUntil = untilAt end
end

-- Forgets people whose cooldown is over, so the table stays small in a big guild.
function ns.Prune(state, now)
  for key, at in pairs(state.last) do
    if now - at >= ns.COOLDOWN then state.last[key] = nil end
  end
end

-- What happens when kind ("friend" or "guild") with key comes online at now; favourite is true for
-- a name on the favourites list; hushed (1.3) is true while the player's quiet hours run.
-- → "quiet" (startup), "off" (switched off), "cooldown" (rang a moment ago) or "ring";
--   with "ring" the second value says whether to play the sound.
-- A favourite rings even when its part (friends, guild) is switched off: the player chose that name.
-- With "only" on, nobody else rings. A favourite's louder sound is not held back by a normal bell
-- a moment before, only by another favourite's.
-- During quiet hours the line still appears but no sound plays (a favourite's only with quietFav on);
-- a held-back sound does not count as played, so it holds back no other sound.
function ns.Decide(state, settings, kind, key, now, favourite, hushed)
  if now < state.quietUntil then return "quiet" end
  if not favourite then
    if settings.only then return "off" end
    if kind == "guild" and not settings.guild then return "off" end
    if kind ~= "guild" and not settings.friends then return "off" end
  end
  local last = state.last[key]
  if last and now - last < ns.COOLDOWN then return "cooldown" end
  ns.Prune(state, now)
  state.last[key] = now
  local sound
  if hushed and not (favourite and settings.quietFav) then
    sound = false
  elseif favourite then
    sound = settings.sound and (not state.lastFavSound or now - state.lastFavSound >= ns.SOUND_GAP) or false
    if sound then state.lastFavSound = now end
  else
    sound = settings.sound and (not state.lastSound or now - state.lastSound >= ns.SOUND_GAP) or false
  end
  if sound then state.lastSound = now end
  return "ring", sound
end

-- The sound id from the game's SOUNDKIT table: the first of names (default SOUND_KITS) this client
-- knows, or nil.
function ns.SoundId(kit, names)
  if type(kit) ~= "table" then return nil end
  for _, name in ipairs(names or ns.SOUND_KITS) do
    local id = kit[name]
    if type(id) == "number" then return id end
  end
  return nil
end

-- The favourite bell: the louder sound, or the normal bell on a client without it.
function ns.FavSoundId(kit)
  return ns.SoundId(kit, ns.FAV_SOUND_KITS) or ns.SoundId(kit)
end

-- "Sound: on, friends: on, guild: off, favourites: 2, only favourites: off."
function ns.StatusText(settings, favourites)
  local L = ns.L
  local function word(v) return v and L["on"] or L["off"] end
  return string.format(L["Sound: %s, friends: %s, guild: %s, favourites: %d, only favourites: %s."],
    word(settings.sound), word(settings.friends), word(settings.guild), ns.CountFavorites(favourites), word(settings.only))
end

-- Favourites (1.2) ---------------------------------------------------------------------------------------
--
-- db.favorites = { "Ohm", "Lia-Silvermoon", "Mira", ... }: the names as the player typed them, in the
-- order they were added. A name without a realm matches that name on every realm.

-- The saved list; a new one when there is none. Nothing already saved is thrown away.
function ns.Favorites(list)
  if type(list) ~= "table" then return {} end
  return list
end

local function isName(value)
  return type(value) == "string" and not ns.IsSecret(value) and value ~= ""
end

function ns.CountFavorites(list)
  local n = 0
  for _, name in ipairs(list or {}) do
    if isName(name) then n = n + 1 end
  end
  return n
end

-- The name the player typed, cleaned up: no spaces around it or around the "-" before the realm.
-- nil when it is no usable name (empty, too long, colour or link codes).
function ns.CleanName(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return nil end
  text = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s*%-%s*", "-", 1)
  if text == "" or text:len() > ns.FAV_LENGTH or text:find("|", 1, true) then return nil end
  if text:sub(1, 1) == "-" or text:sub(-1) == "-" then return nil end
  return text
end

-- Adds a name. → "added", "exists" (already there, spelled any way), "full" or "invalid"; and the name.
function ns.AddFavorite(list, text)
  local name = ns.CleanName(text)
  if not name then return "invalid" end
  local key = ns.NameKey(name)
  for _, have in ipairs(list) do
    if isName(have) and ns.NameKey(have) == key then return "exists", have end
  end
  if ns.CountFavorites(list) >= ns.FAV_MAX then return "full", name end
  list[#list + 1] = name
  return "added", name
end

-- Removes a name: the exact entry when there is one (case and spaces do not matter), otherwise every
-- entry for that person ("Ohm" removes "Ohm-Silvermoon"). → the removed names (empty when none).
function ns.RemoveFavorite(list, text)
  local name = ns.CleanName(text)
  local removed = {}
  if not name then return removed end
  local key = ns.NameKey(name)
  local exact = false
  for _, have in ipairs(list) do
    if isName(have) and ns.NameKey(have) == key then exact = true end
  end
  for i = #list, 1, -1 do
    local have = list[i]
    if isName(have) and (exact and ns.NameKey(have) == key or not exact and ns.SameName(have, name)) then
      table.insert(removed, 1, have)
      table.remove(list, i)
    end
  end
  return removed
end

-- One of the names (a character, a Battle.net name or BattleTag) is on the list.
function ns.IsFavorite(list, ...)
  if type(list) ~= "table" then return false end
  for i = 1, select("#", ...) do
    local candidate = select(i, ...)
    if isName(candidate) then
      for _, have in ipairs(list) do
        if isName(have) and ns.SameName(have, candidate) then return true end
      end
    end
  end
  return false
end

-- A name from the game with its realm: the game leaves the realm out for people on your own realm.
function ns.FullName(name, realm)
  if not isName(name) then return nil end
  if name:find("-", 1, true) or not isName(realm) then return name end
  return name .. "-" .. realm
end

-- The names a Battle.net friend can be a favourite by: the account name, the BattleTag with and
-- without its number, and the character they play when the game already knows it.
function ns.BNetCandidates(info)
  local out = {}
  if type(info) ~= "table" then return out end
  local name = ns.BNetName(info)
  if name then out[#out + 1] = name end
  local tag = info.battleTag
  if isName(tag) then out[#out + 1] = tag end
  local game = info.gameAccountInfo
  if type(game) == "table" and isName(game.characterName) then
    out[#out + 1] = ns.FullName(game.characterName, game.realmName)
  end
  return out
end

-- Quiet hours (1.3) ------------------------------------------------------------------------------------
--
-- db.quiet = { start = minute of the day, stop = minute of the day } in the player's local time (the
-- computer clock), 0 to 1439; nil when none are set. The start minute is quiet, the end minute is not:
-- 23:00-07:00 is quiet from 23:00 up to 06:59 and rings again at 07:00. A range may cross midnight.

ns.DAY = 1440 -- minutes

local function isMinute(value)
  return type(value) == "number" and not ns.IsSecret(value) and value >= 0 and value < ns.DAY and value == math.floor(value)
end

-- The saved quiet hours, or nil when there are none or they are broken.
function ns.QuietHours(value)
  if type(value) ~= "table" or not isMinute(value.start) or not isMinute(value.stop) or value.start == value.stop then
    return nil
  end
  return value
end

-- "7", "07", "7:30", "07:30", "7.30" -> minute of the day. "24" and "24:00" are midnight. nil otherwise.
function ns.ParseClock(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return nil end
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  local h, m = text:match("^(%d%d?)$"), "0"
  if not h then h, m = text:match("^(%d%d?)[:%.](%d%d)$") end
  if not h then return nil end
  h, m = tonumber(h), tonumber(m)
  if m > 59 or h > 24 or (h == 24 and m > 0) then return nil end
  return (h * 60 + m) % ns.DAY
end

-- "23:00-07:00", "7-9", "22 - 6:30" (also with an en dash) -> start, stop.
-- nil, "format" for anything else; nil, "same", minute when start and end are the same time.
function ns.ParseQuiet(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return nil, "format" end
  text = text:gsub("\226\128\147", "-"):gsub("\226\128\148", "-")
  local a, b = text:match("^%s*([^%-]+)%-([^%-]+)$")
  local start, stop = ns.ParseClock(a), ns.ParseClock(b)
  if not start or not stop then return nil, "format" end
  if start == stop then return nil, "same", start end
  return start, stop
end

-- The minute of the day lies in the quiet hours (start included, end not).
function ns.InQuiet(quiet, minute)
  quiet = ns.QuietHours(quiet)
  if not quiet or not isMinute(minute) then return false end
  if quiet.start < quiet.stop then return minute >= quiet.start and minute < quiet.stop end
  return minute >= quiet.start or minute < quiet.stop -- crosses midnight
end

-- The minute of the day from a date("*t") table; nil when it is not usable.
function ns.MinuteOf(t)
  if type(t) ~= "table" or ns.IsSecret(t) then return nil end
  local h, m = t.hour, t.min
  if type(h) ~= "number" or type(m) ~= "number" or ns.IsSecret(h) or ns.IsSecret(m) then return nil end
  local minute = h * 60 + m
  if not isMinute(minute) then return nil end
  return minute
end

-- 420 -> "07:00".
function ns.ClockText(minute)
  return string.format("%02d:%02d", math.floor(minute / 60), minute % 60)
end
