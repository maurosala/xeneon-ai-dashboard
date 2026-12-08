import SwiftUI
import DashboardCore

/// The settings window: the dashboard appearance only (spec "Pannello Impostazioni"). Changes apply at once.
/// Opacity and blur matter only with the translucent background, so they are disabled with the solid one.
/// Without blur a note says the opacity has a readability floor (`AppearanceSettings.effectiveBaseFillOpacity`).
/// `onWindow` receives the settings window, so the controller can bring it to the front.
struct SettingsView: View {
    @Bindable var store: AppearanceStore
    let onWindow: @MainActor (NSWindow) -> Void

    var body: some View {
        Form {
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
        .formStyle(.grouped)
        .navigationTitle(Copy.settingsTitle)
        .frame(width: ShellSettings.settingsWidth)
        .fixedSize(horizontal: false, vertical: true)
        .background { WindowAccessor(onWindow: onWindow) }
    }
}
