# How to play Phantasy Star Online 2 New Genesis on a Mac with NotProton

Tested on December 24, 2026: the game logs in and loads into the world. The test session lasted about two minutes, so longer sessions still need checking.

| | Tested with |
|---|---|
| Macs | Apple M4 Pro with macOS 27.3, MacBook Air M2 with macOS 15.8.3 |
| NotProton | 1.3.1 |
| CrossOver | 26.3 (build 26.3.0.39832) |
| DXMT | 0.81 |
| Game | Global version on Steam (app 1056640) |

## Before you start

- **This isn't supported by SEGA.** The game uses the UNCHEATER anti-cheat. It accepted this setup without any tricks, but a game or anti-cheat update could change that. Play at your own risk.
- **Don't try to disguise your Mac as Linux or Proton.** It isn't needed, and it could get your account banned.
- **You need** a CrossOver 26.3 license and about 180 GB of free disk space (the game alone is 173 GB).

## 1. Install NotProton and the game

1. Install Steam for Mac, CrossOver 26.3 and [NotProton](https://github.com/NotProtonNot/NotProton).
2. Open NotProton and let it set up Steam and CrossOver 26.3.
3. Start Steam. NotProton adds CrossOver 26.3 to Steam each time it starts, so it won't be in the list before that.
4. In Steam, right-click **Phantasy Star Online 2 New Genesis** and open **Properties → Compatibility**.
5. Turn on **Force the use of a specific Steam Play compatibility tool** and select **CrossOver 26.3**.
6. Install the game.

## 2. Add DXMT 0.81

DXMT translates the game's DirectX 11 graphics to Metal. The version inside CrossOver 26.3 is too old and crashes while the world loads. These steps give PSO2 a newer one through a NotProton "variant", which is a separate copy, so your normal CrossOver isn't changed.

Open Terminal and run these commands one at a time.

Download DXMT 0.81 (35 MB) from its official GitHub page:

```bash
curl -fL -o /tmp/dxmt-v0.81.tar.gz https://github.com/3Shain/dxmt/releases/download/v0.81/dxmt-v0.81.tar.gz
```

Check the download. It should print `OK`:

```bash
echo "476e59eccd974c3dc74510ea8a9d8d923684414ff1a67c3c76d919cc05eccbe3  /tmp/dxmt-v0.81.tar.gz" | shasum -a 256 -c
```

Unpack the Intel files, which are the ones CrossOver 26.3 uses:

```bash
mkdir -p ~/Applications/notproton/dxmt-v0.81 && tar xzf /tmp/dxmt-v0.81.tar.gz -C ~/Applications/notproton/dxmt-v0.81 --strip-components 1 v0.81/x86_64-unix v0.81/x86_64-windows v0.81/i386-windows
```

Sign the Mac library:

```bash
codesign -f -s - ~/Applications/notproton/dxmt-v0.81/x86_64-unix/winemetal.so
```

Tell NotProton about it:

```bash
mkdir -p ~/Library/Application\ Support/notproton/variants && cat > ~/Library/Application\ Support/notproton/variants/10-dxmt-v081.conf <<'EOF'
[dxmt-v081]
label = DXMT 0.81
src   = Applications/notproton/dxmt-v0.81
dst   = lib/dxmt
build = 26.3.0.39832
apps  = 1056640
EOF
```

Keep the `dxmt-v0.81` folder. NotProton builds the variant from it.

## 3. Set the launch options

In Steam, open the game's **Properties → General → Launch Options** and paste:

```text
NOTPROTON_RUNNER_VARIANT=dxmt-v081 CX_GRAPHICS_BACKEND=dxmt WINEMSYNC=1 %command%
```

- `NOTPROTON_RUNNER_VARIANT=dxmt-v081` uses the DXMT 0.81 copy.
- `CX_GRAPHICS_BACKEND=dxmt` is required. Without it, CrossOver uses Apple's D3DMetal and the game crashes at startup.
- `WINEMSYNC=1` turns on CrossOver's faster thread synchronization.

## 4. Play

1. Click **Play** in Steam. The first launch takes longer while NotProton prepares its copy.
2. Start the game from the PSO2 launcher.
3. Choose your character and wait for the world to load.

## Optional: Retina and upscaling

Get the basic setup working first. **This version hasn't been tested with DXMT 0.81.** If it causes problems, go back to the line in step 3.

```text
NOTPROTON_RUNNER_VARIANT=dxmt-v081 CX_GRAPHICS_BACKEND=dxmt DXMT_METALFX_SPATIAL_SWAPCHAIN=1 DXMT_CONFIG=d3d11.metalSpatialUpscaleFactor=2.0 NOTPROTON_RETINA=1 WINEMSYNC=1 %command%
```

## If something goes wrong

| Problem | What to do |
|---|---|
| **CrossOver 26.3** isn't in Steam's list | Quit Steam and open it again. If it's still missing, open NotProton and check that its setup is finished. |
| "Unhandled page fault" as soon as the game starts | `CX_GRAPHICS_BACKEND=dxmt` is missing from the launch options. |
| The game crashes after you choose a character | The variant isn't being used. Check the launch options, the `.conf` file and that CrossOver **26.3** is selected. |
| It stopped working after a CrossOver or NotProton update | The CrossOver build may have changed. Run the command below and put the number it prints on the `build =` line of the `.conf` file. |
| It crashes on CrossOver 27 preview | It crashed there in testing too. Use 26.3. |
| Some effects are missing or look wrong | Probably a DXMT limit: it doesn't support one feature the game uses (geometry shader stream output). |

Show your CrossOver build number:

```bash
cat ~/Library/Application\ Support/Steam/compatibilitytools.d/notproton-26.3/build
```

Check whether the last launch used the variant. Look for `using dxmt-v081`. If your game is in another Steam library, change the start of the path:

```bash
grep "runner: variant" ~/Library/Application\ Support/Steam/steamapps/compatdata/1056640/notproton-run.log | tail -1
```

## Undo everything

1. Clear the game's launch options in Steam.
2. Delete `10-dxmt-v081.conf` from `~/Library/Application Support/notproton/variants`.
3. Delete `~/Applications/notproton/dxmt-v0.81`.
