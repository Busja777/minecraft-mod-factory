local _, ns = ...
local L = ns.L

-- Reads and writes the camera CVar, waits for the end of combat, saves and loads camera positions.

ns.pending = nil   -- CVar value waiting for the end of combat
ns.pendingSay = false -- tell the player when the waiting value is written (not for quiet mount switches)
ns.mounted = false -- 1.3: the player is on a mount (last seen)
ns.mountActive = false -- 1.3: the mount factor is in use (mounted with a mount factor set)
local writing = false
local watching = false -- changes from the game's settings are noticed only after the login has settled

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff" .. L["Camera Plus"] .. ":|r " .. msg)
end

function ns.ReadCVar()
  local value
  if C_CVar and C_CVar.GetCVar then
    value = C_CVar.GetCVar(ns.CVAR)
  elseif GetCVar then
    value = GetCVar(ns.CVAR)
  end
  if ns.ToNumber(value) then return value end
  return nil
end

local function writeCVar(value)
  local set = (C_CVar and C_CVar.SetCVar) or SetCVar
  if not set then return false end
  writing = true
  local ok, result = pcall(set, ns.CVAR, value)
  writing = false
  return ok and result ~= false
end

local function gameDefault()
  local value = C_CVar and C_CVar.GetCVarDefault and C_CVar.GetCVarDefault(ns.CVAR)
  if ns.ToNumber(value) then return value end
  return nil
end

function ns.InCombat()
  return InCombatLockdown ~= nil and InCombatLockdown() and true or false
end

-- Puts a value into the CVar now, or after combat. Returns "done", "queued" or "failed".
-- quiet: no "combat is over" message for this value (mount switches, login).
function ns.Write(value, quiet)
  if ns.InCombat() then
    ns.pending = value
    ns.pendingSay = ns.pendingSay or not quiet
    return "queued"
  end
  ns.pending = nil
  ns.pendingSay = false
  if ns.Same(ns.ReadCVar(), value) then return "done" end
  if writeCVar(value) then return "done" end
  return "failed"
end

local function report(result, doneText)
  if result == "queued" then
    ns.Print(L["You are in combat. The camera changes when combat ends."])
  elseif result == "failed" then
    ns.Print(L["The game did not accept the change. Try again in a moment."])
  else
    ns.Print(doneText)
  end
end

-- Camera Plus holds the CVar (the normal setting is on, or the mount factor is in use).
function ns.Holding()
  return ns.Target(ns.db, ns.mountActive) ~= nil
end

-- Brings the CVar to what the settings want now. wasHolding: Camera Plus held the CVar before the change.
-- Taking it over remembers the player's own value; letting go puts that value back.
-- Returns the result of ns.Write (nil when nothing had to change) and the restored value, if any.
local function settle(wasHolding, quiet)
  local db = ns.db
  local target = ns.Target(db, ns.mountActive)
  if target == nil then
    if not wasHolding then return nil end
    local value = ns.RestoreValue(db.previous, gameDefault())
    db.previous = nil
    return ns.Write(value, quiet), value
  end
  if not wasHolding then
    -- A restore still waiting for the end of combat is the real value from before.
    local before = ns.pending or ns.ReadCVar()
    db.previous = ns.ToNumber(before) and before or nil
  end
  return ns.Write(ns.FormatFactor(target), quiet)
end

local function mountNote()
  if ns.mountActive then
    ns.Print(string.format(L["You are mounted: the camera stays at factor %s until you dismount."], ns.FormatFactor(ns.db.mount)))
  end
end

function ns.Enable(factor)
  local db = ns.db
  local was = ns.Holding()
  db.on = true
  db.factor = factor
  local result = settle(was)
  report(result, string.format(L["Maximum camera distance is on (factor %s). Scroll out to use it."], ns.FormatFactor(factor)))
  mountNote()
end

function ns.Disable()
  local db = ns.db
  if not db.on then
    ns.Print(L["Maximum camera distance is already off."])
    return
  end
  db.on = false
  local result, value = settle(true)
  if value then
    report(result, string.format(L["Maximum camera distance is off. The game's value %s is back."], ns.FormatFactor(ns.ToNumber(value))))
  else
    report(result, L["Maximum camera distance is off."])
    mountNote()
  end
end

-- 1.3: the factor while mounted (a number), or "off".
function ns.SetMount(factor)
  local db = ns.db
  if factor == "off" then
    if not db.mount then
      ns.Print(L["The camera on mounts is already off."])
      return
    end
    local was = ns.Holding()
    db.mount = nil
    ns.mountActive = false
    report(settle(was), L["The camera on mounts is off. On a mount the camera follows your normal setting again."])
    return
  end
  local was = ns.Holding()
  db.mount = factor
  ns.mountActive = ns.mounted
  report(settle(was), string.format(L["On a mount the camera zooms out up to factor %s, on foot your normal setting applies."], ns.FormatFactor(factor)))
end

-- 1.3: the player got on or off a mount (or the login settled): switch between the two factors. Quiet.
local function mountedNow()
  if not IsMounted then return false end
  local mounted = IsMounted()
  if ns.IsSecret(mounted) then return ns.mounted end
  return mounted and true or false
end

function ns.SyncMount()
  local db = ns.db
  if not db then return end
  local mounted = mountedNow()
  if mounted == ns.mounted then return end
  local was = ns.Holding()
  ns.mounted = mounted
  ns.mountActive = mounted and db.mount ~= nil
  settle(was, true)
end

-- One key for both (1.2): switches on with the factor chosen last (2.6 unless /cplus far 2.2 picked
-- another), or switches off and puts back the old distance.
function ns.Toggle()
  local db = ns.db
  if db.on then
    ns.Disable()
  else
    ns.Enable(db.factor)
  end
end

-- Keeps the CVar at the saved factor (after loading screens). Quiet.
local function reapply()
  local db = ns.db
  if not db then return end
  ns.SyncMount()
  local target = ns.Target(db, ns.mountActive)
  if target then ns.Write(ns.FormatFactor(target), true) end
end

-- The player moved the game's own camera distance slider while Camera Plus was on: leave their choice alone.
local function onCVarUpdate(name)
  if not watching or writing or name ~= ns.CVAR then return end
  local db = ns.db
  if not db or ns.pending then return end
  local target = ns.Target(db, ns.mountActive)
  if not target then return end
  local current = ns.ReadCVar()
  if not current or ns.Same(current, ns.FormatFactor(target)) then return end
  db.on = false
  ns.mountActive = false -- the mount factor waits for the next time the player mounts
  db.previous = nil
  ns.Print(L["The camera distance was changed in the game's settings. Camera Plus is off and keeps that value."])
end

local function onCombatEnd()
  local value = ns.pending
  if not value then return end
  local say = ns.pendingSay
  local result = ns.Write(value, true)
  if result == "done" then
    if say then ns.Print(L["Combat is over, the camera change is done."]) end
  elseif result == "failed" then
    ns.Print(L["The game did not accept the change. Try again in a moment."])
  end
end

function ns.CharKey()
  return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

function ns.SavedSlots()
  local key = ns.CharKey()
  ns.db.views[key] = ns.db.views[key] or {}
  return ns.db.views[key]
end

function ns.SaveSlot(text)
  local view, slot = ns.ViewFor(text)
  if not view then
    ns.Print(L["Choose a slot from 1 to 3, for example /cplus save 1."])
    return
  end
  if not SaveView then
    ns.Print(L["This game version cannot save camera positions."])
    return
  end
  SaveView(view)
  ns.SavedSlots()[slot] = true
  ns.Print(string.format(L["Camera position %d saved. /cplus %d brings it back."], slot, slot))
end

function ns.LoadSlot(text)
  local view, slot = ns.ViewFor(text)
  if not view then
    ns.Print(L["Choose a slot from 1 to 3, for example /cplus 1."])
    return
  end
  if not ns.SavedSlots()[slot] then
    ns.Print(string.format(L["Slot %d is empty. Save the current camera with /cplus save %d first."], slot, slot))
    return
  end
  if not SetView then
    ns.Print(L["This game version cannot load camera positions."])
    return
  end
  SetView(view)
end

function ns.ForgetSlot(text)
  local _, slot = ns.ViewFor(text)
  if not slot then
    ns.Print(L["Choose a slot from 1 to 3, for example /cplus forget 1."])
    return
  end
  ns.SavedSlots()[slot] = nil
  ns.Print(string.format(L["Slot %d is empty again."], slot))
end

local function onLogin()
  local db = ns.CleanSettings(CameraPlusDB)
  ns.db = db
  CameraPlusDB = db
  -- A remembered old value without "on" means the mount factor was in use at logout (the game keeps the
  -- CVar across sessions): Camera Plus still holds the CVar and puts that value back once on foot.
  local was = db.on or db.previous ~= nil
  ns.mounted = mountedNow()
  ns.mountActive = ns.mounted and db.mount ~= nil
  settle(was, true)
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame

frame:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    onLogin()
  elseif event == "PLAYER_ENTERING_WORLD" then
    -- The game may load its own camera settings late; set ours again, then start noticing slider changes.
    reapply()
    watching = true
  elseif event == "PLAYER_REGEN_ENABLED" then
    onCombatEnd()
  elseif event == "CVAR_UPDATE" then
    onCVarUpdate(...)
  elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
    ns.SyncMount()
  end
end)

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "CVAR_UPDATE",
  "PLAYER_MOUNT_DISPLAY_CHANGED" }) do
  pcall(frame.RegisterEvent, frame, event)
end
