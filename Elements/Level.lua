---------------------------------------------------------------------------------------------------
-- Element: Unit Level
---------------------------------------------------------------------------------------------------
local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

-- Lua APIs

-- WoW APIs
local UnitEffectiveLevel, UnitPlayerControlled = UnitEffectiveLevel, UnitPlayerControlled
local GetEffectiveMaxLevelForPlayer = GameRulesUtil.GetEffectiveMaxLevelForPlayer

-- ThreatPlates APIs
local SubscribeEvent = Addon.EventService.Subscribe
local FontSetJustify = Addon.Font.SetJustify

---------------------------------------------------------------------------------------------------
-- Cached configuration settings
---------------------------------------------------------------------------------------------------
local SettingsHideAtMaxLevel

---------------------------------------------------------------------------------------------------
-- Element code
---------------------------------------------------------------------------------------------------

local Element = Addon.Elements.NewElement("Level")

local function IsHiddenAtMaxLevel(unit)
  if not SettingsHideAtMaxLevel then return false end

  local max_level = GetEffectiveMaxLevelForPlayer()
  return unit.level == max_level and UnitEffectiveLevel("player") == max_level and
    (unit.type == "PLAYER" or UnitPlayerControlled(unit.unitid))
end

-- Called in processing event: NAME_PLATE_CREATED
function Element.PlateCreated(tp_frame)
  -- Level text is not shown in headline view, so anchoring it to the healthbar is ok
  local level_text = tp_frame.visual.Healthbar:CreateFontString(nil, "ARTWORK", "GameFontNormal")

  tp_frame.visual.LevelText = level_text
end

-- Called in processing event: NAME_PLATE_UNIT_ADDED
function Element.PlateUnitAdded(tp_frame)
  local level_text = tp_frame.visual.LevelText
  local unit = tp_frame.unit

  local unit_level = unit.level
  if unit_level < 0 or IsHiddenAtMaxLevel(unit) then
    level_text:SetText("")
  else
    level_text:SetText((unit.isElite and "+" or "") .. unit.level)
  end

  local color = unit.LevelColor
  level_text:SetTextColor(color.r, color.g, color.b)
end

-- Called in processing event: NAME_PLATE_UNIT_REMOVED
--function Element.PlateUnitRemoved(tp_frame)
--  tp_frame.visual.ThreatGlow:Hide() -- done in UpdateStyle
--end

function Element.UpdateStyle(tp_frame, style, plate_style)
  local level_text = tp_frame.visual.LevelText
  local style = style.level

  -- At least font must be set as otherwise it results in a Lua error when UnitAdded with SetText is called
  level_text:SetFont(style.typeface, style.size, style.flags)

  if plate_style == "None" or not style.show then
    level_text:Hide()
    return
  end

  FontSetJustify(level_text, style.align, style.vertical)

  if style.shadow then
    level_text:SetShadowColor(0,0,0, 1)
    level_text:SetShadowOffset(1, -1)
  else
    level_text:SetShadowColor(0,0,0,0)
  end

  level_text:SetSize(style.width, style.height)
  level_text:ClearAllPoints()
  level_text:SetPoint(style.anchor, tp_frame, style.anchor, style.x, style.y)

  level_text:Show()
end

function Element.UpdateSettings()
  SettingsHideAtMaxLevel = Addon.db.profile.settings.level.HideAtMaxLevel
end

local function UNIT_LEVEL(unitid)
  -- When the player reaches the maximum level, the level of other units may have to be hidden
  if unitid == "player" and SettingsHideAtMaxLevel then
    for _, tp_frame in Addon:GetActiveThreatPlates() do
      if tp_frame.PlateStyle ~= "None" then
        Element.PlateUnitAdded(tp_frame)
      end
    end
    return
  end

  local tp_frame = Addon:GetThreatPlateForUnit(unitid)
  if tp_frame and tp_frame.PlateStyle ~= "None" then
    Element.PlateUnitAdded(tp_frame)
  end
end

SubscribeEvent(Element, "UNIT_LEVEL", UNIT_LEVEL)
