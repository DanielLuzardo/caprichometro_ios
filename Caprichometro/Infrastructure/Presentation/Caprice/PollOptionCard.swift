import SwiftUI

struct PollOptionCard: View {
    let label: String
    let text: String
    let percentage: Double?
    let voteCount: Int?
    let isSelected: Bool
    let isWinner: Bool
    let canVote: Bool
    let action: () -> Void
    private let lime = Color(red: 212 / 255, green: 1, blue: 0)
    private let background = Color(red: 26 / 255, green: 26 / 255, blue: 29 / 255)
    private let border = Color(red: 44 / 255, green: 44 / 255, blue: 48 / 255)

    private var fraction: Double { min(1, max(0, (percentage ?? 0) / 100)) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(isSelected || isWinner ? lime : border)
                    if isSelected {
                        Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(.black)
                    } else {
                        Text(label).font(.system(size: 13, weight: .bold)).foregroundStyle(isWinner ? .black : lime)
                    }
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 4) {
                    Text(text)
                        .font(.system(size: 16, weight: isWinner ? .bold : .semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                    if isWinner {
                        Text("🏆 GANADOR")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(lime)
                    }
                }
                Spacer(minLength: 4)
                if let percentage {
                    Text("\(Int(percentage))%")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(percentage > 0 || isSelected || isWinner ? lime : .white)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(width: 48, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        background
                        lime.opacity(isSelected || isWinner ? 0.32 : 0.22)
                            .frame(width: geometry.size.width * fraction)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected || isWinner ? lime : (fraction > 0 ? lime.opacity(0.45) : border), lineWidth: isSelected || isWinner ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(!canVote)
        .animation(.easeInOut(duration: 0.3), value: fraction)
        .accessibilityLabel("Opción \(label): \(text)")
        .accessibilityValue(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        let selection = (isSelected ? "Tu voto. " : "") + (isWinner ? "Opción ganadora. " : "")
        guard let percentage, let voteCount else { return selection }
        return "\(selection)\(voteCount) votos. \(Int(percentage)) por ciento."
    }
}
