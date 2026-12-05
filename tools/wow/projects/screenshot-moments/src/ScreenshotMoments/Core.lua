local _, ns = ...
local L = ns.L

-- Pure decisions: no frames, no events. Everything here runs outside the game in the tests.

ns.DELAY = 1  -- seconds between the moment and the screenshot, so the game's toast is in the picture
ns.GAP = 10   -- at most one screenshot in this many seconds
ns.EPIC = 4   -- Enum.ItemQuality.Epic; Legendary, Artifact and Heirloom are higher

-- Game texts of a loot chat line about the player, each with the English text as fallback for a
-- client without it. The longer one ("... x2") comes first.
ns.SELF_LOOT = {
  { "LOOT_ITEM_SELF_MULTIPLE", "You receive loot: %sx%d" },
  { "LOOT_ITEM_SELF", "You receive loot: %s" },
}

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A text the game has in the player's language (a GlobalStrings constant); the English one otherwise.
function ns.GameText(global, english)
  local text = _G[global]
  if type(text) ~= "string" or text == "" or ns.IsSecret(text) then return english end
  return text
end

-- A text read from the game; nil when it is secret, missing or empty.
function ns.CleanText(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "string" then return nil end
  local s = value:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

-- A level read from the game; nil when it is secret, missing or not a positive whole number.
function ns.CleanLevel(value)
  if value == nil or ns.IsSecret(value) or type(value) ~= "number" then return nil end
  if value ~= value or value < 1 or value > 1000 then return nil end
  return math.floor(value)
end

-- A format string of the game ("You receive loot: %s", also "%1$s") as an anchored Lua pattern.
-- A full stop at the end is optional: some clients write one, others do not.
function ns.FormatPattern(fmt)
  local s = fmt:gsub("%.$", "")
  s = s:gsub("%%%%", "\3"):gsub("%%%d*%$?s", "\1"):gsub("%%%d*%$?d", "\2")
  s = s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  s = s:gsub("\1", "(.+)"):gsub("\2", "(%%d+)"):gsub("\3", "%%%%")
  return "^" .. s .. "%.?$"
end

-- The patterns of the loot lines about the player, in the client's language.
function ns.LootPatterns()
  local out = {}
  for _, t in ipairs(ns.SELF_LOOT) do out[#out + 1] = ns.FormatPattern(ns.GameText(t[1], t[2])) end
  return out
end

-- The first item link in a text, or nil.
function ns.FirstLink(text)
  return text:match("(|c[^|]*|Hitem:[^|]*|h.-|h|r)") or text:match("(|Hitem:[^|]*|h.-|h)")
end

-- The item link of a loot line about the player; nil for other players' loot, other lines and
-- secret texts.
function ns.SelfLootLink(text, patterns)
  if type(text) ~= "string" or ns.IsSecret(text) then return nil end
  for _, pattern in ipairs(patterns) do
    if text:find(pattern) then return ns.FirstLink(text) end
  end
  return nil
end

-- True for an item quality of Epic or better; false for anything unknown or secret.
function ns.IsEpic(quality)
  if type(quality) ~= "number" or ns.IsSecret(quality) then return false end
  return quality >= ns.EPIC
end

-- What the chat line says about one moment.
function ns.LevelOccasion(level)
  level = ns.CleanLevel(level)
  if level then return string.format(L["level %d"], level) end
  return L["new level"]
end

function ns.AchievementOccasion(name)
  name = ns.CleanText(name)
  if name then return string.format(L["achievement %s"], name) end
  return L["achievement"]
end

function ns.LootOccasion(link)
  return string.format(L["epic loot %s"], link)
end

-- state = { last = time of the last screenshot planned, pending = { occasions } while one is
--           waiting for its delay, loading = true during a loading screen }
-- Decides about one moment at `now`:
--   "shoot"   a new screenshot is planned, take it after ns.DELAY;
--   "join"    a screenshot is already waiting, the moment is named in its chat line;
--   "wait"    the last screenshot is less than ns.GAP seconds ago;
--   "loading" a loading screen is up.
function ns.Offer(state, now, occasion)
  if state.loading then return "loading" end
  if state.pending then
    for _, o in ipairs(state.pending) do
      if o == occasion then return "join" end
    end
    state.pending[#state.pending + 1] = occasion
    return "join"
  end
  if state.last and now >= state.last and now - state.last < ns.GAP then return "wait" end
  state.last = now
  state.pending = { occasion }
  return "shoot"
end

-- Seconds until the next screenshot may be planned.
function ns.WaitLeft(state, now)
  if not state.last or now < state.last then return 0 end
  return math.max(0, math.ceil(ns.GAP - (now - state.last)))
end

-- The waiting moments, taken off the state; nil when there are none or a loading screen came up.
function ns.Take(state)
  local occasions = state.pending
  state.pending = nil
  if not occasions or state.loading then return nil end
  return occasions
end

function ns.SavedText(occasions)
  return string.format(L["Screenshot saved: %s."], table.concat(occasions, ", "))
end

function ns.FailedText(occasions)
  return string.format(L["The screenshot did not work: %s."], table.concat(occasions, ", "))
end

-- 1.2: each moment can be switched on or off on its own --------------------------------------------

-- The moments in the order the status lists them. The key is also the word of the slash command.
ns.MOMENTS = { "level", "achievement", "loot" }

-- Words a player may type for a moment; the plural and short forms are forgiven.
ns.MOMENT_WORDS = {
  level = "level", levels = "level", lvl = "level",
  achievement = "achievement", achievements = "achievement",
  loot = "loot",
}

-- The name of a moment in the status list.
function ns.MomentName(key)
  if key == "level" then return L["Level up"] end
  if key == "achievement" then return L["Achievement"] end
  return L["Epic loot"]
end

-- Brings saved settings of any version to the current one. Nothing saved is dropped: the global
-- switch of 1.0 stays as it is, a moment without a saved choice starts switched on.
function ns.Migrate(settings)
  if type(settings) ~= "table" then settings = {} end
  if settings.on == nil then settings.on = true end
  if type(settings.moments) ~= "table" then settings.moments = {} end
  for _, key in ipairs(ns.MOMENTS) do
    if type(settings.moments[key]) ~= "boolean" then settings.moments[key] = true end
  end
  -- 1.3: screenshots without the interface, off until the player switches it on
  if type(settings.noui) ~= "boolean" then settings.noui = false end
  return settings
end

-- True when a screenshot is wanted for this moment: the global switch and the moment's own one.
function ns.MomentOn(settings, key)
  if not settings or not settings.on then return false end
  return not (type(settings.moments) == "table" and settings.moments[key] == false)
end

-- How many moments are switched on: "all", "some" or "none" (the global switch is not counted).
function ns.MomentsState(settings)
  local n = 0
  for _, key in ipairs(ns.MOMENTS) do
    if not (type(settings.moments) == "table" and settings.moments[key] == false) then n = n + 1 end
  end
  if n == #ns.MOMENTS then return "all" end
  if n == 0 then return "none" end
  return "some"
end

-- Reads a slash command. → action, moment key, switch:
--   "on", "off", "test", "help"          the commands of 1.0;
--   "moment", key, true / false / nil    "/smo level off"; nil shows the moment's state;
--   "noui", nil, true / false / nil      "/smo noui on" (1.3); nil shows the state;
--   "help"                               also for a moment followed by an unknown word.
function ns.ParseCommand(msg)
  local words = {}
  for w in tostring(msg or ""):lower():gmatch("%S+") do words[#words + 1] = w end
  local first, second = words[1] or "", words[2]
  if first == "on" or first == "off" or first == "test" then return first end
  if first == "noui" then
    if second == nil then return "noui", nil, nil end
    if second == "on" then return "noui", nil, true end
    if second == "off" then return "noui", nil, false end
    return "help"
  end
  local key = ns.MOMENT_WORDS[first]
  if not key then return "help" end
  if second == nil then return "moment", key, nil end
  if second == "on" then return "moment", key, true end
  if second == "off" then return "moment", key, false end
  return "help"
end

-- 1.3: screenshots without the interface ------------------------------------------------------------

ns.UI_BACK = 2 -- seconds after which the interface comes back even when the game never answers

-- True when the interface is hidden for this screenshot: the player wants it, the game is not in
-- combat (hiding and showing UIParent is blocked then, so the screenshot keeps the interface) and the
-- interface is on screen (one the player hid by key is left alone, and so is never shown by us).
function ns.HideForShot(settings, inCombat, uiShown)
  if type(settings) ~= "table" or settings.noui ~= true then return false end
  if inCombat ~= false then return false end
  return uiShown == true
end
