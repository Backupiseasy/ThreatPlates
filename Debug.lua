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
-- TEMPORARY: P6/L2/P7 measurements (Source/Docs/NameplateLifecyclePlan.md). Remove before merging.
--   /tptp perf [seconds]                     frame time, FPS and profiler times, nothing changed
--   /tptp perf-auto [min_plates] [seconds]   automated A/B test of the events Blizzard's hidden UnitFrames
--                                            still process on plates shown by TP (P6), see below
--   /tptp perf-status                        interim result of a running perf-auto
--   /tptp perf-stop                          stop perf-auto, restore all events, print the result
--   /tptp lifecycle-stats                    L2 (plate creation cost) and P7 (OnShow hook installs)
--
-- perf-auto cycles through the phases on, aura, on, unit (default 10 s each, after 1 s to settle):
--   on    all events of Blizzard's UnitFrames registered (normal state)
--   aura  UNIT_AURA of the UnitFrame and all castbar events switched off (variant B in the plan)
--   unit  all unit events Blizzard registers on every NAME_PLATE_UNIT_ADDED switched off
--         (CompactUnitFrame_UpdateUnitEvents, NamePlateUnitFrameMixin:OnUnitSet, castbar, AurasFrame,
--         ClassificationFrame) - not the global events of CompactUnitFrame_OnLoad
-- Only UnitFrames of plates shown by TP (hidden) are changed. The registrations are recorded with
-- IsEventRegistered before switching them off and restored afterwards, so no /reload is needed. Each aura/unit
-- phase is compared with the mean of the two "on" phases around it (paired delta), which cancels out the slow
-- changes of a battleground (number of plates, combat). A phase only counts if it had at least min_plates TP
-- plates on average (default 10) and no frame longer than 1 s (loading screen). The test stops on its own once
-- both modes have at least 8 pairs and a standard error of the delta of at most 0.1 ms, or 30 pairs.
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
local AURA_MODE_UNIT_FRAME_EVENTS = { "UNIT_AURA" }
-- CastingBarMixin:SetUnit
local CASTBAR_EVENTS = {
  "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
  "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_EMPOWER_START",
  "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE",
  "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
  "PLAYER_ENTERING_WORLD",
}
local AURAS_FRAME_EVENTS = { "LOSS_OF_CONTROL_UPDATE", "LOSS_OF_CONTROL_ADDED" }
local CLASSIFICATION_FRAME_EVENTS = { "UNIT_CLASSIFICATION_CHANGED" }

-- Per-frame times from the AddOn profiler (Blizzard's own addons may or may not be listed; n/a then)
local PROFILER_SOURCES = {
  "TidyPlates_ThreatPlates", "Blizzard_NamePlates", "Blizzard_UnitFrame", "Blizzard_UIPanels_Game",
  "<all addons>", "<application>",
}

local AUTO_PHASE_ORDER = { "on", "aura", "on", "unit" }
local AUTO_MODES = { "aura", "unit" }
local AUTO_SETTLE_SECONDS = 1
local AUTO_MAX_FRAME_SECONDS = 1
local AUTO_TICK_SECONDS = 0.5
local AUTO_MIN_PAIRS = 8
local AUTO_MAX_PAIRS = 30
local AUTO_TARGET_SE = 0.1 -- ms

local PerfFrame
local PerfRunning = false
local PerfMode -- nil (all events on), "aura" or "unit"
-- UnitFrame => { Unit = unit token at the time of the snapshot, Registrations = { { frame, event, unit1, unit2 }, ... } }
local DisabledFrames = setmetatable({}, { __mode = "k" })
local AutoRun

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

local function GetEventTargets(unit_frame, mode)
  local targets = { { unit_frame, (mode == "aura" and AURA_MODE_UNIT_FRAME_EVENTS) or UNIT_FRAME_EVENTS } }

  local castbar = unit_frame.castBar or (unit_frame.CastBarsContainer and unit_frame.CastBarsContainer.castBar)
  if castbar then targets[#targets + 1] = { castbar, CASTBAR_EVENTS } end

  if mode == "unit" then
    if unit_frame.AurasFrame then targets[#targets + 1] = { unit_frame.AurasFrame, AURAS_FRAME_EVENTS } end
    if unit_frame.ClassificationFrame then
      targets[#targets + 1] = { unit_frame.ClassificationFrame, CLASSIFICATION_FRAME_EVENTS }
    end
  end

  return targets
end

local function DisableEvents(unit_frame, mode)
  local registrations = {}
  for _, target in ipairs(GetEventTargets(unit_frame, mode)) do
    local frame = target[1]
    for _, event in ipairs(target[2]) do
      local registered, unit1, unit2 = frame:IsEventRegistered(event)
      if registered then
        registrations[#registrations + 1] = { frame, event, unit1, unit2 }
        frame:UnregisterEvent(event)
      end
    end
  end
  DisabledFrames[unit_frame] = { Unit = unit_frame.unit, Registrations = registrations }
end

local function RestoreEvents(unit_frame)
  local snapshot = DisabledFrames[unit_frame]
  DisabledFrames[unit_frame] = nil

  -- If the UnitFrame got another unit (or none) in the meantime, Blizzard has registered its events again
  -- (or cleared them) on its own, so there is nothing to restore
  if not snapshot or unit_frame.unit ~= snapshot.Unit then return end

  for _, registration in ipairs(snapshot.Registrations) do
    local frame, event, unit1, unit2 = registration[1], registration[2], registration[3], registration[4]
    if unit1 then
      frame:RegisterUnitEvent(event, unit1, unit2)
    else
      frame:RegisterEvent(event)
    end
  end
end

-- Switches the events off on all UnitFrames of TP plates (if a mode is set) and restores them on UnitFrames
-- whose plate is shown by Blizzard now (e.g. reaction change in mixed mode) or that were released. Returns the
-- number of TP plates.
local function UpdateDisabledPlates()
  local tp_plates = 0
  local disabled = {}

  for _, plate in pairs(C_NamePlate.GetNamePlates()) do
    local tp_frame = plate.TPFrame
    if tp_frame and tp_frame.Active then
      tp_plates = tp_plates + 1
      local unit_frame = plate.UnitFrame
      if PerfMode and unit_frame and not unit_frame:IsForbidden() then
        if not DisabledFrames[unit_frame] then
          DisableEvents(unit_frame, PerfMode)
        end
        disabled[unit_frame] = true
      end
    end
  end

  for unit_frame in pairs(DisabledFrames) do
    if not disabled[unit_frame] then
      RestoreEvents(unit_frame)
    end
  end

  return tp_plates
end

local function SetPerfMode(mode)
  for unit_frame in pairs(DisabledFrames) do
    RestoreEvents(unit_frame)
  end
  PerfMode = mode
  return UpdateDisabledPlates()
end

local function GetPerfFrame()
  if not PerfFrame then
    PerfFrame = CreateFrame("Frame")
    PerfFrame:SetScript("OnEvent", function(_, _, unitid)
      -- NAME_PLATE_UNIT_ADDED: Blizzard has registered the events of the UnitFrame again, so an old snapshot is
      -- obsolete. Switch them off again once all handlers (Blizzard's and TP's) have run.
      C_Timer.After(0, function()
        local plate = C_NamePlate.GetNamePlateForUnit(unitid)
        local unit_frame = plate and plate.UnitFrame
        if not unit_frame or unit_frame:IsForbidden() then return end

        DisabledFrames[unit_frame] = nil
        if PerfMode and plate.TPFrame and plate.TPFrame.Active then
          DisableEvents(unit_frame, PerfMode)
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
  Print(("Performance: measuring for %d s ..."):format(seconds))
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

---------------------------------------------------------------------------------------------------
-- Automated A/B test (perf-auto)
---------------------------------------------------------------------------------------------------

local function GetPairStatistics(pairs_list)
  local n = #pairs_list
  local stats = { N = n, Delta = 0, SE = math.huge, Base = 0, Plates = 0 }
  if n == 0 then return stats end

  local sum_delta, sum_base, sum_plates = 0, 0, 0
  for _, entry in ipairs(pairs_list) do
    sum_delta = sum_delta + entry.Delta
    sum_base = sum_base + entry.Base
    sum_plates = sum_plates + entry.Plates
  end
  stats.Delta, stats.Base, stats.Plates = sum_delta / n, sum_base / n, sum_plates / n

  if n > 1 then
    local sum_squares = 0
    for _, entry in ipairs(pairs_list) do
      sum_squares = sum_squares + (entry.Delta - stats.Delta) ^ 2
    end
    stats.SE = math.sqrt(sum_squares / (n - 1)) / math.sqrt(n)
  end

  return stats
end

local function FormatPairStatistics(mode, stats)
  if stats.N == 0 then
    return ("%s: no pairs yet"):format(mode)
  elseif stats.N == 1 then
    return ("%s: n=1, delta %+.3f ms/frame"):format(mode, stats.Delta)
  end

  return ("%s: n=%d, delta %+.3f ms/frame +/- %.3f (95%%), %+.1f%% of %.2f ms, %.0f TP plates, %+.3f ms per 10 plates"):format(
    mode, stats.N, stats.Delta, 1.96 * stats.SE, stats.Delta / stats.Base * 100, stats.Base, stats.Plates,
    stats.Plates > 0 and stats.Delta / stats.Plates * 10 or 0)
end

local function AutoRunIsDone()
  for _, mode in ipairs(AUTO_MODES) do
    local stats = GetPairStatistics(AutoRun.Pairs[mode])
    if stats.N < AUTO_MIN_PAIRS or (stats.N < AUTO_MAX_PAIRS and stats.SE > AUTO_TARGET_SE) then
      return false
    end
  end
  return true
end

local function PrintAutoRunResult(final)
  Print(("Performance (perf-auto) %s after %.1f min: %d valid phases, %d discarded (min %d TP plates)"):format(
    final and "result" or "interim result", (GetTime() - AutoRun.StartTime) / 60, AutoRun.ValidPhases,
    AutoRun.DiscardedPhases, AutoRun.MinPlates))
  for _, mode in ipairs(AUTO_MODES) do
    Print("  " .. FormatPairStatistics(mode, GetPairStatistics(AutoRun.Pairs[mode])))
  end
  Print("  Negative delta = faster with the events of hidden Blizzard plates switched off.")
end

local function StopAutoRun(reason)
  if not AutoRun then return end

  local frame = GetPerfFrame()
  frame:SetScript("OnUpdate", nil)
  frame:UnregisterEvent("NAME_PLATE_UNIT_ADDED")
  SetPerfMode(nil)
  PerfRunning = false

  Print("Performance (perf-auto): stopped (" .. reason .. "), all events of Blizzard's plates restored.")
  PrintAutoRunResult(true)
  Addon.Debug.PrintLifecycleStats()
  AutoRun = nil
end

local function StartAutoPhase()
  AutoRun.PhaseIndex = AutoRun.PhaseIndex % #AUTO_PHASE_ORDER + 1
  local condition = AUTO_PHASE_ORDER[AutoRun.PhaseIndex]
  SetPerfMode(condition ~= "on" and condition or nil)

  AutoRun.Phase = {
    Condition = condition, Elapsed = 0, Frames = 0, Measured = 0, Invalid = false,
    PlateSum = 0, PlateSamples = 0,
  }
end

local function FinishAutoPhase()
  local phase = AutoRun.Phase
  local plates = phase.PlateSamples > 0 and phase.PlateSum / phase.PlateSamples or 0
  local valid = not phase.Invalid and phase.Frames > 0 and plates >= AutoRun.MinPlates

  local result = false
  if valid then
    AutoRun.ValidPhases = AutoRun.ValidPhases + 1
    result = { Condition = phase.Condition, FrameTime = phase.Measured / phase.Frames * 1000, Plates = plates }
    if AutoRun.Waiting then
      AutoRun.Waiting = false
      Print("Performance (perf-auto): measuring again")
    end
  else
    AutoRun.DiscardedPhases = AutoRun.DiscardedPhases + 1
    if not AutoRun.Waiting then
      AutoRun.Waiting = true
      Print(("Performance (perf-auto): waiting (%.0f TP plates, need %d%s)"):format(
        plates, AutoRun.MinPlates, phase.Invalid and ", or loading screen" or ""))
    end
  end

  local chain = AutoRun.Chain
  chain[#chain + 1] = result

  -- An "on" phase closes a pair: on, aura/unit, on
  if phase.Condition == "on" then
    local before, test, after = chain[#chain - 2], chain[#chain - 1], chain[#chain]
    if before and test and after and test.Condition ~= "on" then
      local base = (before.FrameTime + after.FrameTime) / 2
      local mode_pairs = AutoRun.Pairs[test.Condition]
      mode_pairs[#mode_pairs + 1] = {
        Delta = test.FrameTime - base,
        Base = base,
        Plates = (before.Plates + test.Plates + after.Plates) / 3,
      }
      Print("Performance (perf-auto): " .. FormatPairStatistics(test.Condition, GetPairStatistics(mode_pairs)))
    end
    -- The closing "on" phase also starts the next pair
    AutoRun.Chain = { result }
  end
end

local function AutoRunOnUpdate(_, elapsed)
  local phase = AutoRun.Phase

  AutoRun.TickElapsed = AutoRun.TickElapsed + elapsed
  local tick = AutoRun.TickElapsed >= AUTO_TICK_SECONDS
  if tick then
    AutoRun.TickElapsed = 0
  end

  phase.Elapsed = phase.Elapsed + elapsed
  if phase.Elapsed > AUTO_SETTLE_SECONDS then
    phase.Frames = phase.Frames + 1
    phase.Measured = phase.Measured + elapsed
    if elapsed > AUTO_MAX_FRAME_SECONDS then phase.Invalid = true end
  end

  -- Catch up plates that changed between TP and Blizzard, and count TP plates. Runs every 0.5 s in all phases
  -- alike, so its own cost cancels out in the deltas.
  if tick then
    local tp_plates = UpdateDisabledPlates()
    if phase.Elapsed > AUTO_SETTLE_SECONDS then
      phase.PlateSum = phase.PlateSum + tp_plates
      phase.PlateSamples = phase.PlateSamples + 1
    end
  end

  if phase.Measured < AutoRun.PhaseSeconds then return end

  FinishAutoPhase()
  if AutoRunIsDone() then
    StopAutoRun("enough data")
  else
    StartAutoPhase()
  end
end

Addon.Debug.StartAutoMeasurement = function(min_plates, phase_seconds)
  if PerfRunning then
    Print("Performance: a measurement is already running (/tptp perf-stop to stop perf-auto)")
    return
  end

  AutoRun = {
    MinPlates = min_plates or 10,
    PhaseSeconds = phase_seconds or 10,
    PhaseIndex = 0,
    Pairs = { aura = {}, unit = {} },
    Chain = {},
    ValidPhases = 0,
    DiscardedPhases = 0,
    TickElapsed = 0,
    Waiting = false,
    StartTime = GetTime(),
  }
  PerfRunning = true

  Print(("Performance (perf-auto): started, phases on/aura/on/unit of %d s, min %d TP plates. Stops on its own; /tptp perf-status, /tptp perf-stop."):format(
    AutoRun.PhaseSeconds, AutoRun.MinPlates))
  Addon.Debug.PrintLifecycleStats()

  local frame = GetPerfFrame()
  frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
  StartAutoPhase()
  frame:SetScript("OnUpdate", AutoRunOnUpdate)
end

Addon.Debug.StopAutoMeasurement = function()
  if AutoRun then
    StopAutoRun("stopped by command")
  else
    Print("Performance (perf-auto): not running")
  end
end

Addon.Debug.PrintAutoMeasurementStatus = function()
  if AutoRun then
    PrintAutoRunResult(false)
  else
    Print("Performance (perf-auto): not running")
  end
end
