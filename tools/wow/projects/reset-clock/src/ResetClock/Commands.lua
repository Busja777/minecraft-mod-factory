local _, ns = ...
local L = ns.L

-- /resetclock prints both countdowns and the timers; timer, cancel and window do the rest.

local function help()
  ns.Print(L["/resetclock timer 10m tea starts a timer with a label (up to 5 at once), /resetclock timer lists them, /resetclock cancel stops one (cancel 2, cancel tea or cancel all), /resetclock window opens the window."])
end

local function printTimers()
  for _, line in ipairs(ns.TimerLines(ns.Timers(), ns.Now())) do ns.Print(line) end
end

local function countdowns()
  ns.Print(ns.ResetText(L["Daily reset"], ns.DailySeconds()))
  ns.Print(ns.ResetText(L["Weekly reset"], ns.WeeklySeconds()))
  if #ns.Timers() > 0 then printTimers() end
end

local function timer(rest)
  if rest == "" then
    printTimers()
    return
  end
  local seconds, label = ns.ParseTimerArgs(rest)
  if not seconds then
    ns.Print(ns.InvalidText(label))
    return
  end
  local started, running = ns.StartTimer(seconds, label)
  if not started then
    ns.Print(ns.FullText())
    return
  end
  ns.Print(ns.StartedText(started, running))
end

local function cancel(rest)
  local gone, why = ns.CancelTimers(rest)
  if gone then ns.Print(ns.StoppedText(gone)) else ns.Print(ns.PickText(why, ns.Timers(), rest)) end
end

SLASH_RESETCLOCK1 = "/resetclock"
SlashCmdList.RESETCLOCK = function(msg)
  if not ns.db then return end
  local word, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  word = word:lower()
  if word == "" then
    countdowns()
  elseif word == "timer" then
    timer(rest)
  elseif word == "cancel" then
    cancel(rest)
  elseif word == "window" then
    ns.Toggle()
  else
    help()
  end
end
