local _, ns = ...
local L = ns.L

-- /gt prints the session, reset starts a new one, hide and show switch the small display,
-- goal and goals set, list and remove goals, price and prices (1.3) set, list and remove own prices.

local function goalsLine()
  local goals = ns.db and ns.db.goals or {}
  if #goals == 0 then return nil end
  local parts = {}
  for i, g in ipairs(goals) do parts[i] = ns.GoalText(g) end
  return L["Goals:"] .. " " .. table.concat(parts, ", ")
end

function ns.Report(now)
  now = now or GetTime()
  local s = ns.session
  ns.Print(ns.KindLine(s, "herb", now) .. ", " .. ns.KindLine(s, "ore", now) .. ".")
  local top = ns.Top(s, nil, ns.TOP)
  if #top > 0 then
    local parts = {}
    for i, item in ipairs(top) do parts[i] = ns.ItemText(item) end
    ns.Print(L["Most gathered:"] .. " " .. table.concat(parts, ", "))
  end
  local value = ns.ValueLine(ns.Value(), ns.Elapsed(s, now))
  if value then ns.Print(value) end
  local line = goalsLine()
  if line then ns.Print(line) end
end

local function listGoals()
  local line = goalsLine()
  if line then
    ns.Print(line)
  else
    ns.Print(L["No goals yet. /gt goal, then shift-click a herb or ore into chat and add the amount, for example 200."])
  end
end

local function goalHelp()
  ns.Print(L["/gt goal [item] 200 sets a goal, /gt goal [item] off removes it, /gt goals lists them, /gt goals clear removes all."])
end

local function goalCommand(rest)
  local goals = ns.db.goals
  local text, amount = ns.ParseGoal(rest)
  if not text then return goalHelp() end
  if not amount then
    ns.Print(string.format(L["The amount is a whole number from 1 to %d, or off."], ns.MAX_TARGET))
    return
  end
  local itemID, name, link = ns.ResolveItem(text, ns.session, goals)
  if not itemID then
    ns.Print(L["Gather Tally does not know this item. Shift-click it into chat, or gather it once first."])
    return
  end
  if amount == 0 then
    local g = ns.RemoveGoal(goals, itemID)
    if g then
      ns.Print(string.format(L["Goal removed: %s"], g.link or g.name))
    else
      ns.Print(L["There is no goal for this item."])
    end
    ns.Refresh()
    return
  end
  local old = ns.FindGoal(goals, itemID)
  local item = ns.session.items[itemID]
  local kind = (old and old.kind) or (item and item.kind) or ns.ItemKind(itemID)
  if not kind then
    ns.Print(L["Only herbs and ores can be goals: Gather Tally counts nothing else."])
    return
  end
  name = name or (item and item.name) or ns.ItemName(itemID)
  link = link or (item and item.link)
  local g, how = ns.SetGoal(goals, itemID, kind, name, link, amount)
  if not g then
    ns.Print(string.format(L["You already have %d goals. /gt goal [item] off removes one."], ns.MAX_GOALS))
    return
  end
  if how == "new" then
    ns.Print(string.format(L["New goal: %s. Everything you loot from now on counts, on any of your characters."], ns.GoalText(g)))
  else
    ns.Print(string.format(L["Goal changed: %s"], ns.GoalText(g)))
  end
  ns.Refresh()
end

-- 1.3: own prices ---------------------------------------------------------------------------------

local function priceHelp()
  ns.Print(L["/gt price [item] 12g 50s sets your own price for one, /gt price [item] off removes it, /gt prices lists them, /gt prices clear removes all."])
end

local function listPrices()
  local list = ns.PriceList(ns.db.prices)
  if #list == 0 then
    ns.Print(L["No own prices yet. Gather Tally uses vendor prices: what a merchant pays, not the auction house."])
    return
  end
  ns.Print(L["Your prices (for one, they replace the vendor price):"])
  for _, p in ipairs(list) do
    ns.Print(string.format(L["%s: %s"], p.link or p.name, ns.Money(p.copper)))
  end
end

local function priceCommand(rest)
  local prices = ns.db.prices
  local text, copper = ns.ParsePrice(rest)
  if not text then return priceHelp() end
  if not copper then
    ns.Print(L["The price is gold, silver and copper, for example 12g 50s or 75s, or off."])
    return
  end
  local itemID, name, link = ns.ResolveItem(text, ns.session, ns.db.goals, prices)
  if not itemID then
    ns.Print(L["Gather Tally does not know this item. Shift-click it into chat, or gather it once first."])
    return
  end
  if copper == 0 then
    local p = ns.RemovePrice(prices, itemID)
    if p then
      ns.Print(string.format(L["Your price for %s is removed, the vendor price counts again."], p.link or p.name))
    else
      ns.Print(L["You have no own price for this item."])
    end
    return
  end
  local old = prices[itemID]
  local item = ns.session.items[itemID]
  local kind = (old and old.kind) or (item and item.kind) or ns.ItemKind(itemID)
  if not kind then
    ns.Print(L["Only herbs and ores can have a price: Gather Tally counts nothing else."])
    return
  end
  name = name or (item and item.name) or ns.ItemName(itemID)
  link = link or (item and item.link)
  local p = ns.SetPrice(prices, itemID, kind, name, link, copper)
  ns.Print(string.format(L["Your price for %s: %s for one. It replaces the vendor price, on all your characters."],
    p.link or p.name, ns.Money(copper)))
end

SLASH_GATHERTALLY1 = "/gathertally"
SLASH_GATHERTALLY2 = "/gt"
SlashCmdList.GATHERTALLY = function(msg)
  if not ns.settings then return end
  msg = strtrim(msg or "")
  local word, rest = msg:match("^(%S+)%s*(.-)$")
  word = (word or ""):lower()
  local cmd = msg:lower()
  if cmd == "" then
    ns.Report()
    ns.Print(L["/gt reset starts a new session, /gt hide and /gt show hide or show the display, /gt goal sets a goal, /gt price sets your own price."])
  elseif cmd == "reset" then
    ns.Reset()
    ns.Print(L["New session started."])
  elseif cmd == "hide" then
    ns.settings.hidden = true
    ns.Refresh()
    ns.Print(L["The display is hidden. /gt show brings it back."])
  elseif cmd == "show" then
    ns.settings.hidden = false
    ns.Refresh()
    ns.Print(L["The display is shown while you have gathered something this session or have an open goal."])
  elseif cmd == "goals" or cmd == "goal" then
    listGoals()
    if cmd == "goal" then goalHelp() end
  elseif cmd == "goals clear" then
    local n = #ns.db.goals
    ns.db.goals = {}
    ns.Refresh()
    ns.Print(string.format(L["All goals removed (%d)."], n))
  elseif word == "goal" then
    goalCommand(rest)
  elseif cmd == "prices" or cmd == "price" then
    listPrices()
    if cmd == "price" then priceHelp() end
  elseif cmd == "prices clear" then
    local n = #ns.PriceList(ns.db.prices)
    ns.db.prices = {}
    ns.Print(string.format(L["All own prices removed (%d)."], n))
  elseif word == "price" then
    priceCommand(rest)
  else
    ns.Print(L["/gt shows this session, /gt reset starts a new one, /gt hide and /gt show hide or show the display, /gt goal sets a goal, /gt price sets your own price."])
  end
end
