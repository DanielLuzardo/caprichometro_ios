import SwiftUI

struct ProfileMemoryCard: View {
    let caprice: Caprice
    let isActive: Bool
    let isDecisionPending: Bool
    let verdict: VerdictOutcome?

    private var categorySymbol: String {
        switch caprice.type.lowercased() {
        case "compra", "compras": "bag.fill"
        case "comida", "cena", "almuerzo": "fork.knife"
        case "ropa": "tshirt.fill"
        case "tecnología", "tecnologia": "iphone"
        case "viaje", "viajes": "airplane"
        case "plan", "planes", "fiesta": "party.popper.fill"
        case "otro", "otros": "sparkles"
        default: "sparkles"
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(
                    colors: ProfileStyle.memoryColors(for: caprice),
                    startPoint: .top,
                    endPoint: .bottom
                )

                if caprice.hasImage {
                    CapriceImageView(
                        capriceID: caprice.id,
                        imageURL: caprice.imageURL,
                        contentMode: .fill
                    )
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }

                LinearGradient(
                    colors: caprice.hasImage
                        ? [.clear, .black.opacity(0.75)]
                        : [.black.opacity(0.65), .black.opacity(0.78)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(spacing: 6) {
                    if !caprice.hasImage {
                        Image(systemName: categorySymbol)
                            .font(.system(size: 34))
                            .accessibilityHidden(true)
                    }
                    Text(caprice.question)
                        .font(.system(size: 11, weight: .bold))
                        .lineLimit(2)

                    if !caprice.hasImage {
                        Text("\(caprice.answer1) / \(caprice.answer2)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(8)
                .frame(
                    width: geometry.size.width,
                    height: geometry.size.height,
                    alignment: caprice.hasImage ? .bottom : .center
                )

                VStack {
                    HStack {
                        Spacer(minLength: 0)
                        if isDecisionPending {
                            Text("Pendiente")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(ProfileStyle.color(0xFFD54F))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(ProfileStyle.color(0x2B2410), in: Capsule())
                        }
                    }
                    Spacer(minLength: 0)
                    HStack {
                        if isActive {
                            Image(systemName: "timer")
                                .font(.system(size: 12))
                                .frame(width: 26, height: 26)
                                .background(ProfileStyle.color(0x2E3D18), in: Circle())
                        } else if caprice.finalDecision == nil {
                            EmptyView()
                        } else if case .tie? = verdict {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(ProfileStyle.color(0x1A2E05))
                                .frame(width: 26, height: 26)
                                .background(ProfileStyle.color(0x9EE03A), in: Circle())
                        } else if let verdict, case let .winner(winningOption) = verdict {
                            let followedWinner = caprice.finalDecision == winningOption
                            Image(systemName: followedWinner ? "checkmark" : "xmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(followedWinner ? ProfileStyle.color(0x1A2E05) : .white)
                                .frame(width: 26, height: 26)
                                .background(
                                    followedWinner
                                        ? ProfileStyle.color(0x9EE03A)
                                        : ProfileStyle.destructive,
                                    in: Circle()
                                )
                        } else {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(ProfileStyle.color(0x1A2E05))
                                .frame(width: 26, height: 26)
                                .background(ProfileStyle.color(0x9EE03A), in: Circle())
                        }
                        Spacer(minLength: 0)
                    }
                }
                .padding(8)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .aspectRatio(0.78, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caprice.question). \(accessibilityStatus)")
    }

    private var accessibilityStatus: String {
        if isActive { return "Votación activa." }
        if isDecisionPending { return "Votación cerrada. Pendiente de confirmar la decisión final." }
        guard caprice.finalDecision != nil else {
            return "Votación cerrada. Sin decisión final confirmada."
        }
        guard let verdict else {
            return "Votación cerrada. Decisión final guardada; resultado no disponible."
        }
        switch verdict {
        case let .winner(option):
            let followedWinner = caprice.finalDecision == option
            return followedWinner
                ? "Votación cerrada. Ganó la opción que eligió el autor."
                : "Votación cerrada. El autor eligió una opción distinta a la ganadora."
        case .tie:
            return "Votación cerrada. Hubo empate y el autor eligió una de las opciones votadas."
        case .noVotes:
            return "Votación cerrada. Sin votos y decisión final guardada."
        }
    }
}
