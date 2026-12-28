import SwiftUI

struct PermissionsGuideView: View {
    @State private var screenRecordingGranted = PermissionService.hasScreenRecordingPermission()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("SnapDesk requests only the minimum macOS permissions required for each feature. No network, camera, microphone, or location access is ever requested.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(SnapDeskPermission.allCases) { permission in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: permission.systemIconName)
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: 30)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(permission.title)
                                .font(.headline)
                            Spacer()
                            if permission == .screenRecording {
                                statusBadge(granted: screenRecordingGranted)
                            } else {
                                Text("On Demand")
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(.secondary.opacity(0.15), in: Capsule())
                            }
                        }

                        Text(permission.explanation)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if permission == .screenRecording && !screenRecordingGranted {
                            HStack(spacing: 8) {
                                Button("Request Access") {
                                    _ = PermissionService.requestScreenRecordingPermission()
                                    Task { await probeStatus() }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)

                                Button("Open System Settings") {
                                    PermissionService.openScreenRecordingSettings()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button("Relaunch App") {
                                    PermissionService.relaunchApplication()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .padding(.top, 4)

                            Text("Already enabled in System Settings after reinstalling? Select SnapDesk there, click \"−\" to remove the old entry (or toggle off & on), then click Relaunch App.")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 2)
                        }
                    }
                }
                .padding(12)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack {
                Spacer()
                Button("Refresh Status") {
                    Task { await probeStatus() }
                }
                .controlSize(.small)
            }
        }
        .padding(20)
        .frame(width: 500)
        .onAppear {
            screenRecordingGranted = PermissionService.hasScreenRecordingPermission()
        }
    }

    @ViewBuilder
    private func statusBadge(granted: Bool) -> some View {
        Label(granted ? "Granted" : "Not Granted", systemImage: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(granted ? .green : .orange)
    }

    private func probeStatus() async {
        screenRecordingGranted = await PermissionService.probeScreenRecordingAccess()
    }
}
