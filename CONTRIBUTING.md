# Contributing

PureView is a small native AppKit project. Focused fixes and performance
improvements are welcome.

## Development

Requirements:

- macOS 14 or later
- Xcode command-line tools with Swift 6.1 or later

Run the local validation loop:

```bash
swift test
./Scripts/build-app.sh
codesign --verify --deep --strict --verbose=2 build/PureView.app
```

## Pull requests

- Keep the viewer local-first and dependency-light.
- Preserve ordinary-wheel navigation and `Control` + wheel zoom.
- Include tests for navigation, decode planning, or window geometry changes.
- Do not commit `.build/`, `build/`, `dist/`, or user images.
