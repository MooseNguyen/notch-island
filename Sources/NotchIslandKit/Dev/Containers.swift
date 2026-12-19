import Foundation

/// A running container, as `docker ps` lists it.
struct DockerContainer: Equatable, Identifiable {
    enum Health { case running, healthy, starting, unhealthy, paused }

    let id: String
    let name: String
    let image: String
    /// "Up 3 minutes (healthy)"
    let status: String

    var health: Health {
        if status.contains("(unhealthy)") { return .unhealthy }
        if status.contains("(healthy)") { return .healthy }
        if status.contains("(health: starting)") { return .starting }
        if status.contains("(Paused)") { return .paused }
        return .running
    }
}

enum ContainersPhase: Equatable {
    case loading
    /// No `docker` command on this Mac.
    case notInstalled
    /// The command failed: usually Docker isn't running.
    case unavailable
    case list([DockerContainer])
}

enum DockerPS {
    /// Docker Desktop, Homebrew, OrbStack and Rancher Desktop. Apps don't get the shell's PATH.
    static func candidates(home: String) -> [String] {
        [
            "/usr/local/bin/docker", "/opt/homebrew/bin/docker",
            home + "/.docker/bin/docker", home + "/.orbstack/bin/docker", home + "/.rd/bin/docker",
            "/Applications/Docker.app/Contents/Resources/bin/docker",
        ]
    }

    static func command(executable: String) -> Command {
        Command(executable: executable, arguments: ["ps", "--format", "{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}"], timeout: 5)
    }

    static func parse(_ output: String) -> [DockerContainer] {
        output.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 4, !fields[0].isEmpty else { return nil }
            return DockerContainer(id: fields[0], name: fields[1], image: fields[2], status: fields[3])
        }
    }
}
