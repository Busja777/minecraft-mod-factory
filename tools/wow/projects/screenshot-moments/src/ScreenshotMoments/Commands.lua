local _, ns = ...
local L = ns.L

-- /smo shows the state of every moment and of the interface switch; on, off, test, the moment
-- switches and noui do the rest.

-- The state of one moment, with the word that switches it.
local function momentLine(key)
  local name = ns.MomentName(key)
  if ns.db.settings.moments[key] then
    return string.format(L["%s (/smo %s): on"], name, key)
  end
  return string.format(L["%s (/smo %s): off"], name, key)
end

-- 1.3: the state of the switch for screenshots without the interface, in the shape of a moment line.
local function nouiLine()
  local name = L["Without the interface"]
  if ns.db.settings.noui then
    return string.format(L["%s (/smo %s): on"], name, "noui")
  end
  return string.format(L["%s (/smo %s): off"], name, "noui")
end

local function list()
  for _, key in ipairs(ns.MOMENTS) do ns.Print(momentLine(key)) end
end

-- The global switch. When some moments are switched off, the list follows, so the line never
-- promises a moment that is off. With `full`, the list always follows.
local function status(full)
  local settings = ns.db.settings
  local moments = ns.MomentsState(settings)
  if not settings.on then
    ns.Print(L["Screenshots at special moments are off."])
  elseif moments == "all" then
    ns.Print(L["Screenshots at a level up, an achievement and epic loot are on."])
  elseif moments == "some" then
    ns.Print(L["Screenshots at special moments are on, but not at every moment:"])
    full = true
  else
    ns.Print(L["Screenshots are on, but every moment is switched off:"])
    full = true
  end
  if full then list() end
end

local function help()
  ns.Print(L["/smo on or /smo off switches the screenshots, /smo test takes a test screenshot. They are saved in the Screenshots folder of the game."])
  ns.Print(L["/smo level, /smo achievement or /smo loot with on or off after it switches one moment, for example /smo loot off."])
  ns.Print(L["/smo noui on takes the screenshots without the interface, /smo noui off with it. In combat the interface always stays in the picture."])
end

local function test()
  local answer = ns.Moment(L["test"])
  if answer == "wait" then
    local left = ns.WaitLeft(ns.state, GetTime())
    ns.Print(string.format(L["The last screenshot was just taken. Try again in %d seconds."], math.max(1, left)))
  elseif answer == "loading" then
    ns.Print(L["Not during a loading screen."])
  elseif ns.db.settings.noui then
    ns.Print(L["A test screenshot without the interface follows in a second."])
  else
    ns.Print(L["A test screenshot follows in a second."])
  end
end

-- "/smo level off": one moment on or off; "/smo level" shows it.
local function moment(key, value)
  if value ~= nil then ns.db.settings.moments[key] = value end
  ns.Print(momentLine(key))
  if not ns.db.settings.on then
    ns.Print(L["All screenshots are still off, /smo on switches them back on."])
  end
end

-- "/smo noui on": screenshots without the interface; "/smo noui" shows the switch.
local function noui(value)
  if value ~= nil then ns.db.settings.noui = value end
  ns.Print(nouiLine())
  if value == true then
    ns.Print(L["The interface is hidden for each screenshot and comes back right after. In combat it stays in the picture."])
  end
end

SLASH_SHOTMOMENTS1 = "/shotmoments"
SLASH_SHOTMOMENTS2 = "/smo"
SlashCmdList.SHOTMOMENTS = function(msg)
  if not ns.db then return end
  local action, key, value = ns.ParseCommand(strtrim(msg or ""))
  if action == "on" then
    ns.db.settings.on = true
    status()
  elseif action == "off" then
    ns.db.settings.on = false
    status()
  elseif action == "test" then
    test()
  elseif action == "moment" then
    moment(key, value)
  elseif action == "noui" then
    noui(value)
  else
    status(true)
    ns.Print(nouiLine())
    help()
  end
end
