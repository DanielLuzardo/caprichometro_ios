import SwiftUI

struct ProfileStatisticsView: View {
    let viewModel: ProfileViewModel
    @State private var retryVersion = 0

    private struct LoadID: Equatable {
        let profileID: String?
        let closedIDs: [String]
        let isLoadingCaprices: Bool
    }

    private var hasCapricesData: Bool {
        !viewModel.caprices.isEmpty || (!viewModel.isLoadingMemories && viewModel.memoriesErrorMessage == nil)
    }

    private var percentage: Int? {
        guard let statistics = viewModel.decisionStatistics, statistics.closedCount > 0 else { return nil }
        return statistics.percentage
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = Int64(context.date.timeIntervalSince1970 * 1_000)
            let loadID = LoadID(
                profileID: viewModel.profile?.id,
                closedIDs: viewModel.caprices.filter { $0.expirationTimestamp <= now }.map(\.id),
                isLoadingCaprices: viewModel.isLoadingMemories
            )
            VStack(spacing: 16) {
                decisionCard
                categoryCard

                if let message = viewModel.memoriesErrorMessage {
                    VStack(spacing: 8) {
                        Text(message).font(.system(size: 13)).foregroundStyle(ProfileStyle.secondary)
                        Button("Reintentar caprichos") { Task { await viewModel.load() } }
                            .tint(ProfileStyle.lime)
                    }
                }

                Text("Resumen de hasta 50 dudas del perfil.")
                    .font(.system(size: 12))
                    .foregroundStyle(ProfileStyle.secondary)
            }
            .task(id: loadID) {
                await viewModel.loadStatistics(at: context.date)
            }
            .task(id: retryVersion) {
                guard retryVersion > 0 else { return }
                await viewModel.loadStatistics(at: context.date, forceRefresh: true)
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
                            Text(statistics.closedCount == 0
                                 ? "Aún no hay dudas cerradas."
                                 : "en \(statistics.firstOptionWins) de \(statistics.closedCount) dudas cerradas")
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

            Text("Porcentaje de dudas cerradas en las que ganó la primera opción.")
                .font(.system(size: 11))
                .foregroundStyle(ProfileStyle.secondary)

            if let message = viewModel.statisticsErrorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(ProfileStyle.secondary)
                    Button("Reintentar") { retryVersion += 1 }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ProfileStyle.lime)
                        .disabled(viewModel.isLoadingStatistics)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private var categoryCard: some View {
        let statistics = viewModel.categoryStatistics
        return VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(viewModel.isOwnProfile ? "Mis categorías" : "Sus categorías")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                // Android lo muestra como texto; no tiene un destino de navegación.
                Text("Ver todas")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ProfileStyle.lime)
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(ProfileCategory.allCases, id: \.self) { category in
                    VStack(spacing: 0) {
                        Image(systemName: category.icon)
                            .font(.system(size: 24))
                            .foregroundStyle(ProfileStyle.color(category.iconColor))
                            .frame(width: 54, height: 54)
                            .background(ProfileStyle.color(category.backgroundColor), in: Circle())
                            .accessibilityHidden(true)
                        Text(category.title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(ProfileStyle.secondary)
                            .padding(.top, 8)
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
        .padding(20)
        .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 20))
    }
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
        case .other: "Otros"
        }
    }
    var icon: String {
        switch self {
        case .purchases: "bag"
        case .plans: "party.popper"
        case .clothing: "hanger"
        case .other: "ellipsis"
        }
    }
    var backgroundColor: UInt32 {
        switch self {
        case .purchases: 0x381A26
        case .plans: 0x241B3B
        case .clothing: 0x302B1B
        case .other: 0x242426
        }
    }
    var iconColor: UInt32 {
        switch self {
        case .purchases: 0xF472B6
        case .plans: 0xA78BFA
        case .clothing: 0xFBBF24
        case .other: 0x9CA3AF
        }
    }
}
