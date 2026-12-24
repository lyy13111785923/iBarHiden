import AppKit
import ScreenCaptureKit

struct StatusIconWindow: Hashable {
    let id: CGWindowID
    let pid: pid_t
}

struct NativeStatusIcon {
    let image: CGImage
    let needsLightBackground: Bool
    let fingerprint: Int
}

enum NativeStatusIconCapture {
    static func capture(_ targets: [StatusIconWindow]) async -> [StatusIconWindow: NativeStatusIcon] {
        guard !targets.isEmpty, !Task.isCancelled, CGPreflightScreenCaptureAccess() else { return [:] }
        var output: [StatusIconWindow: NativeStatusIcon] = [:]
        if #available(macOS 14, *) {
            guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else {
                return [:]
            }
            let windows = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
            for target in targets {
                guard !Task.isCancelled else { break }
                guard let window = windows[target.id], window.owningApplication?.processID == target.pid,
                      isIconSize(window.frame.size), window.windowLayer == Int(CGWindowLevelForKey(.statusWindow)) else { continue }
                let configuration = SCStreamConfiguration()
                configuration.width = Int(ceil(window.frame.width * 2))
                configuration.height = Int(ceil(window.frame.height * 2))
                configuration.showsCursor = false
                configuration.ignoreShadowsSingleWindow = true
                configuration.shouldBeOpaque = false
                let filter = SCContentFilter(desktopIndependentWindow: window)
                if let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration) {
                    guard !Task.isCancelled else { break }
                    output[target] = prepare(image)
                }
            }
        } else {
            for target in targets {
                guard !Task.isCancelled else { break }
                guard let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, target.id) as? [[String: Any]],
                      let window = windows.first,
                      window[kCGWindowNumber as String] as? Int == Int(target.id),
                      window[kCGWindowOwnerPID as String] as? Int == Int(target.pid),
                      window[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.statusWindow)),
                      let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                      let rect = CGRect(dictionaryRepresentation: bounds), isIconSize(rect.size),
                      let image = CGWindowListCreateImage(.null, .optionIncludingWindow, target.id,
                                                          [.boundsIgnoreFraming, .bestResolution]) else { continue }
                guard !Task.isCancelled else { break }
                output[target] = prepare(image)
            }
        }
        return output
    }

    private static func isIconSize(_ size: CGSize) -> Bool {
        (2...500).contains(size.width) && (12...80).contains(size.height)
    }

    static func prepare(_ image: CGImage) -> NativeStatusIcon? {
        let width = image.width
        let height = image.height
        guard width > 1, height > 1, width <= 1600, height <= 256,
              let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = bitmap.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var left = width, right = -1, top = height, bottom = -1
        var opaque = 0
        var luminance = 0.0
        var alphaSum = 0.0
        for y in 0..<height {
            for x in 0..<width {
                let pixel = pixels + (y * width + x) * 4
                let alpha = pixel[3]
                guard alpha > 20 else { continue }
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
                opaque += 1
                luminance += 0.2126 * Double(pixel[0]) + 0.7152 * Double(pixel[1]) + 0.0722 * Double(pixel[2])
                alphaSum += Double(alpha)
            }
        }
        // WindowServer can return a blank frame or an opaque placeholder for an off-screen item.
        guard opaque >= 4, opaque < width * height * 9 / 10,
              let cropped = image.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1))
        else { return nil }
        let lightBackground = luminance / alphaSum < 0.23
        var hash = Hasher()
        hash.combine(cropped.width)
        hash.combine(cropped.height)
        hash.combine(lightBackground)
        for y in top...bottom {
            let bytes = UnsafeRawBufferPointer(start: pixels + (y * width + left) * 4, count: cropped.width * 4)
            hash.combine(bytes: bytes)
        }
        return NativeStatusIcon(image: cropped, needsLightBackground: lightBackground, fingerprint: hash.finalize())
    }
}
