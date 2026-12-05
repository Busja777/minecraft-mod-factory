local _, ns = ...
local L = ns.L

-- /lb shows the settings, /lb sound, /lb friends, /lb guild and /lb only switch them, /lb test plays the bell.
-- 1.2: /lb fav add Name, /lb fav remove Name and /lb fav (or /lb fav list) keep the favourites list.
-- 1.3: /lb quiet 23:00-07:00 sets daily quiet hours, /lb quiet off removes them, /lb quiet shows them,
--      /lb quiet fav on|off lets favourites ring during them.

local function favHelp()
  ns.Print(L["/lb fav add Name and /lb fav remove Name change your favourites, /lb fav lists them, /lb only on lets only favourites ring, /lb test fav plays their bell."])
end

local function quietHelp()
  ns.Print(L["/lb quiet 23:00-07:00 sets daily quiet hours without sound in your computer's time, /lb quiet off removes them, /lb quiet fav on lets favourites ring then."])
end

local function help()
  ns.Print(L["/lb sound, /lb friends and /lb guild switch the sound, friends and guild members on or off (add on or off to set it), /lb test plays the bell."])
  favHelp()
  quietHelp()
end

local function word(v) return v and L["on"] or L["off"] end

-- "Quiet hours: 23:00 to 07:00." with "(active now)" while they run; nothing when none are set.
local function quietLine()
  local q = ns.db.quiet
  if not q then return end
  local text = ns.QuietNow() and L["Quiet hours: %s to %s, active now."] or L["Quiet hours: %s to %s."]
  ns.Print(string.format(text, ns.ClockText(q.start), ns.ClockText(q.stop)))
end

local function quietFormat()
  ns.Print(L["Write quiet hours as start-end in your computer's time, for example /lb quiet 23:00-07:00 or /lb quiet 22-6. /lb quiet off removes them."])
end

local function quiet(rest)
  local sub, more = rest:match("^(%S*)%s*(.-)$")
  sub = sub:lower()
  if sub == "" then
    if ns.db.quiet then
      quietLine()
      ns.Print(string.format(L["Favourites ring during quiet hours: %s."], word(ns.db.settings.quietFav)))
    else
      ns.Print(L["No quiet hours set. /lb quiet 23:00-07:00 sets them."])
    end
  elseif sub == "off" then
    ns.db.quiet = nil
    ns.Print(L["Quiet hours removed. The bell rings at any time again."])
  elseif sub == "fav" or sub == "favourite" or sub == "favorite" then
    local value = ns.Switch(more, ns.db.settings.quietFav)
    if value == nil then return quietHelp() end
    ns.db.settings.quietFav = value
    ns.Print(string.format(L["Favourites ring during quiet hours: %s."], word(value)))
  else
    local start, stop, same = ns.ParseQuiet(rest)
    if start then
      ns.db.quiet = { start = start, stop = stop }
      ns.Print(string.format(L["Quiet hours set: %s to %s. The bell stays silent then, the chat line still appears."],
        ns.ClockText(start), ns.ClockText(stop)))
    elseif stop == "same" then
      ns.Print(string.format(L["Start and end are the same (%s). Quiet hours need two different times."], ns.ClockText(same)))
    else
      quietFormat()
    end
  end
end

local function emptyWarning()
  if ns.db.settings.only and ns.CountFavorites(ns.db.favorites) == 0 then
    ns.Print(L["Only favourites ring, but your list is empty. /lb fav add Name adds one."])
  end
end

local function status()
  ns.Print(ns.StatusText(ns.db.settings, ns.db.favorites))
  quietLine()
  emptyWarning()
end

local function listFavorites()
  local names = {}
  for _, name in ipairs(ns.db.favorites) do
    if type(name) == "string" and not ns.IsSecret(name) and name ~= "" then names[#names + 1] = name end
  end
  if #names == 0 then
    ns.Print(L["You have no favourites yet. /lb fav add Name adds one."])
  else
    ns.Print(string.format(L["Your favourites (%d): %s."], #names, table.concat(names, ", ")))
  end
end

local function favourites(rest)
  local sub, name = rest:match("^(%S*)%s*(.-)$")
  sub = sub:lower()
  if sub == "" or sub == "list" then
    listFavorites()
  elseif sub == "add" then
    local result, clean = ns.AddFavorite(ns.db.favorites, name)
    if result == "added" then
      ns.Print(string.format(L["Added to your favourites: %s."], clean))
    elseif result == "exists" then
      ns.Print(string.format(L["%s is already a favourite."], clean))
    elseif result == "full" then
      ns.Print(string.format(L["Your favourites are full (%d names). /lb fav remove Name makes room."], ns.FAV_MAX))
    else
      ns.Print(L["/lb fav add needs a name, for example /lb fav add Ohm or, for one realm only, /lb fav add Ohm-Silvermoon."])
    end
  elseif sub == "remove" then
    local clean = ns.CleanName(name)
    if not clean then return favHelp() end
    local removed = ns.RemoveFavorite(ns.db.favorites, clean)
    if #removed == 0 then
      ns.Print(string.format(L["%s is not on your favourites."], clean))
    else
      ns.Print(string.format(L["Removed from your favourites: %s."], table.concat(removed, ", ")))
    end
  else
    favHelp()
  end
end

local SWITCHES = { sound = true, friends = true, guild = true, only = true }

SLASH_LOGINBELL1 = "/loginbell"
SLASH_LOGINBELL2 = "/lb"
SlashCmdList.LOGINBELL = function(msg)
  if not ns.db then return end
  local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "" then
    status()
    help()
  elseif SWITCHES[cmd] then
    local value = ns.Switch(rest, ns.db.settings[cmd])
    if value == nil then return help() end
    ns.db.settings[cmd] = value
    status()
  elseif cmd == "fav" or cmd == "favourite" or cmd == "favorite" then
    favourites(rest)
  elseif cmd == "quiet" then
    quiet(rest)
  elseif cmd == "test" then
    local favourite = rest:lower() == "fav"
    ns.PlayBell(favourite)
    if favourite and ns.db.settings.sound then
      ns.Print(L["This is the favourite bell."])
    elseif favourite then
      ns.Print(L["This is the favourite bell. The sound is off, /lb sound switches it on."])
    elseif ns.db.settings.sound then
      ns.Print(L["This is the bell."])
    else
      ns.Print(L["This is the bell. The sound is off, /lb sound switches it on."])
    end
    if ns.QuietNow() then
      local q = ns.db.quiet
      local text = (favourite and ns.db.settings.quietFav)
        and L["Quiet hours run now (%s to %s), but favourites still ring."]
        or L["Quiet hours run now (%s to %s): people coming online show in chat without this sound."]
      ns.Print(string.format(text, ns.ClockText(q.start), ns.ClockText(q.stop)))
    end
  else
    help()
  end
end
