<div align="center">

<img src="docs/icon.png" width="128" alt="">

# PSO2 NGS Setup

**Play Phantasy Star Online 2 New Genesis on an Apple silicon Mac.**<br>
One app checks your Mac, adds the graphics fix the game needs and sets everything up in Steam.

[**Download**](https://github.com/avalon-biskup/pso2-ngs-notproton/releases) · [Do it by hand](PSO2-NGS-HOWTO.md) · [Build it yourself](app/README.md)

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/ready-dark.webp">
  <img src="docs/ready-light.webp" width="760" alt="The app with all eight steps done and a Play button">
</picture>

</div>

## Why it's needed

The game crashes on a Mac with CrossOver's own graphics settings. DXMT, which turns the game's DirectX graphics into Apple's Metal, fixes that in version 0.81. The app adds that version for this game only, so CrossOver and your other games stay as they are.

| Graphics in CrossOver 26.3 | Result |
|---|---|
| D3DMetal (default) | ❌ Crashes at startup |
| CrossOver's own DXMT | ❌ Crashes while the world loads |
| **DXMT 0.81** | ✅ **Loads into the world** |

## Before you start

- An **Apple silicon Mac** with macOS 15 or later
- [**Steam**](https://store.steampowered.com/about/), signed in
- [**CrossOver 26.3**](https://www.codeweavers.com/crossover), a paid app with a free trial
- [**NotProton**](https://github.com/NotProtonNot/NotProton) 1.3.1 or later, set up with CrossOver 26.3. **Start Steam once afterwards**, because that's when CrossOver 26.3 is added to it
- About **175 GB** free for the game

If something is missing, the app tells you what to do and continues once it's in place.

## Get started

1. Download the zip from [**Releases**](https://github.com/avalon-biskup/pso2-ngs-notproton/releases), unzip it and move the app to Applications.
2. Open the app. macOS blocks it the first time because it isn't notarized by Apple. To allow it, go to **System Settings → Privacy & Security** and click **Open Anyway**.
3. Click **Start setup** and follow the steps.
4. Click **Play**.

If macOS asks for access to a drive, allow it. The app looks for the game in your Steam libraries there.

## What it does

<table>
<tr>
<td width="50%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/steam-dark.webp"><img src="docs/steam-light.webp" alt="The app asking before it closes Steam"></picture></td>
<td width="50%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/download-dark.webp"><img src="docs/download-light.webp" alt="The app following the game download at 66%"></picture></td>
</tr>
<tr>
<td align="center">It asks before closing Steam</td>
<td align="center">It follows the game download</td>
</tr>
</table>

1. **Checks** your Mac, Steam, CrossOver 26.3 and NotProton.
2. **Downloads DXMT 0.81** from its official GitHub page and verifies it.
3. **Adds it to NotProton** as a separate copy, used only by this game.
4. **Sets up the game in Steam** with the right compatibility tool and launch options.
5. **Follows the game download** in Steam.
6. **Checks the launch** to confirm the game really used DXMT 0.81.

Your Steam settings are backed up before they change, and launch options you added yourself are kept. Steps that are already done are skipped, so you can run it again at any time.

## Good to know

> [!WARNING]
> SEGA doesn't support playing this way. The game's anti-cheat accepted this setup in testing, with nothing disguised or bypassed, but an update could change that. Play at your own risk.

This is an early version:

- It has been tested on two Macs: an M4 Pro with macOS 27.3 and a MacBook Air M2 with macOS 15.8.3.
- On the M4 Pro, the game ran for about two minutes, up to loading into the world. Longer sessions still need testing.
- The app's full setup has only run in simulation so far.
- Some effects may be missing or look wrong, because DXMT doesn't support one graphics feature the game uses.
- CrossOver 27 preview crashed while the world loaded, so use 26.3.

If something goes wrong, see the [troubleshooting table](PSO2-NGS-HOWTO.md#if-something-goes-wrong).

## Credits

This builds on [NotProton](https://github.com/NotProtonNot/NotProton), [DXMT](https://github.com/3Shain/dxmt) and [CrossOver](https://www.codeweavers.com/crossover).

## License

Copyright © 2026 avalon-biskup. The code and guides are licensed under the [GNU General Public License v3.0](LICENSE): you can use, change and share them, and if you share a changed version, you must share its source code under the same license.

The license doesn't cover the game artwork in the screenshots, which belongs to SEGA.

<sub>Unofficial. Not made or supported by SEGA, Valve or CodeWeavers. Phantasy Star Online 2 New Genesis and the artwork in the screenshots belong to SEGA.</sub>
