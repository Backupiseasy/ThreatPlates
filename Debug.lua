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

---------------------------------------------------------------------------------------------------
-- TEMPORARY: P6 measurement (Source/Docs/NameplateLifecyclePlan.md). Measures the cost of the events
-- Blizzard's hidden UnitFrames still process on plates shown by TP. Remove before merging.
--   /tptp perf [seconds]               frame time, FPS and profiler times, nothing changed
--   /tptp perf-ab aura|unit [seconds]  baseline, then switch off the events of hidden Blizzard plates
--                                      and measure again (until /reload)
-- Modes (only plates shown by TP, i.e. with a hidden Blizzard UnitFrame):
--   aura  UNIT_AURA of the UnitFrame and all castbar events (variant B in the plan)
--   unit  all unit events Blizzard registers again on every NAME_PLATE_UNIT_ADDED
--         (CompactUnitFrame_UpdateUnitEvents, NamePlateUnitFrameMixin:OnUnitSet, castbar, AurasFrame,
--         ClassificationFrame) - not the global events of CompactUnitFrame_OnLoad
-- Unregistered events come back on the plate's next NAME_PLATE_UNIT_ADDED; while the test mode is on,
-- they are switched off again right after it.
---------------------------------------------------------------------------------------------------

-- Hand-copied from the UI source (live, 2026-11) - fine for a temporary measurement
local UNIT_FRAME_EVENTS = {
  -- CompactUnitFrame_UpdateUnitEvents
  "UNIT_MAXHEALTH", "UNIT_HEALTH", "UNIT_MAXPOWER", "UNIT_POWER_UPDATE", "UNIT_DISPLAYPOWER",
  "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE", "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_PET", "UNIT_AURA",
  "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_HEAL_PREDICTION", "PLAYER_FLAGS_CHANGED",
  "UNIT_LEVEL", "UNIT_OTHER_PARTY_CHANGED", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED",
  "UNIT_PHASE", "UNIT_CTR_OPTIONS", "UNIT_FLAGS", "PLAYER_GAINS_VEHICLE_DATA", "PLAYER_LOSES_VEHICLE_DATA",
  "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "UNIT_IN_RANGE_UPDATE", "UNIT_DISTANCE_CHECK_UPDATE",
  -- NamePlateUnitFrameMixin:OnUnitSet (unregistered again in OnUnitCleared)
  "UNIT_FACTION", "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
  "RAID_TARGET_UPDATE",
}

-- Per-frame times from the AddOn profiler (Blizzard's own addons may or may not be listed; n/a then)
local PROFILER_SOURCES = {
  "TidyPlates_ThreatPlates", "Blizzard_NamePlates", "Blizzard_UnitFrame", "Blizzard_UIPanels_Game",
  "<all addons>", "<application>",
}

local PerfFrame
local PerfRunning = false
local PerfDisableMode -- set while hidden Blizzard plates have their events switched off

local function GetProfilerLastTime(source)
  local profiler = _G.C_AddOnProfiler
  if not (profiler and profiler.IsEnabled and profiler.IsEnabled()) then return nil end

  local metric = Enum.AddOnProfilerMetric.LastTime
  local ok, value
  if source == "<all addons>" then
    ok, value = pcall(profiler.GetOverallMetric, metric)
  elseif source == "<application>" then
    ok, value = pcall(profiler.GetApplicationMetric, metric)
  else
    ok, value = pcall(profiler.GetAddOnMetric, source, metric)
  end

  if ok and type(value) == "number" then return value end
end

local function CountPlates()
  local all, tp = 0, 0
  for _, plate in pairs(C_NamePlate.GetNamePlates()) do
    all = all + 1
    if plate.TPFrame and plate.TPFrame.Active then
      tp = tp + 1
    end
  end
  return tp, all - tp
end

local function DisableEventsOfHiddenBlizzardPlate(plate, mode)
  local tp_frame = plate.TPFrame
  if not (tp_frame and tp_frame.Active) then return false end

  local unit_frame = plate.UnitFrame
  if not unit_frame or unit_frame:IsForbidden() then return false end

  if mode == "aura" then
    unit_frame:UnregisterEvent("UNIT_AURA")
  else
    for _, event in ipairs(UNIT_FRAME_EVENTS) do
      unit_frame:UnregisterEvent(event)
    end
    if unit_frame.AurasFrame then unit_frame.AurasFrame:UnregisterAllEvents() end
    if unit_frame.ClassificationFrame then unit_frame.ClassificationFrame:UnregisterAllEvents() end
  end

  local castbar = unit_frame.castBar or (unit_frame.CastBarsContainer and unit_frame.CastBarsContainer.castBar)
  if castbar then castbar:UnregisterAllEvents() end

  return true
end

local function DisableEventsOfAllHiddenBlizzardPlates(mode)
  local count = 0
  for _, plate in pairs(C_NamePlate.GetNamePlates()) do
    if DisableEventsOfHiddenBlizzardPlate(plate, mode) then
      count = count + 1
    end
  end
  return count
end

local function GetPerfFrame()
  if not PerfFrame then
    PerfFrame = CreateFrame("Frame")
    PerfFrame:SetScript("OnEvent", function(_, _, unitid)
      -- NAME_PLATE_UNIT_ADDED: Blizzard re-registers the events; switch them off again once all handlers
      -- (Blizzard's and TP's) have run
      C_Timer.After(0, function()
        local plate = PerfDisableMode and C_NamePlate.GetNamePlateForUnit(unitid)
        if plate then
          DisableEventsOfHiddenBlizzardPlate(plate, PerfDisableMode)
        end
      end)
    end)
  end
  return PerfFrame
end

local function MeasureFrameTime(seconds, label, on_done)
  local frame = GetPerfFrame()
  local frames, total, max_elapsed = 0, 0, 0
  local sums, samples = {}, {}

  PerfRunning = true
  frame:SetScript("OnUpdate", function(_, elapsed)
    frames = frames + 1
    total = total + elapsed
    if elapsed > max_elapsed then max_elapsed = elapsed end

    for _, source in ipairs(PROFILER_SOURCES) do
      local value = GetProfilerLastTime(source)
      if value then
        sums[source] = (sums[source] or 0) + value
        samples[source] = (samples[source] or 0) + 1
      end
    end

    if total < seconds then return end

    frame:SetScript("OnUpdate", nil)
    PerfRunning = false

    local result = {
      FrameTime = total / frames * 1000,
      FPS = frames / total,
      MaxFrameTime = max_elapsed * 1000,
      Profiler = {},
    }
    for _, source in ipairs(PROFILER_SOURCES) do
      if samples[source] then
        result.Profiler[source] = sums[source] / samples[source]
      end
    end

    local tp_plates, blizzard_plates = CountPlates()
    Print(("%s: %.2f ms/frame (max %.1f), %.1f fps, %d frames, plates: %d TP, %d Blizzard"):format(
      label, result.FrameTime, result.MaxFrameTime, result.FPS, frames, tp_plates, blizzard_plates))
    for _, source in ipairs(PROFILER_SOURCES) do
      local value = result.Profiler[source]
      Print(("  %s: %s"):format(source, value and ("%.3f ms/frame"):format(value) or "n/a"))
    end

    if on_done then on_done(result) end
  end)
end

Addon.Debug.MeasureFrameTime = function(seconds)
  if PerfRunning then
    Print("Performance: a measurement is already running")
    return
  end

  seconds = seconds or 10
  Print(("Performance: measuring for %d s (events of hidden Blizzard plates: %s) ..."):format(
    seconds, PerfDisableMode and ("off, mode " .. PerfDisableMode) or "on"))
  MeasureFrameTime(seconds, "Result")
end

-- TEMPORARY: L2/P7 measurements, collected in Nameplate.lua (LifecycleStats)
Addon.Debug.PrintLifecycleStats = function()
  local stats = Addon.Debug.LifecycleStats
  if not stats then return end

  local hooked_frames = 0
  for _ in pairs(stats.HookedFrames) do hooked_frames = hooked_frames + 1 end

  Print(("L2 - plates created: %d (%d in combat), avg %.3f ms, max %.3f ms, total %.1f ms"):format(
    stats.PlateCreated, stats.PlateCreatedInCombat,
    stats.PlateCreated > 0 and stats.PlateCreatedTotal / stats.PlateCreated or 0,
    stats.PlateCreatedMax, stats.PlateCreatedTotal))
  Print(("P7 - OnShow hook installs: %d, on already hooked frames: %d, UnitFrames hooked (alive): %d"):format(
    stats.HookInstalls, stats.HookInstallsDuplicate, hooked_frames))
  Print(("P7 - OnShow calls: %d, repeated for the same UnitFrame within one frame: %d"):format(
    stats.OnShowCalls, stats.OnShowSameFrame))
end

Addon.Debug.MeasureBlizzardPlateEvents = function(mode, seconds)
  if mode ~= "aura" and mode ~= "unit" then
    Print("Usage: /tptp perf-ab aura|unit [seconds]")
    return
  elseif PerfRunning then
    Print("Performance: a measurement is already running")
    return
  elseif PerfDisableMode then
    Print("Performance: events of hidden Blizzard plates are already switched off (mode " .. PerfDisableMode ..
      "). /reload first, or use /tptp perf to measure the current state.")
    return
  end

  seconds = seconds or 10
  Print(("Performance: A/B test, mode %s, %d s per phase. Don't move the camera."):format(mode, seconds))

  MeasureFrameTime(seconds, "A (Blizzard events on)", function(result_a)
    PerfDisableMode = mode
    GetPerfFrame():RegisterEvent("NAME_PLATE_UNIT_ADDED")
    local count = DisableEventsOfAllHiddenBlizzardPlates(mode)
    Print(("Performance: events switched off on %d hidden Blizzard plates (until /reload)"):format(count))

    MeasureFrameTime(seconds, "B (Blizzard events off)", function(result_b)
      Print(("Delta B - A: %+.2f ms/frame, %+.1f fps"):format(
        result_b.FrameTime - result_a.FrameTime, result_b.FPS - result_a.FPS))
      for _, source in ipairs(PROFILER_SOURCES) do
        local a, b = result_a.Profiler[source], result_b.Profiler[source]
        if a and b then
          Print(("  %s: %+.3f ms/frame"):format(source, b - a))
        end
      end
      Print("Performance: /reload to restore the events of Blizzard's plates.")
    end)
  end)
end
