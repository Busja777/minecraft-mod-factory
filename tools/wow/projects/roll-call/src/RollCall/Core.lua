local _, ns = ...

-- Pure decisions: no frames, no events. Everything here runs outside the game in the tests.
--
-- A round is one roll call:
--   { started, ends, seconds, open, ended, rolls = { entry, ... }, seen = { [name] = true },
--     repeats = number of later rolls of a player already listed, unreadable = number of secret lines,
--     strict, low, high = since 1.2: only rolls of exactly low-high can win (nil: every range can win),
--     only = since 1.3: a tie-break, the list of tied names that can win (nil: everyone can win) }
-- An entry is one player's first roll: { name, roll, low, high, n = arrival order }.

ns.DEFAULT_SECONDS = 30
ns.MIN_SECONDS = 5
ns.MAX_SECONDS = 120
-- The range filter (1.2): whole numbers from MIN_LOW to MAX_HIGH, the low end lower than the high end.
ns.MIN_LOW = 0
ns.MAX_HIGH = 1000000

-- The system line of a /roll, as a GlobalStrings constant (in the player's language) with the
-- English text as fallback: "%s rolls %d (%d-%d)", German "%1$s würfelt. Ergebnis: %2$d (%3$d-%4$d)".
ns.ROLL_TEXT = { "RANDOM_ROLL_RESULT", "%s rolls %d (%d-%d)" }

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- A text the game has in the player's language (a GlobalStrings constant); the English one otherwise.
function ns.GameText(global, english)
  local text = _G[global]
  if type(text) ~= "string" or text == "" or ns.IsSecret(text) then return english end
  return text
end

local MAGIC = "[%^%$%(%)%%%.%[%]%*%+%-%?]"

-- A format string of the game as an anchored Lua pattern. Handles %s, %d, %% and the numbered
-- form %2$d some languages use to change the order of the values. Returns the pattern and, for
-- every capture, the number of the format value it holds; nil for anything else (%.1f, %5d ...).
function ns.FormatPattern(fmt)
  if type(fmt) ~= "string" then return nil end
  local out, order = {}, {}
  local i, len, nextArg = 1, #fmt, 0
  while i <= len do
    local c = fmt:sub(i, i)
    if c == "%" then
      local pos, kind, after = fmt:match("^(%d+)%$([sd])()", i + 1)
      if not pos then
        kind, after = fmt:match("^([sd%%])()", i + 1)
      end
      if not kind then return nil end
      if kind == "%" then
        out[#out + 1] = "%%"
      else
        if pos then
          order[#order + 1] = tonumber(pos)
        else
          nextArg = nextArg + 1
          order[#order + 1] = nextArg
        end
        out[#out + 1] = kind == "s" and "(.+)" or "(%-?%d+)"
      end
      i = after
    else
      out[#out + 1] = c:find(MAGIC) and ("%" .. c) or c
      i = i + 1
    end
  end
  return "^" .. table.concat(out) .. "$", order
end

-- The roll line as { pattern, order }: the game's own text when it has the four expected values
-- (name, roll, low, high), the English text otherwise.
function ns.RollPattern()
  local pattern, order = ns.FormatPattern(ns.GameText(ns.ROLL_TEXT[1], ns.ROLL_TEXT[2]))
  local ok = pattern and #order == 4
  if ok then
    local have = {}
    for _, n in ipairs(order) do have[n] = true end
    ok = have[1] and have[2] and have[3] and have[4]
  end
  if not ok then pattern, order = ns.FormatPattern(ns.ROLL_TEXT[2]) end
  return { pattern = pattern, order = order }
end

-- The roll in a system line: name, roll, low, high. nil for every other line and for secret text.
function ns.ParseRoll(text, rp)
  if type(text) ~= "string" or ns.IsSecret(text) or not rp then return nil end
  local caps = { text:match(rp.pattern) }
  if #caps ~= 4 then return nil end
  local values = {}
  for k, n in ipairs(rp.order) do values[n] = caps[k] end
  local name = values[1]
  local roll, low, high = tonumber(values[2]), tonumber(values[3]), tonumber(values[4])
  if not name or name == "" or not roll or not low or not high then return nil end
  return name, roll, low, high
end

-- The number after /rollcall start: seconds of the round. Empty gives the default, numbers are
-- kept between MIN and MAX. The second value is true when the number had to be changed.
-- nil for anything that is no number.
function ns.Seconds(word)
  word = word or ""
  if word == "" then return ns.DEFAULT_SECONDS, false end
  local n = tonumber(word)
  if not n or n ~= n then return nil end
  n = math.floor(n + 0.5)
  if n < ns.MIN_SECONDS then return ns.MIN_SECONDS, true end
  if n > ns.MAX_SECONDS then return ns.MAX_SECONDS, true end
  return n, false
end

-- A range like "1-100" (1.2): low, high. nil for anything else, for low >= high and outside the limits.
function ns.ParseRange(word)
  if type(word) ~= "string" then return nil end
  local a, b = word:match("^(%d+)%-(%d+)$")
  local low, high = tonumber(a), tonumber(b)
  if not low or not high then return nil end
  if low < ns.MIN_LOW or high > ns.MAX_HIGH or low >= high then return nil end
  return low, high
end

-- A saved range { low, high } as it may come back from the saved variables: a clean copy or nil.
function ns.CleanRange(range)
  if type(range) ~= "table" then return nil end
  local low, high = range.low, range.high
  if type(low) ~= "number" or type(high) ~= "number" then return nil end
  if low ~= math.floor(low) or high ~= math.floor(high) then return nil end
  if low < ns.MIN_LOW or high > ns.MAX_HIGH or low >= high then return nil end
  return { low = low, high = high }
end

-- The words after /rollcall start: "", "30", "1-50" or "30 1-50".
-- → seconds, changed, low, high (low and high nil without a range).
-- → nil, "range" for a bad range, nil, "seconds" for anything else.
function ns.StartArgs(rest)
  local words = {}
  for w in (rest or ""):gmatch("%S+") do words[#words + 1] = w end
  if #words > 2 then return nil, "seconds" end
  local timeWord, rangeWord = words[1] or "", words[2]
  if #words == 1 and timeWord:find("^%d+%-") then timeWord, rangeWord = "", words[1] end
  local seconds, changed = ns.Seconds(timeWord)
  if not seconds then return nil, "seconds" end
  if not rangeWord then return seconds, changed end
  if not rangeWord:find("%d") then return nil, "seconds" end
  local low, high = ns.ParseRange(rangeWord)
  if not low then return nil, "range" end
  return seconds, changed, low, high
end

-- The /roll a player types for a range: /roll for 1-100, /roll 50 for 1-50, /roll 10 20 otherwise.
function ns.RollCommand(low, high)
  if low == 1 and high == 100 then return "/roll" end
  if low == 1 then return "/roll " .. high end
  return "/roll " .. low .. " " .. high
end

-- A list of player names as it may come back from the saved variables (1.3): the names in order,
-- without doubles and empty ones; nil when fewer than two are left (a tie needs two).
function ns.CleanNames(list)
  if type(list) ~= "table" then return nil end
  local out, have = {}, {}
  for _, name in ipairs(list) do
    if type(name) == "string" and name ~= "" and not have[name] then
      have[name] = true
      out[#out + 1] = name
    end
  end
  if #out < 2 then return nil end
  return out
end

-- low and high (1.2) make the round strict: only rolls of exactly that range can win.
-- only (1.3) makes it a tie-break: only these names can win, every other roll is listed but does not count.
function ns.NewRound(now, seconds, low, high, only)
  local round = {
    started = now, ends = now + seconds, seconds = seconds, open = true,
    rolls = {}, seen = {}, repeats = 0, unreadable = 0,
  }
  if low and high then round.strict, round.low, round.high = true, low, high end
  round.only = ns.CleanNames(only)
  return round
end

-- Whether a player may win the round: everyone, or in a tie-break (1.3) only the tied players.
function ns.InTieBreak(round, name)
  if not round or not round.only then return true end
  for _, n in ipairs(round.only) do
    if n == name then return true end
  end
  return false
end

-- The names tied for first place in a finished round (1.3): the players a tie-break is for.
-- nil while the round runs, without a tie, and without a round.
function ns.TieNames(round)
  if not round or round.open then return nil end
  local top = ns.Winners(round)
  if #top < 2 then return nil end
  local names = {}
  for _, r in ipairs(top) do names[#names + 1] = r.name end
  return names
end

-- The saved variables as the addon finds them at login (1.0 to 1.3) → the cleaned table and the
-- last finished round (nil when there is none or it was broken or still running).
function ns.Migrate(saved)
  local db = type(saved) == "table" and saved or {}
  db.version = 2 -- 1.3 only adds last.only, which older saves simply lack
  db.range = ns.CleanRange(db.range) -- 1.2: the range for every roll call; nil before 1.2
  local last = db.last
  if type(last) ~= "table" or type(last.rolls) ~= "table" or last.open then
    db.last = nil
    return db, nil
  end
  last.unreadable = tonumber(last.unreadable) or 0
  last.repeats = tonumber(last.repeats) or 0
  if last.strict then
    local r = ns.CleanRange(last)
    if r then last.strict, last.low, last.high = true, r.low, r.high else last.strict = nil end
  end
  if not last.strict then last.strict, last.low, last.high = nil, nil, nil end
  last.only = ns.CleanNames(last.only) -- 1.3: a saved tie-break; nil before 1.3
  return db, last
end

-- Books a roll. → "added", "repeat" (the player already rolled in this round) or "closed".
function ns.AddRoll(round, name, roll, low, high)
  if not round or not round.open then return "closed" end
  if round.seen[name] then
    round.repeats = round.repeats + 1
    return "repeat"
  end
  round.seen[name] = true
  round.rolls[#round.rolls + 1] = { name = name, roll = roll, low = low, high = high, n = #round.rolls + 1 }
  return "added"
end

-- A line the game would not show to addons (a secret value): it may have been a roll.
function ns.AddUnreadable(round)
  if not round or not round.open then return end
  round.unreadable = round.unreadable + 1
end

-- Closes a round. false when it was not open.
function ns.Close(round, now)
  if not round or not round.open then return false end
  round.open = false
  round.ended = now
  return true
end

function ns.Remaining(round, now)
  if not round or not round.open then return 0 end
  local left = round.ends - now
  return left > 0 and left or 0
end

-- A roll that is not the expected range: the round's range when it is strict (1.2), the usual
-- /roll (1-100) otherwise, for example /roll 1000 or /roll 50 100.
function ns.IsOdd(entry, round)
  local low, high = 1, 100
  if round and round.strict then low, high = round.low, round.high end
  return entry.low ~= low or entry.high ~= high
end

-- Whether a roll can win: every roll, unless the round is strict and the roll is odd, or the round
-- is a tie-break (1.3) and the player was not tied.
function ns.Counts(entry, round)
  if not ns.InTieBreak(round, entry.name) then return false end
  return not (round and round.strict) or not ns.IsOdd(entry, round)
end

-- The rolls, highest first; equal rolls keep the order they arrived in. Each row has rank (equal
-- rolls share it: 1, 2, 2, 4), tie (another player rolled the same), odd (not the expected range)
-- counts (can win) and outside (1.3: not one of the tied players of a tie-break). In a strict round or
-- a tie-break the rolls that cannot win come last, without a rank.
function ns.Standings(round)
  local list = {}
  if not round then return list end
  for _, e in ipairs(round.rolls) do
    list[#list + 1] = { e = e, counts = ns.Counts(e, round) }
  end
  table.sort(list, function(a, b)
    if a.counts ~= b.counts then return a.counts end
    if a.e.roll ~= b.e.roll then return a.e.roll > b.e.roll end
    return a.e.n < b.e.n
  end)
  local count = {}
  for _, x in ipairs(list) do
    if x.counts then count[x.e.roll] = (count[x.e.roll] or 0) + 1 end
  end
  local rows = {}
  for i, x in ipairs(list) do
    local e, prev = x.e, rows[i - 1]
    local rank
    if x.counts then rank = (prev and prev.roll == e.roll) and prev.rank or i end
    rows[i] = {
      name = e.name, roll = e.roll, low = e.low, high = e.high, rank = rank,
      tie = x.counts and count[e.roll] > 1, odd = ns.IsOdd(e, round), counts = x.counts,
      outside = not ns.InTieBreak(round, e.name),
    }
  end
  return rows
end

-- The highest rolls that can win: one row for a clear winner, several for a tie, none without rolls.
function ns.Winners(round)
  local rows = ns.Standings(round)
  local top = {}
  for _, r in ipairs(rows) do
    if not r.counts or r.roll ~= rows[1].roll then break end
    top[#top + 1] = r
  end
  return top
end

function ns.RangeText(row)
  return string.format("%d-%d", row.low, row.high)
end

-- The note on how ranges count: the strict range of the round, or the 1.0 note when an odd roll is there.
function ns.RangeNote(round)
  local L = ns.L
  if not round then return nil end
  if round.strict then return string.format(L["Only rolls of %s count, orange ones cannot win."], ns.RangeText(round)) end
  for _, e in ipairs(round.rolls) do
    if ns.IsOdd(e, round) then return L["Orange ranges are not 1-100."] end
  end
  return nil
end

-- The note of a tie-break (1.3): who can win. nil for every other round.
function ns.TieBreakNote(round)
  if not round or not round.only then return nil end
  return string.format(ns.L["Tie-break: only %s can win, other rolls do not count."], table.concat(round.only, ", "))
end

-- The result as one chat line.
function ns.ResultText(round)
  local L = ns.L
  local top = ns.Winners(round)
  local tiebreak = round and round.only
  if #top == 0 then
    if tiebreak and #round.rolls > 0 then
      -- a tied player rolled, but not in the range: the 1.2 text; otherwise none of them rolled
      for _, e in ipairs(round.rolls) do
        if ns.InTieBreak(round, e.name) and round.strict then
          return string.format(L["No roll in the range %s was seen."], ns.RangeText(round))
        end
      end
      return string.format(L["None of the tied players rolled: %s."], table.concat(round.only, ", "))
    end
    if round and round.strict and #round.rolls > 0 then
      return string.format(L["No roll in the range %s was seen."], ns.RangeText(round))
    end
    return L["No rolls were seen."]
  end
  if #top == 1 then
    local w = top[1]
    if tiebreak then
      if ns.IsOdd(w, round) then
        return string.format(L["Tie-break winner: %s with %d (%s, not 1-100)."], w.name, w.roll, ns.RangeText(w))
      end
      return string.format(L["Tie-break winner: %s with %d (%s)."], w.name, w.roll, ns.RangeText(w))
    end
    if ns.IsOdd(w, round) then
      return string.format(L["Winner: %s with %d (%s, not 1-100)."], w.name, w.roll, ns.RangeText(w))
    end
    return string.format(L["Winner: %s with %d (%s)."], w.name, w.roll, ns.RangeText(w))
  end
  local names = {}
  for _, r in ipairs(top) do names[#names + 1] = r.name end
  if tiebreak then
    return string.format(L["Tie again at %d: %s."], top[1].roll, table.concat(names, ", "))
  end
  return string.format(L["Tie at %d: %s."], top[1].roll, table.concat(names, ", "))
end
