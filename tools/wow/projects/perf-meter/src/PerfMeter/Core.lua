local _, ns = ...

-- Pure logic: no frames, no events. Everything here runs outside the game in the tests.
-- A reading is what the meter shows at one moment:
--   { fps, home, world, memory } -- numbers, each nil when not known (yet)
-- fps from GetFramerate(), home and world latency in ms from GetNetStats(), memory in KB: the total of all
-- loaded addons from the last memory scan.

ns.TICK = 1           -- the meter reads framerate and latency once per second, not every frame
ns.SCAN_INTERVAL = 15 -- UpdateAddOnMemoryUsage is expensive: at most one memory scan every 15 seconds
ns.TOP = 5            -- addons listed in the tooltip

-- Colour thresholds (documented on the page):
--   framerate: green from 45 fps, yellow from 25 fps, red below 25 fps
--   latency:   green below 100 ms, yellow below 250 ms, red from 250 ms (home and world each)
--   memory:    green below 200 MB, yellow below 500 MB, red from 500 MB (all addons together)
ns.FPS_GOOD, ns.FPS_OK = 45, 25
ns.LATENCY_GOOD, ns.LATENCY_OK = 100, 250
ns.MEMORY_GOOD, ns.MEMORY_OK = 200 * 1024, 500 * 1024 -- KB

ns.COLORS = { good = "|cff40ff40", ok = "|cffffd100", bad = "|cffff4040" }
ns.GREY = "|cff9d9d9d"

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A number read from the game, or nil when it is missing or secret.
function ns.Plain(value)
  if ns.IsSecret(value) or type(value) ~= "number" or value ~= value then return nil end
  return value
end

-- A text read from the game, or nil when it is missing or secret.
function ns.PlainText(value)
  if ns.IsSecret(value) or type(value) ~= "string" then return nil end
  return value
end

-- A word the game itself has (a GlobalStrings constant), in the client's language; the English word otherwise.
function ns.GameText(global, english)
  local text = _G[global]
  if type(text) ~= "string" or text == "" then return english end
  return text
end

-- The conversions of a format string in order ("f,f" for "%.0f ms / %.0f ms"), "%%" left out.
local function conversions(fmt)
  local out = {}
  for c in fmt:gsub("%%%%", ""):gmatch("%%[-+ #0]*%d*%.?%d*(%a)") do out[#out + 1] = c end
  return table.concat(out, ",")
end
ns.Conversions = conversions

-- A format string of the game (e.g. MAINMENUBAR_FPS_LABEL) filled in. The game's text is used only when it
-- takes the same values in the same order as the English one, so a changed constant can never break the meter.
function ns.GameFormat(global, english, ...)
  local fmt = ns.GameText(global, english)
  if fmt ~= english and conversions(fmt) == conversions(english) then
    local ok, text = pcall(string.format, fmt, ...)
    if ok then return text end
  end
  return string.format(english, ...)
end

-- "good", "ok" or "bad" for a value of the meter, nil when the value is not known.
function ns.Grade(kind, value)
  if type(value) ~= "number" then return nil end
  if kind == "fps" then
    if value >= ns.FPS_GOOD then return "good" end
    if value >= ns.FPS_OK then return "ok" end
    return "bad"
  elseif kind == "latency" then
    if value < ns.LATENCY_GOOD then return "good" end
    if value < ns.LATENCY_OK then return "ok" end
    return "bad"
  elseif kind == "memory" then
    if value < ns.MEMORY_GOOD then return "good" end
    if value < ns.MEMORY_OK then return "ok" end
    return "bad"
  end
  return nil
end

function ns.Colored(kind, value, text)
  local grade = ns.Grade(kind, value)
  if not grade then return ns.GREY .. "...|r" end
  return ns.COLORS[grade] .. text .. "|r"
end

-- Latency is 0 until the game has measured it (it does so every 30 seconds): 0 counts as not known.
function ns.Latency(value)
  value = ns.Plain(value)
  if not value or value <= 0 then return nil end
  return value
end

function ns.Round(n)
  return math.floor(n + 0.5)
end

-- "512 KB" below one megabyte, "31.2 MB" above.
function ns.FormatMemory(kb)
  if kb < 1024 then return string.format("%d KB", ns.Round(kb)) end
  return string.format("%.1f MB", kb / 1024)
end

-- The one line on the meter: "60 fps  42/58 ms  AddOns 31.2 MB", each value in its colour.
-- lagging (1.2): a red "(!)" after the latency while the lag warning is up.
function ns.MeterText(reading, lagging)
  local fps = ns.Colored("fps", reading.fps, reading.fps and string.format(ns.L["%d fps"], ns.Round(reading.fps)))
  local home = ns.Colored("latency", reading.home, reading.home and tostring(ns.Round(reading.home)))
  local world = ns.Colored("latency", reading.world, reading.world and tostring(ns.Round(reading.world)))
  local memory = ns.Colored("memory", reading.memory, reading.memory and ns.FormatMemory(reading.memory))
  return fps .. "  " .. home .. "/" .. world .. " " .. ns.GameText("MILLISECONDS_ABBR", "ms")
    .. (lagging and (" " .. ns.LAG_MARK) or "") .. "  " .. ns.GameText("ADDONS", "AddOns") .. " " .. memory
end

-- Whether a memory scan may run now: never in combat, otherwise at most once per SCAN_INTERVAL.
function ns.ShouldScan(lastScan, now, inCombat)
  if inCombat then return false end
  if not lastScan then return true end
  return now - lastScan >= ns.SCAN_INTERVAL
end

-- entries: { { name, kb }, ... } of one scan. Returns the total in KB.
function ns.Total(entries)
  local total = 0
  for _, e in ipairs(entries) do total = total + e.kb end
  return total
end

-- The n heaviest addons of a scan, heaviest first (same size: by name).
function ns.Top(entries, n)
  local sorted = {}
  for i, e in ipairs(entries) do sorted[i] = e end
  table.sort(sorted, function(a, b)
    if a.kb ~= b.kb then return a.kb > b.kb end
    return a.name < b.name
  end)
  local top = {}
  for i = 1, math.min(n, #sorted) do top[i] = sorted[i] end
  return top
end

-- "AddOn Memory: 31.25 MB" the way the game's own performance tooltip writes it.
function ns.TotalMemoryLine(kb)
  if kb >= 1024 then return ns.GameFormat("TOTAL_MEM_MB_ABBR", "AddOn Memory: %.2f MB", kb / 1024) end
  return ns.GameFormat("TOTAL_MEM_KB_ABBR", "AddOn Memory: %.0f KB", kb)
end

-- "(12.50 MB) Details" the way the game's own performance tooltip writes it.
function ns.AddonMemoryLine(entry)
  if entry.kb >= 1024 then return ns.GameFormat("ADDON_MEM_MB_ABBR", "(%.2f MB) %s", entry.kb / 1024, entry.name) end
  return ns.GameFormat("ADDON_MEM_KB_ABBR", "(%.0f KB) %s", entry.kb, entry.name)
end

-- Every line of the tooltip. scan: { total, entries, at } or nil before the first scan.
-- lagLimit (1.2): the limit in ms while the lag warning is up, nil otherwise.
function ns.TooltipLines(reading, scan, now, inCombat, locked, lagLimit)
  local lines = {}
  if reading.fps then lines[#lines + 1] = ns.GameFormat("MAINMENUBAR_FPS_LABEL", "Framerate: %.0f fps", reading.fps) end
  if reading.home and reading.world then
    lines[#lines + 1] = ns.GameFormat("MAINMENUBAR_LATENCY_LABEL", "Latency:\n%.0f ms (home)\n%.0f ms (world)", reading.home, reading.world)
  end
  if lagLimit then
    lines[#lines + 1] = ns.COLORS.bad .. string.format(ns.L["Lag warning: latency at %d ms or more."], lagLimit) .. "|r"
  end
  lines[#lines + 1] = " "
  if scan then
    lines[#lines + 1] = ns.TotalMemoryLine(scan.total)
    for _, e in ipairs(ns.Top(scan.entries, ns.TOP)) do lines[#lines + 1] = ns.AddonMemoryLine(e) end
    if now and scan.at then
      lines[#lines + 1] = ns.GREY .. string.format(ns.L["Memory scan: %d s ago."], ns.Round(now - scan.at)) .. "|r"
    end
  else
    lines[#lines + 1] = ns.GREY .. ns.L["Addon memory is measured outside of combat."] .. "|r"
  end
  if inCombat then lines[#lines + 1] = ns.GREY .. ns.L["Memory is not measured during combat."] .. "|r" end
  if not locked then lines[#lines + 1] = ns.GREY .. ns.L["Drag to move. /perfmeter lock keeps it in place."] .. "|r" end
  return lines
end

-- 1.2: lag warning -------------------------------------------------------------------------------------
-- When the home or world latency stays at or above the player's limit for LAG_SAMPLES readings in a row
-- (one reading per second while the meter is shown), the meter is marked and one line goes to the player's
-- own chat. The mark goes away and a new warning becomes possible only after LAG_SAMPLES readings in a row
-- below LAG_RECOVER of the limit (hysteresis), and two warnings are always at least LAG_COOLDOWN seconds apart.
-- Unknown or secret latencies count neither way.
-- Saved as PerfMeterDB.lagLimit (ms) and PerfMeterDB.lagOff (true when turned off); 1.1 saved neither.

ns.LAG_DEFAULT = 250   -- the same value at which latency turns red
ns.LAG_MIN, ns.LAG_MAX = 100, 2000
ns.LAG_SAMPLES = 5
ns.LAG_RECOVER = 0.8
ns.LAG_COOLDOWN = 300  -- five minutes
ns.LAG_MARK = "|cffff4040(!)|r"

-- The saved settings made valid in place: a missing or broken limit becomes the default, a limit outside
-- LAG_MIN..LAG_MAX is clamped, lagOff is true or nil. Returns db.
function ns.LagSettings(db)
  local limit = db.lagLimit
  if type(limit) ~= "number" or limit ~= limit then
    limit = ns.LAG_DEFAULT
  else
    limit = math.min(ns.LAG_MAX, math.max(ns.LAG_MIN, ns.Round(limit)))
  end
  db.lagLimit = limit
  db.lagOff = db.lagOff == true or nil
  return db
end

-- The words after "/perfmeter lag": "" (status), "on", "off" or a number of ms ("300" or "300ms").
-- Returns "status", "on", "off", or "set" and the limit, or "bad" when it is no number in LAG_MIN..LAG_MAX.
function ns.ParseLag(text)
  text = (type(text) == "string" and text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return "status" end
  if text == "on" or text == "off" then return text end
  local digits = text:match("^(%d+)%s*ms$") or text:match("^(%d+)$")
  local value = digits and tonumber(digits)
  if not value or value < ns.LAG_MIN or value > ns.LAG_MAX then return "bad" end
  return "set", value
end

-- The higher of the known latencies of a reading, nil when neither is known.
function ns.WorstLatency(reading)
  local home, world = ns.Plain(reading.home), ns.Plain(reading.world)
  if home and world then return math.max(home, world) end
  return home or world
end

function ns.NewLagState()
  return { high = 0, low = 0, alert = false, lastWarn = nil }
end

-- One reading of the lag watch. state is changed in place; returns true when a warning is due now.
function ns.LagStep(state, latency, limit, now)
  latency = ns.Plain(latency)
  if not latency or latency <= 0 then return false end -- not known: no step either way
  if latency >= limit then
    state.high, state.low = state.high + 1, 0
    if not state.alert and state.high >= ns.LAG_SAMPLES then
      state.alert = true
      if not state.lastWarn or now - state.lastWarn >= ns.LAG_COOLDOWN then
        state.lastWarn = now
        return true
      end
    end
  else
    state.high = 0
    if latency < limit * ns.LAG_RECOVER then state.low = state.low + 1 else state.low = 0 end
    if state.alert and state.low >= ns.LAG_SAMPLES then state.alert = false end
  end
  return false
end

-- The line in the player's own chat.
function ns.LagWarning(latency, limit)
  return string.format(ns.L["Lag warning: your latency is %d ms, at or above your limit of %d ms."], ns.Round(latency), limit)
end

-- The answer to "/perfmeter lag" and its settings.
function ns.LagStatus(db)
  if db.lagOff then return ns.L["The lag warning is off. /perfmeter lag on turns it back on."] end
  return string.format(ns.L["The lag warning is on, at %d ms or more."], db.lagLimit)
end

-- 1.3: top list in chat ---------------------------------------------------------------------------------
-- "/perfmeter top" writes the TOP_DEFAULT addons that use the most memory to the player's own chat,
-- "/perfmeter top 5" any number from TOP_MIN to TOP_MAX. Each line: place, name, memory and share of the total;
-- then the total. The list comes from the last memory scan; a new scan runs first only when ns.ShouldScan
-- allows it (never in combat, at most every SCAN_INTERVAL seconds), so typing the command often costs nothing.
-- The tooltip keeps its five addons of 1.0.

ns.TOP_DEFAULT = 10
ns.TOP_MIN, ns.TOP_MAX = 1, 30

-- The words after "/perfmeter top": "" or a number. Returns the count, or nil when it is no number in
-- TOP_MIN..TOP_MAX.
function ns.ParseTop(text)
  text = (type(text) == "string" and text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return ns.TOP_DEFAULT end
  local value = text:match("^%d+$") and tonumber(text)
  if not value or value < ns.TOP_MIN or value > ns.TOP_MAX then return nil end
  return value
end

-- The share of part in total as text: "56%", "<1%" for a tiny but real share, nil when total is 0.
function ns.Share(part, total)
  if total <= 0 then return nil end
  local pct = part / total * 100
  if pct > 0 and pct < 0.5 then return "<1%" end
  return string.format("%d%%", ns.Round(pct))
end

-- "1. WeakAuras: 80.0 MB (56%)"
function ns.TopLine(place, entry, total)
  local share = ns.Share(entry.kb, total)
  return string.format("%d. %s: %s", place, entry.name, ns.FormatMemory(entry.kb)) .. (share and (" (" .. share .. ")") or "")
end

-- Every chat line of "/perfmeter top n". scan: { total, entries, at } or nil before the first scan.
function ns.TopLines(scan, n, now, inCombat)
  local lines = {}
  if not scan and inCombat then
    lines[1] = ns.L["Addon memory is measured outside of combat."]
    return lines
  end
  if not scan or #scan.entries == 0 then
    lines[1] = ns.L["No addon memory could be measured."]
    return lines
  end
  local top = ns.Top(scan.entries, n)
  local ago = (now and scan.at) and math.max(0, ns.Round(now - scan.at)) or 0
  lines[1] = string.format(ns.L["Addons using the most memory (%d of %d), measured %d s ago:"], #top, #scan.entries, ago)
  for i, e in ipairs(top) do lines[#lines + 1] = ns.TopLine(i, e, scan.total) end
  lines[#lines + 1] = string.format(ns.L["All %d addons together: %s."], #scan.entries, ns.FormatMemory(scan.total))
  if inCombat then lines[#lines + 1] = ns.L["Memory is not measured during combat."] end
  return lines
end
