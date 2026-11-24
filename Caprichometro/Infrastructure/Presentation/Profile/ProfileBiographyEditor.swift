import SwiftUI

struct ProfileBiographyEditor: View {
    let isSaving: Bool
    let errorMessage: String?
    let onSave: (String) async -> Bool
    @State private var draft: String
    @State private var saveRequested = false
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(
        biography: String,
        isSaving: Bool,
        errorMessage: String?,
        onSave: @escaping (String) async -> Bool
    ) {
        _draft = State(initialValue: biography)
        self.isSaving = isSaving
        self.errorMessage = errorMessage
        self.onSave = onSave
    }

    private var isBusy: Bool { saveRequested || isSaving }

    var body: some View {
        ZStack {
            Color.black.opacity(0.65)
                .ignoresSafeArea()
                .onTapGesture { if !isBusy { dismiss() } }

            VStack(alignment: .leading, spacing: 20) {
                Text("Editar perfil")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Descripción")
                            .font(.system(size: 12))
                            .foregroundStyle(ProfileStyle.secondary)
                        Spacer()
                        Text("\(draft.count)/\(UpdateUserBiographyUseCase.maxLength)")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(
                                draft.count > UpdateUserBiographyUseCase.maxLength
                                    ? ProfileStyle.color(0xE5484D)
                                    : ProfileStyle.secondary
                            )
                    }
                    TextField("", text: $draft, axis: .vertical)
                        .font(.system(size: 16))
                        .foregroundStyle(.white)
                        .lineLimit(2...5)
                        .focused($isFocused)
                        .textInputAutocapitalization(.sentences)
                        .tint(ProfileStyle.lime)
                        .accessibilityLabel("Descripción del perfil")
                }
                .padding(14)
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            draft.count > UpdateUserBiographyUseCase.maxLength
                                ? ProfileStyle.color(0xE5484D)
                                : (isFocused ? ProfileStyle.lime : ProfileStyle.divider),
                            lineWidth: 1
                        )
                }

                if draft.count > UpdateUserBiographyUseCase.maxLength {
                    Text("La biografía no puede superar los \(UpdateUserBiographyUseCase.maxLength) caracteres.")
                        .font(.system(size: 13))
                        .foregroundStyle(ProfileStyle.color(0xE5484D))
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 13))
                        .foregroundStyle(ProfileStyle.color(0xE5484D))
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 24) {
                    Spacer()
                    Button("Cancelar") { dismiss() }
                        .foregroundStyle(ProfileStyle.secondary)
                        .frame(minHeight: 44)
                    Button {
                        // Un texto en blanco conserva la biografía anterior.
                        if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            dismiss()
                        } else {
                            saveRequested = true
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isBusy { ProgressView().controlSize(.mini).tint(ProfileStyle.lime) }
                            Text(isBusy ? "Guardando…" : "Guardar")
                        }
                    }
                    .fontWeight(.bold)
                    .foregroundStyle(
                        draft.count > UpdateUserBiographyUseCase.maxLength
                            ? ProfileStyle.secondary
                            : ProfileStyle.lime
                    )
                    .disabled(draft.count > UpdateUserBiographyUseCase.maxLength)
                    .frame(minHeight: 44)
                }
                .font(.system(size: 14))
                .buttonStyle(.plain)
            }
            .disabled(isBusy)
            .padding(24)
            .frame(maxWidth: 360)
            .background(ProfileStyle.sheet, in: RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 24)
        }
        .presentationBackground(.clear)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(isBusy)
        .task(id: saveRequested) {
            guard saveRequested else { return }
            if await onSave(draft), !Task.isCancelled { dismiss() }
            if !Task.isCancelled { saveRequested = false }
        }
    }
}
