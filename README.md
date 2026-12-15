# Dynamic Notch

**Apple's Dynamic Island, on your Linux desktop.** A media notch for [Quickshell](https://quickshell.org) that expands on hover, with playback controls, a seekable progress bar and Apple Music-style word-synced lyrics.

![Demo](assets/demo.gif)

> _Demo GIF coming soon (assets/demo.gif)._

## Features

- **Hover to expand.** The notch opens when the pointer is on it and closes the moment it leaves.
- **iPhone-style Now Playing panel:** rounded artwork, bold title, grey artist and a live waveform tinted by your accent colour, with previous / play-pause / next centred. Works with any MPRIS player (Spotify, Firefox, mpv, VLC…).
- **Seekable progress bar.** Click or drag to jump, with elapsed and remaining time.
- **Volume slider.** Controls the system output volume (the default PipeWire sink): drag it, scroll over it, or click the small speaker to mute. It follows changes made elsewhere.
- **Like button.** MPRIS has no portable "like" (Spotify, for one, exposes none), so the heart is a local favourites list saved in `favorites.json` inside the shell folder (or the file set by `favoritesFile`). It does not touch your player's own library.
- **Word-synced lyrics like Apple Music.** Tap the bubble icon. The line being sung fills in white word by word, the list scrolls smoothly, and you can click a line to jump there.
  Word timings come from LyricsPlus when available. Otherwise it falls back to LRCLIB line timings with a syllable-based estimate.
- **Two styles:**
  - floating: a black pill near the top of any screen.
  - macbook: flush with the top edge and sized to hide the physical notch of Apple Silicon MacBooks running Asahi Linux.
- **Click-through.** Only the notch takes input; the rest of the strip passes clicks to the windows below.

## Requirements

- Quickshell 0.2 or newer (developed on 0.3.2)
- A Wayland compositor with wlr-layer-shell: Hyprland, Sway, niri, river, …
- An MPRIS media player
- Optional: the Inter font, for the intended look (any sans-serif works)
- Internet access, for lyrics

## Install

```sh
git clone https://github.com/Dio465/dynamic-notch ~/.config/quickshell/dynamic-notch
qs -c dynamic-notch                                   # floating pill
DYNAMIC_NOTCH_MODE=macbook qs -c dynamic-notch        # MacBook hardware-notch style
```

Autostart on Hyprland (in ~/.config/hypr/hyprland.conf):

```ini
exec-once = qs -c dynamic-notch
# or, on a MacBook with Asahi Linux:
exec-once = env DYNAMIC_NOTCH_MODE=macbook DYNAMIC_NOTCH_SCREEN=eDP-1 qs -c dynamic-notch
```

You can also run it from anywhere with `qs -p /path/to/dynamic-notch`.

## Configuration

Everything is in `Config.qml`. Save the file and Quickshell reloads live.

| Option | Default | What it does |
|---|---|---|
| `defaultMode` | `"floating"` | `"floating"` or `"macbook"`. The `DYNAMIC_NOTCH_MODE` env var overrides it. |
| `defaultScreen` | `""` | Output name to show on (e.g. `eDP-1`); empty means every screen. `DYNAMIC_NOTCH_SCREEN` overrides it. |
| `pillWidth` / `pillHeight` / `topMargin` | 178 / 32 / 6 | Collapsed pill size and gap from the top (floating mode). |
| `notchWidth` / `notchHeight` | 200 / 32 | Collapsed size in macbook mode. Match it to your hardware notch at your scale. |
| `ears` | `true` | Concave corners where the notch meets the top edge (macbook mode). |
| `expandedWidth` / `expandedHeight` | 430 / 168 | Size of the open panel. |
| `favoritesFile` | `""` | Where liked tracks are stored. Empty means `favorites.json` in the shell folder. |
| `lyricsOffset` | `0.0` | Lyrics timing nudge in seconds (+ if lyrics feel late, − if early). |

### MacBook (Asahi Linux) notes

By default Asahi Linux does not use the strip beside the notch, so the screen starts below it. To get the real notch look, enable the full panel with the kernel parameter `apple_dcp.show_notch=1`, then use macbook mode. Tune `notchWidth` and `notchHeight` until the black shape covers the camera housing. The values depend on the model and your scale factor. In macbook mode the open panel keeps its content below the camera area.

## Lyrics sources

Lyrics come from free, keyless, community-run services. They are third-party, so availability and accuracy are not guaranteed:

- [LyricsPlus](https://github.com/ibratabian17/YouLyPlus) (KPOE backend, via the `lyricsplus.binimum.org` and `lyricsplus.atomix.one` mirrors): Apple Music / Musixmatch / Spotify data, often with word timings.
- [LRCLIB](https://lrclib.net): open database of line-synced lyrics, used as the fallback.

Results are cached in memory per track. Nothing is sent except the track title, artist, album and duration.

## Credits

- Inspired by Apple's Dynamic Island and Apple Music's lyrics view.
- Started as a component for [MacShell](https://github.com/0-ss/MacShell), a macOS-like shell for Hyprland. This repository contains only the notch, and doesn't include MacShell code.

## License

[MIT](LICENSE) © 2026 Dio465
