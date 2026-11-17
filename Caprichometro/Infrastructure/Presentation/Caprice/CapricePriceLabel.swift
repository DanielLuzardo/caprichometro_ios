import SwiftUI

struct CapricePriceLabel: View {
    let price: Double

    private var formattedPrice: String {
        price.formatted(
            .currency(code: "EUR")
                .locale(Locale(identifier: "es_ES"))
        )
    }

    var body: some View {
        Label(formattedPrice, systemImage: "eurosign.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(red: 212.0 / 255, green: 1, blue: 0))
            .accessibilityLabel("Precio: \(formattedPrice)")
    }
}
