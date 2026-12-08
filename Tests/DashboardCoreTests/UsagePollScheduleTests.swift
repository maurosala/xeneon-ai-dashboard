import Foundation
import Testing
@testable import DashboardCore

struct UsagePollScheduleTests {
    private let now = Date(timeIntervalSince1970: 1_796_736_945)
    private let limits = ProviderLimits(provider: .claude, fiveHour: nil, weekly: nil, observedAt: Date(timeIntervalSince1970: 1))

    private func credential(expiresIn seconds: TimeInterval) -> ClaudeCredential {
        ClaudeCredential(accessToken: "t", expiresAt: now.addingTimeInterval(seconds))
    }

    @Test func noCredentialOrExpiredMeansNoRequest() {
        let schedule = UsagePollSchedule()
        #expect(!schedule.shouldRequest(credential: nil, now: now))
        #expect(!schedule.shouldRequest(credential: credential(expiresIn: -1), now: now))
        #expect(!schedule.shouldRequest(credential: credential(expiresIn: 0), now: now))
        #expect(schedule.shouldRequest(credential: credential(expiresIn: 3600), now: now))
    }

    @Test func backoffDoublesAndCapsThenResets() {
        var schedule = UsagePollSchedule()
        let credential = credential(expiresIn: 3600)
        #expect(schedule.nextDelay == 300)
        var delays: [TimeInterval] = []
        for _ in 0..<4 {
            schedule.record(.retryLater, credential: credential)
            delays.append(schedule.nextDelay)
        }
        #expect(delays == [600, 1200, 1800, 1800])
        schedule.record(.failed, credential: credential)
        #expect(schedule.nextDelay == 1800)
        schedule.record(.limits(limits), credential: credential)
        #expect(schedule.nextDelay == 300)
    }

    @Test func unauthorizedBlocksUntilExpiryChanges() {
        var schedule = UsagePollSchedule()
        let first = credential(expiresIn: 3600)
        schedule.record(.unauthorized, credential: first)
        #expect(!schedule.shouldRequest(credential: first, now: now))
        #expect(schedule.shouldRequest(credential: credential(expiresIn: 7200), now: now))
    }

    @Test func successClearsUnauthorizedBlock() {
        var schedule = UsagePollSchedule()
        let first = credential(expiresIn: 3600)
        schedule.record(.unauthorized, credential: first)
        schedule.record(.limits(limits), credential: credential(expiresIn: 7200))
        #expect(schedule.shouldRequest(credential: first, now: now))
    }

    @Test func backoffUsesTheConfiguredFactor() {
        var schedule = UsagePollSchedule()
        schedule.record(.retryLater, credential: credential(expiresIn: 3600))
        #expect(schedule.nextDelay == AppConstants.usagePollInterval * AppConstants.usagePollBackoffFactor)
    }

    /// M7: a 429's Retry-After sets the next delay, clamped to [poll interval, max backoff].
    @Test func rateLimitedHonoursRetryAfterClamped() {
        let credential = credential(expiresIn: 3600)
        var schedule = UsagePollSchedule()
        schedule.record(.rateLimited(retryAfter: 900), credential: credential)
        #expect(schedule.nextDelay == 900)
        schedule.record(.rateLimited(retryAfter: 10), credential: credential)
        #expect(schedule.nextDelay == AppConstants.usagePollInterval)
        schedule.record(.rateLimited(retryAfter: 86_400), credential: credential)
        #expect(schedule.nextDelay == AppConstants.usagePollMaxBackoff)
    }

    @Test func rateLimitedWithoutHintBacksOff() {
        var schedule = UsagePollSchedule()
        schedule.record(.rateLimited(retryAfter: nil), credential: credential(expiresIn: 3600))
        #expect(schedule.nextDelay == 600)
    }
}
