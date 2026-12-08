import SwiftUI

struct ProfileStatisticsView: View {
    let viewModel: ProfileViewModel
    let onRetryResults: () -> Void
    @State private var showsAllCaprices = false

    private var hasCapricesData: Bool {
        !viewModel.caprices.isEmpty || (!viewModel.isLoadingMemories && viewModel.memoriesErrorMessage == nil)
    }

    private var percentage: Int? {
        guard let statistics = viewModel.decisionStatistics, statistics.resolvedCount > 0 else { return nil }
        return statistics.percentage
    }

    var body: some View {
        VStack(spacing: 16) {
            decisionCard
            categoryCard

            if let message = viewModel.memoriesErrorMessage {
                VStack(spacing: 8) {
                    Text(AppLanguage.localized(message)).font(.system(size: 13)).foregroundStyle(ProfileStyle.secondary)
                    Button("Reintentar caprichos") { Task { await viewModel.load() } }
                        .tint(ProfileStyle.lime)
                }
            }
        }
    }

    private var decisionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 20) {
                ProfileDecisionDonut(percentage: percentage)
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.isOwnProfile ? "Hice caso" : "Hizo caso")
                    Text(viewModel.isOwnProfile ? "de mis amigos" : "de sus amigos")
                    Group {
                        if viewModel.isLoadingStatistics || viewModel.isLoadingMemories {
                            ProgressView("Cargando resultados…")
                                .controlSize(.mini)
                        } else if let statistics = viewModel.decisionStatistics {
                            Text(statistics.resolvedCount == 0
                                 ? "Aún no hay dudas resueltas."
                                 : "en \(statistics.followedDecisionCount) de \(statistics.resolvedCount) dudas resueltas")
                        } else {
                            Text("Resultados no disponibles.")
                        }
                    }
                    .font(.system(size: 13))
                    .fontWeight(.regular)
                    .foregroundStyle(ProfileStyle.secondary)
                    .padding(.top, 4)
                }
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text("Porcentaje de dudas resueltas en las que tu decisión coincidió con la opción ganadora.")
                .font(.system(size: 11))
                .foregroundStyle(ProfileStyle.secondary)

            if let message = viewModel.statisticsErrorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(AppLanguage.localized(message))
                        .font(.system(size: 13))
                        .foregroundStyle(ProfileStyle.secondary)
                    Button("Reintentar", action: onRetryResults)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ProfileStyle.lime)
                        .disabled(viewModel.isLoadingStatistics)
                        .accessibleHitTarget()
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private var categoryCard: some View {
        let statistics = viewModel.categoryStatistics
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        return VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(viewModel.isOwnProfile ? "Mis categorías" : "Sus categorías")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button("Ver todas") { showsAllCaprices = true }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ProfileStyle.lime)
                    .buttonStyle(.plain)
                    .disabled(viewModel.caprices.isEmpty)
                    .accessibleHitTarget()
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                ForEach(ProfileCategory.allCases, id: \.self) { category in
                    VStack(spacing: 0) {
                        Image(systemName: category.icon)
                            .font(.system(size: 20))
                            .foregroundStyle(ProfileStyle.color(category.iconColor))
                            .frame(width: 44, height: 44)
                            .background(ProfileStyle.color(category.backgroundColor), in: Circle())
                            .accessibilityHidden(true)
                        Text(AppLanguage.localized(category.title))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(ProfileStyle.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.top, 6)
                        Text(hasCapricesData ? "\(statistics.count(for: category))" : "—")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .sheet(isPresented: $showsAllCaprices) {
            ProfileCategoryCapricesSheet(
                caprices: viewModel.caprices,
                authorUsername: viewModel.isOwnProfile ? nil : viewModel.profile?.username,
                isOwnProfile: viewModel.isOwnProfile,
                onCapriceUpdated: viewModel.updateCapriceLocally,
                onCapriceDeleted: { capriceID, ownerID in
                    viewModel.removeCapriceLocally(capriceID, ownerID: ownerID)
                }
            )
        }
        .padding(20)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct ProfileCategoryCapricesSheet: View {
    let caprices: [Caprice]
    let authorUsername: String?
    let isOwnProfile: Bool
    let onCapriceUpdated: (Caprice) -> Void
    let onCapriceDeleted: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedFilter: CapriceCategoryFilter = .all

    private var filteredCaprices: [Caprice] {
        caprices
            .filter { selectedFilter.category == nil || ProfileCategory(capriceType: $0.type) == selectedFilter.category }
            .sorted { $0.timestamp > $1.timestamp }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CapriceCategoryFilter.allCases, id: \.self) { filter in
                            Button {
                                selectedFilter = filter
                            } label: {
                                Text(AppLanguage.localized(filter.title))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(selectedFilter == filter ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(
                                        selectedFilter == filter ? ProfileStyle.lime : ProfileStyle.surface,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                }

                if filteredCaprices.isEmpty {
                    ContentUnavailableView(
                        "Sin caprichos",
                        systemImage: "tray",
                        description: Text("No hay publicaciones en esta categoría.")
                    )
                    .foregroundStyle(ProfileStyle.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(filteredCaprices) { caprice in
                                NavigationLink {
                                    ActivePollView(
                                        caprice: caprice,
                                        authorUsername: authorUsername,
                                        onCapriceUpdated: onCapriceUpdated,
                                        onCapriceDeleted: { capriceID in
                                            onCapriceDeleted(capriceID, caprice.userID)
                                        }
                                    )
                                        .id(caprice.id)
                                } label: {
                                    capriceRow(caprice)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 24)
                    }
                }
            }
            .padding(.top, 12)
            .background(ProfileStyle.background.ignoresSafeArea())
            .navigationTitle(isOwnProfile ? "Mis categorías" : "Categorías")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                        .foregroundStyle(ProfileStyle.lime)
                        .accessibleHitTarget()
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func capriceRow(_ caprice: Caprice) -> some View {
        HStack(spacing: 12) {
            if caprice.hasImage {
                CapriceImageView(
                    capriceID: caprice.id,
                    imageURL: caprice.imageURL,
                    contentMode: .fill
                )
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                Image(systemName: ProfileCategory(capriceType: caprice.type).icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(ProfileStyle.lime)
                    .frame(width: 64, height: 64)
                    .background(ProfileStyle.background, in: RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(caprice.question)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(AppLanguage.localized(ProfileCategory(capriceType: caprice.type).title))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ProfileStyle.secondary)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ProfileStyle.secondary)
        }
        .padding(12)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }
}

private enum CapriceCategoryFilter: CaseIterable, Hashable {
    case all
    case purchases
    case plans
    case clothing
    case technology
    case food
    case travel
    case other

    var category: ProfileCategory? {
        switch self {
        case .all: nil
        case .purchases: .purchases
        case .plans: .plans
        case .clothing: .clothing
        case .technology: .technology
        case .food: .food
        case .travel: .travel
        case .other: .other
        }
    }

    var title: String { category?.title ?? "Todas" }
}

private struct ProfileDecisionDonut: View {
    let percentage: Int?

    var body: some View {
        ZStack {
            Circle()
                .stroke(ProfileStyle.color(0x2B2E24), lineWidth: 11)
                .padding(5.5)
            if let percentage, percentage > 0 {
                Circle()
                    .trim(from: 0, to: CGFloat(percentage) / 100)
                    .stroke(ProfileStyle.lime, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(5.5)
            }
            Text(percentage.map { "\($0)%" } ?? "—")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: 92, height: 92)
        .animation(.easeInOut(duration: 0.3), value: percentage)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Primera opción ganadora")
        .accessibilityValue(percentage.map { "\($0) por ciento" } ?? "Sin datos")
    }
}

private extension ProfileCategory {
    var title: String {
        switch self {
        case .purchases: "Compras"
        case .plans: "Planes"
        case .clothing: "Ropa"
        case .technology: "Tecnología"
        case .food: "Comida"
        case .travel: "Viajes"
        case .other: "Otros"
        }
    }
    var icon: String {
        switch self {
        case .purchases: "bag"
        case .plans: "party.popper"
        case .clothing: "hanger"
        case .technology: "iphone"
        case .food: "fork.knife"
        case .travel: "airplane"
        case .other: "ellipsis"
        }
    }
    var backgroundColor: UInt32 {
        switch self {
        case .purchases: 0x381A26
        case .plans: 0x241B3B
        case .clothing: 0x302B1B
        case .technology: 0x1C2A3B
        case .food: 0x3B241E
        case .travel: 0x1C2C3B
        case .other: 0x242426
        }
    }
    var iconColor: UInt32 {
        switch self {
        case .purchases: 0xF472B6
        case .plans: 0xA78BFA
        case .clothing: 0xFBBF24
        case .technology: 0x60A5FA
        case .food: 0xFB923C
        case .travel: 0x60A5FA
        case .other: 0x9CA3AF
        }
    }
}
