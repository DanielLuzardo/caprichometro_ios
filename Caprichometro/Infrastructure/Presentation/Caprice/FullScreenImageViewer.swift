import SwiftUI

struct FullScreenImageViewer: View {
    let capriceID: String?
    let imageURL: String
    @State private var zoomScale: CGFloat = 1
    @Environment(\.dismiss) private var dismiss

    init(capriceID: String? = nil, imageURL: String) {
        self.capriceID = capriceID
        self.imageURL = imageURL
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(0.94)
                .ignoresSafeArea()
                .onTapGesture { if zoomScale <= 1.01 { dismiss() } }

            CapriceImageView(
                capriceID: capriceID,
                imageURL: imageURL,
                zoomScale: $zoomScale,
                onCloseZoom: { dismiss() }
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 60)

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Color(red: 34 / 255, green: 34 / 255, blue: 37 / 255), in: Circle())
                    .padding(1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar foto")
            .padding(.top, 20)
            .padding(.trailing, 20)
        }
        .overlay(alignment: .bottom) {
            if zoomScale > 1.01 {
                Text("Doble toque para restablecer")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Color(white: 0.12).opacity(0.85), in: Capsule())
                    .padding(.bottom, 24)
                    .allowsHitTesting(false)
            }
        }
        .presentationBackground(.clear)
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .accessibilityAction(.escape) { dismiss() }
    }
}
