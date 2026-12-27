---------------------
-- Widget Handling --
---------------------
local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

-- Lua APIs
local pairs = pairs

-- WoW APIs

-- ThreatPlates APIs
local EventServiceSubscribe, EventServiceSubscribeUnitEvent, EventServicePublish = Addon.EventService.Subscribe, Addon.EventService.SubscribeUnitEvent, Addon.EventService.Publish
local EventServiceUnsubscribe, EventServiceUnsubscribeAll = Addon.EventService.Unsubscribe, Addon.EventService.UnsubscribeAll

local _G = _G
-- Global vars/functions that we don't upvalue since they might get hooked, or upgraded
-- List them here for Mikk's FindGlobals script
-- GLOBALS: CreateFrame

local WidgetHandler = {
  Widgets = {},
  EnabledWidgets = {},
  EnabledTargetWidgets = {},
  EnabledFocusWidget = nil,
  --RegisteredEventsByWidget = {}
}

Addon.Widgets = WidgetHandler

---------------------------------------------------------------------------------------------------
-- Event handling stuff
---------------------------------------------------------------------------------------------------
WidgetHandler.EventHandlerFrame = _G.CreateFrame("Frame", nil, WorldFrame)

-- register_for_current_expansion: optional, false if the widget does not need the event in the current WoW version,
-- although the event exists there (see WOW_EVENTS in Compatibility.lua)
local function SubscribeEvent(widget, event, func, register_for_current_expansion)
  EventServiceSubscribe(widget, event, func, register_for_current_expansion)

  --  if not WidgetHandler.RegisteredEventsByWidget[event] then
--    WidgetHandler.RegisteredEventsByWidget[event] = {}
--  end
--
--  WidgetHandler.RegisteredEventsByWidget[event][widget] = func or true
--  WidgetHandler.EventHandlerFrame:RegisterEvent(event)
end

local function SubscribeUnitEvent(widget, event, unitid, func, register_for_current_expansion)
  EventServiceSubscribeUnitEvent(widget, event, unitid, func, register_for_current_expansion)

  --  if not widget.EventHandlerFrame then
  WidgetHandler.EventHandlerFrame = _G.CreateFrame("Frame", nil, WorldFrame)
  --    widget.EventHandlerFrame.Widget = widget
  --    widget.EventHandlerFrame:SetScript("OnEvent", UnitEventHandler)
  --  end
  --
  --  widget.RegistedUnitEvents[event] = func or true
  --  widget.EventHandlerFrame:RegisterUnitEvent(event, unitid)
end

local function PublishEvent(widget, event, ...)
  EventServicePublish(event, ...)
end

local function UnsubscribeEvent(widget, event)
  EventServiceUnsubscribe(widget, event)

--  if WidgetHandler.RegisteredEventsByWidget[event] then
--    WidgetHandler.RegisteredEventsByWidget[event][widget] = nil
--
--    if next(WidgetHandler.RegisteredEventsByWidget[event]) == nil then -- last registered widget removed?
--      WidgetHandler.EventHandlerFrame:UnregisterEvent(event)
--    end
--  end
--
--  if widget.EventHandlerFrame then
--    widget.EventHandlerFrame:UnregisterEvent(event)
--    widget.RegistedUnitEvents[event] = nil
--  end
end

local function UnsubscribeAllEvents(widget)
  EventServiceUnsubscribeAll(widget)
--  for event, _ in pairs(WidgetHandler.RegisteredEventsByWidget) do
--    UnregisterEvent(widget, event)
--  end
--
--  -- Also remove all remaining registered unit events (that are not in RegisteredEventsByWidget)
--  for event, _ in pairs(widget.RegistedUnitEvents) do
--    widget.EventHandlerFrame:UnregisterEvent(event)
--  end
--  widget.RegistedUnitEvents = {}
end

---------------------------------------------------------------------------------------------------
-- Helper functions for widgets
---------------------------------------------------------------------------------------------------

-- widget_frame could be nil if the widget was disabled and is enabled as part of a profile switch, as
-- InitializeWidget updates the settings first and EnableWidget creates the missing frames afterwards
local function UpdateAllFrames(widget)
  for _, tp_frame in Addon:GetActiveThreatPlates() do
    local widget_frame = tp_frame.widgets[widget.Name]
    if widget_frame and widget_frame.Active then
      widget:UpdateFrame(widget_frame, tp_frame.unit)
    end
  end
end

-- If no event to fire as part of the update is specified, QuestUpdate is used
local function UpdateAllFramesWithPublish(widget, event)
  for _, tp_frame in Addon:GetActiveThreatPlates() do
    local widget_frame = tp_frame.widgets[widget.Name]
    if widget_frame and widget_frame.Active then
      widget:UpdateFrame(widget_frame, tp_frame.unit)
    end

    -- Publish that unit data was changed (for color updates of healthbar/name)
    --print ("UpdateAllFramesWithPublish: Fire Event =>", event, "for", tp_frame.unit.name)
    widget:PublishEvent(event, tp_frame)
  end
end

---------------------------------------------------------------------------------------------------
-- Widget creation and handling
--   * InitializeWidget and InitializeAllWidgets
--       - To initialize a widget, first Widget:IsEnabled() is called. You should at least check if the
--         widget is enabled in general (db.ON, db.ShowInHeadlineView).
--           * You need to make sure that all configuration settings that are checked here, i.e., that
--             define if a widget is enabled or not, use SetValueEnabled as setter function. If you just
--             use the default GetValue, the widget is not enabled (as only UpdateSettings is called)
--             and, e.g., events may not be registered.
--           * You may check additional conditions (like Combo Points widget checks for the current
--             spec actually having combo points). But if these conditions may change without Reload UI
--             make sure to keep a even active (e.g., ACTIVE_TALENT_GROUP_CHANGED) to be able to react
--             to that.
--       - After that, eithr WidgetHandler:EnableWidget() or WidgetHandler:DisableWidget() are called.
--         For EnableWidget(): Here, for all nameplates created
--           - the widget frame is created (if not already done) with Widget:Create(),
--           - afterwards,
--             - it is checked if the widget is enabled for the plate's current style
--               with Widget:EnabledForStyle()
--             - if true, the widget frame is set to Active and initialized with the nameplate's
--               unit with Widget:OnUnitAdded()
--           - At last, Widget:OnEnable() is called (if implemented) or . Here, you can register events
--         For DisableWidget():
--           - Widget:OnDisable() is called if immplemented. Here, you can disable all events if the are
--             required when the widget is disabled (for Combo Points widget, e.g, ACTIVE_TALENT_GROUP_CHANGED
--             will be active even afterwards as the player may switch to a spec with combo points).
--           - Afterwards, all widget frames for all nameplates created will be hidden (if it's not a
--             target only widget)
--             For target-only widgets, you have to hide the widget frame in Widget:OnDisable()
--
-- Optional funcations are:
--   * OnEnable
--   * OnDisable
--   * UpdateFrame (if UpdateAllFrames is used)
--   * UpdateSettings (not yet fully implemented)
--
-- If using UpdateSettings (like Auras and ComboPoints do it right now):
--   Whenever another widget function is called, make sure the settings (stored in the widget object
--   are up-to-date. Otherwise widget frames are created/updated/accessed with deprecated settings
--   which may - worst case scenario - result in Lua errors.
--   <to be described>
-- When iterating over widget frames (GetNamePlates() or PlatesCreated) be sure to always consider the
-- following:
--
---------------------------------------------------------------------------------------------------
function WidgetHandler:NewWidget(widget_name)
  local widget = {
    Name = widget_name,
    WidgetHandler = WidgetHandler,
    --
    --RegistedUnitEvents = {},
    --
    SubscribeEvent = SubscribeEvent,
    SubscribeUnitEvent = SubscribeUnitEvent,
    PublishEvent = PublishEvent,
    UnsubscribeEvent = UnsubscribeEvent,
    UnsubscribeAllEvents = UnsubscribeAllEvents,
    --
    UpdateAllFrames = UpdateAllFrames,
    UpdateAllFramesWithPublish = UpdateAllFramesWithPublish,
    -- Default functions for enabling/disabling the widget
    OnEnable = function(self) end, -- do nothing
    OnDisable = function(self)
      self:UnsubscribeAllEvents()
    end,
    GetWidgetFrameForUnit = function(self, unitid)
      local tp_frame = Addon:GetThreatPlateForUnit(unitid)
      if tp_frame then
        local widget_frame = tp_frame.widgets[self.Name]
        if widget_frame and widget_frame.Active then
          return widget_frame
        end
      end
    end,
  }

  self.Widgets[widget_name] = widget

  return widget
end

function WidgetHandler:NewTargetWidget(widget_name)
  local widget = self:NewWidget(widget_name)

  widget.TargetOnly = true

  return widget
end

function WidgetHandler:NewFocusWidget(widget_name)
  local widget = self:NewWidget(widget_name)

  widget.FocusOnly = true

  return widget
end

function WidgetHandler:IsEnabled(widget_name)
  local widget = self.Widgets[widget_name]
  return widget and widget:IsEnabled()
end

function WidgetHandler:InitializeWidget(widget_name)
  local widget = self.Widgets[widget_name]

  if widget:IsEnabled() then
    self:UpdateSettings(widget_name)
    self:EnableWidget(widget_name)
  else
    self:DisableWidget(widget_name)
  end
end

function WidgetHandler:InitializeAllWidgets()
  -- Initialize the script widget first, so that it is available for all other widgets, especially
  -- things done in OnEnable
  self:InitializeWidget("Script")

  for widget_name, _ in pairs(self.Widgets) do
    if widget_name ~= "Script" then
      self:InitializeWidget(widget_name)
    end
  end
end

function WidgetHandler:EnableWidget(widget_name)
  local widget = self.Widgets[widget_name]
  if widget.TargetOnly then
    if not self.EnabledTargetWidgets[widget_name] then
      self.EnabledTargetWidgets[widget_name] = widget
      widget:Create()
    end
  elseif widget.FocusOnly then
    if not self.EnabledFocusWidget then
      self.EnabledFocusWidget = widget
      widget:Create()
    end
  else
    self.EnabledWidgets[widget_name] = widget

    -- Nameplates are re-used by WoW, so we cannot iterate just over all visible plates, but must
    -- add the new widget to all existing plates, even if they are currently not visible
    for _, tp_frame in pairs(Addon.PlatesCreated) do
      local plate_widgets = tp_frame.widgets

      if not plate_widgets[widget_name] then
        plate_widgets[widget_name] = widget:Create(tp_frame)
      end

      -- As we are iterating over all plates created, even if no unit is assigned to it currently, we have
      -- to skip plates without units. OnUnitAdded will be called on them anyway
      if tp_frame.Active then
        local widget_frame = plate_widgets[widget_name]

        widget_frame.unit = tp_frame.unit
        widget_frame.Active = tp_frame.stylename ~= "empty" and widget:EnabledForStyle(tp_frame.stylename, tp_frame.unit)

        if widget_frame.Active then
          widget:OnUnitAdded(widget_frame, tp_frame.unit)
        else
          widget_frame:Hide()
        end
      end
    end
  end

  -- As events are registered in OnEnable, this must be done after all widget frames are created, otherwise an registered event
  -- may already occur before the widget frame exists.
  widget:OnEnable()
end

function WidgetHandler:DisableWidget(widget_name)
  local widget = self.Widgets[widget_name]

  -- Disable widgets only if they are enabled
  if not (self.EnabledTargetWidgets[widget_name] or self.EnabledWidgets[widget_name] or self.EnabledFocusWidget == widget) then
    return
  end

  if widget.TargetOnly then
    self.EnabledTargetWidgets[widget_name] = nil

    widget:OnDisable()
    for _, tp_frame in pairs(Addon.PlatesCreated) do
      if tp_frame.unit.IsSoftTarget then
        widget:OnTargetUnitRemoved(tp_frame, tp_frame.unit)
      end
    end
  elseif widget.FocusOnly then
    self.EnabledFocusWidget = nil

    widget:OnDisable()
    widget:OnFocusUnitRemoved()
  else
    local widget = self.EnabledWidgets[widget_name]

    if widget then
      self.EnabledWidgets[widget_name] = nil

      widget:OnDisable()

      for _, tp_frame in pairs(Addon.PlatesCreated) do
        local widget_frame = tp_frame.widgets[widget_name]
        widget_frame.Active = false
        widget_frame:Hide()
      end
    end
  end
end

function WidgetHandler:OnPlateCreated(tp_frame)
  local plate_widgets = {}

  for widget_name, widget in pairs(self.EnabledWidgets) do
    plate_widgets[widget_name] = widget:Create(tp_frame)
  end

  tp_frame.widgets = plate_widgets
end

-- TODO: Seperate UnitAdded from UpdateSettings/UpdateConfiguration (unit independent stuff)
--       Maybe event seperate style dependedt stuff (PVlateStyleChanged)
function WidgetHandler:OnUnitAdded(tp_frame, unit)
  local plate_widgets = tp_frame.widgets

  if unit.IsSoftTarget then
    for _, widget in pairs(self.EnabledTargetWidgets) do
      widget:OnTargetUnitAdded(tp_frame, unit)
    end
  else
    -- A nameplate can be re-used for another unit (e.g., after a loading screen) while a target widget is still
    -- attached to it from the previous unit. Target widgets only hide their frame in OnTargetUnitRemoved if it
    -- is attached to this nameplate, so this is safe for all nameplates.
    for _, widget in pairs(self.EnabledTargetWidgets) do
      widget:OnTargetUnitRemoved(tp_frame, unit)
    end
  end

  if self.EnabledFocusWidget then
    if unit.IsFocus then
      self.EnabledFocusWidget:OnFocusUnitAdded(tp_frame, unit)
    else
      -- Same as for target widgets: remove a focus highlight still attached from a previous unit
      self.EnabledFocusWidget:OnFocusUnitRemoved(tp_frame, unit)
    end
  end

  for widget_name, widget in pairs(self.EnabledWidgets) do
    local widget_frame = plate_widgets[widget_name]

    widget_frame.Active = tp_frame.stylename ~= "empty" and widget:EnabledForStyle(tp_frame.stylename, unit)
    widget_frame.unit = unit

    if widget_frame.Active then
      widget:OnUnitAdded(widget_frame, unit)
    else
      widget_frame:Hide()
    end
  end
end

function WidgetHandler:OnUnitRemoved(tp_frame, unit)
  --  for widget_name, widget_frame in pairs(tp_frame.widgets) do
  --    widget_frame.Active = false
  --    widget_frame:Hide()
  --
  --    local widget = EnabledWidgets[widget_name]
  --    if widget.OnUnitRemoved then
  --      widget:OnUnitRemoved(widget_frame)
  --    end
  --  end

  -- Not only for (soft) targets: a target widget might still be attached to this nameplate from a previous unit.
  -- Target widgets only hide their frame if it is attached to this nameplate.
  for _, widget in pairs(self.EnabledTargetWidgets) do
    widget:OnTargetUnitRemoved(tp_frame, unit)
  end

  if self.EnabledFocusWidget then
    self.EnabledFocusWidget:OnFocusUnitRemoved(tp_frame, unit)
  end

  local plate_widgets = tp_frame.widgets
  for widget_name, widget in pairs(self.EnabledWidgets) do
    local widget_frame = plate_widgets[widget_name]
    widget_frame.Active = false
    widget_frame:Hide()

    if widget.OnUnitRemoved then
      widget:OnUnitRemoved(widget_frame, unit)
    end
  end
end

function WidgetHandler:UpdateSettings(widget_name)
  local widget = self.Widgets[widget_name]

  if widget.UpdateSettings then
    widget:UpdateSettings()

    if not (widget.TargetOnly or widget.FocusOnly) then
      self:UpdateLayoutOfAllPlates(widget)
    end
  end
end

function WidgetHandler:UpdateLayoutOfAllPlates(widget)
  for _, frame in pairs(Addon.PlatesCreated) do
    local widget_frame = frame.widgets[widget.Name]
    -- widget_frame could be nil if the widget as disabled and is enabled as part of a profile switch
    -- For these frames, UpdateAuraWidgetLayout will be called anyway when the widget is initalized
    -- (which happens after the settings update)
    if widget_frame then
      if widget.UpdateLayout then
        widget:UpdateLayout(widget_frame)
      end

      -- As we iterate over PlatesCreated - which is necessary to update the layout of currently not shown plates (but which
      -- might be re-used later by the game) - we need only re-evaluate active frames to check if they are again
      -- or no longer shown based on their style - after the settings change.
      if frame.Active then
        -- Keep widget_frame.unit in sync with the plate's unit, as in EnableWidget, since
        -- frame.unit is always a valid table while the plate is Active, unlike widget_frame.unit.
        widget_frame.unit = frame.unit
        widget_frame.Active = frame.stylename ~= "empty" and widget:EnabledForStyle(frame.stylename, frame.unit)

        if widget_frame.Active then
          widget:OnUnitAdded(widget_frame, frame.unit)
        else
          widget_frame:Hide()
        end
      else
        widget_frame:Hide()
      end
    end
  end
end

--function Addon:WidgetsOnUpdate(tp_frame, unit)
--  local plate_widgets = tp_frame.widgets
--
--  for widget_name, widget in pairs(EnabledWidgets) do
--    local widget_frame = plate_widgets[widget_name]
--
--    if widget_frame.Active then
--      if widget.UpdateFrame then
--        widget:UpdateFrame(widget_frame, unit)
--      end
--    else
--      widget_frame:Hide()
--    end
--  end
--end

-- Currently only working for target-only widgets
--function Addon:WidgetsModeChanged(tp_frame, unit)
--  if unit.IsSoftTarget then
--    for _, widget in pairs(EnabledTargetWidgets) do
--      widget:OnModeChange(tp_frame, unit)
--    end
--  end
--end

  --function Addon:WidgetsPlateModeChanged(tp_frame, unit)
--  local plate_widgets = tp_frame.widgets
--
--  for widget_name, widget in pairs(EnabledWidgets) do
--    local widget_frame = plate_widgets[widget_name]
--
--    widget_frame.Active = tp_frame.stylename ~= "empty" and widget:EnabledForStyle(tp_frame.stylename, unit)
--
--    if widget_frame.Active then
--      --if widget.OnUpdatePlateMode then
--      --  widget:OnUpdatePlateMode(plate_widgets[widget_name], unit)
--      --end
--      widget:OnUnitAdded(widget_frame, unit)
--    else
--      widget_frame:Hide()
--    end
--  end
--end

--function Addon:WidgetsOnTargetChanged(tp_frame)
--  local plate_widgets = tp_frame.widgets
--
--  for widget_name, widget in pairs(EnabledWidgets) do
--    local widget_frame = plate_widgets[widget_name]
--
--    if widget_frame.Active then
--      if widget.OnTargetChanged then
--        widget:OnTargetChanged(plate_widgets[widget_name], tp_frame.unit)
--      end
--    else
--      plate_widgets[widget_name]:Hide()
--    end
--  end
--end