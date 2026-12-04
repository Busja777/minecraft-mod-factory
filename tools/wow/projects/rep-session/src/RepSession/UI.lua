local _, ns = ...
local L = ns.L

local GREEN, RED, GREY = "|cff40ff40", "|cffff6060", "|cff9d9d9d"

local ui

local function coloured(gained)
  if gained == 0 then return GREY .. "0|r" end
  return (gained > 0 and GREEN or RED) .. ns.Signed(gained) .. "|r"
end

-- 1.2: the rows for the other factions, below the watched one: a heading, one row per faction, "and N more".
function ns.OtherLines(others, hidden)
  local lines = {}
  if not others or (#others == 0 and (hidden or 0) == 0) then return lines end
  lines[1] = { L["Other factions"], "" }
  for _, v in ipairs(others) do
    local value = coloured(v.gained)
    if v.perHour then value = value .. " " .. GREY .. string.format(L["(%s per hour)"], ns.Signed(v.perHour)) .. "|r" end
    lines[#lines + 1] = { v.name .. " " .. GREY .. "(" .. v.standing .. ")|r", value }
  end
  if hidden and hidden > 0 then lines[#lines + 1] = { "", GREY .. string.format(L["and %d more"], hidden) .. "|r" } end
  return lines
end

-- 1.3: the past sessions as chat lines, newest first: one line per session with when it ended, how long it
-- lasted, the character and every faction's gain. nowTime: time() now.
function ns.HistoryLines(history, nowTime)
  local lines = {}
  if type(history) ~= "table" or #history == 0 then return lines end
  lines[1] = L["Past sessions"] .. ":"
  for _, entry in ipairs(history) do
    local ago = nowTime - entry.ended
    local played = ns.FormatDuration(entry.seconds)
    local head
    if ago < 60 then
      head = string.format(L["just now, played %s"], played)
    else
      head = string.format(L["%s ago, played %s"], ns.FormatDuration(ago), played)
    end
    if entry.char then head = head .. " " .. GREY .. "(" .. entry.char .. ")|r" end
    local parts = {}
    for _, f in ipairs(entry.factions) do parts[#parts + 1] = f.name .. " " .. coloured(f.gained) end
    if entry.more and entry.more > 0 then parts[#parts + 1] = GREY .. string.format(L["and %d more"], entry.more) .. "|r" end
    lines[#lines + 1] = head .. ": " .. table.concat(parts, ", ")
  end
  return lines
end

-- The four lines of the watched faction ({ label, value } each), since 1.2 followed by the other factions.
function ns.Lines(view, others, hidden)
  local lines = ns.WatchedLines(view)
  for _, line in ipairs(ns.OtherLines(others, hidden)) do lines[#lines + 1] = line end
  return lines
end

function ns.WatchedLines(view)
  if not view then
    return { { ns.GameText("FACTION", "Faction"), GREY .. L["No faction is watched. Pick one in the reputation panel."] .. "|r" } }
  end
  local gained = coloured(view.gained)
  local perHour = view.perHour and ns.Signed(view.perHour)
    or (GREY .. string.format(L["after %d minutes"], ns.MIN_SECONDS / 60) .. "|r")
  local nextText
  if view.maxed then
    nextText = GREY .. L["max"] .. "|r"
  elseif view.eta then
    nextText = string.format(L["%s to go, about %s"], ns.FormatNumber(view.needed), ns.FormatDuration(view.eta))
  else
    nextText = string.format(L["%s to go"], ns.FormatNumber(view.needed))
  end
  return {
    { ns.GameText("FACTION", "Faction"), view.name .. " " .. GREY .. "(" .. view.standing .. ")|r" },
    { L["This session"], gained .. " " .. GREY .. string.format(L["in %s"], ns.FormatDuration(view.seconds)) .. "|r" },
    { L["Per hour"], perHour },
    { L["Next standing"], nextText },
  }
end

local function text(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template)
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

local ROW, BASE_HEIGHT = 18, 142

-- One row of the window: a label on the left, its value on the right. Rows are made when first needed.
local function row(f, i)
  if f.lines[i] then return f.lines[i] end
  local y = -32 - (i - 1) * ROW
  local left = text(f, "GameFontNormalSmall")
  left:SetPoint("TOPLEFT", 14, y)
  local right = text(f, "GameFontHighlightSmall", "RIGHT")
  right:SetPoint("TOPRIGHT", -14, y)
  f.lines[i] = { left = left, right = right }
  return f.lines[i]
end

local function create()
  local ok, f = pcall(CreateFrame, "Frame", "RepSessionFrame", UIParent, "BasicFrameTemplateWithInset")
  if not ok then f = CreateFrame("Frame", "RepSessionFrame", UIParent) end
  f:SetSize(320, 142)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint()
    ns.db.point = { point, relativePoint, x, y }
  end)
  local p = ns.db.point
  if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER") end
  f:Hide()
  table.insert(UISpecialFrames, "RepSessionFrame") -- Escape closes the window

  local title = text(f, "GameFontHighlight", "CENTER")
  title:SetPoint("TOP", 0, -5)
  title:SetText(L["Rep Session"])

  f.lines = {}
  for i = 1, 4 do row(f, i) end

  local reset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  reset:SetSize(80, 22)
  reset:SetPoint("BOTTOM", 0, 10)
  reset:SetText(ns.GameText("RESET", "Reset"))
  reset:SetScript("OnClick", function() ns.Reset() end)
  f.reset = reset

  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt) -- the rate keeps changing while the window is open
    elapsed = elapsed + dt
    if elapsed >= 5 then
      elapsed = 0
      ns.Refresh()
    end
  end)
  f:SetScript("OnShow", function() ns.Refresh() end)
  return f
end

function ns.Refresh()
  if not ui or not ui:IsShown() then return end
  local lines = ns.Lines(ns.Current(), ns.CurrentOthers())
  for i = 1, #lines do row(ui, i) end
  for i, r in ipairs(ui.lines) do
    local line = lines[i]
    r.left:SetText(line and line[1] or "")
    r.right:SetText(line and line[2] or "")
    r.left:SetShown(line ~= nil)
    r.right:SetShown(line ~= nil)
  end
  -- The window grows with the other factions and shrinks back; four rows are always there.
  ui.rows = math.max(#lines, 4)
  ui:SetHeight(BASE_HEIGHT + (ui.rows - 4) * ROW)
end

function ns.Toggle()
  if not ns.db then return end
  ui = ui or create()
  if ui:IsShown() then ui:Hide() else ui:Show() end
end

local function print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Rep Session"] .. ":|r " .. msg)
end

function ns.Report()
  for _, line in ipairs(ns.Lines(ns.Current(), ns.CurrentOthers())) do
    if line[1] == "" then print(line[2])
    elseif line[2] == "" then print(line[1] .. ":")
    else print(line[1] .. ": " .. line[2]) end
  end
end

SLASH_REPSESSION1 = "/repsession"
SLASH_REPSESSION2 = "/rs"
SlashCmdList.REPSESSION = function(msg)
  local cmd = strtrim(msg or ""):lower()
  if cmd == "" then
    ns.Report()
  elseif cmd == "reset" then
    ns.Reset()
    print(L["Session started again."])
  elseif cmd == "history" then
    if not ns.db then return end
    local lines = ns.HistoryLines(ns.db.history, time())
    if #lines == 0 then print(L["No past sessions yet. A session is kept when you log out or start a new one."]) end
    for _, line in ipairs(lines) do print(line) end
  elseif cmd == "history clear" then
    if not ns.db then return end
    ns.db.history = {}
    print(L["History cleared."])
  elseif cmd == "show" then
    ns.Toggle()
  elseif cmd == "others on" or cmd == "others off" or cmd == "others" then
    if not ns.db then return end
    if cmd ~= "others" then ns.db.others = (cmd == "others on") end
    if ns.db.others then
      print(L["Other factions you gain reputation with are shown below the watched one."])
    else
      print(L["Only the watched faction is shown. /rs others on shows the others again."])
    end
    ns.Refresh()
  else
    print(L["/rs shows the watched faction in chat, /rs show opens the window, /rs reset starts a new session."])
    print(L["/rs others off shows only the watched faction, /rs others on every faction you gain reputation with."])
    print(L["/rs history lists your last sessions, /rs history clear deletes them."])
  end
end
