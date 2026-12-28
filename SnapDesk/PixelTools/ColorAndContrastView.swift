import AppKit
import Observation
import SwiftUI

@Observable
@MainActor
final class ColorPickerState {
    var activeColor: PickedColor = PickedColor(red: 34, green: 142, blue: 229)
    var foregroundColor: PickedColor = PickedColor(red: 255, green: 255, blue: 255)
    var backgroundColor: PickedColor = PickedColor(red: 20, green: 34, blue: 62)
    var lastCopiedFormat: String?

    func pickFromScreen() {
        let sampler = NSColorSampler()
        sampler.show { [weak self] selectedColor in
            guard let self, let selectedColor,
                  let picked = PickedColor(nsColor: selectedColor) else {
                return
            }
            Task { @MainActor in
                self.activeColor = picked
            }
        }
    }

    func copy(_ text: String, label: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastCopiedFormat = "Copied \(label)"
    }
}

struct ColorAndContrastView: View {
    @Bindable var state: ColorPickerState

    @State private var fgHexInput = "#FFFFFF"
    @State private var bgHexInput = "#14223E"

    var body: some View {
        let contrast = ColorMath.contrast(foreground: state.foregroundColor, background: state.backgroundColor)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Color Picker")
                    .font(.headline)
                Spacer()
                Button {
                    state.pickFromScreen()
                } label: {
                    Label("Screen Pick", systemImage: "eyedropper")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityIdentifier("color-screen-pick")
            }

            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(state.activeColor.rgbaColor.swiftUIColor)
                    .frame(width: 44, height: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(.secondary.opacity(0.4), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    formatRow(label: "HEX", value: state.activeColor.hexString)
                    formatRow(label: "RGB", value: state.activeColor.rgbString)
                    formatRow(label: "HSL", value: state.activeColor.hslString)
                }
            }

            HStack(spacing: 6) {
                Button("Set FG") {
                    state.foregroundColor = state.activeColor
                    fgHexInput = state.activeColor.hexString
                }
                .controlSize(.small)

                Button("Set BG") {
                    state.backgroundColor = state.activeColor
                    bgHexInput = state.activeColor.hexString
                }
                .controlSize(.small)

                if let status = state.lastCopiedFormat {
                    Text(status)
                        .font(.caption2)
                        .foregroundStyle(.teal)
                }
            }

            Divider()

            HStack {
                Text("WCAG Contrast Checker")
                    .font(.headline)
                Spacer()
                Text(contrast.formattedRatio)
                    .font(.system(.subheadline, design: .monospaced).weight(.bold))
                    .accessibilityIdentifier("contrast-ratio-value")
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Foreground")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    TextField("#FFFFFF", text: $fgHexInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .onChange(of: fgHexInput) { _, newValue in
                            if let parsed = PickedColor(hex: newValue) {
                                state.foregroundColor = parsed
                            }
                        }
                }

                Button {
                    let temp = state.foregroundColor
                    state.foregroundColor = state.backgroundColor
                    state.backgroundColor = temp
                    fgHexInput = state.foregroundColor.hexString
                    bgHexInput = state.backgroundColor.hexString
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
                .help("Swap foreground & background")

                VStack(alignment: .leading, spacing: 2) {
                    Text("Background")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    TextField("#14223E", text: $bgHexInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .onChange(of: bgHexInput) { _, newValue in
                            if let parsed = PickedColor(hex: newValue) {
                                state.backgroundColor = parsed
                            }
                        }
                }
            }

            Text("Sample Aa Bb 123")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(state.foregroundColor.rgbaColor.swiftUIColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(state.backgroundColor.rgbaColor.swiftUIColor, in: RoundedRectangle(cornerRadius: 8))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                wcagBadge("AA Normal", passed: contrast.aaNormal)
                wcagBadge("AA Large", passed: contrast.aaLarge)
                wcagBadge("AAA Normal", passed: contrast.aaaNormal)
                wcagBadge("AAA Large", passed: contrast.aaaLarge)
            }
        }
        .onAppear {
            fgHexInput = state.foregroundColor.hexString
            bgHexInput = state.backgroundColor.hexString
        }
    }

    private func formatRow(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
            Text(value)
                .font(.caption2.monospaced())
                .lineLimit(1)
            Spacer()
            Button {
                state.copy(value, label: label)
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.caption2)
            }
            .buttonStyle(.plain)
        }
    }

    private func wcagBadge(_ title: String, passed: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: passed ? "checkmark.circle.fill" : "xmark.circle.fill")
            Text(title)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(passed ? .green : .red)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background((passed ? Color.green : Color.red).opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
    }
}
