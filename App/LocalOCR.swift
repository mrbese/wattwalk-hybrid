import CoreGraphics
import Foundation
import OSLog
import UIKit
import Vision

/// Local OCR and nameplate ROI cropping using Apple's Vision framework so meter photos yield
/// both structured offline text and a crisp zoomed JPEG crop for Gemini 4 multimodal escalation.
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

    /// Detects all Vision text bounding boxes on a meter or equipment nameplate, unions them with
    /// 12% padding, and returns a sharp zoomed JPEG so cloud vision never loses small serial digits.
    static func croppedTextRegionJPEG(from imageData: Data) async -> Data? {
        guard let uiImage = UIImage(data: imageData), let cgImage = uiImage.cgImage else {
            return nil
        }
        return await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
                guard let observations = request.results, !observations.isEmpty else { return nil }
                var unionBox = observations[0].boundingBox
                for obs in observations.dropFirst() {
                    unionBox = unionBox.union(obs.boundingBox)
                }

                // Pad by 12% on each side so serial digits and CT multipliers keep margin context.
                let padX = unionBox.width * 0.12
                let padY = unionBox.height * 0.12
                let padded = CGRect(
                    x: max(0, unionBox.minX - padX),
                    y: max(0, unionBox.minY - padY),
                    width: min(1, unionBox.maxX + padX) - max(0, unionBox.minX - padX),
                    height: min(1, unionBox.maxY + padY) - max(0, unionBox.minY - padY)
                )

                // Convert Vision bottom-left normalized rect to CGImage top-left pixel rect.
                let width = CGFloat(cgImage.width)
                let height = CGFloat(cgImage.height)
                let pixelRect = CGRect(
                    x: padded.minX * width,
                    y: (1.0 - padded.maxY) * height,
                    width: padded.width * width,
                    height: padded.height * height
                ).integral

                guard pixelRect.width >= 32, pixelRect.height >= 24,
                      let cropped = cgImage.cropping(to: pixelRect)
                else {
                    return nil
                }

                let croppedImage = UIImage(cgImage: cropped, scale: uiImage.scale, orientation: uiImage.imageOrientation)
                return croppedImage.jpegData(compressionQuality: 0.90)
            } catch {
                logger.info("Vision ROI crop failed: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }.value
    }
}
