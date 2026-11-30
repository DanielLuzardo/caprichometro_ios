import SwiftUI

private struct FeedCommentSample: Identifiable {
    let username: String
    let message: String
    let time: String
    let tint: UInt32

    var id: String { username }
}

private enum FeedCommentSamples {
    static let all: [FeedCommentSample] = [
        FeedCommentSample(
            username: "ana",
            message: "Son muy tú. Yo digo que sí.",
            time: "hace 2 min",
            tint: 0xC9B5EE
        ),
        FeedCommentSample(
            username: "leo",
            message: "Si las vas a usar a diario, adelante.",
            time: "hace 1 min",
            tint: 0xF1C777
        ),
        FeedCommentSample(
            username: "marta",
            message: "Eso pensaba, que me pegan con todo.",
            time: "hace 40 s",
            tint: 0x82C8A9
        ),
        FeedCommentSample(
            username: "dani",
            message: "Por ese precio, yo sí. Te pegan mucho.",
            time: "ahora",
            tint: 0xA8B8F0
        )
    ]

    static var latest: FeedCommentSample { all[all.count - 1] }

    static func color(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

struct FeedCommentPreviewButton: View {
    let action: () -> Void

    var body: some View {
        let comment = FeedCommentSamples.latest

        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)

                HStack(alignment: .top, spacing: 9) {
                    Text(String(comment.username.prefix(1)).uppercased())
                        .font(.caption2.bold())
                        .foregroundStyle(.black)
                        .frame(width: 25, height: 25)
                        .background(
                            FeedCommentSamples.color(comment.tint),
                            in: Circle()
                        )
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("@\(comment.username)")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                            Text("Vista previa")
                                .font(.caption2)
                                .foregroundStyle(Color.white.opacity(0.58))
                        }

                        Text(comment.message)
                            .font(.caption)
                            .foregroundStyle(Color.white.opacity(0.72))
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text("Ver comentarios")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color(red: 212.0 / 255, green: 1, blue: 0))
                    }

                    Image(systemName: "bubble.left")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .padding(.top, 3)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "Comentario de vista previa de @\(comment.username): \(comment.message). Abrir comentarios."
        )
    }
}

struct FeedCommentsPreviewSheet: View {
    let item: CapriceFeedItem
    @State private var draftComment = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.28))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 14)

            HStack(spacing: 6) {
                Text("Comentarios")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                Text("· Vista previa")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.55))
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar comentarios")
            }
            .padding(.bottom, 12)

            HStack(spacing: 10) {
                if item.caprice.hasImage {
                    CapriceImageView(
                        capriceID: item.caprice.id,
                        imageURL: item.caprice.imageURL,
                        contentMode: .fill
                    )
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                } else {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color(red: 212.0 / 255, green: 1, blue: 0))
                        .frame(width: 46, height: 46)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("@\(item.author.username)")
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.6))
                    Text(item.caprice.question)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(11)
            .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(FeedCommentSamples.all) { comment in
                        commentRow(comment)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 18)
        .background(Color(red: 0.055, green: 0.055, blue: 0.06))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 10) {
                TextField("Añade un comentario…", text: $draftComment)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .tint(Color(red: 212.0 / 255, green: 1, blue: 0))
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 15)
                    .frame(minHeight: 44)
                    .background(Color.white.opacity(0.08), in: Capsule())

                Image(systemName: "paperplane.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.08), in: Circle())
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(Color(red: 0.055, green: 0.055, blue: 0.06))
        }
        .preferredColorScheme(.dark)
    }

    private func commentRow(_ comment: FeedCommentSample) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(String(comment.username.prefix(1)).uppercased())
                .font(.caption.bold())
                .foregroundStyle(.black)
                .frame(width: 31, height: 31)
                .background(
                    FeedCommentSamples.color(comment.tint),
                    in: Circle()
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("@\(comment.username)")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                    Text(comment.time)
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.52))
                }

                Text(comment.message)
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 13)
    }
}
