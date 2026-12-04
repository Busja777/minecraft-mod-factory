local _, ns = ...

-- Pure text work: no frames, no events. Everything here runs outside the game in the tests.

ns.MAX_URLS = 500        -- links remembered for clicking; older ones fall back to the link text
ns.DEFAULT_LINES = 100   -- lines /linkcatcher copy takes from the chat window
ns.MAX_LINES = 500
ns.MAX_HISTORY = 50      -- links kept in the saved link history (1.3)
ns.COLOR = "ff3fa9f5"    -- light blue, readable on the dark chat background
ns.LINK_TYPE = "addon:LinkCatcher:"

-- Top-level domains a web address without "www." or a scheme may end in. Kept short on purpose:
-- "1.5", "e.g." or "lol.wtf" must stay plain text.
ns.TLDS = {
  com = true, net = true, org = true, io = true, gg = true, tv = true,
  eu = true, de = true, fr = true, uk = true, co = true, info = true,
}

function ns.IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- End of the escape sequence that starts with "|" at position i of s.
local function codeEnd(s, i)
  local c = s:sub(i + 1, i + 1)
  if c == "H" then -- |H<data>|h<text>|h
    local a = s:find("|h", i + 2, true)
    if not a then return #s end
    local b = s:find("|h", a + 2, true)
    return b and b + 1 or #s
  elseif c == "T" or c == "A" or c == "K" then -- textures, atlases, protected names
    local a = s:find("|" .. c:lower(), i + 2, true)
    return a and a + 1 or #s
  elseif c == "c" then
    if s:sub(i + 2, i + 2) == "n" then -- |cn<colour name>:
      return s:find(":", i + 3, true) or #s
    end
    return math.min(i + 9, #s) -- |cAARRGGBB
  elseif c == "" then
    return i
  end
  return i + 1 -- |r, |n, || and anything else of two characters
end

-- Splits a chat text into plain parts and escape sequences (links, colours, textures).
function ns.Split(s)
  local parts, start = {}, 1
  while true do
    local p = s:find("|", start, true)
    if not p then break end
    if p > start then parts[#parts + 1] = { plain = true, text = s:sub(start, p - 1) } end
    local e = codeEnd(s, p)
    parts[#parts + 1] = { plain = false, text = s:sub(p, e) }
    start = e + 1
  end
  if start <= #s then parts[#parts + 1] = { plain = true, text = s:sub(start) } end
  return parts
end

-- Characters a web address may hold. No spaces, no "|", no brackets.
local RUN = "()([%w%-%._~:/%?#@!%$&%*%+,;=%%'%(%)]+)"

-- Drops punctuation at the end ("see example.com.") and an unbalanced closing parenthesis.
local function trimEnd(tok)
  while #tok > 0 do
    local last = tok:sub(-1)
    if last:find("[%.,;:!%?'%*]") then
      tok = tok:sub(1, -2)
    elseif last == ")" then
      local _, opens = tok:gsub("%(", "")
      local _, closes = tok:gsub("%)", "")
      if closes > opens then tok = tok:sub(1, -2) else break end
    else
      break
    end
  end
  return tok
end

-- "www.example.com", "example.co.uk": labels of letters, digits and hyphens, a letter-only ending.
local function hostOk(host)
  if not host:find("^[%w][%w%-%.]*$") or host:find("%.%.") or host:find("%-%.") then return false end
  local tld = host:match("%.(%a+)$")
  return tld ~= nil and #tld >= 2, tld and tld:lower()
end

-- A character before a web address must not be part of a word, a path or an e-mail address.
local function boundary(tok, at)
  return at == 1 or not tok:sub(at - 1, at - 1):find("[%w@%.%-_/]")
end

-- Position (within tok) and text of the web address in one run of address characters, or nil.
local function urlIn(tok)
  local lower = tok:lower()
  local from = 1
  while true do
    local a = lower:find("https?:%/%/", from)
    local w = lower:find("www%.", from)
    local at = (a and w) and math.min(a, w) or a or w
    if not at then break end
    if boundary(tok, at) then
      local url = trimEnd(tok:sub(at))
      local scheme = url:lower():match("^https?:%/%/()")
      local host = url:sub(scheme or 1):match("^[^/%?#:]*")
      if scheme and host:find("^[%w][%w%-%.]*%.[%w]") and not host:find("%.%.") then return at, url end
      if not scheme and hostOk(host) then return at, url end
    end
    from = at + 1
  end
  -- A bare address like "example.com/guide": whole run, known ending, nothing before the path.
  local lead = tok:find("[%w]")
  if not lead or tok:find("@", 1, true) then return nil end
  local url = trimEnd(tok:sub(lead))
  local host, rest = url:match("^([%w%-%.]+)(.*)$")
  if not host or (rest ~= "" and rest:sub(1, 1) ~= "/") then return nil end
  local ok, tld = hostOk(host)
  if ok and ns.TLDS[tld] and host:match("^[^%.]*"):find("%a") then return lead, url end
  return nil
end

-- Every web address in a plain text: list of { first, last, url } positions.
function ns.FindUrls(text)
  local found = {}
  for pos, tok in text:gmatch(RUN) do
    local at, url = urlIn(tok)
    if at then
      local first = pos + at - 1
      found[#found + 1] = { first, first + #url - 1, url }
    end
  end
  return found
end

function ns.NewStore()
  return { last = 0, urls = {} }
end

-- Keeps a web address for clicking and returns its number; only the newest MAX_URLS stay.
function ns.Remember(store, url)
  store.last = store.last + 1
  store.urls[store.last] = url
  store.urls[store.last - ns.MAX_URLS] = nil
  return store.last
end

function ns.Link(id, url)
  return "|c" .. ns.COLOR .. "|H" .. ns.LINK_TYPE .. id .. "|h[" .. url .. "]|h|r"
end

-- Turns every web address of a chat text into a clickable link. Links, colours and textures
-- already in the text are left alone. Returns the text unchanged (the same string) without addresses.
function ns.Linkify(msg, store)
  local out, count = {}, 0
  for _, part in ipairs(ns.Split(msg)) do
    if part.plain then
      local text, pos = part.text, 1
      for _, hit in ipairs(ns.FindUrls(text)) do
        out[#out + 1] = text:sub(pos, hit[1] - 1)
        out[#out + 1] = ns.Link(ns.Remember(store, hit[3]), hit[3])
        pos = hit[2] + 1
        count = count + 1
      end
      out[#out + 1] = text:sub(pos)
    else
      out[#out + 1] = part.text
    end
  end
  if count == 0 then return msg, 0 end
  return table.concat(out), count
end

-- The number in "addon:LinkCatcher:<n>", or nil for any other link.
function ns.LinkId(link)
  if type(link) ~= "string" then return nil end
  local n = link:match("^addon:LinkCatcher:(%d+)$")
  return n and tonumber(n)
end

-- The address shown in a whole link text "|H...|h[address]|h".
function ns.UrlFromText(text)
  if type(text) ~= "string" then return nil end
  local url = text:match("|h%[(.-)%]|h")
  return url ~= "" and url or nil
end

-- Finds our link among the arguments of a click callback: the first text that is one of our links
-- and the argument after it (the whole link text). Secret values are never looked at.
function ns.PickLink(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if not ns.IsSecret(v) and type(v) == "string" and ns.LinkId(v) then
      local text = select(i + 1, ...)
      if ns.IsSecret(text) then text = nil end
      return v, text
    end
  end
  return nil
end

-- Chat text without colours, textures and link codes: what the player reads, ready to copy.
-- Item and spell links keep their [name], our own links become the bare address.
function ns.StripCodes(s)
  local out = {}
  for _, part in ipairs(ns.Split(s)) do
    local t = part.text
    if part.plain then
      out[#out + 1] = t
    elseif t:sub(2, 2) == "H" then
      local data, shown = t:match("^|H(.-)|h(.-)|h$")
      if data and data:find("^addon:LinkCatcher:") then shown = shown:match("^%[(.*)%]$") or shown end
      out[#out + 1] = shown or ""
    elseif t == "|n" then
      out[#out + 1] = "\n"
    elseif t == "||" then
      out[#out + 1] = "||" -- stays escaped, so the copy box shows one "|"
    elseif t:sub(2, 2) == "K" then
      out[#out + 1] = ns.L["(name)"] -- Battle.net names are protected and cannot be read
    end
  end
  return table.concat(out)
end

-- The last count lines of a chat window as plain text (count nil: every line it holds, the whole tab).
-- Lines the game keeps secret are skipped.
-- Returns nil when the window cannot be read, else lines and the number of skipped lines.
function ns.CollectLines(frame, count)
  if type(frame) ~= "table" or not frame.GetNumMessages or not frame.GetMessageInfo then return nil end
  local total = frame:GetNumMessages()
  if ns.IsSecret(total) or type(total) ~= "number" then return nil end
  local lines, skipped = {}, 0
  local first = count and math.max(1, total - count + 1) or 1
  for i = first, total do
    local text = frame:GetMessageInfo(i)
    if not ns.IsSecret(text) and type(text) == "string" then
      lines[#lines + 1] = ns.StripCodes(text)
    else
      skipped = skipped + 1
    end
  end
  return lines, skipped
end

-- "/linkcatcher copy 50" → 50, clamped; nothing or garbage → the default.
function ns.LineCount(arg)
  local n = tonumber(arg)
  if not n then return ns.DEFAULT_LINES end
  n = math.floor(n)
  if n < 1 then return 1 end
  if n > ns.MAX_LINES then return ns.MAX_LINES end
  return n
end

-- "/linkcatcher tab 3" → 3; nothing → 0 (the tab you are looking at); anything else → nil.
function ns.TabNumber(arg, max)
  arg = arg or ""
  if arg == "" then return 0 end
  if not arg:find("^%d+$") then return nil end
  local n = tonumber(arg)
  if n < 1 or n > max then return nil end
  return n
end

-- Whether a numbered chat window is a tab the player uses, from what GetChatWindowInfo reports
-- (name, ..., shown, locked, docked). Secret or missing values count as "in use", so a tab is never
-- refused only because the game hides its settings.
function ns.TabInUse(name, shown, docked)
  if ns.IsSecret(name) or ns.IsSecret(shown) or ns.IsSecret(docked) then return true end
  if name == nil and shown == nil and docked == nil then return true end -- nothing known
  return (shown or docked) and true or false
end

-- Title of the copy box for a whole tab: "Copy tab: Guild", or "Copy tab" without a readable name.
function ns.TabTitle(name)
  if ns.IsSecret(name) or type(name) ~= "string" then return ns.L["Copy tab"] end
  name = ns.StripCodes(name):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return ns.L["Copy tab"] end
  return string.format(ns.L["Copy tab: %s"], name)
end

-- 1.3: the link history ---------------------------------------------------------------------------------
-- A list of web addresses, newest first, each one once. Only the addresses are kept: no author,
-- channel or time, so the saved file holds nothing else of the chat.

-- Whether a saved value can be an entry of the history: a non-empty address without escape codes.
local function historyEntry(v)
  return not ns.IsSecret(v) and type(v) == "string" and v ~= "" and not v:find("|", 1, true)
end

-- The saved history made safe: anything that is not a list becomes an empty one, broken entries and
-- doubles are dropped (the newer one stays), only the newest MAX_HISTORY are kept.
function ns.CleanHistory(list)
  local out, seen = {}, {}
  if ns.IsSecret(list) or type(list) ~= "table" then return out end
  for _, v in ipairs(list) do
    if #out >= ns.MAX_HISTORY then break end
    if historyEntry(v) and not seen[v] then
      seen[v] = true
      out[#out + 1] = v
    end
  end
  return out
end

-- Puts an address at the top of the history; an address already there moves up instead of
-- appearing twice. The oldest fall out beyond MAX_HISTORY. Returns whether the list changed.
function ns.AddHistory(list, url)
  if not historyEntry(url) then return false end
  for i = #list, 1, -1 do
    if list[i] == url then table.remove(list, i) end
  end
  table.insert(list, 1, url)
  for i = #list, ns.MAX_HISTORY + 1, -1 do list[i] = nil end
  return true
end

-- "/linkcatcher history 3" → 3 when the history holds that many links; anything else → nil.
function ns.HistoryIndex(arg, count)
  if type(arg) ~= "string" or not arg:find("^%d+$") then return nil end
  local n = tonumber(arg)
  if n < 1 or n > count then return nil end
  return n
end
