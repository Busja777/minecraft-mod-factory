local _, ns = ...
local L = ns.L

-- /metbefore note, /metbefore up, /metbefore down, /metbefore unrate, /metbefore forget, /metbefore list
-- and /metbefore help.

local function help()
  ns.Print(L["/metbefore list shows the last 10 players you grouped with, /metbefore note Name-Realm text sets your note (no text removes it), /metbefore note target text notes your target, /metbefore forget Name-Realm removes a player."])
  ns.Print(L["/metbefore up Name-Realm or /metbefore down Name-Realm gives a player a thumbs up or down (without a name: your target), /metbefore unrate Name-Realm removes it, /metbefore list up or /metbefore list down shows only those players."])
end

local function targetName()
  local name, realm = ns.UnitPlayer("target")
  if not name then
    ns.Print(L["Your target is not a player whose name the game shows right now."])
    return nil
  end
  return ns.DisplayName(name, realm, ns.HomeRealm())
end

local function notUnique(typed, names)
  ns.Print(string.format(L["Several players are called %s, add the realm: %s."], typed, table.concat(names, ", ")))
end

local function setNote(typed, text)
  local p, _, names = ns.SetNote(ns.db.people, typed, text, ns.HomeRealm())
  if names then return notUnique(typed, names) end
  if not p then
    if ns.CleanNote(text) then
      ns.Print(string.format(L["%s is not a name the addon can use."], typed))
    else
      ns.Print(string.format(L["No note on %s to remove."], typed))
    end
    return
  end
  if p.note then
    ns.Print(string.format(L["Note on %s: %s"], p.name, p.note))
  else
    ns.Print(string.format(L["Note on %s removed."], p.name))
  end
end

local function note(rest)
  local who, text = ns.SplitNameAndText(ns.db.people, rest, ns.HomeRealm())
  if not who then return help() end
  if who:lower() == "target" then
    who = targetName()
    if not who then return end
  end
  setNote(who, text)
end

-- 1.2: /metbefore up|down|unrate [Name-Realm|target]; without a name the target.
local function rate(rest, rating)
  local who = strtrim(rest)
  if who == "" or who:lower() == "target" then
    who = targetName()
    if not who then return end
  end
  local p, _, before, names = ns.SetRating(ns.db.people, who, rating, ns.HomeRealm())
  if names then return notUnique(who, names) end
  if not p then
    if rating then
      ns.Print(string.format(L["%s is not a name the addon can use."], who))
    else
      ns.Print(string.format(L["No rating on %s to remove."], who))
    end
    return
  end
  if rating == "up" then
    ns.Print(string.format(L["Thumbs up for %s."], p.name))
  elseif rating == "down" then
    ns.Print(string.format(L["Thumbs down for %s."], p.name))
  elseif before then
    ns.Print(string.format(L["Rating on %s removed."], p.name))
  end
end

local function forget(rest)
  local typed = strtrim(rest)
  if typed == "" then return help() end
  local key, names = ns.Find(ns.db.people, typed, ns.HomeRealm())
  if not key then
    if names and #names > 1 then return notUnique(typed, names) end
    ns.Print(string.format(L["No player called %s is remembered."], typed))
    return
  end
  local name = ns.db.people[key].name or typed
  ns.db.people[key] = nil
  local session = ns.db.session
  if session then
    session.skip = session.skip or {}
    session.skip[key] = true -- stays out while this group lasts
  end
  ns.Print(string.format(L["%s forgotten."], name))
end

local function list(rest)
  local filter = strtrim(rest or ""):lower()
  local rating = (filter == "up" or filter == "down") and filter or nil
  local rows = ns.Recent(ns.db.people, ns.LIST, rating)
  if #rows == 0 then
    if rating == "up" then
      ns.Print(L["No player has a thumbs up from you yet."])
    elseif rating == "down" then
      ns.Print(L["No player has a thumbs down from you yet."])
    else
      ns.Print(L["No players remembered yet. Join a group and they appear here."])
    end
    return
  end
  local now = ns.Read(time) or 0
  if rating == "up" then
    ns.Print(string.format(L["The last %d players with a thumbs up, newest first:"], #rows))
  elseif rating == "down" then
    ns.Print(string.format(L["The last %d players with a thumbs down, newest first:"], #rows))
  else
    ns.Print(string.format(L["The last %d players you grouped with, newest first:"], #rows))
  end
  for _, p in ipairs(rows) do ns.Print(ns.ListText(p, now)) end
end

SLASH_METBEFORE1 = "/metbefore"
SlashCmdList.METBEFORE = function(msg)
  if not ns.db then return end
  local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "note" then
    note(rest)
  elseif cmd == "forget" then
    forget(rest)
  elseif cmd == "up" or cmd == "down" then
    rate(rest, cmd)
  elseif cmd == "unrate" then
    rate(rest, nil)
  elseif cmd == "list" then
    list(rest)
  else
    help()
  end
end
