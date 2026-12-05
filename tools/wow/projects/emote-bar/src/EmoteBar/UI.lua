local _, ns = ...
local L = ns.L

-- The bar: one button per emote, in rows of six. Drag it (on a button or the frame) anywhere unless it
-- is locked. It is a plain frame with plain buttons, no secure templates: an emote is not a protected
-- action, so the bar works the same in and out of combat and never needs to wait for combat to end.
-- 1.2: with two pages or more a small page button sits at the right end ("2/3"); a click shows the next
-- page, a right-click the one before. It is a plain button as well, so paging works in combat too.
-- The bar keeps the size of its fullest page, so it does not jump while paging.
-- 1.3: a dice button sits at the right end of the top row, left of the page button when there is one.
-- A click runs a random emote of the page on show (ns.RandomEmote), the same plain way as the emote
-- buttons, so it works in combat too. /emotebar random off hides it; the bar is narrower by it then.

local bar
local buttons = {}
local pager
local dice

local function savePosition(f)
  local point, _, relativePoint, x, y = f:GetPoint()
  ns.db.point = { point, relativePoint, x, y }
end

local dragging = false

local function startDrag()
  if not bar or ns.db.locked then return end
  dragging = true
  bar:StartMoving()
end

local function stopDrag()
  if not dragging then return end
  dragging = false
  bar:StopMovingOrSizing()
  savePosition(bar)
end

local function hint()
  return ns.db.locked and L["Locked. /emotebar lock unlocks it."] or L["Drag to move. /emotebar lock locks it."]
end

function ns.ShowButtonTooltip(button)
  local token = ns.db and ns.Page()[button.index]
  if not token then return end
  GameTooltip:SetOwner(button, "ANCHOR_TOP")
  GameTooltip:AddLine(ns.Command(ns.Index(), token))
  GameTooltip:AddLine(L["Click to use this emote on your target."], 1, 1, 1)
  GameTooltip:AddLine(hint(), 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

function ns.ShowBarTooltip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:AddLine(L["Emote Bar"])
  if #ns.Page() == 0 then
    GameTooltip:AddLine(L["Add an emote with /emotebar add wave."], 1, 1, 1)
  end
  GameTooltip:AddLine(hint(), 0.6, 0.6, 0.6)
  if #ns.pages < ns.MAX_PAGES then
    GameTooltip:AddLine(L["/emotebar page new starts another page of emotes."], 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

function ns.ShowPagerTooltip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:AddLine(string.format(L["Page %d of %d"], ns.db.page, #ns.pages))
  GameTooltip:AddLine(L["Click for the next page, right-click for the page before."], 1, 1, 1)
  GameTooltip:AddLine(hint(), 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

-- The page button was clicked: right-click goes back, every other click forward.
function ns.PagerClick(mouseButton)
  if not ns.db then return end
  ns.SetPage(ns.StepPage(ns.db.page, #ns.pages, mouseButton == "RightButton" and -1 or 1))
  if pager and GameTooltip.IsOwned and GameTooltip:IsOwned(pager) then ns.ShowPagerTooltip(pager) end
end

function ns.ShowDiceTooltip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:AddLine(L["Random emote"])
  GameTooltip:AddLine(L["Click for a random emote from the buttons on show, never the same one twice in a row."], 1, 1, 1)
  GameTooltip:AddLine(hint(), 0.6, 0.6, 0.6)
  GameTooltip:AddLine(L["/emotebar random off hides this button."], 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local function createDice()
  local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  b:SetSize(ns.DICE_WIDTH, ns.BUTTON_HEIGHT)
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnClick", function() ns.RandomEmote() end)
  b:SetScript("OnDragStart", startDrag)
  b:SetScript("OnDragStop", stopDrag)
  b:SetScript("OnEnter", function(self) ns.ShowDiceTooltip(self) end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("CENTER")
  icon:SetTexture("Interface\\Icons\\INV_Misc_Dice_01")
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.icon = icon
  dice = b
  return b
end

local function createPager()
  local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  b:SetSize(ns.PAGER_WIDTH, ns.BUTTON_HEIGHT)
  b:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -ns.PADDING, -ns.PADDING)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnClick", function(_, mouseButton) ns.PagerClick(mouseButton) end)
  b:SetScript("OnDragStart", startDrag)
  b:SetScript("OnDragStop", stopDrag)
  b:SetScript("OnEnter", function(self) ns.ShowPagerTooltip(self) end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  pager = b
  return b
end

local function createButton(i)
  local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  b.index = i
  b:SetSize(ns.BUTTON_WIDTH, ns.BUTTON_HEIGHT)
  b:SetPoint("TOPLEFT", bar, "TOPLEFT", ns.ButtonOffset(i))
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnClick", function(self) ns.Click(self.index) end)
  b:SetScript("OnDragStart", startDrag)
  b:SetScript("OnDragStop", stopDrag)
  b:SetScript("OnEnter", function(self) ns.ShowButtonTooltip(self) end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local text = b.GetFontString and b:GetFontString()
  if text then
    text:SetWidth(ns.BUTTON_WIDTH - 8) -- a long command is cut off with "..." instead of running over
    if text.SetWordWrap then text:SetWordWrap(false) end
  end
  buttons[i] = b
  return b
end

function ns.CreateBar()
  if bar then return bar end
  local f = CreateFrame("Frame", "EmoteBarFrame", UIParent)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", startDrag)
  f:SetScript("OnDragStop", stopDrag)
  f:SetScript("OnEnter", function(self) ns.ShowBarTooltip(self) end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local p = ns.db.point
  if type(p) == "table" and type(p[1]) == "string" then
    f:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
  else
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)
  end

  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  bg:SetColorTexture(0, 0, 0, 0.4)

  f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.empty:SetPoint("CENTER")
  f.empty:SetText(L["Emote Bar"])

  bar = f
  return f
end

-- Builds the buttons from the page on show and shows or hides the bar.
function ns.Refresh()
  if not bar then return end
  local list, index = ns.Page(), ns.Index()
  local paged = #ns.pages > 1
  local most = paged and ns.MostOnAPage(ns.pages) or #list
  bar:SetSize(ns.BarSize(most, paged, ns.db.dice))
  local right = -ns.PADDING -- the page button at the right end, the dice button left of it
  if paged then
    local b = pager or createPager()
    b:SetText(ns.db.page .. "/" .. #ns.pages)
    b:Show()
    right = right - ns.PAGER_WIDTH - ns.GAP
  elseif pager then
    pager:Hide()
  end
  if ns.db.dice then
    local d = dice or createDice()
    d:ClearAllPoints()
    d:SetPoint("TOPRIGHT", bar, "TOPRIGHT", right, -ns.PADDING)
    d:Show()
  elseif dice then
    dice:Hide()
  end
  -- the name of an empty bar sits in the middle of the room for the emote buttons, clear of the others
  local areaWidth, height = ns.BarSize(most)
  bar.empty:ClearAllPoints()
  bar.empty:SetPoint("CENTER", bar, "TOPLEFT", areaWidth / 2, -height / 2)
  for i = 1, math.max(#list, #buttons) do
    local token = list[i]
    if token then
      local b = buttons[i] or createButton(i)
      b:SetText(ns.Label(index, token))
      b:Show()
    elseif buttons[i] then
      buttons[i]:Hide()
    end
  end
  bar.empty:SetShown(#list == 0)
  bar:SetShown(not ns.db.hidden)
end

function ns.Bar() return bar end
function ns.Buttons() return buttons end
function ns.Pager() return pager end
function ns.Dice() return dice end
