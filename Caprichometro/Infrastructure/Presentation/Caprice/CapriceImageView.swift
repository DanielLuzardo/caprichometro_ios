import SwiftUI
import UIKit

struct CapriceImageView: View {
    private enum Source: Equatable {
        case data(Data)
        case location(String)
    }

    private let source: Source
    private let contentMode: ContentMode
    private let zoomScale: Binding<CGFloat>?
    private let onCloseZoom: (() -> Void)?
    @State private var image: UIImage?
    @State private var hasFailed = false
    @State private var loadedSource: Source?

    init(data: Data, contentMode: ContentMode = .fit) {
        source = .data(data)
        self.contentMode = contentMode
        zoomScale = nil
        onCloseZoom = nil
    }

    init(imageURL: String, contentMode: ContentMode = .fit,
         zoomScale: Binding<CGFloat>? = nil, onCloseZoom: (() -> Void)? = nil) {
        source = .location(imageURL)
        self.contentMode = contentMode
        self.zoomScale = zoomScale
        self.onCloseZoom = onCloseZoom
    }

    var body: some View {
        ZStack {
            if let image {
                if let zoomScale {
                    ZoomableImageView(image: image, zoomScale: zoomScale, onClose: onCloseZoom ?? {})
                } else if contentMode == .fill {
                    GeometryReader { geometry in
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                            .accessibilityLabel("Foto del capricho")
                    }
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .frame(maxWidth: .infinity, maxHeight: 240)
                        .accessibilityLabel("Foto del capricho")
                }
            } else if hasFailed {
                if contentMode == .fill {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("No se pudo cargar la foto.")
                } else {
                    Label("No se pudo cargar la foto.", systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                }
            } else {
                if contentMode == .fill {
                    ProgressView()
                } else {
                    ProgressView("Cargando foto…")
                        .frame(maxWidth: .infinity, minHeight: 120)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: contentMode == .fill ? 0 : 120)
        .clipShape(RoundedRectangle(cornerRadius: zoomScale == nil ? 12 : 0))
        .task(id: source) {
            await loadImage()
        }
    }

    private func loadImage() async {
        if loadedSource == source, image != nil {
            return
        }

        image = nil
        hasFailed = false

        do {
            let data = try await loadData()
            let decodedImage = try await CapriceImageProcessor.decodeImage(data)
            try Task.checkCancellation()
            image = decodedImage
            loadedSource = source
        } catch {
            guard !Task.isCancelled else { return }
            hasFailed = true
            let nsError = error as NSError
            print("[CapriceImage] \(nsError.domain) (\(nsError.code))")
        }
    }

    private func loadData() async throws -> Data {
        switch source {
        case .data(let data):
            return data
        case .location(let location):
            if location.hasPrefix("data:image/") {
                let parts = location.split(separator: ",", maxSplits: 1)

                guard parts.count == 2,
                      parts[0].hasSuffix(";base64"),
                      let data = Data(base64Encoded: String(parts[1])) else {
                    throw CapriceImageError.invalidImage
                }

                return data
            }

            guard let url = URL(string: location),
                  url.scheme?.lowercased() == "https",
                  url.host != nil else {
                throw CapriceImageError.invalidImage
            }

            let (data, response) = try await URLSession.shared.data(from: url)

            guard let response = response as? HTTPURLResponse,
                  (200..<300).contains(response.statusCode) else {
                throw CapriceImageError.invalidImage
            }

            return data
        }
    }
}
