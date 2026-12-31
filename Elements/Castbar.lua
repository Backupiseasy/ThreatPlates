---------------------------------------------------------------------------------------------------
-- Element: Castbar
---------------------------------------------------------------------------------------------------
local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

-- Lua APIs
local string_format = string.format

-- WoW APIs
local CreateFrame = CreateFrame
local GetSpellTexture = C_Spell and C_Spell.GetSpellTexture or _G.GetSpellTexture -- Retail now uses C_Spell.GetSpellTexture
local UnitIsUnitTP = Addon.UnitIsUnit

-- ThreatPlates APIs
local FontSetFont, FontSetJustify, FontUpdateText, FontUpdateTextSize = Addon.Font.SetFont, Addon.Font.SetJustify, Addon.Font.UpdateText, Addon.Font.UpdateTextSize
local PixelRoundingSetBar, PixelRoundingSetBorder = Addon.PixelRounding.SetBar, Addon.PixelRounding.SetBorder
local PixelRoundingSetTextPoint, PixelRoundingAnchorBarTextTo = Addon.PixelRounding.SetTextPoint, Addon.PixelRounding.AnchorBarTextTo
local SubscribeEvent = Addon.EventService.Subscribe
local BackdropTemplate = Addon.BackdropTemplate
local L = Addon.L
local EvaluateColorValueFromBoolean = Addon.EvaluateColorValueFromBoolean

local ART_PATH = "Interface\\AddOns\\TidyPlates_ThreatPlates\\Artwork\\"
local INTERRUPT_BORDER_BACKDROP = {
  edgeFile = ART_PATH .. "TP_WhiteSquare",
  edgeSize = 1,
  --insets = { left = 0, right = 0, top = 0, bottom = 0 },
}

---------------------------------------------------------------------------------------------------
-- Local variables
---------------------------------------------------------------------------------------------------

-- Shared by the cast time bindings of all castbars. The remaining time can be secret, so it cannot be checked in Lua.
-- Some channels have a duration of days as they do not really end, so long durations are shown in hours or days.
local CastTimeFormatter
if Addon.HAS_MIDNIGHT_API then
  local rounding_up = _G.Enum.NumericRuleFormatRounding.Up
  CastTimeFormatter = _G.C_StringUtil.CreateNumericRuleFormatter()
  CastTimeFormatter:SetBreakpoints({
    { threshold = 0, format = "%.1f" },
    { threshold = 3600, format = "%dh", components = { { div = 3600, step = 1, rounding = rounding_up } } },
    { threshold = 86400, format = "%dd", components = { { div = 86400, step = 1, rounding = rounding_up } } },
  })
end

---------------------------------------------------------------------------------------------------
-- Element code
---------------------------------------------------------------------------------------------------
local Element = Addon.Elements.NewElement("Castbar")

---------------------------------------------------------------------------------------------------
-- Scripts (functions) for event handling
---------------------------------------------------------------------------------------------------

local function OnUpdate(self, elapsed)
  if self.IsCasting then
    self.Value = self.Value + elapsed

    local current_value = self.MaxValue - self.Value
    if current_value > 0 then
      self:SetValue(self.Value)
      self.CastTime:SetText(string_format("%.1f", current_value))
      self.Spark:SetPoint("CENTER", self:GetStatusBarTexture(), "RIGHT")
      return
    end

    self:SetValue(self.MaxValue)
  elseif self.IsChanneling then
    self.Value = self.Value - elapsed

    if self.Value > 0 then
      self:SetValue(self.Value)
      self.CastTime:SetText(string_format("%.1f", self.Value))
      self.Spark:SetPoint("CENTER", self:GetStatusBarTexture(), "RIGHT")
      return
    end

    self:SetValue(0)
  elseif (self.PostCastHoldTime > 0) then
    self.CastTime:SetText("")
    self.PostCastHoldTime = self.PostCastHoldTime - elapsed
    return
  end

  -- SpellText is a child of castbar.Overlay, so it's already visually hidden along with
  -- castbar - Element.UpdateVisibility (the single authority for both) resyncs its own
  -- shown-flag next time it runs, no need to touch it here too.
  self:GetParent().unit.IsInterrupted = false
  self:Hide()
end

local function OnUpdateMidnight(self, elapsed)
  if self.IsCasting or self.IsChanneling then
    self:SetValue(self.Duration:GetRemainingDuration())
    self.Spark:SetPoint("CENTER", self:GetStatusBarTexture(), "RIGHT")
  elseif self.PostCastHoldTime > 0 then
    self.CastTimeBinding:Disable()
    self.CastTime:SetText("")
    self.PostCastHoldTime = self.PostCastHoldTime - elapsed
  else
    self.CastTimeBinding:Disable()
    self:GetParent().unit.IsInterrupted = false
    self:Hide()
  end
end

-- Must match the branch in Nameplate.lua's OnStartCasting (Addon.HAS_MIDNIGHT_API): it sets castbar.Duration via
-- SetTimerDuration there, and the legacy OnUpdate (Value/MaxValue based) would hide the castbar immediately.
local CastbarOnUpdate = Addon.HAS_MIDNIGHT_API and OnUpdateMidnight or OnUpdate

-- Config mode state (see "Show config mode" below); declared here as UpdateVisibility needs it
local EnabledConfigMode = false
local ConfigModePlate

local function OnHide(self)
  if self.PostCastHoldTime > 0 then
    self:Show()
  end
end

---------------------------------------------------------------------------------------------------
-- Basic castbar functions
---------------------------------------------------------------------------------------------------

local function GetCastbarColor(unit)
	if not unit.unitid then return end

	local db = Addon.db.profile

	local c

  -- Because of this ordering, IsInterrupted must be set to false when a new cast is cast. Otherwise
  -- the interrupt color may be shown for a cast
  --
  -- unit.CastIsNotInterruptible can be secret on any client with Midnight's API surface (not just
  -- Midnight itself - Addon.HAS_MIDNIGHT_API). The else branch's bare `elseif unit.CastIsNotInterruptible
  -- then` was assumed safe (a plain truthy check, no comparison/arithmetic) per CLAUDE.md's guard-pattern
  -- catalogue, but confirmed live to still throw "attempt to perform boolean test on field ... (a secret
  -- boolean value, while execution tainted by 'TidyPlates_ThreatPlates')" - so a bare truthy check on a
  -- secret value is NOT always safe once the calling code itself is tainted; see the correction in
  -- CLAUDE.md's Midnight guard patterns.
  if Addon.HAS_MIDNIGHT_API then
    if unit.IsInterrupted then
      c = db.castbarColorInterrupted
    else
      c = EvaluateColorValueFromBoolean(unit.CastIsNotInterruptible, db.castbarColorShield, db.castbarColor)
    end
  else
    if unit.IsInterrupted then
      c = db.castbarColorInterrupted
    elseif unit.CastIsNotInterruptible then
      c = db.castbarColorShield
    else
      c = db.castbarColor
    end
  end

	db = db.settings.castbar
	if db.BackgroundUseForegroundColor then
		return c.r, c.g, c.b, c.a, c.r, c.g, c.b, 1 - db.BackgroundOpacity
	else
		local color = db.BackgroundColor
		return c.r, c.g, c.b, c.a, color.r, color.g, color.b, 1 - db.BackgroundOpacity
	end
end

local function SetCastbarColor(castbar, unit)
  local rBar, gBar, bBar, aBar, rBackdrop, gBackdrop, bBackdrop, aBackdrop = GetCastbarColor(unit)

  castbar:SetStatusBarColor(rBar or 1, gBar or 1, bBar or 1, aBar or 1)
  castbar.Background:SetVertexColor(rBackdrop or 1, gBackdrop or 1, bBackdrop or 1, aBackdrop or 1)
end

local function UpdateForCast(self, unit)
  SetCastbarColor(self, unit)

  local show = unit.CastIsNotInterruptible
  local db = Addon.db.profile.settings

  -- show (unit.CastIsNotInterruptible) can be secret on any client with Midnight's API surface (not just
  -- Midnight itself - Addon.HAS_MIDNIGHT_API), and SetShown()/Show()/Hide() are not documented as
  -- SecretArguments = "AllowedWhenTainted" the way SetAlphaFromBoolean is (see CLAUDE.md's Midnight guard
  -- patterns) - assumed to behave the same as real Midnight there, same as everywhere else this session.
  if db.castnostop.ShowInterruptShield then
    if Addon.HAS_MIDNIGHT_API then
      self.InterruptShield:SetAlphaFromBoolean(show, 1, 0)
      self.InterruptShield:Show()
    else
      self.InterruptShield:SetShown(show)
    end
  else
    self.InterruptShield:Hide()
  end

  if db.castborder.show and db.castnostop.ShowOverlay then
    if Addon.HAS_MIDNIGHT_API then
      self.InterruptBorder:SetAlphaFromBoolean(show, 1, 0)
      self.InterruptOverlay:SetAlphaFromBoolean(show, 1, 0)
      self.InterruptBorder:Show()
      self.InterruptOverlay:Show()
    else
      self.InterruptBorder:SetShown(show)
      self.InterruptOverlay:SetShown(show)
    end
  else
    self.InterruptBorder:Hide()
    self.InterruptOverlay:Hide()
  end
  
  self.Spark:SetShown(db.castbar.ShowSpark)
end

-- Single authority for castbar/SpellText Show/Hide - the only place in the addon allowed to call
-- Show/Hide/SetShown on these two frames for cast-state-driven visibility. Everything else
-- (style updates, cast start/stop, interrupts) sets state (unit.isCasting, unit.IsInterrupted,
-- self.PostCastHoldTime) and calls this to reconcile, instead of deciding visibility itself.
local function UpdateVisibility(self, tp_frame)
  -- In config mode the castbar is driven by Addon:ConfigCastbar's OnUpdate, which only runs while the castbar
  -- is shown - hiding it here would stop it for good.
  if EnabledConfigMode and ConfigModePlate == tp_frame then
    self:Show()
    return
  end

  local unit = tp_frame.unit
  local spell_text = tp_frame.visual.SpellText

  local show_castbar = tp_frame.style.castbar.show and (unit.isCasting or unit.IsInterrupted or self.PostCastHoldTime > 0)
  self:SetShown(show_castbar)

  -- SpellText is a child of castbar.Overlay; it already inherits castbar's hidden state
  -- visually, but its own shown-flag must still track show_castbar so a later self:Show()
  -- doesn't reveal a SpellText left hidden from a previous, unrelated style evaluation.
  -- No IsInterrupted-specific case here: show_castbar already accounts for that, and
  -- spelltext.show is a plain style/user setting, unrelated to cast/interrupt state.
  local show_spell_text = show_castbar and tp_frame.style.spelltext.show
  spell_text:SetShown(show_spell_text)
  if not show_spell_text then
    -- Every caller that turns show_spell_text true also sets fresh text right before doing so
    -- (OnStartCasting, Addon:UNIT_SPELLCAST_INTERRUPTED, the SPELL_INTERRUPT backfill) - clearing
    -- here is a structural guarantee against stale text (e.g. a past interrupted cast's name)
    -- surviving into some future, unrelated show, regardless of what triggers that show.
    spell_text:SetText("")
  end
end

---------------------------------------------------------------------------------------------------
-- Core element code
---------------------------------------------------------------------------------------------------

-- Called in processing event: NAME_PLATE_CREATED
function Element.PlateCreated(tp_frame)
  local castbar = CreateFrame("StatusBar", nil, tp_frame, BackdropTemplate)
  -- ! Set the texture here; without a set texture, color changes with SetStatusBarColor will not be applied and
  -- ! the set color will be lost
  castbar:SetStatusBarTexture("Interface\\RaidFrame\\Raid-Bar-Hp-Fill")
  castbar:Hide()

  castbar.Border = CreateFrame("Frame", nil, castbar, BackdropTemplate)
  castbar.Background = castbar:CreateTexture(nil, "ARTWORK")
  castbar.InterruptBorder = CreateFrame("Frame", nil, castbar, BackdropTemplate)
  castbar.Overlay = CreateFrame("Frame", nil, castbar, BackdropTemplate)

  -- Static anchors and colors that never change (style-independent):
  castbar.InterruptBorder:SetBackdrop(INTERRUPT_BORDER_BACKDROP)
  castbar.InterruptBorder:SetBackdropBorderColor(1, 0, 0, 1)

  castbar.InterruptOverlay = castbar.Overlay:CreateTexture(nil, "ARTWORK", nil, 2)
  castbar.InterruptShield = castbar.Overlay:CreateTexture(nil, "OVERLAY", nil, 0)

  castbar.InterruptOverlay:SetTexture(ART_PATH .. "Striped_Texture")
  castbar.InterruptOverlay:SetAllPoints(castbar)
  castbar.InterruptOverlay:SetVertexColor(1, 0, 0, 1)

  --frame.InterruptShield:SetAtlas("nameplates-InterruptShield", true)
  castbar.InterruptShield:SetTexture(ART_PATH .. "Interrupt_Shield")
  castbar.InterruptShield:SetPoint("CENTER", castbar, "LEFT")

  castbar.UpdateForCast = UpdateForCast
  castbar.UpdateVisibility = UpdateVisibility

  castbar:SetStatusBarColor(1, 0.8, 0)

  local spark = castbar:CreateTexture(nil, "ARTWORK", nil, 1)
  spark:SetTexture(ART_PATH .. "Spark")
  spark:SetBlendMode("ADD")
  castbar.Spark = spark

  local spell_text = castbar.Overlay:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  spell_text:SetTextColor(1, 1, 1, 1)
  spell_text:SetWordWrap(false) -- otherwise text is wrapped when plate is scaled down; never changes

  -- Remaining cast time
  castbar.CastTime = castbar.Overlay:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  castbar.CastTime:SetTextColor(1, 1, 1, 1)
  castbar.CastTime:SetAllPoints(castbar)
  castbar.CastTime:SetJustifyH("RIGHT")

  if Addon.HAS_MIDNIGHT_API then
    castbar.CastTimeBinding = _G.C_DurationUtil.CreateDurationTextBinding()
    castbar.CastTimeBinding:SetFormatter(CastTimeFormatter)
    castbar.CastTimeBinding:SetFontString(castbar.CastTime)
    castbar.CastTimeBinding:Disable()
  end

  castbar.CastTarget = castbar:CreateFontString(nil, "ARTWORK", "GameFontNormal")

  castbar.IsCasting = false
  castbar.IsChanneling = false
  castbar.PostCastHoldTime = 0
  castbar.Value = 0
  castbar.MaxValue = 0

  castbar:SetScript("OnUpdate", CastbarOnUpdate)
  castbar:HookScript("OnHide", OnHide)

  tp_frame.visual.Castbar = castbar
  tp_frame.visual.SpellText = spell_text
end

-- Called in processing event: NAME_PLATE_UNIT_ADDED
function Element.PlateUnitAdded(tp_frame)
  tp_frame.visual.Castbar.PostCastHoldTime = 0  -- Set to 0 so that the castbar is actually hidden (see statusbar OnHide hook function)
end

-- Called in processing event: NAME_PLATE_UNIT_REMOVED
--function Element.PlateUnitRemoved(tp_frame)
--end


-- Called in processing event: UpdateStyle in Nameplate.lua
function Element.UpdateStyle(tp_frame, style)
  local unit = tp_frame.unit

  local db = Addon.db.profile.settings.castbar

  local target_offset_x, target_offset_y = 0, 0
  if UnitIsUnitTP("target", unit.unitid) then
    target_offset_x = db.x_target
    target_offset_y = db.y_target
  end

  local castbar, castbar_style = tp_frame.visual.Castbar, style.castbar
  local castborder_style = style.castborder

  castbar:ClearAllPoints()
  PixelRoundingSetBar(tp_frame, castbar, castbar_style.width, castbar_style.height, castbar_style.anchor, castbar_style.x + target_offset_x, castbar_style.y + target_offset_y)
  castbar:SetStatusBarTexture(castbar_style.texture)

  local background = castbar.Background
  background:SetTexture(castbar_style.backdrop)
  background:SetPoint("TOPLEFT", castbar:GetStatusBarTexture(), "TOPRIGHT")
  background:SetPoint("BOTTOMRIGHT", castbar, "BOTTOMRIGHT")

  local offset = castborder_style.offset
  local border = castbar.Border
  border:SetBackdrop({
    edgeFile = castborder_style.texture,
    edgeSize = castborder_style.edgesize,
    insets = { left = offset, right = offset, top = offset, bottom = offset },
  })
  border:SetBackdropBorderColor(0, 0, 0, 1)
  border:ClearAllPoints()
  PixelRoundingSetBorder(tp_frame, border, castbar, offset, castborder_style.edgesize)
  border:SetShown(castborder_style.show)

  -- The interrupt border surrounds the castbar's border
  castbar.InterruptBorder:ClearAllPoints()
  PixelRoundingSetBorder(tp_frame, castbar.InterruptBorder, border, INTERRUPT_BORDER_BACKDROP.edgeSize, INTERRUPT_BORDER_BACKDROP.edgeSize)

  -- Set castbar color here otherwise it may be shown sometimes with non-initialized backdrop color (white)
  SetCastbarColor(castbar, unit)

  local scale_factor = castbar_style.height / 10
  castbar.InterruptShield:SetSize(14 * scale_factor, 16 * scale_factor)
  castbar.Spark:SetSize(3, castbar_style.height)

  local spell_text, spell_text_style = tp_frame.visual.SpellText, style.spelltext

  -- At least font must be set as otherwise it results in a Lua error when UnitAdded with SetText is called
  FontSetFont(spell_text, spell_text_style.typeface, spell_text_style.size, spell_text_style.flags, spell_text_style.shadow)

  FontSetJustify(spell_text, spell_text_style.align, spell_text_style.vertical)

  spell_text:ClearAllPoints()
  spell_text:SetSize(spell_text_style.width, spell_text_style.height)
  PixelRoundingSetTextPoint(tp_frame, spell_text, spell_text_style.anchor, castbar, spell_text_style.anchor, db.SpellNameText.HorizontalOffset, db.SpellNameText.VerticalOffset,
    spell_text_style.width, spell_text_style.height, spell_text_style.size)

  -- Show/Hide for the castbar and SpellText is decided exclusively by castbar:UpdateVisibility -
  -- don't set shown state here, a style update can happen mid-interrupt-hold from any unrelated
  -- unit event and must not cut that display short.
  castbar:UpdateVisibility(tp_frame)

  local cast_time = castbar.CastTime

  cast_time:SetFont(spell_text_style.typeface, spell_text_style.size, spell_text_style.flags)
  if db.ShowCastTime then
    FontSetJustify(cast_time, db.CastTimeText.Font.HorizontalAlignment, db.CastTimeText.Font.VerticalAlignment)
    if spell_text_style.shadow then
      cast_time:SetShadowColor(0,0,0, 1)
      cast_time:SetShadowOffset(1, -1)
    else
      cast_time:SetShadowColor(0,0,0,0)
    end

    cast_time:ClearAllPoints()
    cast_time:SetSize(castbar_style.width, castbar_style.height)
    PixelRoundingSetTextPoint(tp_frame, cast_time, "CENTER", castbar, "CENTER", db.CastTimeText.HorizontalOffset, db.CastTimeText.VerticalOffset,
      castbar_style.width, castbar_style.height, spell_text_style.size)

    cast_time:Show()
  else
    cast_time:Hide()
  end

  FontUpdateText(castbar, castbar.CastTarget, db.CastTarget)
  FontUpdateTextSize(castbar, castbar.CastTarget, db.CastTarget)
  PixelRoundingAnchorBarTextTo(db.CastTarget, tp_frame, castbar.CastTarget, castbar, castbar_style.width, castbar_style.height)

  castbar.CastTarget:SetShown(db.CastTarget.Show)

  if db.FrameOrder == "HealthbarOverCastbar" then
    castbar:SetFrameLevel(castbar:GetParent():GetFrameLevel() + 2)
  else
    castbar:SetFrameLevel(castbar:GetParent():GetFrameLevel() + 5)
  end
  castbar.Border:SetFrameLevel(castbar:GetFrameLevel())
  --self.InterruptBorder:SetFrameLevel(self:GetFrameLevel())
  --self.Overlay:SetFrameLevel(self:GetFrameLevel())
end

--function Element.UpdateSettings()
--end

local function TargetUpdate(tp_frame)
  local castbar, castbar_style = tp_frame.visual.Castbar, tp_frame.style.castbar
  local spell_text, spell_text_style = tp_frame.visual.SpellText, tp_frame.style.spelltext

  local target_offset_x, target_offset_y = 0, 0
  if Addon.UnitIsTarget(tp_frame.unit.unitid) then
    local db = Addon.db.profile.settings.castbar
    target_offset_x = db.x_target
    target_offset_y = db.y_target
  end

  castbar:ClearAllPoints()
  PixelRoundingSetBar(tp_frame, castbar, castbar_style.width, castbar_style.height, castbar_style.anchor, castbar_style.x + target_offset_x, castbar_style.y + target_offset_y)
end

SubscribeEvent(Element, "TargetGained", TargetUpdate)
SubscribeEvent(Element, "TargetLost", TargetUpdate)

---------------------------------------------------------------------------------------------------
-- Show config mode
---------------------------------------------------------------------------------------------------

local function ShowOnUnit(unit)
  local db = Addon.db.profile.settings.castbar

  local style = unit.style
  return style ~= "etotem" and style ~= "empty" and
    ((db.ShowInHeadlineView and (style == "NameOnly" or style == "NameOnly-Unique")) or
      (db.show and not (style == "NameOnly" or style == "NameOnly-Unique")))
end

function Addon:ConfigCastbar()
  if not EnabledConfigMode then
    local tp_frame = Addon:GetThreatPlateForTarget()
    if tp_frame then
      local visual = tp_frame.visual
      local castbar = visual.Castbar

      if ShowOnUnit(tp_frame.unit) then
        ConfigModePlate = tp_frame

        castbar:SetScript("OnUpdate", function(self, elapsed)
          if ShowOnUnit(tp_frame.unit) then
            local db = Addon.db.profile.settings

            self:SetMinMaxValues(0, 100)
            self:SetValue(50)
            visual.SpellIcon:SetTexture(GetSpellTexture(11419))
            visual.SpellText:SetText("Portal: Darnassus")
            self.CastTime:SetText(3.5)
            self.CastTarget:SetText("Temple Guard")

            self.Border:SetShown(tp_frame.style.castborder.show)
            self:UpdateForCast({
              unitid = "target",
              CastIsNotInterruptible = tp_frame.style.castnostop.show
            })
            -- UpdateForCast does not correctly show/hide the shield with the above unit data
            self.InterruptShield:SetShown(db.castnostop.ShowInterruptShield)

            self.Spark:SetSize(3, self:GetHeight() + 1)
            self.Spark:SetPoint("CENTER", self, "LEFT", 0.5 * self:GetWidth(), 0)

            visual.SpellText:SetShown(tp_frame.style.spelltext.show)
            self.CastTime:SetShown(db.castbar.ShowCastTime)
            visual.SpellIcon:SetShown(tp_frame.style.spellicon.show)
            self.CastTarget:SetShown(db.castbar.CastTarget.Show)
            self:Show()
          else
            self:SetValue(0) -- don't use self:_Hide() here, otherwise OnUpdate will never be called again
            self.Border:Hide()
            self.InterruptBorder:Hide()
            self.InterruptOverlay:Hide()
            self.InterruptShield:Hide()
            self.Spark:Hide()
            visual.SpellText:Hide()
            self.CastTime:Hide()
            visual.SpellIcon:Hide()
            self.CastTarget:Hide()
          end
        end)

        -- Fix an drawing error where the castbar background is shown white for a few milliseconds when changing
        -- a castbar setting several times in a second (e.g., moving a position slider left/right several times).
        --        castbar.SetStatusBarBackdrop = function(self, backdrop_texture, edge_texture, edge_size, offset)
        --          SetStatusBarBackdropCastbar(self, backdrop_texture, edge_texture, edge_size, offset)
        --          self:SetAllColors(Color:SetCastbarColor(plate.TPFrame.unit))
        --        end

        castbar._Hide = castbar.Hide
        castbar.Hide = function() end

        castbar:Show()
        EnabledConfigMode = true
        Addon:ForceUpdate()
      elseif castbar._Hide then
        castbar:_Hide()
      end
    else
      Addon.Logging.Warning(L["Please select a target unit to enable configuration mode."])
    end
  else
    local castbar = ConfigModePlate.visual.Castbar
    castbar:SetScript("OnUpdate", CastbarOnUpdate)
    castbar.Hide = castbar._Hide
    EnabledConfigMode = false
    castbar:Hide()

    if ConfigModePlate and ConfigModePlate.Active then
      Addon:ForceUpdateOnNameplate(ConfigModePlate)
    end
  end
end