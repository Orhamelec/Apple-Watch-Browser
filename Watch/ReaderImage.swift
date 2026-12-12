import SwiftUI
import ImageIO
import UniformTypeIdentifiers

struct ReaderImage: View {
    @Environment(\.scenePhase) private var phase
    let url: URL
    let alt: String
    let automatic: Bool

    @State private var requested = false
    @State private var thumbnail: CGImage?
    @State private var failed = false

    private var shouldLoad: Bool {
        phase == .active && thumbnail == nil && !failed && (requested || automatic)
    }

    var body: some View {
        Group {
            if let thumbnail {
                Image(thumbnail, scale: 1, label: Text(alt.isEmpty ? "Image from \(url.host ?? "website")" : alt))
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else if shouldLoad {
                ProgressView().frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityLabel("Loading image")
            } else {
                Button {
                    requested = true
                    failed = false
                } label: {
                    SiteRow(title: failed ? "Retry image" : "Load image", detail: url.host ?? "", symbol: "photo")
                }
                .buttonStyle(PressStyle())
                .accessibilityHint(alt)
            }
        }
        .task(id: shouldLoad) {
            guard shouldLoad else { return }
            do {
                if !requested { try await Task.sleep(for: .milliseconds(300)) }
                let payload = try await Transport.shared.fetch(url, as: .image)
                let image = try await ThumbnailDecoder.shared.decode(payload.data)
                try Task.checkCancellation()
                thumbnail = image
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

// Serialize decodes off the main actor. Decode only the first frame at watch resolution.
private actor ThumbnailDecoder {
    static let shared = ThumbnailDecoder()

    func decode(_ data: Data) throws -> CGImage {
        try Task.checkCancellation()
        let formats: [UTType] = [.jpeg, .png, .gif, .webP]
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
              let type = CGImageSourceGetType(source) as String?,
              formats.contains(where: { $0.identifier == type }),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...8192).contains(width), (1...8192).contains(height),
              width * height <= 12_000_000 else { throw BrowserError.unsupported }

        let settings: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 384,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, settings as CFDictionary) else {
            throw BrowserError.unreadable
        }
        return thumbnail
    }
}
