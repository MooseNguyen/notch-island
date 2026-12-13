import Foundation

struct JSONToolError: Error, Equatable {
    let message: String
}

/// Pretty-prints or minifies JSON text.
enum JSONTool {
    enum Mode { case pretty, minify }

    static func format(_ text: String, mode: Mode) -> Result<String, JSONToolError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(JSONToolError(message: "Paste some JSON first.")) }
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: Data(trimmed.utf8), options: [.fragmentsAllowed])
        } catch {
            return .failure(JSONToolError(message: parserMessage(error)))
        }
        // Sorted keys keep the output stable; JSONSerialization does not preserve input order.
        var options: JSONSerialization.WritingOptions = [.fragmentsAllowed, .withoutEscapingSlashes, .sortedKeys]
        if mode == .pretty { options.insert(.prettyPrinted) }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: options),
              let output = String(data: data, encoding: .utf8) else {
            return .failure(JSONToolError(message: "Could not format this JSON."))
        }
        return .success(output)
    }

    /// Foundation's parser explains what went wrong in its debug description.
    private static func parserMessage(_ error: Error) -> String {
        let nsError = error as NSError
        let detail = nsError.userInfo[NSDebugDescriptionErrorKey] as? String
        return "Invalid JSON" + (detail.map { ": \($0)" } ?? ".")
    }
}
