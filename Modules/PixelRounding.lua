---------------------------------------------------------------------------------------------------
-- Module: Pixel Rounding
---------------------------------------------------------------------------------------------------
local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

-- Lua APIs
local floor, max, min = floor, max, min

-- WoW APIs
local GetPhysicalScreenSize = GetPhysicalScreenSize
local tDeleteItem = tDeleteItem

-- ThreatPlates APIs
local ANCHOR_POINT_TEXT = Addon.ANCHOR_POINT_TEXT

-- Position of anchor points and text alignments relative to the center
local POSITION_X = {
  LEFT = -0.5, TOPLEFT = -0.5, BOTTOMLEFT = -0.5,
  CENTER = 0, TOP = 0, BOTTOM = 0,
  RIGHT = 0.5, TOPRIGHT = 0.5, BOTTOMRIGHT = 0.5,
}
local POSITION_Y = {
  TOP = 0.5, TOPLEFT = 0.5, TOPRIGHT = 0.5,
  CENTER = 0, MIDDLE = 0, LEFT = 0, RIGHT = 0,
  BOTTOM = -0.5, BOTTOMLEFT = -0.5, BOTTOMRIGHT = -0.5,
}

---------------------------------------------------------------------------------------------------
-- Module Setup
---------------------------------------------------------------------------------------------------
local PixelRoundingModule = Addon.PixelRounding

---------------------------------------------------------------------------------------------------
-- Cached configuration settings
---------------------------------------------------------------------------------------------------
local BorderThickness

---------------------------------------------------------------------------------------------------
-- Layout functions
---------------------------------------------------------------------------------------------------

-- The client draws the edges of bars and borders at the nearest pixel, but texts at the next lower one. As nameplates
-- move by fractions of a pixel, a size that is not a whole number of pixels changes with the position (e.g., a border
-- switches between one and two pixels). So sizes are rounded to whole pixels, and texts are shifted so that they move
-- together with the healthbar.
--
-- No layout queries (e.g., GetSize) here, as these functions are called on every frame of a scale animation (see
-- UpdateHitTestFrameSize in Nameplate.lua).

local function Round(value)
  return floor(value + 0.5)
end

-- Bar and nameplate are centered, so their edges only move at the same time if both sizes are even or both are odd
local function GetBarSize(size, plate_size)
  local bar_size = plate_size + 2 * Round((size - plate_size) / 2)
  return max(bar_size, 2 - plate_size % 2)
end

local function UpdatePlate(tp_frame, plate)
  local _, screen_height = GetPhysicalScreenSize()
  local px = tp_frame:GetScale() * screen_height / 768

  plate.PixelsPerUnit = px
  plate.PixelWidth = max(1, Round(plate.Width * px))
  plate.PixelHeight = max(1, Round(plate.Height * px))
  tp_frame:SetSize(plate.PixelWidth / px, plate.PixelHeight / px)
end

local function UpdateBar(bar, layout, px, plate)
  layout.PixelWidth = GetBarSize(layout.Width * px, plate.PixelWidth)
  layout.PixelHeight = GetBarSize(layout.Height * px, plate.PixelHeight)
  bar:SetSize(layout.PixelWidth / px, layout.PixelHeight / px)
  bar:SetPoint(layout.Point, layout.Plate, layout.Point, Round(layout.X * px) / px, Round(layout.Y * px) / px)
end

local function UpdateBarWidth(bar, layout, px, plate)
  bar:SetWidth(GetBarSize(layout.Width * px, plate.PixelWidth) / px)
end

-- The edge size is set directly, as SetBackdrop would also reset the color of the border
local function SetBorderSize(border, anchor_frame, offset, edge_size)
  border:SetPoint("TOPLEFT", anchor_frame, "TOPLEFT", - offset, offset)
  border:SetPoint("BOTTOMRIGHT", anchor_frame, "BOTTOMRIGHT", offset, - offset)

  border.TopLeftCorner:SetSize(edge_size, edge_size)
  border.TopRightCorner:SetSize(edge_size, edge_size)
  border.BottomLeftCorner:SetSize(edge_size, edge_size)
  border.BottomRightCorner:SetSize(edge_size, edge_size)
  border.TopEdge:SetHeight(edge_size)
  border.BottomEdge:SetHeight(edge_size)
  border.LeftEdge:SetWidth(edge_size)
  border.RightEdge:SetWidth(edge_size)
end

local function UpdateBorder(border, layout, px)
  local edge_size = BorderThickness or max(1, Round(layout.EdgeSize * px))
  local offset = edge_size + Round((layout.Offset - layout.EdgeSize) * px)
  SetBorderSize(border, layout.AnchorFrame, offset / px, edge_size / px)
end

local function UpdateGlow(glow, layout, px, plate)
  local offset = Round(layout.Offset * px)
  -- The upper and lower corners must not overlap in the middle, as this would be visible as a brighter line
  local edge_size = min(Round(layout.EdgeSize * px), floor(plate.PixelHeight / 2 + offset))
  SetBorderSize(glow, layout.AnchorFrame, offset / px, edge_size / px)

  if layout.Inset then
    local inset = (Round(layout.Inset * px) - edge_size) / px
    glow.Center:SetPoint("TOPLEFT", glow.TopLeftCorner, "BOTTOMRIGHT", inset, - inset)
    glow.Center:SetPoint("BOTTOMRIGHT", glow.BottomRightCorner, "TOPLEFT", - inset, inset)
  end
end

-- Returns the nearest position at which a text moves to the next pixel together with the edges of the bar
local function AlignToBar(position, bar_size)
  local fraction = (0.5 + bar_size / 2) % 1
  return Round(position - fraction) + fraction
end

local function UpdateText(text, layout, px)
  local anchor = layout.AnchorFrame.PixelLayout
  local point, relative_point = layout.Point, layout.RelativePoint
  local justify_h, justify_v = layout.JustifyH, layout.JustifyV

  -- Position of the text in pixels, relative to the center of the anchor frame. The size of the text itself is only used
  -- vertically (the font size, which the client rounds to whole pixels), as its width can be secret.
  local x = POSITION_X[relative_point] * anchor.PixelWidth + layout.X * px + (POSITION_X[justify_h] - POSITION_X[point]) * layout.Width * px
  local y = POSITION_Y[relative_point] * anchor.PixelHeight + layout.Y * px + (POSITION_Y[justify_v] - POSITION_Y[point]) * layout.Height * px
  y = y + (0.5 - POSITION_Y[justify_v]) * Round(layout.FontSize * px)

  local offset_x = AlignToBar(x, anchor.PixelWidth) - x
  -- If a text is exactly between two positions, the lower one looks more centered for numbers (no descenders)
  local offset_y = AlignToBar(y + (layout.IsNumber and -0.01 or 0.01), anchor.PixelHeight) - y

  text:SetPoint(point, layout.AnchorFrame, relative_point, layout.X + offset_x / px, layout.Y + offset_y / px)
end

---------------------------------------------------------------------------------------------------
-- Core module code
---------------------------------------------------------------------------------------------------

-- Stores the layout of a region (bar, border, or text), as it must be updated when the scale changes. Regions are
-- updated in the order they were added, so the frame a region is anchored to must be added first.
local function GetLayout(tp_frame, region, update_function)
  local layout = region.PixelLayout
  if not layout then
    layout = {}
    region.PixelLayout = layout
  end

  if layout.Plate ~= tp_frame then
    -- Target and focus highlight are shared by all nameplates
    if layout.Plate then
      tDeleteItem(layout.Plate.PixelLayout.Regions, region)
    end
    layout.Plate = tp_frame

    local regions = tp_frame.PixelLayout.Regions
    regions[#regions + 1] = region
  end

  layout.Update = update_function

  return layout
end

local function UpdateRegion(tp_frame, region, layout)
  local plate = tp_frame.PixelLayout
  layout.Update(region, layout, plate.PixelsPerUnit, plate)
end

-- Must be called after the scale of the nameplate was set and before any of the functions below
function PixelRoundingModule.SetPlateSize(tp_frame, width, height)
  local plate = tp_frame.PixelLayout
  if not plate then
    plate = { Regions = {} }
    tp_frame.PixelLayout = plate
  end

  plate.Width, plate.Height = width, height
  UpdatePlate(tp_frame, plate)
end

function PixelRoundingModule.SetBar(tp_frame, bar, width, height, point, x, y)
  local layout = GetLayout(tp_frame, bar, UpdateBar)
  layout.Width, layout.Height = width, height
  layout.Point, layout.X, layout.Y = point, x, y
  UpdateRegion(tp_frame, bar, layout)
end

function PixelRoundingModule.SetBarWidth(tp_frame, bar, width)
  local layout = GetLayout(tp_frame, bar, UpdateBarWidth)
  layout.Width = width
  UpdateRegion(tp_frame, bar, layout)
end

local function SetBorderLayout(tp_frame, border, update_function, anchor_frame, offset, edge_size, inset)
  local layout = GetLayout(tp_frame, border, update_function)
  layout.AnchorFrame = anchor_frame
  layout.Offset, layout.EdgeSize, layout.Inset = offset, edge_size, inset
  UpdateRegion(tp_frame, border, layout)
end

-- Must be called after SetBackdrop, which sets the edge size as well
function PixelRoundingModule.SetBorder(tp_frame, border, anchor_frame, offset, edge_size)
  SetBorderLayout(tp_frame, border, UpdateBorder, anchor_frame, offset, edge_size)
end

-- For borders with a glow texture, which ignore the border thickness setting (inset: nil without a background)
function PixelRoundingModule.SetGlow(tp_frame, glow, anchor_frame, offset, edge_size, inset)
  SetBorderLayout(tp_frame, glow, UpdateGlow, anchor_frame, offset, edge_size, inset)
end

-- Must be called after setting the justification of the text, which must be anchored to the nameplate or a bar
function PixelRoundingModule.SetTextPoint(tp_frame, text, point, anchor_frame, relative_point, x, y, width, height, font_size, is_number)
  local layout = GetLayout(tp_frame, text, UpdateText)
  layout.AnchorFrame = anchor_frame
  layout.Point, layout.RelativePoint, layout.X, layout.Y = point, relative_point, x, y
  layout.Width, layout.Height, layout.FontSize, layout.IsNumber = width, height, font_size, is_number
  layout.JustifyH, layout.JustifyV = text:GetJustifyH(), text:GetJustifyV()
  UpdateRegion(tp_frame, text, layout)
end

-- Same as Addon.AnchorFrameTo, but aligned to pixels
function PixelRoundingModule.AnchorTextTo(db, tp_frame, text, anchor_frame, width, height, is_number)
  local point = db.Anchor or "CENTER"
  local relative_point = point
  if db.InsideAnchor == false then
    local anchor_point_text = ANCHOR_POINT_TEXT[point]
    point, relative_point = anchor_point_text[2], anchor_point_text[1]
  end

  PixelRoundingModule.SetTextPoint(tp_frame, text, point, anchor_frame, relative_point, db.HorizontalOffset or 0, db.VerticalOffset or 0,
    width, height, db.Font.Size, is_number)
end

-- Like FontModule.UpdateTextSize, but with the bar size from the settings, as the actual size depends on the scale
function PixelRoundingModule.AnchorBarTextTo(db, tp_frame, text, bar, bar_width, bar_height)
  if db.AutoSizing == nil or db.AutoSizing then
    text:SetSize(bar_width, bar_height)
    PixelRoundingModule.AnchorTextTo(db, tp_frame, text, bar, bar_width, bar_height)
  else
    PixelRoundingModule.AnchorTextTo(db, tp_frame, text, bar, db.Width, db.Font.Size)
  end
end

-- Must be called when the scale of a nameplate changes without updating its style
function PixelRoundingModule.UpdateScale(tp_frame)
  local plate = tp_frame.PixelLayout
  local px = plate.PixelsPerUnit
  UpdatePlate(tp_frame, plate)

  -- Without animations, this is called for every event that could change the scale
  if plate.PixelsPerUnit == px then return end

  local regions = plate.Regions
  for i = 1, #regions do
    UpdateRegion(tp_frame, regions[i], regions[i].PixelLayout)
  end
end

---------------------------------------------------------------------------------------------------
-- Update of settings
---------------------------------------------------------------------------------------------------

function PixelRoundingModule.UpdateSettings()
  local db = Addon.db.profile.Appearance
  BorderThickness = db.CustomBorderThickness and db.BorderThickness
end
