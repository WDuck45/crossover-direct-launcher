# CrossOver Direct Launcher

A macOS `.app` bundle and shell helper for launching Windows `.exe` files directly via CrossOver's `wineloader` (or a custom Wine / Game Porting Toolkit binary) with per-`.exe` bottle mappings and logging.

## Contents

- `CrossOver Direct Launcher.app` — Compiled AppleScript droplet registered as a handler for `.exe` files (`CFBundleDocumentTypes`).
- `crossover-direct.sh` — Helper shell script that resolves bottle mappings, sets Wine/GPTK environment variables, runs `wineloader`, and logs output to `~/Library/Logs/crossover-direct.log`.
- `crossover-bottles.json` — Maps `.exe` filenames or full paths to custom bottles under `~/Library/Application Support/CrossOver/Bottles/`, with a fallback `default_bottle`.
- `launcher.applescript` & `build.sh` — Source script and build script to rebuild `CrossOver Direct Launcher.app`.

## Setup

1. Copy `crossover-direct.sh`, `crossover-bottles.json`, and `CrossOver Direct Launcher.app` to `/Users/macos/` (or update `helperScript` in `launcher.applescript` and `CONFIG_FILE` in `crossover-direct.sh`, then run `./build.sh`).
2. Edit `crossover-bottles.json` to map your `.exe` filenames or paths to your CrossOver bottle names.
3. Edit `crossover-direct.sh` to customize `WINELOADER` or Wine/GPTK environment variables if needed.
4. Register the app in Finder if needed:
   ```sh
   /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Users/macos/CrossOver Direct Launcher.app"
   ```

## Usage

- **Finder:** Right-click any `.exe` → **Open With** → **CrossOver Direct Launcher.app** (or set via **Get Info** → **Change All...**).
- **CLI:**
  ```sh
  ./crossover-direct.sh /path/to/app.exe
  ./crossover-direct.sh --dry-run /path/to/app.exe
  ```
- **Logs:** `~/Library/Logs/crossover-direct.log`
