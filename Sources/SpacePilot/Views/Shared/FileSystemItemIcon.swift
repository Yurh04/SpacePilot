import AppKit
import SwiftUI

@MainActor
final class FileIconCache {
    static let shared = FileIconCache()
    private let images: NSCache<NSString, NSImage>

    private init() {
        images = NSCache()
        images.countLimit = 512
    }

    private let loader = FileIconLoader()

    func cachedImage(for path: String) -> NSImage? {
        images.object(forKey: path as NSString)
    }

    func image(for path: String) async -> NSImage? {
        if let image = cachedImage(for: path) { return image }
        guard let image = await loader.load(path: path) else { return nil }
        images.setObject(image, forKey: path as NSString)
        return image
    }
}

// Serialize uncached filesystem lookups away from the window's layout pass.
private actor FileIconLoader {
    func load(path: String) -> sending NSImage? {
        guard !Task.isCancelled else { return nil }
        return NSWorkspace.shared.icon(forFile: path)
    }
}

struct FileSystemItemIcon: View {
    let url: URL
    var size: CGFloat = 20

    @State private var loaded: (path: String, image: NSImage)?

    var body: some View {
        let path = url.standardizedFileURL.path
        let image = loaded?.path == path ? loaded?.image : FileIconCache.shared.cachedImage(for: path)
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                Color.clear.task(id: path) {
                    guard let icon = await FileIconCache.shared.image(for: path), !Task.isCancelled else { return }
                    loaded = (path, icon)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
