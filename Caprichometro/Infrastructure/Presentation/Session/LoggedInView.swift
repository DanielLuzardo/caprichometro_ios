import SwiftUI

struct LoggedInView: View {
    @State private var viewModel = CapriceComposition.makeViewModel()
    @State private var searchViewModel =
        UserProfileComposition.makeSearchUserViewModel()

    var body: some View {
        NavigationStack {
            CreateCapriceView(viewModel: viewModel)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        FriendsToolbarButton(searchViewModel: searchViewModel)
                    }
                }
        }
    }
}

private struct FriendsToolbarButton: View {
    let searchViewModel: SearchUserViewModel

    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel: FriendRequestsViewModel?

    var body: some View {
        let pendingCount = friendRequestsViewModel?.requests.count ?? 0

        NavigationLink {
            SearchUserView(viewModel: searchViewModel)
        } label: {
            Image(systemName: "person.2")
                .frame(width: 44, height: 44)
                .overlay(alignment: .topTrailing) {
                    if pendingCount > 0 {
                        Text("\(pendingCount)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(.red, in: Capsule())
                            .fixedSize()
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Buscar amigos")
        .accessibilityValue(
            pendingCount == 1
                ? "1 solicitud pendiente"
                : "\(pendingCount) solicitudes pendientes"
        )
    }
}

#Preview {
    LoggedInView()
}
