local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Functions for changing and savely restoring CVars (mostly after login/logout/reload UI)
---------------------------------------------------------------------------------------------------

-- Lua APIs
local tostring, tonumber, string_format = tostring, tonumber, string.format

-- WoW APIs
local SetCVar, GetCVar, GetCVarDefault, GetCVarBool = C_CVar.SetCVar, C_CVar.GetCVar, C_CVar.GetCVarDefault, C_CVar.GetCVarBool

-- ThreatPlates APIs
local L = Addon.L

local _G =_G
-- Global vars/functions that we don't upvalue since they might get hooked, or upgraded
-- List them here for Mikk's FindGlobals script
-- GLOBALS: SetCVar

Addon.CVars = {}

local CVars = Addon.CVars

local COMBAT_PROTECTED = {
  -- Miscellaneous
  uiScale = true,
  -- Nameplate CVars
  nameplateMaxAlpha = true,
  nameplateMaxDistance = true,
  nameplateMinAlpha = true,
  nameplateMotionSpeed = true,
  nameplateOccludedAlphaMult = true,
  nameplateOverlapH = true,
  nameplateOverlapV = true,
  nameplateSize = true,
  nameplateSelectedAlpha = true,
  nameplateNotSelectedAlpha = true,
  nameplateTargetBehindMaxDistance = true,
  -- Since Patch 12.1.5 (Retail) and on WoW Forever; setting them in combat is blocked (verified in-game)
  nameplateTopInset = true,
  nameplateBottomInset = true,
  -- Nameplate Visibility CVars
  nameplateShowAll = true,
  nameplateShowEnemies = true,
  nameplateShowEnemyGuardians = true,
  nameplateShowEnemyMinions = true,
  nameplateShowEnemyMinus = true,
  nameplateShowEnemyPets = true,
  nameplateShowEnemyTotems = true,
  nameplateShowFriendlyPlayers = true,
  nameplateShowFriendlyNpcs = true,
  nameplateShowFriendlyPlayerGuardians = true,
  nameplateShowFriendlyPlayerMinions = true,
  nameplateShowFriendlyPlayerPets = true,
  nameplateShowFriendlyPlayerTotems = true,
  nameplateShowOnlyNameForFriendlyPlayerUnits = true,
  -- Soft Target CVars
  SoftTargetForce = true,
  SoftTargetEnemy = true,
  SoftTargetNameplateEnemy = true,
  SoftTargetIconEnemy = true,
  SoftTargetNameplateFriend = true,
  SoftTargetIconFriend = true,
  SoftTargetInteract = true,
  SoftTargetNameplateInteract = true,
  SoftTargetIconInteract = true,
  SoftTargetIconGameObject = true,
  SoftTargetLowPriorityIcons = true,
  -- Name CVars
  UnitNameFriendlyPlayerName = true,
  UnitNameFriendlyPetName = true,
  UnitNameFriendlyGuardianName = true,
  UnitNameFriendlyTotemName = true,
  UnitNameFriendlyMinionName = true,
}

---------------------------------------------------------------------------------------------------
-- Initialize CVars for Threat Plates
---------------------------------------------------------------------------------------------------

-- Set these CVars after login/reloading the UI
function CVars:Initialize(cvar, value)
  -- Sync internal settings with Blizzard CVars
  -- SetCVar("ShowClassColorInNameplate", 1)

  --  local db = Addon.db.profile.threat
  --  -- Required for threat/aggro detection
  --  if db.ON and (GetCVar("threatWarning") ~= 3) then
  --    SetCVar("threatWarning", 3)
  --  elseif not db.ON and (GetCVar("threatWarning") ~= 0) then
  --    SetCVar("threatWarning", 0)
  --  end
end

---------------------------------------------------------------------------------------------------
-- 
---------------------------------------------------------------------------------------------------

-- Blizzard's NamePlateDriverMixin recomputes and re-applies the native plate size via
-- C_NamePlate.SetNamePlateSize whenever any of these CVars change (see UpdateNamePlateOptions /
-- UpdateNamePlateSize in Blizzard_NamePlates.lua). TP's own hit-test region (ApplyPlateHitTest,
-- Nameplate.lua) is independent of that native size, but its HitTestFrame is still anchored to
-- plate, which Blizzard's resize can reposition/resize - so already-active plates can be
-- left with a stale clickable area until TidyPlates re-asserts it (see SetCVarHook below).
local RESYNC_NATIVE_SIZE_CVARS = {
  nameplateSize = true,
  nameplateStyle = true,
  nameplateShowClassColor = true,
  nameplateShowFriendlyClassColor = true,
  nameplateDebuffPadding = true,
  nameplateAuraScale = true,
}

local MONITORED_CVARS = {
  nameplateSize = true,
  nameplateStyle = true,
  nameplateShowClassColor = true,
  nameplateShowFriendlyClassColor = true,
  nameplateDebuffPadding = true,
  nameplateAuraScale = true,
  nameplateMinScale = true,
  nameplateMaxScale = true,
  nameplateLargerScale = true,
  nameplateSelectedScale = true,
  nameplateMinAlpha = true,
  nameplateMaxAlpha = true,
  nameplateOccludedAlphaMult = true,
  nameplateSelectedAlpha = true,
}

-- Settings derived from CVars that are cached (e.g., read in UpdateSettings) must be read again whenever one of these
-- CVars changes, but also once WoW has loaded the saved CVar values: after a client start, CVars still have their
-- default values at ADDON_LOADED (verified in-game), when Threat Plates reads its settings for the first time. The
-- saved values are only available with VARIABLES_LOADED. Otherwise, the cached settings are wrong until they are
-- read again, e.g., when opening the options dialog [GH-780].
-- Every file that caches a CVar value must therefore register a handler with CVars:RegisterCVarChangedHandler.
-- Verified in-game: CVAR_UPDATE fires synchronously inside C_CVar.SetCVar, only if the value actually changed, and
-- after Blizzard's own CVAR_UPDATE handling (CVarCallbackRegistry) has updated its frames. Unlike MONITORED_CVARS
-- (SetCVarHook, which only sees changes made via C_CVar.SetCVar/ConsoleExec), CVAR_UPDATE covers every change of
-- the CVar.
local CVarChangedHandlers = {}

-- handler is called without arguments after VARIABLES_LOADED (once, even if registered for several CVars) and with
-- (cvar_name, value) after CVAR_UPDATE for one of the cvars
function CVars:RegisterCVarChangedHandler(cvars, handler)
  for _, cvar in ipairs(cvars) do
    local handlers = CVarChangedHandlers[cvar] or {}
    handlers[#handlers + 1] = handler
    CVarChangedHandlers[cvar] = handlers
  end
end

-- Hit-test and stacking bounds depend on Blizzard's plate layout (Nameplate.lua, AnchorToBlizzardHitTestArea):
-- "only name" mode switches live (no reload), nameplateStyle decides whether the name is inside or
-- above the healthbar, nameplateSize changes the healthbar size used for TP plates. Blizzard also re-runs its
-- UpdateHitTestArea for these, which overrides TP's hit-test (e.g. click-through), so re-apply it.
CVars:RegisterCVarChangedHandler(
  { "nameplateShowOnlyNameForFriendlyPlayerUnits", "nameplateStyle", "nameplateSize" },
  function() Addon.UpdateHitTestAndStackingOfAllPlates() end
)

-- Occlusion detection caches the result of checking these CVars (Transparency.lua)
CVars:RegisterCVarChangedHandler(
  { "nameplateMinAlpha", "nameplateMaxAlpha", "nameplateOccludedAlphaMult", "nameplateSelectedAlpha", "nameplateNotSelectedAlpha" },
  function() Addon.Transparency.UpdateSettings() end
)

local function SetConsoleVariable(cvar, value)
  -- Store in settings to be able to restore it later, but don't overwrite an existing value unless the current value
  -- is different from the backup value and the new value TP wants to set. In that case, the CVars was changed since
  -- last login with TP by the player or another addon.
  local db = Addon.db.profile.CVarsBackup

  value = tostring(value) -- convert to string, otherwise the following comparisons would compare numbers with strings
  local current_value = GetCVar(cvar)
  local backup_value = db[cvar]

  if (value ~= current_value) and (current_value ~= backup_value) then
    db[cvar] = current_value
  end

  SetCVar(cvar, value)
end

function CVars:Set(cvar, value)
  if COMBAT_PROTECTED[cvar] then
    Addon.ExecuteAfterCombatEnds(function()
      SetConsoleVariable(cvar, value)
    end, L["Unable to change the following console variable while in combat: "] .. cvar .. ". ")
  else
    SetConsoleVariable(cvar, value)
  end
end

function CVars:SetBool(cvar, value)
  self:Set(cvar, (value and 1) or 0)
end

function CVars:SetToDefault(cvar)
  if COMBAT_PROTECTED[cvar] then
    Addon.ExecuteAfterCombatEnds(function()
      _G.SetCVar(cvar, GetCVarDefault(cvar))
      Addon.db.profile.CVarsBackup[cvar] = nil
    end, L["Unable to change the following console variable while in combat: "] .. cvar .. ". ")
  else
    _G.SetCVar(cvar, GetCVarDefault(cvar))
    Addon.db.profile.CVarsBackup[cvar] = nil
  end
end

function CVars:Overwrite(cvar, value)
  if COMBAT_PROTECTED[cvar] then
    Addon.ExecuteAfterCombatEnds(function()
      _G.SetCVar(cvar, value)
    end, L["Unable to change the following console variable while in combat: "] .. cvar .. ". ")
  else
    _G.SetCVar(cvar, value)
  end
end

function CVars:OverwriteBool(cvar, value)
  self:Overwrite(cvar, (value and 1) or 0)
end

-- Bitfield CVars are stored by WoW as an encoded string, not as a number, so a single flag (index) has to be
-- changed with C_CVar.SetCVarBitfield
function CVars:OverwriteBitfield(cvar, index, value)
  if COMBAT_PROTECTED[cvar] then
    Addon.ExecuteAfterCombatEnds(function()
      C_CVar.SetCVarBitfield(cvar, index, value)
    end, L["Unable to change the following console variable while in combat: "] .. cvar .. ". ")
  else
    C_CVar.SetCVarBitfield(cvar, index, value)
  end
end

function CVars:RestoreFromProfile(cvar)
  local db = Addon.db.profile.CVarsBackup

  if db[cvar] then
    SetCVar(cvar, db[cvar])
    db[cvar] = nil
  end
end

--function CVars:RestoreAllFromProfile()
--  local db = Addon.db.profile.CVarsBackup
--
--  for cvar, value in pairs(db) do
--    SetCVar(cvar, value)
--    db[cvar] = nil
--  end
--end

function CVars:Get(cvar)
  return GetCVar(cvar)
end

function CVars:GetAsNumber(cvar)
  local value = GetCVar(cvar)
  local numeric_value = tonumber(value)

  if not numeric_value then
    Addon.Logging.Warning(string_format(L["CVar %s has an invalid value: %s. The value must be a number. Using the default value for this CVar instead."], cvar, value))
    numeric_value = tonumber(GetCVarDefault(cvar))
  end

 return numeric_value
end

function CVars:GetAsBool(cvar)
  return GetCVarBool(cvar)
end

---------------------------------------------------------------------------------------------------
-- 
---------------------------------------------------------------------------------------------------

-- GetCVar returns nil for CVars that the running client does not know
function CVars:IsAvailable(cvar)
  return GetCVar(cvar) ~= nil
end

local RESET_TO_DEFAULT = {
  "nameplateOverlapH", "nameplateOverlapV", "nameplateMotionSpeed",
  "nameplateMaxDistance", "nameplateTargetBehindMaxDistance",
  "nameplateTopInset", "nameplateBottomInset",
  -- "nameplateGlobalScale" -- Reset it to 1, if it get's somehow corrupted
  -- Action Target
  "SoftTargetEnemy", "SoftTargetNameplateEnemy", "SoftTargetIconEnemy",
  "SoftTargetFriend", "SoftTargetNameplateFriend", "SoftTargetIconFriend",
  "SoftTargetInteract", "SoftTargetNameplateInteract", "SoftTargetIconInteract",
  "SoftTargetIconGameObject", "SoftTargetLowPriorityIcons",
}

function CVars:ResetToDefaults()
  for _, cvar in ipairs(RESET_TO_DEFAULT) do
    if self:IsAvailable(cvar) then
      self:SetToDefault(cvar)
    end
  end
end

local function SetCVarHook(name, value, c)
  -- See CVarUpdateHook: CVar changes by other addons during logout must be ignored, as settings are no longer available
  if Addon.IsShuttingDown or not MONITORED_CVARS[name] then return end

  -- Re-assert Threat Plates' own nameplate size/hit-test for all active plates; otherwise Blizzard's
  -- resize leaves already-active plates with a stale clickable area until the next reload.
  if RESYNC_NATIVE_SIZE_CVARS[name] then
    Addon.ExecuteAfterCombatEnds(function()
      Addon:SetBaseNamePlateSize()
    end, L["Unable to change a setting while in combat."])
  end

  -- if name == "nameplateMinScale" or name == "nameplateMaxScale" or name == "nameplateLargerScale" or name == "nameplateSelectedScale" then
  --   -- Update Hiding Nameplates only if something changed
  --   local enabled = Addon.Scaling.HidingNameplatesIsEnabled()
  --   local invalid = CVars.InvalidCVarsForHidingNameplates()
  --   if (enabled and invalid) or (not enabled and not invalid) then
  --     Addon.Scaling:UpdateSettings()
  --     --Addon:ForceUpdate()
  --   elseif invalid then
  --     Addon.Logging.Warning(L["Animations for hiding nameplates are being disabled as certain console variables (CVars) related to nameplate scaling are set in a way to prevent this feature from working."])
  --   end
  
  -- Occluded Units needs to be enabled for this check to report a warning
  if Addon.db.profile.nameplate.toggle.OccludedUnits and (name == "nameplateMinAlpha" or name == "nameplateMaxAlpha" or name == "nameplateOccludedAlphaMult" or name == "nameplateSelectedAlpha") then
    local enabled = Addon.Transparency.OcclusionDetectionIsEnabled()
    local invalid = CVars.InvalidCVarsForOcclusionDetection()
    -- Update Hiding Nameplates only if something changed
    if (enabled and invalid) or (not enabled and not invalid) then
      Addon.Transparency.UpdateSettings()
      --Addon:ForceUpdate()
    elseif invalid then
      Addon.Logging.Warning(L["Transparency for occluded units is being disabled as certain console variables (CVars) related to nameplate transparency are set in a way to prevent this feature from working."])
    end
  end
end

local function CVarUpdateHook(cvar_name, value)
  -- Other addons can change CVars in their PLAYER_LOGOUT handler (CVAR_UPDATE fires synchronously inside SetCVar).
  -- At that point, AceDB has already stripped the defaults from the profile (OnDatabaseShutdown), so handlers that
  -- read settings (e.g., Addon.db.profile.targetWidget) would fail with a Lua error.
  if Addon.IsShuttingDown then return end

  local handlers = CVarChangedHandlers[cvar_name]
  if handlers then
    for i = 1, #handlers do
      handlers[i](cvar_name, value)
    end
  end
end

-- Re-read all settings derived from CVars once the saved CVar values are loaded (see CVarChangedHandlers)
local function VariablesLoadedHook()
  local handlers_called = {}
  for _, handlers in pairs(CVarChangedHandlers) do
    for i = 1, #handlers do
      local handler = handlers[i]
      if not handlers_called[handler] then
        handlers_called[handler] = true
        handler()
      end
    end
  end
end

function CVars.RegisterCVarHook()
  Addon.EventService.Subscribe(CVars, "CVAR_UPDATE", CVarUpdateHook)
  Addon.EventService.Subscribe(CVars, "VARIABLES_LOADED", VariablesLoadedHook)

  -- Tracking of CVars based on code from AdvancedInterfaceOptions
  --hooksecurefunc("SetCVar", SetCVarHook) -- /script SetCVar(cvar, value)
  if C_CVar and C_CVar.SetCVar then
    hooksecurefunc(C_CVar, "SetCVar", SetCVarHook) -- C_CVar.SetCVar(cvar, value)
  end
  hooksecurefunc("ConsoleExec", function(msg)
    local cmd, cvar, value = msg:match("^(%S+)%s+(%S+)%s*(%S*)")
    if cmd then
      if cmd:lower() == 'set' then -- /console SET cvar value
        SetCVarHook(cvar, value)
      else -- /console cvar value
        SetCVarHook(cmd, cvar)
      end
    end
  end)
end

function CVars.InvalidCVarsForHidingNameplates()
  local nameplateMinScale = CVars:GetAsNumber("nameplateMinScale")
  local nameplateMaxScale = CVars:GetAsNumber("nameplateMaxScale")
  local nameplateLargerScale = CVars:GetAsNumber("nameplateLargerScale")
  local nameplateSelectedScale = CVars:GetAsNumber("nameplateSelectedScale")

  return nameplateMinScale >= nameplateMaxScale or nameplateMinScale >= nameplateLargerScale or nameplateMinScale >= nameplateSelectedScale
end

function CVars.FixCVarsForHidingNameplates()
  SetCVar("nameplateMinScale", 0.8)       -- Default: 0.8, (TBC) Classic: 1.0
  SetCVar("nameplateMaxScale", 1.0)       -- Default: 1.0
  SetCVar("nameplateLargerScale", 1.2)    -- Default: 1.2
  SetCVar("nameplateSelectedScale", 1.2)  -- Default: 1.2, (TBC) Classic: 1.0
end

function CVars.InvalidCVarsForOcclusionDetection()
  local nameplateMinAlpha = CVars:GetAsNumber("nameplateMinAlpha")
  local nameplateMaxAlpha = CVars:GetAsNumber("nameplateMaxAlpha")
  local nameplateOccludedAlphaMult = CVars:GetAsNumber("nameplateOccludedAlphaMult")
  local nameplateSelectedAlpha = CVars:GetAsNumber("nameplateSelectedAlpha")

  local invalid = nameplateMinAlpha ~= 1 or nameplateMaxAlpha ~= 1 or nameplateOccludedAlphaMult > 0.9 or nameplateSelectedAlpha ~= 1

  -- Occlusion detection does not work when a target is selected in Classic, see https://github.com/Stanzilla/WoWUIBugs/issues/134
  -- "WoW Forever" runs on the modern client engine, where this CVar is -1 by default (like on Mainline), so it must
  -- not be checked there.
  if not Addon.IS_MAINLINE and not Addon.IS_FOREVER then
    local nameplateNotSelectedAlpha = CVars:GetAsNumber("nameplateNotSelectedAlpha")
    return invalid or nameplateNotSelectedAlpha ~= 1
  end

  return invalid
end

function CVars.FixCVarsForOcclusionDetection()
  SetCVar("nameplateMinAlpha", 1.0)          -- Default: 0.6, (TBC) Classic: 1.0
  SetCVar("nameplateMaxAlpha", 1.0)          -- Default: 1.0
  SetCVar("nameplateOccludedAlphaMult", 0.4) -- Default: 0.4, (TBC) Classic: 1.0
  SetCVar("nameplateSelectedAlpha", 1.0)     -- Default: 1.0

  -- Occlusion detection does not work when a target is selected in Classic, see https://github.com/Stanzilla/WoWUIBugs/issues/134
  if not Addon.IS_MAINLINE and not Addon.IS_FOREVER then
    SetCVar("nameplateNotSelectedAlpha", 1)  -- Default: 0.5
  end

  -- Legacy Code:
  -- Addon.CVars:Set("nameplateMinAlpha", 1)
  -- Addon.CVars:Set("nameplateMaxAlpha", 1)

  -- -- Create enough separation between occluded and not occluded nameplates, even for targeted units
  -- local occluded_alpha_mult = tonumber(GetCVar("nameplateOccludedAlphaMult"))
  -- if occluded_alpha_mult > 0.9  then
  --   occluded_alpha_mult = 0.9
  --   Addon.CVars:Set("nameplateOccludedAlphaMult", occluded_alpha_mult)
  -- end

  -- local selected_alpha =  tonumber(GetCVar("nameplateSelectedAlpha"))
  -- if not selected_alpha or (selected_alpha < occluded_alpha_mult + 0.1) then
  --   selected_alpha = occluded_alpha_mult + 0.1
  --   Addon.CVars:Set("nameplateSelectedAlpha", selected_alpha)
  -- end
end

