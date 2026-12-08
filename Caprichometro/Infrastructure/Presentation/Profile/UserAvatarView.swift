import SwiftUI
import UIKit

struct UserAvatarView: View {
    let userID: String
    let username: String
    let photoURL: String
    let size: CGFloat

    @Environment(UserAvatarStore.self) private var avatarStore
    @State private var image: UIImage?

    private var initial: String {
        username.first.map(String.init)?.uppercased() ?? "?"
    }

    private var currentPhotoURL: String {
        avatarStore.photoURL(for: userID) ?? photoURL
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(ProfileStyle.avatarColor(for: username))

            Text(initial)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(ProfileStyle.color(0x1A1A1A))

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .accessibilityHidden(true)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityLabel("Foto de perfil de @\(username)")
        .task(id: userID) {
            guard !userID.isEmpty else { return }
            for await _ in avatarStore.updates(for: userID) {
                if Task.isCancelled { break }
            }
        }
        .task(id: currentPhotoURL) {
            await loadPhoto(from: currentPhotoURL)
        }
    }

    private func loadPhoto(from photoURL: String) async {
        image = nil
        guard !photoURL.isEmpty else { return }

        do {
            let imageData = try await loadImageData(from: photoURL)
            let decodedImage = try await CapriceImageProcessor.decodeImage(imageData)
            guard !Task.isCancelled else { return }
            image = decodedImage
        } catch {
            guard !Task.isCancelled else { return }
            image = nil
        }
    }

    private func loadImageData(from photoURL: String) async throws -> Data {
        let photoURL = photoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if photoURL.lowercased().hasPrefix("data:") {
            guard let separatorIndex = photoURL.firstIndex(of: ",") else {
                throw CapriceImageError.invalidImage
            }

            let metadata = photoURL[..<separatorIndex].lowercased()
            let supportedDataURIs: Set<String> = [
                "data:image/webp;base64",
                "data:image/jpeg;base64",
                "data:image/jpg;base64",
                "data:image/png;base64"
            ]
            guard supportedDataURIs.contains(String(metadata)) else {
                throw CapriceImageError.invalidImage
            }

            let encodedData = photoURL[photoURL.index(after: separatorIndex)...]
            guard let data = Data(base64Encoded: String(encodedData)) else {
                throw CapriceImageError.invalidImage
            }
            return data
        }

        let allowedHosts: Set<String> = [
            "firebasestorage.googleapis.com",
            "storage.googleapis.com",
            "randomuser.me"
        ]
        guard let url = URL(string: photoURL),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              allowedHosts.contains(host) else {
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
