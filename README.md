<p align="center"><img src="logo.png" alt="DingScare logo" width="240"></p>

# DingScare

A random jump scare on every level-up in World of Warcraft: Forever (patch 1.60.1). Scares are loaded from separate media pack addons, and the default pack is `DingScare_UserMedia`.

## Features

- **Fires on every level-up.** Open world, dungeons, battlegrounds and mid-fight all play it.
- **Image and sound together.** A full-screen image by default, picked at random with its own sound from the installed scares.
- **Moved and resized in game.** Each scare has its own position, size, duration, fade and shake. Run `/dingscare`, drag a scare into place and drag a corner to resize it.
- **Flipbooks.** Several frames play in sequence.

## Installation

1. Download `DingScare-<version>.zip` from the CurseForge page and `DingScare_UserMedia-<version>.zip` from the [releases page](https://github.com/daxtron2/DingScare/releases).
2. Open your World of Warcraft folder, then `Interface/AddOns`.
3. Extract both zips there. You end up with `Interface/AddOns/DingScare` and `Interface/AddOns/DingScare_UserMedia`.
4. Start the game and tick both entries in the AddOns list.

Updating DingScare does not overwrite `DingScare_UserMedia`, so your scares and media stay as you left them.

## Customising scares

For your own scares, download `DingScareStudio-<version>.zip` from the releases page and run `DingScareStudio.exe`. The Image, Audio and Flipbook tabs import media into `DingScare_UserMedia/media`. The Library tab changes a scare's sound, duration and default placement. Copy the updated `DingScare_UserMedia` folder back into `Interface/AddOns` and use `/reload` in game.

Type `/dingscare` in chat to open the editor. It lists every registered scare. Select one, drag it to move it, then drag a corner handle to resize it, or click a value to type it in. Duration sets one pass of the image. Passes multiplies it.

A pack is a second addon that registers scares with DingScare. Copy `DingScare_UserMedia`, rename the folder and `DingScare_UserMedia.toc` to the same new name, then edit `Assets.lua` so each id stays unique and each media path points to the new folder.

## Troubleshooting

- **The ding plays and the screen stays empty.** Check that `DingScare_UserMedia` is installed under `Interface/AddOns` and ticked in the AddOns list.
- **The image comes up and you hear normal game audio.** Raise the game's Master volume slider and check the Windows output device. Every scare plays on the Master channel.
- **The scare covers more screen than you want.** Run `/dingscare`, select the scare and drag a corner handle. Sizes are fractions of the screen, so they hold at any resolution.
- **New scares from Studio do not appear.** Save in Studio, copy `DingScare_UserMedia` back into `Interface/AddOns` and `/reload`. The game reads the pack's `Assets.lua` when addons load.

## Credits

DingScare is by Daxtron2 and released under the MIT License. See `LICENSE` for the full text. The images, flipbooks and sounds in `DingScare_UserMedia` come from the same author.
