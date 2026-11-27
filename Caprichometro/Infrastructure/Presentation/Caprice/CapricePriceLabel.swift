import SwiftUI

struct CapricePriceLabel: View {
    let price: Double

    @Environment(\.locale) private var locale

    private var formattedPrice: String {
        price.formatted(.currency(code: "EUR").locale(locale))
    }

    var body: some View {
        Label(formattedPrice, systemImage: "eurosign.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(red: 212.0 / 255, green: 1, blue: 0))
            .accessibilityLabel(Text("Precio: \(formattedPrice)"))
    }
}
