import SwiftUI

struct NotificationCapriceView: View {
    let route: CapriceNotificationRoute
    @State private var viewModel: NotificationCapriceViewModel
    @State private var retryVersion = 0
    @Environment(\.dismiss) private var dismiss

    private struct LoadID: Equatable {
        let routeID: UUID
        let retryVersion: Int
    }

    init(route: CapriceNotificationRoute, viewModel: NotificationCapriceViewModel) {
        self.route = route
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let details = viewModel.details {
                    ActivePollView(
                        caprice: details.caprice,
                        authorUsername: details.authorUsername,
                        authorPhotoURL: details.authorPhotoURL,
                        onCapriceDeleted: { _ in dismiss() }
                    )
                } else if viewModel.isLoading {
                    ProgressView("Cargando capricho…")
                        .navigationTitle("Capricho")
                } else {
                    ContentUnavailableView {
                        Label("No se pudo abrir el capricho", systemImage: "bubble.left")
                    } description: {
                        Text(AppLanguage.localized(viewModel.errorMessage ?? "Vuelve a intentarlo."))
                    } actions: {
                        Button("Reintentar") { retryVersion += 1 }
                    }
                    .navigationTitle("Capricho")
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task(id: LoadID(routeID: route.id, retryVersion: retryVersion)) {
            await viewModel.load(route: route)
        }
    }
}
