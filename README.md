<div align="center">

# VPX — Multimedia Player for XR

A fast video, audio and panorama player for Windows and Linux, with source available.
Use it on desktop or in VR. Music can play over photos or with reactive 3D visualisers.

[![Release](https://img.shields.io/github/v/release/gicstin/VPX?style=flat-square&color=4a8fff&label=latest)](https://github.com/gicstin/VPX/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/gicstin/VPX/total?style=flat-square&color=4a8fff&label=downloads)](https://github.com/gicstin/VPX/releases)
[![Discord](https://img.shields.io/badge/Discord-Join-5865F2?style=flat-square&logo=discord&logoColor=white)](https://discord.gg/uWmA64xdnr)

[![Download for Windows](https://img.shields.io/badge/Windows-Download_EXE-4a8fff?style=for-the-badge)](https://github.com/gicstin/VPX/releases/latest/download/VPX-windows-x86_64.exe)
[![Download for Linux](https://img.shields.io/badge/Linux-Download_AppImage-4a8fff?style=for-the-badge)](https://github.com/gicstin/VPX/releases/latest/download/VPX-linux-x86_64.AppImage)

[All releases](https://github.com/gicstin/VPX/releases) · [Changelog](CHANGELOG.md) · [Report a bug](https://github.com/gicstin/VPX/issues/new?title=Bug%20report%3A%20) · [Request a feature](https://github.com/gicstin/VPX/issues/new?title=Feature%20request%3A%20)

</div>

![VPX library gallery with videos, music, photos and panoramas](docs/images/vpx-library.png)

## What it does

| Music & visuals | Video & panoramas | Library & playback |
| --- | --- | --- |
| 113 reactive 3D music visualiser scenes | Flat or curved cinema screen; panorama background scene (equirectangular, 6-face cubemap, `.hdr`, `.exr`) | Local files, network shares, DLNA, radio and web links |
| Audio-synced beat, bass, frequency and stereo-position response | 180° / 360°, fisheye, EAC, cubemaps; 2D, SBS / over-under 3D and Apple spatial video | Built-in probing, thumbnails, keyframe indexing and folder scanning (no external `ffprobe`/`ffmpeg` launches) |
| Compact `Off / Spectrum / Oscilloscope` display over photos | Keyframe-indexed 4K/8K seeking with instant memory-cached seek previews | Tabs dropdown, search, favourites, 5-star ratings and resume |
| AC3, DTS, multichannel FLAC, MP3, WAV, AAC, Ogg / Opus and more through FFmpeg | Hardware decoding with auto software fallback (incl. Windows `D3D11VA`/`DXVA2` and AV1/VP9), 10-bit and HDR tone mapping | Fast panorama browsing with instant previews, lookahead cache and turbo hold-to-step |
| Customisable **Stereo sound** for headphones (`Speakers`, `Crossfeed`, `Upmix`) | OpenXR foveated rendering, opaque 360°/EAC/cubemap path and 2D compositor layer | Subtitles, chapters, bookmarks, watch-by-marker, A–B loops, shuffle, repeat, 0.5–2× speed and sleep timer |

### Multichannel, stereo & 3D audio

Play surround-sound music and video, including AC3 (Dolby Digital), DTS and multichannel FLAC files from DVD and Blu-ray music collections.

- **Spatial audio** (under **Audio & subs**) renders 5.1 / 7.1 surround as virtual speakers around the screen and rotates 360° ambisonic sound as you turn your head in VR. Use the interactive **7.1 Spatial Stage** radar and **Set Center** to calibrate forward direction.
- **Stereo sound** eases hard left/right headphone separation with **Speakers** (virtual front speakers), **Crossfeed** (subtle delayed blend) or **Upmix** (five-speaker centre and ambience extraction), plus **Soften highs**, **Room reflections**, **Virtual distance**, **Head width**, **Bass translation** and collapsible **Fine-tune sound** controls.

### VR & desktop interface

- **VR Quick Wheel:** hold **B / Y** (or **Q** on Desktop) for multi-level menus covering Format, Scene, View & Screen, Picture, Playback & Speed, Subtitles, Audio, Visuals, and Bookmarks & Rating. Pull **Trigger** to preview live without closing, use **Grip** to open submenus or step back, or click the centre hub to pin it open.
- **VR seek & pin dock:** gaze-aligned floating seek bar with larger preview cards, jump-delta badge, fine-scrub ticks, haptics, thumbstick nudging, marker snapping, one-press **A / X** pinning, and A–B loop controls.
- **Resizable curved VR workspace:** scale width and height from **70% to 185%** with bottom-corner handles, two-hand **Grip** spread, **Grip + thumbstick ▲/▼**, the sidebar size pill, or **VR & headset** settings.
- **Desktop & theme:** dark neutral charcoal interface with clean hairline borders, optional dynamic media accent, collapsible navigation rail, custom borderless title bar, DPI-aware floating mini player, and non-blocking top status pill / floating sheets.

## Start playing

1. Download the **x86_64** package above. Windows: run the `.exe`. Linux: make the AppImage executable, then launch it:

   ```bash
   chmod +x VPX-linux-x86_64.AppImage
   ./VPX-linux-x86_64.AppImage
   ```

2. For VR, start your **OpenXR runtime** first. VPX uses desktop mode when VR is unavailable; **Enter VR / Exit VR** switches modes.
3. Open a folder or file from **Library**.

Linux requires **glibc 2.38+**.

To use the music visualiser, play an audio file and open a scene from the floating player or **Audio & subs → Immersive sound visuals**. Switch scenes with the player's style buttons or a short thumbstick click in VR. Set the compact overlay (`Off` / `Spectrum` / `Oscilloscope`) in the picker to view visuals over photos.

## Screenshots

<details>
<summary><strong>Video, cinema, panoramas and 3D formats</strong></summary>

| Video with subtitles | Curved cinema screen · scene preview |
| --- | --- |
| ![Video playing with an external subtitle track](docs/images/vpx-video.png) | ![Curved video screen inside the video-lit cinema room](docs/images/vpx-cinema.png) |

| 360° panorama | 2D, 3D and VR formats |
| --- | --- |
| ![Looking around a full 360-degree landscape panorama](docs/images/vpx-panorama.png) | ![Projection and stereo controls for flat, 3D, 180-degree and 360-degree media](docs/images/vpx-format.png) |

</details>

<details>
<summary><strong>Music over photos and immersive visuals</strong></summary>

| Music over a photo | Immersive VR music visualiser |
| --- | --- |
| ![Independent music player and compact oscilloscope over a photo](docs/images/vpx-music-oscilloscope.png) | ![Neon Mirror immersive scene captured during music playback](docs/images/vpx-neon-mirror.png) |

Neon Mirror during playback. You can also use the compact spectrum or oscilloscope while viewing photos.

</details>

Sample imagery: [NASA](https://images.nasa.gov/) and [Poly Haven](https://polyhaven.com/a/kloppenheim_06). Screenshots captured on an earlier UI theme.

## Controls & help

<details>
<summary><strong>Quick controls</strong></summary>

| Action | VR | Desktop |
| --- | --- | --- |
| Select / seek dock | Trigger | Left click |
| Menu / Quick wheel | Tap **B / Y** · hold for Quick wheel | **Esc** (menu) · hold **Q** (Quick wheel) |
| Play / pause · pin | **A / X** (also drops/removes pin on timeline) | **Space** / **K** |
| Seek / photo browse | Stick ◀ / ▶ (hold to speed up) | ← / →; **Shift** for ±1 min or turbo browse |
| Fast photo jump | — | **N / P**, **PageUp / PageDown**, **0–9**, **Home / End** |
| Volume / scroll | Stick ▲ / ▼ | ↑ / ↓ or mouse wheel |
| Recenter | Hold stick click 1 s | **R** |
| Look around | Turn your head | Drag with mouse |
| Next music scene | Short stick click | Player's style buttons |
| Resize VR menu | Corner handles · two-hand Grip · Grip + ▲ / ▼ | — |
| Rotate / tilt / rate | Quick wheel / Grip + trigger + move | **Shift+R / Alt+R** · **Ctrl+←/→** · **Ctrl+↓** · **Ctrl+1–5 / 0** |

Use the **floating music player** for music transport, volume and visualiser switching. Press **F1** on Desktop for the full shortcut sheet, or check **Settings → Controls** for VR bindings. Picture and format settings are saved per file.

</details>

<details>
<summary><strong>Playback help</strong></summary>

- **Wrong projection or 3D layout:** choose the matching preset in **Video → Format** or the player bar's `2D`/`3D` badge.
- **Playback struggles:** try another decoding mode under **Settings → General**. Hardware decoding falls back automatically to software when a video exceeds decoder limits.
- **Web videos:** install the web-video helper from **Settings → General** when needed.
- **Report a bug:** include the VPX version, OS, VR setup and steps to reproduce. Check [existing issues](https://github.com/gicstin/VPX/issues) first.

</details>

Bug reports, testing and code contributions are welcome. If something is missing or broken, [open an issue](https://github.com/gicstin/VPX/issues) or [send a pull request](https://github.com/gicstin/VPX/pulls).

**License:** [PolyForm Noncommercial 1.0.0](LICENSE) for VPX. EIRTeam.FFmpeg retains its [MIT license](addons/ffmpeg/LICENSE); other dependencies retain their own licenses.

**VPX is free for noncommercial purposes.**
