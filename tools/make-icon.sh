#!/bin/bash
# Build App/AppIcon.icns from the source artwork App/AppIcon.png.
#
# App/AppIcon.png (the ThatKey keycap logo, 2000×2000) is the source of truth.
# This script downsamples it to every standard iconset size with `sips` and assembles the
# icns with `iconutil`. Self-contained and reproducible: edit App/AppIcon.png and re-run.
#
# Requires: sips, iconutil (both ship with macOS).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/App/AppIcon.png"
WORK="$(mktemp -d)"
ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
trap 'rm -rf "$WORK"' EXIT

if [ ! -f "$SRC" ]; then
  echo "ERROR: source artwork missing: $SRC" >&2
  exit 1
fi

echo "==> Rendering iconset PNGs from $SRC"
# Standard macOS iconset sizes (1x + @2x Retina). Source master is 2000×2000, so every
# size up to 512@2x (1024×1024) is pure downsampling.
for base in 16 32 128 256 512; do
  sips -z "$base" "$base" "$SRC" --out "$ICONSET/icon_${base}x${base}.png" >/dev/null
  retina=$((base * 2))
  sips -z "$retina" "$retina" "$SRC" --out "$ICONSET/icon_${base}x${base}@2x.png" >/dev/null
done

echo "==> Assembling AppIcon.icns"
iconutil -c icns "$ICONSET" -o "$ROOT/App/AppIcon.icns"
echo "==> Done: $ROOT/App/AppIcon.icns"

# The input-source picker / menu bar show a per-input-mode icon referenced from
# Info.plist (tsInputMode*IconFileKey). Rendering crisp 16×16 (+@2x 32×32) keycap
# glyphs keeps each mode (倉頡/速成/注音/拼音) legible and distinct in the menu bar.
echo "==> Rendering crisp input-mode TIFFs (ThatKey + Cangjie/Simplex/Zhuyin/Pinyin)"
swift - "$ROOT/App" <<'SWIFT'
import AppKit

let outDir = CommandLine.arguments[1]
let modes: [(name: String, label: String)] = [
    ("ThatKey", "T"),
    ("ThatKey-Cangjie", "倉"),
    ("ThatKey-Simplex", "速"),
    ("ThatKey-Zhuyin", "注"),
    ("ThatKey-Pinyin", "拼"),
]

func renderTIFF(label: String, scale: Int, to path: String) throws {
    let px = 16 * scale
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fatalError("Failed to create bitmap rep")
    }
    rep.size = NSSize(width: 16, height: 16)

    NSGraphicsContext.saveGraphicsState()
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Failed to create graphics context")
    }
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext

    // Draw in 16×16 point space
    let rect = CGRect(x: 1.0, y: 1.0, width: 14.0, height: 14.0)
    let pathObj = NSBezierPath(roundedRect: rect, xRadius: 3.2, yRadius: 3.2)

    // Warm ThatKey yellow keycap gradient
    let topColor = NSColor(calibratedRed: 0.99, green: 0.84, blue: 0.24, alpha: 1.0)
    let botColor = NSColor(calibratedRed: 0.90, green: 0.67, blue: 0.08, alpha: 1.0)
    if let gradient = NSGradient(starting: botColor, ending: topColor) {
        gradient.draw(in: pathObj, angle: 90)
    }

    // Subtle keycap border
    NSColor(calibratedRed: 0.55, green: 0.38, blue: 0.02, alpha: 0.85).setStroke()
    pathObj.lineWidth = 0.8
    pathObj.stroke()

    // Centered bold label
    let isASCII = label.unicodeScalars.allSatisfy { $0.isASCII }
    let fontName = isASCII ? "SFProRounded-Bold" : "PingFangTC-Semibold"
    let font = NSFont(name: fontName, size: isASCII ? 10.5 : 10.0)
        ?? NSFont.systemFont(ofSize: isASCII ? 10.5 : 10.0, weight: .bold)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor(calibratedRed: 0.11, green: 0.09, blue: 0.04, alpha: 1.0),
    ]
    let str = NSAttributedString(string: label, attributes: attrs)
    let textSize = str.size()
    let textOrigin = CGPoint(
        x: (16.0 - textSize.width) / 2.0,
        y: (16.0 - textSize.height) / 2.0 - (isASCII ? 0.2 : 0.4)
    )
    cg.saveGState()
    str.draw(at: textOrigin)
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.tiffRepresentation(using: .lzw, factor: 0) else {
        fatalError("Failed to encode TIFF")
    }
    try data.write(to: URL(fileURLWithPath: path))
}

for mode in modes {
    try renderTIFF(label: mode.label, scale: 1, to: "\(outDir)/\(mode.name).tiff")
    try renderTIFF(label: mode.label, scale: 2, to: "\(outDir)/\(mode.name)@2x.tiff")
}
SWIFT
echo "==> Done: $ROOT/App/ThatKey*.tiff"
