import Foundation
import OSLog
import UIKit
import Vision

/// Local OCR using Apple's Vision framework so nameplate photos still yield structured text
/// when the auditor is offline in a basement or mechanical room.
enum LocalOCR {
    private static let logger = Logger(subsystem: "co.wattwalk", category: "ocr")

    static func recognizeText(in imageData: Data) async -> String {
        guard let uiImage = UIImage(data: imageData), let cgImage = uiImage.cgImage else {
            return ""
        }
        return await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
                let lines = (request.results ?? []).compactMap { observation in
                    observation.topCandidates(1).first?.string
                }
                return lines.joined(separator: "\n")
            } catch {
                logger.info("Local OCR failed: \(error.localizedDescription, privacy: .public)")
                return ""
            }
        }.value
    }
}
