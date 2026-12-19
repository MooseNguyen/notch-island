import Foundation

/// Opens folders that macOS may protect, such as the Desktop.
enum FolderAccess {
    /// A descriptor for watching `folder`. The first read of a protected folder blocks until the
    /// user answers macOS's permission prompt, so never call this on the main thread. Listing
    /// the folder first makes that wait, and a refusal, happen here and not at a later read.
    static func open(_ folder: URL) throws -> Int32 {
        _ = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        let descriptor = Darwin.open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return descriptor
    }
}
