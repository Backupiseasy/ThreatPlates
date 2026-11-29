local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------
local L = Addon.L
local GetSpecialization = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or _G.GetSpecialization
local IsSecretValueTP = Addon.IsSecretValue

-- The packager replaces the keyword in all files, including this one, so the comparison value is assembled at runtime.
-- Otherwise both sides would be replaced with the same version and debug mode would be enabled in all releases.
Addon.DEBUG = Addon.Meta("version") == "@" .. "project-version" .. "@"

local function toggleDPS()
  if Addon.db.profile.optionRoleDetectionAutomatic then
    Addon.Logging.Warning(L["Role toggle not supported because automatic role detection is enabled."])
  else
    Addon.db.char.spec[GetSpecialization()] = false
		Addon.Logging.Info(L["|cffff0000DPS Plates Enabled|r"])
		Addon.Logging.Info(L["DPS switch detected, you are now in your |cffff0000dpsing / healing|r role."])
    Addon:ForceUpdate()
  end
end

local function toggleTANK()
  if Addon.db.profile.optionRoleDetectionAutomatic then
    Addon.Logging.Warning(L["Role toggle not supported because automatic role detection is enabled."])
  else
    Addon.db.char.spec[GetSpecialization()] = true
		Addon.Logging.Info(L["|cff00ff00Tank Plates Enabled|r"])
		Addon.Logging.Info(L["Tank switch detected, you are now in your |cff00ff00tanking|r role."])
    Addon:ForceUpdate()
  end
end

SLASH_TPTPDPS1 = "/tptpdps"
SlashCmdList["TPTPDPS"] = toggleDPS
SLASH_TPTPTANK1 = "/tptptank"
SlashCmdList["TPTPTANK"] = toggleTANK

local function TPTPTOGGLE()
	if Addon.db.profile.optionRoleDetectionAutomatic then
		Addon.Logging.Warning(L["Role toggle not supported because automatic role detection is enabled."])
	else
		if Addon.GetPlayerRole() == "tank" then
			toggleDPS()
		else
			toggleTANK()
		end
	end
end

SLASH_TPTPTOGGLE1 = "/tptptoggle"
SlashCmdList["TPTPTOGGLE"] = TPTPTOGGLE

local function TPTPVERBOSE()
	if Addon.db.profile.verbose then
		Addon.Logging.Print(L["Threat Plates verbose is now |cffff0000OFF!|r"])
	else
		Addon.Logging.Print(L["Threat Plates verbose is now |cff00ff00ON!|r"])
	end
	Addon.db.profile.verbose = not Addon.db.profile.verbose
end

SLASH_TPTPVERBOSE1 = "/tptpverbose"
SlashCmdList["TPTPVERBOSE"] = TPTPVERBOSE

local function PrintHelp()
	Addon.Logging.Print(L["Usage: /tptp [options]"])
	Addon.Logging.Print(L["options:"])
	Addon.Logging.Print(L["  profile <name>          Switch the current profile to <name>"])
	Addon.Logging.Print(L["  legacy-custom-styles    Adds (legacy) default custom styles for nameplates that are deleted when migrating custom nameplates to the current format"])
	Addon.Logging.Print(L["  toggle-scripting        Enable or disable scripting support (for beta testing)"])
	Addon.Logging.Print(L["  diagnose                Prints basic information for bug reports"])
	Addon.Logging.Print(L["  diagnose code           Shows basic information for bug reports as a short code to copy"])
	Addon.Logging.Print(L["  help                    Prints this help message"])
	Addon.Logging.Print(L["  <no option>             Displays options dialog"])
	Addon.Logging.Print(L["Additional chat commands:"])
	Addon.Logging.Print(L["  /tptpverbose   Toggles addon feedback text"])
	Addon.Logging.Print(L["  /tptptoggle    Toggle Role from one to the other"])
	Addon.Logging.Print(L["  /tptpdps       Toggles DPS/Healing threat plates"])
	Addon.Logging.Print(L["  /tptptank      Toggles Tank threat plates"])
end

-- Prints the addon version and the exact WoW client version (GetBuildInfo). Meant to be pasted
-- into bug reports, so its own output always prints (not gated behind Addon.DEBUG or the verbose
-- setting) - but note the "version" command itself is only reachable via ChatCommandDebug below, which
-- IS gated behind Addon.DEBUG (only true in unpackaged/source builds, see its definition near the top of
-- this file) - so end users running a packaged release currently can't invoke it via /tptp version.
local function PrintVersion()
	local client_version, build, build_date, toc_version = GetBuildInfo()

	Addon.Logging.Print("|cff89F559Threat Plates|r: Version " .. Addon.Meta("version"))
	Addon.Logging.Print("  " .. "WoW client:", client_version, "(" .. "build", build .. ", " .. "Interface", toc_version .. ", " .. build_date .. ")")
	Addon.Logging.Print("  " .. "Expansion Level:", Addon.GetExpansionLevel())
end

---------------------------------------------------------------------------------------------------
-- /tptp diagnose: basic information for bug reports (currently focused on missing nameplates)
---------------------------------------------------------------------------------------------------

-- Other CVars that change how or whether nameplates are shown (visibility CVars are part of the visibility check)
local DIAGNOSE_CVARS = { "nameplateMaxDistance", "scriptErrors" }

-- Unit types of the visibility settings (reaction .. type) in the order of the options dialog
local DIAGNOSE_UNIT_GROUPS = {
	{ "Friendly", { "Player", "NPC", "Minion", "Pet", "Guardian", "Totem", "Minus" } },
	{ "Enemy", { "Player", "NPC", "Minion", "Pet", "Guardian", "Totem", "Minus" } },
	{ "Neutral", { "NPC", "Minus" } },
}

-- CVar that WoW checks in addition to a unit type's own CVar: without it, WoW creates no nameplates for the unit type
-- (verified in-game 2026-11: friendly minions/pets/guardians/totems depend on nameplateShowFriendlyPlayers, friendly
-- minus units on nameplateShowFriendlyNpcs)
local DIAGNOSE_PARENT_CVAR = {
	FriendlyMinion = "nameplateShowFriendlyPlayers",
	FriendlyPet = "nameplateShowFriendlyPlayers",
	FriendlyGuardian = "nameplateShowFriendlyPlayers",
	FriendlyTotem = "nameplateShowFriendlyPlayers",
	FriendlyMinus = "nameplateShowFriendlyNpcs",
	EnemyPlayer = "nameplateShowEnemies",
	EnemyNPC = "nameplateShowEnemies",
	EnemyMinion = "nameplateShowEnemies",
	EnemyPet = "nameplateShowEnemies",
	EnemyGuardian = "nameplateShowEnemies",
	EnemyTotem = "nameplateShowEnemies",
	EnemyMinus = "nameplateShowEnemies",
	NeutralNPC = "nameplateShowEnemies",
	NeutralMinus = "nameplateShowEnemies",
}

-- Options of the visibility settings that hide nameplates of units that would be shown otherwise
local DIAGNOSE_HIDE_OPTIONS = { "HideNormal", "HideBoss", "HideElite", "HideGuardian", "HideTapped", "HideFriendlyInCombat" }

-- Other addons that replace or change nameplates or enforce CVars, with their code in the diagnosis code
local DIAGNOSE_OTHER_ADDONS = {
	{ "Plater", "PL" }, { "Platynator", "PY" }, { "Kui_Nameplates", "KN" }, { "NeatPlates", "NP" }, { "TidyPlates", "TP" },
	{ "ElvUI", "EU" }, { "BetterBlizzPlates", "BB" }, { "AdvancedInterfaceOptions", "AI" },
}

-- Turns a value that may be nil or secret into a printable string. A secret value is never formatted itself, as it
-- would turn the whole chat line into "???".
local function DiagnoseValue(value)
	if IsSecretValueTP(value) then return "secret" end
	if type(value) == "number" then return (string.format("%.2f", value):gsub("%.?0+$", "")) end
	return tostring(value)
end

-- Returns whether the Threat Plates frame is anchored to Blizzard's unit frame of the nameplate: "true", "false",
-- "error", or "restricted". Frames anchored to a restricted region (e.g., Blizzard's unit frame of some nameplates
-- on clients with Midnight's API) cannot be measured: GetPoint and GetLeft throw "Can't measure restricted regions" then.
local function GetAnchoring(tp_frame, unit_frame)
	if tp_frame.IsAnchoringRestricted and tp_frame:IsAnchoringRestricted() then
		return "restricted"
	end
	local ok, _, anchor = pcall(tp_frame.GetPoint, tp_frame, 1)
	return (ok and tostring(unit_frame ~= nil and anchor == unit_frame)) or "error"
end

local function PrintPlateDiagnosis(plate, prefix)
	local unit_frame = plate.UnitFrame
	local unitid = plate.namePlateUnitToken or (unit_frame and unit_frame.unit)
	local tp_frame = plate.TPFrame

	local info = { prefix .. plate:GetName(), tostring(unitid) }

	if unitid then
		local reaction = Addon.GetUnitReactionToPlayer(unitid)
		info[#info + 1] = "reaction=" .. DiagnoseValue(reaction)
	end

	if tp_frame then
		local anchoring = GetAnchoring(tp_frame, unit_frame)
		if anchoring ~= "restricted" then
			local ok_left, left = pcall(tp_frame.GetLeft, tp_frame)
			anchoring = anchoring .. ", left=" .. ((ok_left and DiagnoseValue(left)) or "error")
		end

		info[#info + 1] = "TP: active=" .. tostring(tp_frame.Active) .. ", unit=" .. tostring(tp_frame.unit and tp_frame.unit.unitid ~= nil) ..
			", style=" .. tostring(tp_frame.stylename) .. ", shown=" .. tostring(tp_frame:IsShown()) ..
			", visible=" .. tostring(tp_frame:IsVisible()) .. ", alpha=" .. DiagnoseValue(tp_frame:GetAlpha()) ..
			", scale=" .. DiagnoseValue(tp_frame:GetScale()) .. ", anchored=" .. anchoring
	else
		info[#info + 1] = "TP: no frame"
	end

	if not unit_frame then
		info[#info + 1] = "Blizzard: no unit frame"
	elseif unit_frame:IsForbidden() then
		info[#info + 1] = "Blizzard: forbidden"
	else
		info[#info + 1] = "Blizzard: visible=" .. tostring(unit_frame:IsVisible()) .. ", TP=" .. tostring(unit_frame.ThreatPlates ~= nil)
	end

	Addon.Logging.Print(table.concat(info, " | "))
end

-- Returns "cvar=value", or nil if the CVar does not exist on this client
local function DiagnoseCVar(cvar)
	local value = cvar and GetCVar(cvar)
	return value and (cvar .. "=" .. value)
end

local function PrintSection(title)
	Addon.Logging.Print("----- " .. title .. " -----")
end

-- Returns why nameplates of the unit type are hidden, or nil if they are shown: a code for the diagnosis code, the
-- reason, and optionally a detail. Reasons are a CVar (WoW then creates no nameplate at all) or a Threat Plates
-- setting. Unit types hidden by their own CVar share one reason, so the CVar is returned as detail to be listed with it.
local function GetHiddenReason(unit_type, unit_visibility)
	local parent_cvar = DIAGNOSE_PARENT_CVAR[unit_type]
	local own_cvar = unit_visibility.CVar

	if parent_cvar and GetCVar(parent_cvar) == "0" then
		return "W", "WoW: " .. DiagnoseCVar(parent_cvar)
	elseif own_cvar and GetCVar(own_cvar) == nil then
		return "X", "WoW: CVar does not exist", own_cvar
	elseif own_cvar and GetCVar(own_cvar) == "0" then
		-- Differs from the player's setting while an automation (in combat, in instances) controls the CVar
		if unit_visibility.Show then
			return "O", "WoW: CVar=0, but Threat Plates setting is on", own_cvar
		end
		return "C", "WoW: CVar=0", own_cvar
	elseif not unit_visibility.Show then
		return "S", "Threat Plates setting is off"
	end
end

-- Prints one line per reaction with the shown and hidden unit types. Reasons why unit types are hidden are
-- numbered and listed below, as often several unit types are hidden by the same CVar.
local function PrintVisibilityDiagnosis(db)
	local visibility = db.Visibility

	PrintSection("Visibility")
	Addon.Logging.Print("WoW: " .. table.concat({
		DiagnoseCVar("nameplateShowAll") or "nameplateShowAll=n/a",
		DiagnoseCVar("nameplateShowEnemies") or "nameplateShowEnemies=n/a",
		DiagnoseCVar("nameplateShowFriendlyPlayers") or "nameplateShowFriendlyPlayers=n/a",
		DiagnoseCVar("nameplateShowFriendlyNpcs") or "nameplateShowFriendlyNpcs=n/a",
	}, ", "))
	if GetCVar("nameplateShowAll") == "0" then
		Addon.Logging.Print("Nameplates are only shown in combat (nameplateShowAll=0).")
	end

	local reasons, reason_numbers, reason_details = {}, {}, {}
	for _, group in ipairs(DIAGNOSE_UNIT_GROUPS) do
		local reaction, unit_types = group[1], group[2]

		local shown, hidden = {}, {}
		local first_number, same_reason = nil, true
		for _, unit_type in ipairs(unit_types) do
			local unit_visibility = visibility[reaction .. unit_type]
			local _, reason, detail = GetHiddenReason(reaction .. unit_type, unit_visibility)
			if reason then
				local number = reason_numbers[reason]
				if not number then
					reasons[#reasons + 1] = reason
					number = #reasons
					reason_numbers[reason] = number
					reason_details[number] = {}
				end
				if detail then
					local details = reason_details[number]
					details[#details + 1] = detail
				end
				hidden[#hidden + 1] = unit_type .. " [" .. number .. "]"
				first_number = first_number or number
				same_reason = same_reason and number == first_number
			else
				shown[#shown + 1] = unit_type
			end
		end

		local text
		if #hidden == 0 then
			text = "all shown"
		elseif #shown == 0 and same_reason then
			text = "all hidden [" .. first_number .. "]"
		elseif #shown == 0 then
			text = "all hidden: " .. table.concat(hidden, ", ")
		else
			text = "shown: " .. table.concat(shown, ", ") .. " - hidden: " .. table.concat(hidden, ", ")
		end
		Addon.Logging.Print(reaction .. ": " .. text)
	end
	for number, reason in ipairs(reasons) do
		local details = reason_details[number]
		Addon.Logging.Print("  [" .. number .. "] " .. reason .. ((#details > 0 and (": " .. table.concat(details, ", "))) or ""))
	end

	local hide_options = {}
	for _, option in ipairs(DIAGNOSE_HIDE_OPTIONS) do
		if visibility[option] then
			hide_options[#hide_options + 1] = option
		end
	end
	Addon.Logging.Print("Hidden by option: " .. ((#hide_options > 0 and table.concat(hide_options, ", ")) or "none"))

	if db.ShowFriendlyBlizzardNameplates or db.ShowEnemyBlizzardNameplates then
		Addon.Logging.Print("Blizzard's nameplates instead of Threat Plates: friendly=" .. tostring(db.ShowFriendlyBlizzardNameplates) ..
			", enemy=" .. tostring(db.ShowEnemyBlizzardNameplates))
	end

	local automation = db.Automation
	Addon.Logging.Print("Automation: friendly=" .. tostring(automation.FriendlyUnits) .. ", enemy=" .. tostring(automation.EnemyUnits) ..
		", show friendly in instances=" .. tostring(automation.ShowFriendlyUnitsInInstances) ..
		", hide friendly in instances=" .. tostring(automation.HideFriendlyUnitsInInstances))
end

local function IsThreatPlatesError(text)
	return type(text) == "string" and not IsSecretValueTP(text) and text:find(ADDON_NAME, 1, true) ~= nil
end

-- Counts the errors caught by !BugGrabber in the current session whose message or stack contains Threat Plates'
-- folder name. Returns the number of different errors and how often they occurred in total.
local function CountThreatPlatesErrors(bug_grabber)
	local session = bug_grabber:GetSessionId()
	local errors, occurrences = 0, 0
	for _, err in ipairs(bug_grabber:GetDB() or {}) do
		if err.session == session and (IsThreatPlatesError(err.message) or IsThreatPlatesError(err.stack)) then
			errors = errors + 1
			occurrences = occurrences + (tonumber(err.counter) or 1)
		end
	end
	return errors, occurrences
end

-- Returns how Lua errors are shown: "BugGrabber" (with the number of different errors of Threat Plates in this
-- session and how often they occurred, or nil if they cannot be counted), "ScriptErrors" or "None". Without
-- scriptErrors (off by default) or an error-catching addon, Lua errors are not shown at all.
local function GetLuaErrorState()
	local bug_grabber = _G.BugGrabber
	if bug_grabber then
		if bug_grabber.GetDB and bug_grabber.GetSessionId then
			local ok, errors, occurrences = pcall(CountThreatPlatesErrors, bug_grabber)
			if ok then
				return "BugGrabber", errors, occurrences
			end
		end
		return "BugGrabber"
	elseif GetCVar("scriptErrors") == "1" then
		return "ScriptErrors"
	else
		return "None"
	end
end

local function PrintLuaErrorDiagnosis()
	PrintSection("Lua errors")

	local state, errors, occurrences = GetLuaErrorState()
	if state == "BugGrabber" then
		if not errors then
			Addon.Logging.Print("Caught by !BugGrabber - errors of Threat Plates: unknown")
		elseif errors == 0 then
			Addon.Logging.Print("Caught by !BugGrabber - errors of Threat Plates in this session: none")
		else
			Addon.Logging.Warning("Errors of Threat Plates in this session: " .. errors .. " (occurred " .. occurrences ..
				" times). Please post them (e.g., from BugSack) with your bug report.")
		end
	elseif state == "ScriptErrors" then
		Addon.Logging.Print("Shown by WoW (scriptErrors=1)")
	else
		Addon.Logging.Warning("Lua errors are not shown. Install BugSack and !BugGrabber or enable them with \"/console scriptErrors 1\" and reload the UI, then check for errors.")
	end
end

-- Part of the diagnosis code for Lua errors: "b<errors>x<occurrences>" or "b?" (!BugGrabber), "s" (scriptErrors=1)
-- or "-" (not shown)
local function GetLuaErrorCode()
	local state, errors, occurrences = GetLuaErrorState()
	if state == "BugGrabber" then
		return (errors and ("b" .. errors .. "x" .. occurrences)) or "b?"
	elseif state == "ScriptErrors" then
		return "s"
	else
		return "-"
	end
end

local function BoolCode(value)
	return (value and "1") or "0"
end

local function CVarCode(cvar)
	return GetCVar(cvar) or "-"
end

-- Diagnosis code: all information of the diagnosis in one short line that users can copy into bug reports.
-- The code is compressed and encoded with LibDeflate (CompressDeflate, EncodeForPrint); Source/decode_diagnosis_code.py
-- decodes it. Decoded format, parts separated by ";":
--   d=<format version>, currently 1
--   tp=<Threat Plates version>, wow=<client version>.<build>, x=<expansion level>
--   s=<addon enabled><in combat>,<instance type>
--   cv=<nameplateShowAll><nameplateShowEnemies><nameplateShowFriendlyPlayers><nameplateShowFriendlyNpcs>,<nameplateMaxDistance>,<scriptErrors> ("-": CVar does not exist)
--   v=<friendly>.<enemy>.<neutral>: one character per unit type in the order of DIAGNOSE_UNIT_GROUPS: 1 shown,
--     W parent CVar=0, C own CVar=0, O own CVar=0 but Threat Plates setting on, X own CVar does not exist, S Threat Plates setting off
--   h=<letters of the enabled hide options in DIAGNOSE_HIDE_OPTIONS> ("-": none)
--   b=<Blizzard's nameplates for friendly units><for enemy units>
--   a=<friendly automation><enemy automation><show friendly in instances><hide friendly in instances> (N none, S show in combat, H hide in combat)
--   o=<codes of other addons in DIAGNOSE_OTHER_ADDONS> ("-": none)
--   n=<nameplates>,<TP active>,<TP visible>,<Blizzard visible>,<TP not anchored to Blizzard's unit frame>
--   t=<target exists><target has nameplate>
--   e=<Lua errors, see GetLuaErrorCode>
local AUTOMATION_CODES = { NONE = "N", SHOW_COMBAT = "S", HIDE_COMBAT = "H" }

local function GetVisibilityCode(visibility)
	local groups = {}
	for _, group in ipairs(DIAGNOSE_UNIT_GROUPS) do
		local reaction, codes = group[1], {}
		for _, unit_type in ipairs(group[2]) do
			codes[#codes + 1] = GetHiddenReason(reaction .. unit_type, visibility[reaction .. unit_type]) or "1"
		end
		groups[#groups + 1] = table.concat(codes)
	end
	return table.concat(groups, ".")
end

local function GetNameplatesCode(plates)
	local active, tp_visible, blizzard_visible, not_anchored = 0, 0, 0, 0
	for _, plate in ipairs(plates) do
		local tp_frame, unit_frame = plate.TPFrame, plate.UnitFrame
		if tp_frame then
			active = active + ((tp_frame.Active and 1) or 0)
			tp_visible = tp_visible + ((tp_frame:IsVisible() and 1) or 0)
			not_anchored = not_anchored + ((GetAnchoring(tp_frame, unit_frame) == "false" and 1) or 0)
		end
		if unit_frame and not unit_frame:IsForbidden() and unit_frame:IsVisible() then
			blizzard_visible = blizzard_visible + 1
		end
	end
	return #plates .. "," .. active .. "," .. tp_visible .. "," .. blizzard_visible .. "," .. not_anchored
end

local function GetDiagnosisCode(db, plates, target_plate, lua_errors_code)
	local client_version, build = GetBuildInfo()
	local _, instance_type = IsInInstance()

	local parts = {
		"d=1",
		"tp=" .. tostring(Addon.Meta("version")),
		"wow=" .. client_version .. "." .. build,
		"x=" .. tostring(Addon.GetExpansionLevel()),
		"s=" .. BoolCode(TidyPlatesThreat:IsEnabled()) .. BoolCode(InCombatLockdown()) .. "," .. tostring(instance_type),
		"cv=" .. CVarCode("nameplateShowAll") .. CVarCode("nameplateShowEnemies") .. CVarCode("nameplateShowFriendlyPlayers") ..
			CVarCode("nameplateShowFriendlyNpcs") .. "," .. CVarCode("nameplateMaxDistance") .. "," .. CVarCode("scriptErrors"),
	}

	if db then
		local visibility, automation = db.Visibility, db.Automation

		local hide_options = {}
		for _, option in ipairs(DIAGNOSE_HIDE_OPTIONS) do
			if visibility[option] then
				hide_options[#hide_options + 1] = option:sub(5, 5)
			end
		end

		parts[#parts + 1] = "v=" .. GetVisibilityCode(visibility)
		parts[#parts + 1] = "h=" .. ((#hide_options > 0 and table.concat(hide_options)) or "-")
		parts[#parts + 1] = "b=" .. BoolCode(db.ShowFriendlyBlizzardNameplates) .. BoolCode(db.ShowEnemyBlizzardNameplates)
		parts[#parts + 1] = "a=" .. (AUTOMATION_CODES[automation.FriendlyUnits] or "?") .. (AUTOMATION_CODES[automation.EnemyUnits] or "?") ..
			BoolCode(automation.ShowFriendlyUnitsInInstances) .. BoolCode(automation.HideFriendlyUnitsInInstances)
	else
		parts[#parts + 1] = "v=?"
	end

	local other_addons = {}
	for _, other_addon in ipairs(DIAGNOSE_OTHER_ADDONS) do
		if C_AddOns.IsAddOnLoaded(other_addon[1]) then
			other_addons[#other_addons + 1] = other_addon[2]
		end
	end
	parts[#parts + 1] = "o=" .. ((#other_addons > 0 and table.concat(other_addons, ",")) or "-")

	parts[#parts + 1] = "n=" .. GetNameplatesCode(plates)
	parts[#parts + 1] = "t=" .. BoolCode(UnitExists("target")) .. BoolCode(target_plate ~= nil)
	parts[#parts + 1] = "e=" .. lua_errors_code

	return table.concat(parts, ";")
end

-- Shows the diagnosis code selected in an edit box, as text in the chat frame cannot be copied
StaticPopupDialogs["ThreatPlatesDiagnosisCode"] = {
	preferredIndex = 3,
	text = "Threat Plates diagnosis code - press Ctrl+C to copy it:",
	button1 = CLOSE,
	hasEditBox = true,
	editBoxWidth = 350,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	OnShow = function(dialog, data)
		local edit_box = dialog:GetEditBox()
		edit_box:SetText(data)
		edit_box:HighlightText()
		edit_box:SetFocus()
	end,
	EditBoxOnEnterPressed = function(edit_box) edit_box:GetParent():Hide() end,
	EditBoxOnEscapePressed = function(edit_box) edit_box:GetParent():Hide() end,
}

local function PrintNameplateDiagnosis()
	PrintVersion()

	PrintSection("General")
	local db = Addon.db and Addon.db.profile
	local _, instance_type = IsInInstance()
	Addon.Logging.Print("Addon enabled:", tostring(TidyPlatesThreat:IsEnabled()), "- Instance:", tostring(instance_type),
		"- Combat:", tostring(InCombatLockdown()))

	local cvar_values = {}
	for _, cvar in ipairs(DIAGNOSE_CVARS) do
		cvar_values[#cvar_values + 1] = DiagnoseCVar(cvar) or (cvar .. "=n/a")
	end
	Addon.Logging.Print("CVars:", table.concat(cvar_values, ", "))

	local other_addons = {}
	for _, other_addon in ipairs(DIAGNOSE_OTHER_ADDONS) do
		if C_AddOns.IsAddOnLoaded(other_addon[1]) then
			other_addons[#other_addons + 1] = other_addon[1]
		end
	end
	Addon.Logging.Print("Other addons:", (#other_addons > 0 and table.concat(other_addons, ", ")) or "none")

	if db then
		PrintVisibilityDiagnosis(db)
	else
		PrintSection("Visibility")
		Addon.Logging.Print("Settings: not loaded")
	end

	PrintSection("Nameplates")
	local plates = C_NamePlate.GetNamePlates()
	local target_plate = C_NamePlate.GetNamePlateForUnit("target")
	Addon.Logging.Print("Nameplates:", #plates, "- Target:", tostring(UnitExists("target")), "- Target has nameplate:", tostring(target_plate ~= nil))

	if target_plate then
		PrintPlateDiagnosis(target_plate, "* ")
	end
	for _, plate in ipairs(plates) do
		if plate ~= target_plate then
			PrintPlateDiagnosis(plate, "- ")
		end
	end

	PrintLuaErrorDiagnosis()
end

-- /tptp diagnose code: shows only the diagnosis code, in a dialog to copy it
local function ShowDiagnosisCode()
	local db = Addon.db and Addon.db.profile
	local code = GetDiagnosisCode(db, C_NamePlate.GetNamePlates(), C_NamePlate.GetNamePlateForUnit("target"), GetLuaErrorCode())

	local LibDeflate = LibStub:GetLibrary("LibDeflate")
	code = LibDeflate:EncodeForPrint(LibDeflate:CompressDeflate(code, { level = 9 }))

	StaticPopup_Show("ThreatPlatesDiagnosisCode", nil, nil, code)
end

local function SearchDBForString(db, prefix, keyword)
  for key, value in pairs(db) do
    local search_text = prefix .. "." .. key
    if type(value) == "table" then
      SearchDBForString(db[key], search_text, keyword )
    else
      if string.match(string.lower(search_text), keyword) then
				Addon.Logging.Print(search_text, "=", value)
      end
    end
  end
end

local function ChatCommandDebug(cmd_list)
	local command = cmd_list[1]
	
	if command == "version" then
		PrintVersion()
	elseif command == "searchdb" then
		Addon.Logging.Print("|cff89F559Threat Plates|r: Searching settings:")
		SearchDBForString(Addon.db.profile, "<Profile>", string.lower(cmd_list[2]))
		SearchDBForString(Addon.db.global, "<Profile>", string.lower(cmd_list[2]))
	elseif command == "unit" then
		if UnitExists("target") then
			Addon.Debug.PrintUnit("target")
		elseif UnitExists("mouseover") then
			Addon.Debug.PrintUnit("mouseover")
		end
	elseif command == "cache" then
		Addon.Debug.PrintCaches()
	elseif command == "debug" then
		local component_name = cmd_list[2]
		if not component_name then return end

		Addon.Logging.Debug(component_name .. ":")
		local widget = Addon.Widgets.Widgets[component_name]
		if widget then 
			widget:PrintDebug(cmd_list[3])
		elseif component_name == "WidgetHandler" then
			Addon:DebugWidgetHandler()
		elseif component_name == "EventService" then
			Addon:PrintEventService()
		elseif component_name == "Color" then 
			Addon.Color.PrintDebug()
		end
	elseif command == "custom-styles" then
		for k, v in pairs(Addon.db.profile.uniqueSettings) do
			Addon.Logging.Debug("Style:", k, "=>", v.Trigger.Type, " - ", v.Trigger[v.Trigger.Type].Input or "nil" )
		end
	elseif command == "guid" then
		local plate = C_NamePlate.GetNamePlateForUnit("target")
		if not plate then return end

		local guid = UnitGUID(plate.TPFrame.unit.unitid)
		local _, _,  _, _, _, npc_id = strsplit("-", guid)

		Addon.Logging.Debug(plate.TPFrame.unit.name, " => NPC-ID:", npc_id, "=>", guid)
	-- elseif command == "event" then
	-- 	Addon.Logging.Info("|cff89F559Threat Plates|r: Event publishing overview:")
	-- 	Addon:PrintEventService()
	elseif command == "cleanup-custom-styles" then
		local input = Addon.db.profile.uniqueSettings
		for i = #input, 1 , -1 do
			local custom_style = input[i]
			Addon.Logging.Debug(i, type(i), custom_style.Trigger.Type, custom_style.Trigger.Name.Input)
			if custom_style.Trigger.Type == "Name" and custom_style.Trigger.Name.Input == "<Enter name here>" then
				table.remove(input, i)
				Addon.Logging.Debug("Removing", i)
			end
		end			
	elseif command == "version-history" then
		-- Ad-hoc checks for Addon.CurrentVersionIsOlderThan, kept as a manual test since there is no
		-- automated test runner for this addon (see CLAUDE.md).
		Addon.Logging.Debug("10.2.11 < 10.3.0:", Addon.CurrentVersionIsOlderThan("10.2.11", "10.3.0"))
		Addon.Logging.Debug("10.2.11 < 10.3.0-beta2:", Addon.CurrentVersionIsOlderThan("10.2.11", "10.3.0-beta2"))
		Addon.Logging.Debug("10.3.0-beta2 < 9.3.0:", Addon.CurrentVersionIsOlderThan("10.3.0-beta2", "10.3.0"))
		Addon.Logging.Debug("10.3.0-beta2 < 10.3.0-beta3:", Addon.CurrentVersionIsOlderThan("10.3.0-beta2", "10.3.0-beta3"))
	elseif command == "reaction" then
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    if not plate then return end
    local unit = plate.TPFrame.unit

		Addon.Logging.Debug("Name:", unit.name)
		Addon.Logging.Debug("  Reaction:", unit.reaction)
		Addon.Logging.Debug("    UnitReaction:", Addon.GetUnitReactionToPlayer("target"))
    Addon.Logging.Debug("    UnitCanAttack = ", UnitCanAttack("target", "player"))
    Addon.Logging.Debug("    UnitIsFriend = ", UnitIsFriend("target", "player"))
		Addon.Logging.Debug("    UnitSelectionColor = ", UnitSelectionColor("target"))
		Addon.Logging.Debug("    UnitIsPVP = ", UnitIsPVP("target"))
		if not Addon.IS_CLASSIC and not Addon.IS_TBC_CLASSIC and not Addon.IS_WRATH_CLASSIC then
			Addon.Logging.Debug("    UnitSelectionType = ", UnitSelectionType("target"))
		end
	elseif command == "auras" then
		-- Temporary diagnostic: dumps the same aura fields ProcessAllUnitAuras() in AurasWidget.lua reads,
		-- to check whether nameplateShowAll/nameplateShowPersonal are actually populated by the client.
		if not C_UnitAuras or not C_UnitAuras.GetAuraSlots then
			Addon.Logging.Debug("C_UnitAuras.GetAuraSlots not available on this client.")
			return
		end

		local unitid = "target"
		Addon.Logging.Debug("Auras for", UnitName(unitid) or unitid, "- WOW_FEATURE_BLIZZARD_AURA_FILTER =", Addon.WOW_FEATURE_BLIZZARD_AURA_FILTER)

		for _, filter in ipairs({ "HARMFUL", "HELPFUL" }) do
			Addon.Logging.Debug("--", filter, "--")
			local continuation_token
			repeat
				local slots = { C_UnitAuras.GetAuraSlots(unitid, filter, 40, continuation_token) }
				continuation_token = slots[1]

				for i = 2, #slots do
					local aura = C_UnitAuras.GetAuraDataBySlot(unitid, slots[i])
					if aura then
						Addon.Logging.Debug(string.format("  %s (spellId=%s)", tostring(aura.name), tostring(aura.spellId)))
						Addon.Logging.Debug("    nameplateShowAll:", aura.nameplateShowAll)
						Addon.Logging.Debug("    nameplateShowPersonal:", aura.nameplateShowPersonal)
						Addon.Logging.Debug("    isBossAura:", aura.isBossAura, " isStealable:", aura.isStealable)
						Addon.Logging.Debug("    sourceUnit:", aura.sourceUnit, " duration:", aura.duration)

						-- Checks whether the modern aura filter tokens used in AurasWidgetMidnight.lua (PLAYER,
						-- RAID, INCLUDE_NAME_PLATE_ONLY, EXTERNAL_DEFENSIVE, CROWD_CONTROL, RAID_IN_COMBAT,
						-- RAID_PLAYER_DISPELLABLE, BIG_DEFENSIVE, IMPORTANT) are also usable on this client.
						if C_UnitAuras.IsAuraFilteredOutByInstanceID then
							for _, token in ipairs({
								"PLAYER", "RAID", "INCLUDE_NAME_PLATE_ONLY", "EXTERNAL_DEFENSIVE", "CROWD_CONTROL",
								"RAID_IN_COMBAT", "RAID_PLAYER_DISPELLABLE", "BIG_DEFENSIVE", "IMPORTANT",
							}) do
								local call_ok, is_filtered_out = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, unitid, aura.auraInstanceID, filter .. "|" .. token)
								if call_ok then
									Addon.Logging.Debug("    " .. token .. ":", not is_filtered_out)
								else
									Addon.Logging.Debug("    " .. token .. " errored:", is_filtered_out)
								end
							end
						else
							Addon.Logging.Debug("    C_UnitAuras.IsAuraFilteredOutByInstanceID not available on this client.")
						end
					end
				end
			until continuation_token == nil
		end
	elseif command == "threat" then
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    if not plate then return end
    local unit = plate.TPFrame.unit

		Addon.Logging.Info("    Player:", UnitDetailedThreatSituation("player", unit.unitid))
    Addon.Logging.Info("    Pet:", UnitDetailedThreatSituation("pet", unit.unitid))
    Addon.Logging.Info("    Combat State:", _G.UnitAffectingCombat("player"), "-", _G.UnitAffectingCombat("pet"))
    Addon.Logging.Info("    ThreatLevel:", unit.ThreatLevel)
    Addon.Logging.Info("    InCombat:", unit.InCombat)
    Addon.Logging.Info("    Threat.ShowFeedback:", Addon.Threat.ShowFeedback(unit))
    Addon.Logging.Info("    Style.GetThreatStyle:", Addon.Style.GetThreatStyle(unit))
		local color = Addon.Color.GetThreatColor(unit)
		if color then
			Addon.Logging.Info("    GetThreatColor:", color.r, color.g, color.b)
		end
	elseif command == "role" then
		local spec_roles = Addon.db.char.spec
		for i, is_tank in pairs(spec_roles) do
			Addon.Logging.Debug(i, "=", is_tank)
		end

		local spec_roles = Addon.db.char.spec
		if #spec_roles + 1 ~= GetNumSpecializations() then
			for i = 1, GetNumSpecializations() do
				local is_tank = spec_roles[i]
				if is_tank == nil then
					local id, spec_name, _, _, role = GetSpecializationInfo(i)
					local role = (role == "TANK" and true) or false
					spec_roles[i] = role
					Addon.Logging.Debug("Role", i, " => ", is_tank, " to ", role)
				else
					Addon.Logging.Debug("Role", i, " => ", is_tank)
				end
			end
		end
	elseif command == "restrictions" then
		local cvar_type = cmd_list[2]
		local all = {
			"secretCombatRestrictionsForced",
			"secretEncounterRestrictionsForced",
			"secretChallengeModeRestrictionsForced",
			"secretPvPMatchRestrictionsForced",
			"secretMapRestrictionsForced",
		}

		-- If we're in combat, bail out once before making any changes
		if InCombatLockdown() then
			Addon.Logging.Warning("We're unable to change this while in combat")
			return
		end

		-- If no type specified, set all CVars to false
		if not cvar_type then
			for _, name in ipairs(all) do
				SetCVar(name, 0)
			end
			Addon.Logging.Info("All restriction CVars are now |cffff0000OFF!|r") 
			return
		end

		local map_type = {
			combat = "secretCombatRestrictionsForced",
			encounter = "secretEncounterRestrictionsForced",
			challenge = "secretChallengeModeRestrictionsForced",
			pvp = "secretPvPMatchRestrictionsForced",
			map = "secretMapRestrictionsForced",
		}
		local target_cvar = map_type[string.lower(cvar_type)]
		if not target_cvar then
			Addon.Logging.Error("Unknown restrictions type: " .. (cvar_type or ""))
			Addon.Logging.Print("Valid types: combat, encounter, challenge, pvp, map") 
			return
		end

		local selected_on = GetCVar(target_cvar) == "1"

		for _, name in ipairs(all) do
			SetCVar(name, (name == target_cvar and not selected_on) and 1 or 0)
		end

		if selected_on then
			Addon.Logging.Info("All restriction CVars are now |cffff0000OFF!|r") 
		else
			Addon.Logging.Info("Set restriction: " .. cvar_type)
		end
	elseif command == "test" then
    local plate = C_NamePlate.GetNamePlateForUnit("target", true)
    if not plate then return end

		Addon.Logging.Debug("Addon.UnitIsTarget:", Addon.UnitIsTarget)
		Addon.Logging.Debug("Addon.UnitIsUnit:", Addon.UnitIsUnit)
	else
		Addon.Logging.Error("Unknown option: " .. command)
		PrintHelp()
	end
end

-- Command: /tptp
function TidyPlatesThreat:ChatCommand(input)
	local cmd_list = Addon.SplitByWhitespace(input)

	local command = cmd_list[1]
	if not command or command == "" then
		Addon:OpenOptions()
	elseif command == "help" then
		PrintHelp()
	elseif command == "diagnose" then
		if cmd_list[2] == "code" then
			ShowDiagnosisCode()
		else
			PrintNameplateDiagnosis()
		end
	elseif command == "legacy-custom-styles" then
		Addon.RestoreLegacyCustomNameplates()
	elseif command == "profile" then
		local profile_name = cmd_list[2]
		if profile_name and profile_name ~= "" then
			-- Check if profile exists
			if Addon.db.profiles[profile_name] then
				Addon.db:SetProfile(profile_name)
			else
				Addon.Logging.Error(L["|cff89F559Threat Plates|r: Unknown profile: "] .. profile_name)
			end
		else
			Addon.Logging.Error(L["|cff89F559Threat Plates|r: No profile specified"])
		end
	elseif command == "toggle-scripting" then
		Addon.db.global.ScriptingIsEnabled = not Addon.db.global.ScriptingIsEnabled
		if Addon.db.global.ScriptingIsEnabled then
			Addon.Logging.Info(L["Scriping for custom styles for nameplates is now |cff00ff00enabled!|r."])
		else
			Addon.Logging.Info(L["Scriping for custom styles for nameplates is now |cffff0000disabled!|r."])
		end
		Addon.UpdateCustomStyles()
		TidyPlatesThreat:ConfigTableChanged()
--	elseif command == "toggle-view-friendly-units" then
--		TidyPlatesThreat:ToggleNameplateModeFriendlyUnits()
--	elseif command == "toggle-view-neutral-units" then
--		TidyPlatesThreat:ToggleNameplateModeNeutralUnits()
--	elseif command == "toggle-view-enemy-units" then
--		TidyPlatesThreat:ToggleNameplateModeEnemyUnits()
	elseif command == "clickable-area" then
		for unitid, plate in pairs(C_NamePlate.GetNamePlates()) do				
			if not plate._TPBackground then				
				plate._TPBackground = _G.CreateFrame("Frame", nil, plate, Addon.BackdropTemplate)
				plate._TPBackground:SetBackdrop({
					bgFile = Addon.PATH_ARTWORK .. "TP_WhiteSquare.tga",
					edgeFile = Addon.PATH_ARTWORK .. "TP_WhiteSquare.tga",
					edgeSize = 2,
					insets = { left = 0, right = 0, top = 0, bottom = 0 },
				})
				plate._TPBackground:SetBackdropColor(0,0,0,.3)
				plate._TPBackground:SetBackdropBorderColor(0, 0, 0, 0.8)
			end
				
			plate._TPBackground:ClearAllPoints()
			plate._TPBackground:SetParent(plate)
			plate._TPBackground:SetAllPoints(plate.UnitFrame)
			plate._TPBackground:Show()
		end	
	
	elseif Addon.DEBUG then
		ChatCommandDebug(cmd_list)
	else
		Addon.Logging.Error(L["Unknown option: "] .. command)
		PrintHelp()
	end
end