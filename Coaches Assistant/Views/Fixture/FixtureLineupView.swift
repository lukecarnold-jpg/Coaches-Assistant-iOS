import SwiftUI
import SwiftData

/// Starting lineup picker. The max lineup size comes from
/// `sport.rules.onFieldCount`, and the "Set Lineup" guard allows fewer than the max
/// (`1...max`, not `== max`) — otherwise a send-off would make the lineup
/// permanently un-settable, since the team is deliberately short-handed from
/// that point on. Sent-off players are excluded from selection entirely.
struct FixtureLineupView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Bindable var fixture: Fixture
    let players: [SquadPlayer]

    @State private var selectedIDStrings: Set<String> = []

    private var sport: Sport { fixture.sportValue }
    private var maxLineupSize: Int { sport.rules.onFieldCount }

    private var eligiblePlayers: [SquadPlayer] {
        let sentOff = fixture.sentOffPlayerIDs
        return players.filter { !sentOff.contains($0.playerID) }
    }

    var sortedPlayers: [SquadPlayer] {
        eligiblePlayers.sorted {
            switch ($0.jerseyNumber, $1.jerseyNumber) {
            case (let a?, let b?): return a < b
            case (nil, nil):       return $0.name < $1.name
            case (_?, nil):        return true
            case (nil, _?):        return false
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(sortedPlayers) { player in
                        let idString = player.playerID.uuidString
                        // A real button (not a tap gesture) so VoiceOver announces
                        // the row as selectable and reports its selected state.
                        Button {
                            toggleSelection(idString)
                        } label: {
                            HStack {
                                Image(systemName: selectedIDStrings.contains(idString) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selectedIDStrings.contains(idString) ? sport.tint : .secondary)
                                    .accessibilityHidden(true)
                                Text(player.displayName)
                                    .foregroundStyle(.primary)
                                Spacer()
                            }
                        }
                        .buttonStyle(.listRow)
                        .accessibilityAddTraits(selectedIDStrings.contains(idString) ? .isSelected : [])
                    }
                }

                if sport.rules.hasPositions && !selectedIDStrings.isEmpty {
                    Section("Positions") {
                        ForEach(sortedPlayers.filter { selectedIDStrings.contains($0.playerID.uuidString) }) { player in
                            HStack {
                                Text(player.displayName)
                                Spacer()
                                PositionPicker(sport: sport, selection: positionBinding(for: player))
                                    .labelsHidden()
                            }
                        }
                    }
                }
            }
            .navigationTitle("\(sport.rules.onFieldTerm) Lineup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set Lineup") {
                        applyLineup()
                    }
                    .disabled(selectedIDStrings.isEmpty)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text("\(selectedIDStrings.count) / \(maxLineupSize) selected")
                    .font(.subheadline)
                    .foregroundStyle(selectedIDStrings.count == maxLineupSize ? .green : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.regularMaterial)
            }
        }
        .onAppear {
            // Keep only players the picker can show. A roster player deleted while on
            // the field would otherwise hold a slot that can't be deselected.
            let selectable = Set(eligiblePlayers.map { $0.playerID.uuidString })
            let saved = fixture.onFieldPlayerIDs.isEmpty ? fixture.startingLineupIDs : fixture.onFieldPlayerIDs
            selectedIDStrings = Set(saved).intersection(selectable)
        }
    }

    private func positionBinding(for player: SquadPlayer) -> Binding<String> {
        Binding(
            get: { fixture.position(for: player.playerID)?.code ?? player.preferredPositionCode },
            set: { newCode in setPosition(newCode, for: player) }
        )
    }

    private func setPosition(_ code: String, for player: SquadPlayer) {
        if let slot = fixture.lineupSlot(for: player.playerID) {
            slot.positionCode = code
        } else if !code.isEmpty {
            let slot = FixtureLineupSlot(fixture: fixture, playerID: player.playerID, playerName: player.name, positionCode: code)
            modelContext.insert(slot)
            fixture.lineupSlots.append(slot)
        }
    }

    private func toggleSelection(_ idString: String) {
        if selectedIDStrings.contains(idString) {
            selectedIDStrings.remove(idString)
        } else if selectedIDStrings.count < maxLineupSize {
            selectedIDStrings.insert(idString)
        }
    }

    private func applyLineup() {
        let names = Dictionary(players.map { ($0.playerID.uuidString, $0.name) }, uniquingKeysWith: { first, _ in first })
        fixture.applyLineup(selected: selectedIDStrings, names: names, in: modelContext)
        dismiss()
    }
}
