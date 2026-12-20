# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.4.0] - 2026-12-20

### Added
- Open a folder (`⌘O`, drag-and-drop onto the window or Dock icon, or CLI) to start at its first photo in natural order.
- Camera RAW support (DNG, CR2, CR3, NEF, ARW, RAF, ORF, RW2, PEF and more) via LibRaw 0.22.3: embedded JPEG preview or half-size decode for the fit view, full AHD demosaic for 100% detail, export and print. EXIF camera info for TIFF-based RAW files.
- Move to Trash (`⌘⌫`) with an Undo toast and `⌘Z`, animated with slide transitions; optional confirmation and auto-advance in Settings.
- Configurable preloading of `0–10` photos on both sides of the current one.

### Changed
- README now links directly to the latest download.
- Decode errors and the export bit-depth summary are localized.

### Fixed
- Refuse RAW detail when LibRaw reports damaged sensor data.

## [0.3.1] - 2026-12-19

### Fixed
- Read EXIF metadata from AVIF files so the Info Overlay can display the camera, lens, shutter speed, and ISO.

### Changed
- Replaced the app icon with an eye containing a landscape.
- Updated the README viewer and zoom screenshots to show EXIF from an original AVIF photo.

## [0.3.0] - 2026-12-19

### Added
- Native photo printing (`⌘P`, File menu) with live print preview, **Fit to Page**, **Fill Page**, **100% (Actual Size)**, **Custom Scale** (10%–400% relative to fit), physical output dimension readout (`cm`/`in`), **Center on page**, full-resolution background loading, and HDR-to-SDR conversion.
- Multi-directional scroll/trackpad panning when zoomed (while keeping `⌘` + scroll wheel zoom anchored at the cursor).
- Minimalist Export sheet (`⇧⌘E`, File menu) supporting system-available **JPEG**, **PNG**, **TIFF** (8-bit/16-bit), **HEIC**, and **AVIF** formats, quality slider, resize presets (original or max edge `3840`/`2560`/`1920`/`1280` px), alpha flattening onto white for JPEG, and background encoding via `ImageExporter`.
- CPU-side ICC profile, CICP color tags, 10/12/16-bit, and gain-map HDR decoding (`CImageDecoder` + `ViewerCore`).
- HDR/EDR canvas presentation with a Settings toggle to disable extended dynamic range and tone-map to SDR.
- Full localization for all new UI strings and messages across all 8 supported languages (`EN`, `DE`, `FR`, `ES`, `PL`, `LT`, `NL`, `UA`).
- Unit tests for export formats, round-trip CPU decoding, resizing, alpha flattening, ICC/CICP/PQ headroom, and gain maps.

### Fixed
- Fixed compilation with the macOS 15 SDK / Xcode 16.4 (CI and release builds) by guarding macOS 26-only EDR layer APIs.
- Hardened CI dependency builds against stale CMake caches from relocated repository paths.
- Fixed print preview ignoring scaling changes by publishing KVO notifications from `PrintAccessoryViewController` and switching pagination to `.clip` with zero margins.
- Fixed print offset border on the left/top and off-center output by overriding `locationOfPrintRect(_:)` to return `.zero` and centering on the physical paper bounds.

### Changed
- Renamed the application, bundle identifier, and package from **Clearpane** (`lt.jonas.clearpane`) to **Akis** (`lt.jonas.akis`), with automatic one-time migration of existing user settings.
- Kept the toolbar lean and minimalistic by keeping Export and Print actions in the File menu with keyboard shortcuts only, and documented this rule in `AGENTS.md`.

## [0.2.0] - 2026-12-07

### Added
- Copy current photo to the clipboard via `⌘C`, Edit menu, or right-click context menu.
- Reveal current photo in Finder (`⇧⌘R`, toolbar button, or context menu).
- Customizable Lightroom-style info overlay (`I` key, `⌘I`, or toolbar button) showing up to 3 user-selected fields (camera, lens, shutter speed, aperture, ISO, focal length, date taken, dimensions, file size, file name) parsed directly in Swift without `ImageIO`.
- Tabbed Settings window (**General** and **Info Overlay** tabs) with live overlay preview.
- Photo switching transition options in Settings: **None**, **Fade**, **Slide Left / Right**, and **Slide Up / Down** (with Reduce Motion respected).
- Full-screen toolbar auto-hide option in Settings (reveals on mouse movement, stays hidden during arrow-key browsing).
- `⌘` + scroll wheel zoom anchored at the mouse cursor position.
- Minimalist centered loading indicator while decoding photos.
- Preload count can now be disabled (`0`) as well as configured from `1` to `10`.
- Full localization across all 8 supported languages (`EN`, `DE`, `FR`, `ES`, `PL`, `LT`, `NL`, `UA`).

### Changed
- Moved the transition toggle out of the main toolbar into Settings and moved the Settings button to the right side of the toolbar.

## [0.1.1] - 2026-11-30

### Changed
- Release builds are now Developer ID signed (hardened runtime) and notarized by Apple; app and DMG are stapled.

## [0.1.0] - 2026-11-30

### Added
- Native Swift/AppKit still-photo viewer (**Clearpane**) for macOS 15.0+ (`x86_64` and `arm64` Universal binary).
- CPU-only image decoding via `CImageDecoder`: `stb_image` (JPEG, PNG, BMP, TGA), `libwebp` (WebP), and `libavif` + `libaom` (AVIF).
- EXIF orientation (JPEG/WebP) and AVIF container transform (crop, rotation, mirror) support.
- Natural folder browsing (`←` / `→`, `Space`), drag-and-drop, and Finder "Open With" support.
- Pixel-accurate click-to-100% detail inspection with Retina scaling and bounded mouse panning.
- Optional 220 ms cross-dissolve transition (`⌘D`), respecting macOS Reduce Motion.
- Custom macOS Sequoia-style application icon (`AppIcon.icns`).
- Universal `.dmg` and `.zip` release packaging with `SHA256SUMS.txt` checksums.
- Standalone test suite (`make test`), AddressSanitizer support, and bundle verification (`make verify`).
