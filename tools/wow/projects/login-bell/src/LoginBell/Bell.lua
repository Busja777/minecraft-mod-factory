local _, ns = ...
local L = ns.L

-- Listens for people coming online and rings the bell:
--   friends and guild members: the game's system message "[Name] has come online." (CHAT_MSG_SYSTEM),
--     matched with the game's own text (ERR_FRIEND_ONLINE_SS), so it works in every client language;
--   Battle.net friends: BN_FRIEND_ACCOUNT_ONLINE.
-- After login and after a reload the game fills its lists; the bell stays quiet for ns.QUIET seconds.
-- 1.2: a favourite gets its own orange line, a louder bell and a notice in the middle of the screen.
-- 1.3: during the player's quiet hours (local computer time, date("*t")) the line appears without a sound.
-- No combat log. Anything the game hands out as a secret value is skipped.

ns.state = ns.NewState()

local pattern -- the online message as a Lua pattern, built on first use

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Login Bell"] .. ":|r " .. msg)
end

-- A value read from the game; nil when the function is missing, fails or the value is secret.
local function read(fn, ...)
  if not fn then return nil end
  local ok, a = pcall(fn, ...)
  if not ok or ns.IsSecret(a) then return nil end
  return a
end
ns.Read = read

local function now()
  return read(GetTime) or 0
end

-- The minute of the day on the player's computer clock; nil when the client gives none.
function ns.LocalMinute()
  return ns.MinuteOf(read(date, "*t"))
end

-- The quiet hours run right now.
function ns.QuietNow()
  if not ns.db or not ns.db.quiet then return false end
  local minute = ns.LocalMinute()
  if not minute then return false end
  return ns.InQuiet(ns.db.quiet, minute)
end

-- Plays the bell once (also the preview of /lb test); favourite: the louder favourite bell.
function ns.PlayBell(favourite)
  if not PlaySound then return end
  local id
  if favourite then id = ns.FavSoundId(SOUNDKIT) else id = ns.SoundId(SOUNDKIT) end
  -- "Master" so it is heard even with sound effects turned down.
  if id then pcall(PlaySound, id, "Master") end
end

-- The names on the character friend list.
function ns.FriendNames()
  local names = {}
  local list = C_FriendList
  if not list or not list.GetNumFriends or not list.GetFriendInfoByIndex then return names end
  local n = read(list.GetNumFriends)
  if type(n) ~= "number" then return names end
  for i = 1, n do
    local info = read(list.GetFriendInfoByIndex, i)
    local name = type(info) == "table" and info.name
    if type(name) == "string" and not ns.IsSecret(name) then names[#names + 1] = name end
  end
  return names
end

local function inGuild()
  return read(IsInGuild) and true or false
end

-- The realm of the player, as the game writes it in names.
local function ownRealm()
  return read(GetNormalizedRealmName) or read(GetRealmName)
end

ns.FAV_COLOR = { r = 1, g = 0.5, b = 0 }

-- A favourite in the middle of the screen, where raid warnings appear. Skipped when the client lacks it.
local function screenNotice(text)
  if RaidNotice_AddMessage and RaidWarningFrame then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ns.FAV_COLOR)
  end
end

-- Somebody came online: one chat line, and the sound unless it played a moment ago.
-- plain is the name without link codes, for the notice on screen.
function ns.Announce(kind, key, who, favourite, plain)
  if not ns.db then return end
  local result, sound = ns.Decide(ns.state, ns.db.settings, kind, key, now(), favourite, ns.QuietNow())
  if result ~= "ring" then return result end
  if sound then ns.PlayBell(favourite) end
  if favourite then
    ns.Print("|cffff8000" .. string.format(L["Favourite online: %s"], who) .. "|r")
    screenNotice(string.format(L["Favourite online: %s"], plain or who))
  elseif kind == "guild" then
    ns.Print(string.format(L["Guild member online: %s"], who))
  else
    ns.Print(string.format(L["Friend online: %s"], who))
  end
  return result
end

local function onSystem(text)
  if not ns.db or type(text) ~= "string" or ns.IsSecret(text) then return end
  pattern = pattern or ns.OnlinePattern()
  local full, shown = ns.ParseOnline(text, pattern)
  if not full then return end
  if ns.SameName(full, read(UnitName, "player")) then return end
  local kind = ns.KindOf(full, ns.FriendNames(), inGuild())
  -- The same clickable name the game shows.
  local who = "|Hplayer:" .. full .. "|h[" .. shown .. "]|h"
  local favourite = ns.IsFavorite(ns.db.favorites, ns.FullName(full, ownRealm()))
  ns.Announce(kind, "char:" .. ns.NameKey(full), who, favourite, shown)
end

local function onBNetOnline(friendId, isCompanionApp)
  -- Secret values are checked first: comparing one is an error in Midnight.
  if not ns.db or ns.IsSecret(friendId) or ns.IsSecret(isCompanionApp) or friendId == nil then return end
  if isCompanionApp == true then return end -- only in the mobile app, not playing
  local bn = C_BattleNet
  if not bn or not bn.GetAccountInfoByID then return end
  local info = read(bn.GetAccountInfoByID, friendId)
  local name = ns.BNetName(info)
  if not name then return end
  local favourite = ns.IsFavorite(ns.db.favorites, unpack(ns.BNetCandidates(info)))
  ns.Announce("friend", "bn:" .. tostring(friendId), name, favourite, name)
end

local function onLogin()
  LoginBellDB = LoginBellDB or {}
  local db = LoginBellDB
  db.version = 3 -- 1.3: quiet hours; 1.2: favourites; everything saved by 1.0 to 1.2 stays as it is
  db.settings = ns.Settings(db.settings)
  db.favorites = ns.Favorites(db.favorites)
  db.quiet = ns.QuietHours(db.quiet)
  ns.db = db
  ns.Quiet(ns.state, now())
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame

frame:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    onLogin()
  elseif event == "PLAYER_ENTERING_WORLD" then
    local isInitialLogin, isReloadingUi = ...
    if isInitialLogin == true or isReloadingUi == true then ns.Quiet(ns.state, now()) end
  elseif event == "CHAT_MSG_SYSTEM" then
    onSystem((...))
  elseif event == "BN_FRIEND_ACCOUNT_ONLINE" then
    onBNetOnline(...)
  end
end)

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "CHAT_MSG_SYSTEM", "BN_FRIEND_ACCOUNT_ONLINE" }) do
  pcall(frame.RegisterEvent, frame, event)
end
