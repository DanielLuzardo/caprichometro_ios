import SwiftUI

struct ResultView: View {
    let caprice: Caprice
    let authorUsername: String?
    let viewModel: ActivePollViewModel
    let hasAccess: Bool
    let canOpenAuthorProfile: Bool
    let onOpenAuthorProfile: () -> Void
    let onOpenPhoto: () -> Void
    let approximateLocationDescription: String?
    let onClose: () -> Void
    let onRetry: () -> Void

    private let background = Color(red: 15 / 255, green: 15 / 255, blue: 15 / 255)
    private let lime = Color(red: 212 / 255, green: 1, blue: 0)
    private let secondary = Color(red: 170 / 255, green: 170 / 255, blue: 170 / 255)

    var body: some View {
        let verdict = viewModel.pollState(at: Date())?.verdict
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 24) {
                    if !hasAccess {
                        ContentUnavailableView(
                            "Capricho no disponible",
                            systemImage: "person.crop.circle.badge.xmark",
                            description: Text("Ya no tienes acceso a los votos de este capricho.")
                        )
                    } else {
                        Text("VOTACIÓN CERRADA")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(lime)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color(white: 0.1), in: Capsule())

                        if let verdict {
                            VStack(spacing: 8) {
                                Text(headline(for: verdict))
                                    .font(.system(size: 30, weight: .bold))
                                    .foregroundStyle(lime)
                                Text(subtitle(for: verdict))
                                    .font(.system(size: 14))
                                    .foregroundStyle(secondary)
                            }
                            .multilineTextAlignment(.center)
                        } else if viewModel.votesErrorMessage == nil {
                            ProgressView("Cargando el veredicto…").tint(lime)
                        }

                        questionCard

                        if let verdict {
                            VStack(spacing: 12) {
                                resultOption(caprice.answer1, number: 1, verdict: verdict)
                                resultOption(caprice.answer2, number: 2, verdict: verdict)
                            }
                            VStack(spacing: 12) {
                                Text(verdict.summary.totalCount == 0
                                    ? "Ningún amigo votó durante el tiempo de la encuesta"
                                    : verdict.summary.totalCount == 1
                                        ? "1 amigo ha opinado"
                                        : "\(verdict.summary.totalCount) amigos han opinado")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(secondary)
                                PollVotersButton(
                                    votes: viewModel.votes,
                                    answer1: caprice.answer1,
                                    answer2: caprice.answer2
                                )
                            }

                            if viewModel.isAuthor {
                                if verdict.summary.totalCount > 0 {
                                    finalDecisionSelector
                                } else {
                                    Text("Sin votos no puedes confirmar una decisión final.")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(secondary)
                                        .multilineTextAlignment(.center)
                                }
                            } else if let finalDecision = viewModel.finalDecision {
                                finalDecisionSummary(finalDecision)
                            }
                        }

                        if viewModel.isCastingVote {
                            ProgressView("Confirmando tu voto…").tint(lime)
                        }
                        if let message = viewModel.errorMessage {
                            Text(message).font(.subheadline).foregroundStyle(.red)
                        }
                        if let message = viewModel.finalDecisionErrorMessage {
                            Text(message)
                                .font(.subheadline)
                                .foregroundStyle(.red)
                                .multilineTextAlignment(.center)
                        }
                        if let message = viewModel.votesErrorMessage {
                            VStack(spacing: 10) {
                                Text(message).font(.subheadline).foregroundStyle(.red)
                                if verdict != nil {
                                    Text("Se muestra el último recuento recibido.")
                                        .font(.caption).foregroundStyle(secondary)
                                }
                                Button("Reintentar", action: onRetry).tint(lime)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .background(background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: onClose) {
                Text("Volver con mis amigos")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .padding(16)
            .padding(.bottom, 45)
            .background(background)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onClose) {
                Image(systemName: "arrow.left").font(.system(size: 22)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Volver")
            if canOpenAuthorProfile {
                Button(action: onOpenAuthorProfile) { headerTitle }
                    .accessibilityLabel("Ver perfil de @\(authorUsername ?? "autor")")
            } else {
                headerTitle
            }
            Button(action: onOpenAuthorProfile) {
                Text(String((authorUsername ?? caprice.userID).prefix(1)).uppercased())
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 32, height: 32)
                    .background(lime, in: Circle())
                    .frame(width: 44, height: 44)
            }
            .disabled(!canOpenAuthorProfile)
            .accessibilityLabel("Perfil del autor")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var headerTitle: some View {
        Text("El veredicto")
            .font(.system(size: 18, weight: .bold))
            .frame(maxWidth: .infinity)
    }

    private var questionCard: some View {
        VStack(spacing: 12) {
            if !caprice.imageURL.isEmpty {
                Button(action: onOpenPhoto) {
                    CapriceImageView(imageURL: caprice.imageURL, contentMode: .fill)
                        .frame(height: 260)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ampliar foto del capricho")
            }
            Text(caprice.type)
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color(white: 0.12), in: Capsule())
            Text(caprice.question)
                .font(.system(size: 22, weight: .semibold))
                .multilineTextAlignment(.center)
            if let price = caprice.price {
                CapricePriceLabel(price: price)
            }
            if let approximateLocationDescription {
                Label(approximateLocationDescription, systemImage: "mappin.and.ellipse")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(.white)
    }

    private var finalDecisionSelector: some View {
        VStack(spacing: 12) {
            Text(viewModel.finalDecision == nil ? "¿Qué decidiste al final?" : "Tu decisión final")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)

            finalDecisionButton(caprice.answer1, option: 1)
            finalDecisionButton(caprice.answer2, option: 2)

            if viewModel.isSavingFinalDecision {
                ProgressView("Guardando tu decisión…").tint(lime)
            } else {
                Text(viewModel.finalDecision == nil
                    ? "Tus amigos recibirán un aviso."
                    : "Si la cambias, tus amigos recibirán un nuevo aviso.")
                    .font(.system(size: 12))
                    .foregroundStyle(secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    private func finalDecisionButton(_ title: String, option: Int) -> some View {
        let isSelected = viewModel.finalDecision == option
        return Button {
            Task { await viewModel.confirmFinalDecision(option: option) }
        } label: {
            HStack(spacing: 12) {
                Text(option == 1 ? "A" : "B")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(isSelected ? .black : lime)
                    .frame(width: 30, height: 30)
                    .background(isSelected ? lime : Color(white: 0.16), in: Circle())
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(lime)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? lime.opacity(0.12) : Color(white: 0.11),
                in: RoundedRectangle(cornerRadius: 13)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 13)
                    .stroke(isSelected ? lime : Color.white.opacity(0.08), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isSavingFinalDecision || isSelected)
    }

    private func finalDecisionSummary(_ option: Int) -> some View {
        Label(
            "El autor decidió finalmente: «\(option == 1 ? caprice.answer1 : caprice.answer2)»",
            systemImage: "checkmark.seal.fill"
        )
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(lime)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func resultOption(_ text: String, number: Int, verdict: VerdictResult) -> some View {
        PollOptionCard(
            label: number == 1 ? "A" : "B", text: text,
            percentage: verdict.summary.percentage(for: number), voteCount: verdict.summary.count(for: number),
            isSelected: false, isWinner: verdict.winningOption == number,
            canVote: false, action: {}
        )
    }

    private func headline(for verdict: VerdictResult) -> String {
        switch verdict.outcome {
        case .winner: "¡Tus amigos han hablado!"
        case .tie: "¡Empate técnico (50/50)!"
        case .noVotes: "Sin respuestas"
        }
    }

    private func subtitle(for verdict: VerdictResult) -> String {
        switch verdict.outcome {
        case let .winner(option):
            "Ganó «\(option == 1 ? caprice.answer1 : caprice.answer2)» con un \(Int(verdict.summary.percentage(for: option)))% de los votos."
        case .tie:
            "Tus amigos están divididos. ¡Sigue tu intuición!"
        case .noVotes:
            "Tus amigos te han dejado con la duda."
        }
    }
}
