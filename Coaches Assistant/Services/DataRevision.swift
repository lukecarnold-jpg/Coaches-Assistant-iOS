import Observation

/// Counts deletions of stored data. Navigation that may still show a deleted item is
/// rebuilt when this changes, so a detail screen can't keep reading a model that no
/// longer exists.
@MainActor
@Observable
final class DataRevision {
    static let shared = DataRevision()

    private(set) var deletions = 0

    func recordDeletion() {
        deletions += 1
    }
}
