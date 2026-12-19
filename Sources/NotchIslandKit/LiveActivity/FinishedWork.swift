/// CI builds that passed and Claude sessions that stopped working, kept as check marks beside
/// the face until the notch is opened. Ids, so a session that finishes twice counts once.
struct FinishedWork: Equatable {
    var builds: Set<Int> = []
    var sessions: Set<String> = []

    mutating func add(_ other: FinishedWork) {
        builds.formUnion(other.builds)
        sessions.formUnion(other.sessions)
    }
}
