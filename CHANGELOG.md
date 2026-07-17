# Changelog

All notable changes to PureView are documented here.

## 0.3.0 - 2026-07-17

### Added

- Production macOS app icon and complete public-release metadata.
- GitHub Actions validation and tagged-release automation.
- Repeatable ZIP packaging with a SHA-256 checksum.
- In-app interaction help and GitHub project links.
- JPEG XL and Apple ICNS document associations.
- Consent-safe default-app setup that skips existing and unsupported handlers.

### Improved

- M4-oriented ImageIO decoding, directional prefetching, memory-aware caching,
  and Core Animation rendering.
- Fast wheel navigation with stale-request cancellation.
- Immersive fullscreen presentation without black bars.
- Stable top-left window anchoring while switching between image aspect ratios.

## 0.2.1 - 2026-07-17

- Fixed window drift when switching between portrait, square, and landscape
  images.

## 0.2.0 - 2026-07-17

- Added the optimized preview-to-full-resolution decode pipeline.
- Added immersive fullscreen and cursor auto-hide.
- Removed the bottom status text and accelerated image navigation.

## 0.1.0 - 2026-07-16

- Initial native AppKit image viewer.
