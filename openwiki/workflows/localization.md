---
type: workflow
title: Localization pipeline
description: How user-facing text in Threat Plates is localized - L[] usage, the generated enUS.lua, Source/localization_tool.py, the GitHub workflows that sync with CurseForge, the local machine-translation step for German, and the rules for developers.
tags: [localization, curseforge, translations, github-actions, python, enus]
sources:
  - id: openwiki-source-2a0324af3c7c060ac88fc5fa
    resource: repo://.github/workflows/check_localization.yml
  - id: openwiki-source-2fbd01a0cc3409fac44f3ba8
    resource: repo://.github/workflows/publish_localization_to_curseforge.yml
  - id: openwiki-source-92110222dd71350d7d24202f
    resource: repo://.github/workflows/sync_localization_translations.yml
  - id: openwiki-source-4cfab5238eb54f18483ded92
    resource: repo://Init.lua
  - id: openwiki-source-d8fa7ef255102fa907b229b6
    resource: repo://Source/localization_tool.py
generated: { by: "claude-code", at: "2026-11-01T21:40:35.765Z" }
verified:
  - by: openwiki/0.7.2
    at: 2026-11-01T21:40:35.765Z
---

# Localization pipeline

## In the code

- All user-facing text is wrapped as `L["..."]` with `local L = Addon.L`. `Addon.L` is
  `LibStub("AceLocale-3.0"):GetLocale("TidyPlatesThreat")` (`Init.lua`).
- `Locales/*.lua` hold the tables; only locales loaded in `Locales/Locales.xml` are active (some files exist but
  are commented out there for translation quality reasons).
- `enUS` is registered as the silent default locale, so a key missing from a locale (or from `enUS.lua` itself)
  shows the key text in-game instead of an error.
- Keys that are built dynamically (`L[expr]`) must have their possible values listed in
  `Source/LocalizationSpecialPhraseKeys.lua`, which also documents key/value overrides
  (e.g. `L["Minuss"] = "Minors"`).
- **Never edit `Locales/*.lua` by hand** when adding, changing or removing a string - neither `enUS.lua` nor
  translations. The pipeline does it; manual edits only cause merge conflicts with the sync pull request.
- **Debug output is not localized.** Everything reachable only through `ChatCommandDebug` (`/tptp` debug
  commands, `/tptp version`) uses plain English literals.

Runtime text helpers (fonts per locale, number abbreviation, transliteration) live in `Modules/Localization.lua`
and are described in [Modules](../rendering/modules.md#localization-moduleslocalizationlua).

## `Source/localization_tool.py`

An AST-based tool (Python, `luaparser`) that replaced an older regex-based Lua/shell setup. Subcommands:

| Command | Does |
| --- | --- |
| `extract` | scan all addon `.lua` files for `L[...]` keys (plus the special-keys registry); warns about undocumented dynamic keys |
| `check` | fail if code uses keys missing from `enUS.lua`; print per-locale completeness (human-reviewed vs. machine-translated). A key counts as missing if it has no entry or CurseForge's `--[[Translation missing --]]` comment, not because its value equals the key: that can be an intentional loanword ("Buffs", "Tank") |
| `generate-enus [--prune]` | regenerate `Locales/enUS.lua` from the scan; `--prune` drops keys no longer used |
| `upload --token` | upload enUS phrases to CurseForge (phrases no longer present are deleted there) |
| `pull --token [--locale]` | download translations for enabled locales without losing existing local ones (`preserve_existing_translations`) |
| `push-translation --locale deDE --token` | upload only entries still marked `--[[Machine translation --]]` |

Tests: `Source/test_localization_tool.py` (pytest) - the only automated tests in the repository.

## Flow

```text
new L["..."] in code
        |
        v
[automatic] sync_localization_translations.yml   (push to main/release/*, weekly, or manual)
        |  extract -> generate-enus --prune -> pull -> open/update pull request
        v
"Update localization files from CurseForge" pull request
        |
        +- [automatic] check_localization.yml posts a sticky comment
        +- [manual, only if deDE has new gaps] run Source/mt_translate_prompt.md locally
        +- [manual] review the diff and merge
                |
                v  (once the change reaches main)
[automatic] publish_localization_to_curseforge.yml   (push to main touching Locales/enUS.lua)
        |  extract -> upload -> pull --locale deDE -> push-translation
        v
CurseForge updated (new enUS phrases and machine-translated deDE)
```

1. **Sync** (`.github/workflows/sync_localization_translations.yml`; on push to `main` or `release/*` with Lua or
   locale changes, weekly on Monday, or manually): `extract` -> `generate-enus --prune` -> `pull`, then opens or
   updates the pull request "Update localization files from CurseForge" on `localization-sync-<branch>`. This
   workflow never writes to CurseForge.
   - The weekly run catches translation edits on CurseForge without a code change.
   - `hotfix/*` is no trigger on purpose: each hotfix branch used to get its own sync pull request with the same diff
     as the release one. A hotfix's new strings are picked up once it is merged forward.
   - `--prune` drops enUS keys the scan no longer finds. This is safe, as every dynamic `L[expr]` is expected to have
     its keys in `Source/LocalizationSpecialPhraseKeys.lua`, see the docstring of `cmd_generate_enus`.
   - `pull` never regresses or drops a local translation. For `--[[Translation missing --]]` from CurseForge the
     local translation and its machine marker stay. A key CurseForge does not know yet, because `upload` has not run,
     is carried over unchanged. If CurseForge returns exactly the text of a machine-marked entry, which only echoes an
     earlier `push-translation`, the marker stays too.
   - Checkout and pull request use a personal access token (`PAT_TOKEN`). A pull request opened with the default
     `GITHUB_TOKEN` is attributed to `github-actions[bot]`, and GitHub then requires a maintainer to click "Approve and
     run workflows" before checks run on it, as for a first-time contributor's fork.
2. **Check** (`.github/workflows/check_localization.yml`; every push and pull request with Lua/locale changes):
   runs `check`, fails on missing enUS keys, and posts a sticky pull request comment with the completeness table, e.g.
   `deDE : 928/1016 (91.3%) human-reviewed, +37 machine-translated pending review (95.0% total)  51 missing`. It
   decides whether step 3 is needed. A key used in code but missing from `enUS.lua` should not happen after step 1.
3. **German machine translation** (manual, local): if the comment lists new deDE gaps, run
   `Source/mt_translate_prompt.md` with an AI coding assistant on the sync branch. It skips false positives,
   keys of removed features and NPC/unit names used for matching (a wrong official name silently breaks the match),
   follows the established German terminology, checks all machine-marked entries against the human-reviewed ones,
   marks new entries with `--[[Machine translation --]]`, shows the diff with an English-German table and waits for
   confirmation before pushing to the same branch, which adds a commit to the existing pull request. A correction of
   an entry already on CurseForge must be uploaded with `push-translation` before the next `pull`, otherwise the old
   text returns; see "Correcting a machine translation" in the prompt file. Deliberately not in CI: no AI-provider API
   key is stored in the repository, the step runs in the maintainer's own assistant session.
4. **Merge** the sync pull request after a normal review. Prefer a squash merge; a merge commit works as well. The
   workflow's self-skip guard (`!contains(github.event.head_commit.message, 'Update localization files from
   CurseForge')`) keeps a merge from opening a duplicate pull request, and both keep the title in the commit message.
   With a rebase merge the last commit may have another message, and the workflow re-runs, harmless but useless.
5. **Publish** (`.github/workflows/publish_localization_to_curseforge.yml`; push to `main` touching
   `Locales/enUS.lua`, directly or by a later `release/*` merge). The only step that writes to CurseForge:
   - `extract`: fresh scan of `main`.
   - `upload`: new and changed enUS phrases (`DeletePhrase`: a phrase no longer present is removed, e.g. after a
     wording fix).
   - `pull --locale deDE`: refreshes the runner's `deDE.lua` (not committed), so that only keys still pending are
     pushed. This narrows the window where a community translation could be overwritten.
   - `push-translation --locale deDE`: uploads only entries still marked `--[[Machine translation --]]` (`DoNothing`:
     never deletes a community translation outside this set).

   A sync pull request that only changes `deDE.lua` does not trigger this workflow, so its machine translations reach
   CurseForge with the next change of `enUS.lua`. Until then `pull` keeps the local text and marker when CurseForge only
   has the placeholder. There is no manual trigger; `push-translation` can also be run locally.

When a translator edits a machine-translated key on CurseForge, the next `pull` replaces the line without the
marker, so the key counts as human-reviewed without any bookkeeping. A key whose text on CurseForge is still exactly
the machine translation keeps its marker, as that is no review. To accept such a translation unchanged, remove its
marker line by hand - `pull` never adds markers.

## Consequence for developers

After adding a new `L["..."]` string on a feature branch, `check_localization.yml` fails on that branch and on
`develop` with "key(s) used in code but missing from Locales/enUS.lua" until a sync pull request for `main` or a
`release/*` branch is merged. That is expected; do not fix it by editing `enUS.lua`.

## Manual housekeeping

- **Stale sync pull requests.** A `localization-sync-<branch>` pull request only updates for pushes to the same branch,
  so one of an abandoned branch stays open forever. Check periodically with
  `gh pr list --search "Update localization files from CurseForge" --state open`. Before merging an old one, check
  whether its new strings were translated on another branch in the meantime: an old pull would overwrite the proper
  translation with CurseForge's placeholder from before it existed.
- **Branch cleanup.** `delete_branch_on_merge` is enabled for the repository, so GitHub deletes a
  `localization-sync-*` branch once its pull request is merged. This does not apply to pull requests closed without
  merging.
- **Branches can run different versions of this tooling.** CurseForge's phrases are shared by the whole project, but
  each branch's `Locales/*.lua` and `Source/localization_tool.py` are independent until merged. A branch with an older
  workflow, one with its own unconditional `upload`, can upload a phrase that another branch also contains. CurseForge
  then reports it to that branch's `pull`, although it never uploaded it. The preserve logic handles this, but only on
  branches that have it, so verify an unexpected `pull` diff rather than trusting it.

Related: [Development workflow](development.md), [Release and packaging](release-packaging.md).
