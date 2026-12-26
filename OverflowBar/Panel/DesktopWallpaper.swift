import ImageIO
import SwiftUI

/// Use the Mac's stock wallpaper without reading the user's desktop or photos.
struct DesktopWallpaper: View {
    var centerY: CGFloat?
    @State private var photo: CGImage?

    // Decode one small copy off the main thread and share it across windows.
    private static let preview = Task.detached(priority: .userInitiated) {
        load(from: [
            URL(fileURLWithPath: "/System/Library/CoreServices/DefaultDesktop.heic"),
            URL(fileURLWithPath: "/System/Library/Wallpapers/.default/DefaultAerial.jpg"),
            URL(fileURLWithPath: "/System/Library/Desktop Pictures/Mac Blue.heic")
        ])
    }

    nonisolated static func load(from sources: [URL]) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
            kCGImageSourceShouldCacheImmediately: true
        ]
        for url in sources {
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                return image
            }
        }
        return nil
    }

    var body: some View {
        Color(red: 0.10, green: 0.30, blue: 0.44)
            .overlay {
                if let photo {
                    GeometryReader { proxy in
                        let size = proxy.size
                        let y = centerY ?? size.height / 2
                        // Keep the horizon behind the sample row as the
                        // permission instructions change the preview height.
                        Image(decorative: photo, scale: 1)
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width, height: 2 * max(y, size.height - y))
                            .position(x: size.width / 2, y: y)
                    }
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task { photo = await Self.preview.value }
    }
}
