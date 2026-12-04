local _, ns = ...
local L = ns.L

-- 1.3: one window to share notes. "Export" shows the export text already selected for copying (read
-- only); "Import" is an empty box to paste such a text into, and "Import notes" adds its notes.
-- Nothing is ever sent to anyone: the player copies and pastes the text where they like.
-- The window has no global name (Zone Notes keeps its one named frame); Escape in the box, the close
-- button and a right-click close it.

local WIDTH, HEIGHT = 460, 300

local ui

local function create()
  local ok, f = pcall(CreateFrame, "Frame", nil, UIParent, "BasicFrameTemplateWithInset")
  if not ok then f = CreateFrame("Frame", nil, UIParent) end
  f:SetSize(WIDTH, HEIGHT)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  f:SetScript("OnMouseUp", function(self, button)
    if button == "RightButton" then self:Hide() end
  end)
  f:Hide()

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.title:SetPoint("TOP", 0, -5)

  f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.hint:SetPoint("TOPLEFT", 16, -32)
  f.hint:SetPoint("TOPRIGHT", -16, -32)
  f.hint:SetJustifyH("LEFT")

  local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 16, -62)
  scroll:SetPoint("BOTTOMRIGHT", -34, 66)

  local box = CreateFrame("EditBox", nil, scroll)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetMaxLetters(0)
  if ChatFontNormal then box:SetFontObject(ChatFontNormal) end
  box:SetWidth(WIDTH - 60)
  box:SetScript("OnEscapePressed", function() f:Hide() end)
  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput and f.mode == "export" then -- the export is read only: put it back and select it
      self:SetText(f.content or "")
      self:HighlightText()
    end
  end)
  scroll:SetScrollChild(box)
  f.box = box

  f.import = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.import:SetSize(160, 22)
  f.import:SetText(L["Import notes"])
  f.import:SetPoint("BOTTOMRIGHT", -16, 36)
  f.import:SetScript("OnClick", function() ns.ImportFromBox() end)

  f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.status:SetPoint("BOTTOMLEFT", 16, 12)
  f.status:SetPoint("BOTTOMRIGHT", -16, 12)
  f.status:SetJustifyH("LEFT")

  f:SetScript("OnHide", function() box:ClearFocus() end)
  return f
end

local function open(mode, title, hint)
  ui = ui or create()
  ui.mode = mode
  ui.title:SetText(string.format(L["%s: %s"], L["Zone Notes"], title))
  ui.hint:SetText(hint)
  ui.status:SetText("")
  ui.import:SetShown(mode == "import")
  ui:Show()
end

-- Shows an export text (from ns.EncodeExport), selected so Ctrl+C copies it.
function ns.ShowExport(text, count)
  if not ns.db then return end
  open("export", L["Export"], L["Press Ctrl+C (Cmd+C on a Mac) to copy, then paste it into /zn import on any character."])
  ui.content = text
  ui.box:SetText(text)
  local msg = string.format(L["Notes ready to copy: %d."], count)
  ui.status:SetText(msg)
  ns.Print(msg)
  ui.box:SetFocus()
  ui.box:SetCursorPosition(0)
  ui.box:HighlightText()
end

function ns.ShowImport()
  if not ns.db then return end
  open("import", L["Import"], L["Paste an export here and press Import notes. Your own notes are never changed or deleted."])
  ui.content = nil
  ui.box:SetText("")
  ui.box:SetFocus()
end

-- The chat lines after an import: the report, or why nothing was imported.
function ns.ImportLines(report, why)
  if not report then
    if why == "empty" then return { L["There is nothing to import. Paste an export into the box first."] } end
    if why == "foreign" then return { L["This is not a Zone Notes export. Nothing was imported."] } end
    if why == "newer" then return { L["This export comes from a newer version of Zone Notes. Update the addon, then try again."] } end
    return { L["The text is broken or incomplete. Nothing was imported. Copy the whole export again."] }
  end
  local lines = { string.format(L["Notes imported: %d. Zones with new notes: %d."], report.added, report.zones) }
  if report.same > 0 then lines[#lines + 1] = string.format(L["Already there, skipped: %d."], report.same) end
  if report.full > 0 then
    lines[#lines + 1] = string.format(L["Skipped because the zone already has %d notes: %d."], ns.MAX_NOTES, report.full)
  end
  return lines
end

-- "Import notes": the text stays in the box, so a second press only reports "already there".
function ns.ImportFromBox()
  if not ui or not ns.db then return end
  local report, why = ns.ImportText(ns.Zones(), ui.box:GetText())
  local lines = ns.ImportLines(report, why)
  for _, line in ipairs(lines) do ns.Print(line) end
  ui.status:SetText(table.concat(lines, " "))
  if report and report.added > 0 then ns.Refresh(nil) end
end

function ns.ShareWindow() return ui end
