import SwiftUI

struct ResultView: View {
    let caprice: Caprice
    let authorUsername: String?
    let authorPhotoURL: String?
    let viewModel: ActivePollViewModel
    let hasAccess: Bool
    let canOpenAuthorProfile: Bool
    let onOpenAuthorProfile: () -> Void
    let onOpenPhoto: () -> Void
    let onOpenComments: () -> Void
    let approximateLocationDescription: String?
    let onReportCaprice: (() -> Void)?
    let onDeleteCaprice: (() -> Void)?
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
                VStack(alignment: .leading, spacing: 18) {
                    if !hasAccess {
                        ContentUnavailableView(
                            "Capricho no disponible",
                            systemImage: "person.crop.circle.badge.xmark",
                            description: Text("Ya no tienes acceso a los votos de este capricho.")
                        )
                    } else {
                        authorHeader

                        Text(caprice.question)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        questionCard

                        Text("VOTACIÓN CERRADA")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(lime)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color(white: 0.1), in: Capsule())

                        if verdict == nil && viewModel.votesErrorMessage == nil {
                            ProgressView("Cargando el veredicto…").tint(lime)
                        }

                        if !caprice.hasImage,
                           !viewModel.isAuthor,
                           let finalDecision = viewModel.finalDecision {
                            finalDecisionSummary(finalDecision)
                        }

                        if let verdict {
                            HStack(alignment: .top, spacing: 12) {
                                resultOption(caprice.answer1, number: 1, verdict: verdict)
                                resultOption(caprice.answer2, number: 2, verdict: verdict)
                            }
                            .frame(maxWidth: 340)
                            PollVotersButton(
                                votes: viewModel.votes,
                                answer1: caprice.answer1,
                                answer2: caprice.answer2
                            )

                            if viewModel.isAuthor {
                                if verdict.summary.totalCount > 0 {
                                    finalDecisionSelector
                                } else {
                                    Text("Sin votos no puedes confirmar una decisión final.")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(secondary)
                                        .multilineTextAlignment(.center)
                                }
                            }
                        }

                        if viewModel.isCastingVote {
                            ProgressView("Confirmando tu voto…").tint(lime)
                        }
                        if let message = viewModel.errorMessage {
                            Text(AppLanguage.localized(message)).font(.subheadline).foregroundStyle(.red)
                        }
                        if let message = viewModel.finalDecisionErrorMessage {
                            Text(AppLanguage.localized(message))
                                .font(.subheadline)
                                .foregroundStyle(.red)
                                .multilineTextAlignment(.center)
                        }
                        if let message = viewModel.votesErrorMessage {
                            VStack(spacing: 10) {
                                Text(AppLanguage.localized(message)).font(.subheadline).foregroundStyle(.red)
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
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onClose) {
                Image(systemName: "arrow.left").font(.system(size: 22)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Volver")
            .accessibleHitTarget()
            headerTitle
            Button(action: onOpenComments) {
                Image(systemName: "bubble.left")
                    .font(.system(size: 20))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Ver comentarios")
            .accessibleHitTarget()
            .disabled(!hasAccess)
            if hasAccess, viewModel.isAuthor, let onDeleteCaprice {
                Menu {
                    Button(role: .destructive, action: onDeleteCaprice) {
                        Label("Eliminar capricho", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 20))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Opciones del capricho")
                .accessibleHitTarget()
            } else if hasAccess, !viewModel.isAuthor, let onReportCaprice {
                Menu {
                    Button(role: .destructive, action: onReportCaprice) {
                        Label("Denunciar publicación", systemImage: "flag")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 20))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Más opciones de la publicación")
                .accessibleHitTarget()
            }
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

    private var authorHeader: some View {
        HStack(spacing: 12) {
            Button(action: onOpenAuthorProfile) {
                UserAvatarView(
                    userID: caprice.userID,
                    username: authorUsername ?? "Tú",
                    photoURL: authorPhotoURL ?? "",
                    size: 42
                )
                .overlay {
                    Circle().strokeBorder(Color(white: 0.08), lineWidth: 2)
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canOpenAuthorProfile)
            .accessibilityLabel(
                viewModel.isAuthor
                    ? "Ver mi perfil"
                    : "Ver perfil de @\(authorUsername ?? "autor")"
            )

            VStack(alignment: .leading, spacing: 4) {
                if let authorUsername {
                    Button(action: onOpenAuthorProfile) {
                        Text("@\(authorUsername)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canOpenAuthorProfile)
                    .accessibilityLabel("Ver perfil de @\(authorUsername)")
                } else {
                    Text("Tu capricho")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }

                if let approximateLocationDescription {
                    Label(approximateLocationDescription, systemImage: "mappin.and.ellipse")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var questionCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Text(AppLanguage.localized(caprice.type))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(white: 0.12), in: Capsule())

                if let price = caprice.price {
                    CapricePriceLabel(price: price)
                }

                Spacer(minLength: 0)
            }

            if caprice.hasImage {
                Button(action: onOpenPhoto) {
                    ZStack(alignment: .topLeading) {
                        CapriceImageView(
                            capriceID: caprice.id,
                            imageURL: caprice.imageURL,
                            contentMode: .fill
                        )
                            .frame(maxWidth: .infinity)
                            .frame(height: 320)
                            .clipped()

                        if !viewModel.isAuthor, let finalDecision = viewModel.finalDecision {
                            finalDecisionOverlay(finalDecision)
                                .padding(12)
                                .allowsHitTesting(false)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ampliar foto del capricho")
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
                Text(AppLanguage.localized(title))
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
        finalDecisionLabel(option)
            .padding(14)
            .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func finalDecisionOverlay(_ option: Int) -> some View {
        finalDecisionLabel(option)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 12))
    }

    private func finalDecisionLabel(_ option: Int) -> some View {
        Label(
            "El autor decidió finalmente: «\(option == 1 ? caprice.answer1 : caprice.answer2)»",
            systemImage: "checkmark.seal.fill"
        )
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(lime)
        .multilineTextAlignment(.leading)
    }

    private func resultOption(_ text: String, number: Int, verdict: VerdictResult) -> some View {
        let percentage = verdict.summary.percentage(for: number)
        let fraction = min(1, max(0, percentage / 100))
        let isWinner = verdict.winningOption == number
        let cardBackground = Color(red: 26 / 255, green: 26 / 255, blue: 29 / 255)
        let border = Color(red: 44 / 255, green: 44 / 255, blue: 48 / 255)

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                if isWinner {
                    Text(AppLanguage.localized("GANADOR"))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(lime)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Text("\(Int(percentage))%")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(percentage > 0 || isWinner ? lime : secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Text(text)
                .font(.system(size: 14, weight: isWinner ? .bold : .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    cardBackground
                    lime.opacity(isWinner ? 0.32 : 0.22)
                        .frame(width: geometry.size.width * fraction)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isWinner ? lime : (fraction > 0 ? lime.opacity(0.45) : border), lineWidth: isWinner ? 2 : 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
        .accessibilityValue("\(verdict.summary.count(for: number)) votos, \(Int(percentage)) por ciento\(isWinner ? ", opción ganadora" : "")")
    }

}
