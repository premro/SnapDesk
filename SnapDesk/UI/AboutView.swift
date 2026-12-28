import AppKit
import SwiftUI

struct AboutView: View {
    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 84, height: 84)
                .accessibilityIdentifier("about-app-icon")

            VStack(spacing: 4) {
                Text("SnapDesk")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text(appVersion)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text("Created by Prem")
                .font(.headline)
                .foregroundStyle(.primary)
                .accessibilityIdentifier("about-created-by")

            Text("Offline macOS screen capture, annotation & pixel toolkit. Sandboxed with zero network access.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)

            HStack(spacing: 8) {
                Label("App Sandbox", systemImage: "lock.shield.fill")
                Label("Offline Only", systemImage: "wifi.slash")
            }
            .font(.caption)
            .foregroundStyle(.teal)
        }
        .padding(28)
        .frame(width: 360)
    }
}
