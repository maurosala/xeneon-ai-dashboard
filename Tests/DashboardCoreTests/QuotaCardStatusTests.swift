import Foundation
import Testing
@testable import DashboardCore

struct QuotaCardStatusTests {
    @Test func statusLineForEachIntegrationState() {
        for hasReading in [false, true] {
            #expect(QuotaCardStatus.make(status: .notInstalled, hasReading: hasReading) == .notInstalled)
            #expect(QuotaCardStatus.make(status: .loginRequired, hasReading: hasReading) == .loginRequired)
            #expect(QuotaCardStatus.make(status: .unsupportedVersion, hasReading: hasReading) == .unsupportedVersion)
            #expect(QuotaCardStatus.make(status: .quotaNotApplicable, hasReading: hasReading) == .quotaNotApplicable)
            #expect(QuotaCardStatus.make(status: .needsSetup, hasReading: hasReading) == .needsSetup)
            #expect(QuotaCardStatus.make(status: .ready, hasReading: hasReading) == nil)
            #expect(QuotaCardStatus.make(status: .disabled, hasReading: hasReading) == nil)
        }
    }

    @Test func onlyASignInPromptKeepsAnOldReading() {
        #expect(QuotaCardStatus.showsReading(status: .loginRequired, hasReading: true))
        #expect(!QuotaCardStatus.showsReading(status: .loginRequired, hasReading: false))
        for status in [IntegrationStatus.notInstalled, .unsupportedVersion, .quotaNotApplicable, .needsSetup] {
            #expect(!QuotaCardStatus.showsReading(status: status, hasReading: true))
        }
        #expect(QuotaCardStatus.showsReading(status: .ready, hasReading: true))
        #expect(!QuotaCardStatus.showsReading(status: .ready, hasReading: false))
    }

    @Test func transientErrorKeepsReadingWithoutStatusLine() {
        #expect(QuotaCardStatus.make(status: .transientError("timeout"), hasReading: true) == nil)
        #expect(QuotaCardStatus.make(status: .transientError("timeout"), hasReading: false) == nil)
        #expect(QuotaCardStatus.showsReading(status: .transientError("timeout"), hasReading: true))
    }
}
