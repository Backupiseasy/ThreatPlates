---------------------------------------------------------------------------------------------------
-- Module: Icon
---------------------------------------------------------------------------------------------------
local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

-- Lua APIs

-- WoW APIs

-- ThreatPlates APIs

local masque_groups = {}

local _G =_G
-- Global vars/functions that we don't upvalue since they might get hooked, or upgraded
-- List them here for Mikk's FindGlobals script
-- GLOBALS: 

---------------------------------------------------------------------------------------------------
-- Module Setup
---------------------------------------------------------------------------------------------------
local IconModule = Addon.Icon

---------------------------------------------------------------------------------------------------
-- Cached configuration settings
---------------------------------------------------------------------------------------------------
local UseMasque, UseBorderlessIcons

---------------------------------------------------------------------------------------------------
-- Element code
---------------------------------------------------------------------------------------------------

-- Callbacks for changes in Masque settings
-- local function LibMasqueCallback(...) --self, Addon, Group, SkinID, Backdrop, Shadow, Gloss, Colors, Disabled)
--   Addon.Widgets:UpdateSettings("UniqueIcon")
-- end

function IconModule.RegisterMasqueGroup(widget, name)
  if UseMasque then
    local masque_group = Addon.LibMasque:Group(Addon.ADDON_NAME, name)
    masque_group:RegisterCallback(function() Addon.Widgets:UpdateSettings(widget.Name) end)
    masque_groups[widget] = masque_group
  end
end

local function GetIconTexture(self)
  return (UseMasque and self.icon) or self
end

-- Masque sizes the skin's regions from the button size at skinning time, so re-skin after size changes.
-- The button is anchored to its parent with SetAllPoints, but after a reload its size is not yet resolved
-- from these anchors and it still reports the size of ActionButtonTemplate. So set its size explicitly
-- from the parent before re-skinning, otherwise the icon stays too large until it is re-skinned again.
local function ReSkin(self)
  if not UseMasque then return end

  local width, height = self:GetParent():GetSize()
  if width > 0 and height > 0 then
    self:SetSize(width, height)
  end
  self.MasqueGroup:ReSkin(self)
end

local function SetTPIconTexture(self, texture)
  local icon_texture = self:GetIconTexture()

  icon_texture:SetTexture(texture)

  if UseBorderlessIcons then
    icon_texture:SetTexCoord(.08, .92, .08, .92)
  else
    icon_texture:SetTexCoord(0, 1, 0, 1)
  end

  ReSkin(self)
end

local function GetParentFrame(self)
  return (UseMasque and self) or self:GetParent()
end

local function SetIconTexture(self, texture_info, unitid)
  local icon = (UseMasque and self.icon) or self
  Addon:SetIconTexture(icon, texture_info, unitid)

  ReSkin(self)
end

-- * Icon is an potentical candidate for converting it to a class, I guess
function IconModule.CreateIcon(widget, parent)
  local icon
  if UseMasque then
    icon = _G.CreateFrame("Button", nil, parent, "ActionButtonTemplate")
    icon:EnableMouse(false)
    
    icon.icon = icon:CreateTexture(nil, "BACKGROUND")
    icon.icon:SetAllPoints()

    local masque_group = masque_groups[widget]
    icon.MasqueGroup = masque_group
    masque_group:AddButton(icon)
  else
    icon = parent:CreateTexture(nil, "BACKGROUND")
  end

  icon.SetIconTexture = SetIconTexture
  icon.GetIconTexture = GetIconTexture
  icon.GetParentFrame = GetParentFrame
  icon.SetTPIconTexture = SetTPIconTexture
  icon.ReSkin = ReSkin

  return icon
end

function IconModule.UpdateSettings()
  -- Icons are created either as Masque buttons or as textures, so the Masque setting must not change until the UI
  -- is reloaded (as the option does). Otherwise, a profile change or reset with a different setting results in Lua
  -- errors as existing icons are then accessed as the wrong type.
  if UseMasque == nil then
    UseMasque = (Addon.db.profile.Appearance.UseMasque and Addon.LibMasque) or false
  end
  UseBorderlessIcons = Addon.db.profile.Appearance.UseBorderlessIcons
end