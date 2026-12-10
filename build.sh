#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Notty"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
BUILD_DIR="$ROOT_DIR/.build-native/release"

echo "🔨 Building $APP_NAME in release mode..."
cd "$ROOT_DIR"
swift build -c release --disable-sandbox --build-system native --scratch-path "$ROOT_DIR/.build-native"

BIN_PATH="$BUILD_DIR/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    BIN_PATH="$(find "$ROOT_DIR/.build-native" -type f -name "$APP_NAME" -perm +111 | head -n 1)"
fi
if [[ ! -f "$BIN_PATH" ]]; then
    echo "❌ Binary not found at $BIN_PATH"
    exit 1
fi

echo "📦 Creating $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

echo "🎨 Generating AppIcon.icns..."
swift - "$APP_BUNDLE/Contents/Resources/AppIcon.icns" <<'EOF'
import AppKit

func renderIconPNG(px: Int) -> Data? {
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
    ) else { return nil }
    rep.size = NSSize(width: px, height: px)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: 0, y: 0, width: px, height: px)
    let corner = CGFloat(px) * 0.225

    let bgPath = NSBezierPath(
        roundedRect: rect.insetBy(dx: CGFloat(px) * 0.04, dy: CGFloat(px) * 0.04),
        xRadius: corner,
        yRadius: corner
    )
    let grad = NSGradient(
        starting: NSColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 1),
        ending: NSColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1)
    )
    grad?.draw(in: bgPath, angle: -90)

    NSColor(white: 1.0, alpha: 0.14).setStroke()
    bgPath.lineWidth = max(1, CGFloat(px) * 0.015)
    bgPath.stroke()

    let pillW = CGFloat(px) * 0.64
    let pillH = CGFloat(px) * 0.22
    let pillRect = NSRect(
        x: (CGFloat(px) - pillW) / 2,
        y: (CGFloat(px) - pillH) / 2,
        width: pillW,
        height: pillH
    )
    let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillH / 2, yRadius: pillH / 2)
    NSColor.black.setFill()
    pillPath.fill()

    pillPath.lineWidth = max(1.5, CGFloat(px) * 0.028)
    NSColor.systemCyan.withAlphaComponent(0.9).setStroke()
    pillPath.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let chunks: [(type: String, size: Int)] = [
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024)
]

var body = Data()
for item in chunks {
    if let png = renderIconPNG(px: item.size) {
        body.append(contentsOf: item.type.utf8)
        var len = UInt32(8 + png.count).bigEndian
        body.append(Data(bytes: &len, count: 4))
        body.append(png)
    }
}

var icns = Data("icns".utf8)
var totalLen = UInt32(8 + body.count).bigEndian
icns.append(Data(bytes: &totalLen, count: 4))
icns.append(body)

try icns.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
EOF

echo "🔏 Cleaning attributes and signing $APP_NAME.app..."
xattr -cr "$APP_BUNDLE" 2>/dev/null || true
codesign --force --deep --sign - "$APP_BUNDLE"

/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_BUNDLE" 2>/dev/null || true

echo "✅ Built executable app at: $APP_BUNDLE"
