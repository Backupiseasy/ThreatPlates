---------------------------------------------------------------------------------------------------
-- Unique Icon Widget
---------------------------------------------------------------------------------------------------
local ADDON_NAME, Addon = ...

local Widget = Addon.Widgets:NewWidget("UniqueIcon")

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

-- Lua APIs
local type = type

-- WoW APIs
local SetStyle = Addon.Style.SetStyle

-- ThreatPlates APIs
local CUSTOM_GLOW_FUNCTIONS, CUSTOM_GLOW_WRAPPER_FUNCTIONS = Addon.CUSTOM_GLOW_FUNCTIONS, Addon.CUSTOM_GLOW_WRAPPER_FUNCTIONS
local RegisterMasqueGroup, IconCreateIcon = Addon.Icon.RegisterMasqueGroup, Addon.Icon.CreateIcon

local _G =_G
-- Global vars/functions that we don't upvalue since they might get hooked, or upgraded
-- List them here for Mikk's FindGlobals script
-- GLOBALS: CreateFrame, SetPortraitTexture

---------------------------------------------------------------------------------------------------
-- Cached configuration settings
---------------------------------------------------------------------------------------------------
local DefaultGlowColor

---------------------------------------------------------------------------------------------------
-- Widget functions for creation and update
---------------------------------------------------------------------------------------------------
function Widget:Create(tp_frame)
  local widget_frame = _G.CreateFrame("Frame", nil, tp_frame)
  widget_frame:Hide()

  -- Custom Code
  --------------------------------------
  widget_frame:SetFrameLevel(tp_frame:GetFrameLevel() + 14)

  widget_frame.Highlight = _G.CreateFrame("Frame", nil, widget_frame)
  widget_frame.Highlight:SetFrameLevel(tp_frame:GetFrameLevel() + 15)
  widget_frame.HighlightStop = Addon.LibCustomGlow.PixelGlow_Stop

  -- A glow on the castbar is only anchored to it, so it must be shown and hidden together with the castbar
  local castbar = tp_frame.visual.Castbar
  castbar:HookScript("OnShow", function()
    if widget_frame.HighlightOnCastbar then
      widget_frame.Highlight:Show()
    end
  end)
  castbar:HookScript("OnHide", function()
    if widget_frame.HighlightOnCastbar then
      widget_frame.Highlight:Hide()
    end
  end)

  widget_frame.Icon = IconCreateIcon(self, widget_frame) 
  widget_frame.Icon:SetAllPoints()

  widget_frame.HighlightBorder = widget_frame.Icon:GetParentFrame():CreateTexture(nil, "OVERLAY")
  widget_frame.HighlightBorder:SetAllPoints(widget_frame.Icon:GetIconTexture())
  --------------------------------------
  -- End Custom Code

  return widget_frame
end

function Widget:IsEnabled()
  return Addon.UseUniqueWidget -- self.ON is also checked when scanning all custom nameplates
end

local function SetPortraitTexture(icon, unitid)
  local icon_texture = icon:GetIconTexture()
  _G.SetPortraitTexture(icon_texture, unitid)
  -- Masque sizes the skin's regions from the button size at skinning time, so re-skin after size changes.
  -- Re-skin before setting the tex coords, as Masque resets them for the icon region.
  if icon.MasqueGroup then
    icon.MasqueGroup:ReSkin(icon)
  end
  icon_texture:SetTexCoord(0.14644660941, 0.85355339059, 0.14644660941, 0.85355339059)
end

-- Especially when entering an instance, the portrait might not yet be loaded, when OnUnitAdded is called.
-- So, we have to listen for this event to update it when the portrait is available.
function Widget:UNIT_PORTRAIT_UPDATE(unitid)
  if unitid == "player" or unitid == "target" then return end

  local widget_frame = self:GetWidgetFrameForUnit(unitid)
  if widget_frame then
    local unique_setting = widget_frame.unit.CustomPlateSettings
    if unique_setting and self.db.ON and unique_setting.showIcon and unique_setting.UseAutomaticIcon then
      SetPortraitTexture(widget_frame.Icon, unitid)
    end
  end
end

function Widget:OnEnable()
  self:SubscribeEvent("UNIT_PORTRAIT_UPDATE")

  RegisterMasqueGroup(self, "Custom Style")
end

-- function Widget:OnDisable()
--   self:UnsubscribeAllEvents()
-- end

function Widget:EnabledForStyle(style, unit)
  return style ~= "empty" -- (style == "unique" or style == "NameOnly-Unique" or style == "etotem")
end

---------------------------------------------------------------------------------------------------
-- Aura Highlighting
---------------------------------------------------------------------------------------------------

local function UpdateIconTexture(widget_frame, icon_texture, unique_setting)
  widget_frame.Icon:SetTPIconTexture(icon_texture)
end

function Widget:OnUnitAdded(widget_frame, unit)
  local unique_setting = unit.CustomPlateSettings
	if not unique_setting then
		widget_frame:Hide()
		return
	end

  widget_frame:Show()

	local db = self.db

  local show_icon = self.db.ON and unique_setting.showIcon
  if show_icon then
    widget_frame:ClearAllPoints()
    if unit.style == "NameOnly" or unit.style == "NameOnly-Unique" then
      widget_frame:SetPoint("CENTER", widget_frame:GetParent(), db.x_hv, db.y_hv)
    else
      widget_frame:SetPoint("CENTER", widget_frame:GetParent(), db.x, db.y)
    end

    widget_frame:SetSize(db.scale, db.scale)

    local icon = widget_frame.Icon
    if unique_setting.UseAutomaticIcon then
      if unique_setting.Trigger.Type == "Name" then
        SetPortraitTexture(widget_frame.Icon, unit.unitid)
      else
        UpdateIconTexture(widget_frame, unique_setting.AutomaticIcon or unique_setting.icon, unique_setting)
      end
    else
      local icon_texture = unique_setting.icon
      if type(icon_texture) == "string" and icon_texture:sub(-4) == ".blp" then
        icon_texture = "Interface\\Icons\\" .. unique_setting.icon
      end
      UpdateIconTexture(widget_frame, icon_texture, unique_setting)
    end

    if unique_setting.ShowHighlightBorder then
      widget_frame.HighlightBorder:SetTexture(Addon.PATH_ARTWORK .. "HighlightBorder")
      widget_frame.HighlightBorder:Show()
    else
      widget_frame.HighlightBorder:Hide()
    end

    icon:Show()
  else
    widget_frame.Icon:Hide()
    widget_frame.HighlightBorder:Hide()
  end

  local glow_highlight = unique_setting.Effects.Glow
  local glow_frame = glow_highlight.Frame

  widget_frame.HighlightOnCastbar = false

  if glow_frame == "None" then
    widget_frame.Highlight:Hide()
    return
  end

  local anchor_frame
  local style = widget_frame:GetParent().style
  local visual = widget_frame:GetParent().visual
  local frame_level_offset = 0
  if glow_frame == "Healthbar" and style.healthbar.show then
    anchor_frame = visual.Healthbar.Border
    -- For healthbar, the Border glow should be shown above the healthbar (border is -1 framelevel)
    frame_level_offset = (glow_highlight.Type == "Button" and 1) or 0
  elseif glow_frame == "Castbar" and style.castbar.show then
    anchor_frame = visual.Castbar.Border
  elseif glow_frame == "Icon" and show_icon then
    anchor_frame = widget_frame
  end

  if anchor_frame then
    widget_frame.Highlight:ClearAllPoints()
    widget_frame.Highlight:SetAllPoints(anchor_frame)
    widget_frame.Highlight:SetFrameLevel((anchor_frame:GetFrameLevel()))

    -- Stop the previously shown glow effect
    widget_frame.HighlightStop(widget_frame.Highlight)

    local color = (glow_highlight.CustomColor and glow_highlight.Color) or DefaultGlowColor
    local highlight_start = CUSTOM_GLOW_WRAPPER_FUNCTIONS[CUSTOM_GLOW_FUNCTIONS[glow_highlight.Type][1]]
    highlight_start(widget_frame.Highlight, color, frame_level_offset)

    widget_frame.HighlightStop = Addon.LibCustomGlow[CUSTOM_GLOW_FUNCTIONS[glow_highlight.Type][2]]

    if glow_frame == "Castbar" then
      widget_frame.HighlightOnCastbar = true
      widget_frame.Highlight:SetShown(visual.Castbar:IsShown())
    else
      widget_frame.Highlight:Show()
    end
  else
    widget_frame.HighlightStop(widget_frame.Highlight)
    widget_frame.Highlight:Hide()
  end
end

function Widget:UpdateLayout(widget_frame)
  -- As there can be several custom styles with different glow effects be active on a unit, we have to stop all here
  CUSTOM_GLOW_WRAPPER_FUNCTIONS.Glow_Stop(widget_frame.Highlight)

  -- Update the style as custom nameplates might have been changed and some units no longer
  -- may be unique
  -- TODO: This should not be done this way. It would be better to handle
  -- TODO: a custom nameplate update in Nameplate.lua by re-styling all nameplates
  if widget_frame:GetParent().Active and widget_frame.Active then
    SetStyle(widget_frame.unit)
  end
end

function Widget:UpdateSettings()
  self.db = Addon.db.profile.uniqueWidget

  DefaultGlowColor = Addon.DEFAULT_SETTINGS.profile.uniqueSettings["**"].Effects.Glow.Color
end