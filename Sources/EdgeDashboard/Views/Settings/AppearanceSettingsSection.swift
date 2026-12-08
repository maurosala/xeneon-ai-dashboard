import SwiftUI
import DashboardCore

/// Background, opacity, blur and animations. Opacity, "Opacità piena" and blur matter only with the translucent
/// background, so they are disabled with the solid one. Without blur a note says the opacity has a readability floor
/// (`AppearanceSettings.effectiveBaseFillOpacity`).
struct AppearanceSettingsSection: View {
    @Bindable var store: AppearanceStore

    var body: some View {
        Picker(Copy.backgroundSetting, selection: $store.background) {
            ForEach(BackgroundStyle.allCases, id: \.self) { Text(Copy.backgroundStyle($0)).tag($0) }
        }
        .pickerStyle(.segmented)
        Group {
            LabeledContent(Copy.opacitySetting) {
                HStack {
                    Slider(value: $store.opacity, in: AppearanceDefaults.opacityRange, step: ShellSettings.opacityStep)
                        .labelsHidden()
                    Text(PercentFormatter.whole(fraction: store.opacity))
                        .monospacedDigit()
                    Button(Copy.fullOpacity) { store.setFullOpacity() }
                        .disabled(store.isFullyOpaque)
                }
            }
            Toggle(Copy.blurSetting, isOn: $store.isBlurred)
            if store.settings.hasReadabilityFloor {
                Text(Copy.opacityFloorNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .disabled(!store.settings.isTranslucent)
        Picker(Copy.animationSetting, selection: $store.animation) {
            ForEach(AnimationStyle.allCases, id: \.self) { Text(Copy.animationStyle($0)).tag($0) }
        }
        .pickerStyle(.segmented)
    }
}
