import AppKit
import CoreGraphics
import Foundation
import UniformTypeIdentifiers

enum FilenameTemplateEngine {
    static func render(
        template: String,
        mode: CaptureMode,
        pixelSize: CGSize,
        date: Date = Date(),
        sequenceNumber: Int = 1
    ) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateStr = dateFormatter.string(from: date)

        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.dateFormat = "HH-mm-ss"
        let timeStr = timeFormatter.string(from: date)

        let modeTag: String
        switch mode {
        case .area: modeTag = "Area"
        case .window: modeTag = "Window"
        case .fullScreen: modeTag = "Screen"
        case .repeatLastArea: modeTag = "Repeat"
        case .delayed: modeTag = "Delayed"
        case .scrolling: modeTag = "Scrolling"
        }

        var resolved = template.trimmingCharacters(in: .whitespacesAndNewlines)
        if resolved.isEmpty {
            resolved = "SnapDesk {date} {time}"
        }
        resolved = resolved
            .replacingOccurrences(of: "{date}", with: dateStr)
            .replacingOccurrences(of: "{time}", with: timeStr)
            .replacingOccurrences(of: "{datetime}", with: "\(dateStr)_\(timeStr)")
            .replacingOccurrences(of: "{mode}", with: modeTag)
            .replacingOccurrences(of: "{width}", with: "\(Int(pixelSize.width))")
            .replacingOccurrences(of: "{height}", with: "\(Int(pixelSize.height))")
            .replacingOccurrences(of: "{n}", with: "\(sequenceNumber)")

        // Sanitize characters unsafe for macOS filenames
        let unsafe = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = resolved.components(separatedBy: unsafe).joined(separator: "-")
        return cleaned.isEmpty ? "SnapDesk_\(dateStr)_\(timeStr)" : cleaned
    }
}

enum ExportService {
    @MainActor
    static func chooseDefaultFolder(preferences: AppPreferences) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Default Folder"
        panel.message = "Choose where SnapDesk saves screenshots when Quick Save is used."

        guard panel.runModal() == .OK, let url = panel.url else { return }

        if let bookmark = try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            preferences.defaultFolderBookmark = bookmark
            preferences.defaultFolderDisplayName = url.path
        } else if let standardBookmark = try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            preferences.defaultFolderBookmark = standardBookmark
            preferences.defaultFolderDisplayName = url.path
        }
    }

    @MainActor
    static func clearDefaultFolder(preferences: AppPreferences) {
        preferences.defaultFolderBookmark = nil
        preferences.defaultFolderDisplayName = "Not configured (asks on save)"
    }

    @MainActor
    static func saveImage(
        _ cgImage: CGImage,
        mode: CaptureMode,
        preferences: AppPreferences,
        forceSavePanel: Bool = false
    ) -> URL? {
        let format = preferences.exportFormat
        guard let data = ExportRenderer.encodeMetadataStripped(
            cgImage,
            format: format,
            jpegQuality: preferences.jpegQuality
        ) else {
            return nil
        }

        let baseName = FilenameTemplateEngine.render(
            template: preferences.filenameTemplate,
            mode: mode,
            pixelSize: CGSize(width: cgImage.width, height: cgImage.height)
        )
        let filename = "\(baseName).\(format.fileExtension)"

        if !forceSavePanel, let bookmarkData = preferences.defaultFolderBookmark {
            if let folderURL = resolveFolderBookmark(bookmarkData) {
                let accessed = folderURL.startAccessingSecurityScopedResource()
                defer {
                    if accessed { folderURL.stopAccessingSecurityScopedResource() }
                }
                let targetURL = uniqueDestinationURL(in: folderURL, baseName: baseName, ext: format.fileExtension)
                if (try? data.write(to: targetURL, options: .atomic)) != nil {
                    return targetURL
                }
            }
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = format == .png ? [.png] : [.jpeg]
        panel.nameFieldStringValue = filename
        guard panel.runModal() == .OK, let url = panel.url else {
            return nil
        }
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    @MainActor
    static func copyImageToClipboard(
        _ cgImage: CGImage,
        pointSize: CGSize,
        pasteboard: NSPasteboard = .general
    ) {
        pasteboard.clearContents()
        let nsImage = NSImage(cgImage: cgImage, size: pointSize)
        pasteboard.writeObjects([nsImage])
        if let pngData = ExportRenderer.encodeMetadataStripped(cgImage, format: .png) {
            pasteboard.setData(pngData, forType: .png)
        }
    }

    static func writeTemporaryDragFile(for cgImage: CGImage, format: ExportImageFormat = .png) -> URL? {
        guard let data = ExportRenderer.encodeMetadataStripped(cgImage, format: format, jpegQuality: 0.92) else {
            return nil
        }
        let filename = "SnapDesk_\(UUID().uuidString.prefix(8)).\(format.fileExtension)"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    static func resolveFolderBookmark(_ bookmarkData: Data) -> URL? {
        var isStale = false
        if let scopedURL = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) {
            return scopedURL
        }
        return try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
    }

    private static func uniqueDestinationURL(in folder: URL, baseName: String, ext: String) -> URL {
        var candidate = folder.appendingPathComponent("\(baseName).\(ext)")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(baseName) (\(counter)).\(ext)")
            counter += 1
        }
        return candidate
    }
}
