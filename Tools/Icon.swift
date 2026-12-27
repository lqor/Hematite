import AppKit

let input = URL(fileURLWithPath: "docs/assets/hematite.svg")
guard let image = NSImage(contentsOf: input) else { fatalError("Could not load icon") }
let folder = URL(fileURLWithPath: "build/Hematite.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
func length(_ n: Int) -> Data {
    var value = UInt32(n).bigEndian
    return withUnsafeBytes(of: &value) { Data($0) }
}
let types = [["icp4", "ic11"], ["icp5", "ic12"], ["ic07", "ic13"], ["ic08", "ic14"], ["ic09", "ic10"]]
var chunks = Data()
for (i, size) in [16, 32, 128, 256, 512].enumerated() {
    for scale in [1, 2] {
        let w = size * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: w, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(x: 0, y: 0, width: w, height: w))
        NSGraphicsContext.restoreGraphicsState()
        let png = bitmap.representation(using: .png, properties: [:])!
        chunks += Data(types[i][scale - 1].utf8) + length(png.count + 8) + png
        let suffix = scale == 1 ? "" : "@2x"
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}

try (Data("icns".utf8) + length(chunks.count + 8) + chunks).write(to: URL(fileURLWithPath: "build/Hematite.icns"))
