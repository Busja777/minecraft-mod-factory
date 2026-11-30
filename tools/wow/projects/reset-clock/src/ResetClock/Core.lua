local _, ns = ...
local L = ns.L

-- Pure logic: no frames, no events. Everything here runs outside the game in the tests.

ns.MIN_TIMER = 1          -- seconds
ns.MAX_TIMER = 24 * 3600  -- a timer runs at most one day
ns.MAX_LABEL = 40         -- characters of a timer's label
ns.MAX_TIMERS = 5         -- 1.2: timers that can run at the same time

local UNIT = { h = 3600, m = 60, s = 1 }

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- "2d 5h", "3h 12m", "9m 30s", "45s". Below zero counts as zero; fractions are cut off.
function ns.FormatDuration(seconds)
  seconds = math.floor(seconds or 0)
  if seconds < 0 then seconds = 0 end
  local d = math.floor(seconds / 86400)
  local h = math.floor(seconds / 3600) % 24
  local m = math.floor(seconds / 60) % 60
  local s = seconds % 60
  if d > 0 then return string.format(L["%dd %dh"], d, h) end
  if h > 0 then return string.format(L["%dh %dm"], h, m) end
  if m > 0 then return string.format(L["%dm %ds"], m, s) end
  return string.format(L["%ds"], s)
end

-- "10m", "1h30m", "90s", "1h 30m"; a plain number means minutes.
-- Returns seconds, or nil and the reason: "invalid", "short" or "long".
function ns.ParseDuration(text)
  local s = tostring(text or ""):lower():gsub("%s+", "")
  if s == "" then return nil, "invalid" end
  local total
  if s:match("^%d+$") then
    total = tonumber(s) * 60
  else
    local seen, rest = {}, s
    total = 0
    while rest ~= "" do
      local n, unit, after = rest:match("^(%d+)([hms])(.*)$")
      if not n or seen[unit] then return nil, "invalid" end
      seen[unit] = true
      total = total + tonumber(n) * UNIT[unit]
      rest = after
    end
  end
  if total < ns.MIN_TIMER then return nil, "short" end
  if total > ns.MAX_TIMER then return nil, "long" end
  return total
end

-- A label is plain text: no chat escape codes, no line breaks, at most MAX_LABEL characters.
function ns.CleanLabel(text)
  local label = tostring(text or ""):gsub("|", ""):gsub("[%c]", " "):gsub("%s+", " ")
  label = label:gsub("^ ", ""):gsub(" $", "")
  if #label > ns.MAX_LABEL then
    -- Cut on a whole character: never inside the bytes of a UTF-8 letter.
    local cut = ns.MAX_LABEL
    while cut > 0 and (label:byte(cut + 1) or 0) >= 128 and label:byte(cut + 1) < 192 do cut = cut - 1 end
    label = label:sub(1, cut):gsub(" $", "")
  end
  if label == "" then return nil end
  return label
end

-- "1h 30m tea break" -> 5400, "tea break". The leading words made of digits and h/m/s are the
-- duration, the rest is the label. Returns nil and the reason when the duration is not valid.
function ns.ParseTimerArgs(text)
  local words = {}
  for w in tostring(text or ""):gmatch("%S+") do words[#words + 1] = w end
  local n = 0
  if words[1] and words[1]:match("^%d+$") then
    n = 1 -- a plain number of minutes stands alone
  else
    while words[n + 1] and words[n + 1]:lower():match("^%d+[hms][%dhms]*$") do n = n + 1 end
  end
  if n == 0 then return nil, "invalid" end
  local seconds, why = ns.ParseDuration(table.concat(words, "", 1, n))
  if not seconds then return nil, why end
  return seconds, ns.CleanLabel(table.concat(words, " ", n + 1))
end

-- A timer is { endsAt = time() when it runs out, seconds = its length, label = text or nil }.
function ns.NewTimer(seconds, label, now)
  return { endsAt = now + seconds, seconds = seconds, label = label }
end

function ns.Remaining(timer, now)
  if not timer or type(timer.endsAt) ~= "number" then return nil end
  local left = timer.endsAt - now
  return left > 0 and left or 0
end

function ns.Expired(timer, now)
  local left = ns.Remaining(timer, now)
  return left ~= nil and left <= 0
end

-- 1.2: several timers. They are kept in a list, the one that runs out first comes first; the
-- number a player sees ("/resetclock cancel 2") is the place in this list.
local function sooner(a, b)
  if a.endsAt ~= b.endsAt then return a.endsAt < b.endsAt end
  return (a.endsAt - (a.seconds or 0)) < (b.endsAt - (b.seconds or 0)) -- the older one first
end

function ns.SortTimers(list)
  table.sort(list, sooner)
  return list
end

-- A saved timer from any version, made safe: nil when it cannot be used.
local function cleanTimer(t, now)
  if type(t) ~= "table" or type(t.endsAt) ~= "number" or t.endsAt ~= t.endsAt then return nil end
  local seconds = t.seconds
  if type(seconds) ~= "number" or seconds ~= seconds or seconds < ns.MIN_TIMER or seconds > ns.MAX_TIMER then
    seconds = math.max(ns.MIN_TIMER, math.min(ns.MAX_TIMER, math.floor(t.endsAt - now)))
  end
  local label = type(t.label) == "string" and ns.CleanLabel(t.label) or nil
  return { endsAt = t.endsAt, seconds = seconds, label = label }
end

-- Brings saved data of 1.0, 1.1 and 1.2 to the 1.2 shape. The single timer of 1.0/1.1
-- (db.timer) moves into the list db.timers; nothing usable is thrown away, broken entries are.
function ns.MigrateDB(db, now)
  if type(db) ~= "table" then db = {} end
  if type(db.settings) ~= "table" then db.settings = {} end
  local list = {}
  if type(db.timers) == "table" then
    for _, t in ipairs(db.timers) do list[#list + 1] = cleanTimer(t, now) end
  end
  if db.timer ~= nil then list[#list + 1] = cleanTimer(db.timer, now) end
  db.timer = nil
  ns.SortTimers(list)
  while #list > ns.MAX_TIMERS do table.remove(list) end -- keeps the ones that run out first
  db.timers = list
  db.version = 2
  return db
end

-- Adds a timer to the list. Returns false when MAX_TIMERS are already running.
function ns.AddTimer(list, timer)
  if #list >= ns.MAX_TIMERS then return false end
  list[#list + 1] = timer
  ns.SortTimers(list)
  return true
end

-- Takes the timers that have run out out of the list and returns them, in the order they ran out.
function ns.TakeExpired(list, now)
  local done, i = {}, 1
  while list[i] do
    if ns.Expired(list[i], now) then done[#done + 1] = table.remove(list, i) else i = i + 1 end
  end
  return done
end

-- What "/resetclock cancel <what>" means: "" (the only timer), "all", a number from the list or a
-- label (any case). Returns the places in the list to stop, or nil and the reason:
-- "none" (no timer runs), "which" (several run, say which), "number" (no such number), "label".
function ns.PickTimers(list, what)
  what = tostring(what or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if #list == 0 then return nil, "none" end
  if what == "" then
    if #list == 1 then return { 1 } end
    return nil, "which"
  end
  if what:lower() == "all" then
    local all = {}
    for i = 1, #list do all[i] = i end
    return all
  end
  if what:match("^%d+$") then
    local n = tonumber(what)
    if list[n] then return { n } end
    return nil, "number"
  end
  local wanted = ns.CleanLabel(what)
  wanted = wanted and wanted:lower()
  for i, t in ipairs(list) do
    if t.label and t.label:lower() == wanted then return { i } end
  end
  return nil, "label"
end

-- Removes the given places from the list and returns the removed timers in list order.
function ns.RemoveTimers(list, places)
  local gone, drop = {}, {}
  for _, i in ipairs(places) do drop[i] = true end
  for i = #list, 1, -1 do
    if drop[i] then table.insert(gone, 1, table.remove(list, i)) end
  end
  return gone
end

-- Seconds until a reset, read through the given game function. nil when the function is missing,
-- fails, or answers with something that is not a usable number (a secret value included).
function ns.ResetSeconds(fn)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn)
  if not ok or ns.IsSecret(value) or type(value) ~= "number" or value ~= value or value < 0 then return nil end
  return value
end

local function named(timer)
  return timer.label and string.format(L["Timer \"%s\""], timer.label) or L["Timer"]
end

function ns.ResetText(label, seconds)
  if not seconds then return string.format(L["%s: not available."], label) end
  return string.format(L["%s in %s."], label, ns.FormatDuration(seconds))
end

-- number: the timer's place in the list, shown only when several timers run.
function ns.TimerText(timer, now, number)
  local left = ns.Remaining(timer, now)
  if not left then return L["No timer running. /resetclock timer 10m starts one."] end
  local text = string.format(L["%s: %s left of %s."], named(timer), ns.FormatDuration(left), ns.FormatDuration(timer.seconds))
  if number then text = string.format(L["%d. %s"], number, text) end
  return text
end

-- One line per timer: without numbers for a single timer (as in 1.0), numbered for several.
function ns.TimerLines(list, now)
  if #list == 0 then return { ns.TimerText(nil, now) } end
  local lines = {}
  for i, t in ipairs(list) do lines[i] = ns.TimerText(t, now, #list > 1 and i or nil) end
  return lines
end

function ns.DoneText(timer, offline)
  if offline then return string.format(L["%s ran out while you were away."], named(timer)) end
  return string.format(L["%s is up!"], named(timer))
end

-- running: how many timers run now, the new one included.
function ns.StartedText(timer, running)
  local text = string.format(L["%s started: %s."], named(timer), ns.FormatDuration(timer.seconds))
  if running and running > 1 then text = text .. " " .. string.format(L["%d timers are running now."], running) end
  return text
end

function ns.StoppedText(gone)
  if #gone == 1 then
    local t = gone[1]
    return t.label and string.format(L["Timer \"%s\" stopped."], t.label) or L["Timer stopped."]
  end
  return string.format(L["%d timers stopped."], #gone)
end

function ns.PickText(why, list, what)
  if why == "none" then return L["No timer is running."] end
  if why == "which" then
    return string.format(L["%d timers are running: /resetclock cancel 1 to %d stops one, /resetclock cancel all stops all."], #list, #list)
  end
  if why == "number" then return string.format(L["There is no timer %s. /resetclock timer lists them."], what) end
  return string.format(L["No timer is called \"%s\". /resetclock timer lists them."], ns.CleanLabel(what) or "")
end

function ns.FullText()
  return string.format(L["At most %d timers can run at once. /resetclock cancel stops one."], ns.MAX_TIMERS)
end

function ns.InvalidText(why)
  if why == "short" then return L["A timer needs at least one second."] end
  if why == "long" then return L["A timer can run at most 24 hours."] end
  return L["Give the time like 10m, 1h30m, 90s or 15 (minutes), for example /resetclock timer 10m tea."]
end
