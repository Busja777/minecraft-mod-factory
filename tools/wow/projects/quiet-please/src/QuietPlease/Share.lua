local _, ns = ...
local L = ns.L

-- 1.3: one window to share lists. "Export" shows the shared text already selected for copying (read
-- only); "Import" is an empty box to paste such a text into, and "Import list" puts its files on a list.
-- Nothing is ever sent to anyone: the player copies and pastes the text where they like.
-- The window has no global name (the addon keeps no named frame); Escape in the box, the close button
-- and a right-click close it.

local WIDTH, HEIGHT = 460, 300

local ui
local target -- the list name typed after /quiet import, nil for the name in the text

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
  f.import:SetText(L["Import list"])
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
  ui.title:SetText(string.format(L["%s: %s"], L["Quiet Please"], title))
  ui.hint:SetText(hint)
  ui.status:SetText("")
  ui.import:SetShown(mode == "import")
  ui:Show()
end

-- Shows a shared text (from ns.EncodeShare), selected so Ctrl+C copies it. msg is the line for chat.
function ns.ShowExport(text, msg)
  if not ns.db then return end
  open("export", L["Export"], L["Press Ctrl+C (Cmd+C on a Mac) to copy, then paste it into /quiet import on any account."])
  ui.content = text
  ui.box:SetText(text)
  ui.status:SetText(msg)
  ns.Print(msg)
  ui.box:SetFocus()
  ui.box:SetCursorPosition(0)
  ui.box:HighlightText()
end

-- Opens the empty import box. name is the list the files go to (nil: the name in the text).
function ns.ShowImport(name)
  if not ns.db then return end
  local hint
  if name then
    hint = string.format(L["Paste a shared list here and press Import list. The files go to list %s. Your own files and labels are never changed or deleted."], name)
  else
    hint = L["Paste a shared list here and press Import list. Your own files and labels are never changed or deleted."]
  end
  open("import", L["Import"], hint)
  target = name
  ui.content = nil
  ui.box:SetText("")
  ui.box:SetFocus()
end

-- The chat lines after an import: the report, or why nothing was imported.
function ns.ImportLines(report, why)
  if not report then
    if why == "empty" then return { L["There is nothing to import. Paste a shared list into the box first."] } end
    if why == "foreign" then return { L["This is not a list from Quiet Please. Nothing was imported."] } end
    if why == "newer" then return { L["This list comes from a newer version of Quiet Please. Update the addon, then try again."] } end
    if why == "full" then
      return { string.format(L["You have %d lists, the most there can be. Nothing was imported; delete a list, or import onto one of yours with /quiet import followed by its name."], ns.MAX_LISTS) }
    end
    return { L["The text is broken or incomplete. Nothing was imported. Copy the whole text again."] }
  end
  local lines = {}
  if report.created then
    lines[1] = string.format(L["List %s started with %d sound files."], report.name, report.added)
  else
    lines[1] = string.format(L["Added to list %s: %d sound files."], report.name, report.added)
  end
  if report.same > 0 then
    lines[#lines + 1] = string.format(L["Already on list %s, skipped: %d."], report.name, report.same)
  end
  local list = ns.db.lists[report.name]
  if report.added > 0 then
    if not list.on then
      lines[#lines + 1] = string.format(L["List %s is off, /quiet on %s mutes it."], report.name, report.name)
    elseif not ns.db.enabled then
      lines[#lines + 1] = string.format(L["List %s is on. It is muted when you type /quiet on."], report.name)
    elseif not ns.CanMute() then
      lines[#lines + 1] = L["This client cannot mute sound files, the list is only saved."]
    else
      lines[#lines + 1] = string.format(L["List %s is on: %d sound files muted."], report.name, ns.Count(list.ids))
    end
  end
  return lines
end

-- "Import list": the text stays in the box, so a second press only reports "already on the list".
function ns.ImportFromBox()
  if not ui or not ns.db then return end
  local report, why = ns.ImportShare(ns.db.lists, ui.box:GetText(), target)
  if report then ns.Sync() end
  local lines = ns.ImportLines(report, why)
  for _, line in ipairs(lines) do ns.Print(line) end
  ui.status:SetText(table.concat(lines, " "))
end

function ns.ShareWindow() return ui end
function ns.ImportTarget() return target end
