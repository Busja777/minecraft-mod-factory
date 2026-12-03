-- Tests for Perf Meter, run by tools/wow/client/run.lua.

-- The game's performance state, modelled per test: pc.fps, pc.home and pc.world are what GetFramerate and
-- GetNetStats return, pc.addons the installed addons ({ name, kb, loaded, security }), pc.combat the combat
-- lockdown. pc.updates counts UpdateAddOnMemoryUsage calls, pc.asked the addons GetAddOnMemoryUsage was asked for.
local pc

local function model()
  pc = { fps = 60, home = 40, world = 55, combat = false, addons = {}, updates = 0, asked = {} }
  GetFramerate = function() return pc.fps end
  GetNetStats = function() return 12.5, 3.1, pc.home, pc.world end
  InCombatLockdown = function() return pc.combat end
  UpdateAddOnMemoryUsage = function()
    if pc.combat then error("UpdateAddOnMemoryUsage called in combat") end
    pc.updates = pc.updates + 1
  end
  GetAddOnMemoryUsage = function(index)
    table.insert(pc.asked, index)
    local a = pc.addons[index]
    if a.security and a.security ~= "INSECURE" then error("Cannot query secure addon") end
    return a.kb
  end
  C_AddOns = {
    GetNumAddOns = function() return #pc.addons end,
    GetAddOnInfo = function(index)
      local a = pc.addons[index]
      return a.name, a.name .. " Title", "Notes", true, nil, a.security or "INSECURE"
    end,
    IsAddOnLoaded = function(index)
      local loaded = pc.addons[index].loaded ~= false
      return loaded, loaded
    end,
  }
end

local function addons(list)
  pc.addons = {}
  for _, a in ipairs(list) do table.insert(pc.addons, { name = a[1], kb = a[2], loaded = a.loaded, security = a.security }) end
end

local function boot(wow, saved, locale)
  model()
  if locale then wow.locale = locale end
  addons({ { "Details", 40960 }, { "WeakAuras", 81920 }, { "BigWigs", 20480 }, { "PerfMeter", 120 } })
  PerfMeterDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("ADDON_LOADED", "PerfMeter")
  wow.fire("PLAYER_LOGIN")
  return ns
end

-- Lets time pass in steps the way the client calls OnUpdate (every frame, dt seconds apart).
local function run(wow, seconds, dt)
  dt = dt or 0.25
  local f = PerfMeterFrame
  local steps = math.floor(seconds / dt + 0.5)
  for _ = 1, steps do
    wow.clock = wow.clock + dt
    if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt) end
  end
end

local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function lastChat(wow) return wow.chat[#wow.chat] end

test("addon defines only its own globals", function(wow, installed, before)
  boot(wow)
  wow.slash("/perfmeter lock")
  local allowed = { PerfMeterDB = true, PerfMeterFrame = true, SLASH_PERFMETER1 = true, SLASH_PERFMETER2 = true,
    GetFramerate = true, GetNetStats = true, InCombatLockdown = true, UpdateAddOnMemoryUsage = true,
    GetAddOnMemoryUsage = true, C_AddOns = true } -- all but the first four are the test's model of the game
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("colour thresholds: framerate, latency and memory", function(wow)
  local ns = boot(wow)
  eq(ns.Grade("fps", 144), "good")
  eq(ns.Grade("fps", 45), "good", "45 fps is green")
  eq(ns.Grade("fps", 44.9), "ok")
  eq(ns.Grade("fps", 25), "ok", "25 fps is yellow")
  eq(ns.Grade("fps", 24), "bad")
  eq(ns.Grade("latency", 99), "good")
  eq(ns.Grade("latency", 100), "ok", "100 ms is yellow")
  eq(ns.Grade("latency", 249), "ok")
  eq(ns.Grade("latency", 250), "bad", "250 ms is red")
  eq(ns.Grade("memory", 199 * 1024), "good")
  eq(ns.Grade("memory", 200 * 1024), "ok", "200 MB is yellow")
  eq(ns.Grade("memory", 500 * 1024), "bad", "500 MB is red")
  eq(ns.Grade("fps", nil), nil, "unknown")
  eq(ns.Grade("other", 10), nil)
end)

test("formatting: memory, the meter line and its colours", function(wow)
  local ns = boot(wow)
  eq(ns.FormatMemory(512.4), "512 KB")
  eq(ns.FormatMemory(1023.6), "1024 KB")
  eq(ns.FormatMemory(1024), "1.0 MB")
  eq(ns.FormatMemory(31.26 * 1024), "31.3 MB")
  local text = ns.MeterText({ fps = 59.6, home = 42.4, world = 120, memory = 600 * 1024 })
  eq(plain(text), "60 fps  42/120 ms  AddOns 600.0 MB")
  eq(text:find(ns.COLORS.good .. "60 fps|r", 1, true) ~= nil, true, "fps green")
  eq(text:find(ns.COLORS.ok .. "120|r", 1, true) ~= nil, true, "world latency yellow")
  eq(text:find(ns.COLORS.bad .. "600.0 MB|r", 1, true) ~= nil, true, "memory red")
  eq(plain(ns.MeterText({})), "...  .../... ms  AddOns ...", "nothing known yet")
  ADDONS, MILLISECONDS_ABBR = "Addons", "ms"
  eq(plain(ns.MeterText({ fps = 20, home = 30, world = 30, memory = 100 })), "20 fps  30/30 ms  Addons 100 KB")
end)

test("the game's own words, with English when a constant is missing or changed", function(wow)
  local ns = boot(wow)
  eq(ns.GameFormat("MAINMENUBAR_FPS_LABEL", "Framerate: %.0f fps", 59.7), "Framerate: 60 fps", "no constant")
  MAINMENUBAR_LATENCY_LABEL = "Latenz:\n%.0f ms (Standort)\n%.0f ms (Welt)"
  eq(ns.GameFormat("MAINMENUBAR_LATENCY_LABEL", "Latency:\n%.0f ms (home)\n%.0f ms (world)", 40, 55), "Latenz:\n40 ms (Standort)\n55 ms (Welt)")
  MAINMENUBAR_FPS_LABEL = "Framerate: %s %s"
  eq(ns.GameFormat("MAINMENUBAR_FPS_LABEL", "Framerate: %.0f fps", 30), "Framerate: 30 fps", "other values: English")
  TOTAL_MEM_MB_ABBR = "Speicher für Addons: %.2f MB"
  eq(ns.TotalMemoryLine(2048), "Speicher für Addons: 2.00 MB")
  eq(ns.TotalMemoryLine(500), "AddOn Memory: 500 KB")
  eq(ns.AddonMemoryLine({ name = "Details", kb = 1536 }), "(1.50 MB) Details")
  eq(ns.AddonMemoryLine({ name = "Tiny", kb = 12.4 }), "(12 KB) Tiny")
  eq(ns.Conversions("100%% %.0f %s"), "f,s")
end)

test("top list: heaviest first, ties by name, fewer than five", function(wow)
  local ns = boot(wow)
  local entries = { { name = "B", kb = 10 }, { name = "A", kb = 10 }, { name = "C", kb = 30 } }
  local top = ns.Top(entries, 5)
  eq(#top, 3)
  eq(top[1].name, "C")
  eq(top[2].name, "A", "same size: by name")
  eq(entries[1].name, "B", "the scan itself stays unsorted")
  eq(#ns.Top(entries, 2), 2)
  eq(ns.Total(entries), 50)
  eq(ns.Total({}), 0)
end)

test("login shows the meter at once with all three numbers", function(wow)
  local ns = boot(wow)
  local f = PerfMeterFrame
  eq(f.shown, true)
  eq(pc.updates, 1, "one memory scan at login")
  eq(plain(f.text.text), "60 fps  40/55 ms  AddOns 140.1 MB")
  eq(PerfMeterDB.hidden, false)
  eq(f.point[1], "TOP", "default place")
  eq(f.point[5], -100)
end)

test("the numbers update once per second, not every frame", function(wow)
  local ns = boot(wow)
  local f = PerfMeterFrame
  pc.fps = 30
  run(wow, 0.75)
  eq(plain(f.text.text):sub(1, 6), "60 fps", "not yet")
  run(wow, 0.25)
  eq(plain(f.text.text):sub(1, 6), "30 fps", "after one second")
  local reads = 0
  GetFramerate = function() reads = reads + 1 return 30 end
  run(wow, 10, 1 / 64)
  eq(reads, 10, "ten reads in ten seconds at 64 frames per second")
end)

test("memory scan at most every 15 seconds", function(wow)
  local ns = boot(wow)
  eq(pc.updates, 1)
  run(wow, 14)
  eq(pc.updates, 1, "not before 15 seconds")
  run(wow, 1)
  eq(pc.updates, 2)
  pc.addons[1].kb = 102400
  run(wow, 15)
  eq(pc.updates, 3)
  eq(ns.scan.total, 102400 + 81920 + 20480 + 120)
  run(wow, 60)
  eq(pc.updates, 7, "four more in a minute")
  eq(ns.ShouldScan(nil, 0, false), true, "first scan")
  eq(ns.ShouldScan(100, 114.9, false), false)
  eq(ns.ShouldScan(100, 115, false), true)
  eq(ns.ShouldScan(100, 500, true), false, "never in combat")
end)

test("no memory scan in combat: the last total stays, the scan follows after combat", function(wow)
  local ns = boot(wow)
  local f = PerfMeterFrame
  pc.combat = true
  pc.fps = 20
  pc.addons[2].kb = 1
  run(wow, 60)
  eq(pc.updates, 1, "nothing measured in combat")
  eq(plain(f.text.text), "20 fps  40/55 ms  AddOns 140.1 MB", "framerate goes on, memory keeps the last total")
  eq(ns.ScanMemory(wow.clock), false, "a direct call refuses as well")
  pc.combat = false
  run(wow, 1)
  eq(pc.updates, 2, "right after combat")
  eq(ns.scan.total, 40960 + 1 + 20480 + 120)
end)

test("login in combat: no memory yet, the tooltip says why", function(wow)
  model()
  addons({ { "Details", 4096 } })
  pc.combat = true
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  local f = PerfMeterFrame
  eq(pc.updates, 0)
  eq(plain(f.text.text), "60 fps  40/55 ms  AddOns ...")
  f.scripts.OnEnter(f)
  local tip = table.concat(wow.tooltip.lines, "\n")
  eq(plain(tip):find("Addon memory is measured outside of combat.", 1, true) ~= nil, true)
  eq(plain(tip):find("Memory is not measured during combat.", 1, true) ~= nil, true)
end)

test("only loaded addons of players are measured; an error is skipped", function(wow)
  local ns = boot(wow)
  addons({ { "Details", 2048 }, { "Off", 999, loaded = false }, { "Blizzard_Thing", 5000, security = "SECURE" },
    { "Guarded", 5000, security = "SECURE_PROTECTED" }, { "Weird", -1 }, { "Hidden", { secret = true } } })
  GetAddOnMemoryUsage = function(index)
    table.insert(pc.asked, index)
    if pc.addons[index].name == "Weird" then error("boom") end
    return pc.addons[index].kb
  end
  pc.asked = {}
  ns.ScanMemory(wow.clock)
  eq(table.concat(pc.asked, ","), "1,5,6", "not the unloaded and not the secure ones")
  eq(#ns.scan.entries, 1)
  eq(ns.scan.entries[1].name, "Details", "folder name, not the title")
  eq(ns.scan.total, 2048)
end)

test("secret or missing values show as unknown, never as numbers", function(wow)
  local ns = boot(wow)
  local f = PerfMeterFrame
  pc.fps = { secret = true }
  pc.home, pc.world = 0, { secret = true }
  run(wow, 1)
  eq(plain(f.text.text), "...  .../... ms  AddOns 140.1 MB")
  eq(ns.Latency(0), nil, "0 ms means not measured yet")
  eq(ns.Latency(35), 35)
  eq(ns.Plain(0 / 0), nil, "not a number")
end)

test("a client without these functions: no error, nothing shown", function(wow)
  model()
  GetFramerate, GetNetStats, UpdateAddOnMemoryUsage, GetAddOnMemoryUsage, C_AddOns, InCombatLockdown = nil, nil, nil, nil, nil, nil
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  run(wow, 20)
  eq(plain(PerfMeterFrame.text.text), "...  .../... ms  AddOns ...")
  eq(ns.ScanMemory(1), false)
  PerfMeterFrame.scripts.OnEnter(PerfMeterFrame)
  eq(wow.tooltip.shown, true)
end)

test("tooltip: the game's own lines and the five heaviest addons", function(wow)
  local ns = boot(wow)
  addons({ { "A", 1024 }, { "B", 2048 }, { "C", 3072 }, { "D", 4096 }, { "E", 5120 }, { "F", 6144 }, { "Small", 100 } })
  run(wow, 15)
  local f = PerfMeterFrame
  f.scripts.OnEnter(f)
  local lines = wow.tooltip.lines
  eq(wow.tooltip.owner, f)
  eq(lines[1], "Perf Meter")
  eq(lines[2], "Framerate: 60 fps")
  eq(lines[3], "Latency:\n40 ms (home)\n55 ms (world)")
  eq(lines[5], "AddOn Memory: 21.10 MB")
  eq(lines[6], "(6.00 MB) F")
  eq(lines[10], "(2.00 MB) B", "five addons")
  eq(plain(lines[11]), "Memory scan: 0 s ago.")
  eq(plain(lines[12]), "Drag to move. /perfmeter lock keeps it in place.")
  eq(#lines, 12)
  wow.slash("/pm lock")
  run(wow, 1)
  eq(wow.tooltip.shown, true, "refreshed while the mouse is on the meter")
  eq(plain(wow.tooltip.lines[11]), "Memory scan: 1 s ago.")
  eq(#wow.tooltip.lines, 11, "no drag hint when locked")
  f.scripts.OnLeave(f)
  eq(wow.tooltip.shown, false)
  local shown = 0
  GameTooltip.Show = function() shown = shown + 1 end
  run(wow, 3)
  eq(shown, 0, "not refreshed after the mouse left")
end)

test("position: saved per account, locked meter does not move, reset", function(wow)
  local ns = boot(wow)
  local f = PerfMeterFrame
  local moving = false
  f.StartMoving = function() moving = true end
  f.scripts.OnDragStart(f)
  eq(moving, true)
  f.point = { "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 300, 40 }
  f.scripts.OnDragStop(f)
  eq(PerfMeterDB.point[1], "BOTTOMLEFT")
  eq(PerfMeterDB.point[3], 300)
  eq(PerfMeterDB.point[4], 40)
  wow.slash("/perfmeter lock")
  eq(PerfMeterDB.locked, true)
  moving = false
  f.scripts.OnDragStart(f)
  eq(moving, false, "locked")
  wow.slash("/perfmeter unlock")
  f.scripts.OnDragStart(f)
  eq(moving, true)
  wow.slash("/perfmeter reset")
  eq(PerfMeterDB.point, nil)
  eq(f.point[1], "TOP")
end)

test("saved settings come back after a reload", function(wow)
  local ns = boot(wow, { point = { "BOTTOMLEFT", "BOTTOMLEFT", 300, 40 }, locked = true, hidden = false })
  local f = PerfMeterFrame
  eq(f.point[1], "BOTTOMLEFT")
  eq(f.point[2], UIParent)
  eq(f.point[4], 300)
  eq(f.point[5], 40)
  local moving = false
  f.StartMoving = function() moving = true end
  f.scripts.OnDragStart(f)
  eq(moving, false, "still locked")
end)

test("a hidden meter stays hidden after a reload and measures nothing", function(wow)
  local ns = boot(wow, { hidden = true })
  eq(PerfMeterFrame, nil, "not even created")
  eq(pc.updates, 0, "no memory scan while hidden")
  wow.slash("/pm")
  eq(PerfMeterFrame.shown, true)
  eq(PerfMeterDB.hidden, false)
  eq(pc.updates, 1)
end)

test("slash commands: show, hide, toggle, lock, unlock, reset, help", function(wow)
  local ns = boot(wow)
  local f = PerfMeterFrame
  wow.slash("/perfmeter")
  eq(f.shown, false, "toggle hides")
  eq(PerfMeterDB.hidden, true)
  wow.slash("/pm")
  eq(f.shown, true, "toggle shows")
  wow.slash("/perfmeter hide")
  eq(f.shown, false)
  wow.slash("/perfmeter HIDE")
  eq(f.shown, false, "hide twice stays hidden")
  local before = pc.updates
  wow.clock = wow.clock + 30
  wow.slash("/perfmeter show")
  eq(f.shown, true)
  eq(pc.updates, before + 1, "showing again fills it at once")
  wow.slash("/pm lock")
  eq(plain(lastChat(wow)), "Perf Meter: The meter is locked.")
  wow.slash("/pm unlock")
  eq(plain(lastChat(wow)), "Perf Meter: The meter is unlocked. Drag it to move it.")
  wow.slash("/pm reset")
  eq(plain(lastChat(wow)), "Perf Meter: The meter is back at the top of the screen.")
  wow.slash("/pm help")
  local help = lastChat(wow)
  eq(help:find("/perfmeter shows or hides the meter", 1, true) ~= nil, true)
  eq(help:gsub("|c%x+", ""):gsub("|r", ""):find("|", 1, true), nil, "help text uses / and never |")
end)

test("hiding the meter while the mouse is on it closes the tooltip", function(wow)
  local ns = boot(wow)
  local f = PerfMeterFrame
  f.scripts.OnEnter(f)
  eq(wow.tooltip.shown, true)
  wow.slash("/pm hide")
  eq(wow.tooltip.shown, false)
  wow.slash("/pm show")
  eq(wow.tooltip.shown, false, "not reopened without the mouse")
end)

test("slash before login does nothing", function(wow)
  model()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/perfmeter lock")
  eq(PerfMeterFrame, nil)
  eq(#wow.chat, 0)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

-- Every command in a text with its words: "/perfmeter lock, /perfmeter reset, /pm".
local WORDS = { show = true, hide = true, lock = true, unlock = true, reset = true, lag = true, top = true }
local function commands(text)
  local out = {}
  for cmd, rest in text:gmatch("(/p[em]%a*)([^,%.%(%)]*)") do
    if cmd == "/perfmeter" or cmd == "/pm" then
      local word = rest:match("^ (%a+)")
      out[#out + 1] = (word and WORDS[word]) and (cmd .. " " .. word) or cmd
    end
  end
  return table.concat(out, ", ")
end

test("German client: the meter, the tooltip and every answer to a command in German", function(wow)
  MAINMENUBAR_FPS_LABEL = "Framerate: %.0f FPS"
  local ns = boot(wow, nil, "deDE")
  local f = PerfMeterFrame
  eq(plain(f.text.text), "60 FPS  40/55 ms  AddOns 140.1 MB", "unit and values as in 1.0, ADDONS from the client")
  f.scripts.OnEnter(f)
  local lines = wow.tooltip.lines
  eq(lines[1], "Perf Meter")
  eq(lines[2], "Framerate: 60 FPS", "the game's own line")
  eq(plain(lines[#lines - 1]), "Speichermessung: vor 0 s.")
  eq(plain(lines[#lines]), "Zum Verschieben ziehen. /perfmeter lock hält die Anzeige fest.")
  f.scripts.OnLeave(f)
  wow.slash("/pm lock")
  eq(plain(lastChat(wow)), "Perf Meter: Die Anzeige ist gesperrt.")
  wow.slash("/pm unlock")
  eq(plain(lastChat(wow)), "Perf Meter: Die Anzeige ist entsperrt. Zieh sie, um sie zu verschieben.")
  wow.slash("/pm reset")
  eq(plain(lastChat(wow)), "Perf Meter: Die Anzeige ist wieder oben am Bildschirm.")
  wow.slash("/pm help")
  eq(plain(lastChat(wow)), "Perf Meter: /perfmeter blendet die Anzeige ein oder aus, /perfmeter lock oder unlock sperrt oder entsperrt sie, /perfmeter reset setzt sie wieder nach oben.")
end)

test("German client in combat: the tooltip says in German why memory is missing", function(wow)
  model()
  wow.locale = "deDE"
  addons({ { "Details", 4096 } })
  pc.combat = true
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  local f = PerfMeterFrame
  f.scripts.OnEnter(f)
  local tip = plain(table.concat(wow.tooltip.lines, "\n"))
  eq(tip:find("Der Speicher der Addons wird außerhalb des Kampfes gemessen.", 1, true) ~= nil, true)
  eq(tip:find("Im Kampf wird kein Speicher gemessen.", 1, true) ~= nil, true)
end)

test("German client: place, lock and hidden state saved in 1.0 are kept", function(wow)
  local ns = boot(wow, { point = { "BOTTOMLEFT", "BOTTOMLEFT", 300, 40 }, locked = true, hidden = false }, "deDE")
  local f = PerfMeterFrame
  eq(f.point[1], "BOTTOMLEFT")
  eq(f.point[4], 300)
  eq(PerfMeterDB.locked, true)
  local moving = false
  f.StartMoving = function() moving = true end
  f.scripts.OnDragStart(f)
  eq(moving, false, "still locked")
  ns = boot(wow, { hidden = true }, "deDE")
  eq(pc.updates, 0, "a hidden meter stays hidden")
end)

test("German texts keep every placeholder and command of the English text, in order", function(wow)
  local ns = boot(wow, nil, "deDE")
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    eq(placeholders(text), placeholders(key), key)
    eq(commands(text), commands(key), "the commands stay: " .. key)
    eq(text:find("|", 1, true), nil, "no | in a German text: " .. key)
  end
  eq(n, 21, "every text on screen has its German one (10 in 1.1, 6 for the lag warning in 1.2, 5 for the top list in 1.3)")
  eq(commands("/perfmeter lock or unlock fixes it, /perfmeter reset puts it back. Short form: /pm."), "/perfmeter lock, /perfmeter reset, /pm")
end)

test("an English client keeps the English texts", function(wow)
  local ns = boot(wow, nil, "enUS")
  eq(next(ns.L), nil)
  eq(plain(PerfMeterFrame.text.text), "60 fps  40/55 ms  AddOns 140.1 MB")
  wow.slash("/pm lock")
  eq(plain(lastChat(wow)), "Perf Meter: The meter is locked.")
  wow.slash("/pm help")
  eq(plain(lastChat(wow)), "Perf Meter: /perfmeter shows or hides the meter, /perfmeter lock or unlock fixes or frees it, /perfmeter reset puts it back at the top.")
end)

-- 1.2: lag warning ------------------------------------------------------------------------------------

-- Steps the pure lag watch through a list of latencies, one second apart from `from`. Returns the warnings.
local function steps(ns, state, list, limit, from)
  local warned = {}
  for i, ms in ipairs(list) do
    if ns.LagStep(state, ms, limit or 250, (from or 0) + i) then warned[#warned + 1] = i end
  end
  return table.concat(warned, ",")
end

local function rep(value, n)
  local t = {}
  for i = 1, n do t[i] = value end
  return t
end

-- A chat line to other players would go through SendChatMessage: any call fails the test.
local function noPublicChat()
  SendChatMessage = function() error("SendChatMessage must never be called") end
end

local function lagLines(wow)
  local out = {}
  for _, line in ipairs(wow.chat) do
    if plain(line):find("Lag warning:", 1, true) or plain(line):find("Lag-Warnung:", 1, true) then out[#out + 1] = plain(line) end
  end
  return out
end

test("lag watch: a warning only after five readings in a row at or above the limit", function(wow)
  local ns = boot(wow)
  local s = ns.NewLagState()
  eq(steps(ns, s, { 300, 300, 300, 300 }), "", "four readings are not enough")
  eq(s.alert, false)
  eq(steps(ns, s, { 250 }, 250, 4), "1", "the fifth, exactly at the limit, warns")
  eq(s.alert, true)
  eq(steps(ns, s, rep(900, 30), 250, 5), "", "one warning, not one per second")
  s = ns.NewLagState()
  eq(steps(ns, s, { 300, 300, 300, 300, 249, 300, 300, 300, 300 }), "", "a reading below the limit starts the count again")
  eq(steps(ns, s, { 300 }, 250, 9), "1")
  s = ns.NewLagState()
  eq(steps(ns, s, rep(260, 10), 300), "", "below a higher limit: nothing")
  eq(steps(ns, ns.NewLagState(), rep(120, 5), 100), "5", "a low limit")
end)

test("lag watch: hysteresis, the mark goes only after five readings well below the limit", function(wow)
  local ns = boot(wow)
  local s = ns.NewLagState()
  steps(ns, s, rep(400, 5))
  eq(s.alert, true)
  steps(ns, s, rep(240, 20), 250, 5)
  eq(s.alert, true, "just below the limit is not back to normal")
  steps(ns, s, { 150, 150, 150, 150, 230, 150, 150, 150, 150 }, 250, 25)
  eq(s.alert, true, "a reading between 200 and 250 ms starts the count again")
  steps(ns, s, { 199 }, 250, 34)
  eq(s.alert, false, "five readings below 80 % of the limit")
  eq(steps(ns, s, rep(400, 5), 250, 400), "5", "after the cooldown it warns again")
end)

test("lag watch: at most one warning every five minutes", function(wow)
  local ns = boot(wow)
  local s = ns.NewLagState()
  eq(steps(ns, s, rep(400, 5), 250, 0), "5")
  steps(ns, s, rep(50, 5), 250, 5)
  eq(s.alert, false)
  eq(steps(ns, s, rep(400, 5), 250, 10), "", "too soon: marked, but no second line")
  eq(s.alert, true, "the meter still shows the mark")
  eq(steps(ns, s, rep(400, 600), 250, 15), "", "the same lag never warns twice")
  steps(ns, s, rep(50, 5), 250, 615)
  eq(steps(ns, s, rep(400, 5), 250, 620), "5", "a new lag after the cooldown warns")
  eq(ns.LagStep({ high = 4, low = 0, alert = false, lastWarn = 0 }, 400, 250, 300), true, "300 s exactly is enough")
  eq(ns.LagStep({ high = 4, low = 0, alert = false, lastWarn = 0 }, 400, 250, 299), false)
end)

test("lag watch: unknown, zero and secret latencies count neither way", function(wow)
  local ns = boot(wow)
  local s = ns.NewLagState()
  eq(steps(ns, s, { 300, 300, false, 300, 0, { secret = true }, 0 / 0, 300 }), "", "only four real readings")
  eq(ns.LagStep(s, nil, 250, 9), false, "nil")
  eq(s.high, 4)
  eq(steps(ns, s, { 300 }), "1")
  steps(ns, s, { 50, 50, 50, 50, { secret = true }, false })
  ns.LagStep(s, nil, 250, 20)
  eq(s.alert, true, "secret readings do not end it")
  eq(s.low, 4)
  eq(ns.WorstLatency({ home = 40, world = 300 }), 300)
  eq(ns.WorstLatency({ home = 400 }), 400)
  eq(ns.WorstLatency({ world = { secret = true }, home = 80 }), 80)
  eq(ns.WorstLatency({}), nil)
end)

test("lag command: numbers, limits, on, off and bad input", function(wow)
  local ns = boot(wow)
  local function parse(text) local a, v = ns.ParseLag(text) return a .. (v and (" " .. v) or "") end
  eq(parse(""), "status")
  eq(parse("   "), "status")
  eq(parse(nil), "status")
  eq(parse("on"), "on")
  eq(parse(" OFF "), "off")
  eq(parse("300"), "set 300")
  eq(parse("300ms"), "set 300")
  eq(parse("300 MS"), "set 300")
  eq(parse("100"), "set 100", "lowest limit")
  eq(parse("2000"), "set 2000", "highest limit")
  eq(parse("99"), "bad")
  eq(parse("2001"), "bad")
  eq(parse("0"), "bad")
  eq(parse("-300"), "bad")
  eq(parse("3.5"), "bad")
  eq(parse("300x"), "bad")
  eq(parse("abc"), "bad")
  eq(parse("on 300"), "bad")
  eq(parse("99999999999999999999"), "bad")
end)

test("lag settings: 1.1 saved none, broken values become valid", function(wow)
  local ns = boot(wow)
  local db = ns.LagSettings({ point = { "TOP", "TOP", 0, -50 }, locked = true, hidden = false })
  eq(db.lagLimit, 250, "default")
  eq(db.lagOff, nil, "on by default")
  eq(db.point[4], -50, "1.1 settings stay")
  eq(db.locked, true)
  eq(ns.LagSettings({ lagLimit = 50 }).lagLimit, 100, "clamped up")
  eq(ns.LagSettings({ lagLimit = 5000 }).lagLimit, 2000, "clamped down")
  eq(ns.LagSettings({ lagLimit = 333.6 }).lagLimit, 334)
  eq(ns.LagSettings({ lagLimit = "300" }).lagLimit, 250, "not a number")
  eq(ns.LagSettings({ lagLimit = 0 / 0 }).lagLimit, 250)
  eq(ns.LagSettings({ lagOff = true }).lagOff, true)
  eq(ns.LagSettings({ lagOff = "yes" }).lagOff, nil)
  eq(ns.LagSettings({ lagOff = false }).lagOff, nil)
end)

test("lag in the game: one line in the player's own chat, a mark on the meter and in the tooltip", function(wow)
  local ns = boot(wow)
  noPublicChat()
  local f = PerfMeterFrame
  pc.world = 320
  run(wow, 4)
  eq(#lagLines(wow), 0, "four seconds: not yet")
  eq(plain(f.text.text), "60 fps  40/320 ms  AddOns 140.1 MB")
  run(wow, 1)
  local lines = lagLines(wow)
  eq(#lines, 1)
  eq(lines[1], "Perf Meter: Lag warning: your latency is 320 ms, at or above your limit of 250 ms.")
  eq(plain(f.text.text), "60 fps  40/320 ms (!)  AddOns 140.1 MB", "marked on the meter")
  f.scripts.OnEnter(f)
  eq(plain(wow.tooltip.lines[4]), "Lag warning: latency at 250 ms or more.", "right below the latency")
  run(wow, 120)
  eq(#lagLines(wow), 1, "two minutes of lag: still one line")
  pc.world = 60
  run(wow, 4)
  eq(plain(f.text.text):find("(!)", 1, true) ~= nil, true, "the mark stays until it is really back to normal")
  run(wow, 1)
  eq(plain(f.text.text), "60 fps  40/60 ms  AddOns 140.1 MB", "back to normal: the mark is gone")
  eq(plain(wow.tooltip.lines[4]), " ", "and the tooltip line")
  pc.home = 500
  run(wow, 30)
  eq(#lagLines(wow), 1, "lag again within five minutes: marked, no second line")
  eq(plain(f.text.text):find("(!)", 1, true) ~= nil, true)
  pc.home = 40
  run(wow, 5)
  run(wow, 300)
  pc.home = 500
  run(wow, 5)
  eq(#lagLines(wow), 2, "a new lag after the cooldown warns again")
end)

test("lag in the game: secret or missing latency never warns", function(wow)
  local ns = boot(wow)
  pc.home, pc.world = { secret = true }, { secret = true }
  run(wow, 30)
  pc.home, pc.world = 0, 0
  run(wow, 30)
  eq(#lagLines(wow), 0)
  pc.home, pc.world = { secret = true }, 900
  run(wow, 5)
  eq(#lagLines(wow), 1, "the known value still counts")
end)

test("lag in the game: a hidden meter watches nothing", function(wow)
  local ns = boot(wow)
  wow.slash("/pm hide")
  pc.home = 900
  run(wow, 60)
  eq(#lagLines(wow), 0)
end)

test("lag commands: set, show, turn off and on, bad numbers; saved for the account", function(wow)
  local ns = boot(wow)
  local f = PerfMeterFrame
  wow.slash("/pm lag")
  eq(plain(lastChat(wow)), "Perf Meter: The lag warning is on, at 250 ms or more.")
  wow.slash("/perfmeter lag 400")
  eq(plain(lastChat(wow)), "Perf Meter: The lag warning is on, at 400 ms or more.")
  eq(PerfMeterDB.lagLimit, 400)
  pc.world = 350
  run(wow, 10)
  eq(#lagLines(wow), 0, "below the new limit")
  wow.slash("/pm LAG 300ms")
  eq(PerfMeterDB.lagLimit, 300)
  run(wow, 5)
  eq(#lagLines(wow), 1)
  eq(plain(f.text.text):find("(!)", 1, true) ~= nil, true)
  wow.slash("/pm lag off")
  eq(plain(lastChat(wow)), "Perf Meter: The lag warning is off. /perfmeter lag on turns it back on.")
  eq(PerfMeterDB.lagOff, true)
  eq(plain(f.text.text), "60 fps  40/350 ms  AddOns 140.1 MB", "the mark goes at once")
  pc.world = 1500
  run(wow, 400)
  eq(#lagLines(wow), 1, "off: no warning")
  wow.slash("/pm lag 50")
  eq(plain(lastChat(wow)), "Perf Meter: The lag warning takes a number from 100 to 2000 ms, for example /perfmeter lag 300.")
  wow.slash("/pm lag soon")
  eq(plain(lastChat(wow)), "Perf Meter: The lag warning takes a number from 100 to 2000 ms, for example /perfmeter lag 300.")
  eq(PerfMeterDB.lagLimit, 300, "bad input changes nothing")
  eq(PerfMeterDB.lagOff, true)
  wow.slash("/pm lag on")
  eq(PerfMeterDB.lagOff, nil)
  eq(plain(lastChat(wow)), "Perf Meter: The lag warning is on, at 300 ms or more.")
  run(wow, 5)
  eq(#lagLines(wow), 2, "on again")
  wow.slash("/pm lag 250")
  run(wow, 10)
  eq(#lagLines(wow), 2, "a new limit right after a warning keeps the cooldown")
  local saved = PerfMeterDB
  ns = boot(wow, saved)
  eq(PerfMeterDB.lagLimit, 250, "kept after a reload")
  wow.slash("/pm lag off")
  ns = boot(wow, PerfMeterDB)
  eq(PerfMeterDB.lagOff, true, "off stays off after a reload")
end)

test("lag commands before login do nothing", function(wow)
  model()
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/pm lag 300")
  eq(#wow.chat, 0)
end)

test("help: the lag line comes before the line of 1.0", function(wow)
  local ns = boot(wow)
  wow.slash("/pm help")
  eq(plain(wow.chat[#wow.chat - 1]), "Perf Meter: /perfmeter lag 300 warns you in chat at 300 ms latency or more, /perfmeter lag off turns the warning off.")
  eq(plain(lastChat(wow)), "Perf Meter: /perfmeter shows or hides the meter, /perfmeter lock or unlock fixes or frees it, /perfmeter reset puts it back at the top.")
end)

test("1.1 saved variables: everything kept, lag warning on at 250 ms, the meter as before", function(wow)
  local ns = boot(wow, { point = { "BOTTOMLEFT", "BOTTOMLEFT", 300, 40 }, locked = true, hidden = false })
  local f = PerfMeterFrame
  eq(f.point[1], "BOTTOMLEFT")
  eq(PerfMeterDB.locked, true)
  eq(PerfMeterDB.hidden, false)
  eq(PerfMeterDB.lagLimit, 250)
  eq(PerfMeterDB.lagOff, nil)
  eq(plain(f.text.text), "60 fps  40/55 ms  AddOns 140.1 MB", "no lag: the meter reads exactly as in 1.1")
  local r = { fps = 59.6, home = 42.4, world = 120, memory = 600 * 1024 }
  eq(ns.MeterText(r, false), ns.MeterText(r))
  f.scripts.OnEnter(f)
  eq(#wow.tooltip.lines, 10, "the tooltip as in 1.1: title, two game lines, gap, total, four addons, scan time")
  ns = boot(wow, { lagLimit = 9999, lagOff = "x" })
  eq(PerfMeterDB.lagLimit, 2000, "a broken saved limit is made valid at login")
  eq(PerfMeterDB.lagOff, nil)
end)

test("German client: the lag warning and its commands in German", function(wow)
  local ns = boot(wow, nil, "deDE")
  local f = PerfMeterFrame
  pc.home = 280
  run(wow, 5)
  eq(lagLines(wow)[1], "Perf Meter: Lag-Warnung: Deine Latenz liegt bei 280 ms, deine Grenze ist 250 ms.")
  eq(plain(f.text.text), "60 FPS  280/55 ms (!)  AddOns 140.1 MB")
  f.scripts.OnEnter(f)
  eq(plain(wow.tooltip.lines[4]), "Lag-Warnung: Latenz ab 250 ms.")
  f.scripts.OnLeave(f)
  wow.slash("/pm lag")
  eq(plain(lastChat(wow)), "Perf Meter: Die Lag-Warnung ist an, ab 250 ms.")
  wow.slash("/pm lag off")
  eq(plain(lastChat(wow)), "Perf Meter: Die Lag-Warnung ist aus. /perfmeter lag on schaltet sie wieder ein.")
  wow.slash("/pm lag 5")
  eq(plain(lastChat(wow)), "Perf Meter: Die Lag-Warnung braucht eine Zahl von 100 bis 2000 ms, zum Beispiel /perfmeter lag 300.")
  wow.slash("/pm help")
  eq(plain(wow.chat[#wow.chat - 1]), "Perf Meter: /perfmeter lag 300 warnt dich im Chat ab 300 ms Latenz, /perfmeter lag off schaltet die Warnung aus.")
end)

-- 1.3: top list in chat --------------------------------------------------------------------------------

-- The chat lines from the last "/pm top" on, without the "Perf Meter: " prefix and colours.
local function chatFrom(wow, from)
  local out = {}
  for i = from, #wow.chat do out[#out + 1] = (plain(wow.chat[i]):gsub("^Perf Meter: ", "")) end
  return out
end

test("top command words: default 10, numbers 1 to 30, everything else is bad", function(wow)
  local ns = boot(wow)
  eq(ns.ParseTop(""), 10)
  eq(ns.ParseTop(nil), 10)
  eq(ns.ParseTop("  5 "), 5)
  eq(ns.ParseTop("1"), 1)
  eq(ns.ParseTop("30"), 30)
  eq(ns.ParseTop("0"), nil)
  eq(ns.ParseTop("31"), nil)
  eq(ns.ParseTop("-3"), nil)
  eq(ns.ParseTop("2.5"), nil)
  eq(ns.ParseTop("five"), nil)
  eq(ns.ParseTop("5 6"), nil)
end)

test("top lines: place, name, memory and share, then the total", function(wow)
  local ns = boot(wow)
  local scan = { total = 2048 + 1024 + 1, at = 100,
    entries = { { name = "Small", kb = 1 }, { name = "Big", kb = 2048 }, { name = "Mid", kb = 1024 } } }
  local lines = ns.TopLines(scan, 10, 103.4, false)
  eq(#lines, 5)
  eq(lines[1], "Addons using the most memory (3 of 3), measured 3 s ago:")
  eq(lines[2], "1. Big: 2.0 MB (67%)")
  eq(lines[3], "2. Mid: 1.0 MB (33%)")
  eq(lines[4], "3. Small: 1 KB (<1%)", "a tiny share is never shown as 0%")
  eq(lines[5], "All 3 addons together: 3.0 MB.")
  lines = ns.TopLines(scan, 1, 100, false)
  eq(#lines, 3)
  eq(lines[1], "Addons using the most memory (1 of 3), measured 0 s ago:")
  eq(ns.Share(0, 0), nil)
  eq(ns.TopLine(1, { name = "Zero", kb = 0 }, 0), "1. Zero: 0 KB", "no share when the total is 0")
end)

test("top lines: no scan yet, nothing measured, in combat", function(wow)
  local ns = boot(wow)
  eq(ns.TopLines(nil, 10, 5, true)[1], "Addon memory is measured outside of combat.")
  eq(ns.TopLines(nil, 10, 5, false)[1], "No addon memory could be measured.")
  eq(ns.TopLines({ total = 0, entries = {}, at = 1 }, 10, 5, false)[1], "No addon memory could be measured.")
  local lines = ns.TopLines({ total = 10, entries = { { name = "A", kb = 10 } }, at = 1 }, 10, 5, true)
  eq(lines[#lines], "Memory is not measured during combat.", "an old list in combat says why it is not new")
end)

test("/pm top: the ten heaviest addons in the player's own chat, sorted, with the total", function(wow)
  local ns = boot(wow)
  local list = {}
  for i = 1, 12 do list[i] = { "Addon" .. string.format("%02d", i), i * 1024 } end
  addons(list)
  run(wow, 15) -- the next regular scan sees the twelve addons
  local updates = pc.updates
  local from = #wow.chat + 1
  noPublicChat()
  wow.slash("/pm top")
  local lines = chatFrom(wow, from)
  eq(#lines, 12, "header, ten addons, total")
  eq(lines[1], "Addons using the most memory (10 of 12), measured 0 s ago:")
  eq(lines[2], "1. Addon12: 12.0 MB (15%)")
  eq(lines[11], "10. Addon03: 3.0 MB (4%)")
  eq(lines[12], "All 12 addons together: 78.0 MB.")
  eq(pc.updates, updates, "a scan of this second is reused, not repeated")
end)

test("/pm top 3 and /perfmeter top 30: the asked number, never more than there are", function(wow)
  local ns = boot(wow)
  local from = #wow.chat + 1
  wow.slash("/perfmeter TOP 3")
  local lines = chatFrom(wow, from)
  eq(#lines, 5)
  eq(lines[1], "Addons using the most memory (3 of 4), measured 0 s ago:")
  eq(lines[2], "1. WeakAuras: 80.0 MB (57%)")
  eq(lines[3], "2. Details: 40.0 MB (29%)")
  eq(lines[4], "3. BigWigs: 20.0 MB (14%)")
  from = #wow.chat + 1
  wow.slash("/pm top 30")
  lines = chatFrom(wow, from)
  eq(#lines, 6, "four addons are all there are")
  eq(lines[5], "4. PerfMeter: 120 KB (<1%)")
  eq(lines[6], "All 4 addons together: 140.1 MB.")
end)

test("/pm top with a bad number: a hint, no list, no scan", function(wow)
  local ns = boot(wow)
  run(wow, 20)
  local updates, from = pc.updates, #wow.chat + 1
  for _, cmd in ipairs({ "/pm top 0", "/pm top 31", "/pm top many" }) do
    wow.slash(cmd)
    eq(plain(lastChat(wow)), "Perf Meter: /perfmeter top takes a number from 1 to 30, for example /perfmeter top 5.", cmd)
  end
  eq(#wow.chat - from + 1, 3, "one line each")
  eq(pc.updates, updates)
end)

test("/pm top: the expensive scan is throttled and never runs in combat", function(wow)
  local ns = boot(wow)
  local after = pc.updates
  run(wow, 3)
  wow.slash("/pm top")
  eq(pc.updates, after, "3 s after a scan: the last scan is listed")
  eq(plain(wow.chat[#wow.chat - 5]), "Perf Meter: Addons using the most memory (4 of 4), measured 3 s ago:")
  for _ = 1, 20 do wow.slash("/pm top") end
  eq(pc.updates, after, "typing it often costs nothing")
  wow.slash("/pm hide")
  wow.clock = wow.clock + 20
  wow.slash("/pm top")
  eq(pc.updates, after + 1, "hidden meter, old scan: the command measures once")
  eq(ns.IsShown(), false, "and the meter stays hidden")
  pc.combat = true
  wow.clock = wow.clock + 60
  pc.addons[2].kb = 1 -- would change the list if it were measured
  wow.slash("/pm top")
  eq(pc.updates, after + 1, "no scan in combat")
  eq(plain(lastChat(wow)), "Perf Meter: Memory is not measured during combat.")
  eq(plain(wow.chat[#wow.chat - 5]), "Perf Meter: 1. WeakAuras: 80.0 MB (57%)", "the last list before combat")
end)

test("/pm top in combat before any scan, and on a client without the memory functions", function(wow)
  model()
  addons({ { "Details", 4096 } })
  pc.combat = true
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  wow.slash("/pm top")
  eq(plain(lastChat(wow)), "Perf Meter: Addon memory is measured outside of combat.")
  eq(pc.updates, 0)
  local ns = boot(wow)
  UpdateAddOnMemoryUsage = nil
  ns.scan, ns.lastScan = nil, nil
  wow.slash("/pm top")
  eq(plain(lastChat(wow)), "Perf Meter: No addon memory could be measured.")
end)

test("/pm top skips secret names and values like the meter does", function(wow)
  model()
  addons({ { "Visible", 2048 }, { "SecretName", 4096 }, { "Hidden", { secret = true } } })
  local info = C_AddOns.GetAddOnInfo
  C_AddOns.GetAddOnInfo = function(index)
    local name, title, notes, ok, reason, security = info(index)
    if name == "SecretName" then name = { secret = true } end
    return name, title, notes, ok, reason, security
  end
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  local from = #wow.chat + 1
  wow.slash("/pm top")
  local lines = chatFrom(wow, from)
  eq(lines[1], "Addons using the most memory (1 of 1), measured 0 s ago:")
  eq(lines[2], "1. Visible: 2.0 MB (100%)")
end)

test("/pm top before login does nothing", function(wow)
  model()
  wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/pm top 5")
  eq(#wow.chat, 0)
end)

test("help: the top line comes first, then the lines of 1.2 and 1.0", function(wow)
  local ns = boot(wow)
  wow.slash("/pm help")
  eq(plain(wow.chat[#wow.chat - 2]), "Perf Meter: /perfmeter top lists the 10 addons using the most memory in your chat, /perfmeter top 5 only five.")
  eq(plain(wow.chat[#wow.chat - 1]), "Perf Meter: /perfmeter lag 300 warns you in chat at 300 ms latency or more, /perfmeter lag off turns the warning off.")
end)

test("1.2 saved variables: everything kept; the tooltip still lists five addons as before", function(wow)
  local saved = { point = { "BOTTOMLEFT", "BOTTOMLEFT", 300, 40 }, locked = true, hidden = false, lagLimit = 400, lagOff = true }
  local ns = boot(wow, saved)
  local f = PerfMeterFrame
  eq(f.point[1], "BOTTOMLEFT")
  eq(PerfMeterDB.locked, true)
  eq(PerfMeterDB.lagLimit, 400)
  eq(PerfMeterDB.lagOff, true)
  wow.slash("/pm top 2")
  eq(PerfMeterDB.lagLimit, 400, "the top list saves nothing")
  local keys = {}
  for k in pairs(PerfMeterDB) do keys[#keys + 1] = k end
  table.sort(keys)
  eq(table.concat(keys, ","), "hidden,lagLimit,lagOff,locked,point")
  local list = {}
  for i = 1, 8 do list[i] = { "A" .. i, i * 100 } end
  addons(list)
  wow.clock = wow.clock + 20
  run(wow, 1)
  f.scripts.OnEnter(f)
  eq(#wow.tooltip.lines, 11, "title, two game lines, gap, total, five of the eight addons, scan time")
  eq(plain(wow.tooltip.lines[6]), "(800 KB) A8")
end)

test("German client: the top list and its hints in German", function(wow)
  local ns = boot(wow, nil, "deDE")
  local from = #wow.chat + 1
  wow.slash("/pm top 2")
  local lines = chatFrom(wow, from)
  eq(lines[1], "Addons mit dem meisten Speicher (2 von 4), gemessen vor 0 s:")
  eq(lines[2], "1. WeakAuras: 80.0 MB (57%)")
  eq(lines[4], "Alle 4 Addons zusammen: 140.1 MB.")
  wow.slash("/pm top 99")
  eq(plain(lastChat(wow)), "Perf Meter: /perfmeter top braucht eine Zahl von 1 bis 30, zum Beispiel /perfmeter top 5.")
  wow.slash("/pm help")
  eq(plain(wow.chat[#wow.chat - 2]), "Perf Meter: /perfmeter top zeigt dir im Chat die 10 Addons mit dem meisten Speicher, /perfmeter top 5 nur fünf.")
  UpdateAddOnMemoryUsage = nil
  ns.scan, ns.lastScan = nil, nil
  wow.slash("/pm top")
  eq(plain(lastChat(wow)), "Perf Meter: Der Speicher der Addons konnte nicht gemessen werden.")
end)
