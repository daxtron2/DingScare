<p align="center"><img src="logo.png" alt="DingScare logo" width="240"></p>

# DingScare

A random jump scare on every level-up in World of Warcraft: Forever (patch 1.60.1).

## Features

- **Fires on every level-up.** Open world, dungeons, battlegrounds and mid-fight all play it. The scare lands with the ding.
- **Image and sound together.** A full-screen image appears with its own sound, picked at random from the installed scares.
- **Packs come separately.** `DingScare_UserMedia` carries the images, flipbooks and sounds most players use. Copy that folder to make a second pack. Rename the folder and `DingScare_UserMedia.toc` to the same new name, then edit `Assets.lua` so each id stays unique and each media path names the new folder. Addon updates leave your copy alone.
- **Moved and resized in game.** Each scare has its own position, size, duration, fade and shake. Drag it into place and drag a corner to resize it.
- **Flipbooks.** Several frames play in sequence, which turns a short clip into a scare.

## Installation

1. Download `DingScare-<version>.zip` from the CurseForge page and `DingScare_UserMedia-<version>.zip` from the [releases page](https://github.com/daxtron2/DingScare/releases).
2. Open your World of Warcraft folder, then `Interface/AddOns`.
3. Extract both zips there. You end up with `Interface/AddOns/DingScare` and `Interface/AddOns/DingScare_UserMedia`.
4. Start the game and tick both entries in the AddOns list.

DingScare shows the scares that packs register with it. `DingScare_UserMedia` supplies the author's set. The pack lists DingScare as a dependency, so keep the two folders side by side.

## Customising scares

Type `/dingscare` in chat to open the editor. It lists every registered scare. Select one, drag it to move it, then drag a corner handle to resize it, or click a value to type it in. Duration sets one pass of the image. Passes multiplies it.

For your own media, download `DingScareStudio-<version>.zip` and run `DingScareStudio.exe`. The Image, Audio and Flipbook tabs import media into `DingScare_UserMedia/media`. The Library tab changes a scare's sound, duration and default placement. Copy the updated `DingScare_UserMedia` folder back into `Interface/AddOns` and use `/reload` in game.

## Troubleshooting

- **The ding plays and the screen stays empty.** Check that `DingScare_UserMedia` sits in `Interface/AddOns` and is ticked in the AddOns list, next to DingScare. The addon plays the scares packs load for it, so an enabled pack supplies them.
- **The image comes up and you hear normal game audio.** Raise the game's Master volume slider and check the Windows output device. Every scare plays on the Master channel.
- **The scare covers more screen than you want.** Run `/dingscare`, select the scare and drag a corner handle. Sizes are fractions of the screen, so they hold at any resolution.
- **Studio scares arrive after a reload.** Save in Studio, copy `DingScare_UserMedia` back into `Interface/AddOns` and `/reload`. The game reads the pack's `Assets.lua` when addons load.

## Credits

DingScare is by TJ Wolschon and released under the MIT License. See `LICENSE` for the full text. The images, flipbooks and sounds in `DingScare_UserMedia` come from the same author.
