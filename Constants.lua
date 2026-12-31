local ADDON_NAME, Addon = ...

---------------------------------------------------------------------------------------------------
-- Stuff for handling the configuration of Threat Plates - ThreatPlatesDB
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Imported functions and constants
---------------------------------------------------------------------------------------------------

local L = Addon.L

-- WoW APIs
local RAID_CLASS_COLORS, CLASS_SORT_ORDER = RAID_CLASS_COLORS, CLASS_SORT_ORDER
local GetSpellInfo = Addon.GetSpellInfo

local RGB, RGB_P, RGB_WITH_HEX, HEX2RGB = Addon.RGB, Addon.RGB_P, Addon.RGB_WITH_HEX, Addon.HEX2RGB

---------------------------------------------------------------------------------------------------
-- Global contstants
---------------------------------------------------------------------------------------------------

Addon.ADDON_NAME = "Threat Plates"

Addon.ADDON_DIRECTORY = "Interface\\AddOns\\TidyPlates_ThreatPlates\\"

-- Define names for keybindings
_G["BINDING_HEADER_" .. "THREATPLATES"] = Addon.ADDON_NAME
_G["BINDING_NAME_" .. "THREATPLATES_NAMEPLATE_MODE_FOR_FRIENDLY_UNITS"] = L["Toggle Friendly Headline View"]
_G["BINDING_NAME_" .. "THREATPLATES_NAMEPLATE_MODE_FOR_FRIENDLY_PLAYERS"] = L["Toggle Friendly Players Headline View"]
_G["BINDING_NAME_" .. "THREATPLATES_NAMEPLATE_MODE_FOR_FRIENDLY_NPCS"] = L["Toggle Friendly NPCs Headline View"]
_G["BINDING_NAME_" .. "THREATPLATES_NAMEPLATE_MODE_FOR_NEUTRAL_UNITS"] = L["Toggle Neutral Headline View"]
_G["BINDING_NAME_" .. "THREATPLATES_NAMEPLATE_MODE_FOR_ENEMY_UNITS"] = L["Toggle Enemy Headline View"]

---------------------------------------------------------------------------------------------------
-- Color and font definitions
---------------------------------------------------------------------------------------------------
local function GetDefaultColorsForClasses()
  local class_colors = {}

  for i, class_name in ipairs(CLASS_SORT_ORDER) do
    -- Do not use GetRGBAsBytes to fix a error created by addons that change the entries of RAID_CLASS_COLORS from ColorMixin to a
    -- simple r/g/b array
    -- Perfered solution here would be:
    -- class_colors[class_name] = RGB_WITH_HEX(RAID_CLASS_COLORS[class_name]:GetRGBAsBytes())

    -- RAID_CLASS_COLORS[class_name] is not null even in Classic for unknown classes like MONK
    local color = RAID_CLASS_COLORS[class_name]
    class_colors[class_name] = RGB_WITH_HEX(color.r * 255, color.g * 255, color.b * 255)
  end

  return class_colors
end

---------------------------------------------------------------------------------------------------
-- Global contstants for various stuff
---------------------------------------------------------------------------------------------------
Addon.ON_UPDATE_INTERVAL = 0.1 -- minimum number of seconds between each update of a frame for OnUpdate handlers
Addon.CASTBAR_INTERRUPT_HOLD_TIME = 1

Addon.UIScale = 1

Addon.TotemInformation = {} -- basic totem information
Addon.TOTEMS = {} -- mapping table for fast access to totem settings

Addon.ANCHOR_POINT = {
  TOPLEFT = L["Top Left"],
  TOP = L["Top"],
  TOPRIGHT = L["Top Right"],
  LEFT = L["Left"],
  CENTER = L["Center"],
  RIGHT = L["Right"],
  BOTTOMLEFT = L["Bottom Left"],
  BOTTOM = L["Bottom"],
  BOTTOMRIGHT = L["Bottom Right"],
}

Addon.ANCHOR_POINT_SETPOINT = {
  TOPLEFT = {"TOPLEFT", "BOTTOMLEFT"},
  TOP = {"TOP", "BOTTOM"},
  TOPRIGHT = {"TOPRIGHT", "BOTTOMRIGHT"},
  LEFT = {"LEFT", "RIGHT"},
  CENTER = {"CENTER", "CENTER"},
  RIGHT = {"RIGHT", "LEFT"},
  BOTTOMLEFT = {"BOTTOMLEFT", "TOPLEFT"},
  BOTTOM = {"BOTTOM", "TOP"},
  BOTTOMRIGHT = {"BOTTOMRIGHT", "TOPRIGHT"}
}

Addon.ANCHOR_POINT_TEXT = {
  TOPLEFT = {"TOPLEFT", "BOTTOMRIGHT"},
  TOP = {"TOP", "BOTTOM"},
  TOPRIGHT = {"TOPRIGHT", "BOTTOMLEFT"},
  LEFT = {"LEFT", "RIGHT"},
  CENTER = {"CENTER", "CENTER"},
  RIGHT = {"RIGHT", "LEFT"},
  BOTTOMLEFT = {"BOTTOMLEFT", "TOPRIGHT"},
  BOTTOM = {"BOTTOM", "TOP"},
  BOTTOMRIGHT = {"BOTTOMRIGHT", "TOPLEFT"}
}

Addon.AlignH = {LEFT = L["Left"], CENTER = L["Center"], RIGHT = L["Right"]}
Addon.AlignV = {BOTTOM = L["Bottom"], MIDDLE = L["Middle"], TOP = L["Top"]}

Addon.AUTOMATION = {
  NONE = "No Automation",
  SHOW_COMBAT = "Show during Combat, Hide when Combat ends",
  HIDE_COMBAT = "Hide when Combat starts, Show when Combat ends",
}

Addon.GLOW_TYPES = {
  Button = L["Button"],
  Pixel = L["Pixel"],
  AutoCast = L["Auto-Cast"],
}

Addon.CUSTOM_PLATES_GLOW_FRAMES = {
  None = L["None"],
  Healthbar = L["Healthbar"],
  Castbar = L["Castbar"],
  Icon = L["Icon"],
}

Addon.TARGET_TEXTURES = {
  default = L["Default"],
  squarethin = L["Thin Square"],
  arrows = L["Arrow"],
  arrow_down = L["Down Arrow"],
  arrow_less_than = L["Less-Than Arrow"],
  glow = L["Glow"],
  threat_glow = L["Threat Glow"],
  crescent = L["Crescent"],
  bubble = L["Bubble"],
  arrows_legacy = L["Arrow (Legacy)"],
  Stripes = L["Stripes"]
}

Addon.MODE_FOR_STYLE = {
  dps = "HealthbarMode",
  tank = "HealthbarMode",
  normal = "HealthbarMode",
  totem = "HealthbarMode",
  unique = "HealthbarMode",
  NameOnly = "NameMode",
  ["NameOnly-Unique"] = "NameMode",
  -- ! Although most elements are not shown in empty style, some configuration updates do not work
  -- ! when there are not settings for the currently active style
  etotem = "HealthbarMode",
  empty = "HealthbarMode",
}

Addon.IGNORED_STYLES = {
  etotem = true,
  empty = true,
}

Addon.IGNORED_STYLES_WITH_NAMEMODE = {
  NameOnly = true,
  ["NameOnly-Unique"] = true,
  etotem = true,
  empty = true,
}

----------------------------------------------------------------------------------------------------
-- Constants for threat/combat handling stuff
---------------------------------------------------------------------------------------------------

Addon.THREAT_REFERENCE = {
  [0] = "LOW",    -- not tanking, lower threat than tank.
  [1] = "MEDIUM", -- not tanking, higher threat than tank.
  [2] = "MEDIUM", -- insecurely tanking, another unit have higher threat but not tanking.
  [3] = "HIGH",   -- securely tanking, highest threat
}

----------------------------------------------------------------------------------------------------
-- Paths
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- Global contstants for options dialog
---------------------------------------------------------------------------------------------------

Addon.AurasFilterMode = {
  Allow = L["Allow"],
  Block = L["Block"],
  None = L["None"],
}

Addon.FontStyle = {
  NONE = L["None"],
  OUTLINE = L["Outline"],
  THICKOUTLINE = L["Thick Outline"],
  ["NONE, MONOCHROME"] = L["No Outline, Monochrome"],
  ["OUTLINE, MONOCHROME"] = L["Outline, Monochrome"],
  ["THICKOUTLINE, MONOCHROME"] = L["Thick Outline, Monochrome"]
}

-- "By Threat", "By Level Color", "By Normal/Elite/Boss"
Addon.ENEMY_HEALTHBAR_COLOR = {
  REACTION = L["By Reaction"],
  CLASS = L["By Class"],
  HEALTH = L["By Health"],
}

Addon.FRIENDLY_HEALTHBAR_COLOR = {
  REACTION = L["By Reaction"],
  CLASS = L["By Class"],
  HEALTH = L["By Health"],
}

Addon.ENEMY_NAME_COLOR = {
  CLASS = L["By Class"],
  CUSTOM = L["By Custom Color"],
  REACTION = L["By Reaction"],
  HEALTH = L["By Health"],
}

Addon.FRIENDLY_NAME_COLOR = {
  CLASS = L["By Class"],
  CUSTOM = L["By Custom Color"],
  REACTION = L["By Reaction"],
  HEALTH = L["By Health"],
}


-- NPC Role, Guild, or Quest", "Quest",
Addon.ENEMY_SUBTEXT = {
  NONE = L["None"],
  HEALTH = L["Health"],
  ROLE = L["NPC Role"],
  ROLE_GUILD = L["NPC Role, Guild"],
  ROLE_GUILD_LEVEL = L["NPC Role, Guild, or Level"],
  LEVEL = L["Level"],
  ALL = L["Everything"],
  CUSTOM = L["Custom"],
}

-- "NPC Role, Guild, or Quest", "Quest"
Addon.FRIENDLY_SUBTEXT = {
  NONE = L["None"],
  HEALTH = L["Health"],
  ROLE = L["NPC Role"],
  ROLE_GUILD = L["NPC Role, Guild"],
  ROLE_GUILD_LEVEL = L["NPC Role, Guild, or Level"],
  LEVEL = L["Level"],
  ALL = L["Everything"],
  CUSTOM = L["Custom"],
}

Addon.THREAT_VALUE_TYPE = {
  SCALED_PERCENTAGE = L["Percentage - Scaled"],
  RAW_PERCENTAGE = L["Percentage - Raw"],
  TANK_PERCENTAGE = L["Tank Scaled Percentage"],
  TANK_VALUE = L["Tank Threat Value"],
  THREAT_VALUE_DELTA = L["Delta Threat Value"],
  THREAT_PERCENTAGE_DELTA = L["Delta Percentage"],
}

-- These types compare the threat values of several units, which is not possible with secret values
Addon.THREAT_VALUE_TYPE_COMPARES_UNITS = {
  TANK_PERCENTAGE = true,
  TANK_VALUE = true,
  THREAT_VALUE_DELTA = true,
  THREAT_PERCENTAGE_DELTA = true,
}

Addon.NAME_ABBREVIATION = {
    FULL = L["Full Name"],
    INITIALS = L["Initials"],
    LAST = L["Last Word"],
}

-------------------------------------------------------------------------------
-- Totem data - define it one time for the whole addon
-------------------------------------------------------------------------------

  -- { SpellID = 8166,   ID = "T4", GroupColor = "b8d1ff", Icon = "spell_nature_poisoncleansingtotem" }, -- Poison Cleansing Totem
  -- { SpellID = 25908,  ID = "T5", GroupColor = "b8d1ff", Icon = "ability_shaman_tranquilmindtotem" },	 -- Tranquil Air Totem
  -- { SpellID = 381930, ID = "T6", GroupColor = "b8d1ff", Icon = "spell_nature_manaregentotem" },	     -- Mana Spring Totem
  -- { SpellID = 383017, ID = "T8", GroupColor = "b8d1ff", Icon = "ability_shaman_stoneskintotem" },	 -- Stoneskin Totem
  -- { SpellID = 192222, ID = "E1", GroupColor = "2b76ff", Icon = "spell_shaman_spewlava" }, 	  -- Liquid Magma Totem
  -- { SpellID = 8512,   ID = "H1", GroupColor = "ffb31f", Icon = "spell_nature_windfury" },	  -- Windfury Totem
  -- { SpellID = 157153, ID = "R1", GroupColor = "4c9900", Icon = "ability_shaman_condensationtotem" },		-- Cloudburst Totem
  -- { SpellID = 51485,  ID = "R2", GroupColor = "4c9900", Icon = "spell_nature_stranglevines" },		-- Earthgrab Totem
  -- { SpellID = 198838, ID = "R3", GroupColor = "4c9900", Icon = "spell_nature_stoneskintotem" },		-- Earthen Wall Totem
  -- { SpellID = 108280, ID = "R4", GroupColor = "4c9900", Icon = "ability_shaman_healingtide" },		-- Healing Tide Totem
  -- { SpellID = 98008,  ID = "R5", GroupColor = "4c9900", Icon = "spell_shaman_spiritlink" },		-- Spirit Link Totem
  -- { SpellID = 207399, ID = "R6", GroupColor = "4c9900", Icon = "spell_nature_reincarnation" },		-- Ancestral Protection Totem
  -- { SpellID = 16191,  ID = "R7", GroupColor = "4c9900", Icon = "ability_shaman_manatidetotem" }, -- Mana Tide Totem
  -- --{ SpellID = 343182, ID = "W4", GroupColor = "b8d1ff", Icon = "ability_shaman_manatidetotem" }, -- Mana Tide Totem
  --{ SpellID = 108270,  ID = "T8", GroupColor = "b8d1ff", Icon = "ability_shaman_stonebulwark" },	   -- Stone Bulwark Totem, --! NO nameplate
  --{ SpellID = 445034,  ID = "W2", GroupColor = "ffff00", Icon = "spell_fire_searingtotem" },             -- Lively Totems
  --{ SpellID = 461242, ID = "F1", GroupColor = "ffff00", Icon ="spell_fire_searingtotem", }, 	           -- Searing Totem, summmoned by Lively Totems
  
  -- { SpellID = 204331, ID = "P1", GroupColor = "8a2be2", Icon = "spell_nature_wrathofair_totem" },	-- Counterstrike Totem
  -- { SpellID = 204330, ID = "P2", GroupColor = "8a2be2", Icon = "spell_fire_totemofwrath" },	      -- Skyfury Totem
  -- { SpellID = 204336, ID = "P4", GroupColor = "8a2be2", Icon = "spell_nature_groundingtotem" },	  -- Grounding Totem
  -- { SpellID = 355580, ID = "P5", GroupColor = "8a2be2", Icon = "spell_shaman_stormtotem"},	      -- Static Field Totem
local TOTEM_DATA_BY_EXPANSION = {
  MAINLINE = {
    -- Baseline Totems
    { SpellID = 2484,   ID = "B1", GroupColor = "8b4513", Icon = "spell_nature_strengthofearthtotem02" },   -- Earthbind Totem

    -- Totems from talents
    { SpellID = 8143,    ID = "T1", GroupColor = "b8d1ff", Icon = "spell_nature_tremortotem" },	         -- Tremor Totem
    { SpellID = 192058,  ID = "T2", GroupColor = "b8d1ff", Icon = "spell_nature_brilliance" },	         -- Capacitor Totem
    { SpellID = 192077,  ID = "T3", GroupColor = "b8d1ff", Icon = "ability_shaman_windwalktotem" },		   -- Wind Rush Totem
    { SpellID = 383013,  ID = "T4", GroupColor = "b8d1ff", Icon = "spell_nature_poisoncleansingtotem" }, -- Poison Cleansing Totem
    { SpellID = 5394,	   ID = "T7", GroupColor = "b8d1ff", Icon = "inv_spear_04" },		                   -- Healing Stream Totem
    { SpellID = 1267016, ID = "T9", GroupColor = "b8d1ff", Icon = "inv12_apextalent_shaman_stormstreamtotem" }, -- Stormstream Totem
    -- Elemental
    { SpellID = 192222, ID = "E1", GroupColor = "2b76ff", Icon = "spell_shaman_spewlava" }, 	           -- Liquid Magma Totem
    -- Enhancement
    -- Restoration
    { SpellID = 108280,  ID = "R4", GroupColor = "4c9900", Icon = "ability_shaman_healingtide" },		      -- Healing Tide Totem
    { SpellID = 51485,   ID = "R2", GroupColor = "4c9900", Icon = "spell_nature_stranglevines" },		      -- Earthgrab Totem
    { SpellID = 198838,  ID = "R3", GroupColor = "4c9900", Icon = "spell_nature_stoneskintotem" },		    -- Earthen Wall Totem
    { SpellID = 98008,   ID = "R5", GroupColor = "4c9900", Icon = "spell_shaman_spiritlink" },	          -- Spirit Link Totem
    { SpellID = 207399,  ID = "R6", GroupColor = "4c9900", Icon = "spell_nature_reincarnation" },		      -- Ancestral Protection Totem
    -- Hero talent totems
    { SpellID = 444995,  ID = "W1", GroupColor = "ffff00", Icon = "inv_ability_totemicshaman_surgingtotem" }, -- Surging Totem

    -- Totems from PVP talents
    { SpellID = 204331, ID = "P1", GroupColor = "4c9900", Icon = "spell_nature_wrathofair_totem" },	-- Counterstrike Totem
    { SpellID = 204336, ID = "P4", GroupColor = "4c9900", Icon = "spell_nature_groundingtotem" },	  -- Grounding Totem
    { SpellID = 355580, ID = "P5", GroupColor = "4c9900", Icon = "spell_shaman_stormtotem"},	      -- Static Field Totem
    { SpellID = 460697, ID = "P6", GroupColor = "8a2be2", Icon = "shaman_pvp_skyfurytotem"},	      -- Totem of Wrath

    -- Totems from other sources
    { SpellID = 324386, ID = "O1", GroupColor = "00ffff", Icon = "ability_bastion_shaman" },	  -- Vesper Totem (Kyrian Covenant)
  },

  [LE_EXPANSION_MISTS_OF_PANDARIA] = {
    -- Earth Totems
    { SpellID = 2484,    ID = "E1", GroupColor = "8B4513", Icon ="spell_nature_strengthofearthtotem02" },     -- Earthbind Totem
    { SpellID = 8143,    ID = "E2", GroupColor = "8B4513", Icon ="spell_nature_tremortotem" },	              -- Tremor Totem
    
    -- Fire Totems
    { SpellID = 3599,    ID = "F1", GroupColor = "ff8f8f", Icon ="spell_fire_searingtotem", }, 	              -- Searing Totem
    { SpellID = 8190,    ID = "F2", GroupColor = "ff8f8f", Icon ="spell_fire_selfdestruct" }, 	              -- Magma Totem
    
    -- Air Totems
    { SpellID = 108269,  ID = "A1", GroupColor = "ffb31f", Icon = "spell_nature_brilliance" },	              -- Capacitor Totem
    { SpellID = 8177,    ID = "A2", GroupColor = "ffb31f", Icon ="spell_nature_groundingtotem" },          		-- Grounding Totem    
    { SpellID = 120668,  ID = "A3", GroupColor = "ffb31f", Icon ="ability_shaman_tranquilmindtotem", }, 	    -- Stormlash Totem
    { SpellID = 98008,   ID = "A4", GroupColor = "ffb31f", Icon = "spell_shaman_spiritlink" },	              -- Spirit Link Totem (Restoration)
    
    -- Water Totems
    { SpellID = 5394,    ID = "W1", GroupColor = "b8d1ff", Icon ="inv_spear_04" },	            	            -- Healing Stream Totem
    { SpellID = 108280,  ID = "W2", GroupColor = "b8d1ff", Icon = "ability_shaman_healingtide" },		          -- Healing Tide Totem
    { SpellID = 16190,   ID = "W3", GroupColor = "b8d1ff", Icon ="spell_frost_summonwaterelemental" },		    -- Mana Tide Totem (Restoration)

    -- Totems from talents
    { SpellID = 108270,  ID = "T1", GroupColor = "ffff00", Icon = "ability_shaman_stonebulwark" },	          -- Stone Bulwark Totem
    { SpellID = 51485,   ID = "T2", GroupColor = "ffff00", Icon = "spell_nature_stranglevines" },		          -- Earthgrab Totem
    { SpellID = 108273,  ID = "T3", GroupColor = "ffff00", Icon = "ability_shaman_windwalktotem" },		        -- Windwalk Totem
  },

  [LE_EXPANSION_CATACLYSM] = {
    -- Earth Totems
    { SpellID = 8075,   ID = "E1", GroupColor = "8B4513", Icon ="spell_nature_earthbindtotem", },	            -- Strength of Earth Totem
    { SpellID = 8071,   ID = "E2", GroupColor = "8B4513", Icon ="spell_nature_stoneskintotem" },	            -- Stoneskin Totem
    { SpellID = 5730,   ID = "E3", GroupColor = "8B4513", Icon ="spell_nature_stoneclawtotem" },	            -- Stoneclaw Totem
    { SpellID = 2484,   ID = "E4", GroupColor = "8B4513", Icon ="spell_nature_strengthofearthtotem02" },      -- Earthbind Totem
    { SpellID = 8143,    ID = "E5", GroupColor = "8B4513", Icon ="spell_nature_tremortotem" },	              -- Tremor Totem
    { SpellID = 2062,    ID = "E6", GroupColor = "8B4513", Icon ="spell_nature_earthelemental_totem" },	      -- Earth Elemental Totem

    -- Fire Totems
    { SpellID = 3599, ID = "F1", GroupColor = "ff8f8f", Icon ="spell_fire_searingtotem", }, 	                -- Searing Totem
    { SpellID = 8190, ID = "F4", GroupColor = "ff8f8f", Icon ="spell_fire_selfdestruct" }, 	                  -- Magma Totem
    { SpellID = 8227, ID = "F5", GroupColor = "ff8f8f", Icon ="spell_nature_guardianward" }, 	                -- Flametongue Totem
    { SpellID = 2894, ID = "F6", GroupColor = "ff8f8f", Icon ="spell_fire_elemental_totem" }, 	              -- Fire Elemental Totem

    -- Air Totems
    { SpellID = 8512,  ID = "A4", GroupColor = "ffb31f", Icon ="spell_nature_windfury" },	                 	  -- Windfury Totem
    { SpellID = 8177,   ID = "A5", GroupColor = "ffb31f", Icon ="spell_nature_groundingtotem" },          		-- Grounding Totem    
    { SpellID = 3738,  ID = "A8", GroupColor = "ffb31f", Icon ="spell_nature_slowingtotem" },		              -- Wrath of Air Totem
    { SpellID = 98008,  ID = "A9", GroupColor = "ffb31f", Icon = "spell_shaman_spiritlink" },	      	        -- Spirit Link Totem

    -- Water Totems
    { SpellID = 5394,  ID = "W1", GroupColor = "b8d1ff", Icon ="inv_spear_04" },	            	              -- Healing Stream Totem
    { SpellID = 5675,  ID = "W2", GroupColor = "b8d1ff", Icon ="spell_nature_manaregentotem" },               -- Mana Spring Totem
    { SpellID = 8184,  ID = "W3", GroupColor = "b8d1ff", Icon ="spell_fireresistancetotem_01" },	            -- Elemental Resistance Totem
    { SpellID = 16190,  ID = "W4", GroupColor = "b8d1ff", Icon ="spell_frost_summonwaterelemental" },		      -- Mana Tide Totem
    { SpellID = 87718,  ID = "W6", GroupColor = "b8d1ff", Icon ="spell_nature_brilliance" },	                -- Totem of Tranquil Mind
  },

  [LE_EXPANSION_WRATH_OF_THE_LICH_KING] = {
    -- Earth Totems
    { SpellID = 8075,   ID = "E1", GroupColor = "8B4513", Ranks = 8, Icon ="spell_nature_earthbindtotem", },	 -- Strength of Earth Totem
    { SpellID = 8071,   ID = "E2", GroupColor = "8B4513", Ranks = 10, Icon ="spell_nature_stoneskintotem" },	 -- Stoneskin Totem
    { SpellID = 5730,   ID = "E3", GroupColor = "8B4513", Ranks = 10, Icon ="spell_nature_stoneclawtotem" },	 -- Stoneclaw Totem
    { SpellID = 2484,    ID = "E4", GroupColor = "8B4513", Icon ="spell_nature_strengthofearthtotem02" },      -- Earthbind Totem
    { SpellID = 8143,    ID = "E5", GroupColor = "8B4513", Icon ="spell_nature_tremortotem" },	               -- Tremor Totem
    { SpellID = 2062,    ID = "E6", GroupColor = "8B4513", Icon ="spell_nature_earthelemental_totem" },	       -- Earth Elemental Totem

    -- Fire Totems
    { SpellID = 3599, ID = "F1", GroupColor = "ff8f8f", Ranks = 10, Icon ="spell_fire_searingtotem", }, 	    -- Searing Totem
    { SpellID = 8181, ID = "F2", GroupColor = "ff8f8f", Ranks = 6, Icon ="spell_frostresistancetotem_01" },   -- Frost Resistance Totem
    -- { SpellID = 1535, ID = "F3", GroupColor = "ff8f8f", Ranks = 7, Icon ="spell_fire_sealoffire" }, 	      -- Fire Nova Totem
    { SpellID = 8190, ID = "F4", GroupColor = "ff8f8f", Ranks = 7, Icon ="spell_fire_selfdestruct" }, 	      -- Magma Totem
    { SpellID = 8227, ID = "F5", GroupColor = "ff8f8f", Ranks = 8, Icon ="spell_nature_guardianward" }, 	    -- Flametongue Totem
    { SpellID = 2894, ID = "F6", GroupColor = "ff8f8f", Icon ="spell_fire_elemental_totem" }, 	              -- Fire Elemental Totem
    { SpellID = 30706, ID = "F7", GroupColor = "ff8f8f", Ranks = 4, Icon ="spell_fire_totemofwrath" }, 	      -- Totem of Wrath

    -- Air Totems
    -- { SpellID = 8835,  ID = "A1", GroupColor = "ffb31f", Ranks = 3, Icon ="spell_nature_invisibilitytotem" },	 -- Grace of Air Totem
    { SpellID = 10595,  ID = "A2", GroupColor = "ffb31f", Ranks = 6, Icon ="spell_nature_natureresistancetotem" }, -- Nature Resistance Totem
    -- { SpellID = 15107,  ID = "A3", GroupColor = "ffb31f", Ranks = 4, Icon ="spell_nature_earthbind" },		       -- Windwall Totem
    { SpellID = 8512,  ID = "A4", GroupColor = "ffb31f", Ranks = 5, Icon ="spell_nature_windfury" },	           	 -- Windfury Totem
    { SpellID = 8177,   ID = "A5", GroupColor = "ffb31f", Icon ="spell_nature_groundingtotem" },          		     -- Grounding Totem
    { SpellID = 6495,   ID = "A6", GroupColor = "ffb31f", Icon ="spell_nature_removecurse" },		                   -- Sentry Totem
    -- { SpellID = 25908,  ID = "A7", GroupColor = "ffb31f", Icon ="spell_nature_brilliance" },		                 -- Tranquil Air Totem
    { SpellID = 3738,  ID = "A8", GroupColor = "ffb31f", Icon ="spell_nature_slowingtotem" },		                   -- Wrath of Air Totem

    -- Water Totems
    { SpellID = 5394,  ID = "W1", GroupColor = "b8d1ff", Ranks = 9, Icon ="inv_spear_04" },		              -- Healing Stream Totem
    { SpellID = 5675,  ID = "W2", GroupColor = "b8d1ff", Ranks = 8, Icon ="spell_nature_manaregentotem" },	-- Mana Spring Totem
    { SpellID = 8184,  ID = "W3", GroupColor = "b8d1ff", Ranks = 6, Icon ="spell_fireresistancetotem_01" },	-- Fire Resistance Totem
    { SpellID = 16190,  ID = "W4", GroupColor = "b8d1ff", Icon ="spell_frost_summonwaterelemental" },		    -- Mana Tide Totem
    { SpellID = 8170,   ID = "W5", GroupColor = "b8d1ff", Icon ="spell_nature_diseasecleansingtotem" },		  -- Cleansing Totem
    -- { SpellID = 8166,   ID = "W6", GroupColor = "b8d1ff", Icon ="spell_nature_poisoncleansingtotem" },   -- Poison Cleansing Totem
  },

  [LE_EXPANSION_BURNING_CRUSADE] = {
    -- Earth Totems
    { SpellID = 8075,   ID = "E1", GroupColor = "8B4513", Ranks = 6, Icon ="spell_nature_earthbindtotem", },	-- Strength of Earth Totem
    { SpellID = 8071,   ID = "E2", GroupColor = "8B4513", Ranks = 8, Icon ="spell_nature_stoneskintotem" },	  -- Stoneskin Totem
    { SpellID = 5730,   ID = "E3", GroupColor = "8B4513", Ranks = 7, Icon ="spell_nature_stoneclawtotem" },	  -- Stoneclaw Totem
    { SpellID = 2484,    ID = "E4", GroupColor = "8B4513", Icon ="spell_nature_strengthofearthtotem02" },     -- Earthbind Totem
    { SpellID = 8143,    ID = "E5", GroupColor = "8B4513", Icon ="spell_nature_tremortotem" },	              -- Tremor Totem
    { SpellID = 2062,    ID = "E6", GroupColor = "8B4513", Icon ="spell_nature_earthelemental_totem" },	      -- Earth Elemental Totem

    -- Fire Totems
    { SpellID = 3599, ID = "F1", GroupColor = "ff8f8f", Ranks = 7, Icon ="spell_fire_searingtotem", }, 	    -- Searing Totem
    { SpellID = 8181, ID = "F2", GroupColor = "ff8f8f", Ranks = 4, Icon ="spell_frostresistancetotem_01" }, -- Frost Resistance Totem
    { SpellID = 1535, ID = "F3", GroupColor = "ff8f8f", Ranks = 7, Icon ="spell_fire_sealoffire" }, 	      -- Fire Nova Totem
    { SpellID = 8190, ID = "F4", GroupColor = "ff8f8f", Ranks = 5, Icon ="spell_fire_selfdestruct" }, 	    -- Magma Totem
    { SpellID = 8227, ID = "F5", GroupColor = "ff8f8f", Ranks = 5, Icon ="spell_nature_guardianward" }, 	  -- Flametongue Totem
    { SpellID = 2894, ID = "F6", GroupColor = "ff8f8f", Icon ="spell_fire_elemental_totem" }, 	            -- Fire Elemental Totem
    { SpellID = 30706, ID = "F7", GroupColor = "ff8f8f", Icon ="spell_fire_totemofwrath" }, 	              -- Totem of Wrath

    -- Air Totems
    { SpellID = 8835,  ID = "A1", GroupColor = "ffb31f", Ranks = 3, Icon ="spell_nature_invisibilitytotem" },		   -- Grace of Air Totem
    { SpellID = 10595,  ID = "A2", GroupColor = "ffb31f", Ranks = 4, Icon ="spell_nature_natureresistancetotem" }, -- Nature Resistance Totem
    { SpellID = 15107,  ID = "A3", GroupColor = "ffb31f", Ranks = 4, Icon ="spell_nature_earthbind" },		         -- Windwall Totem
    { SpellID = 8512,  ID = "A4", GroupColor = "ffb31f", Ranks = 5, Icon ="spell_nature_windfury" },	           	 -- Windfury Totem
    { SpellID = 8177,   ID = "A5", GroupColor = "ffb31f", Icon ="spell_nature_groundingtotem" },          		     -- Grounding Totem
    { SpellID = 6495,   ID = "A6", GroupColor = "ffb31f", Icon ="spell_nature_removecurse" },		                   -- Sentry Totem
    { SpellID = 25908,  ID = "A7", GroupColor = "ffb31f", Icon ="spell_nature_brilliance" },		                   -- Tranquil Air Totem
    { SpellID = 3738,  ID = "A8", GroupColor = "ffb31f", Icon ="spell_nature_slowingtotem" },		                   -- Wrath of Air Totem

    -- Water Totems
    { SpellID = 5394,  ID = "W1", GroupColor = "b8d1ff", Ranks = 6, Icon ="inv_spear_04" },		                -- Healing Stream Totem
    { SpellID = 5675,  ID = "W2", GroupColor = "b8d1ff", Ranks = 5, Icon ="spell_nature_manaregentotem" },		-- Mana Spring Totem
    { SpellID = 8184,  ID = "W3", GroupColor = "b8d1ff", Ranks = 5, Icon ="spell_fireresistancetotem_01" },		-- Fire Resistance Totem
    { SpellID = 16190,  ID = "W4", GroupColor = "b8d1ff", Icon ="spell_frost_summonwaterelemental" },		      -- Mana Tide Totem
    { SpellID = 8170,   ID = "W5", GroupColor = "b8d1ff", Icon ="spell_nature_diseasecleansingtotem" },		    -- Disease Cleansing Totem
    { SpellID = 8166,   ID = "W6", GroupColor = "b8d1ff", Icon ="spell_nature_poisoncleansingtotem" },        -- Poison Cleansing Totem
  },

  [LE_EXPANSION_CLASSIC] = {
    -- Earth Totems
    { SpellID = 25361,   ID = "E1", GroupColor = "8B4513", Ranks = 5, Icon ="spell_nature_earthbindtotem", },	  -- Strength of Earth Totem
    { SpellID = 10408,   ID = "E2", GroupColor = "8B4513", Ranks = 6, Icon = "spell_nature_stoneskintotem" },	  -- Stoneskin Totem
    { SpellID = 10428,   ID = "E3", GroupColor = "8B4513", Ranks = 6, Icon = "spell_nature_stoneclawtotem" },	  -- Stoneclaw Totem
    { SpellID = 2484,    ID = "E4", GroupColor = "8B4513", Icon = "spell_nature_strengthofearthtotem02" },           	  -- Earthbind Totem
    { SpellID = 8143,    ID = "E5", GroupColor = "8B4513", Icon = "spell_nature_tremortotem" },	              -- Tremor Totem

    -- Fire Totems
    { SpellID = 10438, ID = "F1", GroupColor = "ff8f8f", Ranks = 6, Icon ="spell_fire_searingtotem", }, 	  -- Searing Totem
    { SpellID = 10479, ID = "F2", GroupColor = "ff8f8f", Ranks = 3, Icon = "spell_frostresistancetotem_01" }, 	  -- Frost Resistance Totem
    { SpellID = 11315, ID = "F3", GroupColor = "ff8f8f", Ranks = 5, Icon = "spell_fire_sealoffire" }, 	  -- Fire Nova Totem
    { SpellID = 10587, ID = "F4", GroupColor = "ff8f8f", Ranks = 4, Icon = "spell_fire_selfdestruct" }, 	  -- Magma Totem
    { SpellID = 16387, ID = "F5", GroupColor = "ff8f8f", Ranks = 4, Icon = "spell_nature_guardianward" }, 	  -- Flametongue Totem

    -- Air Totems
    { SpellID = 25359,  ID = "A1", GroupColor = "ffb31f", Ranks = 3, Icon = "spell_nature_invisibilitytotem" },		-- Grace of Air Totem
    { SpellID = 10601,  ID = "A2", GroupColor = "ffb31f", Ranks = 3, Icon = "spell_nature_natureresistancetotem" },		-- Nature Resistance Totem
    { SpellID = 15112,  ID = "A3", GroupColor = "ffb31f", Ranks = 3, Icon = "spell_nature_earthbind" },		-- Windwall Totem
    { SpellID = 10614,  ID = "A4", GroupColor = "ffb31f", Ranks = 3, Icon = "spell_nature_windfury" },		-- Windfury Totem
    { SpellID = 8177,   ID = "A5", GroupColor = "ffb31f", Icon = "spell_nature_groundingtotem" },          		-- Grounding Totem
    { SpellID = 6495,   ID = "A6", GroupColor = "ffb31f", Icon = "spell_nature_removecurse" },		          -- Sentry Totem
    { SpellID = 25908,  ID = "A7", GroupColor = "ffb31f", Icon = "spell_nature_brilliance" },		          -- Tranquil Air Totem

    -- Water Totems
    { SpellID = 10463,  ID = "W1", GroupColor = "b8d1ff", Ranks = 5, Icon = "inv_spear_04" },		-- Healing Stream Totem
    { SpellID = 10497,  ID = "W2", GroupColor = "b8d1ff", Ranks = 4, Icon = "spell_nature_manaregentotem" },		-- Mana Spring Totem
    { SpellID = 10538,  ID = "W3", GroupColor = "b8d1ff", Ranks = 3, Icon = "spell_fireresistancetotem_01" },		-- Fire Resistance Totem
    { SpellID = 17359,  ID = "W4", GroupColor = "b8d1ff", Ranks = 3, Icon = "spell_frost_summonwaterelemental" },		-- Mana Tide Totem
    { SpellID = 8170,   ID = "W5", GroupColor = "b8d1ff", Icon = "spell_nature_diseasecleansingtotem" },		          -- Disease Cleansing Totem
    { SpellID = 8166,   ID = "W6", GroupColor = "b8d1ff", Icon = "spell_nature_poisoncleansingtotem" },        		  -- Poison Cleansing Totem
  },

  -- "WoW Forever" branched off Classic Era: same spell ids, ranks and totem ids (so settings stay
  -- compatible), but without Fire Nova Totem (F3) and Tranquil Air Totem (A7), which do not exist there,
  -- and with Decoy Totem (E6) in addition.
  FOREVER = {
    -- Earth Totems
    { SpellID = 25361,   ID = "E1", GroupColor = "8B4513", Ranks = 5, Icon ="spell_nature_earthbindtotem", },	  -- Strength of Earth Totem
    { SpellID = 10408,   ID = "E2", GroupColor = "8B4513", Ranks = 6, Icon = "spell_nature_stoneskintotem" },	  -- Stoneskin Totem
    { SpellID = 10428,   ID = "E3", GroupColor = "8B4513", Ranks = 6, Icon = "spell_nature_stoneclawtotem" },	  -- Stoneclaw Totem
    { SpellID = 2484,    ID = "E4", GroupColor = "8B4513", Icon = "spell_nature_strengthofearthtotem02" },           	  -- Earthbind Totem
    { SpellID = 8143,    ID = "E5", GroupColor = "8B4513", Icon = "spell_nature_tremortotem" },	              -- Tremor Totem
    { SpellID = 425874,  ID = "E6", GroupColor = "8B4513", Icon = "spell_nature_nullward" },	-- Decoy Totem

    -- Fire Totems
    { SpellID = 10438, ID = "F1", GroupColor = "ff8f8f", Ranks = 6, Icon ="spell_fire_searingtotem", }, 	  -- Searing Totem
    { SpellID = 10479, ID = "F2", GroupColor = "ff8f8f", Ranks = 3, Icon = "spell_frostresistancetotem_01" }, 	  -- Frost Resistance Totem
    { SpellID = 10587, ID = "F4", GroupColor = "ff8f8f", Ranks = 4, Icon = "spell_fire_selfdestruct" }, 	  -- Magma Totem
    { SpellID = 16387, ID = "F5", GroupColor = "ff8f8f", Ranks = 4, Icon = "spell_nature_guardianward" }, 	  -- Flametongue Totem

    -- Air Totems
    { SpellID = 25359,  ID = "A1", GroupColor = "ffb31f", Ranks = 3, Icon = "spell_nature_invisibilitytotem" },		-- Grace of Air Totem
    { SpellID = 10601,  ID = "A2", GroupColor = "ffb31f", Ranks = 3, Icon = "spell_nature_natureresistancetotem" },		-- Nature Resistance Totem
    { SpellID = 15112,  ID = "A3", GroupColor = "ffb31f", Ranks = 3, Icon = "spell_nature_earthbind" },		-- Windwall Totem
    { SpellID = 10614,  ID = "A4", GroupColor = "ffb31f", Ranks = 3, Icon = "spell_nature_windfury" },		-- Windfury Totem
    { SpellID = 8177,   ID = "A5", GroupColor = "ffb31f", Icon = "spell_nature_groundingtotem" },          		-- Grounding Totem
    { SpellID = 6495,   ID = "A6", GroupColor = "ffb31f", Icon = "spell_nature_removecurse" },		          -- Sentry Totem

    -- Water Totems
    { SpellID = 10463,  ID = "W1", GroupColor = "b8d1ff", Ranks = 5, Icon = "inv_spear_04" },		-- Healing Stream Totem
    { SpellID = 10497,  ID = "W2", GroupColor = "b8d1ff", Ranks = 4, Icon = "spell_nature_manaregentotem" },		-- Mana Spring Totem
    { SpellID = 10538,  ID = "W3", GroupColor = "b8d1ff", Ranks = 3, Icon = "spell_fireresistancetotem_01" },		-- Fire Resistance Totem
    { SpellID = 17359,  ID = "W4", GroupColor = "b8d1ff", Ranks = 3, Icon = "spell_frost_summonwaterelemental" },		-- Mana Tide Totem
    { SpellID = 8170,   ID = "W5", GroupColor = "b8d1ff", Icon = "spell_nature_diseasecleansingtotem" },		          -- Disease Cleansing Totem
    { SpellID = 8166,   ID = "W6", GroupColor = "b8d1ff", Icon = "spell_nature_poisoncleansingtotem" },        		  -- Poison Cleansing Totem
  },
}

local TOTEM_RANKS_CLASSIC = { " II", " III", " IV", " V", " VI", " VII", " VIII", " IX", " X" }

Addon.Data.Totems = TOTEM_DATA_BY_EXPANSION[Addon.GetExpansionLevel()]
function Addon:InitializeTotemInformation()
  for _, totem_data in ipairs(Addon.Data.Totems) do
    local spell_info = GetSpellInfo(totem_data.SpellID)
    if spell_info and spell_info.name then
      local name = spell_info.name

      totem_data.Name = name
      totem_data.Color = RGB(HEX2RGB(totem_data.GroupColor))
      totem_data.Style = "normal"
      totem_data.ShowNameplate = true
      totem_data.ShowHPColor = true
      totem_data.ShowIcon = true
      totem_data.Icon = totem_data.Icon or totem_data.ID -- Use ID as legacy version until all totem info is migrated properly

      Addon.TotemInformation[name] = totem_data
      Addon.TOTEMS[name] = totem_data.ID

      -- Add totem ranks for WoW Classic
      -- if Addon.ExpansionIsBetween(LE_EXPANSION_CLASSIC, LE_EXPANSION_WRATH_OF_THE_LICH_KING) then
      if Addon.IS_CLASSIC or Addon.IS_FOREVER or Addon.IS_TBC_CLASSIC or Addon.IS_WRATH_CLASSIC then
        for rank = 1, (totem_data.Ranks or 1) - 1  do
          Addon.TOTEMS[name .. TOTEM_RANKS_CLASSIC[rank]] = totem_data.ID
        end
      end
    end
  end
end

local function GetDefaultTotemSettings()
  Addon:InitializeTotemInformation()

  local settings = {
    hideHealthbar = false
  }

  for _, data in pairs(Addon.TotemInformation) do
    settings[data.ID] = data
  end

  return settings
end

---------------------------------------------------------------------------------------------------
-- Default settings for ThreatPlates
---------------------------------------------------------------------------------------------------

Addon.DEFAULT_SETTINGS = {
  global = {
    version = "",
    DefaultsVersion = "SMOOTH",
    CustomNameplatesVersion = 1,
    ScriptingIsEnabled = false,
  },
  char = {
    --welcome = false, -- no longer used since 9.2.0
    spec = {} -- true => Tank, false => DPS/Heal }
    -- Still using table here for compatibility with non-classic version of Threat Plates, although only [1] is used in classic.
  },
  profile = {
    CheckForIncompatibleAddons = true,
    verbose = false,
    friendlyClassIcon = false,
    HostileClassIcon = true,
    optionRoleDetectionAutomatic = true, -- old default: false,
    -- ShowThreatGlowOnAttackedUnitsOnly = true, -- Removed in 10.5
    NamePlateEnemyClickThrough = false,
    NamePlateFriendlyClickThrough = false,
    ShowFriendlyBlizzardNameplates = false,
    ShowEnemyBlizzardNameplates = false,
    Appearance = {
      FrameStrata = "BACKGROUND",
      NameplateSize = "BIG",
      UseMasque = false,
      UseBorderlessIcons = false,
      CustomBorderThickness = false,
      BorderThickness = 2,
    },
    Automation = {
      FriendlyUnits = "NONE",
      EnemyUnits = "NONE",
      -- SmallPlatesInInstances = false, -- Removed in 10.1.7
      HideFriendlyUnitsInInstances = false,
      ShowFriendlyUnitsInInstances = false,
    },
    Scale = {
      IgnoreUIScale = true,
      PixelPerfectUI = false,
    },
    Healthbar = {
      FriendlyUnitMode = "CLASS",
      EnemyUnitMode = "CLASS",
      UseRaidMarkColoring = false,
      BackgroundUseForegroundColor = false,
      BackgroundOpacity = 0.7, -- old default: 1,
      BackgroundColor = RGB(0, 0, 0),
      BorderUseForegroundColor = false,
      BorderColor = RGB(0, 0, 0),
    },
    Name = {
      HealthbarMode = {
        Enabled = true,
        FriendlyUnitMode = "CUSTOM",
        FriendlyTextColor = RGB(255, 255, 255, 1),
        EnemyUnitMode = "CUSTOM",
        EnemyTextColor = RGB(255, 255, 255, 1),
        UseRaidMarkColoring = false,
        AbbreviationForEnemyUnits = "FULL",
        AbbreviationForFriendlyUnits = "FULL",
        ShowTitle = false,
        ShowRealm = false,
        ShowSurname = true,
        -- Font anchoring and format
        -- Anchor = "CENTER",
        -- InsideAnchor = true,
        HorizontalOffset = 0,
        VerticalOffset = 13,
        Font = {
          Typeface = Addon.DEFAULT_FONT, -- old default: "Accidental Presidency",
          Size = 10, -- old default: 14
          flags = "",
          Shadow = true,
          HorizontalAlignment = "CENTER",
          VerticalAlignment = "MIDDLE",
          Width = 140, -- old default: 116,
          Height = 14,
        },
      },
      NameMode = {
        Enabled = true, -- Must be true as name must always be shown in Headline View - no config option for it
        FriendlyUnitMode = "CLASS",
        FriendlyTextColor = RGB(0, 255, 0, 1),
        EnemyUnitMode = "CLASS",
        EnemyTextColor = RGB(0, 255, 0, 1),
        UseRaidMarkColoring = false,
        -- Font anchoring and format
        -- Anchor = "CENTER",
        -- InsideAnchor = true,
        HorizontalOffset = 0,
        VerticalOffset = 4,
        Font = {
          Size = 10,
          -- Width = 140, -- same as for healthbar view -- old default: 116,
          -- Height = 14, -- same as for healthbar view
          HorizontalAlignment = "CENTER",
          VerticalAlignment = "MIDDLE",
        },
      },
    },
    StatusText = {
      HealthbarMode = {
        FriendlySubtext = "HEALTH",
        FriendlySubtextCustom = "",
        EnemySubtext = "HEALTH",
        EnemySubtextCustom = "",
        SubtextColorUseHeadline = false,
        SubtextColorUseSpecific = false,
        SubtextColor =  RGB(255, 255, 255, 1),
        -- Font anchoring and format
        Anchor = "CENTER",
        InsideAnchor = true,
        HorizontalOffset = 0,
        VerticalOffset = 0, -- old default: 1,
        Font = {
          Typeface = Addon.DEFAULT_FONT, -- old default: "Accidental Presidency",
          Size = 9, -- old default: 12,
          flags = "",
          Shadow = true,
          HorizontalAlignment = "CENTER",
          VerticalAlignment = "MIDDLE",
          Width = 110,
          Height = 14,
        },
      },
      NameMode = {
        FriendlySubtext = "ROLE_GUILD",
        FriendlySubtextCustom = "",
        EnemySubtext = "ROLE_GUILD_LEVEL",
        EnemySubtextCustom = "",
        SubtextColorUseHeadline = false,
        SubtextColorUseSpecific = true,
        SubtextColor =  RGB(255, 255, 255, 1),
        --
        Anchor = "CENTER",
        InsideAnchor = true,
        HorizontalOffset = 0,
        VerticalOffset = -6,
        Font = {
          Size = 8,
          HorizontalAlignment = "CENTER",
          VerticalAlignment = "MIDDLE",
        },
      },
    },
    HeadlineView = {
      useAlpha = false,
      useScaling = false,
      ShowMouseoverHighlight = true,
      ForceHealthbarOnTarget = false,
      ForceOutOfCombat = false,
      ForceNonAttackableUnits = false,
      ForceFriendlyInCombat = "NONE",
    },
    Visibility = {
      -- Show: the player's setting. If CVar is set, WoW decides with this CVar whether a nameplate is shown at all. TP
      -- keeps Show in sync with it (Addon.SyncUnitVisibilityWithCVars) and sets it when Show is changed in the options.
      -- Automations (e.g., hiding friendly nameplates in combat) only change the CVar, so that Show can be restored.
      FriendlyPlayer = { Show = true, CVar = "nameplateShowFriendlyPlayers", UseHeadlineView = false },
      FriendlyNPC = { Show = true, CVar = "nameplateShowFriendlyNpcs", UseHeadlineView = false },
      FriendlyMinion = { Show = true, CVar = "nameplateShowFriendlyPlayerMinions", UseHeadlineView = false },
      FriendlyPet = { Show = true, CVar = "nameplateShowFriendlyPlayerPets", UseHeadlineView = false },
      FriendlyGuardian = { Show = true, CVar = "nameplateShowFriendlyPlayerGuardians", UseHeadlineView = false },
      FriendlyTotem = { Show = true, CVar = "nameplateShowFriendlyPlayerTotems", UseHeadlineView = false },
      FriendlyMinus = { Show = true, UseHeadlineView = false },
      EnemyPlayer = { Show = true, UseHeadlineView = false },
      EnemyNPC = { Show = true, UseHeadlineView = false },
      EnemyMinion = { Show = true, CVar = "nameplateShowEnemyMinions", },
      EnemyPet = { Show = true, CVar = "nameplateShowEnemyPets", UseHeadlineView = false },
      EnemyGuardian = { Show = true, CVar = "nameplateShowEnemyGuardians", UseHeadlineView = false },
      EnemyTotem = { Show = true, CVar = "nameplateShowEnemyTotems", UseHeadlineView = false },
      EnemyMinus = { Show = true, CVar = "nameplateShowEnemyMinus", UseHeadlineView = false },
      NeutralNPC = { Show = true, UseHeadlineView = false },
      --        NeutralGuardian = { Show = true, UseHeadlineView = false },
      NeutralMinus = { Show = true, UseHeadlineView = false },
      -- special units
      HideNormal = false,
      HideBoss = false,
      HideElite = false,
      HideGuardian = false,
      HideTapped = false,
      HideFriendlyInCombat = false,
    },
    castbarColor = {
      r = 1,
      g = 0.56,
      b = 0.06,
      a = 1
    },
    castbarColorShield = {
      r = 1,
      g = 0,
      b = 0,
      a = 1
    },
    castbarColorInterrupted = RGB(255, 0, 255, 1),
    ColorByReaction = {
      -- Only tables for colors are allowed here, otherwise resetting these colors in the options will result in a Lua error
      FriendlyPlayer = RGB(0, 0, 255),           -- PlayerPvPOff, Mainline: purple, Classic: blue
      FriendlyNPC = RGB(0, 255, 0),              -- green
      HostileNPC = RGB(255, 0, 0),               -- red
      HostilePlayer = RGB(255, 0, 0),            -- HostilePlayerPvPOnSelfPvPOn, red - Opposite faction, they are PVP flagged and you are PVP flagged so they can attack you and vice versa.
      NeutralUnit = RGB(255, 255, 0),            -- yellow
      TappedUnit = RGB(110, 110, 110, 1),	       -- grey
      DisconnectedUnit = RGB(128, 128, 128, 1),  -- dray, darker than tapped color
      UnfriendlyFaction = RGB(255, 153, 51, 1),  -- brown/orange for unfriendly, hostile, non-attackable units (unit reaction = 3)
      FriendlyPlayerPvPOn = RGB(0, 255, 0),              -- green - Same faction, PVP flagged
      HostilePlayerPvPOnSelfPvPOff = RGB(255, 255, 0),   -- yellow - Opposite faction, they are PVP flagged but you are NOT PVP flagged so they can't attack you. You can attack them, though. (Which will immediately flag you)
      IgnorePvPStatus = false,
    },
    ColorByHealth = {
      Low = RGB_P(0, 1, 0),
      High = RGB_P(1, 1, 0),
    },
    Colors = {
      Classes = GetDefaultColorsForClasses()
    },
    text = {
      amount = false, -- old default: true,
      percent = true,
      full = false,
      max = false,
      deficit = false,
      truncate = true,
      LocalizedUnitSymbol = false,
      -- Absorbs
      AbsorbsAmount = false,
      AbsorbsShorten = true,
      AbsorbsPercentage = false,
    },
    totemWidget = {
      ON = true,
      scale = 35,
      x = 0,
      y = 35,
      level = 1,
      anchor = "CENTER"
    },
    arenaWidget = {
      ON = false, --old default: true,
      scale = 16,
      x = 36,
      y = -6,
      anchor = "CENTER",
      ShowOrb = true,
      ShowNumber = true,
      UseFrameSort = false,
      HideName = false,
      colors = {
        [1] = RGB(255,   0,   0, 1),
        [2] = RGB(255,   0,   0, 1),
        [3] = RGB(255,   0,   0, 1),
        [4] = RGB(255,   0,   0, 1),
        [5] = RGB(255,   0,   0, 1),
      },
      numColors = {
        [1] = RGB_P(1, 1, 1, 1),
        [2] = RGB_P(1, 1, 1, 1),
        [3] = RGB_P(1, 1, 1, 1),
        [4] = RGB_P(1, 1, 1, 1),
        [5] = RGB_P(1, 1, 1, 1),
      },
      Allies = {
        ShowOrb = true,
        ShowNumber = true,
        HideName = false,
        UseFrameSort = false,
        OrbColors = {
          [1] = RGB(  0, 255,   0, 1),
          [2] = RGB(  0, 255,   0, 1),
          [3] = RGB(  0, 255,   0, 1),
          [4] = RGB(  0, 255,   0, 1),
          [5] = RGB(  0, 255,   0, 1),
        },
        NumberColors = {
          [1] = RGB_P(1, 1, 1, 1),
          [2] = RGB_P(1, 1, 1, 1),
          [3] = RGB_P(1, 1, 1, 1),
          [4] = RGB_P(1, 1, 1, 1),
          [5] = RGB_P(1, 1, 1, 1),
        },
      },      
      NumberText = {
        Anchor = "CENTER",
        InsideAnchor = true,
        HorizontalOffset = 1,
        VerticalOffset = 0,
        Font = {
          Typeface = Addon.DEFAULT_FONT,
          Size = 12,
          flags = "OUTLINE",
          Shadow = true,
          HorizontalAlignment = "CENTER",
          VerticalAlignment = "MIDDLE",
        },
      },
    },
    healerTracker = {
      ON = false,
      scale = 22,
      x = 0,
      y = 35,
      level = 1,
      alpha = 1,
      anchor = "RIGHT",
      ShowInHeadlineView = false,
      x_hv = 0,
      y_hv = 16,
    },
    AuraWidget = {
      ON = true,
      ShowInHeadlineView = false,
      ShowTargetOnly = false,
      ShowCooldownSpiral = false,
      ShowDuration = true,
      ShowOmnicCC = false,
      ShowStackCount = true,
      ShowTooltips = false,
      ShowAuraType = true,
      DefaultBuffColor = RGB(102, 0, 51, 1),
      DefaultDebuffColor = 	RGB(204, 0, 0, 1),
      Highlight = {
        Enabled = true,
        Type = "Button",
        CustomColor = false,
        Color = RGB_P(0.95, 0.95, 0.32, 1),
      },
      SortOrder = "TimeLeft",
      SortReverse = false,
      FrameOrder = "HEALTHBAR_AURAS",
      SwitchAreaByReaction = true,
      -- Highlight Expiring: flashes the icon (legacy widget) or, on Midnight, colors the duration
      -- text with ExpiringColor (AuraButton has no script-hook for addon-attached icon effects - see
      -- AurasWidgetImplementation.md §6).
      FlashWhenExpiring = false,
      FlashTime = 5,
      ExpiringColor = RGB_P(1, 0, 0, 1),
      Debuffs = {
        ShowFriendly = false,
        ShowAllFriendly = false,
        ShowBlizzardForFriendly = true,
        ShowDispellable = true,
        ShowBoss = true,
        ShowEnemy = true,
        ShowAllEnemy = false,
        ShowOnlyMine = true,
        ShowBlizzardForEnemy = false,
        ShowPriority = false, -- candidateFilters.isPriorityAura (Patch 12.1.0)
        -- ShowDispellable/ShowBoss/FilterByType above are friendly-only (legacy semantics: the old
        -- Enemy filter function never read them, and Enemy Options never exposed them). The enemy
        -- Midnight panel's own Dispellable/Boss/DispelType toggles use these separate fields instead,
        -- so toggling one reaction's checkbox doesn't silently flip the other's.
        ShowDispellableEnemy = false,
        ShowBossEnemy = false,
        -- Dispel Type ("Bannart") defaults to all types checked, since it's now combined with
        -- Dispellable ("Bannbar") - it only takes effect once Bannbar is on, and "all types checked"
        -- is what keeps a freshly-enabled Bannbar showing every dispellable debuff (matching its old,
        -- type-independent behavior) rather than silently showing nothing.
        FilterByTypeEnemy = {
          [1] = true,
          [2] = true,
          [3] = true,
          [4] = true,
        },
        FilterMode = "Block",
        FilterBySpell = {},
        FilterByType = {
          [1] = true,  -- Moved to Debuffs and negated meaning in 8.8.0
          [2] = true,  -- Moved to Debuffs and negated meaning in 8.8.0
          [3] = true,  -- Moved to Debuffs and negated meaning in 8.8.0
          [4] = true,  -- Moved to Debuffs and negated meaning in 8.8.0
        },
        -- Positioning
        AlignmentH = "LEFT",
        AlignmentV = "BOTTOM",
        CenterAuras = true,
        AnchorTo = "Healthbar",
        HealthbarMode = {
          Anchor = "TOP",
          InsideAnchor = false,
          HorizontalOffset = 0,
          VerticalOffset = 8,
        },
        NameMode = {
          Anchor = "TOP",
          InsideAnchor = false,
          HorizontalOffset = 0,
          VerticalOffset = 2,
        },
        -- Also update debuff settings for square/wide in AURA_STYLE Options.lua
        ModeIcon = {
          Style = "square",
          IconWidth = 16.5,
          IconHeight = 14.5,
          ShowBorder = true,
          Columns = 5,
          Rows = 3,
          ColumnSpacing = 5,
          RowSpacing = 8,
          MaxAuras = 10,
          Duration = {
            Anchor = "TOPRIGHT",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = 6,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            }
          },
          StackCount = {
            Anchor = "BOTTOMRIGHT",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = -3,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            }
          },
        },
        ModeBar = {
          Enabled = false,
          BarHeight = 14,
          BarWidth = 100,
          BarSpacing = 2,
          MaxBars = 10,
          Texture = "Smooth", -- old default: "Aluminium",
          BackgroundTexture = "Smooth",
          BackgroundColor = RGB(0, 0, 0, 0.3),
          ShowIcon = true,
          IconSpacing = 2,
          IconAlignmentLeft = true,
          -- Font
          Label = {
            Anchor = "LEFT",
            InsideAnchor = true,
            HorizontalOffset = 4,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "LEFT",
              VerticalAlignment = "MIDDLE",
            },
          },
          Duration = {
            Anchor = "RIGHT",
            InsideAnchor = true,
            HorizontalOffset = -4,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            },
          },
          StackCount = {
            Anchor = "CENTER",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "CENTER",
              VerticalAlignment = "MIDDLE",
            },
          },
        },
      },
      Buffs = {
        ShowFriendly = false,
        ShowAllFriendly = false,
        ShowOnFriendlyNPCs = true,
        ShowOnlyMine = false,
        ShowPlayerCanApply = false,
        ShowFriendlyBigDefensives = false,
        MaxDurationFriendly = 0, -- candidateFilters.maxDuration in seconds (Patch 12.1.0), 0 = disabled
        ShowEnemy = true,
        ShowAllEnemy = false,
        ShowOnEnemyNPCs = true,
        ShowDispellable = true,
        ShowMagic = false,
        MaxDurationEnemy = 0, -- candidateFilters.maxDuration in seconds (Patch 12.1.0), 0 = disabled
        ShowUnlimitedAlways = false,
        ShowUnlimitedInCombat = true,
        ShowUnlimitedInInstances = true,
        ShowUnlimitedOnBosses = true,
        HideUnlimitedDuration = false,
        FilterMode = "Block",
        FilterBySpell = {},
        -- Positioning
        AlignmentH = "LEFT",
        AlignmentV = "BOTTOM",
        CenterAuras = true,
        AnchorTo = "Debuffs",
        HealthbarMode = {
          Anchor = "TOP",
          InsideAnchor = false,
          HorizontalOffset = 0,
          VerticalOffset = -10
        },
        NameMode = {
          Anchor = "TOP",
          InsideAnchor = false,
          HorizontalOffset = 0,
          VerticalOffset = -10,
        },
        ModeIcon = {
          Style = "square",
          IconWidth = 24,
          IconHeight = 21,
          ShowBorder = true,
          Columns = 5,
          Rows = 3,
          ColumnSpacing = 5,
          RowSpacing = 8,
          MaxAuras = 10,
          Duration = {
            Anchor = "TOPRIGHT",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = 6,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            }
          },
          StackCount = {
            Anchor = "BOTTOMRIGHT",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = -3,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            }
          },
        },
        ModeBar = {
          Enabled = false,
          BarHeight = 14,
          BarWidth = 100,
          BarSpacing = 2,
          MaxBars = 10,
          Texture = "Smooth", -- old default: "Aluminium",
          BackgroundTexture = "Smooth",
          BackgroundColor = RGB(0, 0, 0, 0.3),
          ShowIcon = true,
          IconSpacing = 2,
          IconAlignmentLeft = true,
          -- Font
          Label = {
            Anchor = "LEFT",
            InsideAnchor = true,
            HorizontalOffset = 4,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "LEFT",
              VerticalAlignment = "MIDDLE",
            },
          },
          Duration = {
            Anchor = "RIGHT",
            InsideAnchor = true,
            HorizontalOffset = -4,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            },
          },
          StackCount = {
            Anchor = "CENTER",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "CENTER",
              VerticalAlignment = "MIDDLE",
            },
          },
        },
      },
      CrowdControl = {
        ShowFriendly = true,
        ShowAllFriendly = false,
        ShowBlizzardForFriendly = true,
        ShowDispellable = true,
        ShowBoss = true,
        ShowEnemy = true,
        ShowAllEnemy = false,
        ShowBlizzardForEnemy = true,
        FilterMode = "Block",
        FilterBySpell = {},
        -- Positioning
        AlignmentH = "LEFT",
        AlignmentV = "BOTTOM",
        CenterAuras = true,
        AnchorTo = "Healthbar",
        HealthbarMode = {
          Anchor = "RIGHT",
          InsideAnchor = false,
          HorizontalOffset = 10,
          VerticalOffset = 0,
        },
        NameMode = {
          Anchor = "RIGHT",
          InsideAnchor = false,
          HorizontalOffset = 10,
          VerticalOffset = 0,
        },
        -- Also update debuff settings for square/wide in AURA_STYLE Options.lua
        ModeIcon = {
          Style = "square",
          IconWidth = 32,
          IconHeight = 32,
          ShowBorder = true,
          Columns = 2,
          Rows = 1,
          ColumnSpacing = 5,
          RowSpacing = 8,
          MaxAuras = 1,
          Duration = {
            Anchor = "CENTER",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 24,
              Transparency = 1,
              Color = RGB(255, 0, 0),
              flags = "THICKOUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            }
          },
          StackCount = {
            Anchor = "BOTTOMRIGHT",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = -4,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 10,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            }
          },
        },
        ModeBar = {
          Enabled = false,
          BarHeight = 26,
          BarWidth = 100,
          BarSpacing = 2,
          MaxBars = 2,
          Texture = "Smooth", -- old default: "Aluminium",
          BackgroundTexture = "Smooth",
          BackgroundColor = RGB(0, 0, 0, 0.3),
          ShowIcon = true,
          IconSpacing = 2,
          IconAlignmentLeft = true,
          -- Font
          Label = {
            Anchor = "LEFT",
            InsideAnchor = true,
            HorizontalOffset = 4,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 12,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "LEFT",
              VerticalAlignment = "MIDDLE",
            },
          },
          Duration = {
            Anchor = "RIGHT",
            InsideAnchor = true,
            HorizontalOffset = -4,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 12,
              Transparency = 1,
              Color = RGB(255, 0, 0),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "RIGHT",
              VerticalAlignment = "MIDDLE",
            },
          },
          StackCount = {
            Anchor = "CENTER",
            InsideAnchor = true,
            HorizontalOffset = 0,
            VerticalOffset = 0,
            Font = {
              Typeface = Addon.DEFAULT_SMALL_FONT,
              Size = 18,
              Transparency = 1,
              Color = RGB(255, 255, 255),
              flags = "OUTLINE",
              Shadow = true,
              HorizontalAlignment = "CENTER",
              VerticalAlignment = "MIDDLE",
            },
          },
        },
      },
    },
    uniqueWidget = {
      ON = true,
      scale = 22, -- old default: 35,
      x = 0,
      y = 30, -- old default:  24,
      x_hv = 0,
      y_hv = 22,
      level = 1,
      anchor = "CENTER"
    },
    classWidget = {
      ON = true,
      scale = 22,
      x = -76,
      y = -7,
      x_hv = -74,
      y_hv = -7,
      theme = "default",
      anchor = "CENTER",
      ShowInHeadlineView = false,
    },
    targetWidget = {
      ON = true,
      ShowInHeadlineView = true,
      theme = "default",
      r = 1,
      g = 1,
      b = 1,
      a = 1,
      ModeHPBar = false,
      ModeNames = false,
      HPBarColor = RGB(255, 0, 255), -- Magenta / Fuchsia
      Size = 32,
      HorizontalOffset = 8,
      VerticalOffset = 0,
      SoftTarget = {
        HighlightForEnemy = true,
        TargetStyleForEnemy = true,
        HighlightColorForEnemy = RGB(255,0,0, 1),
        HighlightForFriend = true,
        TargetStyleForFriend = true,
        HighlightColorForFriend = RGB(0,255,0, 1),
        HighlightForInteract = true,
        TargetStyleForInteract = true,
        HighlightColorForInteract = RGB(255, 128, 0, 1),
        Icon = {
          SoftTargetIconTarget = false,
          Size = 22,
          -- Positioning
          HealthbarMode = {
            Anchor = "TOP",
            InsideAnchor = false,
            HorizontalOffset = 0,
            VerticalOffset = -14,
          },
          NameMode = {
            Anchor = "TOP",
            InsideAnchor = false,
            HorizontalOffset = 0,
            VerticalOffset = 8,
          },
        },
        },
    },
    FocusWidget = {
      ON = true,
      ShowInHeadlineView = true,
      theme = "arrow_down",
      r = 0,
      g = 0.8,
      b = 0.8,
      a = 1,
      ModeHPBar = false,
      ModeNames = false,
      HPBarColor = RGB(0, 204, 204),
      Size = 38,
      HorizontalOffset = 0,
      VerticalOffset = 12,
    },
    ComboPoints = {
      ON = false,
      ShowInHeadlineView = false,
      Style = "Orbs",
      HorizontalSpacing = 0,
      UseUniformColor = true,
      ShowOffCPs = false,
      Scale = 1,
      Transparency = 1,
      x = 0,
      y = -10,
      x_hv = 0,
      y_hv = -20,
      Specialization = "DRUID",
      ColorBySpec = {
        DEATHKNIGHT = Addon.ExpansionIsBetween(LE_EXPANSION_WRATH_OF_THE_LICH_KING, LE_EXPANSION_LEGION) and {
          [1] = RGB(255, 0, 0),
          [2] = RGB(255, 0, 0),
          [3] = RGB(0, 255, 255),
          [4] = RGB(0, 255, 255),
          [5] = RGB(0, 127, 0),
          [6] = RGB(0, 127, 0),
          DeathRune = RGB(204, 25, 255),
        } or {
          [1] = RGB(255, 0, 255),
          [2] = RGB(255, 0, 255),
          [3] = RGB(255, 0, 255),
          [4] = RGB(255, 0, 255),
          [5] = RGB(255, 0, 255),
          [6] = RGB(255, 0, 255),
        },
        DRUID = {
          [1] = RGB(0, 0, 255),
          [2] = RGB(0, 150, 255),
          [3] = RGB(0, 255, 0),
          [4] = RGB(255, 105, 0),
          [5] = RGB(255, 0, 0),
        },
        EVOKER = {
          [1] = RGB(66, 151, 216),
          [2] = RGB(66, 151, 216),
          [3] = RGB(66, 151, 216),
          [4] = RGB(66, 151, 216),
          [5] = RGB(66, 151, 216),
          [6] = RGB(66, 151, 216),
        },
        MAGE = {
          [1] = RGB(105, 204, 240),
          [2] = RGB(105, 204, 240),
          [3] = RGB(105, 204, 240),
          [4] = RGB(105, 204, 240),
        },
        MONK = {
          [1] = RGB(0, 225, 255), -- Cyan
          [2] = RGB(0, 225, 255),
          [3] = RGB(0, 225, 255),
          [4] = RGB(0, 225, 255),
          [5] = RGB(0, 225, 255),
          [6] = RGB(0, 225, 255),
        },
        PALADIN = {
          [1] = RGB(255, 255, 0),
          [2] = RGB(255, 255, 0),
          [3] = RGB(255, 255, 0),
          [4] = RGB(255, 255, 0),
          [5] = RGB(255, 255, 0),
        },
        ROGUE = {
          [1] = RGB(0, 0, 255),
          [2] = RGB(0, 150, 255),
          [3] = RGB(0, 255, 0),
          [4] = RGB(255, 105, 0),
          [5] = RGB(255, 0, 0),
          [6] = RGB(127, 0, 255),
          [7] = RGB(127, 0, 255),
          Animacharge = RGB(0, 221, 225),
        },
        WARLOCK = {
          [1] = RGB(148, 130, 201),
          [2] = RGB(148, 130, 201),
          [3] = RGB(148, 130, 201),
          [4] = RGB(148, 130, 201),
          [5] = RGB(148, 130, 201),
        },
      },
      RuneCooldown = {
        Show = true,
        HorizontalOffset = 1,
        VerticalOffset = 0,
        Font = {
          Typeface = Addon.DEFAULT_FONT,
          Size = 10,
          flags = "OUTLINE",
          Shadow = true,
        },
      },
      EssenceCooldown = {
        Show = true,
        HorizontalOffset = 1,
        VerticalOffset = 0,
        Font = {
          Typeface = Addon.DEFAULT_FONT,
          Size = 10,
          Color = RGB(66, 151, 216),
          flags = "OUTLINE",
          Shadow = true,
        },
      },
    },
    socialWidget = {
      ON = false,
      scale = 16,
      x = 65,
      y = 6,
      x_hv = 65,
      y_hv = 6,
      ShowInHeadlineView = false,
      ShowFriendIcon = true,
      ShowFactionIcon = true,
      ShowFriendColor = false,
      FriendColor = RGB(29, 39, 61),      -- Blizzard friend dark blue, color for healthbars of friends
      ShowGuildmateColor = false,
      GuildmateColor = RGB(60, 168, 255), -- light blue, color for healthbars of guildmembers
    },
    FactionWidget = {
      scale = 16,
      x = 0,
      y = 28,
      x_hv = 0,
      y_hv = 20,
    },
    questWidget = {
      ON = true, -- old default: false
      scale = 26,
      x = 0,
      y = 30,
      x_hv = 0,
      y_hv = 30,
      alpha = 1,
      anchor = "CENTER",
      ModeHPBar = false, -- old default: true
      ModeIcon = true,
      HPBarColor = RGB(218, 165, 32), -- Golden rod
      ColorPlayerQuest = RGB(255, 215, 0), -- Golden
      ColorGroupQuest = RGB(32, 217, 114), -- See green-ish
      IconTexture = "QUESTICON",
      HideInCombat = false,
      HideInCombatAttacked = true,
      HideInInstance = true,
      ShowInHeadlineView = false,
      ShowProgress = true,
      Font = Addon.DEFAULT_FONT,
      FontSize = 3
    },
    ResourceWidget  = {
      ON = false,
      x = 0,
      y = -18,
      ShowFriendly = false,
      ShowEnemyPlayer = false,
      ShowEnemyNPC = false,
      ShowEnemyBoss = true,
      ShowOnlyAltPower = true,
      ShowBar = true,
      BarHeight = 12,
      BarWidth = 80,
      BarTexture = "Smooth", -- old default: "Aluminium"
      BackgroundUseForegroundColor = false,
      BackgroundColor = RGB(0, 0, 0, 0.3),
      BorderTexture = "ThreatPlatesBorder",
      BorderEdgeSize = 1,
      BorderOffset = 1,
      BorderUseForegroundColor = false,
      BorderUseBackgroundColor = false,
      BorderColor = RGB(0, 0, 0, 1),
      ShowText = true,
      Font = Addon.DEFAULT_FONT,
      FontSize = 10,
      FontColor = RGB(255, 255, 255),
    },
    BossModsWidget = {
      ON = true,
      ShowInHeadlineView = true,
      AnchorTo = "Healthbar",
      HealthbarMode = {
        Anchor = "RIGHT",
        InsideAnchor = false,
        HorizontalOffset = 14,
        VerticalOffset = 0,
      },
      NameMode = {
        Anchor = "RIGHT",
        InsideAnchor = false,
        HorizontalOffset = 14,
        VerticalOffset = 0,
      },
      scale = 40,
      AuraSpacing = 4,
      Font = Addon.DEFAULT_FONT,
      FontSize = 24,
      FontColor = RGB(255, 255, 255),
      -- TODO: add font flags like for custom text
      --ShowTrackingLine = true, -- Removed in 9.1.9
      --TrackingLineThickness = 4  -- Removed in 9.1.9
      ShowTimers = true,
      ShowAuras = true,
      ShowCooldownSpiral = false,
      Glow = {
        Priority = "Important",
        Type = "Pixel",
        CustomColor = false,
        Color = { 0.95, 0.95, 0.32, 1 },
      },
      LabelText = {
        Show = true,
        Anchor = "LEFT",
        InsideAnchor = true,
        HorizontalOffset = 1,
        VerticalOffset = 0,
        Font = {
          Typeface = Addon.DEFAULT_FONT,
          Size = 9,
          -- Transparency = 1, -- Alpha is set by the BossMods addon
          -- Color = RGB(255, 255, 255), -- Color is set by the BossMods addon
          flags = "",
          Shadow = true,
          HorizontalAlignment = "LEFT",
          VerticalAlignment = "MIDDLE",
        }
      },
    },
    ExperienceWidget = {
      ON = false,
      ShowInHeadlineView = false,
      Height = 10,
      Width = 120,
      -- Appearance
      Texture = "Smooth",
      BorderTexture = "ThreatPlatesBorder",
      BorderEdgeSize = 2,
      BorderOffset = 2,
      BorderInset = 0,
      BarForegroundColor = RGB(247, 214, 0, 1),
      BarBackgroundColor = RGB(0, 0, 0, 0.3),
      BarBackgroundUseForegroundColor = false,
      BackgroundColor = RGB(0, 0, 0, 0), -- Fully transparent
      BackgroundUseForegroundColor = false,
      BorderColor = RGB(0, 0, 0, 1),
      BorderUseBarForegroundColor = false,
      BorderUseBackgroundColor = false,
      -- Positioning
      HealthbarMode = {
        Anchor = "BOTTOM",
        InsideAnchor = false,
        HorizontalOffset = 0,
        VerticalOffset = -10,
      },
      NameMode = {
        Anchor = "BOTTOM",
        InsideAnchor = false,
        HorizontalOffset = 0,
        VerticalOffset = -10,
      },
      -- Texts
      RankText = {
        Show = true,
        Anchor = "LEFT",
        InsideAnchor = true,
        HorizontalOffset = 1,
        VerticalOffset = 0,
        Font = {
          Typeface = Addon.DEFAULT_FONT,
          Size = 9,
          Transparency = 1,
          Color = RGB(255, 255, 255),
          flags = "",
          Shadow = true,
          HorizontalAlignment = "LEFT",
          VerticalAlignment = "MIDDLE",
        }
      },
      ExperienceText = {
        Show = true,
        Anchor = "RIGHT",
        InsideAnchor = true,
        HorizontalOffset = -1,
        VerticalOffset = 0,
        Font = {
          Typeface = Addon.DEFAULT_FONT,
          Size = 9,
          Transparency = 1,
          Color = RGB(255, 255, 255),
          flags = "",
          Shadow = true,
          HorizontalAlignment = "RIGHT",
          VerticalAlignment = "MIDDLE",
        }
      },
    },
    BlizzardSettings = {
      Names = {
        Enabled = false,
        ShowPlayersInInstances = false,
        Font = {
          Typeface = Addon.DEFAULT_FONT,
          Size = 10,
          flags = "OUTLINE",
          Shadow = true,
          ShadowColor = RGB(0, 0, 0, 1),
          ShadowHorizontalOffset = 1,
          ShadowVerticalOffset = -1,
        },
      },
      Widgets ={
        Scale = 1,
        Anchor = "BOTTOM",
        InsideAnchor = false,
        HorizontalOffset = 0,
        VerticalOffset = -6,
      }
    },
    totemSettings = GetDefaultTotemSettings(),
    uniqueSettings = {
      ["**"] = {
        Name = "",
        Trigger = {
          Type = "Name",
          Name = {
            Input = "<Enter name here>",
            AsArray = {}, -- Generated after entering Input with Addon.Split
          },
          Aura = {
            Input = "",
            AsArray = {}, -- Generated after entering Input with Addon.Split
            ShowOnlyMine = false,
          },
          Cast = {
            Input = "",
            AsArray = {}, -- Generated after entering Input with Addon.Split
          },
          Script = {
            -- Only here to avoid Lua errors without adding to may checks for this particular trigger
            Input = "",
            AsArray = {}, -- Generated after entering Input with Addon.Split
          }
        },
        Effects = {
          Glow = {
            Frame = "None",
            Type = "Pixel",
            CustomColor = false,
            Color = { 0.95, 0.95, 0.32, 1 },
          },
        },
        showNameplate = true,
        ShowHeadlineView = false,
        Enable = {
          Never = false,
          UnitReaction = {
            FRIENDLY = true,
            NEUTRAL = true,
            HOSTILE = true,
          },
          OutOfInstances = true,
          InInstances = true,
          InstanceIDs = {
            Enabled = false,
            IDs = "",
          }
        },
        showIcon = true,
        useStyle = true,
        useColor = true,
        UseBorderColor = false,
        UseThreatColor = false,
        UseThreatGlow = false,
        allowMarked = true,
        overrideScale = false,
        overrideAlpha = false,
        UseAutomaticIcon = true,
        ShowHighlightBorder = false,
        -- AutomaticIcon = "number",
        icon = "INV_Misc_QuestionMark.blp",
        -- SpellID = "number",
        -- SpellName = "string",
        scale = 1,
        alpha = 1,
        color = {
          r = 1,
          g = 1,
          b = 1,
        },
        BorderColor = { r = 0, g = 0, b = 0 },
        Scripts = {
          Type = "Standard",
          Function = "Create",
          Event = "",
          Code = {
            Functions = {},
            Events = {},
            Legacy = ""
          },
        }
      },
    },
    CVarsBackup = {}, -- Backup for CVars that should be restored when TP is disabled
    settings = {
      frame = {
        x = 0,
        y = 0,
        width = 110,
        height = 45,
        widthFriend = 110,
        heightFriend = 45,        
        SyncWithHealthbar = true,
      },
      highlight = {
        show = true,
      },
      elitehealthborder = {
        texture = "TP_EliteBorder_Default",
        show = false, -- old default: true
      },
      healthborder = {
        texture = "TP_Border_Thin", -- old default: "TP_HealthBarOverlay",
        backdrop = "",
        EdgeSize = 1,
        Offset = 1,
        show = true,
      },
      threatborder = {
        show = true,
      },
      healthbar = {
        width = 120,
        height = 10,
        widthFriend = 120,
        heightFriend = 10,
        texture = "Smooth", -- old default: "ThreatPlatesBar",
        backdrop = "Smooth", -- old default: "ThreatPlatesEmpty",
        ShowHealAbsorbs = true,
        ShowAbsorbs = true,
        AbsorbColor = RGB(0, 255, 255, 1),
        AlwaysFullAbsorb = false,
        OverlayTexture = true,
        OverlayColor = RGB(0, 128, 255, 1),
        TargetUnit = {
          Show = false,
          CustomColor = RGB(255, 255, 255),
          UseClassColor = true,
          ShowOnlyInCombat = true,
          ShowOnlyForTarget = false,
          ShowNotMyself = true,
          ShowBrackets = true,
          -- Layout
          Anchor = "RIGHT",
          InsideAnchor = false,
          HorizontalOffset = 30,
          VerticalOffset = 0,
          AutoSizing = true,
          WordWrap = false,
          Width = 120,
          Font = {
            Typeface = Addon.DEFAULT_FONT,
            Size = 9,
            Transparency = 1,
            --Color = RGB(255, 255, 255),
            flags = "",
            Shadow = true,
            HorizontalAlignment = "LEFT",
            VerticalAlignment = "MIDDLE",
          }
        },
      },
      castnostop = {
        show = true, -- no longer used
        ShowOverlay = true,
        ShowInterruptShield = false,
        ShowInterruptSource = true,
      },
      castborder = {
        texture = "TP_Castbar_Border_Thin", -- old default: "TP_CastBarOverlay",
        EdgeSize = 1,
        Offset = 1,
        show = true,
      },
      castbar = {
        width = 120,
        height = 10,
        texture = "Smooth", -- old default: "ThreatPlatesBar",
        backdrop = "Smooth",
        BackgroundUseForegroundColor = false,
        BackgroundOpacity = 0.7,
        BackgroundColor = RGB(0, 0, 0),
        x = 0,
        y = -15,
        x_hv = 0,
        y_hv = -20,
        x_target = 0,
        y_target = 0,
        show = true,
        ShowInHeadlineView = false,
        ShowSpark = true,
        ShowCastTime = true,
        SpellNameText = {
          HorizontalOffset = 2,
          VerticalOffset = 0,
        },
        CastTimeText = {
          HorizontalOffset = -2,
          VerticalOffset = 0,
          Font = {
            HorizontalAlignment = "RIGHT",
            VerticalAlignment = "MIDDLE",
          },
        },
        FrameOrder = "HealthbarOverCastbar",
        CastTarget = {
          Show = true,
          Anchor = "BOTTOM",
          InsideAnchor = false,
          HorizontalOffset = 0,
          VerticalOffset = -2,
          AutoSizing = true,
          WordWrap = false,
          Width = 120,
          Font = {
            Typeface = Addon.DEFAULT_FONT,
            Size = 8,
            Transparency = 1,
            Color = RGB(255, 255, 255),
            flags = "",
            Shadow = true,
            HorizontalAlignment = "RIGHT",
            VerticalAlignment = "TOP",
          }
        },
      },
      level = {
        typeface = Addon.DEFAULT_FONT, -- old default: "Accidental Presidency",
        size = 9, -- old default: 12,
        width = 30,
        height = 10, -- old default: 14,
        x = 44, -- old default: 50,
        y = 0,
        align = "RIGHT",
        vertical = "MIDDLE", -- old default: "TOP",
        shadow = true,
        flags = "",
        show = true,
      },
      eliteicon = {
        show = true,
        theme = "default",
        scale = 15,
        x = 61, -- old default: 64
        y = 7, -- old default: 9
        level = 22,
        anchor = "CENTER"
      },
      spelltext = {
        typeface = Addon.DEFAULT_FONT, -- old default: "Accidental Presidency",
        size = 8,  -- old default: 12
        width = 120,
        height = 14,
        -- x = 0,       -- Removed in 9.2.0
        -- y = -15,     -- Removed in 9.2.0 -- old default: -13
        -- x_hv = 0,    -- Removed in 9.2.0
        -- y_hv = -20,  -- Removed in 9.2.0 -- old default: -13
        align = "LEFT",
        vertical = "MIDDLE",
        shadow = true,
        flags = "",
        show = true,
      },
      raidicon = {
        scale = 20,
        x = -78,
        y = 0, -- old default: 27
        x_hv = 0,
        y_hv = 25,
        anchor = "CENTER",
        show = true,
        ShowInHeadlineView = false,
        hpMarked = {
          ["STAR"] = RGB_P(0.85, 0.81, 0.27),
          ["MOON"] = RGB_P(0.60, 0.75, 0.85),
          ["CIRCLE"] = RGB_P(0.93, 0.51,0.06),
          ["SQUARE"] = RGB_P(0, 0.64, 1),
          ["DIAMOND"] = RGB_P(0.7, 0.06, 0.84),
          ["CROSS"] = RGB_P(0.82, 0.18, 0.18),
          ["TRIANGLE"] = RGB_P(0.14, 0.66, 0.14),
          ["SKULL"] = RGB_P(0.89, 0.83, 0.74),
        },
      },
      spellicon = {
        scale = 20,
        x = 76,
        y = -7,
        x_hv = 75,
        y_hv = -7,
        anchor = "CENTER",
        show = true,
      },
      customart = {
        scale = 22,
        x = -74,
        y = -7,
        anchor = "CENTER",
        show = true,
      },
      skullicon = {
        scale = 16,
        x = 51, -- old default: 55
        y = 0,
        anchor = "CENTER",
        show = true,
      },
      -- Needed in themes (e.g., basicTheme) for creating
      dps = {
        threatcolor = {
          LOW = RGB(0, 255, 0, 1),
          MEDIUM = RGB(255, 255, 0, 1),
          HIGH = RGB(255, 0, 0, 1),
        },
      },
      tank = {
        threatcolor = {
          LOW = RGB(255, 0, 0, 1),
          MEDIUM = RGB(255, 255, 0, 1),
          HIGH = RGB(0, 255, 0, 1),
          OFFTANK = RGB(15, 170, 200, 1),
        },
      },
    },
    threat = {
      UseThreatTable = true,
      UseHeuristicInInstances = false,
      useType = true,
      useScale = true,
      AdditiveScale = false,
      useAlpha = true,
      AdditiveAlpha = false,
      useHPColor = true,
      art = {
        ON = true,
        theme = "default",
      },
      ThreatPercentage = {
        CustomColor = RGB(255, 255, 255),
        UseThreatColor = true,
        Type = "SCALED_PERCENTAGE",
        SecondPlayersName = true,
        ShowAlways = false,
        ShowInGroups = true,
        ShowWithPet = true,
        -- Layout
        Anchor = "LEFT",
        InsideAnchor = false,
        HorizontalOffset = -6,
        VerticalOffset = 0,
        Font = {
          Typeface = Addon.DEFAULT_FONT,
          Size = 9,
          Transparency = 1,
          --Color = RGB(255, 255, 255),
          flags = "OUTLINE",
          Shadow = true,
          HorizontalAlignment = "RIGHT",
          VerticalAlignment = "MIDDLE",
        }
      },
      toggle = {
        ["Boss"]	= true,
        ["Elite"]	= true,
        ["Normal"]	= true,
        ["Neutral"]	= true,
        ["Minus"] 	= true,
        ["Tapped"] 	= true,
        ["OffTank"] = true,
        ["OffTankPets"] = true,
        ["InstancesOnly"] = false,
      },
      dps = {
        scale = {
          LOW 		= 0.8,
          MEDIUM		= 0.9,
          HIGH 		= 1.0, -- old default: 1.25,
        },
        alpha = {
          LOW 		= 1,
          MEDIUM		= 1,
          HIGH 		= 1
        },
      },
      tank = {
        scale = {
          LOW 		= 1.0, -- old default: 1.25,
          MEDIUM		= 0.9,
          HIGH 		= 0.8,
          OFFTANK = 0.8
        },
        alpha = {
          LOW 		= 1,
          MEDIUM		= 0.85,
          HIGH 		= 0.75,
          OFFTANK = 0.75
        },
      },
      marked = {
        alpha = false,
        art = false,
        scale = false
      },
    },
    nameplate = {
      toggle = {
        ["Boss"]	= true,
        ["Elite"]	= true,
        ["Normal"]	= true,
        ["Neutral"]	= true,
        ["Minus"]	= true,
        ["Tapped"] 	= true,
        ["TargetA"]  = false,   -- Target Alpha
        ["NonTargetA"]	= true, -- Non-Target Alpha
        ["NoTargetA"]  = false, -- No Target Alpha
        ["TargetS"]  = false,   -- Target Scale
        ["NonTargetS"]	= false, -- Non-Target Scale
        ["NoTargetS"]  = false, -- No Target Scale
        ["MarkedA"] = false,
        ["MarkedS"] = false,
        ["CastingUnitAlpha"] = false, -- Friendly Unit Alpha
        ["CastingEnemyUnitAlpha"] = false,
        ["CastingUnitScale"] = false, -- Friendly Unit Scale
        ["CastingEnemyUnitScale"] = false,
        ["MouseoverUnitAlpha"] = false,
        ["MouseoverUnitScale"] = false,
        OccludedUnits        = false,
      },
      scale = {
        AbsoluteTargetScale  = false,
        ["Target"]	  	     = 0.3,
        ["NonTarget"]	       = -0.3,
        ["NoTarget"]	       = 0,
        ["Totem"]		         = 0.75,
        ["Marked"] 		       = 1.3,
        --["Normal"]		     = 1,
        ["CastingUnit"]      = 1.3,  -- Friendly Unit Scale
        ["CastingEnemyUnit"] = 1.3,
        ["MouseoverUnit"]    = 1.3,
        ["FriendlyPlayer"]   = 1,
        ["FriendlyNPC"]      = 1,
        ["Neutral"]		       = 0.9,
        ["EnemyPlayer"]      = 1,
        ["EnemyNPC"]         = 1,
        ["Elite"]		         = 1.04,
        ["Boss"]		         = 1.1,
        ["Guardian"]         = 0.75,
        ["Pet"]              = 0.75,
        ["Minus"]	           = 0.6,
        ["Tapped"] 		       = 0.9,
      },
      alpha = {
        AbsoluteTargetAlpha  = false,
        ["Target"]		       = 1,
        ["NonTarget"]	       = 0.7,
        ["NoTarget"]	       = 1,
        ["Totem"]		         = 1,
        ["Marked"] 		       = 1,
        --["Normal"]		     = 1,
        ["CastingUnit"]	     = 1,  -- Friendly Unit Alpha
        ["CastingEnemyUnit"] = 1,
        ["MouseoverUnit"]	   = 1,
        ["FriendlyPlayer"]   = 1,
        ["FriendlyNPC"]      = 1,
        ["Neutral"]		       = 1,
        ["EnemyPlayer"]      = 1,
        ["EnemyNPC"]         = 1,
        ["Elite"]		         = 1,
        ["Boss"]		         = 1,
        ["Guardian"]         = 0.8,
        ["Pet"]              = 0.8,
        ["Minus"]	           = 0.8,
        ["Tapped"]		       = 1,
        OccludedUnits        = 0,
      },
    },
    Animations = {
      -- ShowPlateDuration = 0.3, -- Blizzard: 0.3
      -- HidePlateDuration = 0.3, -- Blizzard: 0.3
      -- HidePlateFadeOut = true,
      -- HidePlateScaleDown = true,
      FadeToDuration = 0.15,   -- Blizzard: 0.25
      FadeInOccludedUnits = true,
      FadeOutOccludedUnits = true,
      ScaleToDuration = 0.15,  -- Blizzard: 0.25
      FlashDuration = 0.4,
    },
    Localization = {
      TransliterateCyrillicLetters = false,
    },
  }
}
