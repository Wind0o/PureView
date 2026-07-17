#!/usr/bin/env swift
import AppKit
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: set-default-image-viewer.swift /path/to/PureView.app\n", stderr)
    exit(2)
}

let appURL = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
guard FileManager.default.fileExists(atPath: appURL.path) else {
    fputs("App not found: \(appURL.path)\n", stderr)
    exit(2)
}

let identifiers = [
    "public.jpeg", "public.jpeg-2000", "public.png", "public.tiff",
    "com.compuserve.gif", "com.microsoft.bmp", "com.microsoft.ico",
    "org.webmproject.webp", "public.heic", "public.heif", "public.avif",
    "public.svg-image", "com.adobe.photoshop-image",
    "com.truevision.tga-image", "public.camera-raw-image",
    "com.adobe.raw-image", "com.ilm.openexr-image", "public.radiance"
]
let targetBundleIdentifier = Bundle(url: appURL)?.bundleIdentifier ?? "com.einek.pureview"

func defaultBundleIdentifier(for type: UTType) -> String? {
    guard let url = NSWorkspace.shared.urlForApplication(toOpen: type) else { return nil }
    return Bundle(url: url)?.bundleIdentifier
}

// macOS can require explicit consent for every file-type change. Never request
// types that are already correct, and do not request ICNS/JPEG XL: those UTIs
// are declared for Open With support but are not stable default-handler targets.
let types = identifiers
    .compactMap(UTType.init)
    .filter { defaultBundleIdentifier(for: $0) != targetBundleIdentifier }

guard !types.isEmpty else {
    print("Default image viewer already set: \(appURL.path)")
    exit(0)
}

var pending = Set(types.map(\.identifier))
for type in types {
    NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: type) { _ in
        DispatchQueue.main.async {
            pending.remove(type.identifier)
        }
    }
}

let deadline = Date(timeIntervalSinceNow: 600)
while !pending.isEmpty && Date() < deadline {
    RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
}

if !pending.isEmpty {
    for identifier in pending.sorted() {
        fputs("Timed out waiting for consent: \(identifier)\n", stderr)
    }
    exit(1)
}

let unresolved = types
    .filter { defaultBundleIdentifier(for: $0) != targetBundleIdentifier }
    .map(\.identifier)
if !unresolved.isEmpty {
    for identifier in unresolved {
        fputs("Failed to set default: \(identifier)\n", stderr)
    }
    exit(1)
}
print("Default image viewer: \(appURL.path)")
