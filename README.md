# Botiquín

A first-aid kit for your Mac: it checks the Mac's health as soon as it opens and explains what it finds in plain words.

> **Status: proof of concept (0.1).** Only the Diagnosis section works. The other sections are designed but not built yet.

## What it checks (read-only, nothing leaves your Mac)

| Area | How |
|---|---|
| Disk health | SMART status that macOS reports (`diskutil info`) |
| Free space | Space available for important use on the startup disk |
| Battery | Capacity and charge cycles (laptops only) |
| Speed | Memory pressure and processor load |
| At startup | Launch agents and daemons that are not Apple's |
| Security | FileVault, firewall, Gatekeeper, SIP and XProtect version |
| Backups | Time Machine: whether it is set up and when the last copy was made |

## Build

Needs the Xcode Command Line Tools (`xcode-select --install`). Works on macOS 12 or later, Apple silicon and Intel.

```sh
./build.sh
open Botiquin.app
```

## Privacy

No accounts, no analytics, no network. Everything runs on your Mac.

## License

MIT
