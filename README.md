<p align="center"><img src="docs/icon/icon-256.png" width="128" alt=""></p>

# Medic for Mac

[![Downloads](https://img.shields.io/github/downloads/hugocomunica/botiquin/total?label=downloads&color=30D158)](https://github.com/hugocomunica/botiquin/releases) [![Ko-fi](https://img.shields.io/badge/buy%20me%20a%20coffee-Ko--fi-FF5E5B?logo=kofi&logoColor=white)](https://ko-fi.com/hugocomunica)

![Medic for Mac](docs/hero-en.png)

**Check, understand and fix your Mac, without the scary stuff.**
Medic checks your Mac as soon as it opens and explains what it finds in plain words. It only looks: nothing is cleaned or changed unless you press the button yourself.

> **Beta (0.9).** It works, but it is new. If something looks wrong, please [report a problem](https://github.com/hugocomunica/botiquin/issues). The app is also available in Spanish as *Botiquín* ([léeme en español](README.es.md)).

![Features](docs/features-en.png)

## What it does

| Section | What you get |
|---|---|
| **Diagnosis** | Six checks in one look (disk, space, speed, startup items, security, backups), what to do about each one, Mac crashes from the last month, and a report you can copy. |
| **Disks** | Health read from the drive itself: life left, temperature, hours on, data written, errors. A speed test for each disk. |
| **Repair** | Safe repairs that need no password, explained before you run them. |
| **Free up space** | Trash, old downloads, app caches and logs. You choose what goes, and everything goes to the Trash first. |
| **Maintenance** | Time Machine, macOS updates and a weekly reminder (off by default). |
| **First aid** | Step-by-step guides for Safe Mode, macOS Recovery, Disk Utility and more, for your Mac's own chip. |

![Light and dark](docs/light-dark-en.png)

Light or dark: Medic follows your Mac.

## Install

1. Download `Medic-0.9-beta.zip` from [Releases](https://github.com/hugocomunica/botiquin/releases) and open it.
2. Drag **Medic** (the file is called `Botiquin.app`) to your Applications folder.
3. The app is not signed by Apple yet, so the first time macOS will refuse to open it. To open it anyway:
   - Try to open it once, then go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**.
   - Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/Botiquin.app`

Works on macOS 12 Monterey or later, on Apple silicon and Intel (universal app).

## Privacy

No accounts, no analytics, no network. Nothing leaves your Mac.

## Build it yourself

Needs the Xcode Command Line Tools (`xcode-select --install`).

```sh
./build.sh
open Botiquin.app
```

## Support

Medic is free. If it helps you, you can [buy me a coffee on Ko-fi](https://ko-fi.com/hugocomunica). Thank you!

## License

MIT
