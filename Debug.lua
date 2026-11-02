local _, Addon = ...

-- Lua APIs

-- WoW APIs
local LoadAddOn = C_AddOns and C_AddOns.LoadAddOn or _G.LoadAddOn

-- ThreatPlates APIs
local Debug = Addon.Debug
local Meta = Addon.Meta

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

Addon.Debug.PrintUnit = function(unitid)
	local plate = C_NamePlate.GetNamePlateForUnit(unitid)
	if not plate then return end

	local tp_frame = plate.TPFrame
	local unit = tp_frame.unit
	Addon.Logging.Debug("Unit:", UnitName(unitid), "=>", unitid)
	Addon.Logging.Debug("--- IDs -------------------------------------------------------")
	Addon.Logging.Debug("      ID: =", unit.unitid)
	Addon.Logging.Debug("      NPC ID: =", unit.NPCID)
	Addon.Logging.Debug("--- Visibility-------------------------------------------------")
	Addon.Logging.Debug("     Show UnitFrame =", plate.UnitFrame:IsShown())
	Addon.Logging.Debug("     Show TPFrame =", plate.TPFrame:IsShown())
	Addon.Logging.Debug("     Active =", plate.TPFrame.Active)
	Addon.Logging.Debug("-------------------------------------------------------------")

  if unitid then
		local tp_frame = plate.TPFrame
		local unit = tp_frame and tp_frame.unit

		if Addon.IS_MAINLINE then
			Addon.Logging.Debug("  UnitNameplateShowsWidgetsOnly = ", UnitNameplateShowsWidgetsOnly(unitid))
		end
    Addon.Logging.Debug("  Reaction = ", Addon.GetUnitReactionToPlayer(unitid))
    local r, g, b, a = UnitSelectionColor(unitid, true)
    Addon.Logging.Debug("  SelectionColor: r =", ceil(r * 255), ", g =", ceil(g * 255), ", b =", ceil(b * 255), ", a =", ceil(a * 255))
		Addon.Logging.Debug("  -- Threat ---------------------------------")
		Addon.Logging.Debug("    UnitAffectingCombat = ", UnitAffectingCombat(unitid))
		Addon.Logging.Debug("    UnitThreatSituation = ", UnitThreatSituation("player", unitid))
		Addon.Logging.Debug("    Target Unit = ", UnitExists(unitid .. "target"))
		if unit then
      Addon.Logging.Debug("    GetThreatSituation(Unique) = ", unit.ThreatLevel)
		end
		Addon.Logging.Debug("  -- Player Control ---------------------------------")
		Addon.Logging.Debug("    UnitPlayerControlled =", UnitPlayerControlled(unitid))
		Addon.Logging.Debug("    Player is UnitIsOwnerOrControllerOfUnit =", UnitIsOwnerOrControllerOfUnit("player", unitid))
		Addon.Logging.Debug("    Player Pet =", UnitIsUnit(unitid, "pet"))
    Addon.Logging.Debug("    IsOtherPlayersPet =", UnitIsOtherPlayersPet(unitid))
		if Addon.IS_MAINLINE then
			Addon.Logging.Debug("    IsBattlePet =", UnitIsBattlePet(unitid))
		end
		Addon.Logging.Debug("  -- PvP ---------------------------------")
		Addon.Logging.Debug("    PvP On =", UnitIsPVP(unitid))
		Addon.Logging.Debug("    PvP Sanctuary =", UnitIsPVPSanctuary(unitid))

    --		Addon.Logging.Debug("  isFriend = ", TidyPlatesUtilityInternal.IsFriend(unit.name))
    --		Addon.Logging.Debug("  isGuildmate = ", TidyPlatesUtilityInternal.IsGuildmate(unit.name))

		if unit then
			for key, val in pairs(unit) do
				Addon.Logging.Debug(key .. ":", val)
			end	
		else
			Addon.Logging.Debug("  <No TPFrame>")
		end
  end

  Addon.Logging.Debug("--------------------------------------------------------------")
end


function Debug:PrintTarget(unit)
  if Addon.DEBUG then 
    if unit.isTarget then
      self:PrintUnit(unit)
    end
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

--------------------------------------------------------------------------------------------------
-- Frame level monitor
---------------------------------------------------------------------------------------------------

-- Reports active Threat Plates whose frame levels or strata differ from what the addon set, and a target
-- that is not on the highest frame level. It cannot detect if plates actually cover each other: the draw
-- order cannot be read in Lua and position queries on nameplate frames are not allowed (see CLAUDE.md).
local FRAME_LEVEL_MONITOR_INTERVAL = 0.5

local FrameLevelMonitor

-- Only shown frames are checked, as a hidden element keeps its levels until the next style update.
local function CheckFrameLayering(problems, name, frame, tp_frame, expected_offset, expected_strata)
  if not frame or not frame:IsShown() then return end

  local offset = frame:GetFrameLevel() - tp_frame:GetFrameLevel()
  if offset ~= expected_offset then
    problems[#problems + 1] = name .. " offset " .. offset .. " instead of " .. expected_offset
  end

  local strata = frame:GetFrameStrata()
  if strata ~= expected_strata then
    problems[#problems + 1] = name .. " strata " .. strata .. " instead of " .. expected_strata
  end
end

local function GetPlateLayeringProblem(tp_frame)
  local db = Addon.db.profile
  local strata = db.Appearance.FrameStrata
  local healthbar_over_castbar = db.settings.castbar.FrameOrder == "HealthbarOverCastbar"
  local visual = tp_frame.visual
  local problems = {}

  CheckFrameLayering(problems, "Healthbar", visual.Healthbar, tp_frame, (healthbar_over_castbar and 5) or 4, strata)
  CheckFrameLayering(problems, "Castbar", visual.Castbar, tp_frame, (healthbar_over_castbar and 2) or 5, strata)
  CheckFrameLayering(problems, "Auras", tp_frame.widgets.Auras, tp_frame, (db.AuraWidget.FrameOrder == "HEALTHBAR_AURAS" and 1) or 9, strata)

  if tp_frame:GetFrameStrata() ~= strata then
    problems[#problems + 1] = "tp_frame strata " .. tp_frame:GetFrameStrata() .. " instead of " .. strata
  end

  return (#problems > 0 and table.concat(problems, ", ")) or nil
end

-- A problem must exist in two consecutive checks to ignore short-lived states, e.g., while a plate is updated.
local function UpdateProblem(key, problem, details)
  if not problem then
    FrameLevelMonitor.Suspected[key], FrameLevelMonitor.Reported[key] = nil, nil
  elseif FrameLevelMonitor.Suspected[key] ~= problem then
    FrameLevelMonitor.Suspected[key] = problem
  elseif FrameLevelMonitor.Reported[key] ~= problem then
    FrameLevelMonitor.Reported[key] = problem
    FrameLevelMonitor.Problems = FrameLevelMonitor.Problems + 1
    Print("Frame levels:", key, "=>", problem, details or "")
  end
end

local function CheckFrameLevels()
  local highest_level, highest_plate = -1, nil

  for _, tp_frame in Addon:GetActiveThreatPlates() do
    local plate = tp_frame.Parent
    local level = plate:GetFrameLevel()
    if Addon.IsSecretValue(level) then return end

    if level > highest_level then
      highest_level, highest_plate = level, plate
    end

    UpdateProblem(plate:GetName(), GetPlateLayeringProblem(tp_frame))
  end

  local target_plate = C_NamePlate.GetNamePlateForUnit("target")
  local target_problem
  if target_plate and target_plate.TPFrame and target_plate.TPFrame.Active and target_plate ~= highest_plate then
    target_problem = "not on the highest frame level"
  end
  UpdateProblem("Target", target_problem, target_problem and
    (target_plate:GetName() .. " " .. target_plate:GetFrameLevel() .. " < " .. highest_plate:GetName() .. " " .. highest_level))

  FrameLevelMonitor.Checks = FrameLevelMonitor.Checks + 1
end

local function PrintFrameLevelSummary()
  local levels = {}
  for _, tp_frame in Addon:GetActiveThreatPlates() do
    levels[#levels + 1] = tp_frame.Parent:GetFrameLevel()
  end
  table.sort(levels)

  local smallest_gap
  for i = 2, #levels do
    local gap = levels[i] - levels[i - 1]
    smallest_gap = (smallest_gap and math.min(smallest_gap, gap)) or gap
  end
  Print("Frame levels: active plates =", #levels, ", levels =", levels[1], "-", levels[#levels], ", smallest gap =", smallest_gap)

  local target_plate = C_NamePlate.GetNamePlateForUnit("target")
  local tp_frame = target_plate and target_plate.TPFrame
  if tp_frame then
    Print("Frame levels: target flattens render layers: plate =", target_plate:GetEffectivelyFlattensRenderLayers(),
      ", tp_frame =", tp_frame:GetEffectivelyFlattensRenderLayers())
  end
end

Addon.Debug.ToggleFrameLevelMonitor = function()
  if FrameLevelMonitor then
    FrameLevelMonitor.Ticker:Cancel()
    Print("Frame levels: monitor stopped, checks =", FrameLevelMonitor.Checks, ", problems =", FrameLevelMonitor.Problems)
    FrameLevelMonitor = nil
    return
  end

  FrameLevelMonitor = {
    Ticker = C_Timer.NewTicker(FRAME_LEVEL_MONITOR_INTERVAL, CheckFrameLevels),
    Suspected = {},
    Reported = {},
    Checks = 0,
    Problems = 0,
  }

  Print("Frame levels: monitor started")
  PrintFrameLevelSummary()
end
