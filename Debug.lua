local ADDON_NAME, Addon = ...

-- Lua APIs

-- WoW APIs
local LoadAddOn = C_AddOns and C_AddOns.LoadAddOn or _G.LoadAddOn
local IsAddOnLoaded = C_AddOns.IsAddOnLoaded
local GetSpecialization = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or _G.GetSpecialization
local GetSpecializationInfo = C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo or _G.GetSpecializationInfo

-- ThreatPlates APIs
local Debug = Addon.Debug
local Meta = Addon.Meta

-- Addon.IsSecretValue is defined later in the load order (Compatibility.lua), so it is looked up on each call
local function IsSecretValueTP(value)
	return Addon.IsSecretValue(value)
end

--------------------------------------------------------------------------------------------------
-- Local variables
---------------------------------------------------------------------------------------------------

--------------------------------------------------------------------------------------------------
-- Debug tools
---------------------------------------------------------------------------------------------------

Debug.Dump = function(value, index)
  if not IsAddOnLoaded("Blizzard_DebugTools") then
    LoadAddOn("Blizzard_DebugTools")
  end
  local i
  if index and type(index) == "number" then
    i = index
  else
    i = 1
  end
  DevTools_Dump(value, i)
end

--------------------------------------------------------------------------------------------------
-- Debug Functions
---------------------------------------------------------------------------------------------------

local function Print(...)
  print (Meta("titleshort") .. "-Debug:", ...)
end

-- Function from: https://coronalabs.com/blog/2014/09/02/tutorial-printing-table-contents/
function Debug:PrintTable(data)
  if not Addon.DEBUG then return end

  local print_r_cache = {}

  local function sub_print_r(data,indent)
    if (print_r_cache[tostring(data)]) then
      Addon.Logging.Debug(indent.."*"..tostring(data))
    else
      print_r_cache[tostring(data)]=true
      if (type(data)=="table") then
        for pos,val in pairs(data) do
          if (type(val)=="table") then
            Addon.Logging.Debug(indent.."["..tostring(pos).."] => "..tostring(data).." {")
            sub_print_r(val,indent..string.rep(" ",string.len(tostring(pos))+8))
            Addon.Logging.Debug(indent..string.rep(" ",string.len(tostring(pos))+6).."}")
          elseif (type(val)=="string") then
            Addon.Logging.Debug(indent.."["..tostring(pos)..'] => "'..val..'"')
          else
            Addon.Logging.Debug(indent.."["..tostring(pos).."] => "..tostring(val))
          end
        end
      else
        Addon.Logging.Debug(indent..tostring(data))
      end
    end
  end

  if (type(data)=="table") then
    Addon.Logging.Debug(tostring(data).." {")
    sub_print_r(data,"  ")
    Addon.Logging.Debug("}")
  else
    sub_print_r(data,"  ")
  end
end

function Debug:PrintUnitData(unit, text)
  if Addon.DEBUG then
    Addon.Logging.Debug((unit.name or "<nil>") .. ":", text)
  end
end

function Debug:ColorToString(color, ...)
  local r, b, g, a
  if not color then
    return "(nil)"
  elseif type(color) == "table" then
    r, b, g, a = color.r, color.g, color.b, color.a
  else
    r, b, g, a = color, ...
  end



  if a then
    r, b, g, a = ceil(r * 255), ceil(g * 255), ceil(b * 255), ceil(a * 255)
    return string.format("%i / %i / %i / %i", r, g, b, a)
  else
    r, b, g = ceil(r * 255), ceil(g * 255), ceil(b * 255)
    return string.format("%i / %i / %i", r, g, b)
  end
end

function Debug:TableSize(table)
  local size = 0

  if type(table) == "table" then
    for key, _ in pairs(table) do
      size = size + 1
    end
  end

  return size
end

Addon.Debug.PrintCaches = function()
	print ("Wildcard Unit Test Cache:")
	for k, v in pairs(Addon.Cache.TriggerWildcardTests) do
		print ("  " .. k .. ":", v)
	end
end

-- Lines of the diagnosis if it is shown in a window (/tptp diagnose window), nil if it is printed to the chat
local OutputLines

-- Adds a line to the output for the window. Color codes are removed, as they would be part of the copied text.
local function AddOutputLine(prefix, ...)
	local texts = {}
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		texts[i] = (IsSecretValueTP(value) and "secret") or tostring(value)
	end

	-- "||" is an escaped "|" and not the start of a color code
	local text = table.concat(texts, " "):gsub("||", "\001"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\001", "||")
	OutputLines[#OutputLines + 1] = prefix .. text
end

local function PrintLine(...)
	if OutputLines then
		AddOutputLine("", ...)
	else
		Addon.Logging.Print(...)
	end
end

local function PrintWarning(...)
	if OutputLines then
		AddOutputLine("WARNING: ", ...)
	else
		Addon.Logging.Warning(...)
	end
end

-- Prints the addon version and the exact WoW client version (GetBuildInfo). Meant to be pasted
-- into bug reports, so its own output always prints (not gated behind Addon.DEBUG or the verbose
-- setting) - but note the "version" command itself is only reachable via ChatCommandDebug in Commands.lua, which
-- IS gated behind Addon.DEBUG (only true in unpackaged/source builds, see its definition near the top of
-- Commands.lua) - so end users running a packaged release can only see it as part of /tptp diagnose.
local function PrintVersion()
	local client_version, build, build_date, toc_version = GetBuildInfo()

	PrintLine("|cff89F559Threat Plates|r: Version " .. Addon.Meta("version"))
	PrintLine("  " .. "WoW client:", client_version, "(" .. "build", build .. ", " .. "Interface", toc_version .. ", " .. build_date .. ")")
	PrintLine("  " .. "Expansion Level:", Addon.GetExpansionLevel())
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

-- A frame without position (e.g., anchored to a released unit frame) is not drawn. Frames anchored to a restricted
-- region cannot be measured, so they are never reported.
local function HasNoPosition(tp_frame, anchoring)
	if anchoring == "restricted" then return false end
	local ok, left = pcall(tp_frame.GetLeft, tp_frame)
	return not ok or left == nil
end

-- On clients with Midnight's API, a protected Blizzard unit frame is not hidden, but detached from the nameplate
-- (SetParent(nil) and no anchors, see SetShownBlizzardPlate). It's not drawn then, although it still counts as visible.
local function IsBlizzardPlateVisible(unit_frame)
	return unit_frame:IsVisible() and unit_frame:GetParent() ~= nil
end

-- Returns whether both units are the same, or nil if that is secret. Addon.UnitIsUnit returns false then, which would
-- be reported as a deviation.
local function CompareUnits(unitid, other_unitid)
	local result = UnitIsUnit(unitid, other_unitid)
	if IsSecretValueTP(result) then return nil end
	return (result and true) or false
end

local function GetPlateUnit(plate)
	return plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
end

local function AddDeviation(deviations, code, text)
	deviations[#deviations + 1] = text
	deviations.codes[#deviations.codes + 1] = code
end

-- Returns whether both values can be compared (neither is secret) and differ
local function DiffersAndComparable(value, other_value)
	return not IsSecretValueTP(value) and not IsSecretValueTP(other_value) and value ~= other_value
end

-- Fields of Threat Plates' unit data that are used in Lua logic (comparisons, boolean tests, table keys). They must
-- never be secret, otherwise Lua errors like "attempt to perform boolean test on a secret boolean value" or "table
-- index is secret" occur [GH-641, GH-644, GH-664, GH-677, GH-724, GH-744]. Fields that are secret by design on clients
-- with Midnight's API (name, health, guid, CastIsNotInterruptible, TargetMarkerIcon, ...) are not listed.
local UNIT_FIELDS_NEVER_SECRET = {
	"unitid", "reaction", "type", "class", "classification", "isBoss", "isElite", "isRare", "IsBossOrRare", "style",
	"ThreatLevel", "isTarget", "IsFocus", "isMouseover", "IsSoftTarget", "isCasting", "IsInterrupted", "IsTapDenied", "CanAttack",
}

-- Flags of Threat Plates' unit data that must match the meta unit the unit currently is
local UNIT_META_FLAGS = {
	{ "isTarget", "target" }, { "IsFocus", "focus" }, { "isMouseover", "mouseover" },
	{ "IsSoftEnemyTarget", "softenemy" }, { "IsSoftFriendTarget", "softfriend" }, { "IsSoftInteractTarget", "softinteract" },
}

-- Returns whether the unit is currently casting or channeling a spell that Threat Plates shows a castbar for
-- (no trade skill). Returns nil if that cannot be determined: secret trade skill flag, or a channeled spell on Classic
-- Era that WoW does not report, but Threat Plates shows a castbar for (see UnitChannelInfo in Nameplate.lua).
local function UnitIsCasting(unitid, unit)
	local name, _, _, _, _, is_trade_skill = UnitCastingInfo(unitid)
	if name then
		if IsSecretValueTP(is_trade_skill) then return nil end
		return not is_trade_skill
	end
	if UnitChannelInfo(unitid) then return true end
	if unit.ChannelEventSpellID then return nil end
	return false
end

-- Compares Threat Plates' data of an active nameplate with the unit's current data. Deviations mean that an update
-- was missed, e.g., because WoW reassigned the nameplate to another unit without NAME_PLATE_UNIT_REMOVED [GH-731],
-- or a highlight or castbar was not removed [GH-421, GH-554, GH-599, GH-603].
local function AddUnitDataDeviations(deviations, tp_frame, unitid)
	local unit = tp_frame.unit

	local secret_fields = {}
	for _, field in ipairs(UNIT_FIELDS_NEVER_SECRET) do
		if IsSecretValueTP(unit[field]) then
			secret_fields[#secret_fields + 1] = field
		end
	end
	if #secret_fields > 0 then
		AddDeviation(deviations, "X", "secret unit data: " .. table.concat(secret_fields, ", "))
	end

	if unit.guid and DiffersAndComparable(unit.guid, UnitGUID(unitid)) then
		AddDeviation(deviations, "D", "TP GUID belongs to another unit")
	end

	local health = UnitHealth(unitid)
	if unit.health and DiffersAndComparable(unit.health, health) then
		AddDeviation(deviations, "V", "TP health is " .. DiagnoseValue(unit.health) .. " instead of " .. DiagnoseValue(health))
	end

	local wrong_flags = {}
	for _, meta_flag in ipairs(UNIT_META_FLAGS) do
		local value = unit[meta_flag[1]]
		local is_meta_unit = CompareUnits(meta_flag[2], unitid)
		if not IsSecretValueTP(value) and value ~= nil and is_meta_unit ~= nil and (value == true) ~= is_meta_unit then
			wrong_flags[#wrong_flags + 1] = meta_flag[1] .. "=" .. tostring(value)
		end
	end
	if #wrong_flags > 0 then
		AddDeviation(deviations, "M", "TP " .. table.concat(wrong_flags, ", "))
	end

	-- Castbars are only updated while the nameplate is shown, see OnStartCasting
	local db = Addon.db and Addon.db.profile
	local castbar = tp_frame.visual and tp_frame.visual.Castbar
	if castbar and db and (db.settings.castbar.show or db.settings.castbar.ShowInHeadlineView) and tp_frame:IsShown() and
		not IsSecretValueTP(unit.isCasting) then
		local is_casting = UnitIsCasting(unitid, unit)
		-- Casts are ignored if the nameplate's style has no castbar (e.g., in headline view)
		local castbar_style = tp_frame.style and tp_frame.style.castbar
		local style_shows_castbar = (castbar_style and castbar_style.show) or unit.CustomStyleCast
		if is_casting == false and unit.isCasting then
			AddDeviation(deviations, "C", "TP castbar for a cast that has ended")
		elseif is_casting and not unit.isCasting and style_shows_castbar then
			AddDeviation(deviations, "S", "cast without TP castbar")
		end
	end

	local inconsistent_widgets = {}
	local enabled_widgets = Addon.Widgets.EnabledWidgets
	for widget_name, widget_frame in pairs(tp_frame.widgets or {}) do
		if widget_frame.Active and (not enabled_widgets[widget_name] or widget_frame.unit ~= unit) then
			inconsistent_widgets[#inconsistent_widgets + 1] = widget_name
		end
	end
	if #inconsistent_widgets > 0 then
		table.sort(inconsistent_widgets)
		AddDeviation(deviations, "W", "widgets of a disabled widget or another unit: " .. table.concat(inconsistent_widgets, ", "))
	end
end

-- Compares a nameplate with the state expected from the unit and the settings. Returns a list of deviations (empty
-- if there are none) with the codes for the diagnosis code in field codes, or nil if the nameplate cannot be checked:
-- no unit, no Threat Plates frame, or a unit that Threat Plates leaves to Blizzard (second return value true then).
local function GetPlateDeviations(plate)
	local unitid, tp_frame, unit_frame = GetPlateUnit(plate), plate.TPFrame, plate.UnitFrame
	if not unitid or not tp_frame then return end
	if Addon.IgnoreUnitForThreatPlates(unitid) then return nil, true end

	local deviations = { codes = {} }

	-- Threat Plates' data must belong to this nameplate's unit
	local tp_unitid = tp_frame.unit and tp_frame.unit.unitid
	if tp_unitid ~= unitid then
		AddDeviation(deviations, "U", "TP unit is " .. tostring(tp_unitid))
	end
	local registered_frame = Addon.PlatesByUnit[unitid]
	if registered_frame ~= tp_frame then
		AddDeviation(deviations, "R", "unit registered for " .. ((registered_frame and registered_frame:GetName()) or "no frame"))
	end

	-- Threat Plates decides between its own and Blizzard's nameplate by the unit's reaction when the nameplate is
	-- added or the reaction changes, so a missed reaction change shows up as a different stored reaction
	local reaction = Addon.GetUnitReactionToPlayer(unitid)
	local tp_reaction = tp_frame.unit and tp_frame.unit.reaction
	if tp_unitid == unitid and tp_reaction and not IsSecretValueTP(reaction) and (reaction > 4) ~= (tp_reaction == "FRIENDLY") then
		AddDeviation(deviations, "F", "TP reaction is " .. tp_reaction)
	end

	local tp_expected = Addon.ThreatPlatesIsActive(unitid)
	if (tp_frame.Active == true) ~= tp_expected then
		if tp_expected then
			AddDeviation(deviations, "A", "TP expected, but not active")
		else
			AddDeviation(deviations, "I", "Blizzard expected, but TP active")
		end
	end

	if unit_frame and not unit_frame:IsForbidden() and plate:IsVisible() then
		local blizzard_visible = IsBlizzardPlateVisible(unit_frame)
		if tp_expected and blizzard_visible then
			AddDeviation(deviations, "B", "Blizzard visible")
		elseif not tp_expected and not blizzard_visible then
			AddDeviation(deviations, "N", "Blizzard not visible")
		end
	end

	if tp_unitid == unitid and tp_frame.Active then
		AddUnitDataDeviations(deviations, tp_frame, unitid)
	end

	return deviations
end

local function PrintPlateDiagnosis(plate, prefix)
	local unit_frame = plate.UnitFrame
	local unitid = GetPlateUnit(plate)
	local tp_frame = plate.TPFrame

	local deviations, ignored = GetPlateDeviations(plate)
	if deviations and #deviations > 0 then
		prefix = prefix .. "! "
	end

	local info = { prefix .. plate:GetName(), tostring(unitid) }

	if unitid then
		local reaction = Addon.GetUnitReactionToPlayer(unitid)
		info[#info + 1] = "reaction=" .. DiagnoseValue(reaction)
	end

	if tp_frame then
		local tp_unit = tp_frame.unit or {}
		local tp_info = "TP: active=" .. tostring(tp_frame.Active) .. ", unit=" .. tostring(tp_unit.unitid) ..
			", reaction=" .. tostring(tp_unit.reaction) .. ", style=" .. tostring(tp_frame.stylename)

		-- Shown only differs from visible if the nameplate itself is hidden
		local shown, visible = tp_frame:IsShown(), tp_frame:IsVisible()
		if shown ~= visible then
			tp_info = tp_info .. ", shown=" .. tostring(shown)
		end
		tp_info = tp_info .. ", visible=" .. tostring(visible)

		-- A visible nameplate can still be invisible because of its transparency
		local alpha = tp_frame:GetAlpha()
		if IsSecretValueTP(alpha) or alpha < 1 then
			tp_info = tp_info .. ", alpha=" .. DiagnoseValue(alpha)
		end

		local anchoring = GetAnchoring(tp_frame, unit_frame)
		tp_info = tp_info .. ", anchored=" .. anchoring
		if HasNoPosition(tp_frame, anchoring) then
			tp_info = tp_info .. ", no position"
		end

		info[#info + 1] = tp_info
	else
		info[#info + 1] = "TP: no frame"
	end

	if not unit_frame then
		info[#info + 1] = "Blizzard: no unit frame"
	elseif unit_frame:IsForbidden() then
		info[#info + 1] = "Blizzard: forbidden"
	else
		info[#info + 1] = "Blizzard: visible=" .. tostring(IsBlizzardPlateVisible(unit_frame)) .. ", TP=" .. tostring(unit_frame.ThreatPlates ~= nil)
	end

	if ignored then
		info[#info + 1] = "ignored by TP"
	elseif deviations and #deviations > 0 then
		info[#info + 1] = "DEVIATION: " .. table.concat(deviations, ", ")
	end

	PrintLine(table.concat(info, " | "))
end

-- Returns "cvar=value", or nil if the CVar does not exist on this client
local function DiagnoseCVar(cvar)
	local value = cvar and GetCVar(cvar)
	return value and (cvar .. "=" .. value)
end

local function PrintSection(title)
	PrintLine("----- " .. title .. " -----")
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
	PrintLine("WoW: " .. table.concat({
		DiagnoseCVar("nameplateShowAll") or "nameplateShowAll=n/a",
		DiagnoseCVar("nameplateShowEnemies") or "nameplateShowEnemies=n/a",
		DiagnoseCVar("nameplateShowFriendlyPlayers") or "nameplateShowFriendlyPlayers=n/a",
		DiagnoseCVar("nameplateShowFriendlyNpcs") or "nameplateShowFriendlyNpcs=n/a",
	}, ", "))
	if GetCVar("nameplateShowAll") == "0" then
		PrintLine("Nameplates are only shown in combat (nameplateShowAll=0).")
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
		PrintLine(reaction .. ": " .. text)
	end
	for number, reason in ipairs(reasons) do
		local details = reason_details[number]
		PrintLine("  [" .. number .. "] " .. reason .. ((#details > 0 and (": " .. table.concat(details, ", "))) or ""))
	end

	local hide_options = {}
	for _, option in ipairs(DIAGNOSE_HIDE_OPTIONS) do
		if visibility[option] then
			hide_options[#hide_options + 1] = option
		end
	end
	PrintLine("Hidden by option: " .. ((#hide_options > 0 and table.concat(hide_options, ", ")) or "none"))

	if db.ShowFriendlyBlizzardNameplates or db.ShowEnemyBlizzardNameplates then
		PrintLine("Blizzard's nameplates instead of Threat Plates: friendly=" .. tostring(db.ShowFriendlyBlizzardNameplates) ..
			", enemy=" .. tostring(db.ShowEnemyBlizzardNameplates))
	end

	local automation = db.Automation
	PrintLine("Automation: friendly=" .. tostring(automation.FriendlyUnits) .. ", enemy=" .. tostring(automation.EnemyUnits) ..
		", show friendly in instances=" .. tostring(automation.ShowFriendlyUnitsInInstances) ..
		", hide friendly in instances=" .. tostring(automation.HideFriendlyUnitsInInstances))
end

local function IsThreatPlatesError(text)
	return type(text) == "string" and not IsSecretValueTP(text) and text:find(ADDON_NAME, 1, true) ~= nil
end

-- Counts the errors caught by !BugGrabber in the current session whose message or stack contains Threat Plates'
-- folder name. Returns the number of different errors and how often they occurred in total.
-- Returns the errors caught by !BugGrabber in the current session whose message or stack contains Threat Plates'
-- folder name
local function GetThreatPlatesErrors(bug_grabber)
	local session = bug_grabber:GetSessionId()
	local errors = {}
	for _, err in ipairs(bug_grabber:GetDB() or {}) do
		if err.session == session and (IsThreatPlatesError(err.message) or IsThreatPlatesError(err.stack)) then
			errors[#errors + 1] = err
		end
	end
	return errors
end

local function CountThreatPlatesErrors(bug_grabber)
	local errors, occurrences = 0, 0
	for _, err in ipairs(GetThreatPlatesErrors(bug_grabber)) do
		errors = errors + 1
		occurrences = occurrences + (tonumber(err.counter) or 1)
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
			PrintLine("Caught by !BugGrabber - errors of Threat Plates: unknown")
		elseif errors == 0 then
			PrintLine("Caught by !BugGrabber - errors of Threat Plates in this session: none")
		else
			PrintWarning("Errors of Threat Plates in this session: " .. errors .. " (occurred " .. occurrences ..
				" times). Please post them (e.g., from BugSack) with your bug report.")
		end
	elseif state == "ScriptErrors" then
		PrintLine("Shown by WoW (scriptErrors=1)")
	else
		PrintWarning("Lua errors are not shown. Install BugSack and !BugGrabber or enable them with \"/console scriptErrors 1\" and reload the UI, then check for errors.")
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

---------------------------------------------------------------------------------------------------
-- Checks of /tptp diagnose: each check looks for a class of errors reported in the past (see the GitHub issues
-- referenced) that can still occur with the current code. A check adds findings (problems) and information to its
-- result.
---------------------------------------------------------------------------------------------------

local function NewCheckResult()
	local result = { Findings = {}, Lines = {} }

	function result:Finding(text)
		self.Findings[#self.Findings + 1] = text
		self.Lines[#self.Lines + 1] = { text, true }
	end

	function result:Info(text)
		self.Lines[#self.Lines + 1] = { text, false }
	end

	return result
end

local function JoinOrNone(list)
	return (#list > 0 and table.concat(list, ", ")) or "none"
end

-- Error messages may contain "|", which WoW would interpret as an escape sequence in the chat frame
local function EscapeText(text)
	return (tostring(text):gsub("|", "||"))
end

local function PackResults(ok, ...)
	return ok, select("#", ...), { ... }
end

-- Calls a WoW API or Threat Plates function and returns its results as printable text ("a / b / c"): "n/a" if the
-- function does not exist on this client, "error" if it fails (e.g., because of secret values). Secret results are
-- printed as "secret".
local function GetResultsText(func, ...)
	if type(func) ~= "function" then return "n/a" end

	local ok, count, results = PackResults(pcall(func, ...))
	if not ok then return "error" end

	local texts = {}
	for i = 1, count do
		texts[i] = DiagnoseValue(results[i])
	end
	return (count > 0 and table.concat(texts, " / ")) or "nil"
end

-- Returns the active Threat Plates frame of the target's nameplate, if any
local function GetTargetThreatPlate()
	local plate = C_NamePlate.GetNamePlateForUnit("target")
	local tp_frame = plate and plate.TPFrame
	return (tp_frame and tp_frame.Active and tp_frame) or nil
end

-- Lua errors: classes of error messages of Threat Plates, the first matching class is used. Patterns are matched
-- against the lower-case message.
local LUA_ERROR_CLASSES = {
	-- Midnight/WoW Forever [GH-641, GH-644, GH-664, GH-677, GH-704, GH-723, GH-724, GH-729, GH-744]
	{ "S", "Secret value", { "secret" } },
	-- [GH-597]
	{ "T", "Taint or blocked action", { "addon_action_blocked", "addon_action_forbidden", "protected function", "tainted by" } },
	-- [GH-275]
	{ "R", "Restricted region", { "restricted region" } },
	-- Removed or moved WoW APIs, functions called before they are defined [GH-524, GH-544, GH-638, GH-679, GH-682, GH-753]
	{ "C", "Call of a missing function", { "attempt to call .-%(a nil value%)", "attempt to call a nil value" } },
	-- Missing (unit) data or frames [GH-660, GH-663, GH-668, GH-674, GH-703]
	{ "I", "Index of a missing table", { "attempt to index .-%(a nil value%)", "attempt to index a nil value" } },
	-- [GH-345, GH-497, GH-536, GH-698, GH-711]
	{ "N", "Operation on nil", { "attempt to compare .-nil", "attempt to perform arithmetic on .-nil", "attempt to concatenate .-nil", "table index is nil" } },
	-- Invalid arguments for WoW APIs, e.g., font settings or unit tokens [GH-454, GH-555, GH-654, GH-683, GH-701]
	{ "A", "Bad argument", { "bad argument", "usage:" } },
	-- [GH-579, GH-719]
	{ "P", "Object pool", { "release object", "release inactive object", "this pool" } },
	-- [GH-490]
	{ "L", "Script ran too long", { "script ran too long" } },
	-- [GH-514]
	{ "O", "Stack overflow", { "stack overflow" } },
	{ "Z", "Other", {} },
}

local function ClassifyLuaError(message)
	local text = (type(message) == "string" and not IsSecretValueTP(message) and message:lower()) or ""
	for _, error_class in ipairs(LUA_ERROR_CLASSES) do
		for _, pattern in ipairs(error_class[3]) do
			if text:find(pattern) then
				return error_class
			end
		end
	end
	return LUA_ERROR_CLASSES[#LUA_ERROR_CLASSES]
end

-- Returns the first location in Threat Plates' code of the error message or stack, e.g. "Nameplate.lua:346"
local function GetLuaErrorLocation(err)
	for _, text in ipairs({ err.message or "", err.stack or "" }) do
		if type(text) == "string" and not IsSecretValueTP(text) then
			local file, line = text:match(ADDON_NAME .. "[/\\]([^:%]\"]+)%]?:(%d+)")
			if file then
				return file .. ":" .. line
			end
		end
	end
	return "?"
end

-- Returns the errors of Threat Plates in this session grouped by class (key: class code), or nil if they cannot be
-- read (no !BugGrabber)
local function GetLuaErrorClasses()
	local bug_grabber = _G.BugGrabber
	if not (bug_grabber and bug_grabber.GetDB and bug_grabber.GetSessionId) then return end

	local ok, errors = pcall(GetThreatPlatesErrors, bug_grabber)
	if not ok then return end

	local classes = {}
	for _, err in ipairs(errors) do
		local error_class = ClassifyLuaError(err.message)
		local entry = classes[error_class[1]]
		if not entry then
			entry = { Name = error_class[2], Errors = 0, Occurrences = 0, Locations = {}, Message = err.message }
			classes[error_class[1]] = entry
		end
		entry.Errors = entry.Errors + 1
		entry.Occurrences = entry.Occurrences + (tonumber(err.counter) or 1)

		local location = GetLuaErrorLocation(err)
		if not tContains(entry.Locations, location) then
			entry.Locations[#entry.Locations + 1] = location
		end
	end
	return classes
end

local function CheckLuaErrors(result)
	local classes = GetLuaErrorClasses()
	if not classes then
		if GetLuaErrorState() == "None" then
			result:Finding("Lua errors are not shown. Install BugSack and !BugGrabber to see and classify them.")
		else
			result:Info("Lua errors can only be classified with !BugGrabber.")
		end
		return
	end

	for _, error_class in ipairs(LUA_ERROR_CLASSES) do
		local entry = classes[error_class[1]]
		if entry then
			result:Finding(entry.Name .. ": " .. entry.Errors .. " error(s), occurred " .. entry.Occurrences .. " time(s) at " ..
				table.concat(entry.Locations, ", "))
			if type(entry.Message) == "string" and not IsSecretValueTP(entry.Message) then
				result:Info("  e.g.: " .. EscapeText(entry.Message:sub(1, 200)))
			end
		end
	end
end

-- Client and installation: client detection, out-of-date version, and WoW APIs that Threat Plates needs. Past patches
-- removed or moved APIs (GetSpellInfo [GH-524, GH-544], LoadAddOn [GH-549, GH-638], GetSpecialization [GH-518],
-- WOW_PROJECT_ID of WoW Forever [GH-753]), which caused Lua errors on login. Each entry lists alternative names (one
-- of them must exist) and optionally the clients it is needed on.
local DIAGNOSE_REQUIRED_APIS = {
	{ "C_NamePlate.GetNamePlateForUnit" }, { "C_NamePlate.GetNamePlates" }, { "C_Timer.After" }, { "C_Timer.NewTicker" },
	{ "C_CVar.GetCVar" }, { "C_CVar.SetCVar" }, { "C_AddOns.IsAddOnLoaded" }, { "C_AddOns.GetAddOnMetadata" },
	{ "C_AddOns.LoadAddOn", "LoadAddOn" }, { "C_Spell.GetSpellInfo", "GetSpellInfo" }, { "C_Spell.GetSpellTexture", "GetSpellTexture" },
	{ "UnitGUID" }, { "UnitHealth" }, { "UnitHealthMax" }, { "UnitReaction" }, { "UnitSelectionColor" }, { "UnitClassification" },
	{ "UnitEffectiveLevel" }, { "UnitCastingInfo" }, { "UnitChannelInfo" }, { "UnitThreatSituation" }, { "GetRaidTargetIndex" },
	{ "GetPartyAssignment" }, { "UnitGroupRolesAssigned" },
	{ "C_SpecializationInfo.GetSpecialization", "GetSpecialization", Mists = true },
	{ "C_SpecializationInfo.GetSpecializationInfo", "GetSpecializationInfo", Mists = true },
	{ "C_UnitAuras.GetPlayerAuraBySpellID", BeforeMists = true },
	{ "issecretvalue", MidnightAPI = true }, { "UnitHealthPercent", MidnightAPI = true }, { "UnitCastingDuration", MidnightAPI = true },
	{ "UnitChannelDuration", MidnightAPI = true }, { "C_CurveUtil.CreateColorCurve", MidnightAPI = true },
	{ "C_CurveUtil.EvaluateColorValueFromBoolean", MidnightAPI = true }, { "C_UnitAuras.GetUnitAuras", MidnightAPI = true },
	{ "CreateUnitHealPredictionCalculator", MidnightAPI = true },
}

-- Client flags of Init.lua, exactly one of them must be set
local DIAGNOSE_CLIENT_FLAGS = { "IS_MAINLINE", "IS_FOREVER", "IS_CLASSIC", "IS_TBC_CLASSIC", "IS_WRATH_CLASSIC", "IS_CATA_CLASSIC", "IS_MISTS_CLASSIC" }

local DIAGNOSE_LIBRARIES = { "AceDB-3.0", "AceConfigDialog-3.0", "AceGUI-3.0", "LibSharedMedia-3.0", "LibCustomGlow-1.0", "LibDualSpec-1.0", "LibDeflate" }

local function GetGlobalByPath(path)
	local value = _G
	for name in path:gmatch("[^%.]+") do
		if type(value) ~= "table" then return end
		value = value[name]
	end
	return value
end

local function IsRequiredAPI(api)
	if api.Mists then return Addon.ExpansionIsAtLeastMists end
	if api.BeforeMists then return not Addon.ExpansionIsAtLeastMists end
	if api.MidnightAPI then return Addon.HAS_MIDNIGHT_API end
	return true
end

local function CheckEnvironment(result)
	local client_flags = {}
	for _, client_flag in ipairs(DIAGNOSE_CLIENT_FLAGS) do
		if Addon[client_flag] then
			client_flags[#client_flags + 1] = client_flag
		end
	end
	result:Info("Client: " .. JoinOrNone(client_flags) .. " - expansion level: " .. tostring(Addon.GetExpansionLevel()) ..
		" - Midnight API: " .. tostring(Addon.HAS_MIDNIGHT_API == true))
	if #client_flags ~= 1 then
		result:Finding("Client detection: " .. #client_flags .. " client flags are set instead of exactly one")
	end

	local GetAddOnInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or _G.GetAddOnInfo
	if GetAddOnInfo then
		local _, _, _, _, reason = GetAddOnInfo(ADDON_NAME)
		if reason == "INTERFACE_VERSION" then
			result:Finding("Threat Plates is out of date for this client (loaded via \"Load out of date AddOns\") - wrong version for this client?")
		end
	end

	if not Addon.db then
		result:Finding("Settings are not loaded")
	end

	local missing_apis = {}
	for _, api in ipairs(DIAGNOSE_REQUIRED_APIS) do
		if IsRequiredAPI(api) then
			local exists = false
			for _, name in ipairs(api) do
				exists = exists or GetGlobalByPath(name) ~= nil
			end
			if not exists then
				missing_apis[#missing_apis + 1] = table.concat(api, "/")
			end
		end
	end
	if #missing_apis > 0 then
		result:Finding("Missing WoW APIs (removed or moved by Blizzard?): " .. table.concat(missing_apis, ", "))
	end

	local libraries = {}
	for _, library in ipairs(DIAGNOSE_LIBRARIES) do
		local _, minor = LibStub:GetLibrary(library, true)
		libraries[#libraries + 1] = library .. " " .. tostring(minor or "n/a")
	end
	result:Info("Libraries: " .. table.concat(libraries, ", "))
end

-- Nameplate state: the nameplates deviating from the expected state (see GetPlateDeviations) and Threat Plates'
-- references to nameplates. Stale references attach highlights, mouseover effects or script results to the wrong
-- nameplate [GH-421, GH-535, GH-554, Comment #8666].
local DIAGNOSE_META_UNITS = { "target", "focus", "mouseover", "softenemy", "softfriend", "softinteract" }

local function GetFrameUnitText(tp_frame)
	local plate = tp_frame and tp_frame:GetParent()
	local plate_name = (plate and plate.GetName and plate:GetName()) or "?"
	return plate_name .. " (" .. tostring(tp_frame and tp_frame.unit and tp_frame.unit.unitid) .. ")"
end

local function CheckHighlight(result, meta_unitid, highlight_frame)
	if not (highlight_frame and highlight_frame:IsShown()) then return end

	local tp_frame = highlight_frame:GetParent()
	local unit = tp_frame and tp_frame.unit
	if not (unit and tp_frame.Active and unit.unitid) or CompareUnits(meta_unitid, unit.unitid) == false then
		result:Finding("Highlight of " .. meta_unitid .. " shown on " .. GetFrameUnitText(tp_frame))
	end
end

-- Information about the target for analyzing wrong reactions, colors or visibility (formerly the debug commands
-- /tptp unit and /tptp reaction)
local function AddTargetUnitInfo(result)
	local unitid = "target"
	if not UnitExists(unitid) then
		result:Info("Target: none")
		return
	end

	result:Info("Target: reaction=" .. GetResultsText(Addon.GetUnitReactionToPlayer, unitid) ..
		", can attack=" .. GetResultsText(UnitCanAttack, "player", unitid) ..
		", friend=" .. GetResultsText(UnitIsFriend, "player", unitid) ..
		", selection color=" .. GetResultsText(UnitSelectionColor, unitid, true) ..
		", selection type=" .. GetResultsText(_G.UnitSelectionType, unitid))
	result:Info("  player controlled=" .. GetResultsText(UnitPlayerControlled, unitid) ..
		", controlled by player=" .. GetResultsText(UnitIsOwnerOrControllerOfUnit, "player", unitid) ..
		", player's pet=" .. tostring(Addon.UnitIsUnit(unitid, "pet")) ..
		", other player's pet=" .. GetResultsText(UnitIsOtherPlayersPet, unitid) ..
		", battle pet=" .. GetResultsText(_G.UnitIsBattlePet, unitid) ..
		", widgets only=" .. GetResultsText(_G.UnitNameplateShowsWidgetsOnly, unitid) ..
		", PvP=" .. GetResultsText(UnitIsPVP, unitid) .. ", PvP sanctuary=" .. GetResultsText(UnitIsPVPSanctuary, unitid))

	local tp_frame = GetTargetThreatPlate()
	if not tp_frame then
		result:Info("  TP unit data: no active Threat Plates nameplate")
		return
	end

	local fields = {}
	for key, value in pairs(tp_frame.unit) do
		if type(value) ~= "table" then
			fields[#fields + 1] = tostring(key) .. "=" .. EscapeText(DiagnoseValue(value))
		end
	end
	table.sort(fields)
	result:Info("  TP unit data: " .. table.concat(fields, ", "))
end

local function CheckNameplates(result)
	local plates = C_NamePlate.GetNamePlates()
	local deviating = 0
	for _, plate in ipairs(plates) do
		local deviations = GetPlateDeviations(plate)
		if deviations and #deviations > 0 then
			deviating = deviating + 1
			result:Finding(plate:GetName() .. " (" .. tostring(GetPlateUnit(plate)) .. "): " .. table.concat(deviations, ", "))
		end
	end
	result:Info("Nameplates: " .. #plates .. " - deviating from the expected state: " .. deviating)
	AddTargetUnitInfo(result)

	-- Nameplates that are not active are also registered if Blizzard's nameplate is shown for the unit. Nameplates that
	-- should be active, but are not, are already reported as deviation.
	for unitid, tp_frame in pairs(Addon.PlatesByUnit) do
		if tp_frame.unit.unitid ~= unitid then
			result:Finding("Unit " .. unitid .. " registered for " .. GetFrameUnitText(tp_frame))
		end
	end

	for guid, plate in pairs(Addon.PlatesByGUID) do
		local tp_frame = plate.TPFrame
		local plate_guid = tp_frame and tp_frame.unit.guid
		if not plate_guid or DiffersAndComparable(plate_guid, guid) then
			result:Finding("GUID registered for " .. GetFrameUnitText(tp_frame) .. ", which shows another unit")
		end
	end

	for _, meta_unitid in ipairs(DIAGNOSE_META_UNITS) do
		local reference = Addon.PlatesByMetaUnit[meta_unitid]
		local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, meta_unitid)
		local tp_frame = ok and plate and plate.TPFrame
		if reference and reference.Active and CompareUnits(meta_unitid, reference.unit.unitid) == false then
			result:Finding("Reference to " .. meta_unitid .. " is " .. GetFrameUnitText(reference) .. ", which shows another unit")
		elseif tp_frame and tp_frame.Active and reference ~= tp_frame and meta_unitid ~= "mouseover" then
			result:Finding("No reference to the nameplate of " .. meta_unitid .. ", " .. GetFrameUnitText(tp_frame))
		end
	end

	local target_art_widget = Addon.Widgets.Widgets.TargetArt
	if target_art_widget and target_art_widget.GetDiagnosisData then
		local highlight_frames, focus_frame = target_art_widget:GetDiagnosisData()
		for meta_unitid, highlight_frame in pairs(highlight_frames) do
			CheckHighlight(result, meta_unitid, highlight_frame)
		end
		CheckHighlight(result, "focus", focus_frame)
	end

	-- Widgets stay active for a unit whose Blizzard nameplate is shown (the Threat Plates frame is hidden then), so only
	-- nameplates without a unit are checked
	for _, tp_frame in pairs(Addon.PlatesCreated) do
		if not tp_frame.unit.unitid then
			for widget_name, widget_frame in pairs(tp_frame.widgets or {}) do
				if widget_frame.Active then
					result:Finding("Widget " .. widget_name .. " active on " .. GetFrameUnitText(tp_frame) .. ", which shows no unit")
				end
			end
		end
	end
end

-- Widgets and events: a widget whose enabled state differs from its settings (settings change not applied, e.g., only
-- after opening the options [GH-685, GH-737]), a disabled widget that is still subscribed to events and is then
-- called with frames that were torn down [GH-674], a subscription without handler ("attempt to call field '?'"
-- [GH-614, GH-679]), and events that are subscribed, but not registered at WoW (never received).
local function IsWidgetEnabledInHandler(widget_handler, widget_name, widget)
	if widget.TargetOnly then
		return widget_handler.EnabledTargetWidgets[widget_name] ~= nil
	elseif widget.FocusOnly then
		return widget_handler.EnabledFocusWidget == widget
	end
	return widget_handler.EnabledWidgets[widget_name] ~= nil
end

-- The script widget's IsEnabled also runs the users' IsEnabled scripts, so its condition is checked here instead
local function IsWidgetEnabledInSettings(widget_name, widget)
	if widget_name == "Script" then
		return Addon.ActiveScriptTrigger and Addon.db.global.ScriptingIsEnabled
	end
	return widget:IsEnabled()
end

-- The combo points widget is disabled for specializations without combo points, but stays subscribed to these events
-- to be enabled again after a specialization change (see ComboPointsWidget.lua)
local COMBO_POINTS_SPEC_EVENTS = { ACTIVE_TALENT_GROUP_CHANGED = true, TRAIT_CONFIG_UPDATED = true }

local function IsExpectedForDisabledWidget(subscriber_name, event, db)
	return subscriber_name == "ComboPoints" and COMBO_POINTS_SPEC_EVENTS[event] and db and
		(db.ComboPoints.ON or db.ComboPoints.ShowInHeadlineView)
end

local function GetSubscriberName(subscriber)
	if type(subscriber) == "table" and type(subscriber.Name) == "string" then
		return subscriber.Name
	elseif subscriber == Addon then
		return "Threat Plates"
	end
	return tostring(subscriber)
end

local function CheckWidgetsAndEvents(result, db)
	local widget_handler = Addon.Widgets

	local widget_names = {}
	for widget_name in pairs(widget_handler.Widgets) do
		widget_names[#widget_names + 1] = widget_name
	end
	table.sort(widget_names)

	local enabled_by_widget, enabled_widgets = {}, {}
	for _, widget_name in ipairs(widget_names) do
		local widget = widget_handler.Widgets[widget_name]
		local enabled = IsWidgetEnabledInHandler(widget_handler, widget_name, widget)
		enabled_by_widget[widget] = enabled
		if enabled then
			enabled_widgets[#enabled_widgets + 1] = widget_name
		end

		local ok, enabled_in_settings = pcall(IsWidgetEnabledInSettings, widget_name, widget)
		if ok and (enabled_in_settings and true or false) ~= enabled then
			result:Finding("Widget " .. widget_name .. " is " .. ((enabled and "enabled") or "disabled") ..
				", but " .. ((enabled and "disabled") or "enabled") .. " in the settings")
		end
	end
	result:Info("Enabled widgets: " .. JoinOrNone(enabled_widgets))

	local events_of_disabled_widgets, events_of_enabled_widgets = {}, {}
	Addon.EventService.ForEachSubscription(function(subscriber, event, handler, unitid, registered)
		local event_text = event .. ((unitid and (" (" .. unitid .. ")")) or "")
		local subscriber_name = GetSubscriberName(subscriber)

		if enabled_by_widget[subscriber] then
			local events = events_of_enabled_widgets[subscriber_name] or {}
			events[#events + 1] = event_text
			events_of_enabled_widgets[subscriber_name] = events
		elseif enabled_by_widget[subscriber] == false and not IsExpectedForDisabledWidget(subscriber_name, event, db) then
			local events = events_of_disabled_widgets[subscriber_name] or {}
			events[#events + 1] = event_text
			events_of_disabled_widgets[subscriber_name] = events
		end
		if handler == true and (type(subscriber) ~= "table" or type(subscriber[event]) ~= "function") then
			result:Finding(subscriber_name .. " is subscribed to " .. event_text .. " without a handler")
		end
		if not registered then
			result:Finding(event_text .. " is not registered at WoW, " .. subscriber_name .. " never receives it")
		end
	end)

	-- Events of the enabled widgets (formerly the debug command /tptp debug WidgetHandler)
	for _, widget_name in ipairs(enabled_widgets) do
		local events = events_of_enabled_widgets[widget_name] or {}
		table.sort(events)
		result:Info("  " .. widget_name .. ": " .. JoinOrNone(events))
	end

	for subscriber_name, events in pairs(events_of_disabled_widgets) do
		table.sort(events)
		result:Finding("Disabled widget " .. subscriber_name .. " is still subscribed to: " .. table.concat(events, ", "))
	end
end

-- CVars: settings that depend on CVars, but cache them. CVars only have their saved values with VARIABLES_LOADED,
-- after Threat Plates read its settings, so a cached value can be wrong until the options are opened [GH-780].
-- Transparency for occluded units only works with certain CVar values [GH-665, GH-702, GH-721].
local DIAGNOSE_SOFT_TARGET_ICON_CVARS = {
	softenemy = "SoftTargetIconEnemy", softfriend = "SoftTargetIconFriend", softinteract = "SoftTargetIconInteract",
	GameObject = "SoftTargetIconGameObject",
}

local function CheckCVars(result, db)
	local CVars = Addon.CVars

	local occlusion_cvars = { "nameplateMinAlpha", "nameplateMaxAlpha", "nameplateOccludedAlphaMult", "nameplateSelectedAlpha", "nameplateNotSelectedAlpha" }
	local occlusion_values = {}
	for _, cvar in ipairs(occlusion_cvars) do
		occlusion_values[#occlusion_values + 1] = DiagnoseCVar(cvar) or (cvar .. "=n/a")
	end

	local occlusion_setting = db.nameplate.toggle.OccludedUnits and true or false
	local cvars_invalid = CVars.InvalidCVarsForOcclusionDetection() and true or false
	result:Info("Transparency for occluded units: " .. tostring(occlusion_setting) .. " - " .. table.concat(occlusion_values, ", "))
	if occlusion_setting and cvars_invalid then
		result:Finding("Transparency for occluded units is enabled, but the CVars above prevent detecting occluded units (fix them in the transparency options)")
	end
	local occlusion_detection = Addon.Transparency.OcclusionDetectionIsEnabled() and true or false
	if occlusion_detection ~= (occlusion_setting and not cvars_invalid) then
		result:Finding("Occlusion detection is " .. ((occlusion_detection and "on") or "off") .. ", although the setting and CVars say otherwise (change not applied)")
	end

	local target_art_widget = Addon.Widgets.EnabledTargetWidgets.TargetArt
	if target_art_widget and target_art_widget.GetDiagnosisData then
		local _, _, soft_target_settings = target_art_widget:GetDiagnosisData()
		for key, cvar in pairs(DIAGNOSE_SOFT_TARGET_ICON_CVARS) do
			local cached = soft_target_settings[key] and soft_target_settings[key].Enabled
			if cached ~= nil and CVars:IsAvailable(cvar) and (cached and true or false) ~= CVars:GetAsBool(cvar) then
				result:Finding("Soft target icon setting for " .. key .. " differs from " .. DiagnoseCVar(cvar) .. " (change not applied)")
			end
		end
	end

	local backup = {}
	for cvar, value in pairs(db.CVarsBackup or {}) do
		backup[#backup + 1] = (DiagnoseCVar(cvar) or (cvar .. "=n/a")) .. " (before: " .. tostring(value) .. ")"
	end
	table.sort(backup)
	result:Info("CVars changed by Threat Plates: " .. JoinOrNone(backup))
end

-- Calls func(unitid, pet_unitid) for all group members except the player
local function ForEachGroupMember(func)
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			if not Addon.UnitIsUnit("raid" .. i, "player") then
				func("raid" .. i, "raidpet" .. i)
			end
		end
	else
		for i = 1, GetNumSubgroupMembers() do
			func("party" .. i, "partypet" .. i)
		end
	end
end

-- Returns true if the group member is a tank by assignment (main tank or role TANK, as in RebuildOffTankCache)
local function IsGroupTank(unitid)
	local role = UnitGroupRolesAssigned(unitid)
	return (GetPartyAssignment("MAINTANK", unitid) or (not IsSecretValueTP(role) and role == "TANK")) and true or false
end

-- Threat and roles: the player's role, the off-tank cache and the threat level of nameplates in combat. A missed
-- update leaves nameplates in the wrong threat color [GH-589, GH-617, GH-707, GH-737, GH-796].
local function CountGroupTanks()
	local count = 0
	ForEachGroupMember(function(unitid)
		if UnitExists(unitid) and IsGroupTank(unitid) then
			count = count + 1
		end
	end)
	return count
end

-- Returns which units of the group (player, group members and all pets) have aggro on the unit as text. Units whose
-- threat situation is secret are listed separately, as it is not known if they have aggro.
local function GetAggroText(unitid)
	local aggro_units, secret_units = {}, {}

	local function CheckUnit(group_unitid, description)
		local threat_status = UnitThreatSituation(group_unitid, unitid)
		if IsSecretValueTP(threat_status) then
			secret_units[#secret_units + 1] = group_unitid
		elseif threat_status and threat_status >= 2 then
			aggro_units[#aggro_units + 1] = group_unitid .. description
		end
	end

	CheckUnit("player", "")
	CheckUnit("pet", "")
	ForEachGroupMember(function(member_unitid, pet_unitid)
		CheckUnit(member_unitid, (IsGroupTank(member_unitid) and " (tank)") or " (no tank)")
		CheckUnit(pet_unitid, "")
	end)

	local text = (#aggro_units > 0 and table.concat(aggro_units, ", ")) or "nobody in the group"
	-- The client only knows the threat of other units if the player is on the unit's threat list
	if #aggro_units == 0 and #secret_units == 0 and UnitThreatSituation("player", unitid) == nil then
		text = "unknown (player not on the threat list)"
	end
	if #secret_units > 0 then
		text = text .. " - unknown (secret): " .. table.concat(secret_units, ", ")
	end
	return text
end

-- Returns the threat level expected from the unit's threat situation (see UpdateThreatStatus in Threat.lua), or nil
-- and the reason ("secret" or "no threat") if the threat situation is secret or the player is not on the unit's threat table
local function GetExpectedThreatLevel(unitid, threat_db, role)
	local threat_status = UnitThreatSituation("player", unitid)
	if IsSecretValueTP(threat_status) then
		return nil, "secret"
	elseif threat_status == nil then
		return nil, "no threat"
	end

	if threat_status < 2 and threat_db.toggle.OffTank and role == "tank" then
		local tank_units, pet_units = Addon.Threat.GetOffTankUnits()
		for _, units in ipairs({ tank_units, pet_units }) do
			for _, tank_unitid in ipairs(units) do
				local tank_threat_status = UnitThreatSituation(tank_unitid, unitid)
				if tank_threat_status and not IsSecretValueTP(tank_threat_status) and tank_threat_status >= 2 then
					return "OFFTANK"
				end
			end
		end
	end

	return Addon.THREAT_REFERENCE[threat_status]
end

-- Threat information about the target (formerly the debug command /tptp threat)
local function AddTargetThreatInfo(result)
	local tp_frame = GetTargetThreatPlate()
	if not tp_frame then
		result:Info("Target: no active Threat Plates nameplate")
		return
	end

	local unit = tp_frame.unit
	local threat_text = "Target: threat (tanking / status / scaled % / raw % / value) of player: " ..
		GetResultsText(UnitDetailedThreatSituation, "player", unit.unitid)
	if UnitExists("pet") then
		threat_text = threat_text .. " - of pet: " .. GetResultsText(UnitDetailedThreatSituation, "pet", unit.unitid)
	end
	result:Info(threat_text)
	result:Info("  aggro: " .. GetAggroText(unit.unitid))

	local ok, color = pcall(Addon.Color.GetThreatColor, unit)
	local color_text = (not ok and "error") or (type(color) == "table" and GetResultsText(function() return color.r, color.g, color.b end)) or "none"
	result:Info("  combat: player=" .. GetResultsText(UnitAffectingCombat, "player") .. ", unit=" .. DiagnoseValue(unit.InCombat) ..
		" - threat level: " .. DiagnoseValue(unit.ThreatLevel) .. " - feedback: " .. GetResultsText(Addon.Threat.ShowFeedback, unit) ..
		" - threat style: " .. GetResultsText(Addon.Style.GetThreatStyle, unit) .. " - threat color: " .. color_text)
end

local function CheckThreat(result, db)
	local threat_db = db.threat
	local role = Addon.GetPlayerRole()
	result:Info("Threat shown by: healthbar color=" .. tostring(threat_db.useHPColor) .. ", scale=" .. tostring(threat_db.useScale) ..
		", transparency=" .. tostring(threat_db.useAlpha) .. ", art=" .. tostring(threat_db.art.ON))
	result:Info("Role: " .. tostring(role) ..
		" (automatic detection: " .. tostring(db.optionRoleDetectionAutomatic) .. ") - off-tanks: " .. tostring(threat_db.toggle.OffTank) ..
		" - pets as off-tanks: " .. tostring(threat_db.toggle.OffTankPets) .. " - threat table: " .. tostring(threat_db.UseThreatTable or Addon.HAS_MIDNIGHT_API))

	-- From Mists on, the role is determined by the specialization and cached when it changes
	if Addon.ExpansionIsAtLeastMists then
		local specialization = GetSpecialization()
		if specialization then
			local expected_role
			if db.optionRoleDetectionAutomatic then
				expected_role = (select(5, GetSpecializationInfo(specialization)) == "TANK" and "tank") or "dps"
			else
				expected_role = (Addon.db.char.spec[specialization] and "tank") or "dps"
			end
			if role ~= expected_role then
				result:Finding("Role is " .. tostring(role) .. ", but " .. expected_role .. " for the current specialization (change not applied)")
			end
		end

		if not db.optionRoleDetectionAutomatic then
			local spec_roles = {}
			for spec_index, is_tank in pairs(Addon.db.char.spec) do
				spec_roles[#spec_roles + 1] = tostring(spec_index) .. "=" .. ((is_tank and "tank") or "dps")
			end
			table.sort(spec_roles)
			result:Info("Roles set for specializations: " .. JoinOrNone(spec_roles))
		end
	end

	if threat_db.toggle.OffTank then
		local tank_units, pet_units = Addon.Threat.GetOffTankUnits()
		result:Info("Off-tanks: " .. JoinOrNone(tank_units) .. " - pets: " .. JoinOrNone(pet_units))
		if not Addon.IsInPvPInstance then
			local group_tanks = CountGroupTanks()
			if group_tanks ~= #tank_units then
				result:Finding("Off-tanks: " .. #tank_units .. " cached, but the group has " .. group_tanks .. " other tank(s) (group or role change not applied)")
			end
		end
	end

	AddTargetThreatInfo(result)

	-- The threat level is determined independently of the options for showing it
	if not InCombatLockdown() then
		result:Info("Threat levels of nameplates are only checked in combat.")
		return
	end

	-- Guardians tanking a mob are only detected on clients without Midnight's API, by the mob's target (see Threat.lua)
	local guardians_as_off_tanks = threat_db.toggle.OffTankPets and not Addon.HAS_MIDNIGHT_API
	-- Without the number of compared units, "No problems found" would also be shown if nothing could be compared
	local no_of_compared, no_of_secret, no_of_no_threat = 0, 0, 0
	for unitid, tp_frame in Addon:GetActiveThreatPlates() do
		local unit = tp_frame.unit
		if unit.reaction ~= "FRIENDLY" and unit.type ~= "PLAYER" then
			local expected_level, reason = GetExpectedThreatLevel(unitid, threat_db, role)
			if reason == "secret" or IsSecretValueTP(unit.ThreatLevel) then
				no_of_secret = no_of_secret + 1
			elseif reason == "no threat" then
				no_of_no_threat = no_of_no_threat + 1
			else
				no_of_compared = no_of_compared + 1
				if expected_level ~= unit.ThreatLevel and not (unit.ThreatLevel == "OFFTANK" and guardians_as_off_tanks) then
					result:Finding(GetFrameUnitText(tp_frame) .. ": threat level is " .. tostring(unit.ThreatLevel) .. ", but " ..
						tostring(expected_level) .. " from the threat situation (update missed?)")
				end
			end
		end
	end
	result:Info("Threat levels of nameplates: " .. no_of_compared .. " compared, " .. no_of_secret .. " skipped (secret), " ..
		no_of_no_threat .. " skipped (player not on the threat list)")
end

-- Profiles: with spec profiles, the profile must match the current specialization. It was only switched after
-- opening the options [GH-685].
local function CheckProfile(result)
	local db = Addon.db
	local current_profile = db:GetCurrentProfile()
	result:Info("Profile: " .. tostring(current_profile))

	if not db.IsDualSpecEnabled then
		result:Info("Spec profiles: not available on this client")
		return
	elseif not db:IsDualSpecEnabled() then
		result:Info("Spec profiles: disabled")
		return
	end

	local expected_profile = db:GetDualSpecProfile()
	result:Info("Spec profiles: enabled - profile for the current specialization: " .. tostring(expected_profile))
	if expected_profile ~= current_profile then
		result:Finding("Profile is " .. tostring(current_profile) .. ", but " .. tostring(expected_profile) .. " for the current specialization (specialization change not applied)")
	end
end

-- Font settings: invalid values cause Lua errors in SetFont or SetJustifyH/V [GH-464, GH-512, GH-522, GH-683, GH-684],
-- unavailable fonts (e.g., from a disabled SharedMedia addon) are replaced by the default font.
local VALID_FONT_FLAGS = { OUTLINE = true, THICKOUTLINE = true, MONOCHROME = true }
local VALID_JUSTIFY_H = { LEFT = true, CENTER = true, RIGHT = true }
local VALID_JUSTIFY_V = { TOP = true, MIDDLE = true, BOTTOM = true }

local function AreFontFlagsValid(flags)
	if type(flags) ~= "string" then return false end
	for flag in flags:gmatch("[^,]+") do
		flag = flag:match("^%s*(.-)%s*$")
		if flag ~= "" and not VALID_FONT_FLAGS[flag] then
			return false
		end
	end
	return true
end

local function CheckFont(result, font, path)
	local typeface = font.Typeface
	if type(typeface) ~= "string" or not Addon.LibSharedMedia:Fetch("font", typeface, true) then
		result:Finding(path .. ": font " .. tostring(typeface) .. " is not available (the default font is used)")
	end
	if font.Size ~= nil and (type(font.Size) ~= "number" or font.Size <= 0) then
		result:Finding(path .. ": invalid font size " .. tostring(font.Size))
	end
	if font.flags ~= nil and not AreFontFlagsValid(font.flags) then
		result:Finding(path .. ": invalid font flags " .. tostring(font.flags))
	end
	if font.HorizontalAlignment ~= nil and not VALID_JUSTIFY_H[font.HorizontalAlignment] then
		result:Finding(path .. ": invalid horizontal alignment " .. tostring(font.HorizontalAlignment))
	end
	if font.VerticalAlignment ~= nil and not VALID_JUSTIFY_V[font.VerticalAlignment] then
		result:Finding(path .. ": invalid vertical alignment " .. tostring(font.VerticalAlignment))
	end
end

-- The keys of the defaults are traversed as well, the values are always read from the profile. AceDB copies defaults to
-- the profile table, but tables with a "*" or "**" default (uniqueSettings) create an entry for every unknown key that
-- is read. So font settings must be detected with rawget.
local function CheckFontSettings(result, settings, defaults, path, depth)
	local keys = {}
	for key in pairs(settings) do keys[key] = true end
	for key in pairs(defaults or {}) do
		if key ~= "*" and key ~= "**" then keys[key] = true end
	end

	for key in pairs(keys) do
		local value = settings[key]
		if type(value) == "table" and depth < 15 then
			local value_path = path .. "." .. tostring(key)
			local value_defaults = type(defaults) == "table" and type(defaults[key]) == "table" and defaults[key] or nil
			if rawget(value, "Typeface") ~= nil then
				CheckFont(result, value, value_path)
			end
			CheckFontSettings(result, value, value_defaults, value_path, depth + 1)
		end
	end
end

local function CheckSettings(result, db)
	local defaults = Addon.db.defaults and Addon.db.defaults.profile
	CheckFontSettings(result, db, defaults, "profile", 0)
end

-- Performance: Threat Plates' share of the frame time measured by WoW's addon profiler. Spikes caused stuttering in
-- the past [GH-435, GH-490, GH-607].
local function CheckPerformance(result)
	local profiler = C_AddOnProfiler
	if not (profiler and profiler.GetAddOnMetric and profiler.IsEnabled and profiler.IsEnabled()) then
		result:Info("WoW's addon profiler is not available.")
		return
	end

	local metric = Enum.AddOnProfilerMetric
	local function GetMetric(addon_metric)
		return profiler.GetAddOnMetric(ADDON_NAME, addon_metric) or 0
	end

	local recent, all_addons = GetMetric(metric.RecentAverageTime), profiler.GetOverallMetric(metric.RecentAverageTime) or 0
	result:Info(string.format("Time per frame: %.3f ms (recent), %.3f ms (session), %.3f ms (encounter) - peak: %.1f ms", recent,
		GetMetric(metric.SessionAverageTime), GetMetric(metric.EncounterAverageTime), GetMetric(metric.PeakTime)))
	if all_addons > 0 then
		result:Info(string.format("Share of all addons (recent): %.0f%%", recent / all_addons * 100))
	end
	result:Info("Frames over 5 ms: " .. GetMetric(metric.CountTimeOver5Ms) .. ", over 10 ms: " .. GetMetric(metric.CountTimeOver10Ms) ..
		", over 50 ms: " .. GetMetric(metric.CountTimeOver50Ms))

	local frames_over_100ms = GetMetric(metric.CountTimeOver100Ms)
	if frames_over_100ms > 0 then
		result:Finding("Threat Plates took more than 100 ms in " .. frames_over_100ms .. " frame(s) (over 500 ms: " ..
			GetMetric(metric.CountTimeOver500Ms) .. ") - this causes stuttering")
	end
end

-- Key: argument of /tptp diagnose, Code: used in the diagnosis code
local DIAGNOSE_CHECKS = {
	{ Key = "errors", Code = "E", Title = "Lua errors", Run = CheckLuaErrors },
	{ Key = "env", Code = "V", Title = "Client and installation", Run = CheckEnvironment },
	{ Key = "plates", Code = "P", Title = "Nameplate state", Run = CheckNameplates },
	{ Key = "widgets", Code = "W", Title = "Widgets and events", Run = CheckWidgetsAndEvents },
	{ Key = "cvars", Code = "K", Title = "CVars", Run = CheckCVars, NeedsSettings = true },
	{ Key = "threat", Code = "Y", Title = "Threat and roles", Run = CheckThreat, NeedsSettings = true },
	{ Key = "profile", Code = "R", Title = "Profiles", Run = CheckProfile, NeedsSettings = true },
	{ Key = "settings", Code = "F", Title = "Font settings", Run = CheckSettings, NeedsSettings = true },
	{ Key = "perf", Code = "C", Title = "Performance", Run = CheckPerformance },
}

-- Runs a check. A check that fails (e.g., because of unexpected data) must not prevent the other checks.
local function RunCheck(check)
	local result = NewCheckResult()
	local db = Addon.db and Addon.db.profile
	if check.NeedsSettings and not db then
		result:Info("Settings are not loaded.")
		return result
	end

	local ok, error_message = pcall(check.Run, result, db)
	if not ok then
		result.Error = EscapeText(error_message)
	end
	return result
end

local function RunAllChecks()
	local results = {}
	for i, check in ipairs(DIAGNOSE_CHECKS) do
		results[i] = RunCheck(check)
	end
	return results
end

local function PrintCheckDetails(check, result)
	PrintSection(check.Title)
	for _, line in ipairs(result.Lines) do
		if line[2] then
			PrintWarning(line[1])
		else
			PrintLine(line[1])
		end
	end
	if result.Error then
		PrintWarning("Check failed: " .. result.Error)
	elseif #result.Findings == 0 then
		PrintLine("No problems found.")
	end
end

local function PrintCheckSummary(results)
	PrintSection("Checks")
	for i, check in ipairs(DIAGNOSE_CHECKS) do
		local result = results[i]
		if result.Error then
			PrintWarning(check.Title .. ": check failed - details: /tptp diagnose " .. check.Key)
		elseif #result.Findings > 0 then
			PrintWarning(check.Title .. ": " .. #result.Findings .. " problem(s) - details: /tptp diagnose " .. check.Key)
		else
			PrintLine(check.Title .. ": OK")
		end
	end
end

-- Part of the diagnosis code with the number of problems per check, e.g., "E2,P1" ("-": none, "!" after the code: check failed)
local function GetChecksCode(results)
	local parts = {}
	for i, check in ipairs(DIAGNOSE_CHECKS) do
		local result = results[i]
		if result.Error then
			parts[#parts + 1] = check.Code .. "!"
		elseif #result.Findings > 0 then
			parts[#parts + 1] = check.Code .. #result.Findings
		end
	end
	return (#parts > 0 and table.concat(parts, ",")) or "-"
end

-- Part of the diagnosis code with the number of different errors and their occurrences per class, e.g., "S2x10,C1x3"
-- ("-": none, "?": cannot be classified)
local function GetLuaErrorClassesCode()
	local classes = GetLuaErrorClasses()
	if not classes then return "?" end

	local parts = {}
	for _, error_class in ipairs(LUA_ERROR_CLASSES) do
		local entry = classes[error_class[1]]
		if entry then
			parts[#parts + 1] = error_class[1] .. entry.Errors .. "x" .. entry.Occurrences
		end
	end
	return (#parts > 0 and table.concat(parts, ",")) or "-"
end

-- Diagnosis code: all information of the diagnosis in one short line that users can copy into bug reports.
-- The code is compressed and encoded with LibDeflate (CompressDeflate, EncodeForPrint); Source/decode_diagnosis_code.py
-- decodes it. Decoded format, parts separated by ";":
--   d=<format version>, currently 2 (version 1 had no parts c and ec and fewer codes in part p)
--   tp=<Threat Plates version>, wow=<client version>.<build>, x=<expansion level>
--   s=<addon enabled><in combat>,<instance type>
--   cv=<nameplateShowAll><nameplateShowEnemies><nameplateShowFriendlyPlayers><nameplateShowFriendlyNpcs>,<nameplateMaxDistance>,<scriptErrors> ("-": CVar does not exist)
--   v=<friendly>.<enemy>.<neutral>: one character per unit type in the order of DIAGNOSE_UNIT_GROUPS: 1 shown,
--     W parent CVar=0, C own CVar=0, O own CVar=0 but Threat Plates setting on, X own CVar does not exist, S Threat Plates setting off
--   h=<letters of the enabled hide options in DIAGNOSE_HIDE_OPTIONS> ("-": none)
--   b=<Blizzard's nameplates for friendly units><for enemy units>
--   a=<friendly automation><enemy automation><show friendly in instances><hide friendly in instances> (N none, S show in combat, H hide in combat)
--   o=<codes of other addons in DIAGNOSE_OTHER_ADDONS> ("-": none)
--   n=<nameplates>,<TP active>,<TP visible>,<Blizzard visible>,<TP not anchored to Blizzard's unit frame>,<nameplates deviating from the expected state>
--   p=<code><number of nameplates>,... per deviation or state in the order of PLATE_STATE_CODES ("-": none):
--     U TP unit differs, R unit registered for another frame, F TP reaction differs, A TP expected but not active,
--     I Blizzard expected but TP active, B Blizzard visible, N Blizzard not visible, X secret TP unit data,
--     D TP GUID differs, V TP health differs, M TP target/focus/mouseover flag differs, C TP castbar for an ended cast,
--     S cast without TP castbar, W widget of a disabled widget or another unit, P TP active without position,
--     T TP active with alpha 0, H Blizzard's unit frame without TP hook, G ignored by TP
--   t=<target exists><target has nameplate>
--   e=<Lua errors, see GetLuaErrorCode>
--   ec=<class><different errors>x<occurrences>,... per class of Lua errors in LUA_ERROR_CLASSES ("-": none, "?": cannot be classified)
--   c=<code><number of problems>,... per check in DIAGNOSE_CHECKS with problems ("-": none, "<code>!": check failed)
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

local function CountDeviatingPlates(plates)
	local count = 0
	for _, plate in ipairs(plates) do
		local deviations = GetPlateDeviations(plate)
		if deviations and #deviations > 0 then
			count = count + 1
		end
	end
	return count
end

-- Order of the codes in the part p of the diagnosis code: deviations (see GetPlateDeviations), then states of
-- nameplates that are not deviations on their own
local PLATE_STATE_CODES = { "U", "R", "F", "A", "I", "B", "N", "X", "D", "V", "M", "C", "S", "W", "P", "T", "H", "G" }

-- Returns the number of nameplates per deviation or state, e.g., "F1,A1,B1", or "-" if there are none
local function GetPlateStatesCode(plates)
	local counts = {}
	local function Count(code)
		counts[code] = (counts[code] or 0) + 1
	end

	for _, plate in ipairs(plates) do
		local deviations, ignored = GetPlateDeviations(plate)
		if deviations then
			for _, code in ipairs(deviations.codes) do
				Count(code)
			end
		elseif ignored then
			Count("G")
		end

		local tp_frame, unit_frame = plate.TPFrame, plate.UnitFrame
		if tp_frame and tp_frame.Active then
			if HasNoPosition(tp_frame, GetAnchoring(tp_frame, unit_frame)) then
				Count("P")
			end
			local alpha = tp_frame:GetAlpha()
			if not IsSecretValueTP(alpha) and alpha == 0 then
				Count("T")
			end
		end
		if unit_frame and not unit_frame:IsForbidden() and not unit_frame.ThreatPlates then
			Count("H")
		end
	end

	local parts = {}
	for _, code in ipairs(PLATE_STATE_CODES) do
		if counts[code] then
			parts[#parts + 1] = code .. counts[code]
		end
	end
	return (#parts > 0 and table.concat(parts, ",")) or "-"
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
		if unit_frame and not unit_frame:IsForbidden() and IsBlizzardPlateVisible(unit_frame) then
			blizzard_visible = blizzard_visible + 1
		end
	end
	return #plates .. "," .. active .. "," .. tp_visible .. "," .. blizzard_visible .. "," .. not_anchored .. "," .. CountDeviatingPlates(plates)
end

local function GetDiagnosisCode(db, plates, target_plate, lua_errors_code, check_results)
	local client_version, build = GetBuildInfo()
	local _, instance_type = IsInInstance()

	local parts = {
		"d=2",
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
		if IsAddOnLoaded(other_addon[1]) then
			other_addons[#other_addons + 1] = other_addon[2]
		end
	end
	parts[#parts + 1] = "o=" .. ((#other_addons > 0 and table.concat(other_addons, ",")) or "-")

	parts[#parts + 1] = "n=" .. GetNameplatesCode(plates)
	parts[#parts + 1] = "p=" .. GetPlateStatesCode(plates)
	parts[#parts + 1] = "t=" .. BoolCode(UnitExists("target")) .. BoolCode(target_plate ~= nil)
	parts[#parts + 1] = "e=" .. lua_errors_code
	parts[#parts + 1] = "ec=" .. GetLuaErrorClassesCode()
	parts[#parts + 1] = "c=" .. GetChecksCode(check_results)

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
	PrintLine("Addon enabled:", tostring(TidyPlatesThreat:IsEnabled()), "- Instance:", tostring(instance_type),
		"- Combat:", tostring(InCombatLockdown()))

	local cvar_values = {}
	for _, cvar in ipairs(DIAGNOSE_CVARS) do
		cvar_values[#cvar_values + 1] = DiagnoseCVar(cvar) or (cvar .. "=n/a")
	end
	PrintLine("CVars:", table.concat(cvar_values, ", "))

	local other_addons = {}
	for _, other_addon in ipairs(DIAGNOSE_OTHER_ADDONS) do
		if IsAddOnLoaded(other_addon[1]) then
			other_addons[#other_addons + 1] = other_addon[1]
		end
	end
	PrintLine("Other addons:", (#other_addons > 0 and table.concat(other_addons, ", ")) or "none")

	if db then
		PrintVisibilityDiagnosis(db)
	else
		PrintSection("Visibility")
		PrintLine("Settings: not loaded")
	end

	PrintSection("Nameplates")
	local plates = C_NamePlate.GetNamePlates()
	local target_plate = C_NamePlate.GetNamePlateForUnit("target")
	PrintLine("Nameplates:", #plates, "- Target:", tostring(UnitExists("target")), "- Target has nameplate:", tostring(target_plate ~= nil),
		"- Deviating (marked with !):", CountDeviatingPlates(plates))

	if target_plate then
		PrintPlateDiagnosis(target_plate, "* ")
	end
	for _, plate in ipairs(plates) do
		if plate ~= target_plate then
			PrintPlateDiagnosis(plate, "- ")
		end
	end

	PrintLuaErrorDiagnosis()

	local check_results = RunAllChecks()
	PrintCheckSummary(check_results)
	return check_results
end

local function PrintDiagnoseUsage()
	local keys = {}
	for _, check in ipairs(DIAGNOSE_CHECKS) do
		keys[#keys + 1] = check.Key
	end
	PrintLine("Usage: /tptp diagnose [window] [code | all | " .. table.concat(keys, " | ") .. "]")
end

-- /tptp diagnose code: shows only the diagnosis code, in a dialog to copy it
local function ShowDiagnosisCode()
	local db = Addon.db and Addon.db.profile
	local code = GetDiagnosisCode(db, C_NamePlate.GetNamePlates(), C_NamePlate.GetNamePlateForUnit("target"), GetLuaErrorCode(), RunAllChecks())

	local LibDeflate = LibStub:GetLibrary("LibDeflate")
	code = LibDeflate:EncodeForPrint(LibDeflate:CompressDeflate(code, { level = 9 }))

	StaticPopup_Show("ThreatPlatesDiagnosisCode", nil, nil, code)
end

-- Window with the text of the diagnosis. It is created once and kept (not released to AceGUI's widget pool), so that
-- its frame can be registered to be closed with Escape.
local DiagnosisWindow

local function ShowDiagnosisWindow(text)
	if not DiagnosisWindow then
		local AceGUI = LibStub("AceGUI-3.0")

		local window = AceGUI:Create("Frame")
		window:SetTitle("Threat Plates Diagnosis")
		window:SetLayout("Fill")
		-- Hide the empty status bar. This does not affect other addons, as the window is never released to the pool.
		window.statustext:GetParent():Hide()

		local edit_box = AceGUI:Create("MultiLineEditBox")
		edit_box:SetLabel("")
		edit_box:DisableButton(true)
		edit_box:SetMaxLetters(0)
		window:AddChild(edit_box)

		-- The text can only be selected and copied, so undo changes by the user
		edit_box:SetCallback("OnTextChanged", function()
			edit_box:SetText(window.DiagnosisText)
		end)
		-- Otherwise, the hidden edit box would still have the keyboard focus when the window is shown again
		window:SetCallback("OnClose", function()
			edit_box:ClearFocus()
		end)

		_G["ThreatPlatesDiagnosisWindow"] = window.frame
		tinsert(UISpecialFrames, "ThreatPlatesDiagnosisWindow")

		window.EditBox = edit_box
		DiagnosisWindow = window
	end

	DiagnosisWindow.DiagnosisText = text
	DiagnosisWindow.EditBox:SetText(text)
	-- The edit box does not get the keyboard focus here, as this would block the player's controls (e.g., in combat)
	DiagnosisWindow:Show()
end

-- Option (lower case): nil, all, or the key of a check. Returns false if the option is unknown.
local function PrintDiagnosis(option)
	if option == nil then
		PrintNameplateDiagnosis()
		return true
	elseif option == "all" then
		local check_results = PrintNameplateDiagnosis()
		for i, check in ipairs(DIAGNOSE_CHECKS) do
			PrintCheckDetails(check, check_results[i])
		end
		return true
	end

	for _, check in ipairs(DIAGNOSE_CHECKS) do
		if check.Key == option then
			PrintVersion()
			PrintCheckDetails(check, RunCheck(check))
			return true
		end
	end
	return false
end

-- Collects the output of the diagnosis and shows it in a window
local function PrintDiagnosisToWindow(option)
	OutputLines = {}
	-- After an error, the output must go to the chat again and the lines collected so far are still useful
	local ok, result = pcall(PrintDiagnosis, option)
	if not ok then
		PrintWarning("Diagnosis failed: " .. EscapeText(result))
	end
	local lines = OutputLines
	OutputLines = nil

	if ok and not result then return false end

	ShowDiagnosisWindow(table.concat(lines, "\n"))
	return true
end

-- /tptp diagnose [window] [code | all | <key of a check>]: without option, the nameplate diagnosis with a summary of all
-- checks; all adds the details of all checks; the key of a check shows only its details; code shows the diagnosis code.
-- With window (before or after the other option), the output is shown in a window to copy it instead of in the chat.
Debug.Diagnose = function(option, second_option)
	option = option and option:lower()
	second_option = second_option and second_option:lower()

	local show_window = option == "window" or second_option == "window"
	if option == "window" then
		option = second_option
	end

	if option == "code" then
		ShowDiagnosisCode() -- always shown in a dialog
		return
	end

	local option_is_known
	if show_window then
		option_is_known = PrintDiagnosisToWindow(option)
	else
		option_is_known = PrintDiagnosis(option)
	end
	if not option_is_known then
		PrintDiagnoseUsage()
	end
end
