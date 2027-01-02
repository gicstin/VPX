# Changelog

All notable changes to this project are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.3] - 2027-01-02

### Added

- Live **3D Speaker Stage** and per-speaker **Visual Milk Waves** mode (`Off` / `Stage` / `Waves` in Quick Panel Audio, Settings Audio, Custom Quick Panel, and Quick Wheel Audio) with a reactive 360° horizon wave ring that brings side and rear bursts into peripheral view and a front-visible 3D stage crest showing the live layout and channel dots, smoothly fading when paused.
- Live audio channel layout badges (`2.0 Stereo`, `5.1 Surround`, `7.1 Surround`, `2.0 → Upmix 5.0`, `360° Ambisonic`) across the Quick Panel Audio tab, Quick Wheel Audio menu, and Stats overlay, plus live per-speaker metering on the 2D Spatial Stage radar.
- `360 EAC` and `360 Cube` presets in the Quick Panel, Format popover, and Quick Wheel Format menus.
- `Shift+Q` shortcut to toggle the Quick Panel directly.

### Changed

- Made the Quick Panel and its **Custom** tab (including **Lying down mode**) easier to find by labeling the Player Bar toolbar button **Quick**, opening to **Custom** by default on first open, adding a **Quick Panel** shortcut to Quick Wheel **View**, and renaming Quick Wheel **Posture** to **Lying down**.
- Added **VPX thinks** format detection info with a one-click **Apply** action directly in the Format popover and live **VPX thinks** hints in the Quick Wheel **Format** menu subtitle.
- Reordered the Quick Wheel **Audio** menu to include **Speakers** without shifting **Stereo** from the 3-o'clock position, and kept status badges visible on dense Quick Wheel submenus.

### Fixed

- Fixed renaming videos for format (including `360 EAC`, `360 Cube`, and compound tags such as `360EAC`, `EAC360`, and `360CUBE`) being overridden by cached picture-detection results or blocked on removable local drives, deduplicated repeated projection tags when suggesting rename targets, and restored the previous format cleanly on rename undo.
- Fixed hardware-decoded 10-bit videos (`P010`/`P016`) and cached seeks showing a large red/green or magenta/cyan checkerboard colour overlay, false software-decode switches, or brightness flashes across 10-bit decoder transitions.

## [0.2.2] - 2026-12-31

### Added

- Native support for JPEG XL (`.jxl`) photos, including high-detail, wide-color, HDR, transparent, and 360° panoramic images, with fast previews, thumbnails, and radio cover art.
- Automatic picture-based format detection that looks at the image or video itself (not just the filename) to recognize 2D, 3D, 180°, 360°, fisheye, and transparent background videos, and remembers results so files reopen quickly.
- **2D screen drag** option in VR (default **Flat slide**, or **Orbit**) with **Slide horizontal** and **Slide vertical** controls so you can slide a flat screen sideways or up and down without tilting it toward you; hold Grip + Trigger to angle it when needed, and Recenter or Reset brings it back to center.

### Changed

- Pressing Trigger or Left-click on Quick Wheel **Favourite** and **Recenter** now opens their **Bookmarks & Rating** and **View & Screen** submenus, matching every other submenu slice (holding and releasing still runs the quick action directly, and Grip still opens submenus or steps back).
- Added format detection details (**Filename**, **VPX thinks**, and **Apply detected**) and the visual **Format Guide** to the main **View → Format** page as well as the Quick Panel, added a **Details** shortcut inside the Quick Wheel **Format** submenu, renamed the Quick Wheel **Quick Bar** button to **Quick Panel**, and clarified the Player Bar Quick Panel tooltip and **Format details…** link.
- Clarified **Pan zoomed 2D videos with grip** tooltips and VR help prompts so they clearly state when grip pans inside a zoomed video or photo versus moving the screen.

### Fixed

- Automatically switches to software video decoding when graphics-card decoding cannot keep up with smooth playback (including high-resolution videos and wireless VR streaming), remembers your graphics card's limits across videos, keeps the on-screen playback indicator accurate after a switch, and keeps playback audio and video cleanly in sync during the handoff.
- Fixed subtitles staying unrotated, stretched, or pushed off the frame on rotated flat videos (both flat and curved screens), flipped videos, and the mini player.
- Fixed Quick Wheel **Quick Panel** and **Format → Details** getting immediately replaced by the main menu when opened while the menu was closed, and updated the Quick Wheel footer hint after navigating with clicks or triggers.
- Fixed VR flat screen dragging accidentally opening the seek bar or fighting with panel buttons, stopped angled screens from drifting closer or farther away at slide limits, and made **Recenter** and **Reset** cleanly restore both slide position and tilt on flat 2D videos and photos.
- Fixed format detection getting stuck on `"Analyzing picture…"`, applying video transparency masks to still photos, misclassifying photos shown over music as audio-only, or keeping stale format labels when switching photos over music.
- Fixed Quick Wheel playback speed labels, badges, subtitles, and status messages showing garbled speed text instead of clean values like `0.5×`–`2×`.
- Fixed Linux builds for JPEG XL photos so they work smoothly across Linux systems without needing newer system software.

## [0.2.1] - 2026-12-30

### Added

- Customizable **Custom** tab in the Quick Panel where you can pin and reorder up to 19 favourite controls (defaulting to live filename with Copy and Rename, Lying down mode, Environment/Passthrough, Rotate/spin, and Playback speed), reset to defaults, and include your layout in settings backups.
- Clearer **Format** details in the Quick Panel showing both what the filename suggests and what VPX detected, with a one-click **Apply detected** button when they differ.
- Collapsible visual **Format Guide** in the Quick Panel Format tab with live diagrams showing how each video layout looks in the raw frame versus in your headset, hover previews, and a 12-format clickable gallery (including separate 360° EAC and 360° Cube diagrams).
- **Reverse wrist twist rotation** option in VR Controls settings to flip the direction a wrist twist rotates the screen.

### Changed

- Renamed the 2D panning option to **Pan zoomed 2D videos with grip** with a clearer tooltip explaining the difference between panning inside a zoomed video and moving the screen.
- Tidied up the Desktop Quick Panel header, library Sort/Filter/Rating menus, and Custom tab checkboxes so labels stay readable without clipping even at larger text sizes.
- Faster visualizer gallery opening, cubemap photo grouping, and library card updates, plus less background work when menus or hover popups aren't moving.

### Fixed

- Made VR wrist-twist rotation smoother and more natural: twisting right now rotates 2D videos and photos right (matching 180° and 360° views), Lock Horizon is respected consistently, and jitter or sudden jumps while twisting are gone.
- Fixed VR 2D video panning so **Pan zoomed 2D videos with grip** pans smoothly inside the zoomed picture instead of working backwards, while normal screen dragging moves the screen cleanly around you.
- Kept the VR quick seek bar and overlays visible in front of rotated 2D videos.
- Fixed visual glitches with rotated 2D videos, tiled photos, Cinema room depth and horizon lighting, HDR brightness, and Chroma key colour picking.
- Eliminated audio static and distortion on tracks with different sample rates (such as 44.1 kHz and 96 kHz), fixed very slow playback speeds (down to 0.25×), and improved handling when audio format or speed changes mid-stream.
- Fixed bright highlights clipping in 8 music visualizers, improved visualizer timing and recovery, and fixed spatial audio preset picker sizing and automatic reloading when editing preset files.
- Fixed video format labels and quick-select buttons: 3D badges now show exact layouts (such as `180° SBS`, `360° OU`, and `Fisheye SBS`), the Quick Wheel shows real format names instead of "Custom", Swap Eyes is disabled in 2D/Mono mode, active preset buttons stay highlighted when clicked again, and ambiguous filenames no longer get guessed as 3D too early.
- Kept format shortcuts and badges working on photos while music plays, updated library card badges immediately when changing format, and respected saved transparency choices.
- Polished menus and controls across Desktop and VR: fixed clipped focus and hover outlines, brightened the favourite star on currently playing library cards, stopped sliders, switches, steppers, and drag controls from getting stuck when a window loses focus, and hid VR-only options from Desktop settings search.
- Improved the on-screen keyboard and Quick Panel controls: added missing symbol keys (`'`, `>`, `^`), fixed Backspace on selected text, improved narrow-window layout, and protected file renaming if the active file changes mid-edit.
- Fixed Mini Player and Desktop window issues: switching tracks cleanly resets open menus and drag states, toggling the Mini Player oscilloscope no longer changes the main visualizer setting, and restoring window size or fullscreen works more reliably.
- Fixed VR pointer, grabbing, and shortcut glitches, including two-hand resize handoffs, grabbing the floating music panel, closing the Quick Wheel on Desktop, and launching VPX with a specific file without it being replaced by your last played file.
- Fixed playback, subtitle, and bookmark reliability: cleaner resets when stopping music, cancelling opens, or looping A–B sections; fixed subtitle picker folder navigation, Hindi (`.hi.srt`) subtitle detection, and close-up 3D subtitle sizing; and fixed seek-bar bookmark hover sticking.
- Improved library, renaming, and media source reliability: safer file rename and undo with ratings preserved, cleaner handling of disc images, internet radio, DLNA, and web videos, safer library and settings backups (hiding passwords in saved links), and more reliable thumbnail and panorama caching.
- Fixed memory leaks, rare crashes, and freezes during seeking, fast panorama loading, hardware video decoding, and app shutdown, and lowered idle CPU usage while viewing videos.

## [0.2.0] - 2026-12-26

### Added

- Fast panorama browsing with instant previews that sharpen automatically when you pause, a memory cache for instant back-stepping, lookahead preloading (including in shuffle mode), faster hold-to-step browsing (`N`/`P`/`PageUp`/`PageDown` or VR thumbstick, hold `Shift` or Trigger for turbo), and `0–9`/`Home`/`End` jumps.
- Built-in media probing, thumbnail extraction, keyframe indexing, folder scanning, cover lookup, and natural sorting (no external `ffprobe`/`ffmpeg` launches).
- Windows hardware video decoding (`D3D11VA`/`DXVA2`) and native AV1/VP9 hardware decoding with automatic software fallback.
- OpenXR foveated rendering on supported headsets, plus an opaque VR screen path and a 2D video compositor layer.

### Changed

- Rebuilt 4K/8K video seeking with keyframe indexing, cached frames, and smoother scrubbing, cutting typical 8K seeks from seconds to milliseconds.
- Seek previews are now always on, sharper, and respond instantly from memory while scrubbing.
- Redesigned the VR floating seek bar into a gaze-aligned seek and pin dock with a larger preview card, jump-delta badge, live scrubbing, markers, fine-scrub ticks, haptics, thumbstick nudging, one-press `A`/`X` pinning, playback/pin/A–B loop buttons, and a direct Pin button on the VR player bar.
- Much faster panorama loading, cubemap opening, and folder scanning, with sharper image scaling, less edge ringing, and subtle sharpening for standard and HDR panoramas.
- Switched the interface to a dark neutral charcoal theme with clean hairline borders and removed the cursor-tracking spotlight glow.
- Refreshed the visualizer mini player, floating music mini player, popups, tooltips, Desktop seek previews, Spirit Level, Zoom Indicator, and Help Card to match the new look, with live accent updates.
- Replaced blocking full-screen loaders, search, keyboard, and file-picker overlays with a compact top status pill in fullscreen, non-blocking bottom banners in the menu, and floating sheets over soft scrims.
- Reorganized the stereo and studio music visualizers with refreshed low-poly meshes and more consistent quality scaling.
- Much faster app startup (~1.2 s to ~0.7 s), library scrolling, visualizer gallery loading, accent switching, and lower idle CPU, GPU, and VRAM usage.
- Smoother 8K and VR playback with faster shaders, automatic opaque mode for 360°/EAC/Cubemap videos, and major speedups across spatial audio, music analysis, HDR/EXR loading, media probing, and subtitles.

### Fixed

- Overhauled visualizer audio sync and beat detection so bass, kicks, snares, and hats stay locked to the music across refresh rates, speed changes, audio offsets, pauses, and seeks, with better fallback when beat maps drift.
- Fixed visual, framing, seam, color, preset-switch, and paused-redraw glitches across the music visualizers.
- Fixed a crash and heavy stutter on videos beyond hardware decoder limits (such as 12K 60fps) by falling back cleanly to software decoding and matching desktop frame pacing to the monitor's live refresh rate.
- Stopped VR 180°, 360°, fisheye, EAC, and cubemap panoramas and backgrounds from shifting or auto-recentering when you look around.
- Fixed VR seek bar hover label flicker, preview alignment, marker snapping, and seek-bubble tremor.
- Fixed top status pill centering, spacing, sizing, and truncation of long filenames.
- Fixed frosted menus, status pills, and radial overlays looking washed out over bright or white video.
- Fixed a stray VR controller laser appearing in Desktop VR/3D views and at startup.
- Fixed web videos overwriting saved resume positions and ensured paused playback saves immediately.
- Fixed crashes, stuck controls, laser visibility, radial menu glitches, stale tooltips, recycled card state, empty Desktop seek previews, and unintended resolution drops across VR and Desktop playback.
- Fixed navigation rail clicks over overlays, narrow-window virtual keyboard scaling, title bar dragging/resizing, 3D subtitle stability, Mini Player audio tracks, radial menu dismissal, image edge seams, stereo/alpha artifacts, and leftover video memory when switching to audio.
- Fixed library indexing/rename, network/DLNA/radio/remote-control, seek-preview/media-info cache, settings search, and hardware-decoding stability and memory bugs.

### Removed

- Removed redundant toggles by locking sensible defaults on: dithering, photo supersampling, auto-swap eyes, clock and level displays, cubemap-preferred 360° loading, Rubber Band time-stretching (with automatic fallback), and zoomed flat-video mouse panning on Desktop.
- Turned off automatic flat-3D subtitle depth adjustment by default and removed the legacy downmix-normalization toggle from Fine-tune sound.
- Replaced the advanced spatial-audio toggle with a collapsible `Fine-tune sound` section and combined the compact visualizer switches into a single `Off / Spectrum / Oscilloscope` control.
- Hid VR-only controls in Desktop mode across Settings and Quick Panel.

## [0.1.1] - 2026-12-10

### Added

- Overhauled the Quick Wheel with multi-level submenus for Format, Scene, View & Screen, Picture, Playback and Speed, Subtitles (including size and delay), Audio (Stereo Sound and Audio Tracks), Visuals (with an On/Off toggle, current preset name, Compact toggle, and Visuals Tune), and Bookmarks & Rating (1–5★), complete with live highlights and status badges.
- Added instant live preview in the Quick Wheel by pulling Trigger without closing the wheel, Grip to open submenus or step back, a clickable center Back button, desktop-specific control hints, and a pinned mode ("Keep quick wheel open (B/Y goes back)" in Controls settings, or by clicking the center hub) where B/Y steps back and closes from the root.
- Added true VR workspace resizing (70% to 185%) that expands the curved VR menu and rearranges library grids into more columns and rows while keeping cards and text crisp at the same physical size. Resize width and height independently with the subtle bottom-corner handles, or resize smoothly with a two-hand Grip spread, single-hand Grip + thumbstick up/down, the quick size pill in the VR sidebar, or the VR menu width and height controls under VR & headset settings.
- Added forward-facing calibration for Spatial Audio (Set Center and Reset in the 7.1 Spatial Stage card, plus Audio → Set Center in the Quick Wheel) so looking straight ahead and clicking sets your current direction as center and clears any preview offset.

### Fixed

- Fixed VR Quick Wheel pointing and selection so controller lasers, thumbstick aiming, pointer feedback, and Trigger/A/X confirmation work reliably while blocking unintended clicks behind the wheel.
- Stopped the other VR controller from stealing Quick Wheel aim, laser focus, or input when its pointer passes near the wheel while the active hand holds B/Y.
- Fixed Quick Wheel behaviour across modes: Visuals now cleanly turns the visualiser off and on (instead of cycling presets, while Next, Previous, and Random turn visuals back on automatically), playback, volume, mute, favourite, and rating controls work in music mode, releasing B/Y after using Trigger or a submenu no longer activates neighboring options, the wheel stays in front of closing menus and resize handles, and the desktop photo bar, cursor auto-hide, and seek previews stay out of the way while the wheel is open.
- Fixed VR panels (including the main menu, Quick Wheel, floating panels, and music controls) resetting to default size instead of keeping your chosen UI size when reopened, recentered, moved by hand, or following your view.
- Fixed the Quick Panel drifting out of bounds after resizing the VR workspace, and prevented grabbing with the other hand or cancelling a corner resize from hijacking the resize or leaving trigger and grip controls stuck.
- Fixed missing mute and unmute icons on the on-screen notification pill, and stopped duplicate VR timeline bars from appearing over photos and music.
- Removed glare and faint double video reflections on the curved VR menu panel, replacing them with a smooth, even ambient tint that matches the playing video across all playback modes.
- Smoothed sharp corners, jagged edges, and clipped shadow boxes across the VR gallery, floating VR panels (status pill, seek bar, and music controls), navigation and play buttons, media cards, hover highlights, progress bars, seek previews, and non-widescreen thumbnails.
- Fixed broken VR video scaling when closing the menu with the headset compositor layer option enabled, keeping 180° and 360° views accurate during field-of-view changes, preventing stutter while smoothly resizing flat screens, avoiding leftover overlays on unsupported headsets, and fixing VR subtitle sizing and vertical placement.
- Fixed the Cinema room and Panorama background popping in over 180° and 360° VR video when the headset compositor layer option is enabled, and fixed incorrect screen bounce lighting in the Cinema room with some videos.
- Fixed additional VR pointer issues: laser pointer thickness distortion, a stray cursor dot lingering in the corner after pointing away from a panel, pointer lag, and accidental clicks hitting a menu while it closes.

## [0.1.0] - 2026-12-09

### Added

- Custom borderless Desktop title bar with accent-tinted logo, live media title, non-focus-stealing minimize/maximize/restore/close controls, 8-edge resize handles, usable-area maximize with drag-to-restore, and automatic fade-out during idle playback.
- Spatial frosted glass shaders (`desktop_glass.gdshader`, `ui_panel.gdshader`) with rim sheen, pointer-tracking accent glow, and live ambient video/media tinting across the VR menu, Desktop menu, OSD, and radial quick-wheel.
- Dynamic media accent colour option (`Settings.dynamic_accent`) that extracts a vibrant accent from the playing media's artwork, paired with album-tinted glow in the floating music controls and automatic restoration when choosing a manual swatch.
- VR radial quick-wheel menu (`vr_radial_menu.gd`) opened by holding B/Y on a controller (or in Desktop) with 8 quick actions: Recenter, Passthrough, Format, Subtitles, Visuals, Bookmark, Favourite, and Cinema.
- Interactive 7.1 spatial audio stage radar (`spatial_stage.gd`) in Audio settings showing live head-tracked surround speaker rotation with drag-to-preview and double-click reset.
- 5-star media ratings across Library cards, the PlayerBar 5-star popover, the music controls panel, card context menu, and `Ctrl+1`–`Ctrl+5` (`Ctrl+0` to clear), with `Highest rated` sorting, `1★+`–`5★` minimum-rating filters, and settings/library backup persistence.
- Library tabs dropdown (`library_tabs.gd`) showing the open tab count with a searchable list of all tabs, and automatic hiding of inactive tab close buttons when the tab bar is crowded.
- Clickable `2D`/`3D` format badge quick-presets popover in the player bar and geometric projection icons on every format preset button in the Format page and Quick Panel.
- Collapsible navigation rail (`Settings.rail_collapsed`) that toggles between a pinned full rail and an icon-only rail expanding smoothly on hover.
- Peek-through slider tuning that dims the menu sheet while dragging picture and screen sliders so adjustments can be viewed live behind the menu.
- Media card enhancements including an animated equalizer bars badge on the currently playing item, smooth hover zoom and sheen, and a hover-scrub preview bar.
- Live fine-scrubbing scale gauge (`0.10×`–`1.00×`) and hovered bookmark/chapter highlighting on the VR floating seek bar.

### Changed

- Updated floating mini player scaling to resolve per-monitor display DPI across Windows, macOS, Wayland, and X11 (replacing the fixed `1.6×` UI scale) and re-fit smoothly when moving between displays.
- Promoted the VR player bar's now-playing title into a dedicated full-width header row so long titles remain readable without truncation, while keeping Desktop's compact two-row transport bar.
- Unified Desktop 2D video tilt with the Spirit Level (single Tilt axis driving `flat_rotation`), added `Ctrl+Left`/`Ctrl+Right` fine tilt and `Ctrl+Down` level shortcuts, and included flat rotation and mirror toggles in level, picture-position, and Picture resets.
- Improved Desktop UI and visualizer performance by setting Desktop UI supersampling to `1.0×`, throttling 3D visualizer quality/MSAA/resolution scale while covered by the Desktop menu, skipping oscilloscope capture when unused, and caching shared media card styles and materials.

### Fixed

- Fixed the floating music mini player in visualizer and photo view rendering greyed out and nearly invisible by removing nested `CLIP_CHILDREN_AND_DRAW` inside its `CanvasGroup` fade container and clipping the album glow and spectrum with rounded shader masks instead.
- Fixed 2D flat video panning and zoom clamping so panning stays bounded to the zoomed picture edges without exposing black voids at `1.0×` zoom and smoothly re-clamps when zooming out, while retaining full wrap panning on tiled photos.
- Fixed subtitle visibility and OSD clearance by preserving subtitle label height and scheduling full render passes when lifting subtitles above the OSD timeline, adding cull margins for curved/lifted screens, yielding OpenXR compositor video layers when native subtitle overlays are unavailable, and initializing embedded subtitles immediately at playback start without requiring a seek.
- Fixed VR pointer hover state leaking across `SubViewport` panels when retargeting or deactivating the pointer.

## [0.0.16] - 2026-12-06

### Added

- Adaptive Desktop and VR UI profiles (`VpxTheme.Profile`) that automatically switch typography, hit-target floors (38 px Desktop / 54 px VR), spacing, media card widths, and mode-specific controls without restarting.
- Progressive disclosure accordions (`Lens & crop`, `Rename from current format`, `Apps & web`, `Viewing profiles`, `Settings backup`, `Filename format guide`, and `VR & headset`) with automatic expansion when navigated to via Settings search.
- Inline sliders on continuous picture and screen controls (`Brightness`, `Gamma`, `Saturation`, `Curve`, `HDR exposure`, `Edge fade`) alongside tabular numeric steppers.
- Curved cylindrical VR menu panel (`1.8 × 1.112 m` at `1.85 m`, `1.9 m` radius, `55.7°` HFOV) with analytic ray-cylinder UV hit mapping, `0.35°` trigger-pull drag deadzone, and vertical fine-scrubbing damping on seek bars and sliders.
- VR-friendly proximity-widening scrollbar in Quick Panel and distinct icons across navigation rail, subtabs, and ±10 s transport controls.
- Watch by marker playback in Quick Panel Marks tab to play and loop only segments matching a chosen named bookmark or chapter, with highlighted ranges on the seek bar.
- 2D flat video rotation, continuous spin (`-180°` to `+180°`, plus `-90°` / `+90°` / `180°` / `0°` quick buttons and `Shift+R` / `Alt+R` shortcuts), and horizontal/vertical mirror toggles in Quick Panel (`Screen`) and Picture settings, with aspect-correct shader UVs, upright subtitles, and per-video persistence.
- Multiple seek/skip jump markers on the seek bar (up to 16 recent jumps, with the latest jump highlighted) instead of overwriting the single last jump.
- YouTube-style active chapter and marker name display in the transport bar, main seek bar hover bubble, VR floating seek bar, and Desktop OSD seek bar.
- Panorama background mode (`Background.PANORAMA`) allowing users to set any equirectangular panorama, 6-face cubemap, Radiance `.hdr`, or OpenEXR `.exr` image as their viewing scene with HDR exposure, scene brightness, horizontal rotation, library context-menu shortcut, settings backup, and viewing profile support.

### Changed

- Replaced the hover-expanding icon-only navigation rail with a stable, labeled navigation rail (`224 px` Desktop / `284 px` VR) with an active left accent bar and mode-aware filtering that hides VR-only `Passthrough` and headset settings in Desktop mode.
- Consolidated Library chrome from four stacked toolbars into two compact bars (auto-hiding the tab bar when only one tab is open) and collapsed the idle `PlayerBar`, reorganizing active playback controls into a two-row transport deck.
- Unified settings layout with `SectionCard` Common Region containers, consistent two-column label/control alignment (`ZoomControl` slider placed left of stepper), and WCAG 2.2 AA surface/text contrast tokens.
- Redesigned transient OSD into a compact top-center (Desktop) / lower-edge tilted (VR) pill with contextual icons, tabular timestamps, and smooth fade transitions.
- Simplified Media Cards to a three-point hierarchy (16:9 thumbnail with duration pill and resume bar, title, and single-line metadata) with VR-safe Star and play badge targets.
- Redesigned the Cinema viewing room with low-distraction matte acoustic walls, dark-walnut vertical pilasters, ceiling baffle beams, tiered velvet seating behind and flanking the viewer, front viewing apron, warm aisle guides, and smoothly dimming house lights that rise on pause and dim during playback.

### Fixed

- Spirit level `Tilt`, `Pitch`, and `Centre` tracks in the menu and Quick Panel can now be clicked, dragged, or double-clicked to adjust and zero picture orientation in Desktop view (and VR menus).
- Desktop menu viewport now scales crisply to the active window size (`97%` fill with integer HiDPI backing) instead of downscaling a fixed `1554 × 960` canvas with side margins and blur.
- Enlarged undersized VR hit targets (`SourceLeft`/`SourceRight`, media card Star and play badges, Quick Panel controls and scrollbar, and VR seek bar vertical hit zone).
- Added equal left padding to the player bar transport controls (`PrevButton`) to match its bottom padding across Desktop, VR, and text scaling profiles.
- Fixed rounded corner border aliasing/speckling on panels and cards by compositing translucent rim borders against their surface colour in `VpxTheme.outlined()`.
- Fixed bookmark dictionary suggestions collapsing to unreadable zero-width pills on the on-screen keyboard (`clip_text = true`), and added live dictionary suggestion chips and presets to the inline Quick Panel bookmark editor.
- Fixed seek bar marker hover dropping the preview bubble when crossing between the slider and marker sticky zone, clamped hover bubbles within viewport bounds, and added marker snapping and names to the VR floating seek bar and Desktop OSD seek bar.
- Fixed VR flat-3D subtitle double vision and blurriness by defaulting `Flat 3D depth in front of video` to `0.0 m` and `Keep clear of nearest flat 3D picture` to off (migrating existing v0.0.13–0.0.15 configs), capping max forward lift at `0.65 m` without double-adding depth, tightening `DepthProbe` outlier filtering (`MIN_COLUMNS = 4`, 25th percentile, stacked-below alpha mask support), resetting stale lift between cues/formats, and keeping subtitles visible when OpenXR compositor layers are active.
- Fixed curved screen ground shadow and bounce lighting in Cinema mode by sampling along the curved cylindrical screen arc with curved normals and analytic curved floor occlusion instead of a flat plane.

## [0.0.15] - 2026-11-22

### Added

- Stereo sound under Audio, off by default: Speakers turns stereo music and video into two virtual speakers in front of you (angle 20° to 60°, adjustable effect strength, tone-matched so centred sound and the overall loudness stay put), so each ear also hears the far side with a natural delay, level and softening instead of the hard left and right separation of headphones. Crossfeed narrows only the low-frequency stereo difference and adds a softened, slightly delayed bleed to the other ear, leaving centred sound and the mono sum exactly as recorded.
- Stereo sound has a fourth mode, Upmix: it finds the centre of a recording (voices, bass, solos) and its ambience, and plays them from five virtual speakers, a real centre in front and the ambience softened behind you. Centred sound comes out cleaner than with Speakers (no phantom-centre comb filtering), and mono recordings play from a true centre. Centre extraction and Ambience behind you each have a 0 to 100% control.
- Room reflections (0 to 100%) add six light early reflections, with the bass filtered out of them so low notes stay tight, to take sound out of your head. Virtual distance (0 to 100%) moves the speakers away: more treble rolloff (up to 6 dB) and more room together. Both work in every stereo mode and keep the overall loudness steady.
- Head width (13 to 22 cm, default 17.5) personalises the delay between your ears for all spatial sound: stereo speakers and upmix, 5.1 and 7.1.
- Bass translation (0 to 100%) adds harmonics of deep bass so small headphones and speakers hint at notes they cannot reproduce, without touching anything above 150 Hz.
- Soften highs (0 to 9 dB) gently rolls off the treble in either stereo mode, and the speakers can stay put or follow your head turns in a headset.
- Switching stereo sound on, off or between modes crossfades instead of clicking.

### Changed

- A warning now appears under Speed (in the menu and the quick panel) whenever the speed is not 1× and the audio time stretcher is on, saying that it lowers sound quality; Fast mode gets stronger wording. The speed button's tooltip says the same.
- Stereo speakers and crossfeed limit loud peaks with a clean look-ahead limiter (1.5 ms delay, 80 ms release) instead of a soft clip, so loud masters keep their shape.
- Crossfeed no longer lifts the stereo difference by up to 3 dB around 1 to 3 kHz; it now only narrows it.
- Changing playback speed with the high quality time stretcher no longer makes music 1.5 to 2.5 dB quieter; a 1.5 dB makeup gain and a 0.98 safety limiter now keep the level steady.
- Sample rate conversion (for example 44.1 kHz files on a 48 kHz output) uses a longer, sharper filter: flat to 20 kHz instead of drooping 0.5 dB, and 35 dB better rejection of images above the old cutoff.

### Fixed

- A single corrupt audio sample (NaN, infinity or a huge value from a damaged file or stream) no longer leaves the spatial and stereo processing stuck on garbage until the next seek.
- Spatial audio, crossfeed and speakers no longer stall or crackle after loud sound ends: tiny floating point values are flushed instead of slowing the processor down.
- Turning bass boost or treble softening on, off or changing it mid-playback no longer clicks.
- Spatial filters stay stable at unusual output sample rates (8 kHz to 192 kHz).

### Fixed

- Music without a visualizer no longer shows a dark blue backdrop (after a photo, a visualizer, or on tracks without album art); the background is pure black again.

## [0.0.14] - 2026-11-21

### Added

- Choose how surround and 360° sound is rendered under Audio: a Spatial sound preset picker with Current, Classic (the 0.0.10 sound, with its stronger sub level), Bass boost and Heavy bass, plus your own saved presets.
- Fine-tune sound exposes the sub (LFE) level, a bass shelf with adjustable range, surround level, head shadow, head delay, rear softening and a steady stereo downmix level; edits show as Modified, can be reset per value, and are saved with Save as… or Update.
- Saved presets live in `spatial_audio.cfg` in the VPX user data folder (Preset file shows it); every setting, plus extras such as rear cutoff and ear level difference, can be edited by hand and is picked up while the menu is open.

## [0.0.13] - 2026-11-09

### Added

- Recent now follows the Sort menu (Name, Newest, Largest, Play count, Last watched); opening Recent on Name switches it to Last watched.
- Flat view now works on Recent: it hides folders and lists only recently played files.
- A "Last watched" sort puts the most recently watched media first in folders, flat view, search and playlists; folders sort by last visit.
- In a headset, subtitles on flat 3D videos now float in front of the picture so they no longer clash with people or objects that pop out. "3D depth in front of video" sets the gap, and "Keep clear of nearest 3D picture" measures the closest part of the lower picture and moves the subtitles forward to stay in front of it.
- HDR panoramas: OpenEXR (.exr, every compression, scanline or tiled) and Radiance (.hdr) photos open as 360 images or cube-face sets at full resolution, up to 24K, kept in half-float on the GPU and tone-mapped for display. A new "HDR exposure" setting (Picture and quick panel) brightens or darkens them in EV steps, and Library thumbnails are tone-mapped too. Library cards and rows show an "EXR" or "HDR" badge so the same photo in both formats can be told apart.

### Fixed

- Hovering the seek bar near a bookmark or chapter now snaps the preview to it and shows its name, without needing a click.
- Stepping to a photo that takes a while to load no longer pops up the menu with a loading card; the current photo stays in view with a small "Loading image…" status, and the menu only opens if the photo fails.
- Viewing a 24K HDR panorama no longer pre-loads the previous and next HDR photos, which held about 2.3 GB of video memory each.
- While music plays over a photo, a close button on the music panel closes the photo and keeps the music playing.

## [0.0.12] - 2026-11-05

### Added

- Ctrl+R opens the menu on the Recent tab.
- Right-click a Library card, or press Menu or Shift+F10 on the focused one, for a menu: play or open it, add or remove it from favourites, show it in the file manager, copy its path, or remove it from Recent.
- Press I while a video plays to show its resolution, frame rate and decoder on the progress card, without opening the menu.
- Click the playing title or its thumbnail under the Library to open that file's folder and focus it, which helps when it was started from Recent, Favourites or a search.
- On the desktop, the mouse back and forward buttons go to the previous or next file while a video or song is open, and back goes up one folder while the Library is showing.
- Z and X shift subtitle timing 0.1 s earlier or later (Shift for 0.5 s) while a video plays, with the new delay shown on the progress card; the delay is remembered per video as before.
- Recent has a Clear recent button, pressed twice to confirm, that empties the list of recent folders and media. Favourites, resume positions and view counts stay.
- Jump to a time: press Ctrl+G or click the elapsed time under the seek bar, then type 1:23:45, 83:20, 90, 1h30m, +30, -1:00 or 50%. Unreadable input is reported and the menu closes after the jump when it hides on play.
- Pausing or resuming with Space, a click or the controller shows "Paused" or "Playing" on the progress card, so it no longer keeps a stale message such as the last volume level.
- Ctrl+O opens VPX's file picker to open a media file from any folder, or to load a subtitle for the playing video; the Library moves to the chosen file's folder, as with drag and drop.

### Changed

- Symbols such as the arrows ▲ ▼ ◀ ▶ → ⇧ ⌫ resolve through one named fallback font instead of a system font search for every label, which cuts the first visit of the Controls page from about 38 ms to 15 ms and the Format page from about 26 ms to 17 ms.
- The star on each visualiser scene preview uses the same star icons as the rest of the interface instead of text glyphs, which needed a fallback font per button and made the first opening of the scene gallery take 0.3 s.
- When the menu is narrow or the text size is large, the Library source tabs show only the active source's name and the others as icons, so Folder, Recent, Favourites, Places, Network and Discover fit without scrolling; hovering names them.
- Saving the library file (positions, favourites, view counts) no longer stalls the frame: the file is written by a worker, which cuts the frame-thread cost from about 23 ms to 6 ms for 4,000 saved files, every few seconds during playback.
- The window title leads with the playing file name, so the taskbar and window switcher show what is playing.
- Opening a music file without cover art no longer re-runs its thumbnail extraction every time while the file is unchanged.
- Changing any setting no longer refreshes the controls on menu pages that are not showing: each change costs about 60% less CPU, which helps while dragging sliders and holding steppers or controller sticks. Hidden pages catch up when opened.
- Start-up is about 0.75 s faster (2.31 s to 1.56 s until the third frame in a headless launch, and a third less CPU time): the menu page container is part of the scene instead of being re-parented, which re-entered every menu node, the visualiser scene gallery with its 111 preview tiles is built the first time it is opened instead of twice during start-up (that first opening takes about 0.06 s).
- Library filter buttons (Search, Flat view, Filter favourites, Unplayed) drop their text and keep their icons when the menu is narrow or the text size is large, so the row stays on one line and the file list gets about 60 px more height; hovering names them.
- Page tabs (Format, Picture, Position…) show the icon next to its label instead of at the far left of a wide pill.
- On/off switches line up with the right edge of the other setting controls instead of floating 25 px short of it.
- The collapsed side rail no longer shows a dark box behind its icons; its shadow now only appears while the rail is expanded.
- Tooltips no longer sit on a dark square box: the panel's shadow was being clipped to its rectangle.
- A stray speck of the "VPX" brand text no longer shows next to the logo in the collapsed side rail.
- The side rail's hover tooltips are hidden while it is expanded and already shows the labels.
- The in-app file picker no longer has a second "Back" button that only duplicated "Up"; Go uses an arrow instead of the 10-second skip icon.
- The seek and volume sliders have a taller grab area (52 px instead of 40) without changing the layout, making them easier to hit with the laser.
- Scrolling pages and lists, the quick panel and the settings search results fade out at the top and bottom edges while more content lies beyond, instead of cutting rows off; moving focus with the keyboard or controller scrolls the focused row clear of the fade.

### Fixed

- Focus outlines and hover highlights are no longer cut off at the left and right edges of the menu: first-column Library cards, the Library filter chips, the Up button, path crumbs, preset buttons, the quick panel's first buttons, the sound-visual scene previews, the settings search results and the side rail all keep their full outline.
- The current folder in the Library path bar is no longer cut off after launching with a large text size or changing it: crumb widths refit whenever the theme changes.
- The source title in the Library path bar (Recently played, Favourites, Places, Network) is centred with the Up button instead of sitting at the top.
- A folder row in the list view with no detail line centres its name instead of sitting at the top.
- Keyboard focus returns to the library card you were on, and starts on the first card, even when that card was built a moment earlier and could not take focus yet.
- Music files without cover art show an audio waveform on their library card instead of a film icon.
- A folder that was moved, renamed or unplugged says so, and one VPX cannot read says that, instead of one generic "cannot be opened" message.
- The log no longer prints an engine error at launch on machines without WiVRn.
- Library tab titles keep up to 300 px, so names like "Recently played" are no longer cut off.
- A long folder path no longer widens the menu past the window at large UI or text sizes; the path bar scrolls to the current folder instead.

## [0.0.11] - 2026-11-03

### Added

- Click a chapter mark on the timeline to jump to its start, and hover it to see the chapter name, matching bookmark pins.
- Opening media with the picture off the gaze recenters it, so a new video no longer opens where the menu was; offsets of a few degrees are kept.
- The Library remembers the scroll position of each folder, including network share folders, and returns to it when you come back.
- Show a session-start mark where this viewing session began, and a last-jump mark where you last seeked, in their own lane under the seek bar; both are clickable and named on hover.
- Scene change markers, off by default under Menu, Marks, Timeline: a background keyframe scan marks the biggest cuts as faint dots under the seek bar, cached per file, named on hover, and it stops when the setting is turned off.
- The bookmark-name keyboard suggests earlier bookmark names and common naming words as you type; click a suggestion to complete the current word.
- Downmix multichannel audio to mono under Audio & subs, alongside the existing stereo fold.

### Changed

- Bookmark pins and chapter marks on the timeline are easier to hit: clicks count anywhere in the seek bar row, with a wider grab radius, a steady pointing cursor while aiming, and a hover highlight on the targeted mark; the seek handle keeps priority so dragging still works.
- Seek previews use a per-file cache of keyframe thumbnails, built on first hover by a short keyframe-only pass, so the bubble shows a picture at once instead of spawning ffmpeg for every position; long or all-keyframe files are thinned to 600 tiles, the 60 most recent files are kept on disk, and files the cache cannot build still fall back to the per-position extraction.
- Spatial audio now defaults off on the desktop and on in VR; a manual change to the toggle is kept across sessions.

### Fixed

- Leaving fullscreen with a double click waits for the window to settle before restoring its size and resyncs the view, so the video and UI rescale instead of staying cropped.
- The end-of-video clock sits beside the title instead of inside the seek row, so the seek bar no longer shrinks when playback starts.
- Multichannel stereo downmix no longer plays about 5 dB too quiet, and LFE is folded in at a lower level.
- Binaural surround is less muffled: frontal sources keep their presence, fractional delays are interpolated more cleanly, and its level matches the stereo fold.

## [0.0.10] - 2026-11-01

### Added

- Drag and drop files onto the desktop window: media opens and the current Library tab moves to its folder, a folder opens in the Library, and a subtitle file loads onto the playing video.
- Floating mini player shows video subtitles above the controls, dropping to the picture bottom when idle, with a subtitle track menu and V to cycle tracks.

### Changed

- Cover mode plays video in a window matching its native aspect ratio instead of showing artwork.
- Video in the floating mini player fills the window with opaque black letterbox bars, with controls overlaid on a fade and hidden when idle.

### Fixed

- Desktop window letterbox bars no longer show the desktop behind them on Wayland, whatever the background setting.
- First seek in an MKV lands on the target at once, including while paused, instead of decoding forward from the start because the keyframe index was not loaded yet.

## [0.0.9] - 2026-10-25

### Added

- Add a square Cover mode with hover playback, volume, favourites and an expand action; add title-side favourites in the expanded float.
- Add a desktop-only floating mini player with artwork, video view, playback and volume controls, pin-on-top, and restoration of the full window.
- Add contextual tooltips for playback, library, settings, bookmarks, viewing profiles, keyboard and visualizer controls, with current actions for toggles.
- Adjust volume in 5% steps by hovering volume controls and using the mouse wheel or VR thumbstick; right-click to toggle mute, including the mini player.
- Add three 3D music worlds, Valley of Sources, Sound Cathedral and Deep Current, with a steady ground and horizon, sounds placed where they sit in the mix, and support in desktop mode.
- Analyse local music tracks in the background for beats, bars, sections, build-ups and drops so music scenes anticipate drops and land on the beat, with results cached for instant replay.
- Limit music scene flashes to at most three per second.

### Fixed

- Route mini music player and visualizer-picker tooltip text directly to the custom renderer so Godot cannot create native tooltip windows for those controls.
- Match the music mini player's visualizer-list button to its open state, restore consistent starred-filter backgrounds and icons, close the picker on collapse, and keep track-title tooltips current.

## [0.0.8] - 2026-10-24

### Added

- Double-click a Library item or click its play badge to start playback right away.
- Add a dice toggle beside the immersive visualizer favourite filter; previous and next shuffle the full list or filtered favourites without repeats, with dice icons and shared history across desktop and VR.
- Add Play count sorting with most-played videos and audio first, plus an Unplayed filter that combines with search, media filters and favourites and persists per Library tab.
- Restore desktop window size, position, monitor, maximized and fullscreen state after restart, fitting saved bounds to available screens.
- Restore open Library tabs, active tab, folders, filters, view modes and scroll positions after restart.
- Add browser-style Library tabs with independent folders, filters, view modes and scroll positions, plus new-tab, close-tab and tab-switching shortcuts.
- Show bookmark names when hovering yellow timeline pins and seek to their exact timestamps when clicked.
- Show watched icons and view counts for videos, and listened icons and listen counts for audio, once playback reaches 90% of the duration, including after seeking.
- Add a saved folder favourites filter that combines with search and media-type filters, including subfolders in Flat view and updating when favourites change.

### Fixed

- Hide playback speed controls for live sources and keep streams at normal speed, including after playing a file at another speed.
- Show the release version throughout the app and remove obsolete build numbering from packaging.

## [0.0.7] - 2026-10-24

### Fixed

- Enable HTTPS, TLS, secure RTMP, SRT and DASH in Linux builds, and verify bundled network protocols, encrypted playback and redirects before packaging.
- Open SFTP media through the desktop share backend instead of passing links to FFmpeg builds without SFTP support.

## [0.0.6] - 2026-10-22

### Fixed

- Include Ogg streams advertised as FLAC or Opus in their codec filters and quality badges instead of relying only on the directory's container label.

### Changed

- Batch visualizer spectral-history copies, reduce channel-history and stereo-analysis work, and skip remote playback-status polling without connected clients, with byte-equivalence, TCP and performance tests.
- Reduce settled panel updates, repeated screen shader writes, spectrum smoothing work, playback cleanup allocations and empty library-search processing, with performance and regression tests.

### Added

- Add a discovery quality filter for bitrate presets and audio codecs, including FLAC, MP3, AAC, Opus and Ogg.
- Show codec and bitrate quality badges on online-source cards and list rows, including discovered and saved radio stations.
- Add online radio discovery with popular and trending stations, station search, genre, country and language filters, one-click playback, saved stations and direct stream links.


## [0.0.5] - 2026-10-21

### Added

- Mark currently playing files and online sources with a play icon on gallery grid thumbnails, including background music, without polling or extra file reads.
- Add one-click Off, Subtle, Balanced and Vivid visualizer mixes directly to the desktop and VR mini player while music plays over images or panoramas.
- Restore immersive sound visualizer overlays over videos, images and panoramas, with saved visual opacity, backdrop dimming, atmosphere controls and Subtle, Balanced and Vivid mixes.

### Changed

- Skip settled spectrum smoothing and unchanged texture uploads, reduce audio-capture and oscilloscope work, and speed up panorama face parsing, with reference-equivalence and performance checks.
- Reduce music-player refresh work and visualizer analysis cost by caching unchanged picker and favourite state, reusing audio timing, and avoiding redundant directional calculations.
- Batch oscilloscope shading and cache visualizer colour gradients while preserving waveform appearance, resizing and palette updates.
- Reduce library grid idle work, cache date and size sort keys, and group panorama visibility decisions per cube set, with repeatable performance and regression checks.
- Collapse the mini player by clicking its album-art area, with an audio-icon fallback when artwork is missing, replacing the dedicated collapse button.

### Fixed

- Smooth 360° visualizer joins by closing waveform and spectral ribbon endpoints, matching loop colours and making sky patterns continuous across longitude seams.
- Fade the mini player as one composited panel so idle buttons, icons and labels retain consistent contrast.
- Remove the thick inset around collapsed album art and clip artwork to rounded corners in both music-player sizes.
- Make Next and Previous cycle through memorised online sources, preserving navigation order while opened-link history updates.
- Restore button clicks and the normal pointer after pasting through a text field's right-click menu, and after dismissing that menu.
- Preserve music and online-radio album art proportions in a square thumbnail in the main player bar.
- Notify the desktop UI viewport when the mouse enters or leaves, restoring mouse motion over virtual keyboard keys and clearing stale hover when the menu closes.

## [0.0.4] - 2026-10-20

### Added

- Live station metadata and album art in the music player, including now-playing updates and standard stream tags.
- Persistent opened-link history in Network, with duplicate links moved to the top when reopened.
- Play online radio and direct audio streams, including extensionless URLs, with station names and live playback controls.
- Independent visualizer zoom for desktop and VR, with scene-picker controls and keyboard, mouse and controller shortcuts.
- Repeatable rendered preset calibration compares music response, loudness range, highlight clipping and motion before selecting stronger defaults.
- Four native 3D adaptations of Geiss MilkDrop presets from projectM’s classic collection: Swirl 1, Starfish 1, Nautilus and Cosmic Dust 2, with audio response and picker previews.

### Changed

- Reduce idle music-player opacity to 30% while retaining full opacity on hover and during interaction.
- Consolidate the compact music visualizer toggle under immersive visualizer Controls, freeing header space in desktop and VR music players.
- Collapse visualizer settings behind a compact Controls toggle, giving scene previews the full gallery height by default.
- Apply measured response profiles automatically for immersive music presets while retaining global intensity, sensitivity and motion controls.

### Fixed

- Normalize live-radio timestamps and buffer network audio to prevent silence after broadcast timestamp jumps and avoid skipping audio after stalls.
- Stop inactive VR controllers from stealing desktop pointer hover and clicks on the link-entry Done button.

## [0.0.3] - 2026-10-19

### Added

- Star music visualizer presets and remember favorites and the compact global Starred only button beside Disable Visualisation, including filtered forward, backward and automatic scene changes.
- Announce published GitHub releases in Discord through a release-triggered workflow, including release changelogs and download links.
- Choose whether music grabs move the scene with spatial audio or move audio alone, with existing desktop and VR behavior retained by default.

### Changed

- Reduce all music visualisation previews to 160×90 and use lossy texture compression to shrink the packaged thumbnail atlas while retaining full-size picker cards.

### Fixed

- Release VR slider drags outside panels and retain pointer capture across panels and tracking loss.
- Cancel and replace network-share connections immediately, with helper deadlines and stale-result protection.
- Keep favourites, recent locations, drive discovery and folder navigation responsive during unavailable filesystem reads, preserving unavailable saved entries.
- Keep ISO inspection and mounting responsive, with cancellable progress, helper timeouts and stale-result protection.
- Keep file pickers responsive during slow directory reads, path checks and cancellation.
- Contain settings import/export keyboard focus and shortcuts, and close the picker with one Escape.
- Commit keyboard timeline changes without duplicate drag seeks or seeks into replacement media.
- Offer software decoding recovery for damaged local videos instead of reporting a network connection failure.
- Keep sidebar tab highlights evenly inset and fully rounded when collapsed or expanded, with centered collapsed icons and no left-only accent border.
- Allow Grip + A / X to toggle music favourites during visualization, matching the shortcut help.
- Use direct Spectrum and Oscilloscope buttons for compact music display selection so both styles can be selected inside the VR panel.
- Keep the music visual selector open after choosing a scene so users can finish selecting before closing it.
- Remove the duplicate Music scene entry from VR shortcut help when the active shortcut already cycles music scenes.
- Size the expanded navigation sidebar to fit its labels at larger text sizes, preventing Search settings from clipping.

## [0.0.2] - 2026-10-18

### Added

- Ten immersive studio visualisation presets for stereo spectrum, phase, channel history, frequency panning, transients and L/R spectral differences, mid/side waveforms, correlation history and pan trails, with scene previews.
- Rename bookmarks and reuse previous names across media, with desktop and VR text entry.
- Scene thumbnails and a visual music scene picker in desktop and VR music controls and settings.

### Changed

- Move studio visualisation guides into wrapped dropdown hover information boxes and remove permanent labels from the visual scenes.
- Make the scene dropdown taller and scale previews to the full card width while preserving their aspect ratio.
- Expand the mini-player scene dropdown to its full content width, rename its off action to Disable Visualisation and keep preview captions readable on bright accent colours.
- Combine immersive music enablement and scene selection in one compact button, with previews only in the dropdown and a pinned Disabled entry.
- Cycle music scenes with F / Shift+F and VR format shortcuts during audio playback, with the current scene shown in shortcut feedback.

### Removed

- Immersive music visualiser overlays over photos and panoramas, including their setting.

### Fixed

- Preserve album-cover proportions in the collapsed music player and regenerate stretched cached audio thumbnails.
- Keep the immersive selector visible in the music mini player over photos and panoramas; selecting a scene replaces the image while music continues.
- Keep saved subtitle sizes editable and restore them only when changing format.
- Preserve language and forced subtitle suffixes, Subs-folder subtitles and nested subtitle discovery through rename, undo and recovery.
- Match external subtitles at media-name boundaries instead of attaching files belonging to another movie with a shared prefix.
- Update renamed photo paths and cached source state so cancellation cannot restore a removed filename.
- Bind background music track controls and restore saved track choices and delays while photos remain displayed.
- Honor end-of-track sleep before repeat or next-track actions for music playing over photos.
- Restore the selected embedded subtitle by stream ID and external subtitles by file path.
- Keep stereo visual histories and oscilloscope gain consistent across frame rates.
- Use shared stereo levels and loudness for native and fallback visual analysis while retaining native surround directions.
- Apply visual timing to spectrum, loudness and waveform history consistently, with advance limited to available output latency.
- Report and control background music through the remote API while photos remain displayed.
- Keep immersive and compact music visualisers driven by music levels independently of playback volume, mute and sleep fade, including fallback spectrum and oscilloscope analysis.
- Restore live fallback spectrum analysis after installing the waveform capture effect.
- Keep mounted-share file checks, media preparation, image discovery and subtitle loading off the playback UI thread.
- Preserve a requested media replacement when the previous track finishes during opening.
- Apply remote open commands with their requested start time and pause state, including transport updates during opening.
- Keep remote-control clients from blocking playback with bounded, nonblocking status writes.
- Stop playlist navigation safely when empty or unavailable folders exhaust the available entries.
- Retry stalled background music from its original source and options after browsing photos.
- Apply decoder-mode changes consistently while preserving explicit command-line and environment overrides.
- Keep network stream opening, cancellation and shutdown responsive with asynchronous connection setup and bounded, cancellable decoder I/O.
- Detect stalled video and background music from decoded media progress, restore playback after temporary stalls, and offer recovery when a connection stops responding.

## [0.0.1] - 2026-10-18

Initial public release.

### Added

- Windows and Linux x86_64 packages with OpenXR VR support and desktop mode.
- Video playback with hardware decoding, automatic software fallback, 10-bit video and HDR tone mapping.
- Flat and curved cinema screens, video-lit cinema room and passthrough.
- 2D, side-by-side and over-under 3D, Apple spatial video, 180° / 360°, fisheye, EAC and cubemap video and photos.
- Audio playback with music over photos, head-tracked audio, dialogue boost, volume levelling and night mode.
- Fully immersive VR music visualiser, audio-reactive 3D scenes and adjustable quality, intensity, depth sensitivity, motion and timing.
- Media library with thumbnails, grid and list views, subfolder browsing, search, favourites, recent files and saved playback positions.
- Local files, network shares, DLNA media servers and web-video playback through an optional helper.
- Embedded and external subtitles, chapters, bookmarks, A–B looping and seek previews.
- Pitch-corrected 0.5–2× playback speed, shuffle, repeat and sleep timer.
- Picture, projection and stereo controls with per-file settings, zoom, horizon levelling and named viewing profiles.
- Customisable VR controller shortcuts, recentering, settings search, on-screen keyboard and adjustable interface and text sizes.
- Settings backup and restore, format-based file renaming with undo, and playback recovery controls.
