<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="PureView icon">
</p>

<h1 align="center">PureView</h1>

<p align="center">
  A fast, borderless, native image viewer for macOS.<br>
  原生、无边框、为快速翻图而生的 macOS 图片查看器。
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111827">
  <img alt="Swift 6.1" src="https://img.shields.io/badge/Swift-6.1-F05138">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple%20Silicon-optimized-5B5CE2">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/License-MIT-22C55E"></a>
</p>

## Overview / 项目说明

PureView is a dependency-light AppKit image viewer built around one interaction:
scroll to move through the current folder instantly, and hold `Control` while
scrolling to zoom around the pointer. The window follows the image aspect ratio,
so the image fills the window without black bars.

PureView 是一个轻量原生 AppKit 图片查看器：直接滚动鼠标即可快速切换当前文件夹中的图片，
按住 `Control` 滚动则以指针位置缩放。窗口始终匹配图片比例，普通窗口中没有黑边。

## Highlights / 核心体验

- Ordinary wheel up/down switches to the previous/next image.
- `Control` + wheel zooms around the pointer; pinch-to-zoom is also supported.
- The window keeps its top-left position while image proportions change.
- Direction-aware prefetching makes rapid folder browsing feel immediate.
- Preview-first ImageIO decoding upgrades to full resolution when zooming.
- Immersive fullscreen uses the same image as a dimmed fill background.
- No bottom status text, advertisements, analytics, accounts, or network service.
- Drag and drop, natural filename sorting, keyboard navigation, and Finder reveal.
- Can register itself as the default viewer for common image types.

## Controls / 操作

| Input | Action |
| --- | --- |
| Wheel up / down | Previous / next image |
| `Control` + wheel | Zoom around the pointer |
| Trackpad pinch | Zoom |
| Arrow keys / `Space` | Browse the folder |
| `+` / `-` | Zoom in / out |
| Drag while zoomed | Pan |
| Double-click | Enter fullscreen, or reset when zoomed |
| `Esc` / `⌘0` | Exit fullscreen or fit image |
| Move pointer to top | Reveal window controls |

## Formats / 格式

PureView declares JPEG, JPEG 2000, JPEG XL, PNG, GIF, TIFF, BMP, WebP,
HEIC/HEIF, AVIF, ICO, ICNS, SVG, PSD, TGA, OpenEXR, HDR, and camera RAW
associations. Actual decoding follows the ImageIO/AppKit decoders available in
the installed macOS version.

## Install / 安装

### Download a release / 下载发布版

Download `PureView-<version>-macOS.zip` from
[GitHub Releases](https://github.com/Wind0o/PureView/releases), unzip it, and
move `PureView.app` to `/Applications`.

The public build is ad-hoc signed and not notarized. On first launch, if macOS
shows a security warning, right-click `PureView.app` in Finder and choose
**Open**.

### Build from source / 从源码构建

Requirements: macOS 14+, Xcode command-line tools, Swift 6.1+.

```bash
git clone https://github.com/Wind0o/PureView.git
cd PureView
swift test
./Scripts/build-app.sh
open build/PureView.app
```

Install locally without changing current file associations:

```bash
./Scripts/install-local.sh
```

Explicitly request PureView as the default for supported common image types:

```bash
./Scripts/install-local.sh --set-default
```

Modern macOS may ask for consent when an app changes a file-type default.
PureView only requests types that are not already assigned to it, and it does
not repeatedly request ICNS or JPEG XL associations.

## Release package / 发布打包

```bash
./Scripts/package-release.sh
```

This creates:

- `dist/PureView-<version>-macOS.zip`
- `dist/PureView-<version>-macOS.zip.sha256`

Pushing a `v*` tag runs tests, builds the app on an Apple Silicon macOS runner,
and publishes both files through GitHub Actions.

## Performance design / 性能设计

- ImageIO decoding happens off the main thread.
- The preview size is aligned to the active display with zoom headroom.
- Stale decode requests are cancelled during rapid navigation.
- Four images ahead and two behind are prefetched based on direction.
- Interactive and prefetch work use separate operation queues.
- The cache is bounded from 384 MiB to 1 GiB based on physical memory.
- Full-resolution decoding starts only after zoom reaches 160%.
- Core Animation layers handle zoom and pan on high-refresh-rate displays.

## Architecture / 架构

```text
AppDelegate
└── ViewerWindowController
    ├── ImageCatalog
    ├── ImageDecodePipeline
    ├── WindowFramePlanner
    ├── ImageCanvasView
    └── ChromeOverlayView
```

PureView is local-first: it does not upload images, include telemetry, or depend
on a backend.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Changes are released under the
[MIT License](LICENSE).
