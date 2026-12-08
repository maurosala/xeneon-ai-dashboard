import Foundation
import Testing
@testable import DashboardCore

struct QuotaCardStatusTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func statusLineForEachIntegrationState() {
        #expect(QuotaCardStatus.make(status: .notInstalled) == .notInstalled)
        #expect(QuotaCardStatus.make(status: .loginRequired) == .loginRequired)
        #expect(QuotaCardStatus.make(status: .unsupportedVersion) == .unsupportedVersion)
        #expect(QuotaCardStatus.make(status: .quotaNotApplicable) == .quotaNotApplicable)
        #expect(QuotaCardStatus.make(status: .needsSetup) == .needsSetup)
        #expect(QuotaCardStatus.make(status: .ready) == nil)
        #expect(QuotaCardStatus.make(status: .disabled) == nil)
    }

    /// Ruling R3: a missing CLI or a sign-in keeps the reading under the line; the other statuses replace it.
    @Test func notInstalledAndLoginRequiredKeepAReading() {
        #expect(QuotaCardStatus.notInstalled.keepsReading(hasReading: true))
        #expect(QuotaCardStatus.loginRequired.keepsReading(hasReading: true))
        for status in [QuotaCardStatus.notInstalled, .loginRequired, .unsupportedVersion, .quotaNotApplicable, .needsSetup] {
            #expect(!status.keepsReading(hasReading: false))
        }
        for status in [QuotaCardStatus.unsupportedVersion, .quotaNotApplicable, .needsSetup] {
            #expect(!status.keepsReading(hasReading: true))
        }
    }

    /// Ruling R3: Phase 1 showed a fresh Anthropic reading whatever the CLI; no `claude` binary must not hide it.
    @Test func claudeNotInstalledKeepsAFreshAnthropicReading() throws {
        let display = ProviderLimitDisplay(
            fiveHour: .official(18, resetsAt: now.addingTimeInterval(3600)), weekly: .official(40, resetsAt: now),
            source: .anthropicAPI, observedAt: now
        )
        let status = try #require(QuotaCardStatus.make(status: .notInstalled))

        #expect(display.hasReading)
        #expect(status.keepsReading(hasReading: display.hasReading))
    }

    @Test func aProviderNeverReadHasNoReading() {
        let display = ProviderLimitDisplay(
            fiveHour: .unavailable(recentEffectiveTokens: 0), weekly: .unavailable(recentEffectiveTokens: 0)
        )
        #expect(!display.hasReading)
        #expect(QuotaCardStatus.make(status: .notInstalled)?.keepsReading(hasReading: display.hasReading) == false)
    }

    @Test func transientErrorKeepsReadingWithoutStatusLine() {
        #expect(QuotaCardStatus.make(status: .transientError("timeout")) == nil)
    }

    @Test func showsReadoutWithoutStatusLineOrOverAKeptReading() {
        for status in [nil, IntegrationStatus.ready, .disabled, .transientError("x")] {
            #expect(QuotaCardStatus.showsReadout(integration: status, hasReading: false))
        }
        #expect(QuotaCardStatus.showsReadout(integration: .loginRequired, hasReading: true))
        #expect(!QuotaCardStatus.showsReadout(integration: .loginRequired, hasReading: false))
        #expect(!QuotaCardStatus.showsReadout(integration: .quotaNotApplicable, hasReading: true))
    }
}
