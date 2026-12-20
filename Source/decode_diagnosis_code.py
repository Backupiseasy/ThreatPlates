"""Decodes a diagnosis code of Threat Plates (in-game: /tptp diagnose code).

Usage: python decode_diagnosis_code.py <code>

The code is the output of LibDeflate:EncodeForPrint(LibDeflate:CompressDeflate(text)), text being parts
separated by ";" (see GetDiagnosisCode in Debug.lua for the format).
"""
import sys
import zlib

# Alphabet of LibDeflate:EncodeForPrint: 6 bits per character, little-endian bit order
ALPHABET = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()"

UNIT_GROUPS = (
    ("Friendly", ("Player", "NPC", "Minion", "Pet", "Guardian", "Totem", "Minus")),
    ("Enemy", ("Player", "NPC", "Minion", "Pet", "Guardian", "Totem", "Minus")),
    ("Neutral", ("NPC", "Minus")),
)

VISIBILITY_CODES = {
    "1": "shown",
    "W": "WoW: parent CVar=0",
    "C": "WoW: own CVar=0",
    "O": "WoW: own CVar=0, but Threat Plates setting is on",
    "X": "WoW: own CVar does not exist",
    "S": "Threat Plates setting is off",
}

HIDE_OPTIONS = {"N": "HideNormal", "B": "HideBoss", "E": "HideElite", "G": "HideGuardian", "T": "HideTapped",
                "F": "HideFriendlyInCombat"}
AUTOMATION_CODES = {"N": "none", "S": "show in combat", "H": "hide in combat"}
OTHER_ADDONS = {"PL": "Plater", "PY": "Platynator", "KN": "Kui_Nameplates", "NP": "NeatPlates", "TP": "TidyPlates",
                "EU": "ElvUI", "BB": "BetterBlizzPlates", "AI": "AdvancedInterfaceOptions"}
PLATE_STATE_CODES = {
    "U": "TP unit differs",
    "R": "unit registered for another frame",
    "F": "TP reaction differs",
    "A": "TP expected, but not active",
    "I": "Blizzard expected, but TP active",
    "B": "Blizzard visible",
    "N": "Blizzard not visible",
    "X": "secret TP unit data",
    "D": "TP GUID differs",
    "V": "TP health differs",
    "M": "TP target/focus/mouseover flag differs",
    "C": "TP castbar for an ended cast",
    "S": "cast without TP castbar",
    "W": "widget of a disabled widget or another unit",
    "P": "TP active without position",
    "T": "TP active with alpha 0",
    "H": "Blizzard's unit frame without TP hook",
    "G": "ignored by TP",
}
LUA_ERROR_CLASSES = {
    "S": "secret value",
    "T": "taint or blocked action",
    "R": "restricted region",
    "C": "call of a missing function",
    "I": "index of a missing table",
    "N": "operation on nil",
    "A": "bad argument",
    "P": "object pool",
    "L": "script ran too long",
    "O": "stack overflow",
    "Z": "other",
}
CHECKS = {
    "E": "Lua errors (errors)",
    "V": "Client and installation (env)",
    "P": "Nameplate state (plates)",
    "W": "Widgets and events (widgets)",
    "K": "CVars (cvars)",
    "Y": "Threat and roles (threat)",
    "R": "Profiles (profile)",
    "F": "Font settings (settings)",
    "C": "Performance (perf)",
}


def decode(code: str) -> str:
    code = "".join(code.split())
    bits = 0
    for index, char in enumerate(code):
        value = ALPHABET.find(char)
        if value < 0:
            raise ValueError(f"invalid character {char!r} in code")
        bits |= value << (6 * index)
    byte_count = len(code) * 6 // 8
    data = (bits & ((1 << (byte_count * 8)) - 1)).to_bytes(byte_count, "little")
    return zlib.decompress(data, -15).decode("utf-8")


def flag(value: str) -> str:
    return {"1": "yes", "0": "no"}.get(value, value)


def describe(text: str) -> list[str]:
    parts = dict(part.split("=", 1) for part in text.split(";") if "=" in part)
    lines = [f"Raw: {text}", ""]

    lines.append(f"Format version: {parts.get('d', '?')}")
    lines.append(f"Threat Plates: {parts.get('tp', '?')}")
    lines.append(f"WoW client: {parts.get('wow', '?')} ({parts.get('x', '?')})")

    if "s" in parts:
        state, _, instance = parts["s"].partition(",")
        lines.append(f"Addon enabled: {flag(state[:1])}, in combat: {flag(state[1:2])}, instance: {instance}")

    if "cv" in parts:
        show, max_distance, script_errors = (parts["cv"].split(",") + ["?", "?"])[:3]
        names = ("nameplateShowAll", "nameplateShowEnemies", "nameplateShowFriendlyPlayers", "nameplateShowFriendlyNpcs")
        lines.append("CVars: " + ", ".join(f"{name}={value}" for name, value in zip(names, show)))
        lines.append(f"       nameplateMaxDistance={max_distance}, scriptErrors={script_errors}")

    if "v" in parts:
        lines.append("Visibility:")
        if parts["v"] == "?":
            lines.append("  settings not loaded")
        else:
            for (reaction, unit_types), codes in zip(UNIT_GROUPS, parts["v"].split(".")):
                for unit_type, value in zip(unit_types, codes):
                    lines.append(f"  {reaction}{unit_type}: {VISIBILITY_CODES.get(value, value)}")

    if "h" in parts:
        hide_options = [HIDE_OPTIONS.get(char, char) for char in parts["h"] if char != "-"]
        lines.append("Hidden by option: " + (", ".join(hide_options) or "none"))

    if "b" in parts:
        lines.append(f"Blizzard's nameplates: friendly={flag(parts['b'][:1])}, enemy={flag(parts['b'][1:2])}")

    if "a" in parts:
        automation = parts["a"]
        lines.append(f"Automation: friendly={AUTOMATION_CODES.get(automation[:1], automation[:1])}, "
                     f"enemy={AUTOMATION_CODES.get(automation[1:2], automation[1:2])}, "
                     f"show friendly in instances={flag(automation[2:3])}, "
                     f"hide friendly in instances={flag(automation[3:4])}")

    if "o" in parts:
        other_addons = [OTHER_ADDONS.get(code, code) for code in parts["o"].split(",") if code != "-"]
        lines.append("Other addons: " + (", ".join(other_addons) or "none"))

    if "n" in parts:
        values = (parts["n"].split(",") + ["?"] * 6)[:6]
        lines.append("Nameplates: {}, TP active: {}, TP visible: {}, Blizzard visible: {}, "
                     "TP not anchored to Blizzard's unit frame: {}, deviating from expected state: {}".format(*values))

    if "p" in parts:
        states = [f"{PLATE_STATE_CODES.get(state[:1], state[:1])}: {state[1:]}"
                  for state in parts["p"].split(",") if state != "-"]
        lines.append("Nameplate deviations/states: " + (", ".join(states) or "none"))

    if "t" in parts:
        lines.append(f"Target exists: {flag(parts['t'][:1])}, target has nameplate: {flag(parts['t'][1:2])}")

    if "e" in parts:
        errors = parts["e"]
        if errors.startswith("b?"):
            description = "caught by !BugGrabber, cannot be counted"
        elif errors.startswith("b"):
            count, _, occurrences = errors[1:].partition("x")
            description = f"caught by !BugGrabber: {count} error(s) of Threat Plates, occurred {occurrences} times"
        elif errors == "s":
            description = "shown by WoW (scriptErrors=1)"
        else:
            description = "not shown"
        lines.append(f"Lua errors: {description}")

    if "ec" in parts:
        if parts["ec"] == "?":
            lines.append("Lua error classes: cannot be classified (no !BugGrabber)")
        else:
            classes = []
            for entry in parts["ec"].split(","):
                if entry == "-":
                    continue
                count, _, occurrences = entry[1:].partition("x")
                classes.append(f"{LUA_ERROR_CLASSES.get(entry[:1], entry[:1])}: {count} error(s), {occurrences} time(s)")
            lines.append("Lua error classes: " + (", ".join(classes) or "none"))

    if "c" in parts:
        checks = []
        for entry in parts["c"].split(","):
            if entry == "-":
                continue
            name = CHECKS.get(entry[:1], entry[:1])
            checks.append(f"{name}: check failed" if entry[1:] == "!" else f"{name}: {entry[1:]} problem(s)")
        lines.append("Checks with problems (details in-game: /tptp diagnose <check>): " + (", ".join(checks) or "none"))

    return lines


def main() -> None:
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    print("\n".join(describe(decode(" ".join(sys.argv[1:])))))


if __name__ == "__main__":
    main()
