local _, ns = ...
local L = ns.L

-- A small display with herbs and ores of the session and their rate per hour. It appears with the
-- first herb or ore of a session and can be dragged anywhere; the tooltip lists the top items.
-- 1.2: one more line per goal; the display is also shown while a goal is still open.
-- 1.3: the tooltip shows what the session is worth, split into vendor prices and your own prices.

local LINE = 14
local BASE_HEIGHT = 38

local display

local function savePosition(f)
  local point, _, relativePoint, x, y = f:GetPoint()
  ns.settings.point = { point, relativePoint, x, y }
end

function ns.ShowTooltip(owner)
  local now = GetTime()
  GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
  GameTooltip:AddLine(L["Gather Tally"])
  for _, kind in ipairs(ns.KINDS) do
    GameTooltip:AddLine(ns.KindLine(ns.session, kind, now), 1, 0.82, 0)
    for _, item in ipairs(ns.Top(ns.session, kind, ns.TOP)) do
      GameTooltip:AddDoubleLine(item.link or item.name, tostring(item.count), 1, 1, 1, 1, 1, 1)
    end
  end
  local v = ns.Value()
  if v.total > 0 then
    local rate = ns.PerHour(v.total, ns.Elapsed(ns.session, now))
    GameTooltip:AddDoubleLine(L["Value"], ns.Money(v.total), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Per hour"], rate and ns.Money(rate) or L["after 5 minutes"], 1, 1, 1, 1, 1, 1)
    if v.vendor > 0 then GameTooltip:AddDoubleLine(L["from vendor prices"], ns.Money(v.vendor), 1, 1, 1, 1, 1, 1) end
    if v.own > 0 then GameTooltip:AddDoubleLine(L["from your prices"], ns.Money(v.own), 1, 1, 1, 1, 1, 1) end
    if v.unpriced > 0 then
      GameTooltip:AddLine(string.format(L["%d without a price"], v.unpriced), 0.6, 0.6, 0.6)
    end
    if v.vendor > 0 then
      GameTooltip:AddLine(L["Vendor price: what a merchant pays, not the auction house."], 0.6, 0.6, 0.6)
    end
  end
  local goals = ns.db and ns.db.goals or {}
  if #goals > 0 then
    GameTooltip:AddLine(L["Goals:"], 1, 0.82, 0)
    for _, g in ipairs(goals) do
      local right = string.format(L["%d/%d"], g.done, g.target)
      if g.reached then
        GameTooltip:AddDoubleLine(g.link or g.name, right, 1, 1, 1, 0.25, 1, 0.25)
      else
        GameTooltip:AddDoubleLine(g.link or g.name, right, 1, 1, 1, 1, 1, 1)
      end
    end
  end
  GameTooltip:AddLine(L["Drag to move. /gt reset starts a new session."], 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

function ns.CreateDisplay()
  if display then return display end
  local f = CreateFrame("Frame", "GatherTallyFrame", UIParent)
  f:SetSize(170, BASE_HEIGHT)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    savePosition(self)
  end)
  f:SetScript("OnEnter", function(self) ns.ShowTooltip(self) end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local p = ns.settings.point
  if type(p) == "table" and p[1] then
    f:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
  else
    f:SetPoint("TOP", UIParent, "TOP", 0, -220)
  end

  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  bg:SetColorTexture(0, 0, 0, 0.5)

  f.herb = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.herb:SetPoint("TOP", 0, -6)
  f.ore = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.ore:SetPoint("TOP", 0, -20)
  f.goals = {}

  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt) -- the rate keeps changing while you travel
    elapsed = elapsed + dt
    if elapsed >= 5 then
      elapsed = 0
      ns.Refresh()
    end
  end)

  display = f
  return f
end

local function goalLine(i)
  local fs = display.goals[i]
  if not fs then
    fs = display:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOP", 0, -34 - LINE * (i - 1))
    display.goals[i] = fs
  end
  return fs
end

function ns.Refresh()
  if not display or not ns.settings then return end
  local goals = ns.db and ns.db.goals or {}
  local show = not ns.settings.hidden and (ns.Total(ns.session) > 0 or ns.OpenGoals(goals) > 0)
  display:SetShown(show)
  if not show then return end
  local now = GetTime()
  display.herb:SetText(ns.ShortLine(ns.session, "herb", now))
  display.ore:SetText(ns.ShortLine(ns.session, "ore", now))
  for i, g in ipairs(goals) do
    local fs = goalLine(i)
    fs:SetText(ns.GoalShort(g))
    fs:Show()
  end
  for i = #goals + 1, #display.goals do display.goals[i]:Hide() end
  display:SetHeight(BASE_HEIGHT + (#goals > 0 and (LINE * #goals + 2) or 0))
end
