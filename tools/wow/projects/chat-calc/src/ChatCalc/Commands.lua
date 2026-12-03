local addonName, ns = ...
local L = ns.L

-- /calc <expression> answers in your own chat window. Nothing is ever sent to other players.

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L["Chat Calc"] .. ":|r " .. msg)
end

local function help()
  local sym = ns.CoinSymbols()
  ns.Print(string.format(L["/calc 12%s 50%s * 3 counts in gold, silver and copper, /calc (5 + 3) ^ 2 works with plain numbers. You can use + - * / %% ^ and parentheses."], sym.g, sym.s))
  -- 1.3: percentages and stacks
  ns.Print(string.format(L["/calc 200%s + 15%% adds 15%%, /calc 200%s - 5%% takes 5%% off, /calc 15%% of 2000%s is the share. /calc 5 stacks of 20 counts the items, /calc 437 in stacks of 20 splits them into full stacks and the rest."], sym.g, sym.g, sym.g))
end

-- 1.2: the saved history (ChatCalcDB, per account). The client fills ChatCalcDB before ADDON_LOADED.
function ns.DB()
  if not ns.db then
    ChatCalcDB = ns.CleanDB(ChatCalcDB)
    ns.db = ChatCalcDB
  end
  return ns.db
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
  if event == "ADDON_LOADED" and name == addonName then
    ns.db = nil
    ns.DB()
    self:UnregisterEvent("ADDON_LOADED")
  end
end)

function ns.Calculate(msg)
  local input = strtrim(msg or "")
  local command = ns.Command(input)
  if command == "help" then
    help()
    return
  elseif command == "history" then
    for _, line in ipairs(ns.HistoryLines(ns.DB().history)) do ns.Print(line) end
    return
  elseif command == "clear" then
    ns.DB().history = {}
    ns.Print(L["History cleared."])
    return
  end
  local history = ns.DB().history
  local result, problem = ns.Evaluate(input, nil, ns.LastResult(history))
  if result then
    ns.Print(ns.ResultText(input, result))
    ns.Remember(history, input, result)
  else
    if #input > ns.MAX_INPUT then input = input:sub(1, 40) .. "..." end
    ns.Print(ns.Escape(input) .. ": |cffff6060" .. problem .. "|r")
  end
  return result
end

SLASH_CHATCALC1 = "/calc"
SLASH_CHATCALC2 = "/chatcalc"
SlashCmdList.CHATCALC = function(msg)
  ns.Calculate(msg)
end
