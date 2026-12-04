-- Tests for Macro Shelf, run by tools/wow/client/run.lua.

-- The stand-in client has no macros; these are the game functions and constants the addon reads.
local STAND_IN = {
  "GetNumMacros", "GetMacroInfo", "CreateMacro", "EditMacro", "DeleteMacro", "InCombatLockdown",
  "MAX_ACCOUNT_MACROS", "MAX_CHARACTER_MACROS",
}
local game

local SECRET = { secret = true }

-- The macros of the game: account = { { name, icon, body }, ... }, character = { ... }.
-- Character macros sit behind the account slots (index MAX_ACCOUNT_MACROS + 1 and up), as in Retail.
local function client(g)
  game = { account = {}, character = {}, combat = false, created = {}, edited = 0, maxAccount = 120, maxCharacter = 18 }
  for k, v in pairs(g or {}) do game[k] = v end
  MAX_ACCOUNT_MACROS = game.maxAccount
  MAX_CHARACTER_MACROS = game.maxCharacter
  local function base() return MAX_ACCOUNT_MACROS or 120 end
  GetNumMacros = function()
    if game.secretCount then return SECRET, SECRET end
    return #game.account, #game.character
  end
  GetMacroInfo = function(i)
    local m
    if i <= base() then m = game.account[i] else m = game.character[i - base()] end
    if not m then return nil end
    return m[1], m[2], m[3]
  end
  CreateMacro = function(name, icon, body, perCharacter)
    table.insert(game.created, { name = name, icon = icon, body = body, perCharacter = perCharacter })
    if game.refuse then error("refused") end
    local list = perCharacter and game.character or game.account
    local max = perCharacter and game.maxCharacter or game.maxAccount
    if #list >= max then error("too many macros") end
    table.insert(list, { name, icon, body })
    return perCharacter and base() + #list or #list
  end
  EditMacro = function() game.edited = game.edited + 1 end
  DeleteMacro = function() game.edited = game.edited + 1 end
  InCombatLockdown = function() return game.combat end
end

local function boot(wow, g, saved)
  client(g)
  MacroShelfDB = saved
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.fire("PLAYER_LOGIN")
  return ns
end

local function chatSince(wow, from)
  local out = {}
  for i = from + 1, #wow.chat do out[#out + 1] = wow.chat[i] end
  return table.concat(out, "\n")
end
local function has(text, part) return text:find(part, 1, true) ~= nil end
local function rep(s, n) return string.rep(s, n) end

local EXAMPLE = table.concat({
  "# Macro Shelf export, 2 macros.",
  "",
  "[macro] account 135808 Pull",
  ">/cast Fireball",
  ">/say Pulling!",
  "[end]",
  "",
  "[macro] character 134400 Mount",
  ">#showtooltip",
  ">/cast [flyable] Swift Gryphon; Brown Horse",
  "[end]",
}, "\n")

test("addon defines only its own globals", function(wow, installed, before)
  local ns = boot(wow, { account = { { "Pull", 1, "/cast Fireball" } }, character = { { "Mount", 2, "/mount" } } })
  wow.slash("/macroshelf")
  wow.slash("/mshelf export")
  wow.slash("/mshelf import")
  wow.slash("/mshelf backup")
  wow.slash("/mshelf restore")
  wow.slash("/mshelf help")
  ns.Window().box:SetText(EXAMPLE)
  ns.Window().create:Click()
  local allowed = { MacroShelfDB = true, MacroShelfFrame = true, SLASH_MACROSHELF1 = true, SLASH_MACROSHELF2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("login creates the saved table, keeps a backup and repairs broken parts", function(wow)
  local saved = { account = { at = 5, macros = { { name = "A", icon = 1, body = "x" } } }, chars = { ["Yubi-Silvermoon"] = { at = 5, macros = {} } } }
  local ns = boot(wow, nil, saved)
  eq(MacroShelfDB.version, 1)
  eq(ns.db, MacroShelfDB)
  eq(MacroShelfDB.account.macros[1].name, "A")
  eq(type(MacroShelfDB.chars["Yubi-Silvermoon"]), "table")
  boot(wow, nil, { chars = "broken", account = 7 })
  eq(type(MacroShelfDB.chars), "table")
  eq(MacroShelfDB.account, nil)
  boot(wow, nil, "nonsense")
  eq(type(MacroShelfDB), "table")
end)

test("export writes every account and character macro, escaping | and \\", function(wow)
  local ns = boot(wow, {
    account = { { "Pull", 135808, "/cast Fireball\n/say Pulling!" }, { "Pipe|Name", 134400, "/run print(1 or 2)|\\n" } },
    character = { { "Mount", 134400, "" } },
  })
  local text = ns.ExportText(ns.CurrentList())
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  eq(lines[1], "# Macro Shelf export, 3 macros. Paste it into /macroshelf import.")
  eq(lines[3], "[macro] account 135808 Pull")
  eq(lines[4], ">/cast Fireball")
  eq(lines[5], ">/say Pulling!")
  eq(lines[6], "[end]")
  eq(lines[8], "[macro] account 134400 Pipe\\!Name")
  eq(lines[9], ">/run print(1 or 2)\\!\\\\n")
  eq(lines[12], "[macro] character 134400 Mount")
  eq(lines[13], ">", "an empty macro keeps one empty line")
  eq(text:find("|", 1, true), nil, "the export never holds a |")
end)

test("an export reads back to exactly the same macros", function(wow)
  local ns = boot(wow, {
    account = { { "Pull", 135808, "/cast Fireball\n\n/say  two spaces " }, { "Wéird\\|", "INV_Misc_QuestionMark", "a|b\\c\\\\d" } },
    character = { { "Mount", 134400, "" }, { rep("x", 16), 7, rep("y", 255) } },
  })
  local list = ns.CurrentList()
  local back, errors = ns.Parse(ns.ExportText(list))
  eq(errors, nil)
  eq(#back, #list)
  for i, m in ipairs(list) do
    eq(back[i].scope, m.scope); eq(back[i].name, m.name); eq(back[i].icon, m.icon); eq(back[i].body, m.body)
  end
end)

test("the parser accepts Windows line breaks, comments, indented lines and texture names", function(wow)
  local ns = boot(wow)
  local text = "\r\n  # my macros\r\n[macro] ACCOUNT inv_misc_bag_08 Bag  \r\n   >/click ContainerFrame1\r\n  [end]  \r\n"
  local list, errors = ns.Parse(text)
  eq(errors, nil)
  eq(#list, 1)
  eq(list[1].scope, "account")
  eq(list[1].icon, "inv_misc_bag_08")
  eq(list[1].name, "Bag")
  eq(list[1].body, "/click ContainerFrame1")
  list = ns.Parse(EXAMPLE)
  eq(#list, 2)
  eq(list[2].scope, "character")
  eq(list[2].icon, 134400)
  eq(list[2].body, "#showtooltip\n/cast [flyable] Swift Gryphon; Brown Horse")
end)

test("malformed text is refused as a whole, with line numbers", function(wow)
  local ns = boot(wow)
  local cases = {
    { "[macro] account 1 A\n>/x", "Line 1: the macro is not closed with [end]." },
    { "[macro] account 1 A\n/x\n[end]", "Line 2: every line of a macro starts with >" },
    { "[macro] guild 1 A\n>x\n[end]", "Line 1: the place must be account or character." },
    { "[macro] account -5 A\n>x\n[end]", "Line 1: the icon is not valid." },
    { "[macro] account 0 A\n>x\n[end]", "Line 1: the icon is not valid." },
    { "[macro] account 1\n>x\n[end]", "Line 1: a macro starts with [macro]" },
    { "[macro] account 1 " .. rep("n", 17) .. "\n>x\n[end]", "Line 1: the name is longer than 16 characters." },
    { "[macro] account 1 A\n>" .. rep("b", 256) .. "\n[end]", "Line 1: the macro text is longer than 255 characters." },
    { "[macro] account 1 A\n>" .. rep("b", 200) .. "\n>" .. rep("b", 55) .. "\n[end]", "Line 1: the macro text is longer than 255 characters." },
    { "[macro] account 1 A\n>a|b\n[end]", "Line 2: write \\! instead of |." },
    { "[macro] account 1 A\n>a\\nb\n[end]", "Line 2: a \\ must be followed by \\ or !." },
    { "[macro] account 1 A|B\n>x\n[end]", "Line 1: write \\! instead of |." },
    { "/cast Fireball", "Line 1: this line is not part of a macro." },
    { "", "The text holds no macros." },
    { "# only a comment\n\n", "The text holds no macros." },
  }
  for _, c in ipairs(cases) do
    local list, errors = ns.Parse(c[1])
    eq(list, nil, c[1])
    eq(has(errors[1], c[2]), true, "got " .. tostring(errors[1]) .. " for " .. c[1])
  end
  local list, errors = ns.Parse(EXAMPLE .. "\n[macro] account 1 Bad\n>x")
  eq(list, nil, "one broken macro refuses the good ones too")
  eq(#errors, 1)
  eq(ns.Parse(nil), nil)
  eq(ns.Parse(SECRET), nil)
end)

test("names count characters, not bytes", function(wow)
  local ns = boot(wow)
  eq(ns.Length("Ängste"), 6)
  local name = rep("ä", 16)
  local list = ns.Parse("[macro] account 1 " .. name .. "\n>" .. rep("ü", 255) .. "\n[end]")
  eq(#list, 1, "16 umlauts and 255 umlauts fit")
  eq(ns.Parse("[macro] account 1 " .. name .. "ä\n>x\n[end]"), nil)
  eq(ns.Escape("a|b\\c"), "a\\!b\\\\c")
  eq(ns.Unescape("a\\!b\\\\c"), "a|b\\c")
  eq(ns.Unescape("end\\"), nil, "a lone \\ at the end")
end)

test("import creates the macros in the right place with icon and text", function(wow)
  local ns = boot(wow)
  local lines, done = ns.Import(EXAMPLE)
  eq(done, true)
  eq(lines[1], "Created 2 macros.")
  eq(#game.created, 2)
  eq(game.created[1].name, "Pull")
  eq(game.created[1].icon, 135808)
  eq(game.created[1].body, "/cast Fireball\n/say Pulling!")
  eq(game.created[1].perCharacter, false)
  eq(game.created[2].name, "Mount")
  eq(game.created[2].perCharacter, true)
  eq(#game.account, 1); eq(#game.character, 1)
end)

test("an existing macro is never changed: same text counts as there, other text is skipped", function(wow)
  local ns = boot(wow, {
    account = { { "Pull", 135808, "/cast Fireball\n/say Pulling!" } },
    character = { { "Mount", 134400, "/mount" } },
  })
  local lines = ns.Import(EXAMPLE)
  eq(#game.created, 0)
  eq(game.edited, 0, "EditMacro and DeleteMacro are never called")
  eq(lines[1], "Created 0 macros.")
  eq(lines[2], "Already there: Pull.")
  eq(lines[3], "Skipped, a different macro with this name exists (rename one to keep both): Mount.")
  eq(game.character[1][3], "/mount")
  ns.Import("[macro] account 1 Pull\n>other\n[end]\n[macro] character 1 Pull\n>other\n[end]")
  eq(#game.created, 1, "the same name in the other place is a different macro")
  eq(game.created[1].perCharacter, true)
end)

test("a name twice in one import creates it once", function(wow)
  local ns = boot(wow)
  local lines = ns.Import("[macro] account 1 A\n>x\n[end]\n[macro] account 1 A\n>x\n[end]\n[macro] account 1 A\n>y\n[end]")
  eq(#game.created, 1)
  eq(lines[2], "Already there: A.")
  eq(has(lines[3], "rename one to keep both): A."), true)
end)

test("only as many macros as there are free slots are created", function(wow)
  local account = {}
  for i = 1, 119 do account[i] = { "acc" .. i, 1, "" } end
  local character = {}
  for i = 1, 18 do character[i] = { "chr" .. i, 1, "" } end
  local ns = boot(wow, { account = account, character = character })
  local lines = ns.Import("[macro] account 1 A\n>x\n[end]\n[macro] account 1 B\n>x\n[end]\n[macro] character 1 C\n>x\n[end]")
  eq(#game.created, 1)
  eq(game.created[1].name, "A")
  eq(lines[1], "Created 1 macro.")
  eq(lines[2], "No free macro slot left for: B, C.")
  local free = ns.FreeSlots(130, 20)
  eq(free.account, 0); eq(free.character, 0)
end)

test("in combat nothing is created", function(wow)
  local ns = boot(wow, nil, { chars = {}, account = { at = 1, macros = { { name = "A", icon = 1, body = "x" } } } })
  game.combat = true
  local lines, done = ns.Import(EXAMPLE)
  eq(done, false)
  eq(lines[1], "Macros cannot be created in combat. Try again after the fight.")
  local from = #wow.chat
  wow.slash("/mshelf restore")
  eq(has(chatSince(wow, from), "cannot be created in combat"), true)
  eq(#game.created, 0)
  game.combat = false
  wow.slash("/mshelf restore")
  eq(#game.created, 1)
end)

test("missing slot constants fall back to Retail's 120 and 18", function(wow)
  local ns = boot(wow, { maxAccount = false, maxCharacter = false, character = { { "Mine", 5, "/wave" } } })
  MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = nil, nil
  local a, c = ns.Limits()
  eq(a, 120); eq(c, 18)
  local now = ns.ReadMacros()
  eq(now.character[1].name, "Mine", "character macros are read from slot 121 on")
  MAX_ACCOUNT_MACROS = SECRET
  eq((ns.Limits()), 120, "a secret constant is not used")
  MAX_ACCOUNT_MACROS = 36
  eq((ns.Limits()), 36)
end)

test("backup keeps account macros and each character's macros apart", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } }, character = { { "Mount", 134400, "/mount" } } })
  local from = #wow.chat
  wow.slash("/macroshelf backup")
  local out = chatSince(wow, from)
  eq(has(out, "Saved 1 account macros."), true)
  eq(has(out, "Saved 1 character macros."), true)
  eq(MacroShelfDB.account.at, wow.now)
  eq(MacroShelfDB.account.macros[1].body, "/cast Fireball")
  eq(MacroShelfDB.chars["Yubi-Silvermoon"].macros[1].name, "Mount")
  local saved = MacroShelfDB
  wow.player = "Ohm"
  boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } }, character = { { "Heal", 1, "/cast Heal" } } }, saved)
  wow.slash("/mshelf backup")
  eq(MacroShelfDB.chars["Ohm-Silvermoon"].macros[1].name, "Heal")
  eq(MacroShelfDB.chars["Yubi-Silvermoon"].macros[1].name, "Mount", "another character's backup stays")
  wow.player = nil
end)

test("a place without macros right now never wipes its backup", function(wow)
  local saved = { chars = { ["Yubi-Silvermoon"] = { at = 1, macros = { { name = "Mount", icon = 1, body = "/mount" } } } },
    account = { at = 1, macros = { { name = "Pull", icon = 1, body = "x" } } } }
  local ns = boot(wow, { account = { { "New", 1, "y" } } }, saved)
  local lines = ns.Backup()
  eq(lines[1], "Saved 1 account macros.")
  eq(lines[2], "No character macros found right now, the older backup of 1 was kept.")
  eq(MacroShelfDB.account.macros[1].name, "New")
  eq(MacroShelfDB.chars["Yubi-Silvermoon"].macros[1].name, "Mount")
  eq(MacroShelfDB.chars["Yubi-Silvermoon"].at, 1)
end)

test("restore creates only the missing macros from the backup", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" }, { "Taunt", 1, "/cast Taunt" } }, character = { { "Mount", 134400, "/mount" } } })
  ns.Backup()
  table.remove(game.account, 2)
  game.character[1] = { "Mount", 134400, "/mount changed" }
  local lines = ns.Restore()
  eq(#game.created, 1)
  eq(game.created[1].name, "Taunt")
  eq(game.created[1].perCharacter, false)
  eq(lines[1], "Created 1 macro.")
  eq(lines[2], "Already there: Pull.")
  eq(has(lines[3], "Mount"), true, "the changed macro is skipped, not overwritten")
  eq(game.character[1][3], "/mount changed")
  eq(game.edited, 0)
end)

test("restore without a backup says what to do", function(wow)
  local ns = boot(wow)
  eq(ns.Restore()[1], "There is no backup yet. Type /macroshelf backup first.")
  eq(#game.created, 0)
  eq(has(ns.BackupStatus(), "no account backup, no character backup"), true)
end)

test("a backup with a broken entry restores the rest and names the broken one", function(wow)
  local ns = boot(wow, nil, { chars = {}, account = { at = 1, macros = {
    { name = "Good", icon = 1, body = "x" }, { name = rep("z", 20), icon = 1, body = "x" }, { name = "NoIcon", icon = "bad icon", body = "x" },
  } } })
  local lines = ns.Restore()
  eq(#game.created, 1)
  eq(lines[1], "Created 1 macro.")
  eq(has(lines[2], "Not valid: " .. rep("z", 20) .. ", NoIcon (the name is longer than 16 characters)."), true)
end)

test("secret or missing values from the game are skipped", function(wow)
  local ns = boot(wow, { account = { { SECRET, 1, "x" }, { "Plain", SECRET, SECRET } } })
  local now = ns.ReadMacros()
  eq(#now.account, 1)
  eq(now.account[1].name, "Plain")
  eq(now.account[1].icon, 134400, "a secret icon becomes the question mark")
  eq(now.account[1].body, "")
  game.secretCount = true
  local _, a, c = ns.ReadMacros()
  eq(a, 0); eq(c, 0)
  GetMacroInfo = function() error("not available") end
  game.secretCount = false
  eq(#ns.ReadMacros().account, 0)
  GetNumMacros = nil
  eq(#ns.CurrentList(), 0)
end)

test("when the game refuses a macro or cannot create macros, the report says so", function(wow)
  local ns = boot(wow)
  game.refuse = true
  local lines = ns.Import(EXAMPLE)
  eq(lines[1], "Created 0 macros.")
  eq(lines[2], "The game refused: Pull, Mount.")
  CreateMacro = nil
  eq(ns.Import(EXAMPLE)[1], "This game client does not let addons create macros.")
end)

test("slash commands: both names, the window modes and the help", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } } })
  wow.slash("/macroshelf")
  local ui = ns.Window()
  eq(ui:IsShown(), true)
  eq(ui.mode, "export")
  eq(has(ui.box:GetText(), "[macro] account 135808 Pull"), true)
  eq(ui.create:IsShown(), false)
  eq(has(ui.status:GetText(), "Backup: no account backup"), true)
  wow.slash("/mshelf import")
  eq(ui.mode, "import")
  eq(ui.box:GetText(), "")
  eq(ui.create:IsShown(), true)
  wow.slash("/mshelf EXPORT")
  eq(ui.mode, "export")
  local from = #wow.chat
  wow.slash("/mshelf what")
  local out = chatSince(wow, from)
  eq(has(out, "|cffffd100Macro Shelf:|r /macroshelf opens the window"), true)
  eq(has(out, "Short form: /mshelf."), true)
  eq(has(out, "Backup: no account backup, no character backup."), true)
  eq(SLASH_MACROSHELF1, "/macroshelf")
  eq(SLASH_MACROSHELF2, "/mshelf")
  for _, f in ipairs(UISpecialFrames) do eq(f, "MacroShelfFrame") end
end)

test("the export box is read only, the import box creates macros from pasted text", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } } })
  ns.ShowExport()
  local ui = ns.Window()
  local text = ui.box:GetText()
  ui.box:SetText("typed over")
  ui.box.scripts.OnTextChanged(ui.box, true)
  eq(ui.box:GetText(), text, "typing puts the export back")
  ns.ShowImport()
  ui.box:SetText("[macro] character 1 Wave\n>/wave\n[end]")
  ui.box.scripts.OnTextChanged(ui.box, true)
  local from = #wow.chat
  ui.create:Click()
  eq(#game.created, 1)
  eq(game.created[1].name, "Wave")
  eq(has(chatSince(wow, from), "Created 1 macro."), true)
  eq(ui.status:GetText(), "Created 1 macro.")
  ui.create:Click()
  eq(#game.created, 1, "a second press creates nothing new")
  eq(ui.status:GetText(), "Created 0 macros. Already there: Wave.")
  ui.box:SetText("garbage")
  ui.create:Click()
  eq(ui.status:GetText(), "Nothing was imported: Line 1: this line is not part of a macro.")
end)

test("the backup button saves and the status line shows the date", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } } })
  ns.ShowExport()
  local ui = ns.Window()
  ui.backupButton:Click()
  eq(MacroShelfDB.account.macros[1].name, "Pull")
  eq(has(ui.status:GetText(), "Saved 1 account macros."), true)
  eq(has(ns.BackupStatus(), "1 account macros from " .. date("%Y-%m-%d %H:%M", wow.now)), true)
  ui.restoreButton:Click()
  eq(#game.created, 0, "everything is still there")
end)

test("nothing happens before login", function(wow)
  client()
  local ns = wow.load(ADDON_DIR, ADDON_NAME)
  wow.slash("/macroshelf")
  wow.slash("/mshelf restore")
  eq(ns.Window(), nil)
  eq(#game.created, 0)
end)

-- 1.1: German ------------------------------------------------------------------------------------------

-- Every placeholder of a text, in order: "%d", "%s", "%%".
local function placeholders(text)
  local out = {}
  for p in text:gmatch("%%[%d%.]*[%a%%]") do out[#out + 1] = p end
  return table.concat(out, " ")
end

local function count(text, plain)
  local n, at = 0, 1
  while true do
    local i = text:find(plain, at, true)
    if not i then return n end
    n, at = n + 1, i + #plain
  end
end

local GP = "|cffffd100Macro Shelf:|r "

test("German client: the window, its buttons and hints in German", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } } })
  wow.slash("/macroshelf")
  local ui = ns.Window()
  eq(ui.title:GetText(), "Macro Shelf")
  eq(ui.exportButton:GetText(), "Exportieren")
  eq(ui.importButton:GetText(), "Importieren")
  eq(ui.backupButton:GetText(), "Sichern")
  eq(ui.restoreButton:GetText(), "Wiederherstellen")
  eq(ui.create:GetText(), "Makros erstellen")
  eq(ui.hint:GetText(), "Kopiere mit Strg+C (Mac: Cmd+C) und füge es bei einem anderen Charakter unter Importieren ein.")
  eq(ui.status:GetText(), "Sicherung: keine Sicherung der allgemeinen Makros, keine Sicherung der Charaktermakros.")
  wow.slash("/mshelf import")
  eq(ui.hint:GetText(), "Füge hier einen Export ein und klicke auf Makros erstellen. Vorhandene Makros bleiben unverändert.")
  ns = boot(wow)
  ns.ShowExport()
  eq(ns.Window().hint:GetText(), "Du hast noch keine Makros zum Exportieren.")
end)

test("German client: the export keeps its English words and reads back on any client", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow, {
    account = { { "Pull", 135808, "/cast Fireball\n/say Pulling!" } },
    character = { { "Reittier", 134400, "/cast Schneller Greif" } },
  })
  local text = ns.ExportText(ns.CurrentList())
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  eq(lines[1], "# Macro-Shelf-Export, 2 Makros. Füge ihn mit /macroshelf import ein.")
  eq(lines[3], "[macro] account 135808 Pull")
  eq(lines[8], "[macro] character 134400 Reittier")
  eq(lines[10], "[end]")
  local back = ns.Parse(text)
  eq(#back, 2, "a German export reads back")
  eq(back[2].name, "Reittier")
  eq(#ns.Parse(EXAMPLE), 2, "an export from an English client reads too")
  wow.locale = "enUS"
  local en = boot(wow)
  eq(#en.Parse(text), 2, "and a German export on an English client")
end)

test("German client: mistakes in the text, with line numbers, in German", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local _, errors = ns.Parse(table.concat({
    "[macro] konto 1 Name",
    ">/wave",
    "[end]",
    "Hallo",
    "[macro] account 1 Pipe|Name",
    ">/x \\q",
    "/say ohne Zeichen",
    "[end]",
    "[macro] account 1 " .. rep("z", 17),
    ">x",
    "[end]",
    "[macro] account",
    "[macro] account kein-symbol? Name",
  }, "\n"))
  eq(errors[1], "Zeile 1: der Ort muss account oder character sein.")
  eq(errors[2], "Zeile 4: diese Zeile gehört zu keinem Makro.")
  eq(errors[3], "Zeile 5: schreib \\! statt |.")
  eq(errors[4], "Zeile 6: auf ein \\ muss \\ oder ! folgen.")
  eq(errors[5], "Zeile 7: jede Zeile eines Makros beginnt mit >, und [end] schließt das Makro ab.")
  eq(errors[6], "Zeile 9: der Name ist länger als 16 Zeichen.")
  eq(errors[7], "Zeile 12: ein Makro beginnt mit [macro], dem Ort, dem Symbol und dem Namen.")
  eq(errors[8], "Zeile 13: jede Zeile eines Makros beginnt mit >, und [end] schließt das Makro ab.")
  eq(errors[9], "Zeile 12: das Makro wird nicht mit [end] abgeschlossen.", "the open macro of line 12 is never closed")
  local lines = ns.Import("[macro] account 1 A\n>" .. rep("x", 256) .. "\n[end]")
  eq(lines[1], "Nichts wurde importiert:")
  eq(lines[2], "Zeile 1: der Makrotext ist länger als 255 Zeichen.")
  eq(ns.Import("# nur ein Kommentar")[2], "Der Text enthält keine Makros.")
  eq(ns.Import(SECRET)[2], "Es gibt keinen Text zum Lesen.")
end)

test("German client: import, restore and backup report in German", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Frostblitz" } }, maxCharacter = 0 })
  local lines = ns.Import(EXAMPLE)
  eq(lines[1], "0 Makros erstellt.")
  eq(lines[2], "Übersprungen, es gibt schon ein anderes Makro mit diesem Namen (benenne eins um, um beide zu behalten): Pull.")
  eq(lines[3], "Kein freier Makroplatz mehr für: Mount.")
  eq(ns.Restore()[1], "Es gibt noch keine Sicherung. Gib zuerst /macroshelf backup ein.")
  local from = #wow.chat
  wow.slash("/mshelf backup")
  eq(chatSince(wow, from), GP .. "Allgemeine Makros gesichert: 1.\n" .. GP .. "Charaktermakros gesichert: 0.")
  eq(ns.BackupStatus(), "Sicherung: allgemeine Makros (1) vom " .. date("%d.%m.%Y %H:%M", wow.now)
    .. ", Charaktermakros (0) vom " .. date("%d.%m.%Y %H:%M", wow.now) .. ".")
  eq(date("%d.%m.%Y %H:%M", wow.now), "20.11.2026 18:00")
  game.account = {}
  eq(ns.Backup()[1], "Gerade keine allgemeinen Makros gefunden, die ältere Sicherung mit 1 bleibt erhalten.")
  game.account = { { "Pull", 135808, "/cast Frostblitz" } }
  game.character = { { "Heal", 1, "/cast Heilen" } }
  ns.Backup()
  game.character = {}
  eq(ns.Backup()[2], "Gerade keine Charaktermakros gefunden, die ältere Sicherung mit 1 bleibt erhalten.")
  game.maxCharacter = 18
  MAX_CHARACTER_MACROS = 18
  table.remove(game.account, 1)
  lines = ns.Restore()
  eq(lines[1], "2 Makros erstellt.")
  lines = ns.Restore()
  eq(lines[1], "0 Makros erstellt.")
  eq(lines[2], "Schon vorhanden: Pull, Heal.")
  game.combat = true
  eq(ns.Restore()[1], "Im Kampf lassen sich keine Makros erstellen. Versuch es nach dem Kampf noch einmal.")
  game.combat = false
  game.refuse = true
  game.account, game.character = {}, {}
  eq(ns.Restore()[2], "Das Spiel hat abgelehnt: Pull, Heal.")
  CreateMacro = nil
  eq(ns.Restore()[1], "Dieser Spielclient lässt Addons keine Makros erstellen.")
end)

test("German client: long lists, broken backups and the help", function(wow)
  wow.locale = "deDE"
  local list = {}
  for i = 1, 12 do list[i] = { name = "M" .. i, icon = 1, body = "x" } end
  list[13] = { name = rep("z", 20), icon = 1, body = "x" }
  local ns = boot(wow, { maxAccount = 0 }, { chars = {}, account = { at = 1, macros = list } })
  local lines = ns.Restore()
  eq(lines[2], "Kein freier Makroplatz mehr für: M1, M2, M3, M4, M5, M6, M7, M8, M9, M10, und 2 weitere.")
  eq(lines[3], "Ungültig: " .. rep("z", 20) .. " (der Name ist länger als 16 Zeichen).")
  local from = #wow.chat
  wow.slash("/mshelf hilfe")
  eq(chatSince(wow, from), GP .. "/macroshelf öffnet das Fenster, /macroshelf export zeigt deine Makros als Text, /macroshelf import öffnet das Feld zum Einfügen, /macroshelf backup sichert deine Makros, /macroshelf restore erstellt die fehlenden aus der Sicherung. Kurzform: /mshelf.\n"
    .. GP .. "Sets: /macroshelf save <Name> speichert deine Makros als benanntes Set, /macroshelf load <Name> erstellt seine fehlenden Makros, /macroshelf sets listet sie auf, /macroshelf delset <Name> löscht eins. Bis zu 20 Sets.\n"
    .. GP .. "/macroshelf undo nimmt die letzte Änderung von Macro Shelf an deinen Makros, der Sicherung oder den Sets zurück, Schritt für Schritt, bis zu 10 Schritte.\n"
    .. GP .. "Sicherung: allgemeine Makros (13) vom " .. date("%d.%m.%Y %H:%M", 1) .. ", keine Sicherung der Charaktermakros.")
  wow.slash("/mshelf sichern")
  eq(#MacroShelfDB.account.macros, 13, "a German command word does not back up")
  eq(ns.Window(), nil, "nor open the window")
end)

test("German texts keep every placeholder of the English text, in order", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow)
  local n = 0
  for key, text in pairs(ns.L) do
    n = n + 1
    if key == "%Y-%m-%d %H:%M" then
      eq(placeholders(text), "%d %m %Y %H %M", "the German date: day, month, year")
    else
      eq(placeholders(text), placeholders(key), key)
    end
    for _, mark in ipairs({ "<", "[macro]", "[end]", ">", "|", "\\", "/macroshelf", "/mshelf" }) do
      eq(count(text, mark), count(key, mark), "the same " .. mark .. " in: " .. key)
    end
  end
  eq(n, 93, "every text on screen has its German one (51 of 1.1, 19 for the sets of 1.2, 23 for undo in 1.3)")
end)

test("an English client keeps the English texts", function(wow)
  wow.locale = "enUS"
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } } })
  eq(next(ns.L), nil)
  wow.slash("/macroshelf")
  local ui = ns.Window()
  eq(ui.restoreButton:GetText(), "Restore")
  eq(ui.create:GetText(), "Create macros")
  eq(ns.Backup()[1], "Saved 1 account macros.")
  eq(ns.BackupStatus(), "Backup: 1 account macros from 2026-11-20 18:00, 0 character macros from 2026-11-20 18:00.")
end)

-- 1.2: named sets ---------------------------------------------------------------------------------------

-- EditMacro that really changes the stand-in's macro and records the call; DeleteMacro still only counts.
local function editable()
  game.edits = {}
  EditMacro = function(i, name, icon, body)
    if game.refuseEdit then error("refused") end
    local base = MAX_ACCOUNT_MACROS or 120
    local m
    if i <= base then m = game.account[i] else m = game.character[i - base] end
    if not m then error("no macro at " .. tostring(i)) end
    table.insert(game.edits, { index = i, name = name, icon = icon, body = body })
    m[1], m[2], m[3] = name, icon, body
    return i
  end
end

local function setWith(name, macros, at)
  return { name = name, at = at or 1, by = "Yubi-Silvermoon", macros = macros }
end

test("1.2: set commands define no new globals", function(wow, installed, before)
  boot(wow, { account = { { "Pull", 1, "/cast Fireball" } }, character = { { "Mount", 2, "/mount" } } })
  wow.slash("/mshelf save raid")
  wow.slash("/mshelf save raid")
  wow.slash("/mshelf save raid confirm")
  wow.slash("/mshelf sets")
  wow.slash("/mshelf load raid")
  wow.slash("/mshelf load raid confirm")
  wow.slash("/mshelf delset raid")
  wow.slash("/mshelf delset raid confirm")
  local allowed = { MacroShelfDB = true, MacroShelfFrame = true, SLASH_MACROSHELF1 = true, SLASH_MACROSHELF2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("1.2: saved data of 1.0 and 1.1 loads with an empty set list, the backups stay", function(wow)
  local old = { version = 1, account = { at = 5, macros = { { name = "A", icon = 1, body = "x" } } },
    chars = { ["Yubi-Silvermoon"] = { at = 6, macros = { { name = "C", icon = 1, body = "y" } } } } }
  local ns = boot(wow, nil, old)
  eq(type(MacroShelfDB.sets), "table")
  eq(#MacroShelfDB.sets, 0)
  eq(MacroShelfDB.version, 1, "the format only grew a field, a 1.1 client still reads it")
  eq(MacroShelfDB.account.macros[1].name, "A")
  eq(MacroShelfDB.chars["Yubi-Silvermoon"].at, 6)
  eq(ns.SetLines()[1], "You have no sets yet. /macroshelf save <name> saves your macros as one.")
  eq(#ns.Restore(), 1, "the 1.0 backup still restores")
  eq(game.created[1].name, "A")
end)

test("1.2: broken saved sets are repaired, good ones kept as they were", function(wow)
  local good = setWith("Raid", { { scope = "account", name = "Pull", icon = 1, body = "x" }, "junk" }, 9)
  local ns = boot(wow, nil, { chars = {}, sets = {
    good,
    "junk",
    setWith("raid", { { scope = "account", name = "Other", icon = 1, body = "y" } }), -- the same name again
    setWith("two words", { { scope = "account", name = "A", icon = 1, body = "" } }),
    setWith(rep("n", 21), { { scope = "account", name = "A", icon = 1, body = "" } }),
    setWith("confirm", { { scope = "account", name = "A", icon = 1, body = "" } }),
    setWith("Empty", {}),
    { name = "NoMacros" },
    { name = "BadDate", at = "yesterday", by = 7, macros = { { scope = "character", name = "B", icon = 1, body = "" } } },
  } })
  local sets = MacroShelfDB.sets
  eq(#sets, 2)
  eq(sets[1].name, "Raid")
  eq(sets[1].at, 9)
  eq(#sets[1].macros, 1, "a non-table entry inside a set is dropped")
  eq(sets[1].macros[1].name, "Pull")
  eq(sets[2].name, "BadDate")
  eq(sets[2].at, nil)
  eq(sets[2].by, nil)
  eq(ns.SetLines()[3], "BadDate: 1 macros from ?")
  boot(wow, nil, { chars = {}, sets = "nonsense" })
  eq(#MacroShelfDB.sets, 0)
  eq(#ns.CleanSets(nil), 0)
end)

test("1.2: save keeps the account and this character's macros, with place, icon and text", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } }, character = { { "Mount", 134400, "/mount" } } })
  local from = #wow.chat
  wow.slash("/macroshelf save Raid")
  eq(chatSince(wow, from), GP .. "Set Raid saved with 2 macros.")
  local set = MacroShelfDB.sets[1]
  eq(set.name, "Raid")
  eq(set.at, wow.now)
  eq(set.by, "Yubi-Silvermoon")
  eq(set.macros[1].scope, "account"); eq(set.macros[1].name, "Pull"); eq(set.macros[1].icon, 135808); eq(set.macros[1].body, "/cast Fireball")
  eq(set.macros[2].scope, "character"); eq(set.macros[2].name, "Mount")
  eq(set.macros[1].index, nil, "the game's slot number is not saved")
  game.account[1][3] = "/cast Frostbolt"
  eq(set.macros[1].body, "/cast Fireball", "the set is a copy, not a view of the game")
  eq(MacroShelfDB.account, nil, "a set is not the backup")
  from = #wow.chat
  wow.slash("/mshelf sets")
  eq(chatSince(wow, from), GP .. "Your sets (1 of 20):\n" .. GP .. "Raid: 2 macros from 2026-11-20 18:00")
end)

test("1.2: an existing set is only replaced with confirm and keeps its name's capitals", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "/cast Fireball" } } })
  ns.SaveSetNow("Raid")
  game.account = { { "Pull", 1, "/cast Frostbolt" }, { "Taunt", 1, "/cast Taunt" } }
  local lines = ns.SaveSetNow("raid", false)
  eq(lines[1], "Set Raid already holds 1 macros from 2026-11-20 18:00. /macroshelf save Raid confirm replaces them with your macros now.")
  eq(#MacroShelfDB.sets[1].macros, 1)
  eq(MacroShelfDB.sets[1].macros[1].body, "/cast Fireball")
  local from = #wow.chat
  wow.slash("/mshelf SAVE RAID CONFIRM")
  eq(chatSince(wow, from), GP .. "Set Raid replaced, it now holds 2 macros.")
  eq(#MacroShelfDB.sets, 1)
  eq(MacroShelfDB.sets[1].name, "Raid")
  eq(MacroShelfDB.sets[1].macros[1].body, "/cast Frostbolt")
end)

test("1.2: set names and command words are checked", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "x" } } })
  eq(ns.SaveSetNow(nil)[1], "Give the set a name, for example /macroshelf save raid.")
  eq(ns.SaveSetNow(rep("n", 21))[1], "A set name is one word of up to 20 characters.")
  eq(ns.SaveSetNow("confirm")[1], "A set name is one word of up to 20 characters.")
  eq(ns.SaveSetNow("a|b")[1], "A set name is one word of up to 20 characters.")
  eq(ns.SaveSetNow("a\\b")[1], "A set name is one word of up to 20 characters.")
  eq(ns.SaveSetNow(rep("ä", 20))[1], "Set " .. rep("ä", 20) .. " saved with 1 macros.", "20 umlauts fit")
  local from = #wow.chat
  wow.slash("/mshelf save two words here")
  wow.slash("/mshelf save raid please")
  eq(chatSince(wow, from), GP .. "A set name is one word of up to 20 characters.\n" .. GP .. "A set name is one word of up to 20 characters.")
  wow.slash("/mshelf save")
  wow.slash("/mshelf load")
  wow.slash("/mshelf delset")
  local out = chatSince(wow, from)
  eq(has(out, "Give the set a name"), true)
  eq(has(out, "Name the set to load, for example /macroshelf load raid."), true)
  eq(has(out, "Name the set to delete, for example /macroshelf delset raid."), true)
  eq(#MacroShelfDB.sets, 1)
  eq(ns.SplitName("  raid   confirm "), "raid")
  eq(select(2, ns.SplitName("raid Confirm")), true)
  eq(select(3, ns.SplitName("raid x")), "extra")
end)

test("1.2: no macros right now saves no set", function(wow)
  local ns = boot(wow)
  eq(ns.SaveSetNow("raid")[1], "No macros found right now, so no set was saved.")
  eq(#MacroShelfDB.sets, 0)
  ns.db.sets[1] = setWith("raid", { { scope = "account", name = "A", icon = 1, body = "x" } })
  eq(ns.SaveSetNow("raid", true)[1], "No macros found right now, so no set was saved.")
  eq(ns.db.sets[1].macros[1].name, "A", "an empty read never wipes a set, not even with confirm")
end)

test("1.2: at most 20 sets; a full list can still replace one", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "x" } } })
  for i = 1, 20 do eq(ns.SaveSetNow("s" .. i)[1], "Set s" .. i .. " saved with 1 macros.") end
  eq(ns.SaveSetNow("one-more")[1], "You already have 20 sets. Delete one with /macroshelf delset <name> first.")
  eq(#MacroShelfDB.sets, 20)
  eq(ns.SaveSetNow("S7", true)[1], "Set s7 replaced, it now holds 1 macros.")
  ns.DeleteSetNow("s1", true)
  eq(ns.SaveSetNow("one-more")[1], "Set one-more saved with 1 macros.")
  eq(MacroShelfDB.sets[20].name, "one-more")
  eq(#ns.SetLines(), 21)
end)

test("1.2: load creates the missing macros and never changes an existing one without confirm", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" }, { "Taunt", 1, "/cast Taunt" } }, character = { { "Mount", 134400, "/mount" } } })
  editable()
  ns.SaveSetNow("raid")
  game.account = { { "Pull", 135808, "/cast Fireball" } }
  game.character = { { "Mount", 134400, "/mount changed" } }
  local from = #wow.chat
  wow.slash("/mshelf load RAID")
  local out = chatSince(wow, from)
  eq(out, GP .. "Set raid:\n" .. GP .. "Created 1 macro.\n" .. GP .. "Already there: Pull.\n"
    .. GP .. "Skipped, a different macro with this name exists (rename one to keep both): Mount.\n"
    .. GP .. "/macroshelf load raid confirm gives these macros the set's text and icon instead. Nothing is deleted.")
  eq(#game.created, 1)
  eq(game.created[1].name, "Taunt")
  eq(#game.edits, 0, "EditMacro is not called")
  eq(game.edited, 0, "DeleteMacro is not called")
  eq(game.character[1][3], "/mount changed")
  local lines = ns.LoadSet("raid")
  eq(lines[2], "Created 0 macros.")
  eq(lines[3], "Already there: Pull, Taunt.")
end)

test("1.2: load with confirm gives clashing macros the set's text and icon, keeps name and place, deletes nothing", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" }, { "Keep", 1, "/wave" } }, character = { { "Mount", 134400, "/mount" } } })
  editable()
  ns.db.sets[1] = setWith("pvp", {
    { scope = "account", name = "Pull", icon = 135808, body = "/cast Fireball" },
    { scope = "account", name = "Burst", icon = 7, body = "/cast Combustion" },
    { scope = "character", name = "Mount", icon = "INV_Misc_QuestionMark", body = "/cast Swift Gryphon" },
  })
  local from = #wow.chat
  wow.slash("/mshelf load pvp confirm")
  eq(chatSince(wow, from), GP .. "Set pvp:\n" .. GP .. "Created 1 macro.\n"
    .. GP .. "Changed to the set's text and icon: Mount.\n" .. GP .. "Already there: Pull.")
  eq(#game.edits, 1)
  eq(game.edits[1].index, 121, "the character macro sits behind the account slots")
  eq(game.edits[1].name, "Mount")
  eq(game.character[1][1], "Mount")
  eq(game.character[1][2], "INV_Misc_QuestionMark")
  eq(game.character[1][3], "/cast Swift Gryphon")
  eq(game.created[1].name, "Burst")
  eq(game.account[2][1], "Keep", "a macro that is not in the set stays")
  eq(game.account[2][3], "/wave")
  eq(game.edited, 0, "DeleteMacro is never called")
  eq(#game.account, 3); eq(#game.character, 1)
  local lines = ns.LoadSet("pvp", true)
  eq(#game.edits, 1, "a second load changes nothing more")
  eq(lines[3], "Already there: Pull, Burst, Mount.")
end)

test("1.2: load with confirm leaves a name that exists twice alone, and a name given twice in the set", function(wow)
  local ns = boot(wow, { account = { { "Dup", 1, "/one" }, { "Dup", 1, "/two" }, { "Solo", 1, "/old" } } })
  editable()
  ns.db.sets[1] = setWith("x", {
    { scope = "account", name = "Dup", icon = 1, body = "/three" },
    { scope = "account", name = "Solo", icon = 1, body = "/new" },
    { scope = "account", name = "Solo", icon = 1, body = "/newer" },
    { scope = "account", name = "Fresh", icon = 1, body = "/a" },
    { scope = "account", name = "Fresh", icon = 1, body = "/b" },
  })
  local lines = ns.LoadSet("x", true)
  eq(#game.edits, 1)
  eq(game.account[3][3], "/new", "the first Solo of the set wins")
  eq(game.account[1][3], "/one"); eq(game.account[2][3], "/two")
  eq(#game.created, 1)
  eq(game.created[1].body, "/a")
  eq(lines[3], "Changed to the set's text and icon: Solo.")
  eq(lines[4], "Skipped, a different macro with this name exists (rename one to keep both): Dup, Solo, Fresh.")
  eq(#lines, 4, "no confirm hint after a confirm")
end)

test("1.2: load is refused in combat, with or without confirm", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "/old" } } })
  editable()
  ns.db.sets[1] = setWith("raid", { { scope = "account", name = "Pull", icon = 1, body = "/new" }, { scope = "account", name = "New", icon = 1, body = "x" } })
  game.combat = true
  local from = #wow.chat
  wow.slash("/mshelf load raid")
  wow.slash("/mshelf load raid confirm")
  eq(chatSince(wow, from), GP .. "Macros cannot be created in combat. Try again after the fight.\n"
    .. GP .. "Macros cannot be created in combat. Try again after the fight.")
  eq(#game.created, 0); eq(#game.edits, 0)
  eq(game.account[1][3], "/old")
  game.combat = false
  ns.LoadSet("raid", true)
  eq(game.account[1][3], "/new")
  eq(#game.created, 1)
end)

test("1.2: when the game refuses an edit or has no EditMacro, nothing is lost", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "/old" } } })
  editable()
  ns.db.sets[1] = setWith("raid", { { scope = "account", name = "Pull", icon = 1, body = "/new" } })
  game.refuseEdit = true
  local lines = ns.LoadSet("raid", true)
  eq(lines[3], "The game refused: Pull.")
  eq(game.account[1][3], "/old")
  EditMacro = nil
  lines = ns.LoadSet("raid", true)
  eq(lines[3], "Skipped, a different macro with this name exists (rename one to keep both): Pull.")
  eq(game.account[1][3], "/old")
  CreateMacro = nil
  eq(ns.LoadSet("raid", true)[1], "This game client does not let addons create macros.")
end)

test("1.2: a set saved on one character loads its character macros on another one, within free slots", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "x" } }, character = { { "Heal", 1, "/cast Heal" }, { "Bubble", 1, "/cast Shield" } } })
  ns.SaveSetNow("healer")
  local saved = MacroShelfDB
  wow.player = "Ohm"
  ns = boot(wow, { account = { { "Pull", 1, "x" } }, maxCharacter = 1 }, saved)
  local lines = ns.LoadSet("Healer")
  eq(lines[1], "Set healer:")
  eq(game.created[1].name, "Heal")
  eq(game.created[1].perCharacter, true)
  eq(lines[4], "No free macro slot left for: Bubble.")
  eq(MacroShelfDB.sets[1].by, "Yubi-Silvermoon")
  wow.player = nil
end)

test("1.2: unknown sets are named, a | in a typed name is shown as text", function(wow)
  local ns = boot(wow)
  eq(ns.LoadSet("nope")[1], "There is no set called nope. /macroshelf sets shows yours.")
  eq(ns.DeleteSetNow("nope")[1], "There is no set called nope. /macroshelf sets shows yours.")
  eq(ns.LoadSet("a|cffff0000b")[1], "There is no set called a||cffff0000b. /macroshelf sets shows yours.")
  eq(#game.created, 0)
end)

test("1.2: delset needs confirm and never touches a macro", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "x" } } })
  ns.SaveSetNow("raid")
  ns.SaveSetNow("pvp")
  local from = #wow.chat
  wow.slash("/mshelf delset Raid")
  eq(chatSince(wow, from), GP .. "Set raid holds 1 macros. /macroshelf delset raid confirm deletes the set, your macros stay.")
  eq(#MacroShelfDB.sets, 2)
  from = #wow.chat
  wow.slash("/mshelf delset raid confirm")
  eq(chatSince(wow, from), GP .. "Set raid deleted. Your macros are unchanged.")
  eq(#MacroShelfDB.sets, 1)
  eq(MacroShelfDB.sets[1].name, "pvp")
  eq(#game.account, 1)
  eq(game.edited, 0)
end)

test("1.2: set reports show in the open window too", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "x" } } })
  wow.slash("/macroshelf")
  wow.slash("/mshelf save raid")
  eq(ns.Window().status:GetText(), "Set raid saved with 1 macros.")
  wow.slash("/mshelf sets")
  eq(ns.Window().status:GetText(), "Your sets (1 of 20): raid: 1 macros from 2026-11-20 18:00")
  eq(ns.Window().mode, "export", "set commands do not switch the window")
end)

test("1.2 German client: set answers in German, commands stay English", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow, { account = { { "Pull", 1, "/old" } } })
  editable()
  eq(ns.SetLines()[1], "Du hast noch keine Sets. /macroshelf save <Name> speichert deine Makros als eins.")
  eq(ns.SaveSetNow("raid")[1], "Set raid mit 1 Makros gespeichert.")
  eq(ns.SaveSetNow("Raid")[1], "Das Set raid enthält schon 1 Makros vom 20.11.2026 18:00. /macroshelf save raid confirm ersetzt sie durch deine jetzigen Makros.")
  eq(ns.SaveSetNow("raid", true)[1], "Set raid ersetzt, es enthält jetzt 1 Makros.")
  eq(ns.SetLines()[1], "Deine Sets (1 von 20):")
  eq(ns.SetLines()[2], "raid: 1 Makros vom 20.11.2026 18:00")
  game.account[1][3] = "/changed"
  local lines = ns.LoadSet("raid")
  eq(lines[1], "Set raid:")
  eq(lines[4], "/macroshelf load raid confirm gibt diesen Makros stattdessen Text und Symbol aus dem Set. Gelöscht wird nichts.")
  lines = ns.LoadSet("raid", true)
  eq(lines[3], "Text und Symbol aus dem Set übernommen: Pull.")
  eq(ns.LoadSet("x")[1], "Es gibt kein Set namens x. /macroshelf sets zeigt deine.")
  eq(ns.SaveSetNow(nil)[1], "Gib dem Set einen Namen, zum Beispiel /macroshelf save raid.")
  eq(ns.SaveSetNow("zwei|x")[1], "Ein Set-Name ist ein Wort mit bis zu 20 Zeichen.")
  eq(ns.LoadSet(nil)[1], "Nenne das Set, das geladen werden soll, zum Beispiel /macroshelf load raid.")
  eq(ns.DeleteSetNow(nil)[1], "Nenne das Set, das gelöscht werden soll, zum Beispiel /macroshelf delset raid.")
  eq(ns.DeleteSetNow("raid")[1], "Das Set raid enthält 1 Makros. /macroshelf delset raid confirm löscht das Set, deine Makros bleiben.")
  eq(ns.DeleteSetNow("raid", true)[1], "Set raid gelöscht. Deine Makros bleiben unverändert.")
  game.account = {}
  eq(ns.SaveSetNow("leer")[1], "Gerade keine Makros gefunden, deshalb wurde kein Set gespeichert.")
  game.account = { { "Pull", 1, "x" } }
  for i = 1, 20 do ns.SaveSetNow("s" .. i) end
  eq(ns.SaveSetNow("mehr")[1], "Du hast schon 20 Sets. Lösch zuerst eins mit /macroshelf delset <Name>.")
  local from = #wow.chat
  wow.slash("/mshelf speichern raid")
  eq(has(chatSince(wow, from), "/macroshelf öffnet das Fenster"), true, "a German command word only shows the help")
  eq(#MacroShelfDB.sets, 20)
end)

-- 1.3: undo ---------------------------------------------------------------------------------------------

-- EditMacro as in the 1.2 tests, and a DeleteMacro that really removes the stand-in's macro.
local function undoable()
  editable()
  game.deletes = {}
  DeleteMacro = function(i)
    if game.refuseDelete then error("refused") end
    local base = MAX_ACCOUNT_MACROS or 120
    local list, at = game.account, i
    if i > base then list, at = game.character, i - base end
    if not list[at] then error("no macro at " .. tostring(i)) end
    table.insert(game.deletes, list[at][1])
    table.remove(list, at)
  end
end

local function names(list)
  local out = {}
  for _, m in ipairs(list) do out[#out + 1] = m[1] end
  return table.concat(out, ",")
end

test("1.3: undo defines no new globals", function(wow, installed, before)
  local ns = boot(wow, { account = { { "Pull", 1, "/cast Fireball" } } })
  undoable()
  wow.slash("/mshelf backup")
  wow.slash("/mshelf undo")
  wow.slash("/mshelf undo")
  wow.slash("/macroshelf")
  ns.Window().undoButton:Click()
  local allowed = { MacroShelfDB = true, MacroShelfFrame = true, SLASH_MACROSHELF1 = true, SLASH_MACROSHELF2 = true }
  for _, name in ipairs(STAND_IN) do installed[name] = true end
  for k in pairs(_G) do
    if not before[k] and not installed[k] and not allowed[k] then error("unexpected global " .. tostring(k)) end
  end
end)

test("1.3: saved data of 1.2 loads with an empty undo list, broken undo lists are repaired", function(wow)
  local old = { version = 1, account = { at = 5, macros = { { name = "A", icon = 1, body = "x" } } }, chars = {},
    sets = { setWith("raid", { { scope = "account", name = "A", icon = 1, body = "x" } }) } }
  local ns = boot(wow, nil, old)
  eq(type(MacroShelfDB.undo), "table")
  eq(next(MacroShelfDB.undo), nil)
  eq(MacroShelfDB.version, 1, "the format only grew a field, a 1.2 client still reads it")
  eq(MacroShelfDB.account.macros[1].name, "A")
  eq(MacroShelfDB.sets[1].name, "raid")
  eq(ns.Undo()[1], "There is nothing to undo.")
  local good = { action = "import", at = 3, items = { { what = "macro", scope = "account", name = "A", after = { body = "x" } } } }
  local many = {}
  for i = 1, 14 do many[i] = { action = "backup", at = i, items = { { what = "backup", place = "account" } } } end
  boot(wow, nil, { chars = {}, undo = {
    ["Yubi-Silvermoon"] = { good, "junk", { action = "nonsense", items = good.items }, { action = "import", items = {} },
      { action = "save", items = { { what = "set" }, { what = "macro", scope = "guild", name = "A", after = { body = "" } },
        { what = "macro", scope = "account", name = "B", after = {} }, { what = "set", name = "raid", before = 7 } } } },
    ["Ohm-Silvermoon"] = many,
    ["Broken-Realm"] = "junk",
  } })
  local undo = MacroShelfDB.undo
  eq(#undo["Yubi-Silvermoon"], 1, "only the good entry stays")
  eq(undo["Yubi-Silvermoon"][1].items[1].name, "A")
  eq(#undo["Ohm-Silvermoon"], 10, "at most 10 steps")
  eq(undo["Ohm-Silvermoon"][1].at, 5, "the oldest fall off")
  eq(undo["Broken-Realm"], nil)
  boot(wow, nil, { chars = {}, undo = "nonsense" })
  eq(next(MacroShelfDB.undo), nil)
end)

test("1.3: undo of an import deletes the macros it created, in both places, and only those", function(wow)
  local ns = boot(wow, { account = { { "Keep", 1, "/wave" } } })
  undoable()
  ns.Import(EXAMPLE)
  eq(names(game.account), "Keep,Pull"); eq(names(game.character), "Mount")
  local from = #wow.chat
  wow.slash("/mshelf undo")
  eq(chatSince(wow, from), GP .. "Undo: import.\n" .. GP .. "Deleted again: Mount, Pull.\n" .. GP .. "Nothing more to undo.")
  eq(names(game.account), "Keep")
  eq(#game.character, 0)
  eq(#game.edits, 0)
  eq(MacroShelfDB.undo["Yubi-Silvermoon"], nil, "the list is empty")
  eq(ns.Undo()[1], "There is nothing to undo.")
  eq(names(game.account), "Keep")
end)

test("1.3: an action that changes nothing is not noted", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball\n/say Pulling!" } }, character = { { "Mount", 1, "/mount" } } })
  undoable()
  ns.Import(EXAMPLE) -- Pull is already there, Mount clashes
  ns.Import("garbage")
  ns.SaveSetNow("raid")
  ns.SaveSetNow("raid") -- exists, no confirm
  ns.DeleteSetNow("raid") -- no confirm
  ns.LoadSet("raid") -- everything already there
  game.combat = true
  ns.Restore()
  game.combat = false
  local stack = ns.UndoStack()
  eq(#stack, 1, "only the saved set")
  eq(stack[1].action, "save")
end)

test("1.3: undo of a restore deletes the macros it created again", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "/cast Fireball" }, { "Taunt", 1, "/cast Taunt" } } })
  undoable()
  ns.Backup()
  table.remove(game.account, 2)
  ns.Restore()
  eq(names(game.account), "Pull,Taunt")
  local lines = ns.Undo()
  eq(lines[1], "Undo: restore.")
  eq(lines[2], "Deleted again: Taunt.")
  eq(lines[3], "Next undo: backup from 2026-11-20 18:00.")
  eq(names(game.account), "Pull")
end)

test("1.3: undo of a set loaded with confirm puts back text and icon and deletes the created macros", function(wow)
  local ns = boot(wow, { account = { { "Pull", 135808, "/cast Fireball" } }, character = { { "Mount", 134400, "/mount" } } })
  undoable()
  ns.db.sets[1] = setWith("pvp", {
    { scope = "account", name = "Burst", icon = 7, body = "/cast Combustion" },
    { scope = "character", name = "Mount", icon = "INV_Misc_QuestionMark", body = "/cast Swift Gryphon" },
  })
  ns.LoadSet("pvp", true)
  eq(game.character[1][3], "/cast Swift Gryphon")
  local lines = ns.Undo()
  eq(lines[1], "Undo: load set pvp.")
  eq(lines[2], "Deleted again: Burst.")
  eq(lines[3], "Text and icon put back: Mount.")
  eq(game.character[1][1], "Mount")
  eq(game.character[1][2], 134400)
  eq(game.character[1][3], "/mount")
  eq(game.edits[2].index, 121)
  eq(names(game.account), "Pull")
end)

test("1.3: undo of a backup puts the older backup back, or none", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "/one" } } })
  ns.Backup()
  local first = ns.Copy(MacroShelfDB.account)
  game.account = { { "Pull", 1, "/two" } }
  game.character = { { "Mount", 1, "/mount" } }
  wow.now = wow.now + 60
  ns.Backup()
  eq(MacroShelfDB.account.macros[1].body, "/two")
  local lines = ns.Undo()
  eq(lines[1], "Undo: backup.")
  eq(lines[2], "Character backup put back as it was.")
  eq(lines[3], "Account backup put back as it was.")
  eq(ns.Same(MacroShelfDB.account, first), true)
  eq(#MacroShelfDB.chars["Yubi-Silvermoon"].macros, 0, "the first backup held no character macros")
  ns.Undo()
  eq(MacroShelfDB.account, nil, "before the first backup there was none")
  eq(MacroShelfDB.chars["Yubi-Silvermoon"], nil)
  eq(#game.account, 1, "undoing a backup never touches a macro")
  wow.now = wow.now - 60
end)

test("1.3: undo of saving, replacing and deleting a set", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "/one" } } })
  ns.SaveSetNow("first")
  ns.SaveSetNow("raid")
  ns.SaveSetNow("last")
  game.account = { { "Pull", 1, "/two" } }
  ns.SaveSetNow("raid", true)
  ns.DeleteSetNow("RAID", true)
  eq(#MacroShelfDB.sets, 2)
  local lines = ns.Undo()
  eq(lines[1], "Undo: delete set raid.")
  eq(lines[2], "Set raid is as it was before.")
  eq(lines[3], "Next undo: save set raid from 2026-11-20 18:00.")
  eq(MacroShelfDB.sets[2].name, "raid", "the set is back at its place")
  eq(MacroShelfDB.sets[2].macros[1].body, "/two")
  ns.Undo()
  eq(MacroShelfDB.sets[2].macros[1].body, "/one", "the replaced macros are back")
  eq(#MacroShelfDB.sets, 3)
  eq(ns.Undo()[1], "Undo: save set last.")
  eq(ns.Undo()[2], "Set raid is as it was before.")
  eq(#MacroShelfDB.sets, 1)
  eq(MacroShelfDB.sets[1].name, "first")
  eq(#game.account, 1, "undoing a set never touches a macro")
end)

test("1.3: the undo list holds the last 10 steps, the oldest fall off", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "x" } } })
  for i = 1, 12 do ns.SaveSetNow("s" .. i) end
  eq(#ns.UndoStack(), 10)
  for i = 1, 10 do eq(ns.Undo()[1], "Undo: save set s" .. (13 - i) .. ".") end
  eq(#MacroShelfDB.sets, 2, "s1 and s2 are no longer on the list")
  eq(ns.Undo()[1], "There is nothing to undo.")
end)

test("1.3: undo of macros is refused in combat and kept for later, undo of saved data works", function(wow)
  local ns = boot(wow, { account = { { "Keep", 1, "/wave" } } })
  undoable()
  ns.Import(EXAMPLE)
  ns.Backup()
  game.combat = true
  eq(ns.Undo()[1], "Undo: backup.", "a backup is the addon's own data")
  local from = #wow.chat
  wow.slash("/mshelf undo")
  eq(chatSince(wow, from), GP .. "Undo is refused in combat, macros cannot be changed there. Try again after the fight.")
  eq(#game.deletes, 0)
  eq(#ns.UndoStack(), 1)
  game.combat = false
  eq(ns.Undo()[2], "Deleted again: Mount, Pull.")
  eq(names(game.account), "Keep")
end)

test("1.3: a macro changed, removed or doubled since is left alone", function(wow)
  local ns = boot(wow)
  undoable()
  ns.Import("[macro] account 1 A\n>a\n[end]\n[macro] account 1 B\n>b\n[end]\n[macro] account 1 C\n>c\n[end]\n[macro] account 1 D\n>d\n[end]")
  game.account[1][3] = "/changed" -- A
  table.remove(game.account, 2) -- B
  table.insert(game.account, { "C", 1, "c" }) -- C twice
  local lines = ns.Undo()
  eq(lines[2], "Deleted again: D.")
  eq(lines[3], "Left as it is, changed or removed since: C, B, A.")
  eq(lines[4], "Nothing more to undo.")
  eq(names(game.account), "A,C,C")
  eq(game.account[1][3], "/changed")
end)

test("1.3: an edited macro changed again since keeps its new text", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "/old" } } })
  undoable()
  ns.db.sets[1] = setWith("raid", { { scope = "account", name = "Pull", icon = 2, body = "/new" } })
  ns.LoadSet("raid", true)
  game.account[1][3] = "/mine"
  eq(ns.Undo()[2], "Left as it is, changed or removed since: Pull.")
  eq(game.account[1][3], "/mine")
  eq(#game.edits, 1)
end)

test("1.3: a backup or set changed since is left alone", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "x" } } })
  ns.Backup()
  MacroShelfDB.account.macros[1].body = "edited elsewhere"
  local lines = ns.Undo()
  eq(lines[2], "Character backup put back as it was.")
  eq(lines[3], "The account backup was changed since, so it was left as it is.")
  eq(MacroShelfDB.account.macros[1].body, "edited elsewhere")
  ns.SaveSetNow("raid")
  MacroShelfDB.sets[1].macros[1].body = "y"
  eq(ns.Undo()[2], "Set raid was changed since, so it was left as it is.")
  eq(#MacroShelfDB.sets, 1)
  ns.DeleteSetNow("raid", true)
  ns.db.sets[1] = setWith("Raid", { { scope = "account", name = "New", icon = 1, body = "" } })
  eq(ns.Undo()[2], "Set raid was changed since, so it was left as it is.", "a new set of the name is not overwritten")
  eq(MacroShelfDB.sets[1].macros[1].name, "New")
  eq(#ns.UndoStack(), 0, "a stale step is taken off the list")
end)

test("1.3: a step the game refuses stays on the list for the next try", function(wow)
  local ns = boot(wow)
  undoable()
  ns.Import(EXAMPLE)
  game.refuseDelete = true
  local lines = ns.Undo()
  eq(lines[2], "The game refused: Mount, Pull.")
  eq(lines[3], "Next undo: import from 2026-11-20 18:00.")
  eq(#game.account, 1)
  game.refuseDelete = false
  eq(ns.Undo()[2], "Deleted again: Mount, Pull.")
  eq(#game.account, 0)
  ns.Import(EXAMPLE)
  GetNumMacros = nil
  eq(ns.Undo()[1], "This game client does not let addons change macros.")
  eq(#ns.UndoStack(), 1)
end)

test("1.3: the undo list survives a reload and belongs to one character", function(wow)
  local ns = boot(wow, { account = { { "Keep", 1, "/wave" } } })
  ns.Import(EXAMPLE)
  local saved = MacroShelfDB
  local macros = { account = game.account, character = game.character }
  ns = boot(wow, macros, saved)
  undoable()
  wow.player = "Ohm"
  eq(ns.Undo()[1], "There is nothing to undo.", "another character has its own list")
  wow.player = nil
  eq(ns.Undo()[2], "Deleted again: Mount, Pull.")
  eq(names(game.account), "Keep")
end)

test("1.3: the window's Undo button", function(wow)
  local ns = boot(wow, { account = { { "Pull", 1, "x" } } })
  wow.slash("/macroshelf")
  local ui = ns.Window()
  eq(ui.undoButton:GetText(), "Undo")
  eq(ui.undoButton:IsEnabled(), false, "nothing to undo yet")
  ui.backupButton:Click()
  eq(ui.undoButton:IsEnabled(), true)
  ui.undoButton:Click()
  eq(ui.status:GetText(), "Undo: backup. Character backup put back as it was. Account backup put back as it was. Nothing more to undo.")
  eq(MacroShelfDB.account, nil)
  eq(ui.undoButton:IsEnabled(), false)
  local from = #wow.chat
  wow.slash("/mshelf help")
  eq(has(chatSince(wow, from), GP .. "/macroshelf undo takes back the last change Macro Shelf made to your macros, backup or sets, one step at a time, up to 10 steps."), true)
end)

test("1.3 German client: undo answers in German", function(wow)
  wow.locale = "deDE"
  local ns = boot(wow, { account = { { "Pull", 1, "/old" } } })
  undoable()
  wow.slash("/macroshelf")
  eq(ns.Window().undoButton:GetText(), "Rückgängig")
  eq(ns.Undo()[1], "Es gibt nichts rückgängig zu machen.")
  ns.SaveSetNow("raid")
  ns.db.sets[2] = setWith("pvp", { { scope = "account", name = "Pull", icon = 1, body = "/new" }, { scope = "account", name = "Neu", icon = 1, body = "x" } })
  ns.LoadSet("pvp", true)
  game.combat = true
  eq(ns.Undo()[1], "Im Kampf lässt sich das nicht rückgängig machen, Makros können dort nicht geändert werden. Versuch es nach dem Kampf noch einmal.")
  game.combat = false
  local lines = ns.Undo()
  eq(lines[1], "Rückgängig: Laden von Set pvp.")
  eq(lines[2], "Wieder gelöscht: Neu.")
  eq(lines[3], "Text und Symbol zurückgesetzt: Pull.")
  eq(lines[4], "Als Nächstes rückgängig: Speichern von Set raid vom 20.11.2026 18:00.")
  eq(ns.Undo()[2], "Set raid ist wieder wie vorher.")
  ns.Backup()
  MacroShelfDB.account.at = 1
  lines = ns.Undo()
  eq(lines[1], "Rückgängig: Sicherung.")
  eq(lines[2], "Die Sicherung der Charaktermakros ist wieder wie vorher.")
  eq(lines[3], "Die Sicherung der allgemeinen Makros wurde inzwischen geändert und bleibt deshalb, wie sie ist.")
  eq(lines[4], "Mehr gibt es nicht rückgängig zu machen.")
  ns.Import("[macro] account 1 X\n>x\n[end]")
  game.account[2][3] = "y"
  eq(ns.Undo()[2], "Unverändert gelassen, inzwischen geändert oder entfernt: X.")
  ns.SaveSetNow("raid")
  ns.DeleteSetNow("raid", true)
  ns.db.sets[1] = setWith("raid", {})
  eq(ns.Undo()[2], "Set raid wurde inzwischen geändert und bleibt deshalb, wie es ist.")
  ns.Backup()
  MacroShelfDB.chars["Yubi-Silvermoon"].at = 1
  eq(ns.Undo()[2], "Die Sicherung der Charaktermakros wurde inzwischen geändert und bleibt deshalb, wie sie ist.")
  ns.Import("[macro] account 1 Z\n>x\n[end]")
  ns.Import("[macro] account 1 Q\n>x\n[end]")
  game.refuseDelete = true
  eq(ns.Undo()[2], "Das Spiel hat abgelehnt: Q.")
  game.refuseDelete = false
  GetNumMacros = nil
  eq(ns.Undo()[1], "Dieser Spielclient lässt Addons keine Makros ändern.")
  eq(ns.ActionLabel({ action = "restore" }), "Wiederherstellung")
  eq(ns.ActionLabel({ action = "import" }), "Import")
  eq(ns.ActionLabel({ action = "delset", set = "x" }), "Löschen von Set x")
end)
