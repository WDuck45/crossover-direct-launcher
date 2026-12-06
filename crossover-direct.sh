#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# CrossOver Direct Launcher - Helper Script
# ==============================================================================
# Launches a Windows .exe directly using CrossOver's wineloader (or a custom
# Wine / Game Porting Toolkit binary) with per-.exe WINEPREFIX bottle mapping
# and logging to ~/Library/Logs/crossover-direct.log.
#
# Usage:
#   ./crossover-direct.sh [--detach] [--dry-run] /path/to/program.exe [args...]
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Wine / CrossOver / Game Porting Toolkit Binary Path
# ------------------------------------------------------------------------------
# Default: CrossOver's bundled wineloader.
# Override by exporting WINELOADER in your shell or editing the default below.
#
# Examples for other setups:
#   CrossOver wineloader (default):
#     WINELOADER="/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/CrossOver-Hosted Application/wineloader"
#   CrossOver wine64 wrapper:
#     WINELOADER="/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/bin/wine"
#   Apple Game Porting Toolkit (Homebrew):
#     WINELOADER="/opt/homebrew/bin/gameportingtoolkit"
#   Homebrew / WineHQ wine:
#     WINELOADER="/opt/homebrew/bin/wine64"
DEFAULT_WINELOADER="/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/CrossOver-Hosted Application/wineloader"
WINELOADER="${WINELOADER:-$DEFAULT_WINELOADER}"

# ------------------------------------------------------------------------------
# 2. Bottles & Config Paths
# ------------------------------------------------------------------------------
# Base directory containing CrossOver bottles (each subfolder is a WINEPREFIX).
BOTTLES_DIR="${BOTTLES_DIR:-$HOME/Library/Application Support/CrossOver/Bottles}"

# Fallback bottle name (or full WINEPREFIX path) if no .exe mapping matches.
DEFAULT_BOTTLE="${DEFAULT_BOTTLE:-Default}"

# Config file mapping .exe names/paths to bottles (.json or key=value .conf/.txt).
CONFIG_FILE="${CROSSOVER_DIRECT_CONFIG:-/Users/macos/crossover-bottles.json}"

# Log file for launcher metadata and wineloader stdout/stderr.
LOG_FILE="${CROSSOVER_DIRECT_LOG:-$HOME/Library/Logs/crossover-direct.log}"

# ------------------------------------------------------------------------------
# 3. Wine / CrossOver / GPTK Environment Variables
# ------------------------------------------------------------------------------
# Uncomment or customize any environment variables needed for your setup.
# Note: Per-exe "env" entries in crossover-bottles.json override these defaults.

# Reduce noisy Wine debug channels (or set e.g. "+loaddll,+seh" when debugging):
export WINEDEBUG="${WINEDEBUG:--all}"

# CrossOver / Wine synchronization & Rosetta options (uncomment if needed):
# export WINEESYNC="${WINEESYNC:-1}"
# export WINEMSYNC="${WINEMSYNC:-1}"
# export ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}"

# Metal / D3DMetal / DXMT / MoltenVK options (uncomment if needed):
# export MTL_HUD_ENABLED="${MTL_HUD_ENABLED:-1}"
# export D3DM_SUPPORT_DXR="${D3DM_SUPPORT_DXR:-1}"
# export MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS="${MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS:-0}"

# Optional: Add CrossOver/GPTK library paths if launching a standalone GPTK binary:
# export DYLD_FALLBACK_LIBRARY_PATH="/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/lib64:/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/lib:${DYLD_FALLBACK_LIBRARY_PATH:-}"

# ------------------------------------------------------------------------------
# Argument Parsing
# ------------------------------------------------------------------------------
DETACH=0
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --detach)
      DETACH=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      echo "Usage: $(basename "$0") [--detach] [--dry-run] <path/to/app.exe> [exe args...]"
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "Error: Unknown option: $1" >&2
      exit 2
      ;;
    *)
      break
      ;;
  esac
done

if [[ $# -lt 1 ]]; then
  echo "Error: Missing .exe path argument." >&2
  echo "Usage: $(basename "$0") [--detach] [--dry-run] <path/to/app.exe> [exe args...]" >&2
  exit 2
fi

RAW_EXE_PATH="$1"
shift
CLI_ARGS=("$@")

mkdir -p "$(dirname "$LOG_FILE")"

log_line() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE"
}

fail() {
  local msg="$1"
  log_line "ERROR: $msg"
  echo "Error: $msg" >&2
  exit 1
}

# Resolve absolute path of the target .exe
if [[ ! -f "$RAW_EXE_PATH" ]]; then
  fail "Executable file not found: $RAW_EXE_PATH"
fi

EXE_DIR="$(cd "$(dirname "$RAW_EXE_PATH")" && pwd)"
EXE_NAME="$(basename "$RAW_EXE_PATH")"
EXE_PATH="$EXE_DIR/$EXE_NAME"

if [[ ! -x "$WINELOADER" ]]; then
  fail "Wine/GPTK binary is missing or not executable: $WINELOADER"
fi

# ------------------------------------------------------------------------------
# Config Resolution (JSON or key=value text config)
# ------------------------------------------------------------------------------
# Resolves:
#   WINEPREFIX (bottle path)
#   EXTRA_ENV_EXPORTS (shell-quoted export lines from config)
#   CONFIG_ARGS (NUL-delimited or line-delimited args from config)
resolve_config() {
  /usr/bin/python3 - "$CONFIG_FILE" "$EXE_PATH" "$EXE_NAME" "$BOTTLES_DIR" "$DEFAULT_BOTTLE" <<'PYEOF'
import json
import os
import shlex
import sys

config_path, exe_path, exe_name, default_bottles_dir, default_bottle = sys.argv[1:6]

def expand_path(p: str) -> str:
    return os.path.expanduser(os.path.expandvars(p))

def resolve_bottle_path(entry: str, bottles_dir: str) -> str:
    expanded = expand_path(entry)
    if os.path.isabs(expanded):
        return expanded
    return os.path.join(expand_path(bottles_dir), expanded)

bottles_dir = default_bottles_dir
chosen = default_bottle
extra_env = {}
extra_args = []
matched_rule = "default"

if os.path.isfile(config_path):
    _, ext = os.path.splitext(config_path.lower())
    if ext == ".json":
        with open(config_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data.get("bottles_dir"), str) and data["bottles_dir"].strip():
            bottles_dir = data["bottles_dir"].strip()
        if isinstance(data.get("default_bottle"), str) and data["default_bottle"].strip():
            chosen = data["default_bottle"].strip()

        mappings = data.get("mappings") or {}
        if isinstance(mappings, dict):
            # Lookup priority:
            # 1. Exact full path (with ~/$VARS expanded)
            # 2. Case-insensitive full path
            # 3. Exact .exe filename
            # 4. Case-insensitive .exe filename
            expanded_map = {expand_path(str(k)): (str(k), v) for k, v in mappings.items()}
            lower_map = {k.lower(): pair for k, pair in expanded_map.items()}
            match_pair = None
            if exe_path in expanded_map:
                match_pair = expanded_map[exe_path]
            elif exe_path.lower() in lower_map:
                match_pair = lower_map[exe_path.lower()]
            elif exe_name in expanded_map:
                match_pair = expanded_map[exe_name]
            elif exe_name.lower() in lower_map:
                match_pair = lower_map[exe_name.lower()]

            if match_pair is not None:
                matched_rule, val = match_pair
                if isinstance(val, str) and val.strip():
                    chosen = val.strip()
                elif isinstance(val, dict):
                    if isinstance(val.get("bottle"), str) and val["bottle"].strip():
                        chosen = val["bottle"].strip()
                    if isinstance(val.get("env"), dict):
                        extra_env = {str(k): str(v) for k, v in val["env"].items()}
                    if isinstance(val.get("args"), list):
                        extra_args = [str(a) for a in val["args"]]
    else:
        # Simple key=value text config fallback (lines: exe_name_or_path=bottle)
        entries = []
        with open(config_path, "r", encoding="utf-8") as f:
            for raw in f:
                line = raw.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                k, v = k.strip(), v.strip()
                if k == "DEFAULT_BOTTLE":
                    chosen = v
                elif k == "BOTTLES_DIR":
                    bottles_dir = v
                else:
                    entries.append((k, v))
        for k, v in entries:
            if k == exe_path or k.lower() == exe_path.lower() or k == exe_name or k.lower() == exe_name.lower():
                chosen = v
                matched_rule = k
                break

wineprefix = resolve_bottle_path(chosen, bottles_dir)
print(f"RESOLVED_WINEPREFIX={shlex.quote(wineprefix)}")
print(f"MATCHED_RULE={shlex.quote(matched_rule)}")
for k, v in extra_env.items():
    print(f"export {k}={shlex.quote(v)}")
if extra_args:
    args_joined = " ".join(shlex.quote(a) for a in extra_args)
    print(f"CONFIG_ARGS=({args_joined})")
else:
    print("CONFIG_ARGS=()")
PYEOF
}

if [[ -f "$CONFIG_FILE" ]]; then
  RESOLVED_EXPORTS="$(resolve_config)" || fail "Failed to parse config file: $CONFIG_FILE"
  eval "$RESOLVED_EXPORTS"
else
  RESOLVED_WINEPREFIX="$BOTTLES_DIR/$DEFAULT_BOTTLE"
  MATCHED_RULE="default (no config file at $CONFIG_FILE)"
  CONFIG_ARGS=()
fi

# Allow explicit WINEPREFIX passed by caller to take precedence;
# otherwise use the bottle resolved from config.
if [[ -n "${WINEPREFIX:-}" ]]; then
  MATCHED_RULE="caller WINEPREFIX override"
fi
export WINEPREFIX="${WINEPREFIX:-$RESOLVED_WINEPREFIX}"

# Export CrossOver bottle name when prefix lives inside BOTTLES_DIR
if [[ "$WINEPREFIX" == "$BOTTLES_DIR/"* ]]; then
  export CX_BOTTLE="${CX_BOTTLE:-$(basename "$WINEPREFIX")}"
fi

ALL_ARGS=("${CONFIG_ARGS[@]+"${CONFIG_ARGS[@]}"}" "${CLI_ARGS[@]+"${CLI_ARGS[@]}"}")

log_line "============================================================"
log_line "Launching: $EXE_PATH"
log_line "Working dir: $EXE_DIR"
log_line "Wineloader: $WINELOADER"
log_line "WINEPREFIX: $WINEPREFIX (rule: $MATCHED_RULE)"
if [[ ${#ALL_ARGS[@]} -gt 0 ]]; then
  log_line "Arguments: ${ALL_ARGS[*]}"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  log_line "Dry run enabled; not executing wineloader."
  echo "EXE_PATH=$EXE_PATH"
  echo "WINELOADER=$WINELOADER"
  echo "WINEPREFIX=$WINEPREFIX"
  echo "MATCHED_RULE=$MATCHED_RULE"
  echo "LOG_FILE=$LOG_FILE"
  exit 0
fi

cd "$EXE_DIR"

if [[ "$DETACH" -eq 1 ]]; then
  nohup "$WINELOADER" "$EXE_PATH" "${ALL_ARGS[@]+"${ALL_ARGS[@]}"}" >> "$LOG_FILE" 2>&1 </dev/null &
  CHILD_PID=$!
  log_line "Spawned detached process (PID: $CHILD_PID)"
else
  # Foreground execution: write stdout and stderr to both terminal and log file.
  "$WINELOADER" "$EXE_PATH" "${ALL_ARGS[@]+"${ALL_ARGS[@]}"}" 2>&1 | /usr/bin/tee -a "$LOG_FILE"
  EXIT_CODE=${PIPESTATUS[0]}
  log_line "Process exited with status: $EXIT_CODE"
  exit "$EXIT_CODE"
fi
