# Screenshots

The studio can render itself to a PNG. Use this instead of desktop or region capture:
the 4K display's scaling makes Qt's window rectangle (device-independent pixels) disagree
with screen pixels, so external captures are wrong.

## Script

Agents run one of these and read the path it prints:

```powershell
scripts/screenshot.ps1 -Out shot.png -Size 900x700 -Scale 1.0
scripts/screenshot.ps1 -Out audio.png -Tab audio
```

```sh
scripts/screenshot.sh shot.png 900x700 1.0
```

The PowerShell script builds the release binary when sources are newer, locates `qmake`
when `QMAKE` is unset, and defaults to the offscreen platform. `-Desktop` keeps the normal
Windows platform. The shell script covers non-Windows hosts.

## Flags

| Flag | Meaning |
|---|---|
| `--screenshot <path>` | Capture to this PNG and exit |
| `--screenshot-delay-ms <n>` | Delay after the first frame; default 500 |
| `--screenshot-scale <f>` | `QT_SCALE_FACTOR`; default 1.0 in screenshot mode |
| `--screenshot-size <W>x<H>` | Window size in device-independent pixels before the grab |
| `--screenshot-tab <name>` | Start on `image`, `audio`, `flipbook`, `library`, `maintenance` or `release` |
| `--screenshot-dialog <name>` | Open a dialog before the grab. `edit` opens the Edit scare dialog with the first registered scare, or a sample when none is registered. |
| `--screenshot-tabs <n>` | Send `n` Tab keys to the window before the grab, so the focus indicator is captured. Raises the delay to at least 1200 ms. |
| `--screenshot-space` | Send Space after the Tab keys, to activate the focused control. |
| `--screenshot-click X,Y` | Send a left press and release at window coordinates before the grab. Proves hit-testing and activation. |

Output is printed as the absolute path, then `WxH (devicePixelRatio N, tab <name>)`.
Exit code is 0 on success, non-zero on failure (2 no window, 3 null image, 4 save failed).

## How it works

- `QQuickWindow::grabWindow()` renders the window to a `QImage` and works even when the
  window is not visible, provided it is created with a valid size and no other
  `QQuickWindow` renders in the process (Qt 6 docs).
- `QQuickWindow::frameSwapped` is emitted from the scene graph rendering thread, so the
  helper connects to it with `Qt::QueuedConnection` and calls `grabWindow()` on the GUI
  thread after the delay.
- A 15-second safety timeout grabs anyway if no frame arrives, so the process cannot hang.
- The helper is C++ (`src/screenshot.cpp`) because qtbridge exposes no QQuickWindow handle
  to Rust. `build.rs` compiles it against the Qt found through `QMAKE`, as C++20: with Qt
  6.10.3 headers and MSVC 14.51, C++17 hits compiler error C2968 in `qcomparehelpers.h`.

## Offscreen requirements

- `QT_QPA_PLATFORM=offscreen` is honoured. The helper sets `QT_QUICK_BACKEND=software`
  automatically because the offscreen platform has no GPU context: with the `d3d11` or
  `opengl` backends `grabWindow()` returns a fully black image (verified: 900x700, one
  colour), while the software backend returns the UI.
- The offscreen platform has no system font database, so text renders as boxes unless
  `QT_QPA_FONTDIR` points at real fonts. The helper sets `C:/Windows/Fonts` on Windows.
- Environment variables are set through `_putenv_s`. Qt reads the C runtime environment;
  `std::env::set_var` alone (SetEnvironmentVariableW) is not visible to it.

## Known gaps

- On the Windows platform, `QT_SCALE_FACTOR` multiplies the monitor's device pixel ratio
  (900x700 at scale 2 gives 2700x2100 on a 150% display). Use the offscreen default when
  exact pixel sizes matter; there the factor applies directly (900x700 -> 1800x1400).
- Native dialogs (file pickers, message boxes) are separate OS windows and never appear in
  a `grabWindow()` image.
- Only the first `QQuickWindow` found is captured. Do not open a second top-level window
  while a screenshot is requested.
- Animations are captured at the moment of the grab; mid-transition frames are expected.
- A screenshot is always a fresh process. Mouse or keyboard input on the desktop window does
  not affect it; drive the UI with flags such as `--screenshot-tab`.
