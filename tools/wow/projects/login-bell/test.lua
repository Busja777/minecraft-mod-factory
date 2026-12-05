-- Tests for Login Bell, run by tools/wow/client/run.lua.

-- The parts of the game the stand-in client lacks: the friend list, the guild flag, Battle.net
-- accounts, the online message, sounds and (1.2) the raid warning notice and the normalized realm.
local STAND_IN = { "C_FriendList", "IsInGuild", "C_BattleNet", "SOUNDKIT", "PlaySound", "ERR_FRIEND_ONLINE_SS",
  "RaidNotice_AddMessage", "RaidWarningFrame", "GetNormalizedRealmName" }
local SECRET = { secret = true }
local game

-- g = { friends = { "Ohm", ... }, guild = true, accounts = { [id] = { accountName = ..., battleTag = ... } } }
local function client(g)
  game = { friends = {}, guild = false, accounts = {}, sounds = {}, notices = {}, realm = "Silvermoon" }
  for k, v in pairs(g or {}) do game[k] = v end
  C_FriendList = {
    GetNumFriends = function() return #game.friends end,
    GetFriendInfoByIndex = function(i)
      local name = game.friends[i]
      if not name then return nil end
      return { name = name, connected = true }
    end,
  }
  IsInGuild = function() return game.guild end
  C_BattleNet = { GetAccountInfoByID = function(id) return game.accounts[id] end }
  SOUNDKIT = { UI_BNET_TOAST = 18019, TELL_MESSAGE = 3081, READY_CHECK = 8960 }
  PlaySound = function(id, channel) game.sounds[#game.sounds + 1] = { id = id, channel = channel } end
  ERR_FRIEND_ONLINE_SS = "|Hplayer:%s|h[%s]|h has come online."
  RaidWarningFrame = { name = "RaidWarningFrame" }
  RaidNotice_AddMessage = function(frame, text, color)
    game.notices[#game.notices + 1] = { frame = frame, text = text, color = color }
  end
  GetNormalizedRealmName = function() return game.realm end
end

-- The way the game starts: saved variables, login, the world. The startup quiet time is then waited out
-- unless opts.stay is set.
local function boot(wow, g, saved, opts)
  client(g)
  LoginBellDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "LoginBell")
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  if not (opts and opts.stay) then wow.clock = wow.clock + 20 end
  return ns
end

-- The game's system line when a player logs in.
local function online(wow, full, shown, later)
  wow.clock = wow.clock + (later or 0)
  wow.fire("CHAT_MSG_SYSTEM", string.format(ERR_FRIEND_ONLINE_SS, full, shown or full), "", "", "", "", "", "", 0, "", "", 0, 0)
end

local function bnet(wow, id, companion, later)
  wow.clock = wow.clock + (later or 0)
  wow.fire("BN_FRIEND_ACCOUNT_ONLINE", id, companion or false)
end

local function chatSince(wow, from)
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  return table.concat(out, "\n")
end
local function has(text, part) return text:find(part, 1, true) ~= nil end
local function lastChat(wow) return wow.chat[#wow.chat] or "" end
local P = "|cffffd100Login Bell:|r "

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow, { friends = { "Ohm" }, guild = true, accounts = { [7] = { accountName = "Mira", battleTag = "Mira#1234" } } })
  online(wow, "Ohm-Silvermoon", "Ohm")
  online(wow, "Grumbash-Silvermoon", "Grumbash")
  bnet(wow, 7)
  wow.slash("/lb")
  wow.slash("/lb sound")
  wow.slash("/lb friends off")
  wow.slash("/lb guild on")
  wow.slash("/lb test")
  wow.slash("/loginbell nonsense")
  wow.slash("/lb fav add Ohm")
  wow.slash("/lb fav")
  wow.slash("/lb only on")
  online(wow, "Ohm-Silvermoon", "Ohm", 400)
  wow.slash("/lb fav remove Ohm")
  wow.slash("/lb test fav")
  wow.slash("/lb quiet 23:00-07:00")
  wow.slash("/lb quiet")
  wow.slash("/lb quiet fav on")
  online(wow, "Lia-Silvermoon", "Lia", 400)
  wow.slash("/lb quiet nonsense")
  wow.slash("/lb quiet off")
  local allowed = { LoginBellDB = true, SLASH_LOGINBELL1 = true, SLASH_LOGINBELL2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("login creates the saved table with every switch on and keeps what was chosen", function(wow)
  local ns = boot(wow)
  eq(LoginBellDB.version, 3)
  eq(LoginBellDB.settings.quietFav, false, "1.3: favourites stay silent in quiet hours")
  eq(LoginBellDB.quiet, nil, "1.3: no quiet hours until the player sets them")
  eq(LoginBellDB.settings.sound, true)
  eq(LoginBellDB.settings.only, false, "1.2: everyone rings, as before")
  eq(#LoginBellDB.favorites, 0)
  eq(LoginBellDB.settings.friends, true)
  eq(LoginBellDB.settings.guild, true)
  eq(ns.db, LoginBellDB)
end)

test("saved settings survive a reload, broken values fall back to on", function(wow)
  boot(wow, nil, { version = 1, settings = { sound = false, friends = "yes", guild = false } })
  eq(LoginBellDB.settings.sound, false)
  eq(LoginBellDB.settings.friends, true, "not a boolean")
  eq(LoginBellDB.settings.guild, false)
  online(wow, "Ohm-Silvermoon", "Ohm")
  eq(#game.sounds, 0, "the saved sound switch is used")
end)

test("the online pattern comes from the game text and matches only the online line", function(wow)
  local ns = boot(wow)
  local p = ns.OnlinePattern()
  local full, shown = ns.ParseOnline("|Hplayer:Ohm-Argent Dawn|h[Ohm-Argent Dawn]|h has come online.", p)
  eq(full, "Ohm-Argent Dawn")
  eq(shown, "Ohm-Argent Dawn")
  eq(ns.ParseOnline("Ohm has gone offline.", p), nil)
  eq(ns.ParseOnline("|Hplayer:Ohm|h[Ohm]|h has come online. Hi", p), nil, "anchored at the end")
  eq(ns.ParseOnline("You have joined a group.", p), nil)
  eq(ns.ParseOnline(SECRET, p), nil, "secret text")
  eq(ns.ParseOnline(nil, p), nil)
end)

test("a German client: the German game text is used", function(wow)
  local ns = boot(wow, { friends = { "Ohm" } })
  ERR_FRIEND_ONLINE_SS = "|Hplayer:%s|h[%s]|h ist jetzt online."
  local p = ns.OnlinePattern()
  eq(ns.ParseOnline("|Hplayer:Ohm|h[Ohm]|h ist jetzt online.", p), "Ohm")
  eq(ns.ParseOnline("|Hplayer:Ohm|h[Ohm]|h has come online.", p), nil)
  local from = #wow.chat
  online(wow, "Ohm", "Ohm")
  eq(chatSince(wow, from), P .. "Friend online: |Hplayer:Ohm|h[Ohm]|h")
end)

test("numbered placeholders and a missing game text still work", function(wow)
  local ns = boot(wow)
  local p = ns.FormatPattern("%2$s (|Hplayer:%1$s|h) ist da.")
  local first, second = ns.ParseOnline("Ohm (|Hplayer:Ohm-Realm|h) ist da.", p)
  eq(first, "Ohm", "captures in the written order")
  eq(second, "Ohm-Realm")
  ERR_FRIEND_ONLINE_SS = nil
  eq(ns.ParseOnline("|Hplayer:Ohm|h[Ohm]|h has come online.", ns.OnlinePattern()), "Ohm", "English fallback")
  ERR_FRIEND_ONLINE_SS = SECRET
  eq(ns.ParseOnline("|Hplayer:Ohm|h[Ohm]|h has come online.", ns.OnlinePattern()), "Ohm", "secret constant: English fallback")
end)

test("a friend comes online: one chat line with the clickable name and the bell", function(wow)
  boot(wow, { friends = { "Ohm" }, guild = true })
  local from = #wow.chat
  online(wow, "Ohm-Silvermoon", "Ohm")
  eq(chatSince(wow, from), P .. "Friend online: |Hplayer:Ohm-Silvermoon|h[Ohm]|h")
  eq(#game.sounds, 1)
  eq(game.sounds[1].id, 18019, "the Battle.net friend toast sound")
  eq(game.sounds[1].channel, "Master")
end)

test("a guild member comes online: named as guild member", function(wow)
  boot(wow, { friends = { "Ohm" }, guild = true })
  online(wow, "Grumbash-Silvermoon", "Grumbash")
  eq(lastChat(wow), P .. "Guild member online: |Hplayer:Grumbash-Silvermoon|h[Grumbash]|h")
  eq(#game.sounds, 1)
end)

test("not on the friend list and not in a guild: still a friend (the list may be loading)", function(wow)
  boot(wow, { friends = {}, guild = false })
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), P .. "Friend online: |Hplayer:Ohm|h[Ohm]|h")
end)

test("friend names match across realm spelling and case", function(wow)
  local ns = boot(wow)
  eq(ns.SameName("Ohm", "ohm-Silvermoon"), true, "no realm matches any realm")
  eq(ns.SameName("Ohm-Argent Dawn", "Ohm-ArgentDawn"), true, "spaces do not matter")
  eq(ns.SameName("Ohm-Argent Dawn", "Ohm-Silvermoon"), false, "two realms")
  eq(ns.SameName("Ohm", "Ohmy"), false)
  eq(ns.SameName(nil, "Ohm"), false)
  eq(ns.KindOf("Ohm-ArgentDawn", { "Grumbash", "Ohm-Argent Dawn" }, true), "friend")
  eq(ns.KindOf("Lia-ArgentDawn", { "Ohm-Argent Dawn" }, true), "guild")
end)

test("startup quiet time: nothing in the first seconds after login, then the bell rings", function(wow)
  boot(wow, { friends = { "Ohm" } }, nil, { stay = true })
  local from = #wow.chat
  online(wow, "Ohm", "Ohm", 5)
  bnet(wow, 7)
  eq(chatSince(wow, from), "", "quiet while the lists fill")
  eq(#game.sounds, 0)
  online(wow, "Ohm", "Ohm", 11)
  eq(lastChat(wow), P .. "Friend online: |Hplayer:Ohm|h[Ohm]|h", "rings after 15 seconds; the quiet line did not start a cooldown")
  eq(#game.sounds, 1)
end)

test("a reload starts the quiet time again, a loading screen does not", function(wow)
  boot(wow, { friends = { "Ohm", "Lia" } })
  wow.fire("PLAYER_ENTERING_WORLD", false, false) -- a dungeon or portal
  local from = #wow.chat
  online(wow, "Ohm", "Ohm", 1)
  eq(has(chatSince(wow, from), "Ohm"), true, "zoning keeps the bell on")
  wow.fire("PLAYER_ENTERING_WORLD", false, true) -- /reload
  from = #wow.chat
  online(wow, "Lia", "Lia", 3)
  eq(chatSince(wow, from), "", "quiet after a reload")
end)

test("cooldown: a reconnecting player rings once, other players still ring", function(wow)
  local ns = boot(wow, { friends = { "Ohm", "Lia" } })
  online(wow, "Ohm", "Ohm")
  local from = #wow.chat
  online(wow, "Ohm", "Ohm", 60)
  online(wow, "ohm", "ohm", 120)
  eq(chatSince(wow, from), "", "same person within 5 minutes")
  online(wow, "Lia", "Lia", 1)
  eq(has(chatSince(wow, from), "Lia"), true)
  from = #wow.chat
  online(wow, "Ohm", "Ohm", ns.COOLDOWN)
  eq(has(chatSince(wow, from), "Ohm"), true, "again after the cooldown")
  eq(#game.sounds, 3)
end)

test("several people at once: a line for each, one sound", function(wow)
  boot(wow, { friends = { "Ohm" }, guild = true })
  local from = #wow.chat
  online(wow, "Ohm", "Ohm")
  online(wow, "Grumbash", "Grumbash", 1)
  online(wow, "Lia", "Lia", 0.5)
  local text = chatSince(wow, from)
  eq(has(text, "Ohm") and has(text, "Grumbash") and has(text, "Lia"), true)
  eq(#game.sounds, 1, "within 2 seconds")
  online(wow, "Tok", "Tok", 3)
  eq(#game.sounds, 2)
end)

test("switches: friends off keeps guild members, guild off keeps friends, sound off keeps the line", function(wow)
  boot(wow, { friends = { "Ohm", "Lia" }, guild = true, accounts = { [7] = { accountName = "Mira" } } })
  wow.slash("/lb friends off")
  local from = #wow.chat
  online(wow, "Ohm", "Ohm")
  bnet(wow, 7)
  eq(chatSince(wow, from), "", "no friends, no Battle.net friends")
  online(wow, "Grumbash", "Grumbash")
  eq(has(lastChat(wow), "Guild member online"), true)
  wow.slash("/lb friends on")
  wow.slash("/lb guild off")
  from = #wow.chat
  online(wow, "Tok", "Tok", 10)
  eq(chatSince(wow, from), "", "no guild members")
  online(wow, "Lia", "Lia")
  eq(has(lastChat(wow), "Friend online"), true)
  local sounds = #game.sounds
  wow.slash("/lb sound off")
  online(wow, "Ohm", "Ohm", 400)
  eq(has(lastChat(wow), "Ohm"), true, "the line still comes")
  eq(#game.sounds, sounds, "but no sound")
end)

test("a Battle.net friend comes online: account name, or the BattleTag without its number", function(wow)
  boot(wow, { accounts = {
    [7] = { bnetAccountID = 7, accountName = "Mira", battleTag = "Mira#1234" },
    [8] = { bnetAccountID = 8, accountName = SECRET, battleTag = "Tok#2211" },
    [9] = { bnetAccountID = 9, accountName = "", battleTag = SECRET },
  } })
  local from = #wow.chat
  bnet(wow, 7)
  eq(chatSince(wow, from), P .. "Friend online: Mira")
  eq(#game.sounds, 1)
  bnet(wow, 8, false, 3)
  eq(lastChat(wow), P .. "Friend online: Tok")
  from = #wow.chat
  bnet(wow, 9, false, 3)
  bnet(wow, 404)
  eq(chatSince(wow, from), "", "no usable name, unknown account")
  bnet(wow, 7, false, 60)
  eq(chatSince(wow, from), "", "cooldown per account")
end)

test("Battle.net: the mobile app, secret ids and a missing C_BattleNet are skipped", function(wow)
  boot(wow, { accounts = { [7] = { accountName = "Mira" } } })
  local from = #wow.chat
  bnet(wow, 7, true)
  bnet(wow, SECRET)
  bnet(wow, 7, SECRET)
  wow.fire("BN_FRIEND_ACCOUNT_ONLINE")
  C_BattleNet = nil
  bnet(wow, 7)
  C_BattleNet = { GetAccountInfoByID = function() error("not now") end }
  bnet(wow, 7)
  eq(chatSince(wow, from), "")
  eq(#game.sounds, 0)
end)

test("secret chat text, the player's own name and other system lines are ignored", function(wow)
  boot(wow, { friends = { "Yubi", "Ohm" } })
  local from = #wow.chat
  wow.fire("CHAT_MSG_SYSTEM", SECRET)
  online(wow, "Yubi-Silvermoon", "Yubi")
  wow.fire("CHAT_MSG_SYSTEM", "Ohm has gone offline.")
  wow.fire("CHAT_MSG_SYSTEM", "|Hplayer:Ohm|h[Ohm]|h has joined the guild.")
  wow.fire("CHAT_MSG_SYSTEM")
  eq(chatSince(wow, from), "")
end)

test("events before login and a broken friend list do no harm", function(wow)
  client({ friends = { "Ohm" } })
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  online(wow, "Ohm", "Ohm")
  bnet(wow, 7)
  eq(#wow.chat, 0)
  wow.fire("PLAYER_LOGIN")
  wow.clock = wow.clock + 20
  C_FriendList = { GetNumFriends = function() return SECRET end, GetFriendInfoByIndex = function() return nil end }
  IsInGuild = function() return SECRET end
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), P .. "Friend online: |Hplayer:Ohm|h[Ohm]|h")
  eq(#ns.FriendNames(), 0)
end)

test("/lb shows the settings and the help, the switches save", function(wow)
  boot(wow)
  local from = #wow.chat
  wow.slash("/lb")
  eq(chatSince(wow, from), P .. "Sound: on, friends: on, guild: on, favourites: 0, only favourites: off.\n" .. P ..
    "/lb sound, /lb friends and /lb guild switch the sound, friends and guild members on or off (add on or off to set it), /lb test plays the bell.\n" .. P ..
    "/lb fav add Name and /lb fav remove Name change your favourites, /lb fav lists them, /lb only on lets only favourites ring, /lb test fav plays their bell.\n" .. P ..
    "/lb quiet 23:00-07:00 sets daily quiet hours without sound in your computer's time, /lb quiet off removes them, /lb quiet fav on lets favourites ring then.")
  wow.slash("/lb sound")
  eq(LoginBellDB.settings.sound, false, "no word switches")
  eq(lastChat(wow), P .. "Sound: off, friends: on, guild: on, favourites: 0, only favourites: off.")
  wow.slash("/lb sound")
  eq(LoginBellDB.settings.sound, true)
  wow.slash("/lb guild OFF")
  eq(LoginBellDB.settings.guild, false)
  wow.slash("/lb guild off")
  eq(LoginBellDB.settings.guild, false, "off stays off")
  wow.slash("/loginbell friends off")
  eq(LoginBellDB.settings.friends, false)
  from = #wow.chat
  wow.slash("/lb friends maybe")
  eq(LoginBellDB.settings.friends, false, "an unknown word changes nothing")
  eq(has(chatSince(wow, from), "/lb test plays the bell"), true)
  from = #wow.chat
  wow.slash("/lb what")
  eq(has(chatSince(wow, from), "/lb sound, /lb friends"), true)
  eq(has(table.concat(wow.chat, "\n"), "on|off"), false, "help never uses | as separator")
end)

test("/lb test plays the bell, also with the sound switched off", function(wow)
  boot(wow)
  wow.slash("/lb test")
  eq(#game.sounds, 1)
  eq(lastChat(wow), P .. "This is the bell.")
  wow.slash("/lb sound off")
  wow.slash("/lb test")
  eq(#game.sounds, 2)
  eq(lastChat(wow), P .. "This is the bell. The sound is off, /lb sound switches it on.")
end)

test("sound: falls back to the whisper sound, and is skipped without SOUNDKIT or PlaySound", function(wow)
  local ns = boot(wow, { friends = { "Ohm", "Lia", "Tok" } })
  SOUNDKIT = { TELL_MESSAGE = 3081 }
  online(wow, "Ohm", "Ohm")
  eq(game.sounds[1].id, 3081)
  SOUNDKIT = nil
  online(wow, "Lia", "Lia", 5)
  eq(#game.sounds, 1)
  PlaySound = nil
  SOUNDKIT = { UI_BNET_TOAST = 18019 }
  online(wow, "Tok", "Tok", 5)
  eq(has(lastChat(wow), "Tok"), true, "the line still comes")
  eq(ns.SoundId({ UI_BNET_TOAST = "x" }), nil)
end)

test("core: decisions, switch words and the cooldown table stays small", function(wow)
  local ns = boot(wow)
  local s = ns.NewState()
  local on = ns.Settings({})
  ns.Quiet(s, 100)
  eq(ns.Decide(s, on, "friend", "a", 110), "quiet")
  ns.Quiet(s, 90) -- an earlier start never shortens it
  eq(ns.Decide(s, on, "friend", "a", 114), "quiet")
  local r, sound = ns.Decide(s, on, "friend", "a", 115)
  eq(r, "ring")
  eq(sound, true)
  eq(ns.Decide(s, on, "guild", "a", 116), "cooldown", "same key")
  r, sound = ns.Decide(s, on, "guild", "b", 116)
  eq(r, "ring")
  eq(sound, false, "within the sound gap")
  eq(ns.Decide(s, { sound = true, friends = true, guild = false }, "guild", "c", 200), "off")
  eq(ns.Decide(s, { sound = true, friends = false, guild = true }, "friend", "c", 200), "off")
  ns.Decide(s, on, "friend", "d", 1000)
  eq(s.last.a, nil, "old entries are pruned")
  eq(s.last.d, 1000)
  eq(ns.Switch("", true), false)
  eq(ns.Switch("ON", false), true)
  eq(ns.Switch("off", true), false)
  eq(ns.Switch("yes", true), nil)
  eq(ns.BNetName(nil), nil)
  eq(ns.BNetName({ battleTag = "NoNumber" }), "NoNumber")
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- A German client: its language and its own online message (deDE GlobalStrings of 12.1.5).
local function german(wow, g, saved)
  wow.locale = "deDE"
  local ns = boot(wow, g, saved)
  ERR_FRIEND_ONLINE_SS = "|Hplayer:%s|h[%s]|h ist jetzt online."
  return ns
end

test("German client: friends, guild members and Battle.net friends in German", function(wow)
  german(wow, { friends = { "Ohm" }, guild = true, accounts = { [7] = { accountName = "Mira" } } })
  local from = #wow.chat
  online(wow, "Ohm-Silvermoon", "Ohm")
  eq(chatSince(wow, from), P .. "Freund online: |Hplayer:Ohm-Silvermoon|h[Ohm]|h", "the German game text is read")
  eq(#game.sounds, 1)
  online(wow, "Grumbash-Silvermoon", "Grumbash", 3)
  eq(lastChat(wow), P .. "Gildenmitglied online: |Hplayer:Grumbash-Silvermoon|h[Grumbash]|h")
  bnet(wow, 7, false, 3)
  eq(lastChat(wow), P .. "Freund online: Mira")
  from = #wow.chat
  wow.fire("CHAT_MSG_SYSTEM", "|Hplayer:Lia|h[Lia]|h has come online.")
  wow.fire("CHAT_MSG_SYSTEM", "Ohm ist jetzt offline.")
  online(wow, "Ohm-Silvermoon", "Ohm", 60)
  eq(chatSince(wow, from), "", "other lines and the cooldown as before")
  eq(#game.sounds, 3)
end)

test("German client: the settings, the help and the bell test in German", function(wow)
  german(wow)
  local from = #wow.chat
  wow.slash("/lb")
  local help = P .. "/lb sound, /lb friends und /lb guild schalten den Sound, Freunde und Gildenmitglieder ein oder aus (mit on oder off dahinter legst du es fest), /lb test spielt die Glocke ab.\n" .. P ..
    "/lb fav add Name und /lb fav remove Name ändern deine Favoriten, /lb fav listet sie auf, mit /lb only on klingelt die Glocke nur für Favoriten, /lb test fav spielt ihre Glocke ab.\n" .. P ..
    "/lb quiet 23:00-07:00 legt eine tägliche Ruhezeit ohne Sound fest (Uhrzeit deines Computers), /lb quiet off entfernt sie, mit /lb quiet fav on klingeln Favoriten trotzdem."
  eq(chatSince(wow, from), P .. "Sound: an, Freunde: an, Gilde: an, Favoriten: 0, nur Favoriten: aus.\n" .. help)
  wow.slash("/lb sound")
  eq(lastChat(wow), P .. "Sound: aus, Freunde: an, Gilde: an, Favoriten: 0, nur Favoriten: aus.")
  eq(LoginBellDB.settings.sound, false)
  from = #wow.chat
  wow.slash("/lb guild aus")
  eq(chatSince(wow, from), help, "a German switch word is no command word")
  eq(LoginBellDB.settings.guild, true)
  from = #wow.chat
  wow.slash("/lb gilde off")
  eq(chatSince(wow, from), help)
  eq(LoginBellDB.settings.guild, true)
  wow.slash("/lb guild off")
  eq(lastChat(wow), P .. "Sound: aus, Freunde: an, Gilde: aus, Favoriten: 0, nur Favoriten: aus.")
  wow.slash("/loginbell friends off")
  eq(lastChat(wow), P .. "Sound: aus, Freunde: aus, Gilde: aus, Favoriten: 0, nur Favoriten: aus.")
  wow.slash("/lb test")
  eq(lastChat(wow), P .. "So klingt die Glocke. Der Sound ist aus, /lb sound schaltet ihn ein.")
  eq(#game.sounds, 1, "the test plays the bell even with the sound off")
  wow.slash("/lb sound on")
  wow.slash("/lb test")
  eq(lastChat(wow), P .. "So klingt die Glocke.")
  from = #wow.chat
  wow.slash("/lb glocke")
  eq(chatSince(wow, from), help)
  eq(has(table.concat(wow.chat, "\n"), "on|off"), false, "help never uses | as separator")
end)

test("German client: settings saved in 1.0 are kept", function(wow)
  german(wow, { friends = { "Ohm" }, guild = true }, { version = 1, settings = { sound = false, friends = true, guild = false } })
  wow.slash("/lb")
  eq(wow.chat[#wow.chat - 3], P .. "Sound: aus, Freunde: an, Gilde: aus, Favoriten: 0, nur Favoriten: aus.")
  local from = #wow.chat
  online(wow, "Grumbash", "Grumbash")
  eq(chatSince(wow, from), "", "guild members stay off")
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), P .. "Freund online: |Hplayer:Ohm|h[Ohm]|h")
  eq(#game.sounds, 0, "the sound stays off")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
    eq(select(2, key:gsub("/lb", "")), select(2, text:gsub("/lb", "")), "the commands stay: " .. key)
    eq(text:find("|", 1, true), nil, "no | in a German text: " .. key)
  end
  eq(n, 33, "every text on screen has its German one")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enUS"
  local ns = boot(wow, { friends = { "Ohm" }, guild = true })
  eq(next(ns.L), nil)
  wow.slash("/lb")
  eq(wow.chat[#wow.chat - 3], P .. "Sound: on, friends: on, guild: on, favourites: 0, only favourites: off.")
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), P .. "Friend online: |Hplayer:Ohm|h[Ohm]|h")
  online(wow, "Grumbash", "Grumbash")
  eq(lastChat(wow), P .. "Guild member online: |Hplayer:Grumbash|h[Grumbash]|h")
  wow.slash("/lb test")
  eq(lastChat(wow), P .. "This is the bell.")
end)

-- 1.2: favourites ----------------------------------------------------------------------------------------

local ORANGE = "|cffff8000"
local function favLine(who) return P .. ORANGE .. "Favourite online: " .. who .. "|r" end

test("/lb fav add, list and remove keep the favourites list and save it", function(wow)
  boot(wow)
  wow.slash("/lb fav")
  eq(lastChat(wow), P .. "You have no favourites yet. /lb fav add Name adds one.")
  wow.slash("/lb fav add Ohm")
  eq(lastChat(wow), P .. "Added to your favourites: Ohm.")
  wow.slash("/lb FAV ADD  Lia - Argent Dawn ")
  eq(lastChat(wow), P .. "Added to your favourites: Lia-Argent Dawn.", "spaces around the realm dash are tidied")
  wow.slash("/lb favorite add Mira")
  wow.slash("/lb fav list")
  eq(lastChat(wow), P .. "Your favourites (3): Ohm, Lia-Argent Dawn, Mira.")
  eq(LoginBellDB.favorites[2], "Lia-Argent Dawn", "saved as typed")
  wow.slash("/lb")
  eq(wow.chat[#wow.chat - 3], P .. "Sound: on, friends: on, guild: on, favourites: 3, only favourites: off.")
  wow.slash("/lb fav remove LIA-ArgentDawn")
  eq(lastChat(wow), P .. "Removed from your favourites: Lia-Argent Dawn.", "case and spaces do not matter")
  wow.slash("/lb fav remove Tok")
  eq(lastChat(wow), P .. "Tok is not on your favourites.")
  wow.slash("/lb fav")
  eq(lastChat(wow), P .. "Your favourites (2): Ohm, Mira.")
  local from = #wow.chat
  wow.slash("/lb fav remove")
  wow.slash("/lb fav sort")
  eq(chatSince(wow, from), P .. "/lb fav add Name and /lb fav remove Name change your favourites, /lb fav lists them, /lb only on lets only favourites ring, /lb test fav plays their bell.\n" .. P ..
    "/lb fav add Name and /lb fav remove Name change your favourites, /lb fav lists them, /lb only on lets only favourites ring, /lb test fav plays their bell.")
  eq(#LoginBellDB.favorites, 2)
end)

test("adding: duplicates in any spelling, bad names and a full list", function(wow)
  local ns = boot(wow)
  wow.slash("/lb fav add Ohm-Silvermoon")
  wow.slash("/lb fav add ohm-silver moon")
  eq(lastChat(wow), P .. "Ohm-Silvermoon is already a favourite.", "named as it is on the list")
  wow.slash("/lb fav add Ohm")
  eq(lastChat(wow), P .. "Added to your favourites: Ohm.", "without a realm is a separate entry: every realm")
  local bad = P .. "/lb fav add needs a name, for example /lb fav add Ohm or, for one realm only, /lb fav add Ohm-Silvermoon."
  for _, text in ipairs({ "/lb fav add", "/lb fav add |cffff0000Ohm|r", "/lb fav add -Silvermoon", "/lb fav add Ohm-", "/lb fav add " .. string.rep("a", 61) }) do
    wow.slash(text)
    eq(lastChat(wow), bad, text)
  end
  eq(#LoginBellDB.favorites, 2)
  for i = 3, ns.FAV_MAX do LoginBellDB.favorites[i] = "Name" .. i end
  wow.slash("/lb fav add Tok")
  eq(lastChat(wow), P .. "Your favourites are full (50 names). /lb fav remove Name makes room.")
  eq(#LoginBellDB.favorites, 50)
  eq(ns.CleanName(SECRET), nil)
  eq(ns.CleanName(string.rep("a", 60)), string.rep("a", 60), "60 characters still fit")
end)

test("removing a name without a realm removes that person on every realm, an exact entry only itself", function(wow)
  local ns = boot(wow)
  local list = { "Ohm-Silvermoon", "Ohm-Argent Dawn", "Lia", "Ohm" }
  eq(table.concat(ns.RemoveFavorite(list, "ohm"), ","), "Ohm", "the exact entry first")
  eq(#list, 3)
  eq(table.concat(ns.RemoveFavorite(list, "Ohm"), ","), "Ohm-Silvermoon,Ohm-Argent Dawn", "then every realm")
  eq(table.concat(list, ","), "Lia")
  eq(#ns.RemoveFavorite(list, "Lia-Silvermoon"), 1, "a realm name finds an entry for every realm")
  eq(#list, 0)
  eq(#ns.RemoveFavorite(list, ""), 0)
end)

test("a favourite comes online: orange line, the louder bell and a notice on screen", function(wow)
  boot(wow, { friends = { "Ohm", "Lia" }, guild = true }, { version = 2, settings = {}, favorites = { "Ohm" } })
  local from = #wow.chat
  online(wow, "Ohm-Silvermoon", "Ohm")
  eq(chatSince(wow, from), favLine("|Hplayer:Ohm-Silvermoon|h[Ohm]|h"))
  eq(#game.sounds, 1)
  eq(game.sounds[1].id, 8960, "the ready check sound")
  eq(game.sounds[1].channel, "Master")
  eq(#game.notices, 1)
  eq(game.notices[1].text, "Favourite online: Ohm", "plain name on screen, no link codes")
  eq(game.notices[1].frame, RaidWarningFrame)
  eq(game.notices[1].color.r, 1)
  online(wow, "Lia", "Lia", 5)
  eq(lastChat(wow), P .. "Friend online: |Hplayer:Lia|h[Lia]|h", "others as before")
  eq(game.sounds[2].id, 18019)
  eq(#game.notices, 1)
  online(wow, "Grumbash", "Grumbash", 5)
  eq(lastChat(wow), P .. "Guild member online: |Hplayer:Grumbash|h[Grumbash]|h")
end)

test("a favourite guild member gets the favourite line too", function(wow)
  boot(wow, { guild = true }, { favorites = { "grumbash" } })
  online(wow, "Grumbash-Silvermoon", "Grumbash")
  eq(lastChat(wow), favLine("|Hplayer:Grumbash-Silvermoon|h[Grumbash]|h"), "case does not matter")
end)

test("/lb only: only favourites ring, everyone else stays quiet, and an empty list is pointed out", function(wow)
  boot(wow, { friends = { "Ohm", "Lia" }, guild = true, accounts = { [7] = { accountName = "Mira" } } })
  wow.slash("/lb only")
  eq(LoginBellDB.settings.only, true)
  eq(wow.chat[#wow.chat - 1], P .. "Sound: on, friends: on, guild: on, favourites: 0, only favourites: on.")
  eq(lastChat(wow), P .. "Only favourites ring, but your list is empty. /lb fav add Name adds one.")
  wow.slash("/lb fav add Ohm")
  wow.slash("/lb")
  eq(wow.chat[#wow.chat - 3], P .. "Sound: on, friends: on, guild: on, favourites: 1, only favourites: on.", "no warning with a list")
  local from = #wow.chat
  online(wow, "Lia", "Lia")
  online(wow, "Grumbash", "Grumbash")
  bnet(wow, 7)
  eq(chatSince(wow, from), "", "not favourites")
  eq(#game.sounds, 0)
  online(wow, "Ohm", "Ohm")
  eq(chatSince(wow, from), favLine("|Hplayer:Ohm|h[Ohm]|h"))
  eq(#game.sounds, 1)
  wow.slash("/lb only off")
  online(wow, "Tok", "Tok", 5)
  eq(has(lastChat(wow), "Guild member online"), true, "everyone again")
end)

test("a favourite rings even with its part switched off; the sound switch still counts", function(wow)
  boot(wow, { friends = { "Ohm" }, guild = true }, { version = 1, settings = { sound = true, friends = false, guild = false } })
  wow.slash("/lb fav add Ohm")
  wow.slash("/lb fav add Grumbash")
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), favLine("|Hplayer:Ohm|h[Ohm]|h"))
  online(wow, "Grumbash", "Grumbash", 5)
  eq(lastChat(wow), favLine("|Hplayer:Grumbash|h[Grumbash]|h"))
  eq(#game.sounds, 2)
  wow.slash("/lb sound off")
  online(wow, "Ohm", "Ohm", 400)
  eq(lastChat(wow), favLine("|Hplayer:Ohm|h[Ohm]|h"), "the line still comes")
  eq(#game.sounds, 2, "but no sound")
  eq(#game.notices, 3, "and the notice on screen")
end)

test("realms: a name without a realm is on your own realm, a favourite without a realm is every realm", function(wow)
  boot(wow, { friends = { "Ohm", "Lia", "Tok", "Vel" } }, { favorites = { "Ohm-Silvermoon", "Lia-Argent Dawn", "Tok", "Vel-Azjol-Nerub" } })
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), favLine("|Hplayer:Ohm|h[Ohm]|h"), "own realm Silvermoon")
  online(wow, "Lia", "Lia", 5)
  eq(lastChat(wow), P .. "Friend online: |Hplayer:Lia|h[Lia]|h", "Lia on Silvermoon is not Lia of Argent Dawn")
  online(wow, "Lia-ArgentDawn", "Lia", 5)
  eq(lastChat(wow), favLine("|Hplayer:Lia-ArgentDawn|h[Lia]|h"), "the game writes the realm without spaces")
  online(wow, "Tok-Kazzak", "Tok", 5)
  eq(lastChat(wow), favLine("|Hplayer:Tok-Kazzak|h[Tok]|h"))
  online(wow, "Vel-AzjolNerub", "Vel", 5)
  eq(lastChat(wow), favLine("|Hplayer:Vel-AzjolNerub|h[Vel]|h"), "a dash in the realm as typed")
end)

test("realms: without GetNormalizedRealmName or with a secret one, the realm name is used", function(wow)
  boot(wow, { friends = { "Ohm", "Lia" } }, { favorites = { "Ohm-Silvermoon", "Lia-Kazzak" } })
  GetNormalizedRealmName = nil
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), favLine("|Hplayer:Ohm|h[Ohm]|h"))
  GetNormalizedRealmName = function() return SECRET end
  online(wow, "Lia", "Lia", 5)
  eq(lastChat(wow), P .. "Friend online: |Hplayer:Lia|h[Lia]|h", "GetRealmName: Silvermoon")
end)

test("Battle.net favourites: by account name, by BattleTag or by the character they play", function(wow)
  local ns = boot(wow, { accounts = {
    [7] = { accountName = "Mira", battleTag = "Mira#1234" },
    [8] = { accountName = SECRET, battleTag = "Tok#2211" },
    [9] = { accountName = "Sam", battleTag = "Sammy#77", gameAccountInfo = { characterName = "Vel", realmName = "Argent Dawn" } },
    [10] = { accountName = "Ann", battleTag = "Ann#1", gameAccountInfo = { characterName = SECRET } },
  } }, { favorites = { "mira", "Tok#2211", "Vel-ArgentDawn" } })
  bnet(wow, 7)
  eq(lastChat(wow), favLine("Mira"))
  bnet(wow, 8, false, 5)
  eq(lastChat(wow), favLine("Tok"), "the full BattleTag")
  bnet(wow, 9, false, 5)
  eq(lastChat(wow), favLine("Sam"), "the character on its realm")
  bnet(wow, 10, false, 5)
  eq(lastChat(wow), P .. "Friend online: Ann")
  eq(game.notices[3].text, "Favourite online: Sam")
  eq(#ns.BNetCandidates(nil), 0)
end)

test("favourite sounds: not held back by a normal bell, two favourites at once play once, the cooldown counts", function(wow)
  boot(wow, { friends = { "Ohm", "Lia", "Tok" } }, { favorites = { "Ohm", "Tok" } })
  online(wow, "Lia", "Lia")
  online(wow, "Ohm", "Ohm", 0.5)
  eq(#game.sounds, 2, "the favourite bell right after a normal one")
  eq(game.sounds[2].id, 8960)
  online(wow, "Tok", "Tok", 0.5)
  eq(#game.sounds, 2, "two favourites within 2 seconds: one sound")
  eq(lastChat(wow), favLine("|Hplayer:Tok|h[Tok]|h"), "but a line each")
  local from = #wow.chat
  online(wow, "Ohm", "Ohm", 60)
  eq(chatSince(wow, from), "", "a reconnecting favourite rings once")
  online(wow, "Lia", "Lia", 400)
  eq(#game.sounds, 3, "a normal bell after a favourite")
end)

test("favourite bell: falls back to the raid warning and to the normal bell; no notice frame is no harm", function(wow)
  local ns = boot(wow, { friends = { "Ohm", "Lia" } }, { favorites = { "Ohm", "Lia" } })
  SOUNDKIT = { RAID_WARNING = 8959, UI_BNET_TOAST = 18019 }
  eq(ns.FavSoundId(SOUNDKIT), 8959)
  SOUNDKIT = { TELL_MESSAGE = 3081 }
  online(wow, "Ohm", "Ohm")
  eq(game.sounds[1].id, 3081, "the normal bell when the client has neither")
  RaidNotice_AddMessage = function() error("not now") end
  online(wow, "Lia", "Lia", 5)
  eq(lastChat(wow), favLine("|Hplayer:Lia|h[Lia]|h"), "the line still comes")
  RaidNotice_AddMessage = nil
  eq(ns.FavSoundId(nil), nil)
end)

test("/lb test fav plays the favourite bell", function(wow)
  boot(wow)
  wow.slash("/lb test fav")
  eq(game.sounds[1].id, 8960)
  eq(lastChat(wow), P .. "This is the favourite bell.")
  wow.slash("/lb sound off")
  wow.slash("/lb test FAV")
  eq(lastChat(wow), P .. "This is the favourite bell. The sound is off, /lb sound switches it on.")
  wow.slash("/lb test")
  eq(game.sounds[3].id, 18019, "the normal bell as before")
end)

test("saved data of 1.1 is kept; favourites survive a reload; a broken list starts empty", function(wow)
  local saved = { version = 1, settings = { sound = false, friends = true, guild = false }, extra = "kept" }
  boot(wow, { friends = { "Ohm" } }, saved)
  eq(LoginBellDB, saved, "the same table")
  eq(saved.version, 3)
  eq(saved.settings.sound, false)
  eq(saved.settings.guild, false)
  eq(saved.settings.only, false)
  eq(saved.extra, "kept")
  wow.slash("/lb fav add Ohm")
  boot(wow, { friends = { "Ohm" } }, LoginBellDB)
  eq(LoginBellDB.favorites[1], "Ohm", "after a reload")
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), favLine("|Hplayer:Ohm|h[Ohm]|h"))
  boot(wow, nil, { favorites = "Ohm", settings = { only = "yes" } })
  eq(type(LoginBellDB.favorites), "table")
  eq(#LoginBellDB.favorites, 0)
  eq(LoginBellDB.settings.only, false)
  local list = { "Ohm", 42, "", SECRET, "Lia" }
  boot(wow, nil, { favorites = list })
  eq(LoginBellDB.favorites, list, "nothing saved is thrown away")
  eq(#list, 5)
  wow.slash("/lb fav")
  eq(lastChat(wow), P .. "Your favourites (2): Ohm, Lia.", "unusable entries are skipped")
end)

test("secret names never count as favourites", function(wow)
  local ns = boot(wow)
  eq(ns.IsFavorite({ "Ohm" }, SECRET), false)
  eq(ns.IsFavorite({ SECRET, "Lia" }, "Ohm"), false)
  eq(ns.IsFavorite({ "Ohm" }, nil, "Ohm-Kazzak"), true, "any of the names")
  eq(ns.IsFavorite(nil, "Ohm"), false)
  eq(ns.FullName("Ohm", SECRET), "Ohm")
  eq(ns.FullName("Ohm-Kazzak", "Silvermoon"), "Ohm-Kazzak")
  eq(ns.SameName("Vel-Azjol-Nerub", "Vel-AzjolNerub"), true)
  eq(ns.SameName("Vel-Azjol-Nerub", "Vel-Kazzak"), false)
end)

test("core: favourites ring past the switches, only stops everyone else", function(wow)
  local ns = boot(wow)
  local s = ns.NewState()
  local only = ns.Settings({ only = true, friends = false, guild = false })
  eq(ns.Decide(s, only, "friend", "a", 10), "off")
  eq(ns.Decide(s, only, "guild", "b", 10), "off")
  local r, sound = ns.Decide(s, only, "guild", "b", 10, true)
  eq(r, "ring")
  eq(sound, true)
  eq(s.lastSound, 10, "a favourite also holds back the next normal sound")
  ns.Quiet(s, 20)
  eq(ns.Decide(s, only, "friend", "c", 21, true), "quiet", "the startup quiet time counts for favourites too")
end)

test("German client: favourites in German", function(wow)
  german(wow, { friends = { "Ohm" } })
  wow.slash("/lb fav")
  eq(lastChat(wow), P .. "Du hast noch keine Favoriten. /lb fav add Name fügt einen hinzu.")
  wow.slash("/lb only on")
  eq(lastChat(wow), P .. "Nur Favoriten klingeln, aber deine Liste ist leer. /lb fav add Name fügt einen hinzu.")
  wow.slash("/lb fav add Ohm")
  eq(lastChat(wow), P .. "Zu deinen Favoriten hinzugefügt: Ohm.")
  wow.slash("/lb fav add ohm")
  eq(lastChat(wow), P .. "Ohm ist schon ein Favorit.")
  wow.slash("/lb fav")
  eq(lastChat(wow), P .. "Deine Favoriten (1): Ohm.")
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), P .. ORANGE .. "Favorit online: |Hplayer:Ohm|h[Ohm]|h|r")
  eq(game.notices[1].text, "Favorit online: Ohm")
  wow.slash("/lb fav remove Lia")
  eq(lastChat(wow), P .. "Lia ist nicht unter deinen Favoriten.")
  wow.slash("/lb fav remove Ohm")
  eq(lastChat(wow), P .. "Von deinen Favoriten entfernt: Ohm.")
  wow.slash("/lb fav add")
  eq(lastChat(wow), P .. "/lb fav add braucht einen Namen, zum Beispiel /lb fav add Ohm oder, nur für einen Realm, /lb fav add Ohm-Silvermoon.")
  wow.slash("/lb test fav")
  eq(lastChat(wow), P .. "So klingt die Glocke für Favoriten.")
end)

-- 1.3: quiet hours ---------------------------------------------------------------------------------------

-- The computer clock as WoW's date("*t") gives it: hh:mm of the player's local time.
local function clockAt(h, m)
  date = function(fmt)
    if fmt == "*t" then return { year = 2026, month = 12, day = 5, hour = h, min = m or 0, sec = 0, wday = 7, yday = 339, isdst = false } end
    return string.format("%02d:%02d", h, m or 0)
  end
end

test("core: clock times in every spelling, nonsense is refused", function(wow)
  local ns = boot(wow)
  eq(ns.ParseClock("7"), 420)
  eq(ns.ParseClock("07"), 420)
  eq(ns.ParseClock("7:30"), 450)
  eq(ns.ParseClock("07:30"), 450)
  eq(ns.ParseClock(" 7.30 "), 450, "a dot as on many clocks, spaces around")
  eq(ns.ParseClock("0"), 0)
  eq(ns.ParseClock("00:00"), 0)
  eq(ns.ParseClock("23:59"), 1439)
  eq(ns.ParseClock("24"), 0, "24 is midnight")
  eq(ns.ParseClock("24:00"), 0)
  eq(ns.ParseClock("24:01"), nil)
  eq(ns.ParseClock("25"), nil)
  eq(ns.ParseClock("7:60"), nil)
  eq(ns.ParseClock("7:5"), nil, "minutes have two digits")
  eq(ns.ParseClock("107"), nil)
  eq(ns.ParseClock("7am"), nil)
  eq(ns.ParseClock(""), nil)
  eq(ns.ParseClock("-7"), nil)
  eq(ns.ParseClock(nil), nil)
  eq(ns.ParseClock(SECRET), nil)
  eq(ns.ClockText(0), "00:00")
  eq(ns.ClockText(420), "07:00")
  eq(ns.ClockText(1439), "23:59")
end)

test("core: quiet hours from start-end, the same time twice and bad input are refused", function(wow)
  local ns = boot(wow)
  local function q(text) local a, b, c = ns.ParseQuiet(text); return tostring(a) .. " " .. tostring(b) .. " " .. tostring(c) end
  eq(q("23:00-07:00"), "1380 420 nil")
  eq(q("7-9"), "420 540 nil")
  eq(q("07:00-9:30"), "420 570 nil")
  eq(q("22 - 6:30"), "1320 390 nil", "spaces around the dash")
  eq(q("22\226\128\1476"), "1320 360 nil", "an en dash")
  eq(q("22-24"), "1320 0 nil", "up to midnight")
  eq(q("0-24"), "nil same 0", "the whole day is no quiet time")
  eq(q("7-7"), "nil same 420")
  eq(q("07:00-7"), "nil same 420", "the same time in two spellings")
  eq(q("23"), "nil format nil")
  eq(q("23:00"), "nil format nil")
  eq(q("7-"), "nil format nil")
  eq(q("-7"), "nil format nil")
  eq(q("1-2-3"), "nil format nil")
  eq(q("25-7"), "nil format nil")
  eq(q("7:60-8"), "nil format nil")
  eq(q("eleven-seven"), "nil format nil")
  eq(q(""), "nil format nil")
  eq(q(SECRET), "nil format nil")
end)

test("core: in quiet hours across midnight and within a day, the start minute counts, the end minute not", function(wow)
  local ns = boot(wow)
  local night = { start = 1380, stop = 420 } -- 23:00-07:00
  eq(ns.InQuiet(night, 1379), false, "22:59")
  eq(ns.InQuiet(night, 1380), true, "23:00")
  eq(ns.InQuiet(night, 1439), true, "23:59")
  eq(ns.InQuiet(night, 0), true, "00:00")
  eq(ns.InQuiet(night, 419), true, "06:59")
  eq(ns.InQuiet(night, 420), false, "07:00")
  eq(ns.InQuiet(night, 720), false, "noon")
  local day = { start = 540, stop = 1020 } -- 09:00-17:00
  eq(ns.InQuiet(day, 539), false)
  eq(ns.InQuiet(day, 540), true)
  eq(ns.InQuiet(day, 1019), true)
  eq(ns.InQuiet(day, 1020), false)
  eq(ns.InQuiet(day, 0), false)
  local toMidnight = { start = 1320, stop = 0 } -- 22:00-24:00
  eq(ns.InQuiet(toMidnight, 1439), true)
  eq(ns.InQuiet(toMidnight, 0), false)
  local fromMidnight = { start = 0, stop = 420 }
  eq(ns.InQuiet(fromMidnight, 0), true)
  eq(ns.InQuiet(fromMidnight, 1439), false)
  eq(ns.InQuiet(nil, 0), false, "no quiet hours")
  eq(ns.InQuiet({ start = 420, stop = 420 }, 420), false, "broken: start equals end")
  eq(ns.InQuiet({ start = "23:00", stop = 420 }, 0), false, "broken: not a minute")
  eq(ns.InQuiet(night, nil), false, "no clock")
  eq(ns.InQuiet(night, SECRET), false)
  eq(ns.InQuiet(night, 1440), false)
end)

test("core: saved quiet hours are checked, the clock is read from date(\"*t\")", function(wow)
  local ns = boot(wow)
  local q = { start = 1380, stop = 420 }
  eq(ns.QuietHours(q), q, "kept as saved")
  eq(ns.QuietHours(nil), nil)
  eq(ns.QuietHours("23-7"), nil)
  eq(ns.QuietHours({ start = 1380 }), nil)
  eq(ns.QuietHours({ start = 1380, stop = 1440 }), nil)
  eq(ns.QuietHours({ start = -1, stop = 420 }), nil)
  eq(ns.QuietHours({ start = 1.5, stop = 420 }), nil)
  eq(ns.QuietHours({ start = SECRET, stop = 420 }), nil)
  eq(ns.QuietHours({ start = 60, stop = 60 }), nil)
  eq(ns.MinuteOf({ hour = 23, min = 15 }), 1395)
  eq(ns.MinuteOf({ hour = 0, min = 0 }), 0)
  eq(ns.MinuteOf({ hour = 23 }), nil)
  eq(ns.MinuteOf({ hour = SECRET, min = 0 }), nil)
  eq(ns.MinuteOf(SECRET), nil)
  eq(ns.MinuteOf(nil), nil)
  clockAt(6, 59)
  eq(ns.LocalMinute(), 419)
end)

test("core: quiet hours keep the sound back but not the line; favourites only with quietFav", function(wow)
  local ns = boot(wow)
  local s = ns.NewState()
  local settings = ns.Settings({})
  local r, sound = ns.Decide(s, settings, "friend", "a", 10, false, true)
  eq(r, "ring", "the line still appears")
  eq(sound, false)
  eq(s.lastSound, nil, "a held-back sound is no sound")
  eq(ns.Decide(s, settings, "friend", "a", 11, false, false), "cooldown", "the cooldown still counts")
  r, sound = ns.Decide(s, settings, "friend", "b", 11, false, false)
  eq(sound, true, "after the quiet hours the next one rings at once")
  r, sound = ns.Decide(s, settings, "guild", "c", 100, true, true)
  eq(r, "ring")
  eq(sound, false, "favourites stay silent by default")
  settings.quietFav = true
  r, sound = ns.Decide(s, settings, "guild", "d", 200, true, true)
  eq(sound, true, "quietFav: favourites still ring")
  r, sound = ns.Decide(s, settings, "friend", "e", 300, false, true)
  eq(sound, false, "quietFav never lets others ring")
  settings.sound = false
  r, sound = ns.Decide(s, settings, "friend", "f", 400, true, true)
  eq(sound, false, "the sound switch still counts")
  eq(ns.Decide(s, ns.Settings({ only = true }), "friend", "g", 500, false, true), "off", "only still counts")
end)

test("quiet hours across midnight: the line without a sound at night, the bell again at 07:00", function(wow)
  boot(wow, { friends = { "Ohm", "Lia" }, guild = true })
  clockAt(22, 59)
  wow.slash("/lb quiet 23:00-07:00")
  eq(lastChat(wow), P .. "Quiet hours set: 23:00 to 07:00. The bell stays silent then, the chat line still appears.")
  eq(LoginBellDB.quiet.start, 1380)
  eq(LoginBellDB.quiet.stop, 420)
  online(wow, "Ohm", "Ohm")
  eq(#game.sounds, 1, "22:59 is before the quiet hours")
  clockAt(23, 0)
  online(wow, "Lia", "Lia", 10)
  eq(lastChat(wow), P .. "Friend online: |Hplayer:Lia|h[Lia]|h", "the line still appears")
  eq(#game.sounds, 1, "no sound at 23:00")
  clockAt(3, 30)
  online(wow, "Grumbash", "Grumbash", 10)
  eq(lastChat(wow), P .. "Guild member online: |Hplayer:Grumbash|h[Grumbash]|h")
  bnet(wow, 7)
  eq(#game.sounds, 1, "no sound after midnight")
  clockAt(7, 0)
  online(wow, "Mira", "Mira", 10)
  eq(#game.sounds, 2, "the bell rings again at 07:00")
end)

test("favourites in quiet hours: orange line and notice without a sound, /lb quiet fav on lets them ring", function(wow)
  boot(wow, { friends = { "Ohm", "Lia" } })
  wow.slash("/lb fav add Ohm")
  wow.slash("/lb fav add Lia")
  wow.slash("/lb quiet 22-6")
  clockAt(1, 0)
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), P .. "|cffff8000Favourite online: |Hplayer:Ohm|h[Ohm]|h|r")
  eq(#game.notices, 1, "the notice on screen stays")
  eq(#game.sounds, 0, "favourites stay silent by default")
  wow.slash("/lb quiet fav on")
  eq(lastChat(wow), P .. "Favourites ring during quiet hours: on.")
  eq(LoginBellDB.settings.quietFav, true)
  online(wow, "Lia", "Lia", 10)
  eq(#game.sounds, 1)
  eq(game.sounds[1].id, 8960, "the favourite bell")
  online(wow, "Grumbash", "Grumbash", 10)
  eq(#game.sounds, 1, "everybody else stays silent")
  wow.slash("/lb quiet fav")
  eq(lastChat(wow), P .. "Favourites ring during quiet hours: off.", "no word switches")
  wow.slash("/lb quiet fav maybe")
  eq(lastChat(wow), P .. "/lb quiet 23:00-07:00 sets daily quiet hours without sound in your computer's time, /lb quiet off removes them, /lb quiet fav on lets favourites ring then.")
  eq(LoginBellDB.settings.quietFav, false)
end)

test("/lb quiet shows, sets, refuses and removes the quiet hours", function(wow)
  boot(wow)
  clockAt(12, 0)
  wow.slash("/lb quiet")
  eq(lastChat(wow), P .. "No quiet hours set. /lb quiet 23:00-07:00 sets them.")
  local format = P .. "Write quiet hours as start-end in your computer's time, for example /lb quiet 23:00-07:00 or /lb quiet 22-6. /lb quiet off removes them."
  wow.slash("/lb quiet 23")
  eq(lastChat(wow), format)
  wow.slash("/lb quiet 25:00-07:00")
  eq(lastChat(wow), format)
  wow.slash("/lb quiet tonight")
  eq(lastChat(wow), format)
  eq(LoginBellDB.quiet, nil, "nothing set by bad input")
  wow.slash("/lb quiet 7:00-07")
  eq(lastChat(wow), P .. "Start and end are the same (07:00). Quiet hours need two different times.")
  eq(LoginBellDB.quiet, nil)
  wow.slash("/lb quiet 07:00 - 9:30")
  eq(lastChat(wow), P .. "Quiet hours set: 07:00 to 09:30. The bell stays silent then, the chat line still appears.")
  local from = #wow.chat
  wow.slash("/lb quiet")
  eq(chatSince(wow, from), P .. "Quiet hours: 07:00 to 09:30.\n" .. P .. "Favourites ring during quiet hours: off.")
  wow.slash("/lb QUIET 9-17")
  eq(LoginBellDB.quiet.start, 540, "a new range replaces the old one")
  from = #wow.chat
  wow.slash("/lb quiet")
  eq(chatSince(wow, from), P .. "Quiet hours: 09:00 to 17:00, active now.\n" .. P .. "Favourites ring during quiet hours: off.")
  from = #wow.chat
  wow.slash("/lb")
  eq(wow.chat[from + 2], P .. "Quiet hours: 09:00 to 17:00, active now.", "the settings show them")
  wow.slash("/lb quiet OFF")
  eq(lastChat(wow), P .. "Quiet hours removed. The bell rings at any time again.")
  eq(LoginBellDB.quiet, nil)
  online(wow, "Ohm", "Ohm")
  eq(#game.sounds, 1, "rings at noon again")
end)

test("/lb test says when quiet hours run, and still plays the bell", function(wow)
  boot(wow)
  wow.slash("/lb quiet 23:00-07:00")
  clockAt(20, 0)
  wow.slash("/lb test")
  eq(lastChat(wow), P .. "This is the bell.", "not in the quiet hours")
  clockAt(23, 30)
  local from = #wow.chat
  wow.slash("/lb test")
  eq(chatSince(wow, from), P .. "This is the bell.\n" .. P .. "Quiet hours run now (23:00 to 07:00): people coming online show in chat without this sound.")
  eq(#game.sounds, 2, "the test always plays")
  from = #wow.chat
  wow.slash("/lb test fav")
  eq(chatSince(wow, from), P .. "This is the favourite bell.\n" .. P .. "Quiet hours run now (23:00 to 07:00): people coming online show in chat without this sound.")
  wow.slash("/lb quiet fav on")
  wow.slash("/lb test fav")
  eq(lastChat(wow), P .. "Quiet hours run now (23:00 to 07:00), but favourites still ring.")
  wow.slash("/lb test")
  eq(lastChat(wow), P .. "Quiet hours run now (23:00 to 07:00): people coming online show in chat without this sound.")
end)

test("saved data of 1.2 is kept; quiet hours survive a reload; broken ones are dropped", function(wow)
  local saved = { version = 2, settings = { sound = true, friends = false, guild = true, only = true }, favorites = { "Ohm", "Lia-Silvermoon" } }
  boot(wow, { friends = { "Ohm" } }, saved)
  eq(LoginBellDB, saved, "the same table")
  eq(saved.version, 3)
  eq(saved.settings.friends, false)
  eq(saved.settings.only, true)
  eq(saved.settings.quietFav, false)
  eq(#saved.favorites, 2)
  eq(saved.quiet, nil)
  online(wow, "Ohm", "Ohm")
  eq(#game.sounds, 1, "1.2 behaviour unchanged without quiet hours")
  wow.slash("/lb quiet 23-7")
  wow.slash("/lb quiet fav on")
  boot(wow, nil, LoginBellDB)
  eq(LoginBellDB.quiet.start, 1380, "kept after a reload")
  eq(LoginBellDB.quiet.stop, 420)
  eq(LoginBellDB.settings.quietFav, true)
  boot(wow, nil, { version = 3, quiet = { start = 1380, stop = "7" } })
  eq(LoginBellDB.quiet, nil, "a broken range is dropped")
  boot(wow, nil, { version = 3, quiet = "23-7", settings = { quietFav = "yes" } })
  eq(LoginBellDB.quiet, nil)
  eq(LoginBellDB.settings.quietFav, false)
end)

test("without a usable clock the bell rings as before", function(wow)
  boot(wow, { friends = { "Ohm", "Lia", "Mira" } })
  wow.slash("/lb quiet 0-23:59")
  date = nil
  online(wow, "Ohm", "Ohm")
  eq(#game.sounds, 1, "no date function")
  date = function() error("broken") end
  online(wow, "Lia", "Lia", 10)
  eq(#game.sounds, 2, "date fails")
  date = function() return SECRET end
  online(wow, "Mira", "Mira", 10)
  eq(#game.sounds, 3, "secret clock")
end)

test("German client: quiet hours in German", function(wow)
  german(wow, { friends = { "Ohm" } })
  clockAt(23, 30)
  wow.slash("/lb quiet")
  eq(lastChat(wow), P .. "Keine Ruhezeit festgelegt. /lb quiet 23:00-07:00 legt eine fest.")
  wow.slash("/lb quiet morgen")
  eq(lastChat(wow), P .. "Gib die Ruhezeit als Beginn-Ende in der Uhrzeit deines Computers an, zum Beispiel /lb quiet 23:00-07:00 oder /lb quiet 22-6. /lb quiet off entfernt sie.")
  wow.slash("/lb quiet 7-7")
  eq(lastChat(wow), P .. "Beginn und Ende sind gleich (07:00). Eine Ruhezeit braucht zwei verschiedene Uhrzeiten.")
  wow.slash("/lb quiet 23:00-07:00")
  eq(lastChat(wow), P .. "Ruhezeit festgelegt: 23:00 bis 07:00. Dann bleibt die Glocke stumm, die Zeile im Chat erscheint trotzdem.")
  local from = #wow.chat
  wow.slash("/lb quiet")
  eq(chatSince(wow, from), P .. "Ruhezeit: 23:00 bis 07:00, gerade aktiv.\n" .. P .. "Favoriten klingeln in der Ruhezeit: aus.")
  online(wow, "Ohm", "Ohm")
  eq(lastChat(wow), P .. "Freund online: |Hplayer:Ohm|h[Ohm]|h")
  eq(#game.sounds, 0)
  from = #wow.chat
  wow.slash("/lb test")
  eq(chatSince(wow, from), P .. "So klingt die Glocke.\n" .. P .. "Gerade läuft die Ruhezeit (23:00 bis 07:00): Wer online kommt, erscheint ohne diesen Sound im Chat.")
  wow.slash("/lb quiet fav on")
  eq(lastChat(wow), P .. "Favoriten klingeln in der Ruhezeit: an.")
  wow.slash("/lb test fav")
  eq(lastChat(wow), P .. "Gerade läuft die Ruhezeit (23:00 bis 07:00), aber Favoriten klingeln trotzdem.")
  clockAt(12, 0)
  wow.slash("/lb quiet")
  eq(wow.chat[#wow.chat - 1], P .. "Ruhezeit: 23:00 bis 07:00.")
  wow.slash("/lb quiet off")
  eq(lastChat(wow), P .. "Ruhezeit entfernt. Die Glocke klingelt wieder zu jeder Zeit.")
end)
