# AwaitDog

A lightweight, native macOS menu bar keep-awake utility inspired by [RunCat](https://github.com/Kyome22/RunCat).

- **Animated Dog**: Runs in the menu bar at a speed proportional to real-time CPU usage while keep-awake is active; curls up and sleeps (`Zzz`) when inactive.
- **Live System Monitor**: Real-time **CPU**, **GPU** (Apple Silicon `IOAccelerator`, no root required), and **Memory** usage displayed with numeric readouts and 60-second scrolling curves inside the control panel, plus live readouts in the menu bar and CLI (`--json`).
- **Native IOKit Assertions**: Uses `IOPMAssertionCreateWithName` (`PreventUserIdleSystemSleep` / `PreventUserIdleDisplaySleep`) directly—no `caffeinate` child processes and zero leftover assertions on exit.
- **Dock & Menu Bar**: Appears in both the Dock (with Snoopy app icon) and the top system menu bar. Closing the control panel keeps AwaitDog running in the Dock and menu bar.
- **CLI & URL Scheme Control**: Built for humans, scripts, and AI agents.

## Build & Install

```bash
./build.sh              # Build release, generate AppIcon.icns, install /Applications/AwaitDog.app & CLI
INSTALL=0 ./build.sh    # Build only
```

## CLI Usage

```bash
awaitdog on                          # Keep system + display awake indefinitely
awaitdog on --for 2h                 # Timed keep-awake (2h, 30m, 90s, 3600, 1h30m, 1.5h)
awaitdog on --for 4h --system-only   # Prevent system sleep only (display may sleep)
awaitdog on --for 1h --display-only  # Prevent display sleep only
awaitdog off                         # Turn off keep-awake
awaitdog toggle                      # Toggle keep-awake
awaitdog status                      # Human-readable status
awaitdog status --json               # JSON output for scripts / AI agents
awaitdog show                        # Open the floating control panel
awaitdog quit                        # Quit AwaitDog completely
awaitdog --help                      # Show full help
```

Exit codes: `0` success, `1` runtime error, `2` invalid arguments.

When AwaitDog is not running, CLI commands (`on`, `off`, `toggle`, `status`) automatically launch it in the background (`--background`) without stealing focus.

## URL Scheme

```text
awaitdog://on?duration=2h&mode=system
awaitdog://off
awaitdog://toggle
awaitdog://show
awaitdog://quit
```

`mode` accepts `both` (default), `system`, or `display`.

## Architecture

| Target | Responsibility |
| --- | --- |
| `AwaitDogCore` | Shared command/status JSON protocol, duration parser, CPU-to-frame-interval mapping |
| `AwaitDog` | AppKit menu bar app, IOKit power assertions, CPU monitor, vector dog renderer, floating control panel, Unix socket server, URL handler |
| `AwaitDogCLI` | Lightweight CLI client (`awaitdog`) communicating over `/tmp/awaitdog-<uid>.sock` |

## Tests

```bash
swift run AwaitDogCoreTests
```

## Notes

- Keep your Mac plugged in with the lid open; IOKit idle assertions do not override lid-close or manual Sleep.
- Set `AWAITDOG_EXPORT_FRAMES=<dir>` when launching the binary to export frame PNGs and preview cards.
