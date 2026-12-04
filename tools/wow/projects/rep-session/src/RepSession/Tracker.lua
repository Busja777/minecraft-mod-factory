local _, ns = ...

-- Reads the watched faction (the reputation bar) and, since 1.2, every other faction whenever the game
-- reports a change.

ns.session = ns.NewSession(GetTime())
ns.watched = nil -- factionID of the faction on the reputation bar, nil when none is watched

-- A faction as a reading, from the table C_Reputation returns for it (watched, by index or by ID).
-- nil when the game keeps the numbers to itself or the faction has no bar.
function ns.ReadFaction(data)
  if type(data) ~= "table" or ns.IsSecret(data.factionID) then return nil end
  local id = ns.Plain(data.factionID)
  if not id or id == 0 then return nil end
  local name = ns.PlainText(data.name) or "?"

  if C_Reputation and C_Reputation.IsMajorFaction and C_MajorFactions and C_MajorFactions.GetMajorFactionData then
    local isMajor = C_Reputation.IsMajorFaction(id)
    if not ns.IsSecret(isMajor) and isMajor then
      local hasMax = false
      if C_MajorFactions.HasMaximumRenown then
        local v = C_MajorFactions.HasMaximumRenown(id)
        hasMax = not ns.IsSecret(v) and v == true
      end
      return ns.RenownReading(id, name, C_MajorFactions.GetMajorFactionData(id), hasMax)
    end
  end

  if C_GossipInfo and C_GossipInfo.GetFriendshipReputation then
    local friend = C_GossipInfo.GetFriendshipReputation(id)
    local ranks = C_GossipInfo.GetFriendshipReputationRanks and C_GossipInfo.GetFriendshipReputationRanks(id) or nil
    local reading = ns.FriendReading(id, name, friend, ranks)
    if reading then return reading end
  end

  return ns.StandardReading(data, MAX_REPUTATION_REACTION)
end

-- The watched faction right now as a reading, or nil when none is watched or the game keeps the numbers
-- to itself. The second value is true only when the game clearly says no faction is watched.
function ns.ReadWatched()
  if not C_Reputation or not C_Reputation.GetWatchedFactionData then return nil, false end
  local data = C_Reputation.GetWatchedFactionData()
  if type(data) ~= "table" then return nil, true end
  if ns.IsSecret(data.factionID) then return nil, false end
  local id = ns.Plain(data.factionID)
  if not id or id == 0 then return nil, true end
  return ns.ReadFaction(data), false
end

-- 1.2: every faction of the reputation panel's list (the ones under a collapsed header are not in it) and
-- every faction this session has seen before, read by its ID, so a faction counts on after its header is
-- collapsed. Each one is booked into the session; the first sight is its baseline.
function ns.SampleOthers(now)
  if not C_Reputation then return end
  local seen = {}
  if C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex then
    local count = ns.Plain(C_Reputation.GetNumFactions()) or 0
    for i = 1, count do
      local data = C_Reputation.GetFactionDataByIndex(i)
      local id = ns.ListFaction(data)
      if id and not seen[id] then
        seen[id] = true
        local reading = ns.ReadFaction(data)
        if reading then ns.Record(ns.session, reading, now) end
      end
    end
  end
  if C_Reputation.GetFactionDataByID then
    local known = {}
    for id in pairs(ns.session.factions) do
      if not seen[id] then known[#known + 1] = id end
    end
    for _, id in ipairs(known) do
      local reading = ns.ReadFaction(C_Reputation.GetFactionDataByID(id))
      if reading and reading.id == id then ns.Record(ns.session, reading, now) end
    end
  end
end

function ns.Sample()
  local now = GetTime()
  local reading, none = ns.ReadWatched()
  if not reading then
    -- A secret or missing value keeps the faction shown so far; only "nothing watched" clears it.
    if none then ns.watched = nil end
  else
    ns.watched = reading.id
    ns.Record(ns.session, reading, now)
  end
  ns.SampleOthers(now)
  if ns.Refresh then ns.Refresh() end
end

-- The view of the watched faction, or nil.
function ns.Current(now)
  local track = ns.watched and ns.session.factions[ns.watched]
  if not track then return nil end
  return ns.View(track, now or GetTime())
end

-- 1.2: the other factions that gained or lost reputation this session, and how many did not fit.
-- Empty when the player turned them off.
function ns.CurrentOthers(now)
  if ns.db and ns.db.others == false then return {}, 0 end
  return ns.Others(ns.session, ns.watched, now or GetTime())
end

-- 1.3: books the session that ends now into the saved history (nothing before login, nothing without a gain).
function ns.EndSession()
  if not ns.db then return nil end
  local char = UnitName and ns.PlainText(UnitName("player")) or nil
  return ns.Archive(ns.db.history, ns.session, GetTime(), time(), char)
end

-- Starts the session again: every faction is measured from now on. Since 1.3 the old one goes into the history.
function ns.Reset()
  ns.EndSession()
  ns.session = ns.NewSession(GetTime())
  ns.Sample()
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame

frame:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    RepSessionDB = ns.Settings(RepSessionDB)
    ns.db = RepSessionDB
  elseif event == "PLAYER_LOGOUT" then -- logout, quit and /reload: the session ends, before the game saves
    ns.EndSession()
  else -- PLAYER_ENTERING_WORLD sets the baseline, UPDATE_FACTION books the gains
    ns.Sample()
  end
end)

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UPDATE_FACTION")
frame:RegisterEvent("PLAYER_LOGOUT")
