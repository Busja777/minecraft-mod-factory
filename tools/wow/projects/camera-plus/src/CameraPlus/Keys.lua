local _, ns = ...
local L = ns.L

-- Names for the key bindings of Bindings.xml (Options > Keybindings > AddOns > Camera Plus).
-- The game shows BINDING_HEADER_<header> above the group and BINDING_NAME_<name> for each binding.
-- Every binding only calls the matching slash command, so a key does exactly what the command does:
-- nothing before the login, and in combat the camera distance waits for the end of the fight.

BINDING_HEADER_CAMERAPLUS = L["Camera Plus"]
BINDING_NAME_CAMERAPLUS_TOGGLE = L["Maximum camera distance on or off"]
for slot = 1, #ns.VIEWS do
  _G["BINDING_NAME_CAMERAPLUS_LOAD" .. slot] = string.format(L["Load camera position %d"], slot)
  _G["BINDING_NAME_CAMERAPLUS_SAVE" .. slot] = string.format(L["Save camera position %d"], slot)
end
