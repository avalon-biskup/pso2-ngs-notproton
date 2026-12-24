# PSO2 NGS Setup

A Mac app that does the steps in [the how-to](../PSO2-NGS-HOWTO.md) for you and shows the progress of each one. It needs an Apple silicon Mac with macOS 15 or later.

| Step | What the app does |
|---|---|
| 1. Check your Mac | Checks the processor, Rosetta and free space |
| 2–4. Find Steam, CrossOver 26.3 and NotProton | Checks each one, links to its official page if it's missing, asks you to start Steam after setting up NotProton, and continues once it's ready |
| 5. Download DXMT 0.81 | Downloads it from DXMT's GitHub page and verifies its checksum |
| 6. Add DXMT to NotProton | Unpacks, verifies and signs the files, then adds the variant |
| 7. Set up the game in Steam | Closes Steam after you agree, backs up two settings files, selects CrossOver 26.3, sets the launch options and opens Steam again |
| 8. Install the game | Opens Steam's install window and follows the download |

Steps that are already done are skipped, so it's safe to run again. Settings backups are in `~/Library/Application Support/PSO2 NGS Setup/Backups` (Help → Show Settings Backups).

The header shows the game's banner from Steam's own cache on your Mac. That artwork belongs to SEGA and isn't included in the app. Without it, the app draws a planet instead.

## Build

You need Xcode. The app is created in `dist/`.

```bash
./build.sh
```

## Test

The end-to-end test downloads DXMT (35 MB) and uses a temporary folder in place of your real Steam.

```bash
swift test
```

To try the window without changing anything on your Mac:

```bash
open "dist/PSO2 NGS Setup.app" --args --demo
```

## Sharing the app

The app is signed for local use only, so macOS blocks it on other Macs until its owner allows it in System Settings → Privacy & Security. To avoid that, set `SIGN_IDENTITY` to a Developer ID certificate when building, then have Apple notarize the app.
