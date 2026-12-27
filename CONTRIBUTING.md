# Contributing to Mote

For a bug report, include the macOS version, Mac model, steps to reproduce, and expected and observed behavior. Remove personal details, app names and file paths from screenshots and logs.

## Source guide

- `Sources/main.swift` selects the menu bar app or a one-shot command.
- `MoteApp.swift` manages the status item, timers and popover. `Disclosure.swift` controls expandable sections.
- `SystemMetrics.swift` reads CPU, memory, swap and volume statistics. `Temperature.c` reads sensor data through IOKit.
- `EnergySampler.swift` collects and groups process scores. Keep the blocking sampling call off the main thread.
- `Charts.swift` stores time windows and draws graphs. The other view files handle metric labels, memory details, thermal details and energy rankings.

## Before submitting

Run `bash test.sh` and `bash build.sh`. For UI changes, run `bash test.sh --ui` and open `build/Mote.app`. Check both appearances and Reduce Motion. Toggle memory and temperature in quick succession, close the panel mid-animation, and reopen it. The chevrons and visible sections should agree. Leave the panel open for an energy sample and check that the layout stays readable.

Keep code comments and documentation in English. Use Japanese for interface labels and accessibility descriptions. Add a regression case in `Tests/Checks.swift` for changes to measurement or parsing logic. Tests should handle missing sensors and avoid assuming a particular CPU load or fan speed.
