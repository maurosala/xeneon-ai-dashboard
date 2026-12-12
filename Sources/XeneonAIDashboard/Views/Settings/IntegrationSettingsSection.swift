import SwiftUI
import DashboardCore

struct IntegrationSettingsSection: View {
    let controller: AppController

    var body: some View {
        let model = controller.viewModel
        ForEach(Provider.allCases, id: \.self) { provider in
            DisclosureGroup(Copy.providerName(provider)) {
                let check = model.lastIntegrationCheck[provider]
                Text(Copy.integrationCheck(check?.status, provider: provider))
                if let check {
                    LabeledContent(Copy.lastIntegrationCheck) { stamp(check.checkedAt) }
                }
                LabeledContent(Copy.lastHook) { stamp(model.latestHookEvents[provider]) }
                LabeledContent(Copy.selectedQuotaReading) { stamp(model.state.limits[provider]?.observedAt) }
                if provider == .claude {
                    ForEach(controller.usagePoller.menuStatusLines, id: \.self) { line in
                        Text(line).foregroundStyle(.secondary)
                    }
                }
                if model.latestHookEvents[provider] == nil {
                    Text(Copy.verifyHooks(provider)).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
        Button(Copy.refreshNow) { controller.refreshNow() }
    }

    private func stamp(_ date: Date?) -> Text {
        if let date { Text(date, format: .dateTime.month().day().hour().minute().second()) }
        else { Text(Copy.noReadingYet) }
    }
}
