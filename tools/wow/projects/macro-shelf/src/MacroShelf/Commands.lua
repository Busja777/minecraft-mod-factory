local _, ns = ...
local L = ns.L

-- /macroshelf (alias /mshelf): window, export, import, backup, restore and help;
-- since 1.2 the sets: save, load, sets and delset; since 1.3 undo.

local function help()
  ns.Print(L["/macroshelf opens the window, /macroshelf export shows your macros as text, /macroshelf import opens the paste box, /macroshelf backup saves your macros, /macroshelf restore creates the missing ones from the backup. Short form: /mshelf."])
  ns.Print(string.format(L["Sets: /macroshelf save <name> saves your macros as a named set, /macroshelf load <name> creates its missing macros, /macroshelf sets lists them, /macroshelf delset <name> deletes one. Up to %d sets."], ns.MAX_SETS))
  ns.Print(string.format(L["/macroshelf undo takes back the last change Macro Shelf made to your macros, backup or sets, one step at a time, up to %d steps."], ns.MAX_UNDO))
  ns.Print(ns.BackupStatus())
end

-- 1.2: the set commands take a name and the word confirm.
local SET_COMMANDS = { save = "SaveSetNow", load = "LoadSet", delset = "DeleteSetNow" }

local function setCommand(fn, rest)
  local name, confirm, extra = ns.SplitName(rest)
  if extra then
    ns.SetStatus({ string.format(L["A set name is one word of up to %d characters."], ns.MAX_SET_NAME) })
  else
    ns.SetStatus(ns[fn](name, confirm))
  end
end

SLASH_MACROSHELF1 = "/macroshelf"
SLASH_MACROSHELF2 = "/mshelf"
SlashCmdList.MACROSHELF = function(msg)
  if not ns.db then return end
  local cmd = strtrim(msg or ""):lower()
  local word, rest = strtrim(msg or ""):match("^(%S+)%s*(.-)$")
  word = word and word:lower()
  if SET_COMMANDS[word] then
    setCommand(SET_COMMANDS[word], rest)
  elseif cmd == "sets" then
    ns.SetStatus(ns.SetLines())
  elseif cmd == "" or cmd == "export" then
    ns.ShowExport()
  elseif cmd == "import" then
    ns.ShowImport()
  elseif cmd == "backup" then
    ns.SetStatus(ns.Backup())
  elseif cmd == "restore" then
    ns.SetStatus(ns.Restore())
  elseif cmd == "undo" then
    ns.SetStatus(ns.Undo())
  else
    help()
  end
end
