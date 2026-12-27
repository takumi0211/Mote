# Mote

See how much RAM your Mac is using, right in the menu bar. Click **RAM** to check CPU activity, chip temperature and storage use. Expand **メモリ** to see swap use. Apps with sustained high energy impact appear automatically.

| Memory details | Thermal details |
| --- | --- |
| ![Memory breakdown with swap on a separate line](docs/memory.png) | ![Temperature history, peak, fan speed and thermal state](docs/thermal.png) |

Mote is a native Swift and AppKit app for **macOS 15 or later**. The interface is in Japanese. Mote keeps readings and app names in memory and sends nothing over the network. Only the expanded section preferences are saved by Mote. Temperature and fan readings depend on the Mac.

## Get started

Build from source using Xcode 16 or later, or the corresponding Command Line Tools. If you don't have either, run `xcode-select --install` in Terminal and finish the installation first.

```sh
git clone https://github.com/takumi0211/Mote.git
cd Mote
bash build.sh
open build/Mote.app
```

A successful build prints `Built` followed by the app path. Look for **RAM** on the right side of the menu bar. Mote has no Dock icon or main window. The first CPU reading takes about a second.

- If **RAM** is missing, hide another menu bar item to make space around the camera notch.
- To quit, click **RAM**, then **Moteを終了**.

## Read the panel

| Label | What to look for |
| --- | --- |
| **CPU** | The share of time the CPU cores were busy between samples. The graph covers two minutes. |
| **メモリ** · Memory | Click the tile to see estimated app memory, wired memory, compressed memory and swap. Click again to collapse it. |
| **スワップ使用量** · Swap used | Disk space macOS currently uses for swap. This figure is separate from the RAM total. |
| **チップ温度** · Chip temperature | Click the row for up to ten minutes of readings and the highest reading in that window. Gaps indicate missing samples. |
| **ファン回転数** · Fan speed | The first fan's speed in rpm, if available. 停止中 means stopped. |
| **macOSの熱状態** · Thermal state | 正常 (nominal), やや高い (fair), 高い (serious) or 非常に高い (critical). Serious and critical states trigger a warning about possible performance limits. Mote cannot confirm CPU throttling. |
| **Battery icon** · Energy impact | The number beside each app is a relative score. Hover over it for an explanation. |
| **ストレージ** · Storage | Used and total space on the startup Data volume. Finder may count purgeable space differently. |
| **Moteを終了** · Quit | Stops monitoring and removes the menu bar item. |

Memory and Chip temperature stay expanded or collapsed between launches. **計測中** means measuring. **取得不可** or **取得できません** means a reading is unavailable.

### Why does my RAM number differ from Activity Monitor?

Mote starts with memory used for anonymous data and subtracts pages macOS can discard. It then adds wired memory (which must stay in RAM) and the space taken by compressed data. It caps the result at installed RAM. The percentage describes usage, not memory pressure. Sizes use binary units (1 GiB = 1,073,741,824 bytes).

### Why is the energy list sometimes missing?

While the panel is open, Mote starts a background sample about every eight seconds. It groups processes by app, including helpers where possible. Up to three apps appear when their macOS `top` POWER score exceeds 50 in both of the last two sample intervals. The displayed number is the mean of those scores. It measures relative impact, not watts. The first sample takes about four seconds.

### Why are temperature or fan readings unavailable?

Mote reads the undocumented AppleSMC keys `TCMz` and `F0Ac` through IOKit. Mote interprets `TCMz` as a chip maximum. Both readings were tested on an Apple M4 MacBook Pro. Support varies by hardware and macOS version. A fanless Mac has no fan speed to report. Other metrics work independently.

## Install, update or remove

To keep the app in your personal Applications folder, quit Mote and run these commands from the repository.

```sh
bash build.sh "$HOME/Applications"
open "$HOME/Applications/Mote.app"
```

The build script signs the app locally. To update, quit Mote, run `git pull --ff-only`, then repeat the install commands. To remove it, quit and move the app to the Trash.

## Terminal and development

Run these commands from the repository after the quick start build.

```sh
build/Mote.app/Contents/MacOS/Mote --metrics
build/Mote.app/Contents/MacOS/Mote --energy
bash test.sh
bash test.sh --ui
```

The first command prints a snapshot. The second prints up to 15 groups from a new sample, including standalone processes, without the panel's threshold. Check for private app or process names before sharing output. The optional UI checks require a logged-in graphical session.

See [Contributing](CONTRIBUTING.md) for the source layout and verification steps. Released under the [MIT License](LICENSE).
