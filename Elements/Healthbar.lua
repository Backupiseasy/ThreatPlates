---------------------------------------------------------------------------------------------------
-- Element: Healthbar
---------------------------------------------------------------------------------------------------
local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

-- WoW APIs
local UnitClass = UnitClass
local UnitGetTotalHealAbsorbs = UnitGetTotalHealAbsorbs
local InCombatLockdown = InCombatLockdown
local GetClassColor = C_ClassColor.GetClassColor

-- ThreatPlates APIs
local FontSetInitialFont, FontUpdateText, FontUpdateTextSize = Addon.Font.SetInitialFont, Addon.Font.UpdateText, Addon.Font.UpdateTextSize
local PixelRoundingSetBar, PixelRoundingSetBarWidth = Addon.PixelRounding.SetBar, Addon.PixelRounding.SetBarWidth
local PixelRoundingSetBorder, PixelRoundingAnchorBarTextTo = Addon.PixelRounding.SetBorder, Addon.PixelRounding.AnchorBarTextTo
local SubscribeEvent, UnsubscribeEvent = Addon.EventService.Subscribe, Addon.EventService.Unsubscribe
local BackdropTemplate = Addon.BackdropTemplate
local TransliterateCyrillicLetters = Addon.Localization.TransliterateCyrillicLetters
local UnitIsUnitTP = Addon.UnitIsUnit
local IsSecretValueTP = Addon.IsSecretValue
local GetUnitNameWithSurname = Addon.GetUnitNameWithSurname

local _G =_G
-- Global vars/functions that we don't upvalue since they might get hooked, or upgraded
-- List them here for Mikk's FindGlobals script
-- GLOBALS: CreateFrame, UnitHealth, UnitHealthMax, UnitGetTotalAbsorbs, CreateUnitHealPredictionCalculator, UnitGetDetailedHealPrediction

local IGNORED_STYLES = Addon.IGNORED_STYLES_WITH_NAMEMODE

---------------------------------------------------------------------------------------------------
-- Local variables
---------------------------------------------------------------------------------------------------
local Settings, SettingsHealthbar, SettingsTargetUnit, SettingsTargetUnitHide, SettingsShowOnlyForTarget
local SettingsShowSurname

local COLOR_BLACK = Addon.RGB(0, 0, 0)

---------------------------------------------------------------------------------------------------
-- Element code
---------------------------------------------------------------------------------------------------
local Element = Addon.Elements.NewElement("Healthbar")

---------------------------------------------------------------------------------------------------
-- Additional functions
---------------------------------------------------------------------------------------------------
local UpdateAbsorbs

local EnabledConfigModeHealthbar = false
local UpdateAbsorbsBackupForConfigMode
local UpdateTargetUnitBackupForConfigMode
local ConfigModeScenarioCounter = 0

local function ShowAbsorbStatusBar(healthbar)
  healthbar.AbsorbStatusBar:Show()
  healthbar.AbsorbStatusBar.Overlay:SetShown(Settings.OverlayTexture)
end

local function HideAllAbsorbElements(healthbar)
  healthbar.AbsorbWanted = false
  healthbar.HealAbsorbGlow:Hide()
  healthbar.HealAbsorb:Hide()
  healthbar.HealAbsorbLeftShadow:Hide()
  healthbar.HealAbsorbRightShadow:Hide()
  healthbar.AbsorbStatusBar:Hide()
  healthbar.AbsorbStatusBar.Overlay:Hide()
  healthbar.AbsorbStatusBar.Spark:SetAlpha(0)
  if healthbar.OvershieldBar then healthbar.OvershieldBar:SetAlpha(0) end
  if healthbar.MidnightAbsorbSpark then healthbar.MidnightAbsorbSpark:SetAlpha(0) end
end

-- total_absorb: unclamped raw absorb from UnitGetTotalAbsorbs; nil in Config Mode (OvershieldBar skipped).
local function RenderMidnightAbsorbs(healthbar, absorb_max, absorb_val, absorb_clamped, total_absorb)
  local absorb_sb = healthbar.AbsorbStatusBar
  -- MidnightAbsorbSpark is parented to a separate holder frame, not to absorb_sb, so its
  -- alpha is independent when absorb_sb is hidden via SetAlphaFromBoolean.
  local spark = healthbar.MidnightAbsorbSpark or absorb_sb.Spark
  local overshield = healthbar.OvershieldBar

  absorb_sb:SetMinMaxValues(0, absorb_max)
  absorb_sb:SetValue(absorb_val)
  -- The fill of a StatusBar set with secret values seems to be resolved by the client only after the first
  -- frame it is drawn in, so a freshly shown bar (new nameplate) briefly rendered at full width, including the
  -- striped overlay. Delay showing it by one frame; an already shown bar is updated immediately.
  healthbar.AbsorbWanted = true
  if absorb_sb:IsShown() then
    absorb_sb.Overlay:SetShown(Settings.OverlayTexture)
  elseif not healthbar.AbsorbShowPending then
    healthbar.AbsorbShowPending = true
    C_Timer.After(0, function()
      healthbar.AbsorbShowPending = false
      if healthbar.AbsorbWanted then
        absorb_sb:Show()
        absorb_sb.Overlay:SetShown(Settings.OverlayTexture)
      end
    end)
  end

  spark:ClearAllPoints()

  if overshield and Settings.AlwaysFullAbsorb and total_absorb ~= nil then
    -- OvershieldBar (reverse-fill) shows full shield magnitude when over-absorbing.
    -- SetAlphaFromBoolean is safe for secret absorb_clamped (SecretArguments = "AllowedWhenTainted").
    overshield:SetMinMaxValues(0, absorb_max)
    overshield:SetValue(total_absorb)
    overshield:SetAlphaFromBoolean(absorb_clamped, 1, 0)
    absorb_sb:SetAlphaFromBoolean(absorb_clamped, 0, 1)
    -- Spark at left edge of reverse-fill texture (tracks actual absorb left boundary).
    local overshield_tex = overshield:GetStatusBarTexture()
    spark:SetPoint("TOPLEFT", overshield_tex, "TOPLEFT", -4, 1)
    spark:SetPoint("BOTTOMLEFT", overshield_tex, "BOTTOMLEFT", -4, -1)
  else
    if overshield then overshield:SetAlpha(0) end
    absorb_sb:SetAlpha(1)
    spark:SetPoint("BOTTOMLEFT", healthbar, "BOTTOMRIGHT", -4, -1)
    spark:SetPoint("TOPLEFT", healthbar, "TOPRIGHT", -4, 1)
  end
  -- Spark visible only when over-absorbing; safe with secret bool.
  spark:SetAlphaFromBoolean(absorb_clamped, 1, 0)
end

local function RenderNonMidnightAbsorbs(healthbar, health, health_max, heal_absorb, absorb)
  if Settings.ShowHealAbsorbs and heal_absorb > 0 then
    healthbar.HealAbsorbGlow:SetShown(heal_absorb > health)

    if heal_absorb > health then
      heal_absorb = health
    end

    local heal_absorb_pct = heal_absorb / health_max
    local healthbar_texture = healthbar:GetStatusBarTexture()
    healthbar.HealAbsorb:SetSize(heal_absorb_pct * healthbar:GetWidth(), healthbar:GetHeight())
    healthbar.HealAbsorb:SetPoint("TOPRIGHT", healthbar_texture, "TOPRIGHT", 0, 0)
    healthbar.HealAbsorb:SetPoint("BOTTOMRIGHT", healthbar_texture, "BOTTOMRIGHT", 0, 0)
    healthbar.HealAbsorb:Show()

    local healabsorb_texture = healthbar.HealAbsorb
    healthbar.HealAbsorbLeftShadow:SetPoint("TOPLEFT", healabsorb_texture, "TOPLEFT", 0, 0)
    healthbar.HealAbsorbLeftShadow:SetPoint("BOTTOMLEFT", healabsorb_texture, "BOTTOMLEFT", 0, 0)
    healthbar.HealAbsorbLeftShadow:Show()

    -- The right shadow is only shown if there are absorbs on the health bar.
    if absorb > 0 and Settings.ShowAbsorbs then
      healthbar.HealAbsorbRightShadow:SetPoint("TOPLEFT", healabsorb_texture, "TOPRIGHT", -8, 0)
      healthbar.HealAbsorbRightShadow:SetPoint("BOTTOMLEFT", healabsorb_texture, "BOTTOMRIGHT", -8, 0)
      healthbar.HealAbsorbRightShadow:Show()
    else
      healthbar.HealAbsorbRightShadow:Hide()
    end
  else
    healthbar.HealAbsorbGlow:Hide()
    healthbar.HealAbsorb:Hide()
    healthbar.HealAbsorbLeftShadow:Hide()
    healthbar.HealAbsorbRightShadow:Hide()
  end

  -- Shield absorbs: StatusBar-based, clamped to missing health.
  if Settings.ShowAbsorbs and absorb > 0 and health_max > 0 then
    local missing_health = health_max - health
    healthbar.AbsorbStatusBar:SetMinMaxValues(0, health_max)
    healthbar.AbsorbStatusBar:SetValue(math.min(absorb, missing_health))
    ShowAbsorbStatusBar(healthbar)
    -- Spark: shown when absorb exceeds remaining health (over-absorb).
    if absorb > missing_health then
      local spark = healthbar.AbsorbStatusBar.Spark
      spark:ClearAllPoints()
      if Settings.AlwaysFullAbsorb then
        -- Position spark to indicate actual absorb amount (may extend left of right edge).
        local absorb_offset = math.min(absorb / health_max, 1) * (healthbar.TP_BarWidth or healthbar:GetWidth())
        spark:SetPoint("BOTTOMLEFT", healthbar, "BOTTOMRIGHT", -4 - absorb_offset, -1)
        spark:SetPoint("TOPLEFT", healthbar, "TOPRIGHT", -4 - absorb_offset, 1)
      else
        spark:SetPoint("BOTTOMLEFT", healthbar, "BOTTOMRIGHT", -4, -1)
        spark:SetPoint("TOPLEFT", healthbar, "TOPRIGHT", -4, 1)
      end
      spark:Show()
    else
      healthbar.AbsorbStatusBar.Spark:Hide()
    end
  else
    healthbar.AbsorbStatusBar:Hide()
    healthbar.AbsorbStatusBar.Overlay:Hide()
    healthbar.AbsorbStatusBar.Spark:Hide()
  end
end


-- UnitGetTotalAbsorbs: Mists - Patch 5.2.0 (2013-03-05): Added.
-- UnitGetTotalHealAbsorbs: Mists - Patch 5.4.0 (2013-09-10): Added.
if Addon.WOW_FEATURE_ABSORBS then
  if Addon.HAS_MIDNIGHT_API then
    UpdateAbsorbs = function(tp_frame)
      local healthbar = tp_frame.visual.Healthbar

      if IGNORED_STYLES[tp_frame.stylename] then
        HideAllAbsorbElements(healthbar)
        return
      end

      local calc = healthbar.HealPredictionCalculator

      -- Heal absorbs: hidden on Midnight.
      healthbar.HealAbsorbGlow:Hide()
      healthbar.HealAbsorb:Hide()
      healthbar.HealAbsorbLeftShadow:Hide()
      healthbar.HealAbsorbRightShadow:Hide()

      if not calc then healthbar.AbsorbStatusBar:Hide(); return end

      -- Damage absorbs (shields): values from the calculator are passed directly to C-API StatusBar
      -- methods (SetMinMaxValues, SetValue), safe with secret values.
      if Settings.ShowAbsorbs then
        local unitid = tp_frame.unit.unitid
        _G.UnitGetDetailedHealPrediction(unitid, nil, calc)
        calc:SetMaximumHealthMode(Enum.UnitMaximumHealthMode.Default)
        local absorb_max = calc:GetMaximumHealth()
        local absorb_val, absorb_clamped = calc:GetDamageAbsorbs()
        -- UnitGetTotalAbsorbs returns the unclamped raw absorb; passed only to C-API sinks, safe with secrets.
        local total_absorb = _G.UnitGetTotalAbsorbs(unitid)
        RenderMidnightAbsorbs(healthbar, absorb_max, absorb_val, absorb_clamped, total_absorb)
      else
        healthbar.AbsorbStatusBar:Hide()
        healthbar.AbsorbStatusBar.Overlay:Hide()
        healthbar.AbsorbStatusBar.Spark:SetAlpha(0)
        if healthbar.OvershieldBar then healthbar.OvershieldBar:SetAlpha(0) end
        if healthbar.MidnightAbsorbSpark then healthbar.MidnightAbsorbSpark:SetAlpha(0) end
      end
    end
  else
    UpdateAbsorbs = function(tp_frame)
      local healthbar = tp_frame.visual.Healthbar

      if IGNORED_STYLES[tp_frame.stylename] then
        HideAllAbsorbElements(healthbar)
        return
      end

      -- Code for absorb calculation see CompactUnitFrame.lua
      local unitid = tp_frame.unit.unitid
      local health = _G.UnitHealth(unitid) or 0
      local health_max = _G.UnitHealthMax(unitid) or 0
      local heal_absorb = UnitGetTotalHealAbsorbs(unitid) or 0
      local absorb = _G.UnitGetTotalAbsorbs(unitid) or 0

      if health == 0 or health_max == 0 then
        HideAllAbsorbElements(healthbar)
        return
      end

      RenderNonMidnightAbsorbs(healthbar, health, health_max, heal_absorb, absorb)
    end
  end
else
  UpdateAbsorbs = function() end
end

local function HideTargetUnit(healthbar)
  healthbar.TargetUnit:SetText(nil)
  healthbar.TargetUnit:Hide()
end

local function ShowTargetUnit(healthbar, unitid)
  local target_of_target = healthbar.TargetUnit

  -- If just the color should be updated, unitid will be nil
  if unitid then
    local target_of_target_unit = unitid .. "target"
    if not SettingsTargetUnit.ShowNotMyself or not UnitIsUnitTP("player", target_of_target_unit) then
      local target_of_target_name = GetUnitNameWithSurname(target_of_target_unit, SettingsShowSurname)
      if target_of_target_name then
        -- On HAS_MIDNIGHT_API clients, TransliterateCyrillicLetters only hands the string to
        -- C_Intl.Transliterate (if enabled) and never inspects it in Lua; its result must be
        -- treated as secret like the name itself. Plain ".." concatenation of a secret value just taints
        -- the result rather than erroring (confirmed via Nameplate.lua's UNIT_SPELLCAST_INTERRUPTED
        -- handler) - safe to pass straight into the SetText sink below without a secret-value guard here.
        target_of_target_name = TransliterateCyrillicLetters(target_of_target_name)
        if SettingsTargetUnit.ShowBrackets then
          target_of_target_name = "|cffffffff[|r " .. target_of_target_name .. " |cffffffff]|r"
        end
        target_of_target:SetText(target_of_target_name)

        local _, class_name = UnitClass(target_of_target_unit)
        target_of_target.ClassName = class_name

        target_of_target:Show()
      else
        HideTargetUnit(healthbar)
      end
    else
      HideTargetUnit(healthbar)
    end
  end

  -- Update the color if the element is shown
  if target_of_target:IsShown() then
    local color
    if SettingsTargetUnit.UseClassColor and target_of_target.ClassName then
      if IsSecretValueTP(target_of_target.ClassName) then
        color = GetClassColor(target_of_target.ClassName)
      else
        color = Addon.db.profile.Colors.Classes[target_of_target.ClassName]
      end
    else
      color = SettingsTargetUnit.CustomColor
    end
    target_of_target:SetTextColor(color.r, color.g, color.b)
  end
end

local function UpdateTargetUnit(healthbar, unitid)
  if SettingsTargetUnitHide or (SettingsShowOnlyForTarget and not UnitIsUnitTP("target", unitid)) or (SettingsTargetUnit.ShowOnlyInCombat and not InCombatLockdown()) then
    HideTargetUnit(healthbar)
  else
    ShowTargetUnit(healthbar, unitid)
  end
end

-- The event triggering this function is only subscribed for when target unit is enabled
local function UNIT_TARGET(unitid)
  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if tp_frame then
    UpdateTargetUnit(tp_frame.visual.Healthbar, unitid)
  end
end

-- The event triggering this function is only subscribed for when target unit is enabled
local function UnitThreatUpdate(tp_frame, unit)
  UpdateTargetUnit(tp_frame.visual.Healthbar, unit.unitid)
end

-- The event triggering this function is only subscribed for when target unit is enabled
local function PlayerTargetGained(tp_frame)
  UpdateTargetUnit(tp_frame.visual.Healthbar, tp_frame.unit.unitid)
end

-- The event triggering this function is only subscribed for when target unit is enabled
local function PlayerTargetLost(tp_frame)
  if SettingsShowOnlyForTarget and not Addon.UnitIsTarget(tp_frame.unit.unitid) then
    HideTargetUnit(tp_frame.visual.Healthbar)
  end
end

-- Also called directly from Element.UpdateStyle to restore the border color after SetBackdrop
-- resets it to white.
local function ColorUpdate(tp_frame, color)
  if tp_frame.PlateStyle ~= "HealthbarMode" then return end

  local healthbar = tp_frame.visual.Healthbar
  if Addon.HAS_MIDNIGHT_API then
    healthbar:GetStatusBarTexture():SetVertexColor(color.r, color.g, color.b)
  else
    healthbar:SetStatusBarColor(color.r, color.g, color.b, 1)
  end

  if not SettingsHealthbar.BackgroundUseForegroundColor then
    color = SettingsHealthbar.BackgroundColor
  end
  healthbar.Background:SetVertexColor(color.r, color.g, color.b, 1 - SettingsHealthbar.BackgroundOpacity)

  -- For simplicity, border color is uneffected by marks, threat, etc.
  local border_color
  if tp_frame.stylename == "unique" then
    local unique_setting = tp_frame.unit.CustomPlateSettings
    border_color = (unique_setting and unique_setting.UseBorderColor and unique_setting.BorderColor) or COLOR_BLACK
  elseif SettingsHealthbar.BorderUseForegroundColor then
    border_color = color
  else
    border_color = SettingsHealthbar.BorderColor
  end
  -- 100% color values are not saved in the database
  healthbar.Border:SetBackdropBorderColor(border_color.r or 1, border_color.g or 1, border_color.b or 1, 1)
end

---------------------------------------------------------------------------------------------------
-- Core element code
---------------------------------------------------------------------------------------------------

-- Called in processing event: NAME_PLATE_CREATED
function Element.PlateCreated(tp_frame)
  local healthbar = _G.CreateFrame("StatusBar", nil, tp_frame)
  healthbar:SetFrameLevel(tp_frame:GetFrameLevel() + 5)
  -- ! Set the texture here; without a set texture, color changes with SetStatusBarColor will not be applied and
  -- ! the set color will be lost
  healthbar:SetStatusBarTexture("Interface\\RaidFrame\\Raid-Bar-Hp-Fill")
  --healthbar:Hide()

  local border = _G.CreateFrame("Frame", nil, healthbar, BackdropTemplate)
  border:SetFrameLevel(healthbar:GetFrameLevel())
  healthbar.Border = border

  healthbar.Background = healthbar:CreateTexture(nil, "ARTWORK")

  if Addon.WOW_FEATURE_ABSORBS then
    local healabsorb_bar = healthbar:CreateTexture(nil, "ARTWORK", nil, 2)
    healabsorb_bar:SetVertexColor(0, 0, 0)
    healabsorb_bar:SetAlpha(0.5)

    local healabsorb_glow = healthbar:CreateTexture(nil, "ARTWORK", nil, 4)
    healabsorb_glow:SetTexture([[Interface\RaidFrame\Absorb-Overabsorb]])
    healabsorb_glow:SetBlendMode("ADD")
    healabsorb_glow:SetWidth(8)
    healabsorb_glow:SetPoint("BOTTOMRIGHT", healthbar, "BOTTOMLEFT", 2, 0)
    healabsorb_glow:SetPoint("TOPRIGHT", healthbar, "TOPLEFT", 2, 0)
    healabsorb_glow:Hide()

    healthbar.HealAbsorbLeftShadow = healthbar:CreateTexture(nil, "ARTWORK", nil, 3)
    healthbar.HealAbsorbLeftShadow:SetTexture([[Interface\RaidFrame\Absorb-Edge]])
    healthbar.HealAbsorbRightShadow = healthbar:CreateTexture(nil, "ARTWORK", nil, 3)
    healthbar.HealAbsorbRightShadow:SetTexture([[Interface\RaidFrame\Absorb-Edge]])
    healthbar.HealAbsorbRightShadow:SetTexCoord(1, 0, 0, 1) -- reverse texture (right to left)

    healthbar.HealAbsorb = healabsorb_bar
    healthbar.HealAbsorbGlow = healabsorb_glow

    -- Absorb StatusBar: used for shield display on all Mainline versions.
    -- Anchored to the right edge of the health texture; width set via SetWidth in UpdateStyle.
    local absorb_statusbar = _G.CreateFrame("StatusBar", nil, healthbar)
    absorb_statusbar:SetFrameLevel(healthbar:GetFrameLevel() + 1)
    absorb_statusbar:SetStatusBarTexture("Interface\\RaidFrame\\Shield-Fill")
    absorb_statusbar:SetPoint("TOPLEFT", healthbar:GetStatusBarTexture(), "TOPRIGHT")
    absorb_statusbar:SetPoint("BOTTOMLEFT", healthbar:GetStatusBarTexture(), "BOTTOMRIGHT")
    absorb_statusbar:SetMinMaxValues(0, 1)
    absorb_statusbar:SetValue(0)
    absorb_statusbar:Hide()

    local absorb_overlay = absorb_statusbar:CreateTexture(nil, "ARTWORK", nil, 1)
    absorb_overlay:SetTexture("Interface\\Addons\\TidyPlates_ThreatPlates\\Artwork\\Striped_Texture.tga", true, true)
    absorb_overlay:SetHorizTile(true)
    absorb_overlay:SetPoint("TOPLEFT", absorb_statusbar:GetStatusBarTexture(), "TOPLEFT")
    absorb_overlay:SetPoint("BOTTOMRIGHT", absorb_statusbar:GetStatusBarTexture(), "BOTTOMRIGHT")
    absorb_overlay:Hide()
    absorb_statusbar.Overlay = absorb_overlay

    -- Spark is a texture on absorb_statusbar (not healthbar) so it renders above the StatusBar fill.
    -- A texture on healthbar would be hidden behind absorb_statusbar's child frame (frameLevel+1).
    local absorb_spark = absorb_statusbar:CreateTexture(nil, "ARTWORK", nil, 4)
    absorb_spark:SetTexture("Interface\\RaidFrame\\Shield-Overshield")
    absorb_spark:SetBlendMode("ADD")
    absorb_spark:SetWidth(8)
    absorb_spark:SetPoint("BOTTOMLEFT", healthbar, "BOTTOMRIGHT", -4, -1)
    absorb_spark:SetPoint("TOPLEFT", healthbar, "TOPRIGHT", -4, 1)
    absorb_spark:Hide()
    absorb_statusbar.Spark = absorb_spark

    healthbar.AbsorbStatusBar = absorb_statusbar

    if Addon.HAS_MIDNIGHT_API then
      -- OvershieldBar: covers full healthbar with reverse-fill to visualize total (unclamped) absorb
      -- magnitude when AlwaysFullAbsorb is enabled and the shield exceeds missing health.
      local overshield_bar = _G.CreateFrame("StatusBar", nil, healthbar)
      overshield_bar:SetFrameLevel(healthbar:GetFrameLevel() + 1)
      overshield_bar:SetStatusBarTexture("Interface\\RaidFrame\\Shield-Fill")
      overshield_bar:SetAllPoints(healthbar)
      overshield_bar:SetReverseFill(true)
      overshield_bar:SetAlpha(0)
      healthbar.OvershieldBar = overshield_bar

      -- Midnight spark: parented to a separate holder frame so its alpha is independent of
      -- AbsorbStatusBar's alpha (AbsorbStatusBar is hidden via SetAlphaFromBoolean when
      -- OvershieldBar takes over, which would otherwise hide the spark as a child texture).
      local spark_holder = _G.CreateFrame("Frame", nil, healthbar)
      spark_holder:SetAllPoints(healthbar)
      spark_holder:SetFrameLevel(healthbar:GetFrameLevel() + 2)
      local midnight_spark = spark_holder:CreateTexture(nil, "ARTWORK", nil, 4)
      midnight_spark:SetTexture("Interface\\RaidFrame\\Shield-Overshield")
      midnight_spark:SetBlendMode("ADD")
      midnight_spark:SetWidth(8)
      midnight_spark:SetAlpha(0)
      healthbar.MidnightAbsorbSpark = midnight_spark

      -- Midnight heal prediction calculator (one per nameplate frame, reused across updates).
      local calc = _G.CreateUnitHealPredictionCalculator()
      calc:SetDamageAbsorbClampMode(Enum.UnitDamageAbsorbClampMode.MissingHealthWithoutIncomingHeals)
      calc:SetHealAbsorbClampMode(Enum.UnitHealAbsorbClampMode.MaximumHealth)
      calc:SetHealAbsorbMode(Enum.UnitHealAbsorbMode.Total)
      calc:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MissingHealth)
      calc:SetIncomingHealOverflowPercent(1)
      healthbar.HealPredictionCalculator = calc
    end
  end

  healthbar.TargetUnit = healthbar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  FontSetInitialFont(healthbar.TargetUnit)

  --frame:SetScript("OnSizeChanged", OnSizeChanged)
  tp_frame.visual.Healthbar = healthbar
  tp_frame.visual.healthbar = healthbar -- for backwards compatibility with WeakAuras
end

-- Called in processing event: NAME_PLATE_UNIT_ADDED
function Element.PlateUnitAdded(tp_frame)
  local healthbar = tp_frame.visual.Healthbar
  local unit = tp_frame.unit

  healthbar:SetMinMaxValues(0, unit.healthmax)
  healthbar:SetValue(unit.health)

  UpdateAbsorbs(tp_frame)
  UpdateTargetUnit(healthbar, unit.unitid)
end

-- Called in processing event: NAME_PLATE_UNIT_REMOVED
--function Element.PlateUnitRemoved(tp_frame)
--end

-- Called in processing event: UpdateStyle in Nameplate.lua
function Element.UpdateStyle(tp_frame, style, plate_style)
  local healthbar, healthbar_style = tp_frame.visual.Healthbar, style.healthbar

  -- Must also be done for styles without a healthbar, as the name, status text, and threat glow depend on it
  local frame_level
  if Addon.db.profile.settings.castbar.FrameOrder == "HealthbarOverCastbar" then
    frame_level = tp_frame:GetFrameLevel() + 5
  else
    frame_level = tp_frame:GetFrameLevel() + 4
  end
  healthbar:SetFrameLevel(frame_level)
  if Addon.WOW_FEATURE_ABSORBS then
    healthbar.AbsorbStatusBar:SetFrameLevel(frame_level + 1)
    if Addon.HAS_MIDNIGHT_API and healthbar.OvershieldBar then
      healthbar.OvershieldBar:SetFrameLevel(frame_level + 1)
    end
  end
  healthbar.Border:SetFrameLevel(frame_level - 1)
  tp_frame.visual.EliteBorder:SetFrameLevel(frame_level)
  tp_frame.visual.ThreatGlow:SetFrameLevel(frame_level - 1)

  tp_frame.visual.textframe:SetFrameLevel(frame_level)

  if plate_style == "None" or not healthbar_style.show then
    healthbar:Hide()
    return
  end

  local healthborder_style = style.healthborder
  local bar_width, bar_height = healthbar_style[tp_frame.unit.reaction].width, healthbar_style[tp_frame.unit.reaction].height

  healthbar:SetStatusBarTexture(healthbar_style.texture)
  healthbar:ClearAllPoints()
  PixelRoundingSetBar(tp_frame, healthbar, bar_width, bar_height, healthbar_style.anchor, healthbar_style.x, healthbar_style.y)

  local background = healthbar.Background
  background:SetTexture(Addon.LibSharedMedia:Fetch('statusbar', Settings.backdrop, true))
  background:SetPoint("TOPLEFT", healthbar:GetStatusBarTexture(), "TOPRIGHT")
  background:SetPoint("BOTTOMRIGHT", healthbar, "BOTTOMRIGHT")

  local border = healthbar.Border
  local offset = healthborder_style.offset
  -- A fresh table is passed every time (rather than reusing/mutating one shared table) because
  -- SetBackdrop no-ops when given the same table reference it already has applied, which would
  -- prevent already-created borders from picking up texture/size changes (e.g., re-enabling the
  -- border after disabling it) until the nameplate frame is recreated.
  border:SetBackdrop({
    edgeFile = healthborder_style.texture,
    edgeSize = healthborder_style.edgesize,
    insets = { left = offset, right = offset, top = offset, bottom = offset },
  })
  border:ClearAllPoints()
  PixelRoundingSetBorder(tp_frame, border, healthbar, offset, healthborder_style.edgesize)
  -- SetBackdrop resets the border color to white, so restore it right after
  ColorUpdate(tp_frame, tp_frame.HealthbarColor)

  if Addon.WOW_FEATURE_ABSORBS then
    local absorb_sb = healthbar.AbsorbStatusBar
    healthbar.TP_BarWidth = bar_width
    PixelRoundingSetBarWidth(tp_frame, absorb_sb, bar_width)

    local absorb_texture = Addon.LibSharedMedia:Fetch('statusbar', Settings.texture)
    absorb_sb:SetStatusBarTexture(absorb_texture, true, false)
    local color = Settings.AbsorbColor
    absorb_sb:SetStatusBarColor(color.r, color.g, color.b, color.a)
    color = Settings.OverlayColor
    absorb_sb.Overlay:SetVertexColor(color.r, color.g, color.b, color.a)

    if Addon.HAS_MIDNIGHT_API then
      -- OvershieldBar uses the same texture and color as AbsorbStatusBar.
      local overshield = healthbar.OvershieldBar
      if overshield then
        overshield:SetStatusBarTexture(absorb_texture, true, false)
        color = Settings.AbsorbColor
        overshield:SetStatusBarColor(color.r, color.g, color.b, color.a)
      end
    else
      healthbar.HealAbsorb:SetTexture(healthbar_style.texture, true, false)
      if not Settings.ShowAbsorbs then
        absorb_sb:Hide()
        absorb_sb.Overlay:Hide()
        absorb_sb.Spark:Hide()
      end
    end
  end

  local db_target_unit = Settings.TargetUnit
  FontUpdateText(healthbar, healthbar.TargetUnit, db_target_unit)
  FontUpdateTextSize(healthbar, healthbar.TargetUnit, db_target_unit)
  PixelRoundingAnchorBarTextTo(db_target_unit, tp_frame, healthbar.TargetUnit, healthbar, bar_width, bar_height)
  healthbar.TargetUnit:SetShown(healthbar.TargetUnit:GetText() ~= nil and db_target_unit.Show)

  -- Absorbs are hidden for styles without healthbar (see UpdateAbsorbs), so they must be re-rendered when the
  -- nameplate switches back to the healthbar view (e.g., when the unit is targeted).
  if Addon.WOW_FEATURE_ABSORBS then
    UpdateAbsorbs(tp_frame)
  end

  healthbar:Show()
end

--function Element.UpdateFrame()
--end

local function UnitMaxHealthUpdate(unitid)
  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if tp_frame then
    local healthbar = tp_frame.visual.Healthbar

    if healthbar:IsShown() then
      local unit = tp_frame.unit
      healthbar:SetMinMaxValues(0, unit.healthmax)
      healthbar:SetValue(unit.health)
      UpdateAbsorbs(tp_frame)
    end
  end
end

local function UnitHealthbarUpdate(unitid)
  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if tp_frame then
    local healthbar = tp_frame.visual.Healthbar

    if healthbar:IsShown() then
      local unit = tp_frame.unit
      healthbar:SetValue(unit.health)
      UpdateAbsorbs(tp_frame)
    end
  end
end

function Element.UpdateSettings()
  Settings = Addon.db.profile.settings.healthbar
  SettingsHealthbar = Addon.db.profile.Healthbar

  SettingsTargetUnit = Settings.TargetUnit
  SettingsTargetUnitHide = not SettingsTargetUnit.Show
  SettingsShowOnlyForTarget = SettingsTargetUnit.ShowOnlyForTarget
  SettingsShowSurname = Addon.WOW_FEATURE_REGIONAL_SURNAMES and Addon.db.profile.Name.HealthbarMode.ShowSurname

  SubscribeEvent(Element, "HealthbarColorUpdate", ColorUpdate)

  if SettingsTargetUnit.Show then
    SubscribeEvent(Element, "UNIT_TARGET", UNIT_TARGET)
    SubscribeEvent(Element, "ThreatUpdate", UnitThreatUpdate)
    SubscribeEvent(Element, "TargetLost", PlayerTargetLost)
    SubscribeEvent(Element, "TargetGained", PlayerTargetGained)
  else
    UnsubscribeEvent(Element, "UNIT_TARGET")
    UnsubscribeEvent(Element, "ThreatUpdate")
    UnsubscribeEvent(Element, "TargetLost")
    UnsubscribeEvent(Element, "TargetGained")
  end
end

SubscribeEvent(Element, "UNIT_MAXHEALTH", UnitMaxHealthUpdate)
SubscribeEvent(Element, "UNIT_HEALTH", UnitHealthbarUpdate)
SubscribeEvent(Element, "UNIT_HEALTH_FREQUENT", UnitHealthbarUpdate)
-- UnitGetTotalAbsorbs: Mists - Patch 5.2.0 (2013-03-05): Added.
SubscribeEvent(Element, "UNIT_ABSORB_AMOUNT_CHANGED", UnitHealthbarUpdate)
-- UnitGetTotalHealAbsorbs: Mists - Patch 5.4.0 (2013-09-10): Added.
SubscribeEvent(Element, "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", UnitHealthbarUpdate)

-- Scenarios cycled across all visible nameplates in configuration mode.
-- Non-Midnight with absorbs: { health, health_max, heal_absorb, absorb }
local HEALTHBAR_CONFIG_SCENARIOS = {
  {  70000, 100000,     0, 40000 },  -- 70% HP, over-absorb → bar fill + spark (AlwaysFullAbsorb moves spark)
  {  70000, 100000,     0, 15000 },  -- 70% HP, dmg absorb fill, no spark
  {  70000, 100000, 20000,     0 },  -- 70% HP, heal absorb only (no glow)
  {  30000, 100000, 40000,     0 },  -- 30% HP, heal absorb > health → glow
  {  70000, 100000, 20000, 15000 },  -- 70% HP, heal absorb + dmg absorb
}
-- Midnight: { health, health_max, absorb_max, absorb_val, over_absorb, total_absorb }
-- s[3] = GetMaximumHealth; s[4] = clamped absorb (≤ missing); s[5] = over-absorb bool; s[6] = unclamped total
local HEALTHBAR_CONFIG_SCENARIOS_MIDNIGHT = {
  {  70000, 100000, 100000, 30000, true,  50000 },  -- 70% HP, clamped=30000, total=50000 → over-absorb
  {  70000, 100000, 100000, 20000, false, 20000 },  -- 70% HP, absorb fits within missing health
  {  30000, 100000, 100000, 70000, true,  90000 },  -- 30% HP, clamped=70000, total=90000 → over-absorb
}
-- Classic (no absorbs): { health, health_max }
local HEALTHBAR_CONFIG_HP_SCENARIOS = {
  { 100000, 100000 },  -- 100% HP
  {  70000, 100000 },  -- 70% HP
  {  30000, 100000 },  -- 30% HP
}

local function UpdateHealthbarConfigMode(tp_frame)
  if IGNORED_STYLES[tp_frame.stylename] then return end

  local healthbar = tp_frame.visual.Healthbar

  if not healthbar._config_scenario then
    ConfigModeScenarioCounter = ConfigModeScenarioCounter + 1
    healthbar._config_scenario = ConfigModeScenarioCounter
  end

  if Addon.WOW_FEATURE_ABSORBS then
    if Addon.HAS_MIDNIGHT_API then
      local s = HEALTHBAR_CONFIG_SCENARIOS_MIDNIGHT[((healthbar._config_scenario - 1) % #HEALTHBAR_CONFIG_SCENARIOS_MIDNIGHT) + 1]

      healthbar:SetMinMaxValues(0, s[2])
      healthbar:SetValue(s[1])

      healthbar.HealAbsorbGlow:Hide()
      healthbar.HealAbsorb:Hide()
      healthbar.HealAbsorbLeftShadow:Hide()
      healthbar.HealAbsorbRightShadow:Hide()

      if Settings.ShowAbsorbs then
        RenderMidnightAbsorbs(healthbar, s[3], s[4], s[5], s[6])
      else
        healthbar.AbsorbStatusBar:Hide()
        healthbar.AbsorbStatusBar.Overlay:Hide()
        healthbar.AbsorbStatusBar.Spark:SetAlpha(0)
        if healthbar.OvershieldBar then healthbar.OvershieldBar:SetAlpha(0) end
        if healthbar.MidnightAbsorbSpark then healthbar.MidnightAbsorbSpark:SetAlpha(0) end
      end
    else
      local s = HEALTHBAR_CONFIG_SCENARIOS[((healthbar._config_scenario - 1) % #HEALTHBAR_CONFIG_SCENARIOS) + 1]

      healthbar:SetMinMaxValues(0, s[2])
      healthbar:SetValue(s[1])

      RenderNonMidnightAbsorbs(healthbar, s[1], s[2], s[3], s[4])
    end
  else
    local s = HEALTHBAR_CONFIG_HP_SCENARIOS[((healthbar._config_scenario - 1) % #HEALTHBAR_CONFIG_HP_SCENARIOS) + 1]
    healthbar:SetMinMaxValues(0, s[2])
    healthbar:SetValue(s[1])
  end

  if not SettingsTargetUnitHide then
    local target_unit = healthbar.TargetUnit
    target_unit:SetText("Thrall")
    local color = SettingsTargetUnit.UseClassColor and Addon.db.profile.Colors.Classes["SHAMAN"] or SettingsTargetUnit.CustomColor
    target_unit:SetTextColor(color.r, color.g, color.b)
    target_unit:Show()
  end
end

function Addon:ConfigHealthbar()
  if not EnabledConfigModeHealthbar then
    UpdateAbsorbsBackupForConfigMode = UpdateAbsorbs
    UpdateAbsorbs = UpdateHealthbarConfigMode
    UpdateTargetUnitBackupForConfigMode = UpdateTargetUnit
    UpdateTargetUnit = function() end
    ConfigModeScenarioCounter = 0
    EnabledConfigModeHealthbar = true
    Addon:ForceUpdate()
  else
    -- Clear per-plate scenario assignments so they are re-assigned on next enable.
    for _, tp_frame in Addon:GetActiveThreatPlates() do
      tp_frame.visual.Healthbar._config_scenario = nil
    end
    UpdateAbsorbs = UpdateAbsorbsBackupForConfigMode
    UpdateTargetUnit = UpdateTargetUnitBackupForConfigMode
    ConfigModeScenarioCounter = 0
    EnabledConfigModeHealthbar = false
    Addon:ForceUpdate()
  end
end