import SwiftUI

struct CapriceReportSheet: View {
    let caprice: Caprice
    let authorUsername: String
    let reporterUserID: String
    let onSubmit: @MainActor (Caprice, CapriceReportReason, String) async -> Bool
    let onReported: @MainActor () -> Void
    let onBlockAuthor: @MainActor () async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var selectedReason: CapriceReportReason = .spam
    @State private var details = ""
    @State private var isSubmitting = false
    @State private var isBlocking = false
    @State private var errorMessage: String?
    @State private var showsBlockPrompt = false

    private let background = Color(red: 15 / 255, green: 15 / 255, blue: 15 / 255)
    private let card = Color(white: 0.1)
    private let lime = Color(red: 212 / 255, green: 1, blue: 0)
    private let secondary = Color(red: 170 / 255, green: 170 / 255, blue: 170 / 255)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Elige el motivo que mejor describe esta publicación.")
                        .font(.subheadline)
                        .foregroundStyle(secondary)

                    VStack(spacing: 8) {
                        ForEach(CapriceReportReason.allCases) { reason in
                            reasonRow(reason)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(AppLanguage.localized("Motivo de la denuncia"))

                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Detalles (opcional)", text: $details, axis: .vertical)
                            .lineLimit(3...5)
                            .padding(12)
                            .background(card, in: RoundedRectangle(cornerRadius: 12))
                            .onChange(of: details) { _, value in
                                if value.count > ReportCapriceUseCase.maximumDetailsLength {
                                    details = String(value.prefix(ReportCapriceUseCase.maximumDetailsLength))
                                }
                            }

                        Text("\(details.count)/\(ReportCapriceUseCase.maximumDetailsLength)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    if let errorMessage {
                        Text(AppLanguage.localized(errorMessage))
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    if isBlocking {
                        ProgressView("Bloqueando usuario…")
                            .tint(lime)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background(background.ignoresSafeArea())
            .navigationTitle("Denunciar publicación")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .disabled(isSubmitting || isBlocking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: submitReport) {
                        if isSubmitting {
                            ProgressView().tint(lime)
                        } else {
                            Text("Enviar denuncia")
                        }
                    }
                    .disabled(isSubmitting || isBlocking)
                }
            }
        }
        .preferredColorScheme(.dark)
        .alert("Denuncia enviada", isPresented: $showsBlockPrompt) {
            Button("Bloquear usuario", role: .destructive) {
                Task { await blockAuthor() }
            }
            Button("Solo ocultar", role: .cancel) { dismiss() }
        } message: {
            Text(String.localizedStringWithFormat(
                AppLanguage.localized("La publicación se ocultó. ¿Quieres bloquear también a %@?"),
                "@\(authorUsername)"
            ))
        }
    }

    private func reasonRow(_ reason: CapriceReportReason) -> some View {
        let isSelected = selectedReason == reason
        return Button {
            selectedReason = reason
            errorMessage = nil
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 19))
                    .foregroundStyle(isSelected ? lime : secondary)
                    .accessibilityHidden(true)
                Text(reasonTitle(reason))
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: AccessibilityAudit.minimumHitTarget, alignment: .leading)
            .background(card, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isSelected ? lime.opacity(0.7) : .white.opacity(0.08), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(reasonTitle(reason))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func reasonTitle(_ reason: CapriceReportReason) -> String {
        switch reason {
        case .spam: AppLanguage.localized("Spam o publicidad")
        case .offensive: AppLanguage.localized("Contenido ofensivo")
        case .inappropriate: AppLanguage.localized("Contenido inapropiado")
        case .other: AppLanguage.localized("Otro motivo")
        }
    }

    @MainActor
    private func submitReport() {
        guard !isSubmitting, !isBlocking else { return }
        isSubmitting = true
        errorMessage = nil
        Task {
            let succeeded = await onSubmit(caprice, selectedReason, details)
            isSubmitting = false
            if succeeded {
                NotificationCenter.default.post(
                    name: .capriceWasReported,
                    object: nil,
                    userInfo: [
                        "capriceID": caprice.id,
                        "reporterUserID": reporterUserID
                    ]
                )
                onReported()
                showsBlockPrompt = true
            } else {
                errorMessage = "No se pudo enviar la denuncia. Inténtalo otra vez."
            }
        }
    }

    @MainActor
    private func blockAuthor() async {
        guard !isBlocking else { return }
        isBlocking = true
        let succeeded = await onBlockAuthor()
        isBlocking = false
        if succeeded {
            dismiss()
        } else {
            errorMessage = "No se pudo bloquear al usuario. Inténtalo otra vez."
        }
    }
}

extension Notification.Name {
    static let capriceWasReported = Notification.Name("caprichometro.capriceWasReported")
}
