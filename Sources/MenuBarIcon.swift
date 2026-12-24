import AppKit

enum MenuBarIcon {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 128
        return cache
    }()

    static func image(for item: MenuBarItemInfo) -> NSImage {
        let key = "\(item.pid):\(item.bundleIdentifier ?? item.name)" as NSString
        if let image = cache.object(forKey: key) { return image }
        let image = statusTemplate(for: item) ?? template(item.icon, name: item.name)
        cache.setObject(image, forKey: key)
        return image
    }

    private static func statusTemplate(for item: MenuBarItemInfo) -> NSImage? {
        guard let id = item.bundleIdentifier, !id.contains("/") else { return nil }
        let bundled = Bundle.main.url(forResource: id, withExtension: "png", subdirectory: "MenuBarIcons")
        let resources = NSRunningApplication(processIdentifier: item.pid)?.bundleURL?
            .appendingPathComponent("Contents/Resources")
        let names = ["statusicon.tiff", "menu_icon@2x.png", "StatusBarIconTemplate.png",
                     "MenuBarIconTemplate.png", "trayTemplate@2x.png", "trayTemplate.png", "statusIconTemplate.png",
                     "app.asar.unpacked/resources/trayTemplate@2x.png",
                     "app.asar.unpacked/resources/trayTemplate.png"]
        let local = names.compactMap { resources?.appendingPathComponent($0) }
        guard let url = ([bundled].compactMap { $0 } + local).first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let icon = NSImage(contentsOf: url), icon.size.width > 0, icon.size.height > 0 else { return nil }
        let scale = min(21 / icon.size.width, 18 / icon.size.height)
        icon.size = NSSize(width: icon.size.width * scale, height: icon.size.height * scale)
        icon.isTemplate = true
        return icon
    }

    // AppKit tints template images using alpha alone. Strip a uniform app-icon
    // background first so a white tile (e.g. QQ) doesn't become a solid square.
    static func template(_ icon: NSImage, name: String) -> NSImage {
        if let source = icon.cgImage(forProposedRect: nil, context: nil, hints: nil),
           let mask = silhouette(source) {
            let scale = min(21 / CGFloat(mask.width), 18 / CGFloat(mask.height))
            let image = NSImage(cgImage: mask, size: NSSize(width: CGFloat(mask.width) * scale,
                                                           height: CGFloat(mask.height) * scale))
            image.isTemplate = true
            return image
        }
        // For a flat tile with no recoverable mark, keep a distinct, legible glyph.
        let size = NSSize(width: 18, height: 18)
        let label = String(name.first ?? "?").uppercased()
        let glyph = NSImage(size: size, flipped: false) { rect in
            let text = NSAttributedString(string: label, attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: NSColor.black
            ])
            text.draw(at: NSPoint(x: (rect.width - text.size().width) / 2, y: (rect.height - text.size().height) / 2))
            return true
        }
        glyph.isTemplate = true
        return glyph
    }

    static func silhouette(_ source: CGImage) -> CGImage? {
        let n = 96
        guard let context = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8,
                                      bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.interpolationQuality = .high
        let scale = min(CGFloat(n) / CGFloat(source.width), CGFloat(n) / CGFloat(source.height))
        let width = CGFloat(source.width) * scale
        let height = CGFloat(source.height) * scale
        context.draw(source, in: CGRect(x: (CGFloat(n) - width) / 2, y: (CGFloat(n) - height) / 2,
                                        width: width, height: height))
        let pixels = 0..<(n * n)
        let original = pixels.map { data[$0 * 4 + 3] }
        guard let minX = (0..<n).first(where: { x in (0..<n).contains { original[$0 * n + x] > 180 } }),
              let maxX = (0..<n).last(where: { x in (0..<n).contains { original[$0 * n + x] > 180 } }),
              let minY = (0..<n).first(where: { y in (0..<n).contains { original[y * n + $0] > 180 } }),
              let maxY = (0..<n).last(where: { y in (0..<n).contains { original[y * n + $0] > 180 } }) else { return nil }

        let insetX = max(1, (maxX - minX) / 12)
        let insetY = max(1, (maxY - minY) / 12)
        let edge = (2...6).flatMap { step -> [Int] in
            let x = minX + (maxX - minX) * step / 8
            let y = minY + (maxY - minY) * step / 8
            return [(minY + insetY) * n + x, (maxY - insetY) * n + x,
                    y * n + minX + insetX, y * n + maxX - insetX]
        }.filter { original[$0] > 230 }

        func channel(_ i: Int, _ c: Int) -> Int {
            Int(data[i * 4 + c]) * 255 / max(1, Int(original[i]))
        }
        let background = (0..<3).map { c in
            let values = edge.map { channel($0, c) }.sorted()
            return values.isEmpty ? 0 : values[values.count / 2]
        }
        func distance(_ i: Int) -> Int {
            (0..<3).map { abs(channel(i, $0) - background[$0]) }.max() ?? 0
        }

        let area = (maxX - minX + 1) * (maxY - minY + 1)
        let solid = original.filter { $0 > 180 }.count
        var mask = original
        if solid * 100 > area * 70 && edge.count >= 14 {
            // Full tiles, including circles, need their artwork isolated by color.
            // Reject masks that still cover most of the tile or have too little detail.
            let edgeDistances = edge.map(distance).sorted()
            let threshold = max(34, edgeDistances[edgeDistances.count * 3 / 4] + 18)
            let foreground = pixels.map { i -> UInt8 in
                guard original[i] > 180 else { return 0 }
                return UInt8(clamping: (distance(i) - threshold) * 5)
            }
            let detail = foreground.filter { $0 > 100 }.count
            guard detail > max(22, area / 50), detail < area * 2 / 3 else { return nil }
            let peak = foreground.max() ?? 255
            mask = foreground.map { UInt8(clamping: Int($0) * 255 / max(1, Int(peak))) }
        }
        var bounds = CGRect.null
        for i in pixels {
            data[i * 4] = 0
            data[i * 4 + 1] = 0
            data[i * 4 + 2] = 0
            data[i * 4 + 3] = mask[i]
            if mask[i] > 100 {
                bounds = bounds.union(CGRect(x: i % n, y: i / n, width: 1, height: 1))
            }
        }
        guard let image = context.makeImage(), !bounds.isNull else { return nil }
        let side = min(CGFloat(n), max(bounds.width, bounds.height) + 4)
        let x = max(0, min(CGFloat(n) - side, (bounds.midX - side / 2).rounded()))
        let y = max(0, min(CGFloat(n) - side, (bounds.midY - side / 2).rounded()))
        return image.cropping(to: CGRect(x: x, y: y, width: side, height: side))
    }
}
