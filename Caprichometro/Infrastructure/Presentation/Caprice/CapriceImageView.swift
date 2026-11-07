import SwiftUI
import UIKit

struct CapriceImageView: View {
    private enum Source: Equatable {
        case data(Data)
        case location(String)
    }

    private let source: Source
    private let contentMode: ContentMode
    @State private var image: UIImage?
    @State private var hasFailed = false
    @State private var loadedSource: Source?

    init(data: Data) {
        source = .data(data)
        contentMode = .fit
    }

    init(imageURL: String, contentMode: ContentMode = .fit) {
        source = .location(imageURL)
        self.contentMode = contentMode
    }

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .frame(maxWidth: .infinity, maxHeight: contentMode == .fill ? .infinity : 240)
                    .accessibilityLabel("Foto del capricho")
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
        .clipShape(RoundedRectangle(cornerRadius: 12))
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
