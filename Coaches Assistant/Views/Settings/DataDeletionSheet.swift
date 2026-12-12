import SwiftUI
import SwiftData

/// Granular categories of data that can be selected for deletion.
nonisolated enum DeletionTarget: Hashable, Identifiable {
    case squadPlayers(Sport)
    case fixtures(Sport)

    var id: String {
        switch self {
        case .squadPlayers(let sport):
            return "squad_players_\(sport.rawValue)"
        case .fixtures(let sport):
            return "fixtures_\(sport.rawValue)"
        }
    }

    static var allCases: [DeletionTarget] {
        var targets: [DeletionTarget] = []
        for sport in Sport.allCases {
            targets.append(.squadPlayers(sport))
            targets.append(.fixtures(sport))
        }
        return targets
    }
}

/// A modal sheet presenting selectable data categories for deletion, including an option for all data.
struct DataDeletionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query private var squadPlayers: [SquadPlayer]
    @Query private var fixtures: [Fixture]
    @Query private var cricketMatches: [CricketMatch]

    @State private var selectedTargets: Set<DeletionTarget> = []
    @State private var showConfirmDialog = false
    @State private var showDeletionFailed = false

    var onDataDeleted: () -> Void

    private var allTargets: [DeletionTarget] {
        DeletionTarget.allCases
    }

    private var isAllSelected: Bool {
        !allTargets.isEmpty && selectedTargets.count == allTargets.count
    }

    private var totalDataCount: Int {
        squadPlayers.count + fixtures.count + cricketMatches.count
    }

    private var totalSelectedCount: Int {
        var count = 0
        for sport in Sport.allCases {
            if selectedTargets.contains(.squadPlayers(sport)) {
                count += squadPlayers.filter { $0.sport == sport.rawValue }.count
            }
            if selectedTargets.contains(.fixtures(sport)) {
                count += matchCount(for: sport)
            }
        }
        return count
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        toggleAll()
                    } label: {
                        HStack {
                            Image(systemName: isAllSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isAllSelected ? .red : .secondary)
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("All Data")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("Select everything across all sports")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(totalDataCount)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Selecting All Data will remove all players, squads, games, fixtures, cricket matches, and events on this device.")
                }

                ForEach(Sport.allCases) { sport in
                    sportSection(for: sport)
                }
            }
            .navigationTitle("Delete Data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .destructive) {
                        showConfirmDialog = true
                    } label: {
                        Text(selectedTargets.isEmpty ? "Delete" : "Delete (\(totalSelectedCount))")
                            .fontWeight(.semibold)
                    }
                    .disabled(selectedTargets.isEmpty)
                }
            }
            .confirmationDialog(
                "Delete Selected Data",
                isPresented: $showConfirmDialog,
                titleVisibility: .visible
            ) {
                Button(
                    isAllSelected ? "Delete All Data" : "Delete Selected Data (\(totalSelectedCount) items)",
                    role: .destructive
                ) {
                    performDeletion()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    isAllSelected
                    ? "This permanently removes all players, squads, games, fixtures, and events from this device. This cannot be undone."
                    : "This permanently removes the selected items and their associated event history. This cannot be undone."
                )
            }
            .alert("Couldn't Delete Data", isPresented: $showDeletionFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The selected data couldn't be deleted. Nothing was deleted.")
            }
        }
    }

    @ViewBuilder
    private func sportSection(for sport: Sport) -> some View {
        Section {
            targetRow(
                target: .squadPlayers(sport),
                title: "Players",
                count: squadPlayers.filter { $0.sport == sport.rawValue }.count,
                icon: "person.2"
            )
            targetRow(
                target: .fixtures(sport),
                title: sport.rules.isStatsOnly ? "Matches & Stats" : "\(sport.rules.matchTermPlural) & History",
                count: matchCount(for: sport),
                icon: "clock.arrow.circlepath"
            )
        } header: {
            HStack {
                Label(sport.rules.displayName, systemImage: sport.rules.systemImage)
                    .foregroundStyle(sport.tint)
                Spacer()
                Button(isSportFullySelected(sport) ? "Deselect" : "Select") {
                    toggleSport(sport)
                }
                .font(.caption)
                .textCase(nil)
            }
        }
    }

    private func targetRow(target: DeletionTarget, title: String, count: Int, icon: String) -> some View {
        Button {
            toggleTarget(target)
        } label: {
            HStack {
                Image(systemName: selectedTargets.contains(target) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selectedTargets.contains(target) ? .red : .secondary)
                    .font(.title3)
                Label(title, systemImage: icon)
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Fixtures for timed sports; scorecards for stats-only Cricket.
    private func matchCount(for sport: Sport) -> Int {
        sport.rules.isStatsOnly ? cricketMatches.count : fixtures.filter { $0.sport == sport.rawValue }.count
    }

    private func isSportFullySelected(_ sport: Sport) -> Bool {
        let targets = sportTargets(for: sport)
        return targets.allSatisfy { selectedTargets.contains($0) }
    }

    private func sportTargets(for sport: Sport) -> [DeletionTarget] {
        [.squadPlayers(sport), .fixtures(sport)]
    }

    private func toggleSport(_ sport: Sport) {
        let targets = sportTargets(for: sport)
        if isSportFullySelected(sport) {
            for target in targets {
                selectedTargets.remove(target)
            }
        } else {
            for target in targets {
                selectedTargets.insert(target)
            }
        }
    }

    private func toggleTarget(_ target: DeletionTarget) {
        if selectedTargets.contains(target) {
            selectedTargets.remove(target)
        } else {
            selectedTargets.insert(target)
        }
    }

    private func toggleAll() {
        if isAllSelected {
            selectedTargets.removeAll()
        } else {
            selectedTargets = Set(allTargets)
        }
    }

    private func performDeletion() {
        // Save first, so edits not yet autosaved are in the store and the deletes below
        // (run in their own context) can't miss them.
        do {
            try modelContext.save()
        } catch {
            showDeletionFailed = true
            return
        }
        // Deletes run in their own context. If that save fails, nothing is written,
        // and the main context keeps its edits.
        let context = ModelContext(modelContext.container)
        do {
            let allFixtures = try context.fetch(FetchDescriptor<Fixture>())
            let allSquadPlayers = try context.fetch(FetchDescriptor<SquadPlayer>())
            let allCricketMatches = try context.fetch(FetchDescriptor<CricketMatch>())
            // Live Activities for deleted fixtures are ended only once the save succeeds.
            var endedMatchIDs: [String] = []

            if isAllSelected {
                // Deleting parents cascades to their events, attendance, lineup
                // slots and stat lines. Batch deletes can't be used here: they
                // fail on models with inverse relationships.
                endedMatchIDs = allFixtures.map { $0.fixtureID.uuidString }
                try LegacyBasketballMigration.deleteLegacyData(in: context, players: true, games: true)
                try context.deleteEach(Fixture.self)
                try context.deleteEach(SquadPlayer.self)
                try context.deleteEach(CricketMatch.self)
            } else {
                // The pre-migration Basketball originals are kept as a fallback;
                // remove them too so deleted Basketball data doesn't linger.
                try LegacyBasketballMigration.deleteLegacyData(
                    in: context,
                    players: selectedTargets.contains(.squadPlayers(.basketball)),
                    games: selectedTargets.contains(.fixtures(.basketball))
                )

                for sport in Sport.allCases {
                    if sport.rules.isStatsOnly, selectedTargets.contains(.fixtures(sport)) {
                        for match in allCricketMatches {
                            for line in match.playerStats {
                                context.delete(line)
                            }
                            context.delete(match)
                        }
                    } else if selectedTargets.contains(.fixtures(sport)) {
                        for fixture in allFixtures where fixture.sport == sport.rawValue {
                            endedMatchIDs.append(fixture.fixtureID.uuidString)
                            for slot in fixture.lineupSlots {
                                context.delete(slot)
                            }
                            for event in fixture.events {
                                context.delete(event)
                            }
                            for attendance in fixture.attendances {
                                context.delete(attendance)
                            }
                            context.delete(fixture)
                        }
                    }
                    if selectedTargets.contains(.squadPlayers(sport)) {
                        for player in allSquadPlayers where player.sport == sport.rawValue {
                            context.delete(player)
                        }
                    }
                }
            }
            try context.save()
            endedMatchIDs.forEach { MatchLiveActivityController.end(matchID: $0) }
            DataRevision.shared.recordDeletion()
            onDataDeleted()
            dismiss()
        } catch {
            showDeletionFailed = true
        }
    }
}
