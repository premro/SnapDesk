import SwiftUI

struct BackgroundStylingPanel: View {
    @Bindable var viewModel: EditorViewModel

    var body: some View {
        let style = viewModel.state.backgroundStyle

        VStack(alignment: .leading, spacing: 12) {
            Toggle("Wallpaper & Frame", isOn: Binding(
                get: { style.isEnabled },
                set: { enabled in
                    viewModel.updateBackgroundStyle { $0.isEnabled = enabled }
                }
            ))
            .font(.headline)

            if style.isEnabled {
                Text("Gradient")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 54))], spacing: 8) {
                    ForEach(GradientPreset.allCases) { preset in
                        let colors = preset.colors
                        Button {
                            viewModel.updateBackgroundStyle { $0.preset = preset }
                        } label: {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [colors.start.swiftUIColor, colors.end.swiftUIColor],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(height: 28)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(style.preset == preset ? Color.white : Color.clear, lineWidth: 2)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(preset.rawValue)
                    }
                }

                sliderRow(
                    title: "Padding",
                    value: Binding(
                        get: { Double(style.padding) },
                        set: { val in viewModel.updateBackgroundStyle { $0.padding = CGFloat(val) } }
                    ),
                    range: 0...140,
                    unit: "pt"
                )

                sliderRow(
                    title: "Corners",
                    value: Binding(
                        get: { Double(style.cornerRadius) },
                        set: { val in viewModel.updateBackgroundStyle { $0.cornerRadius = CGFloat(val) } }
                    ),
                    range: 0...40,
                    unit: "pt"
                )

                sliderRow(
                    title: "Shadow",
                    value: Binding(
                        get: { Double(style.shadowRadius) },
                        set: { val in viewModel.updateBackgroundStyle { $0.shadowRadius = CGFloat(val) } }
                    ),
                    range: 0...60,
                    unit: "pt"
                )
            }
        }
    }

    private func sliderRow(title: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                    .font(.caption)
                Spacer()
                Text("\(Int(value.wrappedValue)) \(unit)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
        }
    }
}
