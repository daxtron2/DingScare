# DingScare

A random jump scare on every level-up in World of Warcraft: Forever (patch 1.60.1).

DingScare runs the scare system. The scares themselves travel in packs, and the author's pack is DingScare User Media, a second addon that installs alongside this one. Both folders go into `Interface/AddOns`. Both entries get ticked in the AddOns list at character select.

## Features

- **Fires on every level-up.** Open world, dungeons, battlegrounds and mid-fight all play it. The scare lands with the ding.
- **Image and sound together.** A full-screen image appears with its own sound, picked at random from the installed scares.
- **Moved and resized in game.** Each scare has its own position, size, duration, fade and shake. Drag it into place and drag a corner to resize it.
- **Flipbooks.** Several frames play in sequence, which turns a short clip into a scare.

## Installation

1. Install DingScare from this page. The CurseForge app drops `DingScare` into `Interface/AddOns` for you.
2. Download `DingScare_UserMedia-<version>.zip` from the [releases page](https://github.com/daxtron2/DingScare/releases) and extract the `DingScare_UserMedia` folder into the same `Interface/AddOns`.
3. Start the game and tick both entries in the AddOns list.

DingScare shows the scares that packs register with it. `DingScare_UserMedia` supplies the author's set, and it lists DingScare as a dependency, so keep the two folders side by side. Updates to DingScare leave your media folder alone, which means a new version of the addon never costs you the scares you collected.

## Packs and your own media

A pack is a second addon that hands scares to DingScare. `DingScare_UserMedia` holds the author's images, flipbooks and sounds. Copy it to make a pack of your own that sits beside it. Rename the folder and `DingScare_UserMedia.toc` to the same new name, then edit `Assets.lua` so each id stays unique and each media path names the new folder.

For your own scares, download `DingScareStudio-<version>.zip` from the same releases page and run `DingScareStudio.exe`. The Image, Audio and Flipbook tabs import media into `DingScare_UserMedia/media`. The Library tab changes a scare's sound, duration and default placement. Copy the updated `DingScare_UserMedia` folder back into `Interface/AddOns` and use `/reload` in game.

## Troubleshooting

- **The ding plays and the screen stays empty.** Check that `DingScare_UserMedia` sits in `Interface/AddOns` and is ticked in the AddOns list, next to DingScare. The addon plays the scares packs load for it, so an enabled pack supplies them.
- **The image comes up and you hear normal game audio.** Raise the game's Master volume slider and check the Windows output device. Every scare plays on the Master channel.
- **The scare covers more screen than you want.** Run `/dingscare`, select the scare and drag a corner handle. Sizes are fractions of the screen, so they hold at any resolution.
- **Studio scares arrive after a reload.** Save in Studio, copy `DingScare_UserMedia` back into `Interface/AddOns` and `/reload`. The game reads the pack's `Assets.lua` when addons load.

## Credits

DingScare is by Daxtron2 and released under the MIT License. The images, flipbooks and sounds in `DingScare_UserMedia` come from the same author.
