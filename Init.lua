local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

-- Lua APIs
local next, setmetatable, getmetatable, rawset = next, setmetatable, getmetatable, rawset
local ipairs, type, insert = ipairs, type, table.insert
local string, floor = string, floor

-- WoW APIs
local UnitClass = UnitClass

-- ThreatPlates APIs
local UnitDetailedThreatSituation = UnitDetailedThreatSituation

---------------------------------------------------------------------------------------------------
-- WoW Version Check
---------------------------------------------------------------------------------------------------
-- Addon.IS_CLASSIC is the Classic Era client only. "WoW Forever" (an official Blizzard client/product
-- running parallel to Retail and WoW Classic, see Addon.IS_FOREVER below) branched off Classic Era and
-- also reports LE_EXPANSION_CLASSIC as its expansion level, but it is a product of its own: it runs on a
-- modern, secret-value-capable engine (no legacy globals like _G.GetSpellInfo) and its content drifts
-- away from Classic Era over time. It is therefore not part of Addon.IS_CLASSIC - code that should apply
-- to both has to check Addon.IS_FOREVER explicitly.
Addon.IS_CLASSIC = (WOW_PROJECT_ID == WOW_PROJECT_CLASSIC)
Addon.IS_CLASSIC_SOM = (Addon.IS_CLASSIC and C_Seasons and C_Seasons.GetActiveSeason() == Enum.SeasonID.SeasonOfMastery)
Addon.IS_CLASSIC_SOD = (Addon.IS_CLASSIC and C_Seasons and C_Seasons.GetActiveSeason() == Enum.SeasonID.SeasonOfDiscovery)
-- Anniversary realms are called "Fresh" by Blizzard
Addon.IS_CLASSIC_ANNIVERSARY = (Addon.IS_CLASSIC and C_Seasons and (C_Seasons.GetActiveSeason() == Enum.SeasonID.Fresh or C_Seasons.GetActiveSeason() == Enum.SeasonID.FreshHardcore))
Addon.IS_TBC_CLASSIC = (GetClassicExpansionLevel and GetClassicExpansionLevel() == LE_EXPANSION_BURNING_CRUSADE) or false
-- Enum.SeasonID has no name for the season of the TBC Anniversary realms
Addon.IS_TBC_CLASSIC_ANNIVERSARY = (Addon.IS_TBC_CLASSIC and C_Seasons and C_Seasons.GetActiveSeason() == 125)
Addon.IS_WRATH_CLASSIC = (GetClassicExpansionLevel and GetClassicExpansionLevel() == LE_EXPANSION_WRATH_OF_THE_LICH_KING) or false
Addon.IS_CATA_CLASSIC = (GetClassicExpansionLevel and GetClassicExpansionLevel() == LE_EXPANSION_CATACLYSM) or false
Addon.IS_MISTS_CLASSIC = (GetClassicExpansionLevel and GetClassicExpansionLevel() == LE_EXPANSION_MISTS_OF_PANDARIA) or false
--Addon.IS_MIDNIGHT = GetServerExpansionLevel() == LE_EXPANSION_MIDNIGHT
Addon.IS_MIDNIGHT = (select(4, GetBuildInfo()) >= 120000)
-- Forever reported WOW_PROJECT_MAINLINE (1) in its first beta builds and got its own project id with
-- beta patch 1.60.1 (build 70170): WOW_PROJECT_CAMELOT (18, Blizzard's internal name for Forever). The
-- constant is only defined on Forever itself, hence the existence check.
Addon.IS_FOREVER = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
Addon.IS_MAINLINE = (WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)

-- For Mainline, this always returns true.
-- "WoW Forever" reports LE_EXPANSION_CLASSIC, so this (and all Addon.ExpansionIsAtLeastX flags below) is
-- false there for every expansion. That is only a statement about its ruleset's origin - Forever is not
-- part of the Classic expansion sequence, so features it has beyond Vanilla (or lacks) must be checked
-- with Addon.IS_FOREVER, not derived from the expansion level.
Addon.ExpansionIsAtLeast = function(expansion_id)
	if Addon.IS_MAINLINE then 
		return true 
	elseif not expansion_id then 
		-- Expansion id is unknown (not sure if that can ever happen), so the expansion is an older one: return false
		return false 
	else			
		-- GetClassicExpansionLevel should be defined here as version is not mainline
		return GetClassicExpansionLevel() >= expansion_id
	end
end

-- Does not work for expansion_id_start = LE_EXPANSION_CLASSIC
Addon.ExpansionIsBetween = function(expansion_id_start, expansion_id_end)
	if GetClassicExpansionLevel then
		local classic_expansion_level = GetClassicExpansionLevel()
		return classic_expansion_level >= expansion_id_start and classic_expansion_level <= expansion_id_end
	else
		return false
	end
end

-- Key for tables with expansion-specific data (totems, crowd control spells, ...). "WoW Forever" has a
-- key of its own, as its data is no longer identical to Classic Era's (LE_EXPANSION_CLASSIC).
Addon.GetExpansionLevel = function ()
	if Addon.IS_MAINLINE then
		return "MAINLINE"
	elseif Addon.IS_FOREVER then
		return "FOREVER"
	elseif Addon.IS_CLASSIC then
		return LE_EXPANSION_CLASSIC
	else
		return GetClassicExpansionLevel()
	end
end

Addon.ExpansionIsAtLeastTBC = Addon.ExpansionIsAtLeast(LE_EXPANSION_BURNING_CRUSADE)
Addon.ExpansionIsAtLeastWrath = Addon.ExpansionIsAtLeast(LE_EXPANSION_WRATH_OF_THE_LICH_KING)
Addon.ExpansionIsAtLeastCata = Addon.ExpansionIsAtLeast(LE_EXPANSION_CATACLYSM)
Addon.ExpansionIsAtLeastMists = Addon.ExpansionIsAtLeast(LE_EXPANSION_MISTS_OF_PANDARIA)
Addon.ExpansionIsAtLeastWoD = Addon.ExpansionIsAtLeast(LE_EXPANSION_WARLORDS_OF_DRAENOR)
Addon.ExpansionIsAtLeastLegion = Addon.ExpansionIsAtLeast(LE_EXPANSION_LEGION)
Addon.ExpansionIsAtLeastBfA = Addon.ExpansionIsAtLeast(LE_EXPANSION_BATTLE_FOR_AZEROTH)
Addon.ExpansionIsAtLeastShadowlands = Addon.ExpansionIsAtLeast(LE_EXPANSION_SHADOWLANDS)
Addon.ExpansionIsAtLeastDF = Addon.ExpansionIsAtLeast(LE_EXPANSION_DRAGONFLIGHT)
Addon.ExpansionIsAtLeastTWW = Addon.ExpansionIsAtLeast(LE_EXPANSION_WAR_WITHIN)
Addon.ExpansionIsAtLeastMidnight = Addon.IS_MIDNIGHT

-- True on Midnight, and on any client whose engine has Midnight's full API surface (secret values,
-- C_Spell/C_UnitAuras/C_CurveUtil, the heal-prediction calculator, ...) even though its content/ruleset
-- isn't Midnight (e.g. "WoW Forever" - see Addon.IS_FOREVER above). Use this - not Addon.ExpansionIsAtLeastMidnight -
-- wherever a branch exists purely to pick the API-safe/modern code path; keep
-- Addon.ExpansionIsAtLeastMidnight itself for genuine ruleset/feature decisions (e.g. features
-- intentionally disabled on Midnight, see CLAUDE.md).
Addon.HAS_MIDNIGHT_API = Addon.ExpansionIsAtLeastMidnight or Addon.IS_FOREVER

-- Focus target (PLAYER_FOCUS_CHANGED, "focus" unit token) exists since TBC. "WoW Forever" reports Vanilla
-- as its expansion level, but supports focus (see Addon.IS_FOREVER above).
Addon.WOW_FEATURE_FOCUS = Addon.ExpansionIsAtLeastTBC or Addon.IS_FOREVER

-- "WoW Forever" (see Addon.IS_FOREVER above) has a native surname/last-name system: when active,
-- UnitName's 2nd return is a surname, not a realm name. RegionalUniqueNamesEnabled only exists on
-- clients with that system, hence the existence check. Since patch 12.1.7, it also exists on Retail (shared code),
-- where UnitName's 2nd return is still the realm name, hence the check for WoW Forever.
Addon.WOW_FEATURE_REGIONAL_SURNAMES = Addon.IS_FOREVER and _G.RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() or false
-- Exists on WoW Forever and on Retail from patch 12.1.7 on - fall back to the literal Classic hardcodes. Only used
-- with Addon.WOW_FEATURE_REGIONAL_SURNAMES, i.e., on WoW Forever.
local NAME_SURNAME_SEPARATOR = Constants.CharacterNameSeparatorConsts and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR or " "

-- Calls UnitName(unitid) and appends the surname (UnitName's 2nd return on WoW Forever) if show_surname
-- is true - the combined Addon.WOW_FEATURE_REGIONAL_SURNAMES + ShowSurname setting, cached per-file in
-- UpdateSettings() so callers don't re-read the profile table on every call. Also returns the raw 2nd
-- return (a realm name on every other client) for callers that still need it (e.g. ShowRealm).
function Addon.GetUnitNameWithSurname(unitid, show_surname)
  local name, second_value = UnitName(unitid)
  -- second_value can be a secret value in restricted contexts; the "~=" comparison below would
  -- error on one (unlike the "..' concatenation two lines down, which is a safe no-throw taint -
  -- see CLAUDE.md's "Correction (was previously stated as needing a guard)"), so check first.
  if show_surname and second_value and not Addon.IsSecretValue(second_value) and second_value ~= "" then
    name = name .. NAME_SURNAME_SEPARATOR .. second_value
  end
  return name, second_value
end

-- aura.nameplateShowAll/nameplateShowPersonal are a Legion+ feature - confirmed to
-- always be false on both TBC Classic Anniversary and Mists Classic.
Addon.WOW_FEATURE_BLIZZARD_AURA_FILTER = Addon.ExpansionIsAtLeast(LE_EXPANSION_LEGION)
-- Absorbs bug in Mists: https://github.com/Stanzilla/WoWUIBugs/issues/736
-- Detect by API availability (UnitGetTotalAbsorbs, Mists 5.2.0+) instead of expansion, as the
-- core function is what every absorb-dependent code path actually needs.
Addon.WOW_FEATURE_ABSORBS = type(_G.UnitGetTotalAbsorbs) == "function"

---------------------------------------------------------------------------------------------------
-- Constants with different values in different expansions
---------------------------------------------------------------------------------------------------

Addon.NAMEPLATE_MAX_DISTANCE_MAX_VALUE = {
  [LE_EXPANSION_CLASSIC] = 20,
  [LE_EXPANSION_BURNING_CRUSADE] = 41,
  [LE_EXPANSION_WRATH_OF_THE_LICH_KING] = 41,
  [LE_EXPANSION_CATACLYSM] = 41,
  [LE_EXPANSION_MISTS_OF_PANDARIA] = 41,
  MAINLINE = 100,
}

---------------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------------
local LibStub = LibStub
Addon.L = LibStub("AceLocale-3.0"):GetLocale("TidyPlatesThreat")

---------------------------------------------------------------------------------------------------
-- Define AceAddon TidyPlatesThreat
---------------------------------------------------------------------------------------------------
TidyPlatesThreat = LibStub("AceAddon-3.0"):NewAddon("TidyPlatesThreat", "AceConsole-3.0", "AceEvent-3.0")
-- Global for DBM to differentiate between Threat Plates and Tidy Plates: Threat
TidyPlatesThreatDBM = true

Addon.BackdropTemplate = BackdropTemplateMixin and "BackdropTemplate"

-- Use this once SetBackdrop backwards compatibility is removed
--if BackdropTemplateMixin then -- Shadowlands
--	Addon.BackdropTemplate = "BackdropTemplate"
--
--	Addon.SetBackdrop = function(frame, backdrop)
--		frame.backdropInfo = backdrop
--		frame:ApplyBackdrop()
--	end
--else
--	Addon.SetBackdrop = function(frame, backdrop)
--		frame:SetBackdrop(backdrop)
--	end
--end

---------------------------------------------------------------------------------------------------
-- Central addon constants
---------------------------------------------------------------------------------------------------

-- Returns if the currently active spec is tank (true) or dps/heal (false)
Addon.PlayerClass = select(2, UnitClass("player"))
-- Addon.PlayerName is (re-)defined in Addon.lua, which loads later and needs Addon.WOW_FEATURE_REGIONAL_SURNAMES above

---------------------------------------------------------------------------------------------------
-- Define table that contains all addon-global variables and functions
---------------------------------------------------------------------------------------------------
Addon.Debug = {}
Addon.Theme = {}

Addon.PlatesCreated = {}
Addon.PlatesByUnit = {}
Addon.PlatesByGUID = {}

-- Modules
Addon.Threat = {}
Addon.Style = {}
Addon.Color = {}
Addon.Transparency = {}
Addon.Scaling = {}
-- UI Element Modules
Addon.Font = {}
Addon.Icon = {}
Addon.Animation = {}
Addon.PixelRounding = {}
Addon.Localization = {}

-- Internal API
Addon.Data = {}
Addon.Logging = {}
Addon.Debug = {}

---------------------------------------------------------------------------------------------------
-- Caches to the reduce CPU load of expensive functions
---------------------------------------------------------------------------------------------------

-- Cache (weak table) for memoizing expensive text functions (like abbreviation, tranliteration)
local CacheCreateEntry = function(table, key)
	local entry = {}
	rawset(table, key, entry)
	return entry
end

local CreateTextCache = function()
	local text_cache = {}
	setmetatable(text_cache, {
		__mode = "kv",
		__index = CacheCreateEntry,
	})
	return text_cache
end

Addon.Cache = {
	Texts = CreateTextCache(),
	TriggerWildcardTests = {},
	CustomPlateTriggers = {
		Name = {},
		NameWildcard = {},
		Aura = {},
		Cast = {},
		Script = {},
	},
		Styles = {
		ForAllInstances = {},
		PerInstance = {},
		ForCurrentInstance = {},
	}
}

---------------------------------------------------------------------------------------------------
-- Addon-wide wrapper functions and constants for WoW Classic
---------------------------------------------------------------------------------------------------

-- UnitDetailedThreatSituation: WotLK - Patch 3.0.2 (2008-10-14): Added
-- C_PvP.IsSoloShuffle: Shadowlands - Patch 9.2.0 (2022-02-22): Added.
-- Mists Classic and "WoW Forever" (see Addon.IS_FOREVER above) both run on the modern client engine
-- despite non-Mainline content, so both get the modern (unscaled, C_Spell-based) branch here.
if Addon.IS_MAINLINE then
	Addon.UnitDetailedThreatSituationWrapper = UnitDetailedThreatSituation
	Addon.IsSoloShuffle = C_PvP.IsSoloShuffle
	Addon.GetSpellInfo = C_Spell.GetSpellInfo
elseif Addon.IS_MISTS_CLASSIC or Addon.IS_FOREVER then
	Addon.UnitDetailedThreatSituationWrapper = UnitDetailedThreatSituation

	-- Not available in Mists Classic (and not meaningful on "WoW Forever")
	Addon.IsSoloShuffle = function() return false end

	Addon.GetSpellInfo = C_Spell.GetSpellInfo
else
  Addon.UnitDetailedThreatSituationWrapper = function(source, target)
    local is_tanking, status, threatpct, rawthreatpct, threat_value = UnitDetailedThreatSituation(source, target)

    if (threat_value) then
      threat_value = floor(threat_value / 100)
    end

    return is_tanking, status, threatpct, rawthreatpct, threat_value
  end

	-- Not available in Classic
	Addon.IsSoloShuffle = function() return false end

	Addon.GetSpellInfo = function(...) 
		--local name, rank, icon, castTime, minRange, maxRange, spellID, originalIcon = _G.GetSpellInfo()
		local name, _, icon = _G.GetSpellInfo(...)
		-- Unknown spells return nil, like C_Spell.GetSpellInfo
		if not name then return nil end

		return {
			name = name,
			iconID = icon 
			-- castTime = castTime,
			-- minRange = castTime,
			-- maxRange = maxRange,
			-- spellID = spellID,
			-- originalIconID = originalIcon,
		}
	end
end

--------------------------------------------------------------------------------------------------
-- Compatibility with other addons 
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Aura Highlighting
---------------------------------------------------------------------------------------------------
local function Wrapper_ButtonGlow_Start(frame, color, framelevel)
	Addon.LibCustomGlow.ButtonGlow_Start(frame, color, nil, framelevel)
end

local function Wrapper_PixelGlow_Start(frame, color, framelevel)
	Addon.LibCustomGlow.PixelGlow_Start(frame, color, nil, nil, nil, nil, nil, nil, nil, nil, framelevel)
end

local function Wrapper_AutoCastGlow_Start(frame, color, framelevel)
	Addon.LibCustomGlow.AutoCastGlow_Start(frame, color, nil, nil, nil, nil, nil, nil, framelevel)
end

-- As there can be several custom styles with different glow effects be active on a unit, we have to stop all here
local function Wrapper__PixelGlow_Stop(highlight_frame)
  Addon.LibCustomGlow.ButtonGlow_Stop(highlight_frame)
  Addon.LibCustomGlow.PixelGlow_Stop(highlight_frame)
  Addon.LibCustomGlow.AutoCastGlow_Stop(highlight_frame)
	highlight_frame:Hide()
end

Addon.CUSTOM_GLOW_FUNCTIONS = {
	Button = { "ButtonGlow_Start", "ButtonGlow_Stop", 8 },
	Pixel = { "PixelGlow_Start", "PixelGlow_Stop", 3 },
	AutoCast = { "AutoCastGlow_Start", "AutoCastGlow_Stop", 4 },
}

Addon.CUSTOM_GLOW_WRAPPER_FUNCTIONS = {
	ButtonGlow_Start = Wrapper_ButtonGlow_Start,
	PixelGlow_Start = Wrapper_PixelGlow_Start,
	AutoCastGlow_Start = Wrapper_AutoCastGlow_Start,
	Glow_Stop = Wrapper__PixelGlow_Stop,
}

---------------------------------------------------------------------------------------------------
-- Functions for cooldown handling incl. OmniCC support
---------------------------------------------------------------------------------------------------

local function SetShownCooldownSwipe(self, show_cooldown_swipe, hide_omnic_cc)
  if show_cooldown_swipe then
    self:SetDrawEdge(true)
    self:SetDrawSwipe(true)
  else
    self:SetDrawEdge(false)
    self:SetDrawSwipe(false)
  end

  -- Fix for OmnniCC cooldown numbers being shown on auras
  if self.noCooldownCount ~= hide_omnic_cc then
    self.noCooldownCount = hide_omnic_cc
    -- Force an update on OmniCC cooldowns
    self:Hide()
    self:Show()
  end
end

local function SetCooldown(self, start, duration)
  if start and duration and start > 0 and duration > 0 then
    self:SetCooldown(start, duration)
  else
    self:Clear()
  end
end

Addon.CreateCooldown = function (parent, hide_omnic_cc)
  -- When the cooldown shares the frameLevel of its parent, the icon texture can sometimes render
  -- ontop of it. So it looks like it's not drawing a cooldown but it's just hidden by the icon.

  local frame = _G.CreateFrame("Cooldown", nil, parent, "ThreatPlatesCooldownSwipe")
  frame:SetAllPoints(parent.Icon)
  frame:SetReverse(true)
  frame:SetHideCountdownNumbers(true)
	frame:SetFrameLevel(parent:GetFrameLevel())
  
	frame.noCooldownCount = hide_omnic_cc

	frame.SetShownSwipe = SetShownCooldownSwipe
	frame.Set = SetCooldown

  return frame
end

--------------------------------------------------------------------------------------------------
-- General Functions
---------------------------------------------------------------------------------------------------

Addon.Clamp = function(number, min_number, max_number)
	if number <= min_number then
		return min_number
	elseif number >= max_number then
		return max_number
	else
		return number
	end
end

--------------------------------------------------------------------------------------------------
-- Utils: Handling of colors
---------------------------------------------------------------------------------------------------

-- Create a percentage-based WoW color based on integer values from 0 to 255 with optional alpha value
Addon.RGB = function(red, green, blue, alpha)
  local color = { r = red/255, g = green/255, b = blue/255 }
  if alpha then color.a = alpha end
  return color
end

Addon.RGB_P = function(red, green, blue, alpha)
  return { r = red, g = green, b = blue, a = alpha}
end

Addon.RGB_WITH_HEX = function(red, green, blue, alpha)
	local color = Addon.RGB(red, green, blue, alpha)
	color.colorStr = CreateColor(color.r, color.g, color.b, color.a):GenerateHexColor()
	return color
end

-- thanks to https://github.com/Perkovec/colorise-lua
Addon.HEX2RGB = function (hex)
  hex = hex:gsub("#","")
  return tonumber("0x"..hex:sub(1,2)), tonumber("0x"..hex:sub(3,4)), tonumber("0x"..hex:sub(5,6))
end

Addon.ClassColorAsHex = function(class)
  local str = RAID_CLASS_COLORS[class].colorStr;
  return gsub(str, "(ff)", "", 1)
end

Addon.ColorByClass = function(class_name, text)
	if class_name then
		return "|c" .. Addon.db.profile.Colors.Classes[class_name].colorStr .. text .. "|r"
	else
		return text
	end
end

-- Addon.ColorByClassUnitID = function(unitid, text)
-- 	local _, class_name = UnitClass(unitid)
-- 	return Addon.ColorByClass(class_name, text)
-- end

--------------------------------------------------------------------------------------------------
-- Utility functions
--------------------------------------------------------------------------------------------------

Addon.Meta = function(value)
	local meta
	if strlower(value) == "titleshort" then
		meta = "|cff89F559TP|r"
	else
		meta = C_AddOns.GetAddOnMetadata("TidyPlates_ThreatPlates",value)
	end
	return meta or ""
end

-- Helper Functions
Addon.STT = function(...)
	local s = {}
	local i, l
	for i = 1, select("#", ...) do
		l = select(i, ...)
		if l ~= "" then
			s[l] = true
		end
	end
	return s
end

Addon.TTS = function(s)
	local list
	for i=1,#s do
		if not list then
			list = tostring(s[i]).."\n"
		else
			local nL = s[i]
			if nL ~= "" then
				list = list..tostring(nL).."\n"
			else
				list = list..tostring(nL)
			end
		end
	end
	return list
end

Addon.Split = function(split_string)
	local result = {}
	for entry in string.gmatch(split_string, "[^;]+") do
		result[#result + 1] = entry:gsub("^%s*(.-)%s*$", "%1")
	end

	return result
end

Addon.SplitByWhitespace = function(split_string)
	local parts = {}

	for w in split_string:gmatch("%S+") do
		parts[#parts + 1] = w
	end

	return parts, #parts
end

--------------------------------------------------------------------------------------------------
-- Logging Functions
---------------------------------------------------------------------------------------------------

local function LogMessage(channel, ...)
	-- Meta("titleshort")
	if channel == "DEBUG" then
		print("|cff89F559TP|r - |cff0000ff" .. channel .. "|r:", ...)
	elseif channel == "ERROR" then
		print("|cff89F559TP|r - |cffff0000" .. channel .. "|r:", ...)
	elseif channel == "WARNING" then
		print("|cff89F559TP|r - |cffff8000" .. channel .. "|r:", ...)
	else
		print("|cff89F559TP|r:", channel, ...)
	end
end

Addon.Logging.Debug = function(...)
	if Addon.DEBUG then
		LogMessage("DEBUG", ...)
	end
end

Addon.Logging.Error = function(...)
	LogMessage("ERROR", ...)
end

Addon.Logging.Warning = function(...)
	LogMessage("WARNING", ...)
end

Addon.Logging.Info = function(...)
	if Addon.db.profile.verbose or Addon.DEBUG then
		LogMessage(...)
	end
end

Addon.Logging.Print = function(...)
	LogMessage(...)
end

--------------------------------------------------------------------------------------------------
-- Functions for working with tables
---------------------------------------------------------------------------------------------------

local function DeepCopyTable(orig)
	local orig_type = type(orig)
	local copy
	if orig_type == 'table' then
		copy = {}
		for orig_key, orig_value in next, orig, nil do
			copy[DeepCopyTable(orig_key)] = DeepCopyTable(orig_value)
		end
		setmetatable(copy, DeepCopyTable(getmetatable(orig)))
	else -- number, string, boolean, etc
		copy = orig
	end
	return copy
end

Addon.CopyTable = function(input)
	local output = {}
	for k,v in pairs(input) do
		if type(v) == "table" then
			output[k] = Addon.CopyTable(v)
		else
			output[k] = v
		end
	end
	return output
end

Addon.MergeIntoTable = function(target, source)
	if source == nil then return end

	for k,v in pairs(source) do
		if type(v) == "table" then
			target[k] = target[k] or {}
			Addon.MergeIntoTable(target[k], v)
		else
			target[k] = v
		end
	end
end

Addon.MergeDefaultsIntoTable = function(target, defaults)
	for k,v in pairs(defaults) do
		if type(v) == "table" then
			target[k] = target[k] or {}
			Addon.MergeDefaultsIntoTable(target[k], v)
		else
			target[k] = target[k] or v
		end
	end
end

Addon.ConcatTables = function(base_table, table_to_concat)
	local concat_result = Addon.CopyTable(base_table)

	for i = 1, #table_to_concat do
		concat_result[#concat_result + 1] = table_to_concat[i]
	end

	return concat_result
end

Addon.CheckTableStructure = function(reference_structure, table_to_check)
	if table_to_check == nil then
		return false
	end

	for k,v in pairs(reference_structure) do
		if table_to_check[k] == nil or type(table_to_check[k]) ~= type(v) then
			return false
		elseif type(v) == "table" then
			if not Addon.CheckTableStructure(v, table_to_check[k]) then
				return false
			end
		end
	end

	return true
end

--
-- Flattens a hierarchy of tables into a single array containing all
-- of the values.
--
Addon.FlattenTable = function(arr, ...)
	local result = {}

	local function LocalFlatten(arr)
		for _, v in ipairs(arr) do
			if type(v) == "table" then
				LocalFlatten(v)
			else
				insert(result, v)
			end
		end
	end

	LocalFlatten(arr)

	local arg = { ... }
	for i = 1, #arg do
		result[#result + 1] = arg[i]
	end

	return result
end

Addon.DebugPrintCaches = function()
	print ("Wildcard Unit Test Cache:")
	for k, v in pairs(Addon.Cache.TriggerWildcardTests) do
		print ("  " .. k .. ":", v)
	end
end
