# Frame Level Analysis — TidyPlates_ThreatPlates

**Date:** 2026-11-03
**Branch:** `hotfix/nameplate-layering`

Frame levels of all Threat Plates UI elements, checked against the layering rules below. Source code is
authoritative; levels were read from the code, the in-game findings are marked as such. Runtime check:
`/tptp frame-levels` (source builds only, see `Debug.lua`).

---

## Layering Rules

1. There are three kinds of **core elements**, which can be layered independently of each other:
   - **Healthbar** (including the name and status text)
   - **Castbar**
   - **Widgets** (each widget on its own)
2. **Sub-elements** belong to exactly one core element and cannot be layered independently. They are always layered
   at a fixed offset relative to their core element (e.g., Healthbar → absorbs, elite icon, ...).
3. Widgets normally share one fixed level. Exceptions are intended (e.g., Auras: below or above the healthbar), and
   there is a level below everything else for widgets with the lowest priority (e.g., Boss Mods).

Consequence: the levels of a core element and all its sub-elements form a **range**. Two core elements can only be
ordered independently if their ranges do not overlap.

---

## Fundamentals

- **T** = `tp_frame:GetFrameLevel()`. `tp_frame` is a child of `plate` and gets `plate:GetFrameLevel() + 1` when it is
  created. It is **not synchronized** with the plate's level anymore, so it stays constant (e.g., 3 while the plate
  changed between 104 and 110).
- **HB** = Healthbar level: `T+5` (castbar frame order "Healthbar, Castbar", HbOCb, default) or `T+4` (CbOHb).
- **CB** = Castbar level: `T+2` (HbOCb) or `T+5` (CbOHb).
- **W** = level of a widget frame.
- Draw layers within a frame (back → front): `BACKGROUND < BORDER < ARTWORK < OVERLAY < HIGHLIGHT`, sub-levels -8..7.
- **Equal levels** ("tie"): the draw order of two frames on the same level is not documented. TP relies on it in
  several places (see D-9).

### In-game findings (2026-11-02/03)

- TBC Anniversary: plate levels are consecutive (100-139 for 40 plates), the target always has the highest level.
- TBC Anniversary: when the client changes a plate's level, its children keep their level (test frame stayed at 119
  while the plate went 118 → 111). A Lua `SetFrameLevel` on a parent moves its direct children by the same delta
  (Auras stayed at T+1 while the old level sync moved `tp_frame`). Grandchildren were not measured.
- TBC Anniversary: without the level sync and without flattening, the target's Threat Plate was still drawn above all
  other plates (few elements visible).
- `tp_frame:SetFlattensRenderLayers(true)` is set in `HandlePlateCreated`, so each plate is rendered as one layer.
- With flattening and without the level sync (2026-11-03): many overlapping plates with auras on Mists Classic showed
  no errors and no interleaving; the order within a plate (aura duration and stacks above the cooldown spiral above
  the icon, aura highlight, threat glow, Target Art, Blizzard widgets, Masque on and off) was correct on Retail and
  Mists Classic. Mists Classic stands for all Classic clients; WoW Forever behaved like Retail.
- Mixed mode (Blizzard's plates for friendly units, Threat Plates for enemies, 2026-11-03): plates overlap according
  to their distance, regardless of whether a plate is shown by Blizzard or by Threat Plates, although `tp_frame` keeps
  its low creation level.

---

## Core Elements

| Core element | Level (HbOCb) | Level (CbOHb) | Range (HbOCb) | Range (CbOHb) |
|---|---|---|---|---|
| Healthbar (incl. name) | HB = T+5 | HB = T+4 | T+4 … T+7 | T+3 … T+6 |
| Castbar | CB = T+2 | CB = T+5 | T+2 … T+3 | T+5 … T+6 |
| Auras | T+1 (`HEALTHBAR_AURAS`) or T+9 (`AURAS_HEALTHBAR`) | same | W | W |
| Most widgets | T+7 | T+7 | T+7 … T+8 | T+7 … T+8 |
| Resource | T+8 | T+8 | T+8 | T+8 |
| Unique Icon | T+14 | T+14 | T+14 (highlight: see D-7) | same |
| Boss Mods, Script, Experience | T | T | T … T+15 (Boss Mods highlight) | same |
| Target/Focus Art | HB + offset | HB + offset | T+3 … T+11 | T+2 … T+10 |

The range of the Healthbar ends at HB+2 only with the Midnight API (spark holder), otherwise at HB+1 (absorbs, if the
client has absorbs) or HB.

---

## Healthbar (incl. Name)

| Sub-element | Type, parent | Level | Regions (draw layer, sub-level) | Source |
|---|---|---|---|---|
| `ThreatGlow` | Frame, `tp_frame` | HB-1 | backdrop | `ThreatGlow.lua`, `Healthbar.lua` UpdateStyle |
| `healthbar.Border` | Frame, healthbar | HB-1 | backdrop | `Healthbar.lua` |
| `healthbar` | StatusBar, `tp_frame` | HB | `Background` ARTWORK 0, fill ARTWORK, `HealAbsorb` ARTWORK 2, `HealAbsorbLeft/RightShadow` ARTWORK 3, `HealAbsorbGlow` ARTWORK 4, `LevelText` ARTWORK, `TargetUnit` OVERLAY, `EliteIcon` OVERLAY 1, `SkullIcon` OVERLAY 2 | `Healthbar.lua`, `Level.lua`, `Classification.lua` |
| `EliteBorder` | Frame, healthbar | HB | backdrop | `Classification.lua`, `Healthbar.lua` UpdateStyle |
| `healthbar.Highlight` | Frame, healthbar | HB (moves with healthbar) | `HighlightTexture` ARTWORK 0 | `MouseoverHighlight.lua` |
| `textframe` | Frame, `tp_frame` | HB | `NameText` ARTWORK, `StatusText` ARTWORK, `TargetMarker` OVERLAY 7 | `Nameplate.lua`, `Name.lua`, `StatusText.lua`, `TargetMarker.lua` |
| `healthbar.NameHighlight` | Texture on `tp_frame` | **T** | ARTWORK | `MouseoverHighlight.lua` |
| `AbsorbStatusBar` | StatusBar, healthbar | HB+1 | fill, `Overlay` ARTWORK 1, `Spark` ARTWORK 4 | `Healthbar.lua` (clients with absorbs) |
| `OvershieldBar` | StatusBar, healthbar | HB+1 | fill | `Healthbar.lua` (Midnight API) |
| spark holder | Frame, healthbar | HB+2 (moves with healthbar) | `MidnightAbsorbSpark` ARTWORK 4 | `Healthbar.lua` (Midnight API) |

All levels are set in `Healthbar.UpdateStyle`, also for styles without a healthbar (Headline View).

## Castbar

| Sub-element | Type, parent | Level | Regions (draw layer, sub-level) | Source |
|---|---|---|---|---|
| `castbar` | StatusBar, `tp_frame` | CB | `Background` ARTWORK, fill ARTWORK, `Spark` ARTWORK 1, `CastTarget` ARTWORK, `SpellIcon` OVERLAY 7 | `Castbar.lua`, `SpellIcon.lua` |
| `castbar.Border` | Frame, castbar | CB | backdrop | `Castbar.lua` UpdateStyle |
| `castbar.InterruptBorder` | Frame, castbar | CB+1 (created as child, never set) | backdrop | `Castbar.lua` |
| `castbar.Overlay` | Frame, castbar | CB+1 (created as child, never set) | `SpellText` ARTWORK, `CastTime` ARTWORK, `InterruptOverlay` ARTWORK 2, `InterruptShield` OVERLAY 0 | `Castbar.lua` |

## Widgets

| Widget | Widget frame (W) | Sub-elements: level (draw layer) |
|---|---|---|
| Auras (legacy) | T+1 or T+9 | Buffs/Debuffs/CC grids: W; aura frame: W; `Icon` ARTWORK -5; `Border`: W; `Cooldown`: W; `Highlight`: W (glow frames W); `text_frame`: W with `Stacks`/`TimeLeft` OVERLAY. Bar mode: `Statusbar`: W with `Background` BACKGROUND, `Stacks`/`LabelText`/`TimeText` OVERLAY |
| Auras (Midnight) | T+1 or T+9 | Aura containers: W; aura buttons: set by Blizzard's template, not by TP; `Icon` ARTWORK -5 (mask ARTWORK -4), `DispelBorder` OVERLAY, `Stacks`/`TimeLeft` OVERLAY, `Cooldown`: button level |
| Arena | T+7 | `Icon` ARTWORK, `NumText` ARTWORK |
| Class Icon | T+7 | `Icon`: texture BACKGROUND, or Masque button W+1 |
| Combo Points | T+7 | point textures ARTWORK 0/1, `Time` ARTWORK; Evoker essence buttons W+1 (template); `CooldownDuration` W+1 |
| Healer Tracker | T+7 | `Icon` OVERLAY (not on Midnight API clients) |
| Quest | T+7 | `Icon`, text, type icon: OVERLAY |
| Social | T+7 | `Icon`, `FactionIcon`: OVERLAY |
| Threat | T+7 | `LeftTexture`/`RightTexture` ARTWORK, `Percentage` OVERLAY |
| Totem Icon | T+7 | `Icon` OVERLAY, `Border` OVERLAY 1 |
| Resource | T+8 | `Bar`: W (`Background` BACKGROUND), `Border`: W, `Text` OVERLAY on W |
| Unique Icon | T+14 | `Icon`: texture BACKGROUND or Masque button W+1; `HighlightBorder` OVERLAY; `Highlight`: created at T+15, at runtime set to the level of its anchor (`healthbar.Border` = HB-1, `castbar.Border` = CB, or W) |
| Boss Mods | T | icon buttons: W (`Icon` BORDER, `Time`/`Label` OVERLAY), `Cooldown`: W, `Highlight`: W+15 |
| Script | T | content defined by the user's script |
| Experience (BfA+, not Forever) | T | statusbar: W (`Background` ARTWORK, text areas OVERLAY), `Border`: W |
| Target Art | HB + theme offset (−2, 0 or +6); `textframe` level in Headline View | `HealthbarMode`: W (`Left/RightTexture` ARTWORK 7/0), `NameModeTexture` BACKGROUND, soft target icon frame: W |
| Focus Art | as Target Art | as Target Art, sub-levels one lower |

Not set by TP: Blizzard's widget container, which is reparented to `tp_frame` (`WidgetContainerAcquire`); measured at
T+1 (see D-12). `HitTestFrame`
and `StackingBoundsFrame` are children of `plate` and invisible.

---

## Stack Order (relative to T)

```text
         HbOCb (default)                              CbOHb
T+0   tp_frame, NameHighlight, Boss Mods,      T+0   (same)
      Script, Experience
T+1   Auras (HEALTHBAR_AURAS),                 T+1   Auras (HEALTHBAR_AURAS),
      Blizzard's widget container (D-12)             Blizzard's widget container (D-12)
T+2   Castbar, Castbar.Border                  T+2   Target Art glow themes (HB-2)
T+3   Castbar.Overlay, InterruptBorder,        T+3   ThreatGlow, Healthbar.Border
      Target Art glow themes (HB-2)
T+4   ThreatGlow, Healthbar.Border             T+4   Healthbar, textframe, EliteBorder, Highlight
T+5   Healthbar, textframe, EliteBorder,       T+5   Castbar, Castbar.Border  <->  Absorbs (tie)
      Highlight, Target Art (offset 0)
T+6   Absorbs                                  T+6   Castbar.Overlay  <->  spark holder (tie)
T+7   spark holder  <->  widgets (tie)         T+7   widgets
T+8   Resource                                 T+8   Resource
T+9   Auras (AURAS_HEALTHBAR)                  T+9   Auras (AURAS_HEALTHBAR)
T+11  Target Art arrow themes (HB+6)           T+10  Target Art arrow themes (HB+6)
T+14  Unique Icon                              T+14  Unique Icon
T+15  Boss Mods highlight                      T+15  Boss Mods highlight
```

---

## Deviations and Bugs

### Fixed

- **F-1 Headline View text level** (2026-11-03, verified in-game): `textframe` (name, status text) and `ThreatGlow`
  were only set after the early return in `Healthbar.UpdateStyle`. In Headline View they kept the level of the
  plate's previous style (T+1, T+4 or T+5). The level block now runs before the return. Without the fix, fresh
  Headline View plates had `textframe` at T+1 and a plate that had shown its healthbar before at T+5; with the fix,
  all plates are at T+5 (HbOCb), also after switching between healthbar and Headline View.
- **F-2 Unique Icon glow on the castbar** (2026-11-03, verified in-game): `style.Castbar.show` (Lua error) →
  `style.castbar.show`. Afterwards the glow was also shown without a cast, as the highlight is only anchored to
  `castbar.Border`; it is now shown and hidden with the castbar (hooks on the castbar's `OnShow`/`OnHide`). Not a
  layering issue, found during this analysis.

### Open

- **D-1 Healthbar and castbar ranges overlap in CbOHb (rule 1).** The healthbar range ends at HB+2 = T+6, the castbar
  starts at CB = T+5. Absorbs (T+5) tie with the castbar, the Midnight spark holder (T+6) with `castbar.Overlay`
  (cast text). Only on clients with absorbs. Fix: castbar at HB+3 or higher in CbOHb.
- **D-2 Absorbs cover the healthbar's own text (order within a core element).** `AbsorbStatusBar`/`OvershieldBar`
  (HB+1) are above `textframe` (HB): name, status text, and target marker, plus `LevelText`, `TargetUnit`, elite and
  skull icon on the healthbar. Where the shield fills the bar, they are drawn below it. Fix: `textframe` (and the
  healthbar's text) above the absorb frames.
- **D-3 `NameHighlight` is not part of the healthbar group (rule 2).** It is a texture on `tp_frame` (level T),
  not on `textframe` (HB). It is therefore below the castbar and the Auras (T+1), e.g., in Headline View.
- **D-4 Widgets are spread over several levels (rule 3).** T (Boss Mods, Script, Experience), T+7 (most), T+8
  (Resource), T+14 (Unique Icon). The widgets at T (below the castbar and the healthbar) match the intended
  lowest-priority level, but share it with `tp_frame` itself. Resource at T+8 and Unique Icon at T+14 are not
  intended as separate levels, except that the Unique Icon is meant to be on top of all other widgets.
- **D-5 Widget range overlaps the healthbar in HbOCb (rule 1).** The Midnight spark holder (HB+2 = T+7) ties with
  all widgets at T+7.
- **D-6 Boss Mods highlight is not relative to its icon (rule 2).** Icon at W = T, highlight at W+15 = T+15: above
  every other element, including the Unique Icon.
- **D-7 Unique Icon highlight belongs to another core element.** At runtime it takes the level of its anchor
  (`healthbar.Border`, `castbar.Border` or the icon), i.e., it is layered with the healthbar or castbar, although it
  is a widget sub-element. At creation it is T+15. Intended for the glow, but it does not follow rule 2.
- **D-8 Target/Focus Art spans other core elements.** It is anchored to the healthbar (or `textframe`) with offsets
  −2 … +6. The arrow themes (HB+6) are above the widgets and the Auras at T+9.
- **D-9 Ties within core elements.** Draw order is undefined, and flattening may change it:
  - Healthbar = `textframe` = `EliteBorder` = `Highlight` (HB).
  - Castbar = `castbar.Border` (CB).
  - Auras: aura frame = `Border` = `Cooldown` = `Highlight` = `text_frame` (W). `Addon.CreateCooldown` (`Init.lua`)
    warns that a cooldown on the same level as its icon can be hidden behind it, but sets exactly that level.
  - Boss Mods: `Cooldown` = icon button with `Time`/`Label` (no separate text frame as in the Auras widget).
  - Resource: `Bar` = `Border` = widget frame with `Text`.
  - Widgets at T+7 among each other (usually at different positions).
- **D-10 Levels at creation differ from runtime (harmless).** `healthbar.Border` (HB → HB-1), `EliteBorder` (HB+1 →
  HB), `ThreatGlow` (T → HB-1), `textframe` (T+1 → HB), `castbar` (T+1 → CB), Unique Icon highlight (T+15 → anchor).
  `UpdateStyle` always runs before the plate is shown.
- **D-11 Strata of reparented frames is unverified.** Target Art, Focus Art, Resource and Combo Points are created
  without a parent, the Midnight aura containers with `UIParent` as parent, and are reparented to `tp_frame` later.
  Whether they take over `tp_frame`'s strata is not documented. Check with:
  `/run for _,c in ipairs({C_NamePlate.GetNamePlateForUnit("target").TPFrame:GetChildren()})do print(c:GetFrameStrata(),c:GetFrameLevel(),c:GetObjectType())end`
- **D-12 Blizzard's widget container has no level set by TP.** `WidgetContainerAcquire` (`Nameplate.lua`) only
  reparents it to `tp_frame`. Measured in-game (Retail, 2026-11-03): T+1, strata `BACKGROUND`, i.e., a tie with the
  Auras (`HEALTHBAR_AURAS`) and below the castbar and the healthbar. Its widgets were nevertheless drawn in front of
  the castbar and the Auras and behind the healthbar, so Blizzard's widget frames inside the container probably have
  levels of their own. In Blizzard's own nameplate, the container is a plain child of the `UnitFrame` (level
  `UnitFrame` + 1), while the `UnitFrame` and the healthbar use the plate's level (`useParentLevel`): the container is
  directly above the healthbar, on the same level as Blizzard's aura frames (`Blizzard_NamePlates.xml`).
- **D-13 Target/Focus Art covers the name in Headline View with arrow themes (not verified in-game).** In Headline
  View the art is anchored to `textframe` at `textframe` + theme offset (`TargetArtWidget.lua`). With an arrow theme
  (+6), the frame with `NameModeTexture` (a BACKGROUND texture meant to be behind the name) is above `textframe`, so
  the texture is drawn over the name. With the default theme (0) it ties with `textframe`.

### Corrections to the previous version of this document

- `healthbar.Highlight` is not stuck at its creation level: it moves with the healthbar when the healthbar's level is
  set (previous I-1 is obsolete).
- `castbar.InterruptBorder` and `castbar.Overlay` are at CB+1, not CB.
- `tp_frame` is anchored to `plate`, not `plate.UnitFrame`, and its level is no longer synchronized with the plate.

---

## Plan: Restructured Frame Levels

Status: proposal, not implemented.

### Goals

1. Every core element gets its own **band** of frame levels. Bands never overlap, so core elements can be ordered
   independently (fixes D-1, D-5).
2. Every sub-element has an **explicit, fixed offset** within the band of its core element. No sub-element relies on
   the default level of a new child (parent + 1) or on a tie (fixes D-9, D-10).
3. Within a band: backgrounds and borders at the bottom, then bars, then fill overlays (absorbs), then text and icons,
   then highlights (fixes D-2).
4. All widgets share **one** band, except for an explicit list of widgets with the lowest priority, which share a band
   below everything else. Further exceptions (Auras, Unique Icon) are explicit and listed in one place (fixes D-4,
   D-6).
5. All levels come from **one table**. Healthbar and castbar sub-elements get their levels once, at creation, below a
   container frame; at runtime only the container's level changes. So no code path can leave a sub-element at a level
   from the plate's history (fixes D-10, prevents F-1).
6. Glows that highlight a core element belong to that core element (fixes D-7).
7. The visible order of today stays the same where it is not one of the deviations above, so users see no change
   apart from the fixes. Intended visible changes beyond fixing a misplaced sub-element: Target/Focus Art arrow themes
   move below the widgets (D-8), and Blizzard's widget container moves above the healthbar, as in Blizzard's own
   nameplate (D-12).

### Band layout

`BAND_SIZE = 20` levels per band (room for new sub-elements); bands are numbered from the bottom, relative to T
(`tp_frame`'s level):

| Band | Base | Content | Depends on setting |
|---|---|---|---|
| 0 | T+1 | Widgets with the lowest priority: Boss Mods, Script, Experience (today at T) | |
| 1 | T+21 | Auras (`HEALTHBAR_AURAS`) | Auras frame order |
| 2 | T+41 | Castbar container (`HealthbarOverCastbar`) | Castbar frame order |
| 3 | T+61 | Healthbar container incl. name | |
| 4 | T+81 | Castbar container (`CastbarOverHealthbar`) | Castbar frame order |
| 5 | T+101 | Widgets (all others, incl. Resource and Blizzard's widget container) | |
| 6 | T+121 | Auras (`AURAS_HEALTHBAR`) | Auras frame order |
| 7 | T+141 | Unique Icon (custom style icon on top of all other widgets) | |

Which widgets belong to the lowest band is part of the level table, so moving a widget between the two widget bands
is a one-line change. The lowest band starts at T+1, not at T, so no widget shares its level with `tp_frame`.

Highest level: T+160 (T is small, e.g., 3, so far below the limit of 10000). With flattening, the size of the bands
does not affect the order between plates.

### Containers for healthbar and castbar

Healthbar and castbar each get an invisible container frame, a child of `tp_frame`, at the base level of their band.
All their sub-elements are (direct or indirect) children of the container and get their offset once in
`PlateCreated`. A Lua `SetFrameLevel` on a parent moves its children by the same delta (measured for direct children,
see "In-game findings"; grandchildren are checked in step 0), so switching the castbar frame order only sets the
castbar container's level. The healthbar band does not depend on any setting, so its container never moves.
`UpdateStyle` sets no levels anymore.

- Healthbar: `healthbar`, `ThreatGlow` and `textframe` move from `tp_frame` to the container. Nothing in the code
  relies on the healthbar's parent.
- Castbar: `castbar` moves from `tp_frame` to the container. Four places use `castbar:GetParent()` as `tp_frame`
  (`Castbar.lua`, lines 91, 105, 427, 429) and must use a stored reference instead.
- Widgets keep `tp_frame` as their parent: they use `widget_frame:GetParent()` as `tp_frame` in 35 places in 13
  files. Their levels are set from the level table instead, as today.

### Offsets within the bands

Healthbar container (base H):

| Offset | Sub-element | Change compared to today |
|---|---|---|
| H+0 | (container) | new |
| H+1 | Target/Focus Art glow themes; in Headline View: Target/Focus Art for all themes (`NameModeTexture` behind the name) | today HB-2; Headline View today `textframe` + theme offset (D-13) |
| H+2 | `ThreatGlow`, `healthbar.Border` | |
| H+3 | `healthbar` (background, fill, heal absorb textures) | |
| H+4 | `AbsorbStatusBar`, `OvershieldBar` | |
| H+5 | spark holder | |
| H+6 | `EliteBorder`, `healthbar.Highlight` | explicit instead of moved with the bar |
| H+7 | glow slot (`healthbar.GlowFrame`) | new, replaces the Unique Icon highlight on the healthbar |
| H+8 | `textframe`: name, status text, target marker, `NameHighlight` (ARTWORK, below the name) | above absorbs (D-2); `NameHighlight` moved from `tp_frame` (D-3) |
| H+9 | new text frame on the healthbar: `LevelText`, `TargetUnit`, elite and skull icon | moved from `healthbar` itself, above absorbs (D-2) |
| H+10 | Target/Focus Art border themes (default, squarethin, Stripes) | today HB+0 |
| H+11 | Target/Focus Art arrow themes | today HB+6, above the widgets (D-8) |

Castbar container (base C):

| Offset | Sub-element | Change compared to today |
|---|---|---|
| C+0 | (container) | new |
| C+1 | `castbar.Border` | |
| C+2 | `castbar` (background, fill, spark, cast target text, spell icon) | |
| C+3 | `castbar.InterruptBorder` | explicit |
| C+4 | glow slot (`castbar.GlowFrame`) | new, replaces the Unique Icon highlight on the castbar |
| C+5 | `castbar.Overlay` (spell text, cast time, interrupt overlay and shield) | explicit |

Widgets (base W, both widget bands):

| Offset | Sub-element |
|---|---|
| W+0 | widget frame with its icons and textures; Resource/Experience bar borders and backgrounds |
| W+1 | Resource/Experience bars, Masque icon buttons (Class Icon, Unique Icon), Boss Mods icon buttons, Evoker essence buttons |
| W+2 | cooldowns (Boss Mods) |
| W+3 | text frames (Boss Mods time/label, Resource text, combo point cooldowns) |
| W+4 | highlights and glows (Boss Mods highlight, Unique Icon glow on the icon) |

Auras (base A, legacy and Midnight widget):

| Offset | Sub-element |
|---|---|
| A+0 | widget frame, aura grids (legacy) or aura containers (Midnight) |
| A+1 | aura frames / aura buttons with the icon; bar mode: aura frame |
| A+2 | aura `Border`; bar mode: `Statusbar` |
| A+3 | `Cooldown` |
| A+4 | `text_frame` (stacks, time left); bar mode: texts are on the `Statusbar` (A+2) |
| A+5 | `Highlight` (glow) |

Unique Icon (base U): U+0 widget frame and icon texture (with `HighlightBorder` on it), U+1 Masque icon button (with
`HighlightBorder` on it), U+4 glow on the icon.

### Glow slots

The healthbar and the castbar each own a glow slot frame (see offsets above), created in `PlateCreated` and anchored
to their border. The Unique Icon widget starts its glow in the slot of the selected core element instead of anchoring
its own highlight frame to it:

- The glow is shown and hidden together with its core element, so the castbar hooks added for F-2 are no longer
  needed.
- The glow is started without a level offset. Today the "Button" glow type gets +1 on the healthbar
  (`UniqueIconWidget.lua`, `frame_level_offset`) to get above the healthbar from the border's level; in the slot
  (H+7) it would then tie with `textframe` (H+8).
- The widget must stop the glow in the slots whenever it no longer owns it: at the start of `OnUnitAdded` (unit or
  custom style changed), and when the widget frame is hidden or the widget is disabled (`OnHide` of the widget frame,
  `WidgetHandler:DisableWidget`). Otherwise a glow stays on the healthbar or castbar of a recycled plate.

### Implementation steps

Each step keeps the visible order of the previous one (apart from the fixes it contains) and can be tested on its own
with `/tptp frame-levels`. The monitor gets the checks for each step's frames in that step.

0. **Measure in-game first** (Retail, Forever, Mists Classic):
   - Strata of all children of `tp_frame` (D-11), with the `/run` line above.
   - Levels of the Midnight aura buttons relative to their container (Retail, Forever).
   - Whether a Lua `SetFrameLevel` also moves grandchildren (e.g., `healthbar.Border` when the container moves), as only
     direct children were measured.

   If reparented frames are in a different strata, step 8 comes first, as the band order does not apply to them
   otherwise.
1. **Level table and helper.** Add the band and offset table (`Constants.lua`) and one function that returns the
   level of a band or sub-element for a `tp_frame`, taking the castbar and Auras frame order into account. Add the
   helper to the script environment (`Widgets/ScriptWidget.lua`, next to `CreateStatusBar`), so custom scripts can
   place their frames in a band instead of at `tp_frame:GetFrameLevel()`.
2. **Bands for all core elements at once.** Replace the base levels of healthbar (`HB`), castbar (`CB`), all widget
   frames and the Auras widget frame with their band base from the helper, keeping today's offsets of the sub-elements
   relative to them. This must be one step: moving only one core element to its band would put it above or below all
   others. Blizzard's widget container belongs to this step as well (set in `WidgetContainerAcquire` to the widget
   band, D-12): left at T+1, it would fall below the castbar band. Its own widget frames keep their offsets relative to
   it, so measure the highest level inside it (`GetHighestFrameLevel(true)` where available) to make sure it stays
   within the band. Monitor: every core element at its band base.
3. **Healthbar container.** Create the container, move `healthbar`, `ThreatGlow` and `textframe` below it, set all
   offsets in `PlateCreated`, remove the level code from `Healthbar.UpdateStyle`. Add the text frame for level text,
   target unit, elite and skull icon, and the glow slot. Move `NameHighlight` to `textframe`.
4. **Castbar container.** Same for the castbar, including the glow slot; replace the four `castbar:GetParent()` uses
   (`Castbar.lua`, lines 91, 105, 427, 429). The castbar frame order setting then only sets the castbar container's
   level.
5. **Widget sub-elements.** Set cooldowns, text frames and highlights explicitly with the widget offsets, including Boss Mods
   (own text frame like the Auras widget) and Resource. Fix the comment/code conflict in `Addon.CreateCooldown`.
   Set the level of Blizzard's widget container in `WidgetContainerAcquire` to the widget band, analogous to
   Blizzard's own nameplate, where it is directly above the healthbar (D-12). Its own widget frames keep their offsets
   relative to it, so measure the highest level inside it (`GetHighestFrameLevel(true)` where available) to make sure
   it stays within the band.
6. **Auras sub-elements.** Legacy and Midnight widget, both frame orders, with the Auras offsets. Set the Midnight
   aura buttons' levels only if step 0 shows they are not relative to the container.
7. **Target/Focus Art and Unique Icon.** Target/Focus Art: levels from the healthbar offsets, also in Headline View
   (D-13); they stay widgets with `tp_frame` as parent and are set when they are shown, which is enough, as the
   healthbar band never moves. Unique Icon: glow slots instead of its own highlight, without the "Button" level
   offset, and remove the castbar hooks from F-2.
8. **Strata of reparented frames (D-11).** If step 0 shows a different strata, set
   `SetFrameStrata(tp_frame:GetFrameStrata())` after every `SetParent(tp_frame)` (Target/Focus Art, Resource, Combo
   Points, Midnight aura containers).

### Tests

- For every step: `/tptp frame-levels` reports no problems, on Retail, Forever and Mists Classic (stands for all
  Classic clients).
- Visual check with both castbar frame orders and both Auras frame orders, switched at runtime: healthbar with
  absorbs and text, castbar with interrupt shield, Target Art themes (glow, border, arrows), Headline View, Masque on
  and off.
- Unique Icon glows on healthbar, castbar and icon: shown only with their element, gone after the custom style no
  longer applies, after disabling the widget, and on recycled plates.
- Many overlapping plates (city with friendly buffs, dense enemy packs): no element of one plate between elements of
  another.

### Risks

- External addons that use the parent of TP's healthbar or castbar (now the container instead of `tp_frame`) or
  attach frames at a fixed level offset (e.g., via `tp_frame.visual.healthbar` for WeakAuras, `GetAnchor` for
  BigDebuffs).
- Custom scripts that create frames at `tp_frame:GetFrameLevel()` are now below everything; the new helper in the
  script environment is the way to place them correctly.
- More levels per plate are harmless with flattening; without flattening (if it is removed again), the bands only
  separate core elements within a plate, not between plates.
