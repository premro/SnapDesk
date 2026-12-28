import AppKit
import CoreGraphics
import Foundation
import Vision

enum VisionAnalysisError: LocalizedError {
    case noTextFound
    case noBarcodeFound

    var errorDescription: String? {
        switch self {
        case .noTextFound:
            return "No readable text was detected in this image."
        case .noBarcodeFound:
            return "No QR code or barcode was detected in this image."
        }
    }
}

enum VisionAnalyzer {
    /// Performs 100% on-device OCR using Apple Vision.
    static func recognizeText(in image: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            try handler.perform([request])

            let lines = (request.results ?? []).compactMap { observation in
                observation.topCandidates(1).first?.string
            }
            let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !joined.isEmpty else {
                throw VisionAnalysisError.noTextFound
            }
            return joined
        }.value
    }

    /// Detects QR codes and barcodes 100% on-device using Apple Vision.
    static func detectBarcodes(in image: CGImage) async throws -> [String] {
        try await Task.detached(priority: .userInitiated) {
            let request = VNDetectBarcodesRequest()
            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            try handler.perform([request])

            let payloads = (request.results ?? []).compactMap { observation in
                observation.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty }

            guard !payloads.isEmpty else {
                throw VisionAnalysisError.noBarcodeFound
            }
            return payloads
        }.value
    }

    @MainActor
    static func copyToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }
}
