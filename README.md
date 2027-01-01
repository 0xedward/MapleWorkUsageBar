# Maple Work Usage

A tiny native macOS menu bar app for Maple Work. It shows:

- how much usage is **used**
- how much is **left**
- how many **days and hours** remain until it **resets**

Click the menu bar item to open one compact popover with percentages, credits, reset time, refresh interval, Refresh, and Quit.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/loaded-dark.png">
  <img src="docs/screenshots/loaded-light.png" alt="Maple Work Usage popover showing used and left usage with reset countdown" width="336">
</picture>

## How it works

The app runs the official local query:

```sh
maple-agent usage --json
```

This reports plan usage and credit balances; it does not run a model turn or consume usage. The app checks at launch, when the popover opens (if stale), and at the selected interval: 1, 5, 15, 30, or 60 minutes, or Manual only.

## Privacy and security

- No direct networking, telemetry, analytics, credential access, or usage history.
- Only the refresh interval is saved, in app preferences.
- Only allowlisted response fields are parsed; account identity is ignored.
- The Maple binary's Team ID is checked before launch, and the running process is checked after launch.
- Child processes use fixed paths and arguments, a sanitized environment, a timeout, an output cap, and a force-kill fallback.
- Release builds exclude debug snapshot and self-test code.
- No Accessibility, Screen Recording, or other system permissions are requested.

Details: [docs/threat_model.md](docs/threat_model.md).

## Requirements

- macOS 15 or later, Apple Silicon
- Maple Agent installed and signed in
- Swift 6.2+ and Command Line Tools to build

## Install

Download the latest release ZIP and verify its SHA-256 checksum. Unzip and move `Maple Work Usage.app` to `~/Applications` or `/Applications`.

The build is ad-hoc signed and not notarized, so macOS may quarantine it. Use **System Settings → Privacy & Security → Open Anyway**, or build from source:

```sh
./build.sh --open
```

This installs `~/Applications/Maple Work Usage.app` and opens it.

## Development

```sh
swift test --scratch-path "$HOME/Library/Developer/MapleWorkUsage/test-build"
tools/selftest.sh
tools/release.sh
```

`tools/release.sh` requires a clean working tree and writes the ZIP and checksum to `dist/`.

## License

Maple Work Usage is licensed under the GNU General Public License v3.0. See [LICENSE](LICENSE).
