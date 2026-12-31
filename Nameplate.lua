local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------------------------
-- Variables and References
---------------------------------------------------------------------------------------------------------------------

-- Lua APIs
local _
local type, select, pairs, tostring  = type, select, pairs, tostring
local gsub = string.gsub
local next = next

-- WoW APIs
local wipe, strsplit = wipe, strsplit
local UIParent, INTERRUPTED = UIParent, INTERRUPTED
local UNIT_LEVEL_NON_ATTACKABLE = UNIT_LEVEL_NON_ATTACKABLE
local UnitExists, UnitName, UnitReaction, UnitClass, UnitPVPName = UnitExists, UnitName, UnitReaction, UnitClass, UnitPVPName
local UnitEffectiveLevel = UnitEffectiveLevel
local UnitChannelInfo, UnitPlayerControlled = UnitChannelInfo, UnitPlayerControlled
local UnitSpellTargetName, UnitSpellTargetClass = UnitSpellTargetName, UnitSpellTargetClass
local UnitIsPlayer, UnitCanAttack = UnitIsPlayer, UnitCanAttack
local GetRaidTargetIndex = GetRaidTargetIndex
local GetTime = GetTime
local SetNamePlateSimplified = C_NamePlateManager and C_NamePlateManager.SetNamePlateSimplified
local GetNamePlateForUnit = C_NamePlate and C_NamePlate.GetNamePlateForUnit
local GetPlayerInfoByGUID, UnitNameFromGUID = GetPlayerInfoByGUID, UnitNameFromGUID
local IsInInstance, InCombatLockdown = IsInInstance, InCombatLockdown
local NamePlateDriverFrame, UnitNameplateShowsWidgetsOnly = NamePlateDriverFrame, UnitNameplateShowsWidgetsOnly
local UnitIsGameObject = UnitIsGameObject
local GetSpecializationInfo = C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo or _G.GetSpecializationInfo
local GetSpecialization = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or _G.GetSpecialization
local CastbarInterpolation = Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
local CastbarCastingDirection = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime
local CastbarChannelDirection = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
local WrapTextInColor = C_ColorUtil and C_ColorUtil.WrapTextInColor
local GetClassColor = C_ClassColor and C_ClassColor.GetClassColor
local UnitChannelDuration, UnitCastingDuration, UnitEmpoweredChannelDuration = UnitChannelDuration, UnitCastingDuration, UnitEmpoweredChannelDuration
-- Constants.CharacterNameSeparatorConsts exists on WoW Forever and on Retail from patch 12.1.7 on (Blizzard's
-- NameUtil uses it there), but not on Classic - fall back to the literal separator these clients hardcode for
-- realm names.
local NAME_REALM_SEPARATOR = Constants.CharacterNameSeparatorConsts and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_REALMNAME_SEPARATOR or "-"
local GetUnitNameWithSurname = Addon.GetUnitNameWithSurname

-- ThreatPlates APIs
local L = Addon.L
local Widgets = Addon.Widgets
local CVars = Addon.CVars
local RegisterEvent, UnregisterEvent = Addon.EventService.RegisterEvent, Addon.EventService.UnregisterEvent
local PublishEvent = Addon.EventService.Publish
local AnchorFrameTo = Addon.AnchorFrameTo
local IsSecretValueTP = Addon.IsSecretValue
local UnitIsUnitTP = Addon.UnitIsUnit
local CombatLogGetCurrentEventInfoTP = Addon.CombatLogGetCurrentEventInfo
local IsSpellKnownTP = Addon.IsSpellKnown

local TransliterateCyrillicLetters = Addon.Localization.TransliterateCyrillicLetters
local SetNamesFonts = Addon.Font.SetNamesFonts
local StyleModule, ThreatModule = Addon.Style, Addon.Threat
local TransparencyModule = Addon.Transparency

local ElementsPlateCreated, ElementsPlateUnitAdded = Addon.Elements.PlateCreated, Addon.Elements.PlateUnitAdded
-- local ElementsPlateUnitRemoved = Addon.Elements.PlateUnitRemoved
local ElementsUpdateSettings = Addon.Elements.UpdateSettings
local BackdropTemplate = Addon.BackdropTemplate

local GetNameForNameplate
local UnitCastingInfo
local GetLevelDifficultyColor

local _G =_G
-- Global vars/functions that we don't upvalue since they might get hooked, or upgraded
-- List them here for Mikk's FindGlobals script
-- GLOBALS: CreateFrame, UnitAffectingCombat, UnitCastingInfo, UnitClassification, UnitGUID, UnitHealth, UnitHealthMax, UnitIsTapDenied, UnitLevel, UnitSelectionColor

-- * Structure of Theat Plates UI elements
-- Modules
--   These are components that need to be called in a certain order, so they are called directly, e.g., from Nameplate.lua, but also from other files.  
--   Event handling for these components is centralized in Nameplate.lua.
-- Elements
--   These are UI elements that implement features of Threat Plates. It is not important in what order they are called as they do not depend on each other. 
--   They only depend on the core module (Nameplate.lua) and other modules. 
--   They can receive events, but only after the event was processed by core and modules.
--   The difference to widgets is that these elements are always created when a nameplate is created, although they might not be shown.
-- Widgets
--   Like elements, but widgets can be disabled (in which case they are not created and do not impact performance at all)
--   They can receive events, but only after the event was processed by core/modules and elements.

-- Constants
local CASTBAR_INTERRUPT_HOLD_TIME = Addon.CASTBAR_INTERRUPT_HOLD_TIME

local IGNORED_UNITS = {
  target = true,
  player = true,
  focus =  true,
  anyenemy = true,
  anyfriend = true,
  softenemy = true,
  softfriend = true,
  -- any/softinteract does not seem to be necessary here
}

---------------------------------------------------------------------------------------------------
-- Local variables
---------------------------------------------------------------------------------------------------
--local PlateOnUpdateQueue = {}

-- Meta-units that make a nameplate the (soft) target. Their references in PlatesByMetaUnit must also be
-- kept up to date when nameplates are added or removed, not only on PLAYER_*_CHANGED events.
local TARGET_META_UNITS = { "target", "softenemy", "softfriend", "softinteract" }
-- Whether a (soft) target existed after the last PLAYER_*_CHANGED event for these meta-units (to fire
-- TargetExistsChanged)
local TargetUnitExisted = false

-- Consolidated array for meta-unit nameplates (target, focus, mouseover, softenemy, softfriend, softinteract)
local PlatesByMetaUnit = {
  target = nil,
  focus = nil,
  mouseover = nil,
  softenemy = nil,
  softfriend = nil,
  softinteract = nil,
}

-- External references to internal data
local PlatesCreated = Addon.PlatesCreated
local PlatesByUnit = Addon.PlatesByUnit
local PlatesByGUID = Addon.PlatesByGUID

---------------------------------------------------------------------------------------------------
-- Cached configuration settings (for performance reasons)
---------------------------------------------------------------------------------------------------
local SettingsShowEnemyBlizzardNameplates, SettingsShowFriendlyBlizzardNameplates
local TargetStyleForEnemy, TargetStyleForFriend, TargetStyleForInteract
local ShowCastBars
local ShowInterruptSource
local SettingsShowSurname

---------------------------------------------------------------------------------------------------
-- Wrapper functions for WoW Classic
---------------------------------------------------------------------------------------------------

-- Old-classic-engine-only quirks (frame naming, UnitChannelInfo/_G.GetSpellInfo). "WoW Forever" (not part
-- of Addon.IS_CLASSIC, see Init.lua) runs on a modern engine without these quirks, so it falls through to
-- the modern branch at the bottom of this chain instead.
if Addon.IS_CLASSIC then
  GetNameForNameplate = function(plate) return plate:GetName():gsub("NamePlate", "Plate") end

    -- Fix for UnitChannelInfo not working on WoW Classic
  -- Based on code from LibClassicCasterino and ClassicCastbars
  local CHANNELED_SPELL_INFO_BY_ID = {
    -- DRUID
    [17401] = 10,  -- Hurricane
    [740] = 10,    -- Tranquility

    -- HUNTER
    [6197] = 60,     -- Eagle Eye
    [1002] = 60,     -- Eyes of the Beast
    [136] = 5,       -- Mend Pet
    [1515] = 20,     -- Tame Beast
    [1510] = 6,      -- Volley

    -- MAGE    
    [5143] = 5,       -- Arcane Missiles
    [7268] = 3,       -- Arcane Missiles
    [10] = 8,         -- Blizzard
    [12051] = 8,      -- Evocation
    [401417] = 3,     -- Regeneration
    [412510] = 3,     -- Mass Regeneration

    -- PRIEST
    [605] = 3,      -- Mind Control
    [15407] = 3,    -- Mind Flay
    [413259] = 5,   -- Mind Sear
    [2096] = 60,    -- Mind Vision
    -- [402174] = 1,   -- Penance
    [402277] = 2,   -- Penance
    [10797] = 6,    -- Starshards, Nightelf

    -- SHAMAN

    -- WARLOCK
    [689] = 5,       -- Drain Life
    [5138] = 5,      -- Drain Mana
    [1120] = 15,     -- Drain Soul
    [126] = 45,      -- Eye of Kilrogg
    [755] = 10,      -- Health Funnel
    [1949] = 15,     -- Hellfire
    [437169] = 120,  -- Portal of Summoning
    [5740] = 8,      -- Rain of Fire
    -- Ritual of Doom, Level 60
    [698] = 5,       -- Ritual of Summoning
    [6358] = 15,    -- Seduction (Succubus)
    [17854] = 10,   -- Consume Shadows (Voidwalker)

    -- MISC
    [13278] = 4,    -- Gnomish Death Ray
    [20577] = 10,   -- Cannibalize
    [746] = 6,      -- First Aid

    -- NPCs
    [16430] = 12,   -- Soul Tap - Thuzadin Necromancer
    [24323] = 8,    -- Blood Siphon - Hakkar
    [24322] = 8,    -- Blood Siphon - Hakkar

    [7290] = 10,    -- Soul Siphon
    [27640] = 3,    -- Baron Rivendare's Soul Drain
    [27177] = 10,   -- Defile
    [27286] = 1,    -- Shadow Wrath 
    [20687] = 10,   -- Starfall
    
    [433797] = 7,    -- SoD: Bladestorm, Blademasters in Ashenvale
    [404373] = 10,   -- SoD: Bubble Beam, Baron Aquanis in Baron Aquanis

    -- SoD Patch 1.15.1
    [432439] = 30,  -- Channel
    [438714] = 10,  -- Furnace Surge
    [434584] = 5,   -- Gnomeregan Smash
    [436027] = 3,   -- Grubbis Mad!
    [435450] = 15,  -- Rune Scrying
    [434869] = 2,   -- Shadow Ritual of Sacrifice
    [436818] = 9,   -- Sprocketfire Breath
  }

  -- Convert key ID to name to avoid handling all different spell ranks (which have the same name, but different IDs)
  local CHANNELED_SPELL_INFO_BY_NAME = {}
  for spell_id, channel_cast_time in pairs(CHANNELED_SPELL_INFO_BY_ID) do
    CHANNELED_SPELL_INFO_BY_NAME[_G.GetSpellInfo(spell_id)] = channel_cast_time
  end

  -- Classic Era: name, text, texture, startTime, endTime, isTradeSkill, notInterruptible, spellID
  UnitChannelInfo = function(unitid, event_spellid)
    local name, text, texture, startTime, endTime, isTradeSkill, notInterruptible, spellID, _ = _G.UnitChannelInfo(unitid)

    if not event_spellid then
      local tp_frame = PlatesByUnit[unitid]
      if tp_frame then 
        event_spellid = tp_frame.unit.ChannelEventSpellID
      end
    end

    if not name and event_spellid then 
      name, _, texture = _G.GetSpellInfo(event_spellid)

      local channel_cast_time = name and CHANNELED_SPELL_INFO_BY_NAME[name]
      if channel_cast_time then
        endTime = (GetTime() + channel_cast_time) * 1000
        startTime = GetTime() * 1000

        local tp_frame = PlatesByUnit[unitid]
        if tp_frame then 
          tp_frame.unit.ChannelEventSpellID = event_spellid
        end
        
        return name, name, texture, startTime, endTime, isTradeSkill, notInterruptible, event_spellid
      end
    end

    return name, text, texture, startTime, endTime, isTradeSkill, notInterruptible, spellID
  end

  UnitCastingInfo = _G.UnitCastingInfo

  -- UnitNameplateShowsWidgetsOnly: SL - Patch 9.0.1 (2020-10-13): Added.
  UnitNameplateShowsWidgetsOnly = function() return false end
elseif Addon.IS_TBC_CLASSIC then
  GetNameForNameplate = function(plate) return plate:GetName() end

  -- name, text, texture, startTime, endTime, isTradeSkill, notInterruptible, spellID
  UnitChannelInfo = function(...)
    local name, text, texture, startTime, endTime, isTradeSkill, spellID = _G.UnitChannelInfo(...)
    return name, text, texture, startTime, endTime, isTradeSkill, false, spellID
  end

  -- name, text, texture, startTime, endTime, isTradeSkill, _, notInterruptible, spellID
  UnitCastingInfo = function(...)
    -- In BC Classic, UnitCastingInfo does not return notInterruptible
    local name, text, texture, startTime, endTime, isTradeSkill, spellID = _G.UnitCastingInfo(...)
    return name, text, texture, startTime, endTime, isTradeSkill, nil, false, spellID
  end

  -- UnitNameplateShowsWidgetsOnly: SL - Patch 9.0.1 (2020-10-13): Added.
  UnitNameplateShowsWidgetsOnly = function() return false end
elseif Addon.ExpansionIsBetween(LE_EXPANSION_WRATH_OF_THE_LICH_KING, LE_EXPANSION_BATTLE_FOR_AZEROTH) then
  GetNameForNameplate = function(plate) return plate:GetName() end
  UnitCastingInfo = _G.UnitCastingInfo
  -- UnitNameplateShowsWidgetsOnly: SL - Patch 9.0.1 (2020-10-13): Added.
  UnitNameplateShowsWidgetsOnly = function() return false end
else
  GetNameForNameplate = function(plate) return plate:GetName() end
  UnitCastingInfo = _G.UnitCastingInfo
end

-- WoW Forever loads Blizzard's Mainline GetCreatureDifficultyColor, which uses Retail's thresholds, so low-level
-- mobs are shown as gray too early. Use the calculation of Forever's own nameplates instead (from
-- Blizzard_NamePlates/Camelot/Blizzard_NamePlateLevelFrame.lua; Retail has a mixin of the same name with other
-- thresholds).
if Addon.IS_FOREVER then
  GetLevelDifficultyColor = function(level)
    return NameplateLevelFrameMixin:GetDifficultyColor(level - UnitEffectiveLevel("player"))
  end
else
  GetLevelDifficultyColor = _G.GetCreatureDifficultyColor
end

---------------------------------------------------------------------------------------------------------------------
--  Initialize unit data after NAME_PLATE_UNIT_ADDED and update it
---------------------------------------------------------------------------------------------------------------------
local TARGET_MARKER_LIST = { 
  "STAR", "CIRCLE", "DIAMOND", "TRIANGLE", "MOON", "SQUARE", "CROSS", "SKULL", 
}

local MENTOR_ICON_LIST = { 
  [15] = "GREEN_FLAG",
  [16] = "MURLOC", 
}

local ELITE_REFERENCE = {
  ["elite"] = true,
  ["rareelite"] = true,
  ["worldboss"] = true,
}

local RARE_REFERENCE = {
  ["rare"] = true,
  ["rareelite"] = true,
}

local MAP_UNIT_REACTION = {
  [1] = "HOSTILE",
  [2] = "HOSTILE",
  [3] = "HOSTILE",
  [4] = "NEUTRAL",
  [5] = "FRIENDLY",
  [6] = "FRIENDLY",
  [7] = "FRIENDLY",
  [8] = "FRIENDLY",
}

local function GetReactionByColor(red, green, blue)
  if red < .1 then 	-- Friendly
    return "FRIENDLY"
  elseif red > .5 then
    if green > .9 then
      return "NEUTRAL"
    else
      return "HOSTILE"
    end
  end
end

---------------------------------------------------------------------------------------------------------------------
-- Functions for accessing nameplate frames
---------------------------------------------------------------------------------------------------------------------

-- NAME_PLATE_CREATED
--   TPFrame added, for all plates
--   Add to PlatesCreated
-- FORBIDDEN_NAME_PLATE_UNIT_ADDED
-- NAME_PLATE_UNIT_ADDED
--   Only processed for non-player nameplates and non-widget-only nameplates
--   Add PlatesByUnit
--   Set to Active (if not Blizzard plates are shown)
-- NAME_PLATE_UNIT_REMOVED
--   Remove PlatesByUnit
--   Set to not Active
-- TPFrame.Active
--   Active if unit added and TP shown (not Blizzard nameplate enabled)
-- PlatesByUnit
--   Nameplates can be in PlatesByUnit, but not Active (if Blizzard plates are shown for this unit type)

-- Positive allowlist: non-nameplate unit tokens that may be resolved via
-- C_NamePlate.GetNamePlateForUnit.  All other tokens are silently skipped:
--   boss<N>        always forbidden
--   arena<N>       always forbidden
--   party<N>/raid<N>  always forbidden
--   compound tokens (e.g. "targettarget") contextually forbidden in restricted environments
local ALLOWED_FOR_GET_NAMEPLATE = {
  target       = true,
  focus        = true,
  mouseover    = true,
  softenemy    = true,
  softfriend   = true,
  softinteract = true,
}

function Addon:GetThreatPlateForUnit(unitid)
  if not unitid or unitid == "player" then return end

  -- For the fixed set of alias tokens that are safe for GetNamePlateForUnit,
  -- resolve via the API directly.  Everything else (forbidden token classes,
  -- compound tokens) falls through and returns nil implicitly.
  if ALLOWED_FOR_GET_NAMEPLATE[unitid] then
    local plate = GetNamePlateForUnit(unitid)
    local tp_frame = plate and plate.TPFrame
    if tp_frame and tp_frame.Active then
      return tp_frame
    end
  else
    -- nameplate<N> tokens are stored in PlatesByUnit via NAME_PLATE_UNIT_ADDED.
    local tp_frame = PlatesByUnit[unitid]
    if tp_frame and tp_frame.Active and not UnitIsUnitTP("player", unitid) then
      return tp_frame
    end
  end
end

-- function Addon:GetNonIgnoredThreatPlateForUnit(unitid)
--   -- Skip special unitids (they are updated via their nameplate unitid) and personal nameplate
--   if IGNORED_UNITS[unitid] then return end

--   return self:GetThreatPlateForUnit(unitid)
-- end

function Addon:GetThreatPlateForTarget()
  local plate = GetNamePlateForUnit("target")
  local tp_frame = plate and plate.TPFrame
  if tp_frame and tp_frame.Active then
    return tp_frame
  end
end

function Addon:GetThreatPlateForFocus()
  local plate = GetNamePlateForUnit("focus")
  local tp_frame = plate and plate.TPFrame
  if tp_frame and tp_frame.Active then
    return tp_frame
  end
end

function Addon:GetThreatPlateForGUID(guid)
  local plate = self.PlatesByGUID[guid]
  local tp_frame = plate and plate.TPFrame
  if tp_frame and tp_frame.Active then
    return tp_frame
  end
end

function Addon:GetActiveThreatPlates()
  -- Iterator that returns only active TP frames from `self.PlatesByUnit`.
  local function ActiveTPFrameIterator(t, last)
    local unitid, tp_frame = next(t, last)
    while unitid do
      if tp_frame and tp_frame.Active then
        return unitid, tp_frame
      end
      unitid, tp_frame = next(t, unitid)
    end
    return nil
  end

  return ActiveTPFrameIterator, self.PlatesByUnit, nil
end

---------------------------------------------------------------------------------------------------------------------
-- Functions for setting unit attributes
---------------------------------------------------------------------------------------------------------------------

local function SetUnitAttributeName(unit, unitid)
  -- Can be UNKNOWNOBJECT => UNIT_NAME_UPDATE
  -- Surname is shown by default (like Blizzard's own nameplate name text), independent of ShowRealm,
  -- only toggled by ShowSurname (SettingsShowSurname, cached in Addon:UpdateSettings()).
  local name, second_value = GetUnitNameWithSurname(unitid, SettingsShowSurname)

  -- UnitName's 2nd return means different things depending on the client:
  --   - WoW Forever (surname system active): a surname, e.g. "Smith" (already appended to name above)
  --   - Every other client: a realm name (only set when cross-realm)
  local realm = (not Addon.WOW_FEATURE_REGIONAL_SURNAMES) and second_value

  -- Preserve the unaltered (but surname-complete) name for the custom styles check…
  unit.basename = name

  -- NPCs/other non-player units: no title, no realm - done.
  if unit.type ~= "PLAYER" then
    unit.name = name
    return
  end

  local db = Addon.db.profile.Name.HealthbarMode

  -- Players only: optional PvP title overrides the name (on Forever, UnitPVPName already includes the
  -- surname - confirmed live: untitled unit "Gavanda Hughes" -> UnitPVPName returns "Gavanda Hughes").
  if db.ShowTitle then
    name = UnitPVPName(unitid) or name
  end

  if db.ShowRealm and realm and realm ~= "" then
    name = name .. " " .. NAME_REALM_SEPARATOR .. " " .. realm
  end

  unit.name = name
end

Addon.GetUnitReactionToPlayer = function(unitid)
  return UnitReaction(unitid or "", "player") or 0
end

local function SetUnitAttributeReaction(unit, unitid)
  -- Reaction => UNIT_FACTION
  unit.red, unit.green, unit.blue = _G.UnitSelectionColor(unitid)
  -- unitid needs to be the first parameter of UnitReaction, otherwise, e.g., some hostile NPCs will return 4 (neutral) 
  -- resulting in a wrong reaction color
  -- unitid can be here, at least I think there were errors like this, so to be save use "" as a fallback
  unit.reaction = MAP_UNIT_REACTION[Addon.GetUnitReactionToPlayer(unitid)] or GetReactionByColor(unit.red, unit.green, unit.blue)

  -- Enemy players turn to neutral, e.g., when mounting a flight path mount, so fix reaction in that situations
  if unit.reaction == "NEUTRAL" and (unit.type == "PLAYER" or UnitPlayerControlled(unitid)) then
    unit.reaction = "HOSTILE"
  end

  unit.IsTapDenied = _G.UnitIsTapDenied(unitid)

  -- Initialized here so that Addon:UNIT_FLAGS also detects the first change of attackability after the
  -- nameplate was added (e.g., a unit that becomes attackable when leaving stealth and attacking)
  unit.CanAttack = UnitCanAttack("player", unitid)
end

local function SetUnitAttributeLevel(unit, unitid)
  -- Level => UNIT_LEVEL
  local unit_level = UnitEffectiveLevel(unitid)
  unit.level = unit_level
  -- Like Blizzard's unit frames and nameplates, only color the level by difficulty for attackable units
  if UnitCanAttack("player", unitid) then
    unit.LevelColor = GetLevelDifficultyColor(unit_level)
  else
    unit.LevelColor = UNIT_LEVEL_NON_ATTACKABLE
  end
end

local function SetUnitAttributeHealth(unit, unitid)
  -- Health and Absorbs => UNIT_HEALTH_FREQUENT, UNIT_MAXHEALTH & UNIT_ABSORB_AMOUNT_CHANGED
  unit.health = _G.UnitHealth(unitid)
  unit.healthmax = _G.UnitHealthMax(unitid)
  -- unit.Absorbs = UnitGetTotalAbsorbs(unitid)
end

local function SetUnitAttributeTargetMarker(unit, unitid)
  local raid_icon_index = GetRaidTargetIndex(unitid)
  -- raid_icon_index can be secret in restricted contexts on any client with Midnight's API surface (not
  -- just Midnight itself - Addon.HAS_MIDNIGHT_API), and the else branch below uses it as a table key,
  -- which is unsafe if secret.
  if Addon.HAS_MIDNIGHT_API then
    unit.TargetMarkerIcon = raid_icon_index
    unit.MentorIcon = raid_icon_index
  else
    unit.TargetMarkerIcon = TARGET_MARKER_LIST[raid_icon_index]
    unit.MentorIcon = MENTOR_ICON_LIST[raid_icon_index]
  end
end

local function SetUnitAttributeTarget(unit)
  local unitid = unit.unitid
  unit.isTarget = UnitIsUnitTP("target", unitid) -- required here for config changes which reset all plates without calling TARGET_CHANGED, MOUSEOVER, ...
  
  unit.IsSoftEnemyTarget = UnitIsUnitTP("softenemy", unitid)
  unit.IsSoftFriendTarget = UnitIsUnitTP("softfriend", unitid)
  unit.IsSoftInteractTarget = UnitIsUnitTP("softinteract", unitid)

  unit.IsSoftTarget = unit.isTarget or unit.IsSoftEnemyTarget or unit.IsSoftFriendTarget or unit.IsSoftInteractTarget
end

local function SetUnitAttributes(unit, unitid)
  -- Unit data that does not change after nameplate creation
  unit.unitid = unitid
  unit.guid = _G.UnitGUID(unitid)
  
  unit.isBoss = UnitEffectiveLevel(unitid) == -1

  unit.classification = (unit.isBoss and "boss") or _G.UnitClassification(unitid)
  unit.isElite = ELITE_REFERENCE[unit.classification] or false
  unit.isRare = RARE_REFERENCE[unit.classification] or false
  unit.IsBossOrRare = (unit.isBoss or unit.isRare)

  if UnitIsPlayer(unitid) then
    local _, unit_class = UnitClass(unitid)
    unit.class = unit_class
    unit.type = "PLAYER"
  else
    unit.class = ""
    unit.type = "NPC"

    if not Addon.HAS_MIDNIGHT_API then
      local _, _, _, _, _, npc_id = strsplit("-", unit.guid or "")
      unit.NPCID = npc_id
    end
  end

  SetUnitAttributeReaction(unit, unitid)
  SetUnitAttributeLevel(unit, unitid)
  SetUnitAttributeName(unit, unitid)
  SetUnitAttributeHealth(unit, unitid)
  
  -- Casting => UNIT_SPELLCAST_*
  -- Initialized in OnStartCasting in HandlePlateUnitAdded, but only when unit is currently casting
  unit.isCasting = false
  unit.IsInterrupted = false
  unit.CastIsNotInterruptible = false

  -- Target, Focus, and Mouseover => PLAYER_TARGET_CHANGED, UPDATE_MOUSEOVER_UNIT, PLAYER_FOCUS_CHANGED
  SetUnitAttributeTarget(unit, unitid)
  unit.IsFocus = UnitIsUnitTP("focus", unitid) -- required here for config changes which reset all plates without calling TARGET_CHANGED, MOUSEOVER, ...
  unit.isMouseover = UnitIsUnitTP("mouseover", unitid)
  
  -- Target Mark => RAID_TARGET_UPDATE
  SetUnitAttributeTargetMarker(unit, unitid)
end

---------------------------------------------------------------------------------------------------
-- Action Target Support
---------------------------------------------------------------------------------------------------

local function SoftTargetExists()
	return UnitExists("target") or 
		(TargetStyleForEnemy and UnitExists("softenemy")) or 
		(TargetStyleForFriend and UnitExists("softfriend")) or 
		(TargetStyleForInteract and UnitExists("softinteract"))
end

local function UnitIsSoftTarget(unitid)
	return UnitIsUnitTP("target", unitid) or 
		(TargetStyleForEnemy and UnitIsUnitTP("softenemy", unitid)) or 
		(TargetStyleForFriend and UnitIsUnitTP("softfriend", unitid))	or 
		(TargetStyleForInteract and UnitIsUnitTP("softinteract", unitid))
end

---------------------------------------------------------------------------------------------------------------------
-- Nameplate Updating:
---------------------------------------------------------------------------------------------------------------------

local function OnStartCasting(tp_frame, unitid, cast_guid, event_spell_id, castbar_id, channeled)
  local visual = tp_frame.visual
  local castbar = visual.Castbar
  -- Don't check for or style.castbar.show here as depending on the cast the nameplate style can change (with then
  -- a castbar that should be shown).
  if not tp_frame:IsShown() then
    castbar:UpdateVisibility(tp_frame)
    return
  end

  local name, text, texture, startTime, endTime, isTradeSkill, notInterruptible, spell_id, numStages, uci_castbar_id
  local cast_id, is_empowered
  if channeled then
    -- spell_id is only used in the wrapper for Classic version of UnitChannelInfo
    name, text, texture, startTime, endTime, isTradeSkill, notInterruptible, spell_id, is_empowered, numStages, uci_castbar_id = UnitChannelInfo(unitid, event_spell_id)
  else
    name, text, texture, startTime, endTime, isTradeSkill, cast_id, notInterruptible, spell_id, uci_castbar_id = UnitCastingInfo(unitid)
  end

  castbar.CastbarID = castbar_id or uci_castbar_id  

  if not name or isTradeSkill then
    castbar:UpdateVisibility(tp_frame)
    return
  end

  local unit = tp_frame.unit
  -- CastTriggerCheckIfActive keys a table by spell_id/name, which can be secret on any client with
  -- Midnight's API surface (not just Midnight itself) - skipped there just like on Midnight.
  if not Addon.HAS_MIDNIGHT_API then
    StyleModule.CastTriggerCheckIfActive(unit, spell_id, name)
  end

  -- Abort here as casts can now switch nameplate styles (e.g,. from headline to healthbar view
  if not tp_frame.style.castbar.show and not unit.CustomStyleCast then
    castbar:UpdateVisibility(tp_frame)
    return
  end

  unit.isCasting = true
  unit.IsInterrupted = false
  unit.CastIsNotInterruptible = notInterruptible
  -- Supersede any pending backfill target from a previous, already-resolved-or-stale stop on
  -- this castbar (see Addon:UNIT_SPELLCAST_STOP / Addon:COMBAT_LOG_EVENT_UNFILTERED).
  castbar.InterruptSourceUnknown = nil

  -- Companion to the CastTriggerCheckIfActive skip above - kept in sync so this doesn't run against
  -- unit.CustomStyleCast/.PreviousCustomStyleCast state that was never set on this client.
  if not Addon.HAS_MIDNIGHT_API then
    if StyleModule.CastTriggerUpdateStyle(unit) then
      StyleModule.Update(tp_frame)
    end
  end

  visual.SpellText:SetText(text)
  visual.SpellIcon:SetTexture(texture)

  -- The else branch below does Lua arithmetic on startTime/endTime, which are secret on any client with
  -- Midnight's API surface (not just Midnight itself) - use the Midnight-safe timer API there too.
  if Addon.HAS_MIDNIGHT_API then
    local target_unit_name = UnitSpellTargetName(unitid)
    if target_unit_name then
      -- Transliterate the plain name, not the name with the color escape sequence wrapped around it
      target_unit_name = TransliterateCyrillicLetters(target_unit_name)
      local class_name = UnitSpellTargetClass(unitid)
      if class_name then
        target_unit_name = WrapTextInColor(target_unit_name, GetClassColor(class_name))
      end
      castbar.CastTarget:SetText(target_unit_name)
    else
      castbar.CastTarget:SetText(nil)
    end

    -- Although Evoker's empowered casts are considered channeled, time (and therefore growth direction)
    -- is calculated like for normal casts. Therefore: castbar.IsCasting = true
    castbar.IsCasting = not channeled or is_empowered

    if is_empowered then
      -- Includes the time the cast can be held at its last stage
      castbar.Duration = UnitEmpoweredChannelDuration(unitid, true)
      castbar:SetTimerDuration(castbar.Duration, CastbarInterpolation, CastbarCastingDirection)
    elseif channeled then
      castbar.Duration = UnitChannelDuration(unitid)
      castbar:SetTimerDuration(castbar.Duration, CastbarInterpolation, CastbarChannelDirection)
    else
      castbar.Duration = UnitCastingDuration(unitid)
      castbar:SetTimerDuration(castbar.Duration, CastbarInterpolation, CastbarCastingDirection)
    end

    castbar.CastTimeBinding:SetDuration(castbar.Duration)
    castbar.CastTimeBinding:Enable()
  else
    local target_unitid = unit.unitid .. "target"
    -- There are situations when UnitName returns nil (OnHealthUpdate, hypothesis: health update when the unit died tiggers this, but then there is no target any more)
    local target_unit_name = GetUnitNameWithSurname(target_unitid, SettingsShowSurname)
    if target_unit_name then
      local _, class_name = UnitClass(target_unitid)
      castbar.CastTarget:SetText(Addon.ColorByClass(class_name, TransliterateCyrillicLetters(target_unit_name)))
    else
      castbar.CastTarget:SetText(nil)
    end
    
    -- Although Evoker's empowered casts are considered channeled, time (and therefore growth direction)
    -- is calculated like for normal casts. Therefore: castbar.IsCasting = true
    castbar.IsCasting = not channeled or (numStages and numStages > 0)

    -- Sometimes startTime/endTime are nil (even in Retail). Not sure if name is always nil is this case as well, just to be sure here
    -- I think this should not be necessary, name should be nil in this case, but not sure.
    local current_time = GetTime()
    endTime = endTime or current_time
    startTime = startTime or current_time

    if castbar.IsCasting then
      castbar.Value = current_time - (startTime / 1000)
    else
      castbar.Value = (endTime / 1000) - current_time
    end

    castbar.MaxValue = (endTime - startTime) / 1000
    castbar:SetMinMaxValues(0, castbar.MaxValue)
    castbar:SetValue(castbar.Value)
  end
  
  castbar.IsChanneling = not castbar.IsCasting
  castbar:UpdateForCast(unit)

  -- Only publish this event once (OnStartCasting is called for re-freshing as well)
  if not castbar:IsShown() then
    PublishEvent("CastingStarted", tp_frame)
  end

  castbar:UpdateVisibility(tp_frame)
end

-- Single entry point for "does unitid have an active cast right now, and if so make the
-- castbar reflect it" - always queries UnitCastingInfo/UnitChannelInfo live rather than
-- trusting a cached flag, so a stale unit.isCasting/castbar.IsChanneling can't dispatch to
-- the wrong info API or miss a cast the plate is only just now discovering.
local function RefreshCastbar(tp_frame, unitid)
  if not ShowCastBars then return end

  if UnitCastingInfo(unitid) then
    OnStartCasting(tp_frame, unitid, nil, nil, nil, false)
  elseif UnitChannelInfo(unitid) then
    OnStartCasting(tp_frame, unitid, nil, nil, nil, true)
  else
    tp_frame.visual.Castbar:UpdateVisibility(tp_frame)
  end
end
Addon.RefreshCastbar = RefreshCastbar

---------------------------------------------------------------------------------------------------------------------
-- Widget Container Handling
---------------------------------------------------------------------------------------------------------------------

-- Gives Blizzard's WidgetContainer back to the UnitFrame it belongs to (it is a child of UnitFrame in Blizzard's
-- template), anchored like Blizzard does in NamePlateUnitFrameMixin:UpdateWidgetsOnlyMode. Uses the UnitFrame saved
-- in WidgetContainerAcquire, as plate.UnitFrame may already be nil or a different (pooled) instance here.
local function WidgetContainerReset(plate)
  local tp_frame = plate.TPFrame
  local widget_container = tp_frame.WidgetContainer
  if widget_container then
    local unit_frame = tp_frame.WidgetContainerOwner
    if unit_frame then
      widget_container:SetParent(unit_frame)
      widget_container:SetIgnoreParentScale(false)
      widget_container:SetScale(1)
      widget_container:ClearAllPoints()
      if unit_frame.widgetsOnlyMode then
        widget_container:SetPoint("BOTTOM", unit_frame, "BOTTOM", 0, 0)
      else
        local castbar = unit_frame.CastBarsContainer or unit_frame.castBar
        widget_container:SetPoint("TOP", castbar or unit_frame, "BOTTOM", 0, 0)
      end
    end
    tp_frame.WidgetContainer = nil
    tp_frame.WidgetContainerOwner = nil
  end
end

local function WidgetContainerAcquire(plate)
  local tp_frame = plate.TPFrame
  local widget_container = plate.UnitFrame.WidgetContainer
  if widget_container and tp_frame.Active then
    tp_frame.WidgetContainer = widget_container
    tp_frame.WidgetContainerOwner = plate.UnitFrame
    widget_container:SetParent(tp_frame)
    widget_container:SetIgnoreParentScale(true)
    widget_container:SetScale(Addon.db.profile.BlizzardSettings.Widgets.Scale)
    AnchorFrameTo(Addon.db.profile.BlizzardSettings.Widgets, widget_container, tp_frame)
  end
end

local function WidgetContainerAnchor(tp_frame)
  if tp_frame.WidgetContainer then
    AnchorFrameTo(Addon.db.profile.BlizzardSettings.Widgets, tp_frame.WidgetContainer, tp_frame)
  end
end

---------------------------------------------------------------------------------------------------------------------
-- * Control default nameplate visibility and behaviour
---------------------------------------------------------------------------------------------------------------------
-- How TP and Blizzard's own nameplate (plate.UnitFrame) relate to each other, end to end:
--
-- Anchoring: TP never removes or replaces plate.UnitFrame. plate.TPFrame (and TP's helper frames
-- like HitTestFrame) are anchored to plate itself ("CENTER" to "CENTER", set once in
-- HandlePlateCreated), never to plate.UnitFrame: Blizzard pools its UnitFrames and hands a plate a
-- different instance on every NAME_PLATE_UNIT_ADDED (plate.UnitFrame is nil in between), and the
-- protected hide path below reparents UnitFrame away. Anchoring to plate loses nothing, as
-- NamePlateBaseMixin:AcquireUnitFrame always does UnitFrame:SetAllPoints(plate) (same code on
-- Retail and all Classic clients). TPFrame and plate.UnitFrame are shown as mutual opposites -
-- exactly one of them is visible for a given plate at a time, controlled by
-- ShowBlizzardNameplate/SetNameplateVisibility based on the friendly/enemy "Show Blizzard
-- Nameplates" settings.
--
-- Acquire: NamePlateDriverFrame_AcquireUnitFrame is hooksecurefunc'd onto Blizzard's own
-- NamePlateDriverFrame:AcquireUnitFrame (registered further below), which Blizzard calls whenever
-- it assigns/reuses a UnitFrame instance for a plate. First time for a given unit_frame, this is
-- where we: hook OnShow (see Hide/Show below), and - on Midnight only - add the extra Show-method
-- watchdog. It's also called a second time, manually, from
-- Addon:NAME_PLATE_UNIT_ADDED / ScheduleNameplateRevalidation, to cover the case where
-- plate.UnitFrame was still nil on the first call (Blizzard's own ADDED handler, which sets it,
-- hadn't necessarily run yet) - without that retry, this plate would never get the OnShow/Show
-- hooks attached and its Blizzard nameplate could stay visible for its entire lifetime.
--
-- Hide/Show (SetShownBlizzardPlate, Midnight only - Classic just uses SetShown()): three cases,
-- driven by whether Blizzard's UnitFrame IsProtected() at the moment we need to hide it -
--   * show=true            - undo whichever of the two hide paths below was used: restore the
--                             saved parent/anchor if we reparented it away, Show()+SetAlpha(1).
--   * show=false, protected - reparent away (ClearAllPoints + SetParent(nil)) instead of
--                             Hide()/SetAlpha(0), because Blizzard's own secure code (aggro flash,
--                             fade animations - Arenas/Battlegrounds are in combat almost
--                             continuously) can silently revert either of those on a protected
--                             frame. The original parent is stashed in the weak-keyed
--                             BlizzardPlateOrigParent table so it isn't lost across repeat hides.
--   * show=false, otherwise - plain Hide() (confirmed safe against Plater's own, TWW-era,
--                             unchanged-through-current-Midnight OnRetailNamePlateShow - the taint
--                             restriction has only ever been about IsProtected() frames, not Hide()
--                             itself).
--
-- Watchdogs: Blizzard's own code can re-show its plate after we hid it (aggro flash, pooling,
-- fade animations, ...) without going through any of our code, so two hooks re-assert our
-- decision whenever that happens - both ultimately call SetVisibilityOfBlizzardNameplate, which
-- re-derives the correct show/hide state and calls SetShownBlizzardPlate again:
--   * HookScript(unit_frame, "OnShow", FrameOnShow) - fires on a genuine hidden->shown transition
--     of the frame's own shown-flag. Covers the plain Hide() case above on its own.
--   * hooksecurefunc(unit_frame, "Show", ...) (Midnight only) - fires on every raw call to
--     :Show(), even when the frame's shown-flag never actually toggled. Needed specifically for
--     the reparented/protected case, where the shown-flag stays true the whole time it's "hidden"
--     (only its parent/anchor changed), so OnShow above would never fire there on its own.
--     Since this hooks :Show() itself, SetShownBlizzardPlate's own show=true branch guards its
--     Show() call on IsShown() first - otherwise that call would re-trigger this same hook and
--     recurse forever, the same reentrancy hazard the old SetAlpha-based version guarded with a
--     "locked" flag.
---------------------------------------------------------------------------------------------------------------------

-- GameObjects (fishing bobber, Ring of Transference, ...) have nameplates too, which Blizzard uses for
-- its soft-interact icon. Leave them completely to Blizzard.
local function IgnoreUnitForThreatPlates(unitid)
  return UnitIsUnitTP("player", unitid) or UnitNameplateShowsWidgetsOnly(unitid) or UnitIsGameObject(unitid)
end

local SetShownBlizzardPlate

-- Weak-keyed: the entry disappears on its own once Blizzard releases/GCs the frame.
local BlizzardPlateOrigParent = setmetatable({}, { __mode = "k" })

-- Blizzard UnitFrames (pooled) that already have TP's OnShow/Show hooks installed. Kept outside the
-- frame itself so that no addon-owned key is written onto a (possibly secure) Blizzard frame.
-- Weak-keyed like BlizzardPlateOrigParent.
local HookedUnitFrames = setmetatable({}, { __mode = "k" })

-- The protected-frame branch below (unit_frame:IsProtected()) exists because plain Show()/Hide()/
-- SetShown() can be blocked by frame protection on the modern engine, not just on Midnight - see
-- Addon.HAS_MIDNIGHT_API in Init.lua and the "Use SetAlpha(0/1)..." rule in CLAUDE.md.
if Addon.HAS_MIDNIGHT_API then
  SetShownBlizzardPlate = function(unit_frame, show)
    if show then
      local orig_parent = BlizzardPlateOrigParent[unit_frame]
      if orig_parent then
        unit_frame:SetParent(orig_parent)
        unit_frame:SetAllPoints(orig_parent)
        BlizzardPlateOrigParent[unit_frame] = nil
      end
      -- hooksecurefunc(unit_frame, "Show", ...) below re-triggers on this call too - guard on
      -- IsShown() (already true by the time that hook runs a real Show()) to stop the recursion
      -- after one harmless extra pass instead of looping forever.
      if not unit_frame:IsShown() then
        unit_frame:Show()
      end
      unit_frame:SetAlpha(1)
    elseif unit_frame:IsProtected() then
      if not BlizzardPlateOrigParent[unit_frame] then
        BlizzardPlateOrigParent[unit_frame] = unit_frame:GetParent()
      end
      unit_frame:ClearAllPoints()
      unit_frame:SetParent(nil)
    else
      unit_frame:Hide()
    end
  end
else
  SetShownBlizzardPlate = function(unit_frame, show)
    unit_frame:SetShown(show)
  end
end

local function ShowBlizzardNameplate(plate, show_blizzard_plate)
  -- Sometimes, especially in PvP, plate.UnitFrame can be nil although the nameplate is still active (no NAME_PLATE_UNIT_REMOVED event fired)
  if plate.UnitFrame then
    SetShownBlizzardPlate(plate.UnitFrame, show_blizzard_plate)
  end

  if show_blizzard_plate then
    plate.TPFrame:Hide()
    plate.TPFrame.Active = false
    -- Restore frames used from Blizzard namemplates
    WidgetContainerReset(plate)
    -- Clear the TP-managed hit-test so Blizzard's UnitFrame handles mouse events naturally.
    if Addon.HAS_MIDNIGHT_API and plate:CanChangeHitTestPoints() then
      plate:ClearAllHitTestPoints()
    end
  else
    plate.TPFrame:Show()
    plate.TPFrame.Active = true
  end
end

local function SetNameplateVisibility(plate, unitid)
  -- Interactive objects (GameObjects) do also have nameplates. They never get here, as they are filtered out by
  -- IgnoreUnitForThreatPlates, so we don't mess with the visibility of these nameplates.
  -- We cannot use unit.reaction here as it is not guaranteed that it's update whenever this function is called (see UNIT_FACTION).
  if Addon.GetUnitReactionToPlayer(unitid) > 4 then
    ShowBlizzardNameplate(plate, SettingsShowFriendlyBlizzardNameplates)
  else
    ShowBlizzardNameplate(plate, SettingsShowEnemyBlizzardNameplates)
  end
end

local function ThreatPlatesIsActive(unitid)
  if Addon.GetUnitReactionToPlayer(unitid) > 4 then
    return not SettingsShowFriendlyBlizzardNameplates
  else
    return not SettingsShowEnemyBlizzardNameplates
  end
end

-- Hide ThreatPlates nameplates if Blizzard nameplates should be shown for friendly/enemy units
local function SetVisibilityOfBlizzardNameplate(UnitFrame, unitid)
  -- Not sure if unit.reaction will always be correctly set here, so:
  if Addon.GetUnitReactionToPlayer(unitid) > 4 then
    SetShownBlizzardPlate(UnitFrame, SettingsShowFriendlyBlizzardNameplates)
    --UnitFrame:SetShown(SettingsShowFriendlyBlizzardNameplates)
  else
    SetShownBlizzardPlate(UnitFrame, SettingsShowEnemyBlizzardNameplates)
    --UnitFrame:SetShown(SettingsShowEnemyBlizzardNameplates)
  end
end


local function FrameOnShow(UnitFrame)
  local unitid = UnitFrame.unit
  
  -- Hide nameplates that have not yet an unit added
  if not unitid then 
    -- ? Not sure if Hide() is really needed here or if even TPFrame should also be hidden here ...
    SetShownBlizzardPlate(UnitFrame, false)
    return
  end

  -- Don't show ThreatPlates for ignored units (the player's own nameplate, widget-only nameplates (since Shadowlands))
  if IgnoreUnitForThreatPlates(unitid) then
    if UnitFrame:GetParent().TPFrame then
      UnitFrame:GetParent().TPFrame:Hide()
    end
    return
  end

  SetVisibilityOfBlizzardNameplate(UnitFrame, unitid)
end

-- Frame: self = plate
local function FrameOnUpdate(plate, elapsed)
  -- Skip nameplates not handled by TP: Blizzard default plates (if configured) and the personal nameplate
  local tp_frame = plate.TPFrame
  if not tp_frame.Active or UnitIsUnitTP(plate.UnitFrame.unit or "", "player") then
    return
  end

  --    for i = 1, #PlateOnUpdateQueue do
  --      PlateOnUpdateQueue[i](plate, tp_frame.unit)
  --    end

  --ScalingModule.HideNameplate(tp_frame)
  -- Do this after the hiding stuff, to correctly set the occluded transparency
  TransparencyModule:SetOccludedTransparency(tp_frame)

  WidgetContainerAnchor(tp_frame)
end

-- Frame: self = plate
local function FrameOnHide(plate)
  plate.TPFrame:Hide()
end

---------------------------------------------------------------------------------------------------------------------
-- Nameplate event handling
---------------------------------------------------------------------------------------------------------------------

local function NamePlateDriverFrame_AcquireUnitFrame(_, plate)
  local unit_frame = plate.UnitFrame
  if unit_frame then
    -- Blizzard's own AcquireUnitFrame just re-parented/re-anchored this (possibly pooled and
    -- reused-by-a-different-plate) instance to plate, so any parent we saved for it before is
    -- stale and must not be restored to later - see SetShownBlizzardPlate above.
    BlizzardPlateOrigParent[unit_frame] = nil
  end

  if unit_frame and not unit_frame:IsForbidden() then
    if not HookedUnitFrames[unit_frame] then
      HookedUnitFrames[unit_frame] = true
      unit_frame:HookScript("OnShow", FrameOnShow)

      -- Companion to SetShownBlizzardPlate above - kept on the same condition.
      if Addon.HAS_MIDNIGHT_API then
        hooksecurefunc(unit_frame, "Show", function(self)
          if self:IsForbidden() then return end
          -- Same exclusion as in FrameOnShow, otherwise ignored plates are hidden again on every Show()
          if self.unit and IgnoreUnitForThreatPlates(self.unit) then return end

          SetVisibilityOfBlizzardNameplate(self, self.unit)
        end)
      end
    end
  end
end

-- # Nameplate Hierarchy, Anchoring, and Scaling
local function SetNameplateFrameProperties(tp_frame)
  tp_frame:SetFrameStrata(Addon.db.profile.Appearance.FrameStrata)

  -- plate's own alpha/scale (Blizzard CVars / UI Scale slider) would otherwise multiply
  -- into tp_frame's effective alpha/scale on top of TidyPlates' own logic. Always
  -- neutralize both; "Nameplate Size" (UIScaleChanged) controls the visible size difference
  -- instead, independent of how plate itself behaves on a given client.
  tp_frame:SetIgnoreParentAlpha(true)
  tp_frame:SetIgnoreParentScale(true)
end

local function GetAnchorForThreatPlateFrame(self)
  local visual = self.visual
  if visual.Healthbar:IsShown() then
    return visual.Healthbar, self
  elseif visual.NameText:IsShown() then
    return visual.NameText, self
  else -- this could happen for personal nameplate which is not handled by TP
    return self, self
  end
end

local function GetAnchorForThreatPlateExternal(self)
  local unit_frame = self.Parent.UnitFrame
  if ThreatPlatesIsActive(unit_frame.unit) then
    return GetAnchorForThreatPlateFrame(self)
  else
    return unit_frame, unit_frame
  end
end

-- Size and scale of HitTestFrame for plates shown by TP. HitTestFrame ignores plate's scale and uses the scale of
-- tp_frame instead, so the clickable area follows TP's own scaling (target/mouseover/threat scale, animations) and
-- the healthbar size of the active style (custom styles). Called on every tp_frame:SetScale (hook in
-- HandlePlateCreated), which also covers style changes, as UpdateNameplateStyle calls ScalingModule.UpdateStyle.
-- Resizing the bound HitTestFrame also works in combat (see "Hit-test (clickable) area" in CLAUDE.md).
-- No layout queries here (GetSize, GetEffectiveScale, ...): this runs on every frame of a scale animation, and
-- querying the layout mid-frame made the client re-evaluate the clickable area and fire UPDATE_MOUSEOVER_UNIT, so
-- moused-over plates kept growing and shrinking (verified in-game). plate's metrics are cached by
-- ApplyPlateHitTest, and the new scale is passed by the SetScale hook.
local function UpdateHitTestFrameSize(tp_frame, new_scale)
  local hit_test_frame = tp_frame.HitTestFrame
  if not hit_test_frame.FollowsTPFrame then return end

  local db_frame = Addon.db.profile.settings.frame
  local unit = tp_frame.unit
  local is_friendly = unit.reaction == "FRIENDLY"

  -- With "Healthbar Sync", derive the size from the active style's healthbar (Blizzard's formula, see
  -- Addon.SetBaseNamePlateSize). Headline View and plates without healthbar keep the configured size.
  local style = tp_frame.style
  local style_healthbar = db_frame.SyncWithHealthbar and tp_frame.PlateStyle == "HealthbarMode" and style and
    style.healthbar and style.healthbar[unit.reaction]

  local width, height
  if style_healthbar then
    width, height = style_healthbar.width + 20, style_healthbar.height * 2
  elseif is_friendly then
    width, height = db_frame.widthFriend, db_frame.heightFriend
  else
    width, height = db_frame.width, db_frame.height
  end

  -- Don't let the clickable area grow while the plate is moused over: the mouseover scale would make it cover
  -- overlapping plates, which then get the mouseover instead, scale down again, and so on (flickering, verified
  -- in-game). Shrinking is fine. Target/threat scales are applied as usual, as they don't depend on the mouse.
  local scale = new_scale or tp_frame:GetScale()
  if unit.isMouseover and hit_test_frame.CurrentScale then
    scale = math.min(scale, hit_test_frame.CurrentScale)
  end
  hit_test_frame.CurrentScale = scale

  -- Only touch the bound frame if something actually changed: every SetScale/SetSize on it can make the client
  -- re-evaluate the clickable area (and fire UPDATE_MOUSEOVER_UNIT), and this runs on every animation frame.
  if hit_test_frame.AppliedScale ~= scale then
    hit_test_frame.AppliedScale = scale
    hit_test_frame:SetIgnoreParentScale(true)
    hit_test_frame:SetScale(scale)
  end

  -- Blizzard clamps the clickable area to plate's bounds anyway, so clamp HitTestFrame as well. Then it (and the
  -- clickable area configuration mode, which shows HitTestFrame) matches the area that is actually clickable.
  -- plate's size is converted into HitTestFrame's coordinate space. HitTestFrame ignores its parent's scale, so its
  -- effective scale is its own scale. plate's metrics are nil if they were secret (no clamping then).
  local plate_width, plate_height, plate_scale = hit_test_frame.PlateWidth, hit_test_frame.PlateHeight, hit_test_frame.PlateScale
  if plate_width and scale > 0 then
    local factor = plate_scale / scale
    width = math.min(width, plate_width * factor)
    height = math.min(height, plate_height * factor)
  end

  if hit_test_frame.CurrentWidth ~= width or hit_test_frame.CurrentHeight ~= height then
    hit_test_frame.CurrentWidth, hit_test_frame.CurrentHeight = width, height
    hit_test_frame:SetSize(width, height)
  end
end

local	function HandlePlateCreated(plate)
  local tp_frame = _G.CreateFrame("Frame",  "ThreatPlatesFrame" .. GetNameForNameplate(plate), plate, BackdropTemplate)
  tp_frame:EnableMouse(false)
  -- Nameplates have consecutive frame levels, but the elements of a Threat Plate span several levels.
  -- Flattening renders the plate as one layer, so that elements of different plates cannot interleave.
  tp_frame:SetFlattensRenderLayers(true)

  tp_frame.Parent = plate
  plate.TPFrame = tp_frame

  -- # Nameplate Hierarchy, Anchoring, and Scaling
  -- Anchor to plate itself, once: plate.UnitFrame is pooled (a different instance on every
  -- NAME_PLATE_UNIT_ADDED, nil in between) and may be reparented away by SetShownBlizzardPlate,
  -- while Blizzard's AcquireUnitFrame always does UnitFrame:SetAllPoints(plate), so both centers
  -- are identical anyway. See "Anchoring" in the comment block above IgnoreUnitForThreatPlates.
  tp_frame:SetPoint("CENTER", plate, "CENTER")

  -- # Nameplate Hierarchy, Anchoring, and Scaling
  -- Parent must be plate (not tp_frame) so that HitTestFrame does not inherit tp_frame's scale.
  -- Anchor must also target plate (not tp_frame) to avoid cross-hierarchy layout
  -- recalculations when tp_frame:SetScale() is called (e.g. during mouseover scale animation).
  tp_frame.HitTestFrame = _G.CreateFrame("Frame", nil, plate)
  tp_frame.HitTestFrame:Hide()
  -- Keep the clickable area of TP plates in sync with tp_frame's scale (see UpdateHitTestFrameSize)
  hooksecurefunc(tp_frame, "SetScale", UpdateHitTestFrameSize)

  -- # Nameplate Hierarchy, Anchoring, and Scaling
  -- Frame whose bounds Blizzard uses for stacking (overlap avoidance) of this plate, see
  -- ApplyPlateStackingBounds. Same parent/anchor reasoning as HitTestFrame. plate:SetStackingBoundsFrame
  -- is a real method on all current clients (Retail, "WoW Forever", Classic); the check is a safeguard.
  -- Unlike HitTestFrame, this frame must be shown and have a (fully transparent) texture: without
  -- one, Blizzard stops stacking the plate at all (Plater and Platynator use the same transparent
  -- texture for their stacking frames).
  if plate.SetStackingBoundsFrame then
    local stacking_frame = _G.CreateFrame("Frame", nil, plate)
    local texture = stacking_frame:CreateTexture()
    texture:SetColorTexture(0, 0, 0, 0)
    texture:SetAllPoints(stacking_frame)
    tp_frame.StackingBoundsFrame = stacking_frame
  end

  SetNameplateFrameProperties(tp_frame)
  -- Size is set in Styles.lua

  -- ! Can be used by other addons (e.g., BigDebuffs) to get the correct anchor for its content
  tp_frame.GetAnchor = GetAnchorForThreatPlateExternal
  
  -- plate.Background = _G.CreateFrame("Frame", nil, plate, BackdropTemplate)
  -- plate.Background:EnableMouse(false)
  -- plate.Background:SetBackdrop({
  --   bgFile = Addon.PATH_ARTWORK .. "TP_WhiteSquare.tga",
  --   edgeFile = Addon.PATH_ARTWORK .. "TP_WhiteSquare.tga",
  --   edgeSize = 2,
  --   insets = { left = 0, right = 0, top = 0, bottom = 0 },
  -- })
  -- plate.Background:SetBackdropColor(0,0,0,.3)
  -- plate.Background:SetBackdropBorderColor(0, 0, 0, 0.8)
  -- plate.Background:Show()
  
  tp_frame.visual = {}
  tp_frame.style = {}
  tp_frame.unit = {}
  tp_frame.RevalidationTimers = {}

  local textframe = _G.CreateFrame("Frame", nil, tp_frame)
  textframe:SetAllPoints()
  tp_frame.visual.textframe = textframe

  -- Create graphical elements and widgets
  ElementsPlateCreated(tp_frame)
  Widgets:OnPlateCreated(tp_frame)
end

-- Without a stacking bounds frame, Blizzard stacks a plate by its hit-test (clickable) area, as set
-- by NamePlateUnitFrameMixin:UpdateHitTestArea (verified in-game: anchoring the stacking frame like
-- this restores Blizzard's native spacing; the nameplateOverlapH/V CVars scale it on top).
-- Anchors frame to that area of Blizzard's UnitFrame. Returns false if not possible, and as second
-- value whether the plate is in "only name" mode (nameplateShowOnlyNameForFriendlyPlayerUnits): there
-- Blizzard clears its hit-test area, but still stacks the plates, only tighter (verified in-game) -
-- approximated by the name's bounds.
local function AnchorToBlizzardHitTestArea(frame, unit_frame)
  local healthbar = unit_frame and unit_frame.HealthBarsContainer and unit_frame.HealthBarsContainer.healthBar
  if not healthbar then return false end

  frame:ClearAllPoints()
  -- Only where Blizzard actually clears the hit-test area in "only name" mode (UpdateHitTestArea, Retail).
  -- Classic sets the same hit-test area in ApplyFrameOptions and keeps it in "only name" mode.
  if unit_frame.name and unit_frame.UpdateHitTestArea and unit_frame:IsShowOnlyName() then
    frame:SetAllPoints(unit_frame.name)
    return true, true
  end

  local setup_options = _G.NamePlateSetupOptions
  local offset_y = ((setup_options and setup_options.healthBarHeight) or 0) / 2

  -- Name inside the healthbar (nameplate styles Modern and Block): the hit-test area is the healthbar only. The UI
  -- source (2026-08) still checks unitNameInsideHealthBar, which is never set; the client evidently uses
  -- unitNameAnchorStyle (verified in-game with style Block: Blizzard's area extends slightly beyond the healthbar).
  local name_inside_healthbar = setup_options and (setup_options.unitNameInsideHealthBar or
    (_G.NamePlateConstants and _G.NamePlateConstants.NAME_ANCHOR_STYLES and
     setup_options.unitNameAnchorStyle == _G.NamePlateConstants.NAME_ANCHOR_STYLES.InsideHealthBar))

  frame:SetPoint("BOTTOMRIGHT", healthbar, "BOTTOMRIGHT", 10, -offset_y)
  if name_inside_healthbar or not unit_frame.name then
    frame:SetPoint("TOPLEFT", healthbar, "TOPLEFT", -10, offset_y)
  else
    frame:SetPoint("TOPLEFT", unit_frame.name, "TOPLEFT", -14, 0)
  end
  return true, false
end

-- Size of Blizzard's hit-test area, measured on the (hidden) UnitFrame of a TP plate. Cached, as it
-- cannot be measured while the UnitFrame is reparented away (see SetShownBlizzardPlate).
local BlizzardHitTestAreaWidth, BlizzardHitTestAreaHeight

-- Sets the frame Blizzard uses as this plate's bounds for stacking (overlap avoidance), so that the
-- spacing matches Blizzard's own plates: plates shown by Blizzard use Blizzard's hit-test area
-- directly; TP plates use the size of that area, centered on plate (measured, not anchored, as the
-- hidden UnitFrame of a TP plate may be reparented away). The nameplateOverlapH/V CVars still scale
-- the spacing on top, for both. Size reads are allowed although nameplate frames are restricted
-- regions (see CLAUDE.md). Unlike the hit-test API, SetStackingBoundsFrame is not gated by
-- CanChangeHitTestPoints.
local function ApplyPlateStackingBounds(tp_frame)
  local frame = tp_frame.StackingBoundsFrame
  if not frame then return end

  local plate = tp_frame.Parent
  local anchored, only_name = AnchorToBlizzardHitTestArea(frame, plate.UnitFrame)

  if tp_frame.Active then
    -- TP plates always show a healthbar, so never take the size from an "only name" UnitFrame.
    -- In restricted contexts (e.g. in instances), sizes of nameplate frames are secret values.
    if anchored and not only_name then
      local ok, width, height = pcall(frame.GetSize, frame)
      if ok and not IsSecretValueTP(width) and not IsSecretValueTP(height) and width > 0 and height > 0 then
        BlizzardHitTestAreaWidth, BlizzardHitTestAreaHeight = width, height
      end
    end

    frame:ClearAllPoints()
    if BlizzardHitTestAreaWidth then
      frame:SetSize(BlizzardHitTestAreaWidth, BlizzardHitTestAreaHeight)
      frame:SetPoint("CENTER", plate, "CENTER")
    else
      -- Not measured yet (only until the first measurable TP plate)
      frame:SetAllPoints(plate)
    end
  elseif not anchored then
    frame:ClearAllPoints()
    frame:SetAllPoints(plate)
  end

  plate:SetStackingBoundsFrame(frame)
end

-- Applies the C++ hit-test link for a nameplate plate (and, sharing the same call sites, the
-- stacking bounds - see ApplyPlateStackingBounds).
-- Click-through (NamePlateFriendlyClickThrough/NamePlateEnemyClickThrough) is decided by the
-- unit's reaction alone, so it applies the same whether TP or Blizzard's own plate is currently
-- shown for this unit (Active toggles only which frame's bounds the non-click-through case uses).
-- Guard: CanChangeHitTestPoints skips in restricted C++ contexts.
local function ApplyPlateHitTest(tp_frame)
  local plate = tp_frame.Parent

  ApplyPlateStackingBounds(tp_frame)

  if not plate:CanChangeHitTestPoints() then return end

  local db = Addon.db.profile
  local is_friendly = Addon.GetUnitReactionToPlayer(tp_frame.unit.unitid) > 4
  local is_click_through = (is_friendly and db.NamePlateFriendlyClickThrough) or (not is_friendly and db.NamePlateEnemyClickThrough)

  if is_click_through then
    plate:ClearAllHitTestPoints()
  elseif not tp_frame.Active then
    -- Plate shown by Blizzard: TP must re-bind the hit-test, as the pooled plate may still be bound to TP's
    -- HitTestFrame from a previous unit. Re-create Blizzard's own clickable area (UpdateHitTestArea) instead of the
    -- whole plate: none in "only name" mode, otherwise the same area that Blizzard's stacking uses.
    -- plate.UnitFrame can be nil (released without NAME_PLATE_UNIT_REMOVED, see ShowBlizzardNameplate).
    -- Use plate's scale again (TP plates use tp_frame's scale), as Blizzard's offsets are relative to it.
    local hit_test_frame = tp_frame.HitTestFrame
    hit_test_frame.FollowsTPFrame = false
    hit_test_frame.AppliedScale, hit_test_frame.CurrentWidth, hit_test_frame.CurrentHeight = nil, nil, nil
    hit_test_frame:SetIgnoreParentScale(false)
    hit_test_frame:SetScale(1)
    local anchored, only_name = AnchorToBlizzardHitTestArea(hit_test_frame, plate.UnitFrame)
    if not anchored or only_name then
      plate:ClearAllHitTestPoints()
    else
      plate:SetAllHitTestPoints(tp_frame.HitTestFrame)
    end
  else
    local hit_test_frame = tp_frame.HitTestFrame
    hit_test_frame.FollowsTPFrame = true

    -- Cache plate's metrics for UpdateHitTestFrameSize (no layout queries there). Sizes and scales of nameplate
    -- frames can be secret in restricted contexts; don't clamp then.
    local plate_width, plate_height = plate:GetSize()
    local plate_scale = plate:GetEffectiveScale()
    if not IsSecretValueTP(plate_width) and not IsSecretValueTP(plate_height) and not IsSecretValueTP(plate_scale) and
       plate_width > 0 and plate_height > 0 then
      hit_test_frame.PlateWidth, hit_test_frame.PlateHeight, hit_test_frame.PlateScale = plate_width, plate_height, plate_scale
    else
      hit_test_frame.PlateWidth, hit_test_frame.PlateHeight, hit_test_frame.PlateScale = nil, nil, nil
    end

    hit_test_frame:ClearAllPoints()
    UpdateHitTestFrameSize(tp_frame)
    -- Anchor to plate (HitTestFrame's parent) rather than tp_frame or the pooled plate.UnitFrame.
    -- A cross-hierarchy anchor to a scaled frame (tp_frame, mouseover scaling) makes WoW re-evaluate
    -- HitTestFrame's layout bounds during each SetScale call, which made SetAllHitTestPoints briefly read
    -- incorrect bounds and fire UPDATE_MOUSEOVER_UNIT. HitTestFrame's own scale follows tp_frame instead.
    hit_test_frame:SetPoint("CENTER", plate, "CENTER")
    plate:SetAllHitTestPoints(tp_frame.HitTestFrame)
  end
end

-- Re-applies hit-test (incl. click-through) and stacking bounds of all plates with a unit, incl. plates shown by
-- Blizzard (PlatesByUnit, unlike GetActiveThreatPlates). Used after CVar changes that make Blizzard re-run its own
-- UpdateHitTestArea (e.g. "only name" mode, nameplate style), which overrides TP's hit-test - e.g. a cleared one for
-- click-through. The hit-test part is skipped in combat (CanChangeHitTestPoints), the stacking part is not.
function Addon.UpdateHitTestAndStackingOfAllPlates()
  for _, tp_frame in pairs(PlatesByUnit) do
    ApplyPlateHitTest(tp_frame)
  end
end

-- Updates the click-through state for all active TP plates.
-- Per-plate C++ hit-test API. Re-binding is blocked for tainted code in combat (plate:CanChangeHitTestPoints()
-- is false except on the NAME_PLATE_UNIT_ADDED tick), so ApplyPlateHitTest silently skips plates in combat; a
-- bound HitTestFrame can still be resized in combat (see "Hit-test (clickable) area" in CLAUDE.md).
function Addon.SetNamePlateClickThrough()
  for unitid, tp_frame in Addon:GetActiveThreatPlates() do
    ApplyPlateHitTest(tp_frame)
  end
end

-- Plates are reused for other units, so only remove the entry if it still belongs to this plate.
local function RemovePlateByGUID(plate, guid)
  if guid and not IsSecretValueTP(guid) and PlatesByGUID[guid] == plate then
    PlatesByGUID[guid] = nil
  end
end

-- Re-reads unit data from WoW APIs: name/class/level/reaction/GUID/cast-state, plate bookkeeping,
-- threat. Skippable by callers that only need to re-derive presentation from data that hasn't
-- actually changed (local settings/profile changes, not server-side unit events).
local function RefreshUnitData(tp_frame, plate, unitid)
  local unit = tp_frame.unit

  -- The unit can change without NAME_PLATE_UNIT_REMOVED being fired before (see ScheduleNameplateRevalidation)
  RemovePlateByGUID(plate, unit.guid)

  -- Initialize unit data for which there are no events when players enters world or that
  -- do not change over the nameplate lifetime
  SetUnitAttributes(unit, unitid)
  PlatesByUnit[unitid] = tp_frame
  local guid = unit.guid
  if guid and not IsSecretValueTP(guid) then
    PlatesByGUID[guid] = plate
  end

  ThreatModule.SetUnitAttribute(unit)
end

-- Applies presentation (visibility, style, widgets, castbar) computed from currently-known unit
-- data. No fresh API reads of its own.
local function RefreshPlatePresentation(tp_frame, plate, unitid)
  SetNameplateVisibility(plate, unitid)

  SetNamePlateSimplified(unitid, false)
  ApplyPlateHitTest(tp_frame)

  WidgetContainerAcquire(plate)
  -- Initialized nameplate style based on unit added
  -- ColorModule/TransparencyModule/ScalingModule are called in StyleModule.PlateUnitAdded
  StyleModule.PlateUnitAdded(tp_frame)
  -- Note: StyleModule.PlateUnitAdded already triggers ElementsUpdateStyle, which for some elements
  -- (e.g. ThreatGlow) re-derives the same state that ElementsPlateUnitAdded sets up here, causing a
  -- harmless double update for those elements on every NAME_PLATE_UNIT_ADDED.
  ElementsPlateUnitAdded(tp_frame)

  -- Check to see if there's a spell being cast.
  -- Call this after the plate is shown as OnStartCasting checks if the plate is shown; if not, the castbar is hidden and nothing is updated.
  RefreshCastbar(tp_frame, unitid)
end

-- A (soft) target's nameplate can be removed and added again while it stays the target. Without updating
-- the references here, PlayerTargetChanged fires TargetLost for a stale (recycled) frame, and the
-- re-added nameplate keeps its target scale, transparency, and color.
local function UpdateTargetMetaUnitReferences(tp_frame, unitid)
  for i = 1, #TARGET_META_UNITS do
    local meta_unitid = TARGET_META_UNITS[i]
    if unitid and UnitIsUnitTP(meta_unitid, unitid) then
      PlatesByMetaUnit[meta_unitid] = tp_frame
    elseif PlatesByMetaUnit[meta_unitid] == tp_frame then
      PlatesByMetaUnit[meta_unitid] = nil
    end
  end
end

local function HandlePlateUnitAdded(plate, unitid)
  local tp_frame = plate.TPFrame
  RefreshUnitData(tp_frame, plate, unitid)
  UpdateTargetMetaUnitReferences(tp_frame, unitid)
  RefreshPlatePresentation(tp_frame, plate, unitid)
end

-- This information was extracted from other nameplate addons:
-- WoW can signal a nameplate unit change (UNIT_FACTION, UNIT_FLAGS) or even fire
-- NAME_PLATE_UNIT_ADDED again for the same unit token before the client's unit data (name,
-- health, GUID) for that token has actually caught up with the server. Re-reading immediately
-- can still return the previous occupant's stale data, so re-apply once more after a short
-- delay. Guarded against the plate having legitimately moved on (proper REMOVED/ADDED) in the
-- meantime.
-- At most one pending timer per plate and slot: the next-frame revalidation (UNIT_FACTION/UNIT_FLAGS)
-- and the delayed one (double NAME_PLATE_UNIT_ADDED) serve different purposes and must not replace
-- each other. A request for the same unit while a timer is pending is dropped (e.g. UNIT_FACTION
-- firing for every visible unit at PLAYER_ENTERING_WORLD, or UNIT_FACTION + UNIT_FLAGS bursts); a
-- request for a different unit replaces the pending one. Pending timers are cancelled in
-- NAME_PLATE_UNIT_REMOVED (CancelNameplateRevalidation).
local function ScheduleNameplateRevalidation(plate, unitid, delay)
  delay = delay or 0

  local tp_frame = plate.TPFrame
  local timers = tp_frame.RevalidationTimers
  local slot = (delay > 0 and "delayed") or "immediate"

  local pending_timer = timers[slot]
  if pending_timer and not pending_timer:IsCancelled() then
    if pending_timer.unitid == unitid then return end
    pending_timer:Cancel()
  end

  -- C_Timer.NewTimer passes the timer itself to the callback (verified in-game)
  local timer = C_Timer.NewTimer(delay, function(self)
    if timers[slot] ~= self then return end
    timers[slot] = nil

    if PlatesByUnit[unitid] == tp_frame and tp_frame.unit.unitid == unitid then
      HandlePlateUnitAdded(plate, unitid)
      NamePlateDriverFrame_AcquireUnitFrame(nil, plate)
    end
  end)
  timer.unitid = unitid
  timers[slot] = timer
end

local function CancelNameplateRevalidation(tp_frame)
  local timers = tp_frame.RevalidationTimers
  if timers.immediate then
    timers.immediate:Cancel()
    timers.immediate = nil
  end
  if timers.delayed then
    timers.delayed:Cancel()
    timers.delayed = nil
  end
end

--------------------------------------------------------------------------------------------------------------
-- Misc. Utility
--------------------------------------------------------------------------------------------------------------

-- Blizzard default nameplates always have the same size, no matter what the UI scale actually is
function Addon:UIScaleChanged()
  local db = Addon.db.profile.Scale
  if db.IgnoreUIScale then
    self.UIScale = 1
  else
    self.UIScale = UIParent:GetEffectiveScale()

    if db.PixelPerfectUI then
      local physicalScreenHeight = select(2, GetPhysicalScreenSize())
      self.UIScale = 768.0 / physicalScreenHeight
    end
  end

  -- "Normal" reproduces what UI_PARENT parenting always gave (UIParent's effective scale
  -- is the UI Scale slider value everywhere), now that plate's own scale is always
  -- neutralized regardless of what plate itself does.
  if Addon.db.profile.Appearance.NameplateSize == "NORMAL" then
    self.UIScale = self.UIScale * UIParent:GetEffectiveScale()
  end

  -- The client rounds font sizes to whole pixels. This (invisible) change avoids scales where a font size is exactly
  -- between two pixels (e.g., 12 at 1440p), as the PixelRounding module must know in which direction it is rounded.
  self.UIScale = self.UIScale * 1.0005
end

local ConfigModePlate

function Addon:ConfigClickableArea(toggle_show)
  if toggle_show then
    if ConfigModePlate then
      local tp_frame = ConfigModePlate.TPFrame

      tp_frame.Background:Hide()
      tp_frame.Background = nil
      tp_frame:SetScript('OnHide', nil)

      ConfigModePlate = nil
    else
      ConfigModePlate = GetNamePlateForUnit("target")
      if ConfigModePlate then
        local tp_frame = ConfigModePlate.TPFrame

        -- Draw background to show for clickable area
        tp_frame.Background = _G.CreateFrame("Frame", nil, ConfigModePlate, BackdropTemplate)
        tp_frame.Background:SetBackdrop({
          bgFile = Addon.PATH_ARTWORK .. "TP_WhiteSquare.tga",
          edgeFile = Addon.PATH_ARTWORK .. "TP_WhiteSquare.tga",
          edgeSize = 2,
          insets = { left = 0, right = 0, top = 0, bottom = 0 },
        })
        tp_frame.Background:SetBackdropColor(0,0,0,.3)
        tp_frame.Background:SetBackdropBorderColor(0, 0, 0, 0.8)
        tp_frame.Background:ClearAllPoints()
        tp_frame.Background:SetAllPoints(ConfigModePlate.TPFrame.HitTestFrame)

        tp_frame.Background:Show()

        -- remove the config background if the nameplate is hidden to prevent it
        -- from being shown again when the nameplate is reused at a later date
        tp_frame:HookScript("OnHide", function(self)
          self.Background:Hide()
          self.Background = nil
          self:SetScript("OnHide", nil)
          ConfigModePlate = nil
        end)
      else
        Addon.Logging.Warning(L["Please select a target unit to enable configuration mode."])
      end
    end
  elseif ConfigModePlate then
    local background = ConfigModePlate.TPFrame.Background
    background:ClearAllPoints()
    background:SetAllPoints(ConfigModePlate.TPFrame.HitTestFrame)
  end
end

--------------------------------------------------------------------------------------------------------------
-- External Commands: Allows widgets and themes to request updates to the plates.
-- Useful to make a theme respond to externally-captured data (such as the combat log)
--------------------------------------------------------------------------------------------------------------

function Addon:UpdateSettings()
  --wipe(PlateOnUpdateQueue)

  Addon.Localization.UpdateSettings()
  Addon.Font.UpdateSettings()
  Addon.Icon.UpdateSettings()
  Addon.PixelRounding.UpdateSettings()
  Addon.Threat.UpdateSettings()
  Addon.Transparency.UpdateSettings()
  Addon.Scaling.UpdateSettings()
  Addon.Animation.UpdateSettings()
  Addon.Color.UpdateSettings()
  ElementsUpdateSettings()

  -- Also update the nameplate size (incl. frame width/height) as the clickable area must be adjusted
  Addon.ExecuteAfterCombatEnds(function() Addon:SetBaseNamePlateSize() end, L["Unable to change a setting while in combat."])

  local db = Addon.db.profile

  SettingsShowFriendlyBlizzardNameplates = db.ShowFriendlyBlizzardNameplates
  SettingsShowEnemyBlizzardNameplates = db.ShowEnemyBlizzardNameplates
  SettingsShowSurname = Addon.WOW_FEATURE_REGIONAL_SURNAMES and db.Name.HealthbarMode.ShowSurname

  TargetStyleForEnemy = db.targetWidget.SoftTarget.TargetStyleForEnemy
  TargetStyleForFriend = db.targetWidget.SoftTarget.TargetStyleForFriend
  TargetStyleForInteract = db.targetWidget.SoftTarget.TargetStyleForInteract
  
  -- ! Addon.UnitIsTarget must be used as Addon.UnitIsTarget, storing it in a file-local variable does not work
  -- ! as the value/reference might be change here after making it file-local!
  if TargetStyleForEnemy or TargetStyleForFriend or TargetStyleForInteract then
    Addon.TargetUnitExists = SoftTargetExists
    Addon.UnitIsTarget = UnitIsSoftTarget
  else
    Addon.TargetUnitExists = function() return UnitExists("target") end
    Addon.UnitIsTarget = function(unitid) return UnitIsUnitTP("target", unitid) end
  end
  -- Soft targets may count as target now (or no longer)
  TargetUnitExisted = Addon.TargetUnitExists() and true or false

  ShowInterruptSource = db.settings.castnostop.ShowInterruptSource
  if ShowInterruptSource then
    RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
  else
    UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
  end

  ShowCastBars = db.settings.castbar.show or db.settings.castbar.ShowInHeadlineView
  
  -- Addon:ACTIVE_TALENT_GROUP_CHANGED is only defined from Mists onward (it uses
  -- GetSpecialization, see below), same guard as the equivalent call in PLAYER_LOGIN.
  if Addon.ExpansionIsAtLeastMists then
    self:ACTIVE_TALENT_GROUP_CHANGED() -- to update the player's role
  end
end

function Addon:UpdatePlatesVisible()
  -- No need to update only active nameplates, as this is only done when settings are changed, so performance is
  -- not really an issue.
  for unitid, tp_frame in pairs(PlatesByUnit) do
    -- Name text depends on both unit data (UnitName) and settings (ShowTitle/ShowRealm/ShowSurname), unlike
    -- most other presentation state, so it must be re-derived here too, not just re-rendered from the
    -- unchanged unit.name RefreshPlatePresentation would otherwise redraw.
    SetUnitAttributeName(tp_frame.unit, unitid)
    RefreshPlatePresentation(tp_frame, tp_frame.Parent, unitid)
  end
end

function Addon:UpdateFramePropertiesOfPlatesCreated()
  for _, tp_frame in pairs(self.PlatesCreated) do
    SetNameplateFrameProperties(tp_frame)
  end
end

function Addon:PublishToEachPlate(event)
  -- ? Check for Active not necessary, but should prevent unnecessary updates to Blizzard default plates
  for _, tp_frame in Addon:GetActiveThreatPlates() do
    PublishEvent(event, tp_frame)
  end
end

function Addon:ForceUpdate()
  Addon:UpdateSettings()
  Addon:UpdatePlatesVisible()
end

function Addon:ForceUpdateOnNameplate(tp_frame)
  RefreshPlatePresentation(tp_frame, tp_frame.Parent, tp_frame.unit.unitid)
end

--------------------------------------------------------------------------------------------------------------
-- WoW Event Handling: helper functions
--------------------------------------------------------------------------------------------------------------

local TaskQueueOoC = {}

function Addon.ExecuteAfterCombatEnds(func, msg)
  if InCombatLockdown() then
    if msg then
      Addon.Logging.Warning(msg .. L[" The change will be applied after you leave combat."])
    end
    TaskQueueOoC[#TaskQueueOoC + 1] = func
  else
    func()
  end
end

function Addon.ExecuteOnlyOoC(func)
  if InCombatLockdown() then
    Addon.Logging.Error(L["Unable to change this setting while in combat."])
  else
    func()
  end
end

--------------------------------------------------------------------------------------------------------------
-- WoW Event Handling: Event handling functions
--------------------------------------------------------------------------------------------------------------

function Addon:PLAYER_LOGIN(...)
  -- Fix for Blizzard default plates being shown at random times
  -- Works now in all WoW versions
  if NamePlateDriverFrame and NamePlateDriverFrame.AcquireUnitFrame then
    hooksecurefunc(NamePlateDriverFrame, "AcquireUnitFrame", NamePlateDriverFrame_AcquireUnitFrame)
  end

  -- Initialize the player role here: GetSpecialization() returns nil/0 during OnInitialize
  -- and ACTIVE_TALENT_GROUP_CHANGED does not reliably fire on initial login in modern WoW.
  if Addon.ExpansionIsAtLeastMists then
    self:ACTIVE_TALENT_GROUP_CHANGED()
  end
end

local PVE_INSTANCE_TYPES = {
  --none = false,
  --pvp = false,
  --arena = false,
  party = true,
  raid = true,
  scenario = true,
}

local PVP_INSTANCE_TYPES = {
  --none = false,
  pvp = true,
  arena = true,
  --party = false,
  --raid = false,
  --scenario = false,
}

local function SetFriendlyNameplatesShown(value)
  CVars:Set("nameplateShowFriendlyPlayers", value)
  CVars:Set("nameplateShowFriendlyNpcs", value)
end

local function RestoreFriendlyNameplatesShown()
  CVars:RestoreFromProfile("nameplateShowFriendlyPlayers")
  CVars:RestoreFromProfile("nameplateShowFriendlyNpcs")
end

-- Unit types whose CVars are changed by the automation for friendly nameplates (in combat, in instances)
local FRIENDLY_AUTOMATION_UNIT_TYPES = { FriendlyPlayer = true, FriendlyNPC = true }

local function CombatAutomationForFriendlyUnitsIsEnabled()
  local db = Addon.db.profile.Automation
  -- Dont't use automation for friendly nameplates if in an instance and Hide Friendly Nameplates is enabled
  return db.FriendlyUnits ~= "NONE" and not (Addon.IsInInstance and db.HideFriendlyUnitsInInstances)
end

-- Returns true if the combat automation currently hides friendly nameplates
local function FriendlyNameplatesAreHiddenByCombatAutomation()
  if not CombatAutomationForFriendlyUnitsIsEnabled() then return false end

  local friendly_units = Addon.db.profile.Automation.FriendlyUnits
  -- Addon.PlayerIsInCombat is already updated when PLAYER_REGEN_ENABLED/DISABLED change the CVars (and with that
  -- fire CVAR_UPDATE), InCombatLockdown() is still false in PLAYER_REGEN_DISABLED. InCombatLockdown() covers logging
  -- in or reloading the UI in combat.
  local in_combat = Addon.PlayerIsInCombat or InCombatLockdown()
  return (friendly_units == "SHOW_COMBAT" and not in_combat) or (friendly_units == "HIDE_COMBAT" and in_combat)
end

-- Returns true if the CVar of the unit type is currently set by the combat automation, i.e., if it may differ from
-- the player's setting. Changes of this setting are applied when the automation shows the nameplates again.
function Addon.UnitVisibilityIsControlledByCombatAutomation(unit_type)
  return FRIENDLY_AUTOMATION_UNIT_TYPES[unit_type] and FriendlyNameplatesAreHiddenByCombatAutomation()
end

-- Same as SetFriendlyNameplatesShown, but sets the CVar(s) directly, bypassing the combat-protection queue in
-- CVars:Set. Used exactly at the PLAYER_REGEN_ENABLED/DISABLED combat boundary, where the change is safe to
-- apply immediately.
-- When showing friendly nameplates, only those enabled in the visibility settings are shown (e.g., no friendly NPCs
-- if the player disabled them), unless friendly nameplates should always be shown in instances.
local function RawSetFriendlyNameplatesShown(show)
  local visibility = Addon.db.profile.Visibility
  local show_all = Addon.IsInPvEInstance and Addon.db.profile.Automation.ShowFriendlyUnitsInInstances

  for unit_type in pairs(FRIENDLY_AUTOMATION_UNIT_TYPES) do
    local unit_visibility = visibility[unit_type]
    local value = show and (show_all or unit_visibility.Show)
    _G.SetCVar(unit_visibility.CVar, (value and 1) or 0)
  end
end

-- Takes over the visibility CVars (all or only cvar_name) into the visibility settings, as they can be changed without
-- Threat Plates (e.g., with Blizzard's settings, key bindings or other addons). CVars set by an automation are skipped
-- as they do not reflect the player's setting then.
function Addon.SyncUnitVisibilityWithCVars(cvar_name)
  local db = Addon.db.profile
  local _, instance_type = IsInInstance()
  local controlled_by_instance_automation = PVE_INSTANCE_TYPES[instance_type] and
    (db.Automation.ShowFriendlyUnitsInInstances or db.Automation.HideFriendlyUnitsInInstances)

  for unit_type in pairs(Addon.DEFAULT_SETTINGS.profile.Visibility) do
    local unit_visibility = db.Visibility[unit_type]
    if type(unit_visibility) == "table" and unit_visibility.CVar and (cvar_name == nil or unit_visibility.CVar == cvar_name) and
       CVars:IsAvailable(unit_visibility.CVar) and
       not (FRIENDLY_AUTOMATION_UNIT_TYPES[unit_type] and controlled_by_instance_automation) and
       not Addon.UnitVisibilityIsControlledByCombatAutomation(unit_type) then
      unit_visibility.Show = CVars:GetAsBool(unit_visibility.CVar)
    end
  end
end

do
  local visibility_cvars = {}
  for _, unit_visibility in pairs(Addon.DEFAULT_SETTINGS.profile.Visibility) do
    if type(unit_visibility) == "table" and unit_visibility.CVar then
      visibility_cvars[#visibility_cvars + 1] = unit_visibility.CVar
    end
  end

  -- Once WoW has loaded the saved CVar values (called without arguments) and after every change of one of these CVars
  CVars:RegisterCVarChangedHandler(visibility_cvars, function(cvar_name)
    Addon.SyncUnitVisibilityWithCVars(cvar_name)
  end)
end

-- Fired when the player enters the world, reloads the UI, enters/leaves an instance or battleground, or respawns at a graveyard.
-- Also fires any other time the player sees a loading screen
function Addon:PLAYER_ENTERING_WORLD(initialLogin, reloadingUI)
  -- This code must be executed every time the player enters a instance (dungeon, raid, ...)
  local db = Addon.db.profile.Automation

  local is_in_instance, instance_type = IsInInstance()
  Addon.IsInInstance = is_in_instance
  Addon.IsInPvEInstance = PVE_INSTANCE_TYPES[instance_type]
  Addon.IsInPvPInstance = PVP_INSTANCE_TYPES[instance_type]

  if db.ShowFriendlyUnitsInInstances then
    if Addon.IsInPvEInstance then
      SetFriendlyNameplatesShown(1)
    else
      -- Restore the value from before entering the instance
      RestoreFriendlyNameplatesShown()
    end
  elseif db.HideFriendlyUnitsInInstances then
    if Addon.IsInPvEInstance then
      SetFriendlyNameplatesShown(0)
    else
      -- Restore the value from before entering the instance
      RestoreFriendlyNameplatesShown()
    end
  end

  if Addon.db.profile.BlizzardSettings.Names.ShowPlayersInInstances then
    if Addon.IsInPvEInstance then  
      CVars:Set("UnitNameFriendlyPlayerName", 1)
      -- CVars:Set("UnitNameFriendlyPetName", 1)
      -- CVars:Set("UnitNameFriendlyGuardianName", 1)
      CVars:Set("UnitNameFriendlyTotemName", 1)
      -- CVars:Set("UnitNameFriendlyMinionName", 1)
    else
      -- Restore the value from before entering the instance
      CVars:RestoreFromProfile("UnitNameFriendlyPlayerName")
      -- CVars:RestoreFromProfile("UnitNameFriendlyPetName")
      -- CVars:RestoreFromProfile("UnitNameFriendlyGuardianName")
      CVars:RestoreFromProfile("UnitNameFriendlyTotemName")
      -- CVars:RestoreFromProfile("UnitNameFriendlyMinionName")
    end  
  end
  
  -- Update custom styles for the current instance
  Addon.UpdateStylesForCurrentInstance()

  -- Call some events manually to initialize nameplates correctly as these events are not called upon login
  --   * Scale is initalized via UNIT_FACTION as this event fires at PLAYER_ENTERING_WORLD for every unit visible
  --   * Transparency is initalized via UNIT_FACTION as this event fires at PLAYER_ENTERING_WORLD for every unit visible

  -- Adjust clickable area if we are in an instance. Otherwise the scaling of friendly nameplates' healthbars will
  -- be bugged
  Addon:SetBaseNamePlateSize()
  SetNamesFonts()

  -- ARENA_OPPONENT_UPDATE is also fired in BGs, at least in Classic, so it's only enabled when solo shuffles
  -- are available (as it's currently only needed for these kind of arenas)
  if Addon.IsSoloShuffle() then
    RegisterEvent("ARENA_OPPONENT_UPDATE")
  else
    UnregisterEvent("ARENA_OPPONENT_UPDATE")
  end
end

-- Instances without PLAYER_ENTERING_WORLD event on enter (or leave), hence "walk-in".
-- Currently only delves; possibly there are more.
-- To avoid redundant calls, make sure to only add instance IDs here that do not trigger the PLAYER_ENTERING_WORLD event.
local WalkInInstances = {
  -- Delves
  -- TWW Vanilla
  ["2664"] = true, -- Fungal Folly
  ["2679"] = true, -- Mycomancer Cavern
  ["2680"] = true, -- Earthcrawl Mines
  ["2681"] = true, -- Kriegval's Rest
  ["2683"] = true, -- The Waterworks
  ["2684"] = true, -- The Dread Pit
  ["2685"] = true, -- Skittering Breach
  ["2686"] = true, -- Nightfall Sanctum
  ["2687"] = true, -- The Sinkhole
  ["2688"] = true, -- The Spiral Weave
  ["2689"] = true, -- Tak-Rethan Abyss
  ["2690"] = true, -- The Underkeep
  ["2767"] = true, -- The Sinkhole
  ["2768"] = true, -- Tak-Rethan Abyss
  ["2836"] = true, -- Earthcrawl Mines
  ["2682"] = true, -- Zekvir's Lair; boss delve
  -- TWW Undermine
  ["2815"] = true, -- Excavation Site 9
  ["2826"] = true, -- Sidestreet Sluice
  ["2831"] = true, -- Demolition Dome; boss delve
  -- TWW Karesh
  ["2803"] = true, -- Archival Assault
  ["2951"] = true, -- Voidrazor Sanctuary; boss delve
}

function Addon:PLAYER_MAP_CHANGED(_, previousID, currentID)
  if WalkInInstances[tostring(currentID)] or WalkInInstances[tostring(previousID)] then
    -- The event fires very early, too early for GetInstanceInfo to retrieve the new ID.
    -- A delay of `0` (aka next frame) seems to be enough in *many* cases, but sometimes not;
    -- no idea what this depends on (server lag?); so using a delay like 1 or 3s is probably better.
    -- A too long delay might cause trouble if the player starts combat immediately after entering/leaving the instance.
    -- Note: Instead of delaying, we could also pass the ID as argument, but this would require various changes down the line.
    C_Timer.After(3, Addon.PLAYER_ENTERING_WORLD)
  end
end

-- Fires when the player leaves combat status
-- Syncs addon settings with game settings in case changes weren't possible during startup, reload
-- or profile reset because character was in combat.
function Addon:PLAYER_REGEN_ENABLED()
  Addon.PlayerIsInCombat = false

  -- Execute functions which will fail when executed while in combat
  for i = #TaskQueueOoC, 1, -1 do -- add -1 so that an empty list does not result in a Lua error
    TaskQueueOoC[i]()
    TaskQueueOoC[i] = nil
  end

  --  local db = Addon.db.profile.threat
  --  -- Required for threat/aggro detection
  --  if db.ON and (GetCVar("threatWarning") ~= 3) then
  --    _G.SetCVar("threatWarning", 3)
  --  elseif not db.ON and (GetCVar("threatWarning") ~= 0) then
  --    _G.SetCVar("threatWarning", 0)
  --  end

  local db = Addon.db.profile.Automation

  if CombatAutomationForFriendlyUnitsIsEnabled() then
    RawSetFriendlyNameplatesShown(db.FriendlyUnits ~= "SHOW_COMBAT")
  end
  if db.EnemyUnits ~= "NONE" then
    _G.SetCVar("nameplateShowEnemies", (db.EnemyUnits == "SHOW_COMBAT" and 0) or 1)
  end

  -- Also does a style update and fires event ThreatUpdate
  ThreatModule.LeavingCombat()
end

-- Fires when the player enters combat status
function Addon:PLAYER_REGEN_DISABLED()
  Addon.PlayerIsInCombat = true

  local db = Addon.db.profile.Automation

  if CombatAutomationForFriendlyUnitsIsEnabled() then
    RawSetFriendlyNameplatesShown(db.FriendlyUnits == "SHOW_COMBAT")
  end
  if db.EnemyUnits ~= "NONE" then
    _G.SetCVar("nameplateShowEnemies", (db.EnemyUnits == "SHOW_COMBAT" and 1) or 0)
  end

  -- Also does a style update and fires event ThreatUpdate
  -- ThreatEnteringCombat()
end

function Addon:NAME_PLATE_CREATED(plate)
  HandlePlateCreated(plate)
  PlatesCreated[plate] = plate.TPFrame

  -- NamePlateDriverFrame.AcquireUnitFrame is not used in Classic before Mists
  if not Addon.ExpansionIsAtLeastMists and plate.UnitFrame then
    NamePlateDriverFrame_AcquireUnitFrame(nil, plate)
  end

  plate:HookScript('OnHide', FrameOnHide)
  plate:HookScript('OnUpdate', FrameOnUpdate)
end

-- Payload: { Name = "unitToken", Type = "string", Nilable = false },
function Addon:NAME_PLATE_UNIT_ADDED(unitid)
  -- Player's personal nameplate:
  --   This nameplate is currently not handled by Threat Plates - HandlePlateUnitAdded is not called on it, therefore plate.TPFrame.Active is nil
  -- Nameplates for GameObjects:
  --   There are some nameplates for GameObjects, e.g. fishing bobber, herbs or Ring of Transference in Oribos (with soft-targeting).
  --   They are not handled by Threat Plates (UnitIsGameObject), WoW shows its own nameplate with the soft-interact icon.
  --   If TP would show them, the would show as nameplates with health 0 and maybe cause Lua errors
  -- Nameplates with widgets:
  --   If the nameplate only has widgets, don't create a Threat Plate for it and let WoW handle everything,
  --   otherwise show a Threat Plate and additionally show the widget container

  if not IgnoreUnitForThreatPlates(unitid) then
    local plate = GetNamePlateForUnit(unitid)
    -- If this unit token was never released (no NAME_PLATE_UNIT_REMOVED in between), the unit
    -- data read by HandlePlateUnitAdded below may briefly still be the previous occupant's data.
    local was_already_added = PlatesByUnit[unitid] ~= nil

    HandlePlateUnitAdded(plate, unitid)

    NamePlateDriverFrame_AcquireUnitFrame(nil, plate)

    if was_already_added or Addon.IsInPvPInstance then
      -- Unlike was_already_added, this also covers the very first ADDED for a unit - needed in
      -- arenas/battlegrounds because Addon:UNIT_FLAGS only revalidates on a detected change
      -- (reaction_changed/attackable_changed), and neither is true on a freshly-added hostile
      -- enemy player's first UNIT_FLAGS firing if the client still has the stale data (unit.reaction
      -- and unit.CanAttack were read from that same data by SetUnitAttributeReaction moments
      -- earlier) - so that path can't catch this unit's client/server data lag on its own. The lag itself is the same one Plater's Plater.ScheduleUpdateForNameplate
      -- documents for faction/flag changes generally (client received the server update but
      -- hasn't applied it to this token yet) - see the guard-pattern catalogue.
      ScheduleNameplateRevalidation(plate, unitid, 0.5)
    elseif not plate.UnitFrame then
      ScheduleNameplateRevalidation(plate, unitid, 0)
    end
  else
    -- Not handled by TP, but the (pooled) plate may still have TP's stacking bounds from a previous
    -- unit - reset them to Blizzard's (tp_frame.Active is false here, see NAME_PLATE_UNIT_REMOVED).
    local plate = GetNamePlateForUnit(unitid)
    if plate and plate.TPFrame then
      ApplyPlateStackingBounds(plate.TPFrame)
    end
  end
end

local function RemoveMouseoverFromNameplate()
  local tp_frame = PlatesByMetaUnit.mouseover
  if not tp_frame then return end

  -- Do this even if nameplate is not active as otherwise, mouseover is not shown correctly
  -- when switching between TP plates and Blizzard plates
  tp_frame.unit.isMouseover = false
  if tp_frame.Active then
    PublishEvent("MouseoverOnLeave", tp_frame)
  end

  PlatesByMetaUnit.mouseover = nil
end

function Addon:NAME_PLATE_UNIT_REMOVED(unitid)
  -- PlatesByUnit first: GetNamePlateForUnit can already return nil here (e.g. when called for a missed REMOVED).
  -- Plates that NAME_PLATE_UNIT_ADDED skipped (IgnoreUnitForThreatPlates: personal, widget-only) are not in
  -- PlatesByUnit and only need the generic cleanup below.
  local plate = GetNamePlateForUnit(unitid)
  local tp_frame = PlatesByUnit[unitid] or (plate and plate.TPFrame)
  if not tp_frame then return end

  local was_added = PlatesByUnit[unitid] == tp_frame

  -- Clean up the mouseover reference before wiping unit data. If this plate is currently the
  -- mouseover plate, RemoveMouseoverFromNameplate must run while unit.style is still valid.
  -- Without this, UPDATE_MOUSEOVER_UNIT (which can fire synchronously when a plate becomes
  -- visible again after recycling) would call RemoveMouseoverFromNameplate on a wiped unit
  -- table, causing a nil-style crash in Transparency.lua:GetTransparency.
  if PlatesByMetaUnit.mouseover == tp_frame then
    RemoveMouseoverFromNameplate()
  end

  UpdateTargetMetaUnitReferences(tp_frame, nil)

  tp_frame.Active = false
  CancelNameplateRevalidation(tp_frame)

  if was_added then
    PlatesByUnit[unitid] = nil
    -- plate can be nil here (see above), but tp_frame.Parent is always its plate
    RemovePlateByGUID(tp_frame.Parent, tp_frame.unit.guid)

    --ElementsPlateUnitRemoved(tp_frame)
    Widgets:OnUnitRemoved(tp_frame, tp_frame.unit)

    WidgetContainerReset(tp_frame.Parent)
  end

  wipe(tp_frame.unit)

  -- Set stylename to nil as CheckNameplateStyle compares the new style with the previous style.
  -- If both are unique, the nameplate is not updated to the correct custom style, but uses the
  -- previous one, I think
  tp_frame.stylename = nil
end

function Addon:UNIT_NAME_UPDATE(unitid)
  -- Skip special unitids (they are updated via their nameplate unitid) and the personal nameplate
  if IGNORED_UNITS[unitid] then return end

  local tp_frame = self:GetThreatPlateForUnit(unitid)
  if tp_frame then
    SetUnitAttributeName(tp_frame.unit, unitid)
    StyleModule.UpdateName(tp_frame)
  end
end

local function PlayerTargetChanged(target_unitid)
  -- Remove old reference and fire TargetLost if needed
  local tp_frame = PlatesByMetaUnit[target_unitid]
  if tp_frame then
    PlatesByMetaUnit[target_unitid] = nil

    -- At this point, the previous target's nameplate might no longer exist. In this case, unitid is nil
    if tp_frame.unit.unitid then
      SetUnitAttributeTarget(tp_frame.unit)

      if tp_frame.Active then
        StyleModule.Update(tp_frame)
        PublishEvent("TargetLost", tp_frame)
      end
    end
  end

  -- Set new reference and fire TargetGained if needed
  local plate = GetNamePlateForUnit(target_unitid)
  local tp_frame = plate and plate.TPFrame
  if tp_frame then
    PlatesByMetaUnit[target_unitid] = tp_frame

    if tp_frame.Active then
      SetUnitAttributeTarget(tp_frame.unit)
      StyleModule.Update(tp_frame)
      PublishEvent("TargetGained", tp_frame)
    end
  end

  -- Fired after TargetLost/TargetGained, independent of whether the old or new target has a (Threat Plates)
  -- nameplate (e.g., a friendly target with friendly nameplates disabled), so that all nameplates can switch
  -- between non-target and no-target settings
  local target_unit_exists = Addon.TargetUnitExists() and true or false
  if target_unit_exists ~= TargetUnitExisted then
    TargetUnitExisted = target_unit_exists
    PublishEvent("TargetExistsChanged")
  end
end

-- If only target nameplates are shonw, only the event for loosing the (soft) target is fired, but no event
-- for the new (soft) target is fired. The new target nameplate must be handled via NAME_PLATE_UNIT_ADDED.

function Addon:PLAYER_TARGET_CHANGED()
  PlayerTargetChanged("target")
end

function Addon:PLAYER_SOFT_FRIEND_CHANGED()
  PlayerTargetChanged("softfriend")
end

function Addon:PLAYER_SOFT_ENEMY_CHANGED()
  PlayerTargetChanged("softenemy")
end

function Addon:PLAYER_SOFT_INTERACT_CHANGED()
  PlayerTargetChanged("softinteract")
end

function Addon:PLAYER_FOCUS_CHANGED()
  -- Don't check for Active here, because we always need to reset IsFocus
  local tp_frame = PlatesByMetaUnit.focus
  if tp_frame then
    PlatesByMetaUnit.focus = nil
    tp_frame.unit.IsFocus = false

    if tp_frame.Active then
      --StyleModule.Update(tp_frame)
      PublishEvent("FocusLost", tp_frame)
    end
  end

  local tp_frame = Addon:GetThreatPlateForFocus()
  if tp_frame then
    PlatesByMetaUnit.focus = tp_frame
    tp_frame.unit.IsFocus = true

    if tp_frame.Active then
      --StyleModule.Update(tp_frame)
      PublishEvent("FocusGained", tp_frame)
    end
  end
end

local MouseoverMonitor

function Addon:UPDATE_MOUSEOVER_UNIT()
  RemoveMouseoverFromNameplate()

  -- Check for TPFrame.Active to prevent accessing the personal resource bar
  local tp_frame = self:GetThreatPlateForUnit("mouseover")
  if tp_frame then
    PlatesByMetaUnit.mouseover = tp_frame
    tp_frame.unit.isMouseover = true

    PublishEvent("MouseoverOnEnter", tp_frame)
    
    if not MouseoverMonitor then
      MouseoverMonitor = C_Timer.NewTicker(0.1, function()
        if not UnitExists("mouseover") then
          MouseoverMonitor:Cancel()
          MouseoverMonitor = nil
          RemoveMouseoverFromNameplate()
        end
      end)
    end
  end
end

function Addon:RAID_TARGET_UPDATE()
  for unitid, tp_frame in self:GetActiveThreatPlates() do
    local unit = tp_frame.unit

    -- Only update plates that changed
    local previous_target_marker_icon = unit.TargetMarkerIcon
    local previous_mentor_icon = unit.MentorIcon
    SetUnitAttributeTargetMarker(unit, unitid)
    -- unit.TargetMarkerIcon/.MentorIcon can be secret (see SetUnitAttributeTargetMarker), so the ~=
    -- comparisons below must be skipped - not just on Midnight, but on any client with its API surface.
    if Addon.HAS_MIDNIGHT_API or previous_target_marker_icon ~= unit.TargetMarkerIcon or previous_mentor_icon ~= unit.MentorIcon then
      PublishEvent("TargetMarkerUpdate", tp_frame)
    end
  end
end

function Addon:UNIT_HEALTH(unitid)
  -- Skip special unitids (they are updated via their nameplate unitid) and personal nameplate
  if IGNORED_UNITS[unitid] then return end
  
  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if tp_frame then
    SetUnitAttributeHealth(tp_frame.unit, unitid)  
    StyleModule.Update(tp_frame)
  end
end

Addon.UNIT_HEALTH_FREQUENT = Addon.UNIT_HEALTH

function Addon:UNIT_MAXHEALTH(unitid)
  -- Skip special unitids (they are updated via their nameplate unitid) and personal nameplate
  if IGNORED_UNITS[unitid] then return end

  local tp_frame = self:GetThreatPlateForUnit(unitid)
  if tp_frame then
    SetUnitAttributeHealth(tp_frame.unit, unitid)  
  end
end

function Addon:UNIT_THREAT_LIST_UPDATE(unitid)
  -- Skip special unitids (they are updated via their nameplate unitid) and personal nameplate
  if IGNORED_UNITS[unitid] then return end

  local tp_frame = self:GetThreatPlateForUnit(unitid)
  if tp_frame then
    ThreatModule.Update(tp_frame)
  end
end

-- UNIT_THREAT_SITUATION_UPDATE fires when the player's threat situation (0-3) changes for a unit,
-- which is distinct from UNIT_THREAT_LIST_UPDATE (membership changes). Both are needed to keep
-- threat bar colors current when threat shifts gradually without units entering/leaving the table.
Addon.UNIT_THREAT_SITUATION_UPDATE = Addon.UNIT_THREAT_LIST_UPDATE

-- Immediate light update for a reaction/attackable change on an already-tracked, active plate -
-- does not re-read name/health/GUID, so it's not a substitute for ScheduleNameplateRevalidation
-- where that's warranted (see callers).
local function ApplyReactionUpdate(tp_frame, unitid)
  SetNameplateVisibility(tp_frame.Parent, unitid)
  if tp_frame.Active then
    SetUnitAttributeReaction(tp_frame.unit, unitid)
    ApplyPlateHitTest(tp_frame)
    StyleModule.Update(tp_frame)
    PublishEvent("FactionUpdate", tp_frame)
  else
    -- ApplyPlateHitTest falls back to Blizzard's own UnitFrame bounds when Active is false, so this
    -- keeps the hit-test region correct even when SetNameplateVisibility left Blizzard's own plate
    -- shown for this unit instead of TP's.
    ApplyPlateHitTest(tp_frame)
  end
end

-- In PvP, Blizzard can drop a nameplate without firing NAME_PLATE_UNIT_REMOVED, leaving a stale
-- PlatesByUnit entry. If TP still tracks the unit token but WoW has no nameplate for it anymore,
-- catch up on the missed REMOVED (which works without a plate, see NAME_PLATE_UNIT_REMOVED).
-- Returns true if the stale entry was removed.
local function RemoveStalePlateForUnit(unitid)
  if PlatesByUnit[unitid] and not GetNamePlateForUnit(unitid) then
    Addon:NAME_PLATE_UNIT_REMOVED(unitid)
    return true
  end
  return false
end

-- Update all elements that depend on the unit's reaction towards the player
function Addon:UNIT_FACTION(unitid)
  -- Skip special unitids (they are updated via their nameplate unitid) and personal nameplate
  if unitid == "target" then return end

  if unitid == "player" then
    -- We first need to check if TP is active or not on a nameplate. After a faction change, other nameplates might be active
    -- (friendly/hostile) than before. So, we need to update Active first (as GetActiveThreatPlates only iterates over active
    for plate_unitid, tp_frame in pairs(PlatesByUnit) do
      -- Clearing the current key during the traversal (in NAME_PLATE_UNIT_REMOVED) is allowed in Lua
      if not RemoveStalePlateForUnit(plate_unitid) then
        ApplyReactionUpdate(tp_frame, plate_unitid)
      end
    end
  else
    -- It seems that (at least) in solo shuffles, the UNIT_FACTION event is fired in between the events
    -- NAME_PLATE_UNIT_REMOVED and NAME_PLATE_UNIT_ADDED. As SetNameplateVisibility sets the TPFrame Active, this results
    -- in Lua errors, so basically we cannot use it here to check if the plate is active.
    -- local plate = self:GetThreatPlateForUnit(unitid)
    if RemoveStalePlateForUnit(unitid) then return end

    local tp_frame = PlatesByUnit[unitid]
    if tp_frame then
      -- If Blizzard-style nameplates are used, we also need to check if TP plates are disabled/enabled now
      -- This also needs to be done no matter if the plate is Active or not as units with
      -- mindcontrolled
      ApplyReactionUpdate(tp_frame, unitid)

      -- A faction change can be signaled before the server's updated name/health/GUID for this
      -- unit token have reached the client - re-read once it has caught up.
      ScheduleNameplateRevalidation(tp_frame.Parent, unitid)
    end
  end
end

-- Fires on reaction/attackable changes (e.g., flag pickups in battlegrounds) that can precede the
-- client receiving the server's updated unit data for this nameplate token. This event fires very
-- frequently though - any combat/PvP-flag toggle on a tracked unit, not just BG flag carriers -
-- so only actually react when something relevant changed (mirrors Plater's UNIT_FLAGS gate:
-- reaction crossing a hostile/neutral/friendly boundary, attackability changing, or the plate not
-- being properly active yet). Reacting unconditionally on every firing would collide with other
-- in-progress per-plate state (e.g. an interrupt hold, see openwiki/nameplates/castbar.md) far
-- more often than warranted.
function Addon:UNIT_FLAGS(unitid)
  if RemoveStalePlateForUnit(unitid) then return end

  local tp_frame = PlatesByUnit[unitid]
  if not tp_frame then return end

  local unit = tp_frame.unit
  local new_reaction = MAP_UNIT_REACTION[Addon.GetUnitReactionToPlayer(unitid)]
  local new_can_attack = UnitCanAttack("player", unitid)

  local reaction_changed = new_reaction and new_reaction ~= unit.reaction
  local attackable_changed = unit.CanAttack ~= nil and new_can_attack ~= unit.CanAttack
  unit.CanAttack = new_can_attack

  if not (reaction_changed or attackable_changed or not tp_frame.Active) then return end

  -- Mirrors Addon:UNIT_FACTION's per-unit branch: immediate light update for fast visual
  -- feedback, plus the same delayed revalidation as a safety net against stale name/health/GUID,
  -- in case this UNIT_FLAGS also correlates with a silent nameplate token reassignment.
  ApplyReactionUpdate(tp_frame, unitid)
  ScheduleNameplateRevalidation(tp_frame.Parent, unitid)
end

function Addon:UNIT_LEVEL(unitid)
  -- Skip special unitids (they are updated via their nameplate unitid) and personal nameplate
  if IGNORED_UNITS[unitid] then return end

  local tp_frame = self:GetThreatPlateForUnit(unitid)
  if tp_frame then
    SetUnitAttributeLevel(tp_frame.unit, unitid)
  end
end

-- A unit's classification (normal/elite/rare/...) feeds style selection (custom style triggers, unique styles) and
-- several elements/widgets, so refresh the whole plate like on NAME_PLATE_UNIT_ADDED. The event is rare.
function Addon:UNIT_CLASSIFICATION_CHANGED(unitid)
  -- Skip special unitids (they are updated via their nameplate unitid) and personal nameplate
  if IGNORED_UNITS[unitid] then return end
  if RemoveStalePlateForUnit(unitid) then return end

  local tp_frame = PlatesByUnit[unitid]
  if tp_frame then
    HandlePlateUnitAdded(tp_frame.Parent, unitid)
  end
end

-- Update spell currently being cast
local function UnitSpellcastMidway(event, unitid, cast_guid, spell_id, castbar_id)
  -- Special unitids (target, personal nameplate) are skipped as they are not added to PlatesByUnit in NAME_PLATE_UNIT_ADDED
  if IGNORED_UNITS[unitid] or not ShowCastBars then return end

  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if not tp_frame then return end

  local castbar = tp_frame.visual.Castbar
  if castbar_id ~= castbar.CastbarID then return end
  
  OnStartCasting(tp_frame, unitid, cast_guid, spell_id, castbar_id, castbar.IsChanneling)
end

local function UnitSpellcastInterruptible(event, unitid)
  if IGNORED_UNITS[unitid] or not ShowCastBars then return end

  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if not tp_frame then return end

  -- Guard: castbar.CastbarID is set in OnStartCasting and cleared in UNIT_SPELLCAST_STOP,
  -- independent of visibility — a style change may hide the castbar while a cast is still active.
  local castbar = tp_frame.visual.Castbar
  if not castbar.CastbarID then return end

  OnStartCasting(tp_frame, unitid, nil, nil, castbar.CastbarID, castbar.IsChanneling)
end

function Addon:UNIT_SPELLCAST_START(unitid, cast_guid, spell_id, castbar_id)
  -- Special unitids (target, personal nameplate) are skipped as they are not added to PlatesByUnit in NAME_PLATE_UNIT_ADDED
  if IGNORED_UNITS[unitid] or not ShowCastBars then return end

  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if tp_frame then
    OnStartCasting(tp_frame, unitid, cast_guid, spell_id, castbar_id, false)
  end
end

function Addon:UNIT_SPELLCAST_STOP(unitid, cast_guid, spell_id, castbar_id)
  -- Special unitids (target, personal nameplate) are skipped as they are not added to PlatesByUnit in NAME_PLATE_UNIT_ADDED
  if IGNORED_UNITS[unitid] or not ShowCastBars then return end

  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if not tp_frame then
    return
  end

  local castbar = tp_frame.visual.Castbar
  if castbar_id ~= castbar.CastbarID then
    return
  end

  castbar.CastbarID = nil
  castbar.IsChanneling = false
  castbar.IsCasting = false
  -- On Classic, interrupted_by is unreliable (often nil even for genuine interrupts), so a
  -- stop here might silently be an interrupt in disguise. Mark it as a pending backfill target
  -- for Addon:COMBAT_LOG_EVENT_UNFILTERED (SPELL_INTERRUPT) - cleared on the next OnStartCasting,
  -- so this survives arbitrarily long combat-log delivery delays instead of a fixed time window.
  castbar.InterruptSourceUnknown = true

  tp_frame.unit.isCasting = false

  if StyleModule.CastTriggerReset(tp_frame.unit) then
    StyleModule.Update(tp_frame)
  end

  PublishEvent("CastingStopped", tp_frame)

  --castbar:Hide()
end

function Addon:UNIT_SPELLCAST_CHANNEL_START(unitid, cast_guid, spell_id, castbar_id)
  -- Special unitids (target, personal nameplate) are skipped as they are not added to PlatesByUnit in NAME_PLATE_UNIT_ADDED
  if IGNORED_UNITS[unitid] or not ShowCastBars then return end

  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if tp_frame then
    OnStartCasting(tp_frame, unitid, cast_guid, spell_id, castbar_id, true)
  end
end

function Addon:UNIT_SPELLCAST_CHANNEL_STOP(unitid, cast_guid, spell_id, interrupted_by, castbar_id)
  if IGNORED_UNITS[unitid] or not ShowCastBars then return end

  -- Addon:UNIT_SPELLCAST_INTERRUPTED is Retail/Midnight-only code (see Addon.HAS_MIDNIGHT_API in Init.lua
  -- for clients that share this API surface without being Midnight itself)
  if interrupted_by ~= nil and Addon.HAS_MIDNIGHT_API then
    Addon:UNIT_SPELLCAST_INTERRUPTED(unitid, cast_guid, spell_id, interrupted_by, castbar_id)
  else
    Addon:UNIT_SPELLCAST_STOP(unitid, cast_guid, spell_id, castbar_id)  -- Special unitids (target, personal nameplate) are skipped as they are not added to PlatesByUnit in NAME_PLATE_UNIT_ADDED
  end
end

-- function Addon:UNIT_SPELLCAST_FAILED(unitTarget, castGUID, spellID, castBarID)
--   print("UNIT_SPELLCAST_FAILED:", unitTarget, castGUID, spellID, castBarID)
--   local tp_frame = Addon:GetThreatPlateForUnit(unitid)
--   if not tp_frame then return end
-- end

-- function Addon:UNIT_SPELLCAST_FAILED_QUIET(unitTarget, castGUID, spellID, castBarID)
--   print("UNIT_SPELLCAST_FAILED_QUIET:", unitTarget, castGUID, spellID, castBarID)
--   local tp_frame = Addon:GetThreatPlateForUnit(unitid)
--   if not tp_frame then return end
-- end

Addon.UNIT_SPELLCAST_CHANNEL_UPDATE = Addon.UNIT_SPELLCAST_CHANNEL_START

Addon.UNIT_SPELLCAST_DELAYED = UnitSpellcastMidway
Addon.UNIT_SPELLCAST_INTERRUPTIBLE = UnitSpellcastInterruptible
Addon.UNIT_SPELLCAST_NOT_INTERRUPTIBLE = UnitSpellcastInterruptible
--Addon.UNIT_SPELLCAST_FAILED = Addon.UNIT_SPELLCAST_STOP
--Addon.UNIT_SPELLCAST_FAILED_QUIET = Addon.UNIT_SPELLCAST_STOP

Addon.UNIT_SPELLCAST_EMPOWER_START = Addon.UNIT_SPELLCAST_CHANNEL_START
Addon.UNIT_SPELLCAST_EMPOWER_UPDATE = UnitSpellcastMidway

function Addon:UNIT_SPELLCAST_EMPOWER_STOP(unitid, cast_guid, spell_id, complete, interrupted_by, castbar_id)
  -- Function parameters between UNIT_SPELLCAST_CHANNEL_STOP and UNIT_SPELLCAST_EMPOWER_STOP are different
  self:UNIT_SPELLCAST_CHANNEL_STOP(unitid, cast_guid, spell_id, interrupted_by, castbar_id)
end

function Addon:UNIT_SPELLCAST_INTERRUPTED(unitid, cast_guid, spell_id, interrupted_by, castbar_id)
  -- Special unitids (target, personal nameplate) are skipped as they are not added to PlatesByUnit in NAME_PLATE_UNIT_ADDED
  if IGNORED_UNITS[unitid] or not ShowCastBars then return end

  -- Stop the castbar here right away. WoW also fires UNIT_SPELLCAST_STOP after UNIT_SPELLCAST_INTERRUPTED
  -- (verified on Retail 12.1.5 for casts interrupted by a kick, a stun, or movement), but that STOP is then
  -- ignored as castbar.CastbarID was already cleared. The same STOP also ends the cast if this handler returns
  -- early below (no interrupter, castbar hidden).
  if not ShowInterruptSource then
    Addon:UNIT_SPELLCAST_STOP(unitid, cast_guid, spell_id, castbar_id)
    return
  end

  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if not tp_frame then return end

  local castbar = tp_frame.visual.Castbar
  if castbar_id ~= castbar.CastbarID or not castbar:IsShown() or not interrupted_by then return end

  local _, class, _, race, _, name, realm = GetPlayerInfoByGUID(interrupted_by)
  -- Transliterate the plain name, not the name with the color escape sequence wrapped around it
  name = TransliterateCyrillicLetters(name or UnitNameFromGUID(interrupted_by))
  local class_color = class and GetClassColor(class) or nil
  if class_color then
    name = class_color:WrapTextInColorCode(name)
  end

  tp_frame.visual.SpellText:SetText(INTERRUPTED .. " [" .. name .. "]")

  castbar:SetMinMaxValues(0, 1)
  castbar:SetValue(1)
  castbar.Spark:Hide()

  local color = Addon.db.profile.castbarColorInterrupted
  castbar:SetStatusBarColor(color.r, color.g, color.b, color.a)
  castbar.PostCastHoldTime = CASTBAR_INTERRUPT_HOLD_TIME

  -- I am assuming that OnStopCasting is called always when a cast is interrupted from
  -- _STOP events
  tp_frame.unit.IsInterrupted = true

  Addon:UNIT_SPELLCAST_STOP(unitid, cast_guid, spell_id, castbar_id)
  -- The STOP call above can run StyleModule.Update (via CastTriggerReset), but visibility is
  -- reconciled centrally from current state (IsInterrupted/PostCastHoldTime), so this always
  -- ends up correct regardless of what that intermediate update did.
  castbar:UpdateVisibility(tp_frame)
end

function Addon:COMBAT_LOG_EVENT_UNFILTERED()
  local timeStamp, event, hideCaster, sourceGUID, sourceName, sourceFlags, sourceRaidFlags, destGUID, destName, destFlags, destRaidFlags = CombatLogGetCurrentEventInfoTP()

  if event == "SPELL_INTERRUPT" then
    local tp_frame = self:GetThreatPlateForGUID(destGUID)
    if tp_frame then
      local visual = tp_frame.visual

      local castbar = visual.Castbar
      -- castbar.CastbarID is already nil by the time this arrives (Addon:UNIT_SPELLCAST_STOP
      -- already ran, confirmed in-game: it fires reliably before SPELL_INTERRUPT on Classic for
      -- both normal and channeled casts) - InterruptSourceUnknown, set there and cleared by the
      -- next OnStartCasting, is what tells us this backfill still belongs to the cast that was
      -- actually interrupted.
      if castbar.InterruptSourceUnknown then
        sourceName = gsub(sourceName, "%-[^|]+", "") -- UnitName(sourceName) only works in groups
        local _, class_name = GetPlayerInfoByGUID(sourceGUID)
        visual.SpellText:SetText(INTERRUPTED .. " [" .. Addon.ColorByClass(class_name, TransliterateCyrillicLetters(sourceName)) .. "]")

        local _, max_val = castbar:GetMinMaxValues()
        castbar:SetValue(max_val)
        castbar.Spark:Hide()

        local color = Addon.db.profile.castbarColorInterrupted
        castbar:SetStatusBarColor(color.r, color.g, color.b, color.a)
        castbar.PostCastHoldTime = CASTBAR_INTERRUPT_HOLD_TIME

        tp_frame.unit.IsInterrupted = true
        castbar.InterruptSourceUnknown = nil

        -- Addon:UNIT_SPELLCAST_STOP (already run by now) can trigger a style update while
        -- IsInterrupted was still false; reconcile visibility from current state now instead of
        -- assuming what that update did to the castbar/SpellText.
        castbar:UpdateVisibility(tp_frame)
      end
    end
  end
end

--  local function ConvertPixelsToUI(pixels, frameScale)
--    local physicalScreenHeight = select(2, GetPhysicalScreenSize())
--    return (pixels * 768.0)/(physicalScreenHeight * frameScale)
--  end

function Addon:ARENA_OPPONENT_UPDATE(unitid, update_reason)
  -- Event is only registered in solo shuffles, so no need to check here for that
  if update_reason == "seen" then
    local tp_frame = Addon:GetThreatPlateForUnit(unitid)
    if tp_frame then
      StyleModule.Update(tp_frame)
    end
  end

  -- Not sure if needed after the addition for enemy/friendly health bar sizes
  -- Addon:SetBaseNamePlateSize()
end

function Addon:UI_SCALE_CHANGED()
  Addon:UIScaleChanged()  -- refresh Addon.UIScale before rescaling plates
  Addon:ForceUpdate()
end

---------------------------------------------------------------------------------------------------------------------
-- Handling of WoW events
---------------------------------------------------------------------------------------------------------------------

local ENABLED_EVENTS = {
  "PLAYER_ENTERING_WORLD",
  "PLAYER_MAP_CHANGED",
  "PLAYER_LOGIN",
  -- "PLAYER_LOGOUT",
  "PLAYER_REGEN_ENABLED",
  "PLAYER_REGEN_DISABLED",

  "NAME_PLATE_CREATED",
  "NAME_PLATE_UNIT_ADDED",
  "NAME_PLATE_UNIT_REMOVED",

  "PLAYER_TARGET_CHANGED",
  "PLAYER_SOFT_FRIEND_CHANGED",
  "PLAYER_SOFT_ENEMY_CHANGED",
  "PLAYER_SOFT_INTERACT_CHANGED",
  "PLAYER_FOCUS_CHANGED",

  "UPDATE_MOUSEOVER_UNIT",
  "RAID_TARGET_UPDATE",

  "UNIT_NAME_UPDATE",
  "UNIT_MAXHEALTH",
  "UNIT_HEALTH",
  "UNIT_HEALTH_FREQUENT",
  "UNIT_THREAT_LIST_UPDATE",
  "UNIT_THREAT_SITUATION_UPDATE",
  "UNIT_FACTION",
  "UNIT_FLAGS",
  "UNIT_LEVEL",
  "UNIT_CLASSIFICATION_CHANGED",
  
  -- The following events should not have worked before adjusting UnitSpellcastMidway
  "UNIT_SPELLCAST_START",
  "UNIT_SPELLCAST_DELAYED",
  "UNIT_SPELLCAST_STOP",
  "UNIT_SPELLCAST_CHANNEL_START",
  "UNIT_SPELLCAST_CHANNEL_UPDATE",
  "UNIT_SPELLCAST_CHANNEL_STOP",
  "UNIT_SPELLCAST_INTERRUPTIBLE",
  "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
  -- UNIT_SPELLCAST_SUCCEEDED
  --"UNIT_SPELLCAST_FAILED",
  --"UNIT_SPELLCAST_FAILED_QUIET",
  "UNIT_SPELLCAST_INTERRUPTED",   -- Used in Midnight, otherweise handled by events COMBAT_LOG_EVENT_UNFILTERED / SPELL_INTERRUPT as it's the only way to find out the interruptorom
  -- UNIT_SPELLCAST_SENT
  "UNIT_SPELLCAST_EMPOWER_START",
  "UNIT_SPELLCAST_EMPOWER_UPDATE",
  "UNIT_SPELLCAST_EMPOWER_STOP",

  --PLAYER_CONTROL_LOST = ..., -- Does not seem to be necessary
  --PLAYER_CONTROL_GAINED = ...,  -- Does not seem to be necessary

  -- "ARENA_OPPONENT_UPDATE", -- registered in PLAYER_ENTERING_WORLD when entering a solo shuffle
  "UI_SCALE_CHANGED",

  --"PLAYER_ALIVE",
  --"PLAYER_LEAVING_WORLD",
  --"PLAYER_TALENT_UPDATE"

  -- CVAR_UPDATE,
  -- DISPLAY_SIZE_CHANGED,     -- Blizzard also uses this event
  -- VARIABLES_LOADED,         -- Blizzard also uses this event

  -- Depending on settings, registered or unregistered in ForceUpdate
  -- "COMBAT_LOG_EVENT_UNFILTERED",
}

-- GetSpecialization: Mists - Patch 5.0.4 (2012-08-28): Replaced GetPrimaryTalentTree.
if Addon.ExpansionIsAtLeastMists then
  function Addon:ACTIVE_TALENT_GROUP_CHANGED()
    local player_specialization = GetSpecialization()
    if player_specialization then
      local db = Addon.db
      if db.profile.optionRoleDetectionAutomatic then
        local role = select(5, GetSpecializationInfo(player_specialization))
        Addon.PlayerRole = (role == "TANK" and "tank") or "dps"
      else
        Addon.PlayerRole = (db.char.spec[player_specialization] and "tank") or "dps"
      end
    end
  end
  
  function Addon.GetPlayerRole()
    return Addon.PlayerRole
  end
  
  ENABLED_EVENTS.ACTIVE_TALENT_GROUP_CHANGED = Addon.ACTIVE_TALENT_GROUP_CHANGED
else
  -- GetShapeshiftFormID: not sure when removed
  local GetShapeshiftFormID = GetShapeshiftFormID
  -- Global BEAR_FORM (=5) is only defined by Blizzard_FrameXMLBase's Classic/Constants.lua, which is not
  -- loaded on "WoW Forever" (see Addon.IS_FOREVER) - there, BEAR_FORM
  -- is nil and form_index == BEAR_FORM never matches, so Bear Form druids are never detected as tank.
  -- DRUID_BEAR_FORM (=5) is defined on every flavor (Classic, Mists, Cata, Mainline Constants.lua), so
  -- prefer it and fall back to BEAR_FORM/the literal for older clients that may only define the latter.
  local BEAR_FORM, DIRE_BEAR_FORM = DRUID_BEAR_FORM or BEAR_FORM or 5, 8

  -- Tanks are only Warriors in Defensive Stance or Druids in Bear form
  local PLAYER_IS_TANK_BY_CLASS = {
    WARRIOR = function()
      return GetShapeshiftFormID() == 18
    end,
    DRUID = function()
      local form_index = GetShapeshiftFormID()
      return form_index == BEAR_FORM or form_index == DIRE_BEAR_FORM
    end,
    PALADIN = function()
      return Addon.PlayerIsTank
    end,
    DEATHKNIGHT = function()
      return Addon.PlayerIsTank
    end,
    -- Tanks in WoW Classic Season of Discovery:
    SHAMAN = function()
      return Addon.PlayerIsTank -- Set in UNIT_AURA (Season of Discovery) or WEAPON_ENCHANT_CHANGED (WoW Forever)
    end,
    WARLOCK = function()
      return Addon.PlayerIsTank
    end,
    ROGUE = function()
      return Addon.PlayerIsTank -- Set in RUNE_UPDATED and PLAYER_EQUIPMENT_CHANGED
    end,
    DEFAULT = function()
      return false
    end,    
  }

  local PlayerIsTankByClassFunction = PLAYER_IS_TANK_BY_CLASS[Addon.PlayerClass] or PLAYER_IS_TANK_BY_CLASS["DEFAULT"]

  -- UnitHasEffectivelyTankAura (WoW Forever 1.60.1+, Retail 12.1.7+, but only used here before Mists) is what Blizzard's PlayerUtil.IsPlayerEffectivelyTank uses.
  -- It also works in combat, where GetPlayerAuraBySpellID (see UNIT_AURA below) returns nil for secret auras.
  -- As it is not documented which auras count, it only adds to the class-based detection instead of replacing it.
  -- The result can be secret (SecretWhenUnitIdentityRestricted), then fall back to the class-based detection.
  local UnitHasEffectivelyTankAura = _G.UnitHasEffectivelyTankAura
  local PlayerHasTankAura = UnitHasEffectivelyTankAura and function()
    local has_tank_aura = UnitHasEffectivelyTankAura("player")
    return not IsSecretValueTP(has_tank_aura) and has_tank_aura == true
  end or PLAYER_IS_TANK_BY_CLASS["DEFAULT"]

  -- The player's assigned group role TANK or main tank in a raid comes first, as players can tank without a tank
  -- stance, form or aura in these versions (e.g., warriors in Battle Stance). With any other role (DAMAGER, HEALER,
  -- NONE), stance, form and auras are checked. The role is cached and only updated after group or role changes;
  -- plates are only updated if the player's own tank role changed. If the role should ever be secret, the player has
  -- no tank role.
  local UnitGroupRolesAssigned, GetPartyAssignment = UnitGroupRolesAssigned, GetPartyAssignment
  local PlayerHasTankRole = false
  local PlayerTankRoleUpdateScheduled = false
  local PlayerTankRoleTracker = {} -- Separate subscriber for EventService (one handler per subscriber and event)

  local function UpdatePlayerTankRole()
    PlayerTankRoleUpdateScheduled = false

    local has_tank_role = GetPartyAssignment("MAINTANK", "player") and true or false
    if not has_tank_role then
      local role = UnitGroupRolesAssigned("player")
      has_tank_role = not IsSecretValueTP(role) and role == "TANK"
    end

    if has_tank_role ~= PlayerHasTankRole then
      PlayerHasTankRole = has_tank_role

      if Addon.db.profile.optionRoleDetectionAutomatic then
        for _, tp_frame in Addon:GetActiveThreatPlates() do
          StyleModule.Update(tp_frame)
        end
      end
    end
  end

  -- Bursts of these events (e.g., when joining a group) cause only one update in the next frame
  local function SchedulePlayerTankRoleUpdate()
    if not PlayerTankRoleUpdateScheduled then
      PlayerTankRoleUpdateScheduled = true
      C_Timer.After(0, UpdatePlayerTankRole)
    end
  end

  Addon.EventService.Subscribe(PlayerTankRoleTracker, "GROUP_ROSTER_UPDATE", SchedulePlayerTankRoleUpdate)
  Addon.EventService.Subscribe(PlayerTankRoleTracker, "PLAYER_ROLES_ASSIGNED", SchedulePlayerTankRoleUpdate)
  Addon.EventService.Subscribe(PlayerTankRoleTracker, "PLAYER_ENTERING_WORLD", SchedulePlayerTankRoleUpdate)

  function Addon.GetPlayerRole()
    local db = Addon.db

    local role
    if db.profile.optionRoleDetectionAutomatic then
      role = PlayerHasTankRole or PlayerHasTankAura() or PlayerIsTankByClassFunction()
    else
      role = db.char.spec[1]
    end

    return (role == true and "tank") or "dps"
  end

  -- Only registered for player unit
  local TANK_AURA_SPELL_IDs_BY_CLASS = {
    PALADIN = { 20468, 20469, 20470, 25780, 407627 }, -- Righteous Fury (407627: Season of Discovery)
    DEATHKNIGHT = { 48263 }, -- Blood Presence
    SHAMAN = { 408680 }, -- Way of Earth (Season of Discovery)
    WARLOCK = { 403789 }, -- Metamorphosis (Season of Discovery)
    -- Rogue tanks are detected using IsSpellKnown (as there is no buff for Just a Flesh Wound)
  }
  local TANK_AURA_SPELL_IDs = TANK_AURA_SPELL_IDs_BY_CLASS[Addon.PlayerClass] or {}
  -- UnitBuff does not exist on clients with Midnight's API surface (e.g. "WoW Forever"), and the index-based
  -- C_UnitAuras.GetBuffDataByIndex throws in combat there (auras are secret). GetPlayerAuraBySpellID never throws,
  -- it only returns nil for a secret aura - so a nil result in combat is inconclusive and keeps the previous value.
  local GetPlayerAuraBySpellID = C_UnitAuras.GetPlayerAuraBySpellID

  function Addon:UNIT_AURA(event, unitid)
    for i = 1, #TANK_AURA_SPELL_IDs do
      if GetPlayerAuraBySpellID(TANK_AURA_SPELL_IDs[i]) then
        Addon.PlayerIsTank = true
        return
      end
    end

    if not InCombatLockdown() then
      Addon.PlayerIsTank = false
    end
  end

  function Addon:RUNE_UPDATED()
    Addon.PlayerIsTank = IsSpellKnownTP(400014, false) -- Just a Flesh Wound (Season of Discovery)
  end

  Addon.PLAYER_EQUIPMENT_CHANGED = Addon.RUNE_UPDATED

  if Addon.IS_CLASSIC_SOD and Addon.PlayerClass == "ROGUE" then
    RegisterEvent("RUNE_UPDATED")
    RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    -- As these events don't fire after login, call them directly to initialize Addon.PlayerIsTank
    Addon:RUNE_UPDATED()
  end

  -- "WoW Forever": Shamans tank with Rockbiter Weapon, which is a temporary weapon enchant, not an aura. Its
  -- tooltip says that it causes additional threat on its own (from level 1); the talent Spirit Weapons only adds
  -- to it (+30% threat with Rockbiter Weapon, -30% without it), so it is not required. Enchant IDs of all Rockbiter
  -- Weapon ranks (spells 8017, 8018, 8019, 10399, 16314, 16315, 16316) according to Wowhead's Forever database
  -- (2026-11). Forever has no dual wield, so only the main hand is checked.
  if Addon.IS_FOREVER and Addon.PlayerClass == "SHAMAN" then
    local GetTemporaryEnchantmentInfo = C_PaperDollInfo.GetTemporaryEnchantmentInfo
    local INVSLOT_MAINHAND = INVSLOT_MAINHAND or 16
    local ROCKBITER_WEAPON_ENCHANT_IDS = {
      [29] = true, [6] = true, [1] = true, [503] = true, [1663] = true, [683] = true, [1664] = true,
    }

    local function UpdateRockbiterWeaponTank()
      local enchant_info = GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND)
      local enchant_id = enchant_info and enchant_info.enchantID
      -- Not documented as secret and not secret in combat (verified in-game 2026-11), but if it ever is, keep the
      -- previous value. Note: C_Item.GetWeaponEnchantInfo returned no enchant for Rockbiter Weapon (hasEnchant = false).
      if IsSecretValueTP(enchant_id) then return false end

      local is_tank = ROCKBITER_WEAPON_ENCHANT_IDS[enchant_id] == true
      local changed = is_tank ~= Addon.PlayerIsTank
      Addon.PlayerIsTank = is_tank
      return changed
    end

    -- Unlike stances or forms, applying or removing Rockbiter Weapon causes no other update of the nameplates, so
    -- visible nameplates are restyled here if the role changed
    function Addon:WEAPON_ENCHANT_CHANGED()
      if UpdateRockbiterWeaponTank() and Addon.db.profile.optionRoleDetectionAutomatic then
        for _, tp_frame in Addon:GetActiveThreatPlates() do
          StyleModule.Update(tp_frame)
        end
      end
    end

    -- SPELLS_CHANGED fires after login/reload. It also covers unequipping and re-equipping the enchanted weapon, as
    -- WEAPON_ENCHANT_CHANGED does not fire then (verified in-game 2026-11)
    Addon.SPELLS_CHANGED = Addon.WEAPON_ENCHANT_CHANGED

    RegisterEvent("WEAPON_ENCHANT_CHANGED")
    RegisterEvent("SPELLS_CHANGED")
    -- Addon.db does not exist yet at file load, and there are no nameplates to restyle
    UpdateRockbiterWeaponTank()
  end

  -- No need to check here for (Addon.IS_WRATH_CLASSIC and Addon.PlayerClass == "DEATHKNIGHT") as deathknights
  -- are only available in Wrath Classic
  local ENABLE_UNIT_AURA_FOR_CLASS = {
    PALADIN = Addon.ExpansionIsBetween(LE_EXPANSION_CLASSIC, LE_EXPANSION_LEGION),
    DEATHKNIGHT = Addon.ExpansionIsBetween(LE_EXPANSION_WRATH_OF_THE_LICH_KING, LE_EXPANSION_LEGION),
    -- For Season of Discovery
    SHAMAN = Addon.IS_CLASSIC_SOD,
    WARLOCK = Addon.IS_CLASSIC_SOD,
    -- Rogues have no tank aura (see RUNE_UPDATED above), UNIT_AURA would only reset their PlayerIsTank
  }
  if ENABLE_UNIT_AURA_FOR_CLASS[Addon.PlayerClass] then
    Addon.EventService.SubscribeUnitEvent(Addon, "UNIT_AURA", "player")
    -- UNIT_AURA does not seem to be fired after login (even when buffs are active)
    Addon:UNIT_AURA()
  end
end

function Addon:EnableEvents()
  for index_or_event, value in pairs(ENABLED_EVENTS) do
    if type(index_or_event) == "number" then
      RegisterEvent(value)
    elseif value then
      RegisterEvent(index_or_event)
    end
  end
end

-- Does not seem to be necessary as the addon is disabled in general
--local function DisableEvents()
--  for i = 1, #EVENTS do
--    Addon:UnregisterEvent(EVENTS[i])
--  end
--end

