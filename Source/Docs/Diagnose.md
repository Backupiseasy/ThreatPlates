# In-game diagnosis: `/tptp diagnose`

Background for the diagnosis in `Debug.lua` (section "/tptp diagnose") and its decoder
`Source/decode_diagnosis_code.py`.

The diagnosis collects the information needed for bug reports and checks the addon's state for classes of
errors that were reported on GitHub in the past and can still occur with the current code. It is available
in released versions (not only with `Addon.DEBUG`), its output is plain English and not localized (see
"Localization" in `CLAUDE.md`).

## Commands

| Command | Output |
| --- | --- |
| `/tptp diagnose` | Version, general state, visibility settings, one line per nameplate, Lua errors, and a summary of all checks (OK or number of problems) |
| `/tptp diagnose code` | Everything as one compressed line in a dialog to copy (see "Diagnosis code") |
| `/tptp diagnose all` | Like `/tptp diagnose`, plus the details of all checks |
| `/tptp diagnose <check>` | Version and the details of one check: `errors`, `env`, `plates`, `widgets`, `cvars`, `threat`, `profile`, `settings`, `perf` |
| `/tptp diagnose window [all \| <check>]` | Same output as without `window`, but in a window to copy it instead of in the chat |

Any other argument prints the usage.

The window (`ShowDiagnosisWindow`) allows selecting text with the mouse to copy it; the text cannot be changed. All
output functions of the diagnosis use `PrintLine`/`PrintWarning`, which write to the chat or, while `OutputLines` is
set, collect the lines for the window (without color codes, warnings start with `WARNING:`).
Do not call `Addon.Logging` directly in the diagnosis, or the line is missing in the window.

## How it works

### Nameplate list (part of `/tptp diagnose`)

Every nameplate returned by `C_NamePlate.GetNamePlates()` (the target first, marked `*`) gets one line with
its unit, Threat Plates' state (active, unit, reaction, style, visibility, alpha, anchoring) and the state of
Blizzard's unit frame. `GetPlateDeviations(plate)` compares this with the state expected from the unit and the
settings; plates with deviations are marked `!` and list them. Plates of units that Threat Plates leaves to
Blizzard (`Addon.IgnoreUnitForThreatPlates`) are marked "ignored by TP".

Deviations (codes are used in part `p` of the diagnosis code):

| Code | Deviation | Typical cause | Issues |
| --- | --- | --- | --- |
| U | TP unit differs from the plate's unit | missed `NAME_PLATE_UNIT_ADDED`/`REMOVED` | [GH-731] |
| R | Unit registered (`PlatesByUnit`) for another frame | stale registry | |
| F | TP reaction differs from the unit's reaction | missed `UNIT_FACTION` | [GH-669] |
| A | Threat Plates expected, but not active | visibility not updated | [GH-653, GH-583] |
| I | Blizzard expected, but Threat Plates active | visibility not updated | |
| B | Blizzard's plate visible although TP is expected | double plates | [GH-516, GH-671] |
| N | Blizzard's plate not visible although expected | missing plates | |
| X | Secret value in a unit field used in Lua logic | Midnight/Forever restriction not guarded | [GH-641, GH-724, GH-744] |
| D | TP GUID belongs to another unit | plate reassigned without `REMOVED` | [GH-731, Comment #8228] |
| V | TP health differs from `UnitHealth` | missed `UNIT_HEALTH` | [GH-290, GH-758] |
| M | `isTarget`/`IsFocus`/`isMouseover`/`IsSoft*Target` differs | missed target/focus/mouseover change | [GH-421, GH-535, GH-554] |
| C | TP castbar state for a cast that has ended | missed `UNIT_SPELLCAST_STOP` | [GH-599] |
| S | Unit casts, but TP has no cast state | missed cast start | [GH-603, GH-604] |
| W | Active widget frame of a disabled widget or of another unit | widget lifecycle | [GH-674] |
| P | TP active, but its frame has no position (not drawn) | anchor to a released unit frame | 13.3.0 regression |
| T | TP active with alpha 0 | transparency | |
| H | Blizzard's unit frame without TP hook | pooled unit frame not initialized | |
| G | Ignored by TP (state, not a deviation) | | |

X, D, V, M, C, S and W are only checked for active plates whose TP unit is the plate's unit
(`AddUnitDataDeviations`). Values that are secret are never compared (`DiffersAndComparable`), so a secret GUID or
health is not reported. C/S are only checked if castbars are enabled and the plate is shown, as `OnStartCasting`
does not update hidden plates; trade skill casts are ignored like in `OnStartCasting`.

### Checks

Each check is an entry in `DIAGNOSE_CHECKS` (`Key` = argument, `Code` = letter in the diagnosis code). A check
gets a result object and the profile and adds:

- `result:Finding(text)`: a problem, counted in the summary and the diagnosis code, printed as warning;
- `result:Info(text)`: context, printed as is.

`RunCheck` runs a check with `pcall`, so a check that fails on unexpected data is reported as "check failed" and
does not stop the others. Checks marked `NeedsSettings` are skipped if `Addon.db` is not loaded. The checks only
read state; the only side effect is that `Addon.Threat.GetOffTankUnits()` rebuilds a dirty off-tank cache (as it
does in normal operation).

All checks follow the secret-value rules of `CLAUDE.md`: values are tested with `Addon.IsSecretValue` before
comparisons, unit comparisons use `Addon.UnitIsUnit`, and secret values are printed as "secret" instead of being
formatted.

## What the checks test

### `errors` - Lua errors (E)

Reads the errors of the current session from !BugGrabber whose message or stack contains Threat Plates' folder
name (including taint messages of Blizzard code "tainted by 'TidyPlates_ThreatPlates'") and classifies them by
their message (`LUA_ERROR_CLASSES`, first match wins, patterns on the lower-case message). Each class is a finding
with the number of different errors, their occurrences, the locations in Threat Plates' code (file:line) and an
example message.

| Class | Name | Message patterns | Issues |
| --- | --- | --- | --- |
| S | Secret value | `secret` | [GH-641, GH-644, GH-664, GH-677, GH-704, GH-723, GH-724, GH-729, GH-744] |
| T | Taint or blocked action | `ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN`, `protected function`, `tainted by` | [GH-597] |
| R | Restricted region | `restricted region` | [GH-275] |
| C | Call of a missing function | `attempt to call ... (a nil value)` | [GH-524, GH-544, GH-638, GH-679, GH-682, GH-753] |
| I | Index of a missing table | `attempt to index ... (a nil value)` | [GH-660, GH-663, GH-668, GH-674, GH-703] |
| N | Operation on nil | compare/arithmetic/concatenate with nil, `table index is nil` | [GH-345, GH-497, GH-536, GH-698, GH-711] |
| A | Bad argument | `bad argument`, `Usage:` | [GH-454, GH-555, GH-654, GH-683, GH-701] |
| P | Object pool | `release object`, `release inactive object`, `this pool` | [GH-579, GH-719] |
| L | Script ran too long | `script ran too long` | [GH-490] |
| O | Stack overflow | `stack overflow` | [GH-514] |
| Z | Other | | |

Without !BugGrabber, errors cannot be read; without it and with `scriptErrors=0`, they are not shown at all, which
is a finding.

### `env` - Client and installation (V)

- Exactly one client flag (`IS_MAINLINE`, `IS_FOREVER`, `IS_CLASSIC`, `IS_TBC_CLASSIC`, `IS_WRATH_CLASSIC`,
  `IS_CATA_CLASSIC`, `IS_MISTS_CLASSIC`) must be set. A client that changed its project id broke the detection
  before [GH-753].
- Threat Plates loaded although out of date for the client (`GetAddOnInfo` reason `INTERFACE_VERSION`): wrong
  version for the client [GH-717].
- Settings loaded.
- WoW APIs Threat Plates needs (`DIAGNOSE_REQUIRED_APIS`): patches removed or moved APIs before, which caused Lua
  errors at login (`GetSpellInfo` [GH-524, GH-544], `LoadAddOn` [GH-549, GH-638], `GetSpecialization` [GH-518]).
  An entry lists alternative names (one must exist) and optionally the clients it is needed on (`Mists`,
  `BeforeMists`, `MidnightAPI`). The list is maintained by hand: add APIs there that are called without fallback.
- Information: expansion level, Midnight API surface, versions of the libraries.

### `plates` - Nameplate state (P)

- Every nameplate with deviations (see above) is a finding.
- `PlatesByUnit`: entries for frames that are inactive or show another unit.
- `PlatesByGUID`: entries for plates that show another unit (see the 13.3.13 fix for scripts getting the wrong
  plate).
- `PlatesByMetaUnit` (target, focus, mouseover, soft targets): a reference to a plate of another unit, or no
  reference to the meta unit's active plate (not checked for mouseover, as the mouse is usually over the chat when
  typing the command) [Comment #8666].
- Target and focus highlights (TargetArt widget) shown on a plate that is not the (soft) target/focus or not
  active [GH-421, GH-535, GH-554].
- Active widget frames on inactive plates.
- Information about the target: reaction, attackability, selection color and type, player control, pet and PvP
  flags, and Threat Plates' unit data of its nameplate (all fields that are not tables, secret values as "secret").

### `widgets` - Widgets and events (W)

- Widget enabled state in `WidgetHandler` differs from its `IsEnabled()`: a settings change was not applied
  (symptom "works only after opening the options" [GH-685, GH-737]).
- Disabled widget still subscribed to events: it is called with frames that were torn down [GH-674].
- Subscription with handler `true`, but the subscriber has no method with the event's name ("attempt to call
  field '?'" in `EventService.Publish` [GH-614, GH-679]).
- Subscribed events that are not registered at WoW (never received).

Information: enabled widgets and the events each of them is subscribed to.

Uses `EventService.ForEachSubscription(func)`, which iterates over all subscriptions including unit events.

### `cvars` - CVars (K)

- Transparency for occluded units enabled, but CVars prevent detecting occluded units
  (`CVars.InvalidCVarsForOcclusionDetection`) [GH-665, GH-702, GH-721].
- Cached occlusion state (`Addon.Transparency.OcclusionDetectionIsEnabled()`) differs from setting and CVars:
  CVars only have their saved values with `VARIABLES_LOADED`, after Threat Plates read its settings [GH-780].
- Cached soft target icon settings of the TargetArt widget differ from their CVars (same cause).
- Information: CVar values relevant for occlusion, CVars changed by Threat Plates (`CVarsBackup`, with the value
  before).

### `threat` - Threat and roles (Y)

- From Mists on: the cached role (`Addon.PlayerRole`) differs from the role of the current specialization
  (automatic detection) or the role set for it (manual).
- Off-tank cache: number of cached tanks differs from the tanks of the group (main tank or role TANK, as in
  `RebuildOffTankCache`) [GH-796].
- In combat: the stored threat level of hostile NPC plates differs from the level
  expected from `UnitThreatSituation` and the off-tanks (as in `UpdateThreatStatus`) [GH-589, GH-617, GH-707].
  A stored `OFFTANK` is accepted where guardians can be off-tanks (detected by the mob's target, which the
  diagnosis does not replicate).
- Information: threat settings, role, roles set for the specializations (manual role detection), off-tank and
  pet units, and for the target `UnitDetailedThreatSituation` of the player and pet, combat state, threat level,
  whether threat feedback is shown, threat style and threat color. `aggro` lists the player, group members and pets
  with `UnitThreatSituation(<unit>, <target>) >= 2`, group members with their tank assignment. In combat also the
  number of nameplates whose threat level was compared or skipped, as "No problems found" means nothing if none was
  compared.

### `profile` - Profiles (R)

With spec profiles (LibDualSpec) enabled, the active profile must be the profile of the current specialization
[GH-685].

### `settings` - Font settings (F)

Checks every font table (a table with `Typeface`) in the profile, including the defaults (AceDB only stores changed
values, so the keys of `Addon.db.defaults.profile` are traversed as well):

- font not available in LibSharedMedia (e.g., from a disabled SharedMedia addon), the default font is used;
- invalid size, font flags (only `OUTLINE`, `THICKOUTLINE`, `MONOCHROME`, comma separated, empty allowed;
  `NONE` caused [GH-684]) or alignment (`SetJustifyV` with an invalid value [GH-512, GH-522]).

### `perf` - Performance (C)

Uses WoW's addon profiler (`C_AddOnProfiler`, if available): average time per frame (recent, session, encounter),
peak, share of all addons and the number of frames over 5/10/50 ms. Frames in which Threat Plates took more than
100 ms are a finding (stuttering [GH-435, GH-490, GH-607]).

## Diagnosis code

`/tptp diagnose code` compresses all information into one line (`LibDeflate:CompressDeflate` +
`EncodeForPrint`), which users copy into bug reports. Decode it with:

```
python Source/decode_diagnosis_code.py <code>
```

The format (parts separated by `;`) is documented above `GetDiagnosisCode` in `Debug.lua`. Format version 2
(`d=2`) added:

- `ec=<class><different errors>x<occurrences>,...`: Lua errors per class (`-` none, `?` cannot be classified);
- `c=<check code><problems>,...`: checks with problems (`-` none, `<code>!` check failed);
- the deviation codes X, D, V, M, C, S, W in part `p`.

When adding codes, update `PLATE_STATE_CODES`, `LUA_ERROR_CLASSES` or `DIAGNOSE_CHECKS` and the tables in the
decoder together.

## Classification of past bug reports

All 229 bug reports on GitHub (label `bug` and unlabeled bug reports) were classified (2026-12). Classes that the
diagnosis covers:

| Class | Issues (examples) | Covered by |
| --- | --- | --- |
| Secret values (Midnight, WoW Forever) | 641, 644, 664, 677, 704, 723, 724, 744 | `errors` (S), deviation X |
| Removed or moved WoW APIs | 518, 524, 544, 549, 633, 638, 753 | `env`, `errors` (C) |
| Client detection, wrong version | 717, 753, 510 | `env` |
| Stale unit data after nameplate recycling | 731, 653, 583, 402 | deviations U, R, D, V, F, `plates` |
| Stale target/focus/mouseover references and highlights | 421, 535, 554, 422, 443 | deviation M, `plates` |
| Castbar state | 599, 603, 604 | deviations C, S |
| Widget and event lifecycle | 674, 679, 614, 660 | `widgets`, deviation W |
| Settings only applied after opening the options | 780, 685, 737 | `cvars`, `profile`, `widgets` |
| CVars preventing occlusion transparency | 665, 702, 721 | `cvars` |
| Wrong threat/off-tank color | 589, 617, 707, 796, 575 | `threat` |
| Invalid font settings | 464, 512, 522, 683, 684, 703 | `settings` |
| Taint and blocked actions | 597 | `errors` (T) |
| Stuttering, CPU spikes | 435, 490, 607 | `perf` |
| Missing or double nameplates | 516, 671, 32, 376 | visibility section, deviations A, I, B, N |

Not covered, as they can no longer occur or cannot be detected from a snapshot of the state:

- SavedVariables not loaded on WoW Forever: fixed by Blizzard.
- Code that no longer exists: personal nameplate (462, 523, 492), LibDogTag (264, 267), TidyPlates internals
  (`TidyPlatesCore.lua`, `Functions/*.lua`: 252, 423, 457, 490), Ace name conflict with TidyPlates (40), boss unit
  tokens in `GetNamePlateForUnit` (654, prevented by `ALLOWED_FOR_GET_NAMEPLATE`). Analogous errors in the current
  code end up in the Lua error classes.
- Aura filters and spell data (dispellable auras 800, 658, 452; crowd control lists 606, 499, 508): deterministic
  logic or data problems, reproduce them directly.
- Visual problems without a state deviation: frame levels (637, 93, 22), aliasing (216, 404), scaling (636).
- Arena widget (486, 487, 700): needs an arena; no check.

## Limitations

- Events arrive between frames, so a state can deviate briefly (e.g., M for mouseover, C/S at the end of a cast,
  threat levels). Run the command again if a single deviation looks implausible.
- `Addon.UnitIsUnit` returns `false` for secret results, so a secret comparison can be reported as M.
- Threat levels are only checked in combat.

## Relation to the debug commands of `/tptp`

`ChatCommandDebug` (`Commands.lua`, only with `Addon.DEBUG`) contains developer tools. The diagnosis replaced
these debug commands (removed 2026-12), which printed raw values without secret-value guards and could throw on
clients with Midnight's API surface:

| Removed command | Replaced by |
| --- | --- |
| `version` | Start of every `/tptp diagnose` output |
| `guid` | Deviation D (NPC IDs from GUIDs are disabled on clients with Midnight's API) |
| `unit`, `reaction` | Target information of `/tptp diagnose plates` |
| `threat` | Target information of `/tptp diagnose threat` |
| `debug WidgetHandler` | Events per widget in `/tptp diagnose widgets` |

Still debug commands, as they are tools for development, not diagnosis: `searchdb`, `cache`, `custom-styles`,
`cleanup-custom-styles`, `version-history`, `restrictions`, `test`, `debug <widget>`, `debug Color`,
`debug EventService` (complete list of subscriptions), `role` (also fills missing entries of `db.char.spec`, a
repair that belongs in a migration), and `auras` (temporary; could become an `auras` check with the auras of the
target and the filter tokens).

The user commands (`profile`, `legacy-custom-styles`, `toggle-scripting`, `clickable-area`, `/tptpdps`,
`/tptptank`, `/tptptoggle`, `/tptpverbose`) change settings or show helpers and are not affected.
