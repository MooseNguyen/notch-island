import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// One line Vision read, with its box in normalized image coordinates (origin bottom-left).
struct RecognizedLine: Equatable {
    let text: String
    let box: CGRect
}

/// Puts recognized lines in reading order: rows from top to bottom, and pieces Vision found
/// on the same row from left to right.
enum RecognizedText {
    static func join(_ lines: [RecognizedLine]) -> String? {
        let lines = lines
            .map { RecognizedLine(text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines), box: $0.box) }
            .filter { !$0.text.isEmpty }
            .sorted { $0.box.midY > $1.box.midY }
        var rows: [[RecognizedLine]] = []
        for line in lines {
            if let last = rows.last?.last,
               abs(last.box.midY - line.box.midY) < min(last.box.height, line.box.height) / 2 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        guard !rows.isEmpty else { return nil }
        return rows
            .map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ") }
            .joined(separator: "\n")
    }
}

enum TextRecognition: Equatable {
    case text(String)
    case noText
    /// The file isn't a readable image, is too big, or Vision gave up.
    case failed
}

/// Reads text in images with Apple's Vision, on this Mac; nothing leaves it.
enum TextRecognizer {
    /// Used when this macOS supports them; Vision also detects the language on its own.
    static let preferredLanguages = ["vi-VT", "en-US"]
    static let maxFileBytes = 50 * 1024 * 1024

    static func recognize(_ image: CGImage) async -> TextRecognition {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: recognizeNow(image))
            }
        }
    }

    static func recognize(fileAt url: URL, maxBytes: Int = maxFileBytes) async -> TextRecognition {
        guard let image = image(fileAt: url, maxBytes: maxBytes) else { return .failed }
        return await recognize(image)
    }

    private static func image(fileAt url: URL, maxBytes: Int) -> CGImage? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maxBytes,
              let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func recognizeNow(_ image: CGImage) -> TextRecognition {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
        let languages = preferredLanguages.filter(supported.contains)
        if !languages.isEmpty { request.recognitionLanguages = languages }
        do {
            try VNImageRequestHandler(cgImage: image).perform([request])
        } catch {
            return .failed
        }
        let lines = (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map { RecognizedLine(text: $0.string, box: observation.boundingBox) }
        }
        return RecognizedText.join(lines).map(TextRecognition.text) ?? .noText
    }
}
