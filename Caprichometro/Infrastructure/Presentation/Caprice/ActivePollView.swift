import Foundation
import SwiftUI

struct ActivePollView: View {
    let caprice: Caprice

    private var publicationDate: Date {
        Date(
            timeIntervalSince1970: Double(caprice.timestamp) / 1_000
        )
    }

    private var expirationDate: Date {
        Date(
            timeIntervalSince1970:
                Double(caprice.expirationTimestamp) / 1_000
        )
    }

    var body: some View {
        Form {
            Section("Pregunta") {
                Text(caprice.type)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(caprice.question)
                    .font(.title2.bold())
            }

            Section("Opciones") {
                Label(caprice.answer1, systemImage: "a.circle")
                Label(caprice.answer2, systemImage: "b.circle")
            }

            Section("Estado") {
                TimelineView(
                    .periodic(from: publicationDate, by: 1)
                ) { context in
                    let seconds = remainingSeconds(at: context.date)

                    VStack(spacing: 12) {
                        Text(
                            seconds > 0
                                ? "Votación en curso"
                                : "Votación cerrada"
                        )
                        .font(.headline)

                        Text(formattedTime(seconds))
                            .font(
                                .system(
                                    size: 48,
                                    weight: .bold,
                                    design: .rounded
                                )
                            )
                            .monospacedDigit()

                        Text(
                            seconds > 0
                                ? "Esperando la decisión de tus amigos."
                                : "El tiempo para votar ha terminado."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical)
                }
            }
        }
        .navigationTitle("Tu capricho")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func remainingSeconds(at date: Date) -> Int {
        let remaining = expirationDate.timeIntervalSince(date)

        return max(0, Int(remaining.rounded(.up)))
    }

    private func formattedTime(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60

        return String(
            format: "%02d:%02d",
            minutes,
            remainingSeconds
        )
    }
}

#Preview("Votación activa") {
    NavigationStack {
        ActivePollView(
            caprice: Caprice(
                id: "preview-caprice",
                userID: "preview-user",
                type: "Compra",
                question: "¿Me compro estos zapatos?",
                answer1: "Sí, me los compro",
                answer2: "No, mejor ahorro",
                timestamp: Int64(
                    Date().timeIntervalSince1970 * 1_000
                )
            )
        )
    }
    .preferredColorScheme(.dark)
}
