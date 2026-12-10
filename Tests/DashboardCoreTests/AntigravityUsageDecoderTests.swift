import Foundation
import Testing
@testable import DashboardCore

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/antigravity"))
    return try Data(contentsOf: url)
}

private let observedAt = Date(timeIntervalSince1970: 1_800_000_000)

/// A response with one group holding the given bucket objects.
private func response(buckets: [String]) -> Data {
    let body = #"{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"G","buckets":[\#(buckets.joined(separator: ","))]}]}}}"#
    return Data(body.utf8)
}

private func bucket(window: String = "weekly", fraction: String?, reset: String? = "2026-12-14T08:57:32Z") -> String {
    var members = [#""window":"\#(window)""#]
    if let fraction { members.append(#""remaining_fraction":\#(fraction)"#) }
    if let reset { members.append(#""reset_time":"\#(reset)""#) }
    return "{" + members.joined(separator: ",") + "}"
}

@Suite struct AntigravityUsageDecoderTests {
    @Test func capturedResponseGivesWeeklyOnly() throws {
        let limits = try #require(try AntigravityUsageDecoder.limits(from: fixture("usage-1.5.26"), observedAt: observedAt))
        let weekly = try #require(limits.weekly)
        #expect(weekly.usedPercent == 100)
        #expect(weekly.windowMinutes == 10_080)
        #expect(weekly.resetsAt == Date(timeIntervalSince1970: 1_797_238_652))
        #expect(limits.fiveHour == nil)
        #expect(limits.groups?.count == 1)
        #expect(limits.source == .antigravityCLI)
        #expect(limits.provider == .antigravity)
        #expect(limits.observedAt == observedAt)
    }

    @Test func twoGroupsKeepOrderAndPrimary() throws {
        let limits = try #require(try AntigravityUsageDecoder.limits(from: fixture("usage-two-groups"), observedAt: observedAt))
        #expect(limits.groups?.map(\.name) == ["Gemini Models", "Claude and GPT Models"])
        #expect(limits.weekly == limits.groups?[0].weekly)
        #expect(limits.fiveHour == limits.groups?[0].fiveHour)
        #expect(limits.weekly?.usedPercent == 50)
        let fiveHour = try #require(limits.fiveHour)
        #expect(abs(fiveHour.usedPercent - 20) < 1e-9)
        #expect(fiveHour.windowMinutes == 300)
        #expect(limits.groups?[1].fiveHour == nil)
        #expect(limits.groups?[1].weekly?.usedPercent == 0)
    }

    /// M6: the primary group is the first with a used window (one not `isNotYetUsed`), first among the groups; the
    /// others follow in response order. The real response lists the used Gemini group first; reversed, the unused
    /// "Claude and GPT models" group must not take the ring.
    @Test(arguments: [false, true]) func primaryGroupIsTheFirstUsedOne(reversed: Bool) throws {
        var data = try fixture("usage-2.39-two-groups-real")
        if reversed {
            var root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            var command = try #require(root["command"] as? [String: Any])
            var body = try #require(command["data"] as? [String: Any])
            body["groups"] = try #require(body["groups"] as? [Any]).reversed() as [Any]
            command["data"] = body
            root["command"] = command
            data = try JSONSerialization.data(withJSONObject: root)
        }
        let limits = try #require(try AntigravityUsageDecoder.limits(from: data, observedAt: observedAt))
        #expect(limits.groups?.map(\.name) == ["Gemini Models", "Claude and GPT models"])
        #expect(limits.fiveHour == limits.groups?.first?.fiveHour)
        #expect(limits.weekly == limits.groups?.first?.weekly)
        #expect(limits.weekly?.isNotYetUsed == false)
        #expect(limits.fiveHour.map { abs($0.usedPercent - 4.0066659450531) < 1e-6 } == true)
    }

    /// M6: with no used window anywhere the first group stays primary.
    @Test func unusedGroupsKeepTheFirstAsPrimary() throws {
        let unused = bucket(fraction: "1", reset: "1970-01-01T00:00:00Z")
        let body = #"{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"A","buckets":[\#(unused)]},{"name":"B","buckets":[\#(unused)]}]}}}"#
        let limits = try #require(try AntigravityUsageDecoder.limits(from: Data(body.utf8), observedAt: observedAt))
        #expect(limits.groups?.map(\.name) == ["A", "B"])
        #expect(limits.weekly?.isNotYetUsed == true)
    }

    @Test func remainingFractionShapes() throws {
        let kept: [(String, Double)] = [("0", 100), ("1", 0), ("0.37", 63)]
        for (fraction, used) in kept {
            let limits = try #require(try AntigravityUsageDecoder.limits(from: response(buckets: [bucket(fraction: fraction)]), observedAt: observedAt))
            #expect(abs(try #require(limits.weekly).usedPercent - used) < 1e-9)
        }
        for fraction in ["1.2", "-0.1", #""0.5""#, "true", "null", nil] {
            #expect(try AntigravityUsageDecoder.limits(from: response(buckets: [bucket(fraction: fraction)]), observedAt: observedAt) == nil)
        }
    }

    @Test func unknownWindowAndMissingResetAreDropped() throws {
        for dropped in [bucket(window: "daily", fraction: "0.5"), bucket(fraction: "0.5", reset: nil), bucket(fraction: "0.5", reset: "soon")] {
            #expect(try AntigravityUsageDecoder.limits(from: response(buckets: [dropped]), observedAt: observedAt) == nil)
        }
        for spelling in ["five_hour", "5h", "fiveHour"] {
            let limits = try #require(try AntigravityUsageDecoder.limits(from: response(buckets: [bucket(window: spelling, fraction: "0.5")]), observedAt: observedAt))
            #expect(limits.fiveHour?.windowMinutes == 300)
        }
    }

    @Test func countOnlyBucketIsDropped() throws {
        let countOnly = #"{"window":"weekly","remaining_count":12,"reset_time":"2026-12-14T08:57:32Z"}"#
        #expect(try AntigravityUsageDecoder.limits(from: response(buckets: [countOnly]), observedAt: observedAt) == nil)
    }

    @Test func errorStatusAndMissingGroupsAreUnsupportedFormat() throws {
        for name in ["usage-error-status", "usage-no-groups"] {
            let data = try fixture(name)
            #expect(throws: AntigravityCLIError.self) { try AntigravityUsageDecoder.limits(from: data, observedAt: observedAt) }
        }
        for text in ["[]", "nope", #"{"status":"SUCCESS","command":{"data":{"groups":"x"}}}"#] {
            #expect(throws: AntigravityCLIError.self) { try AntigravityUsageDecoder.limits(from: Data(text.utf8), observedAt: observedAt) }
        }
    }

    @Test func nothingToShowIsNil() throws {
        let data = response(buckets: [bucket(fraction: "2"), bucket(window: "daily", fraction: "0.5")])
        #expect(try AntigravityUsageDecoder.limits(from: data, observedAt: observedAt) == nil)
        let empty = Data(#"{"status":"SUCCESS","command":{"data":{"groups":[]}}}"#.utf8)
        #expect(try AntigravityUsageDecoder.limits(from: empty, observedAt: observedAt) == nil)
    }

    @Test func versionParsingAndMinimum() throws {
        let minimum = try #require(AntigravityVersion(AntigravityCLIKeys.minimumVersion))
        #expect(try #require(AntigravityVersion("1.5.26")) >= minimum)
        #expect(try #require(AntigravityVersion("1.5.21")) < minimum)
        #expect(try #require(AntigravityVersion("1.10.0")) > #require(AntigravityVersion("1.9.9")))
        #expect(AntigravityVersion("agy 1.5.26") == AntigravityVersion("1.5.26"))
        #expect(AntigravityVersion("antigravity 1.5.26\n") == AntigravityVersion("1.5.26"))
        for garbage in ["", "agy", "1.5", "1.5.x", "1.5.26.1", "-1.5.2"] {
            #expect(AntigravityVersion(garbage) == nil)
        }
    }

    @Test func outcomeIntegrationStatus() {
        let limits = ProviderLimits(provider: .antigravity, fiveHour: nil, weekly: nil, observedAt: observedAt, source: .antigravityCLI)
        #expect(AntigravityQuotaOutcome.binaryMissing.integrationStatus == .notInstalled)
        #expect(AntigravityQuotaOutcome.outdated("1.5.21").integrationStatus == .unsupportedVersion)
        #expect(AntigravityQuotaOutcome.failure(.unsupportedFormat("x")).integrationStatus == .unsupportedVersion)
        #expect(AntigravityQuotaOutcome.failure(.exited(1)).integrationStatus == .transientError("agy: exit status 1"))
        #expect(AntigravityQuotaOutcome.failure(.timedOut).integrationStatus == .transientError("agy: timed out"))
        #expect(AntigravityQuotaOutcome.failure(.outputTooLarge).integrationStatus == .transientError("agy: output too large"))
        #expect(AntigravityQuotaOutcome.failure(.launchFailed("x")).integrationStatus == .transientError("agy: launch failed (x)"))
        #expect(AntigravityQuotaOutcome.limits(limits).integrationStatus == .ready)
        #expect(AntigravityQuotaOutcome.nothingToShow.integrationStatus == .ready)
    }

    @Test func savedLimitsWithoutGroupsStillDecode() throws {
        let json = #"{"provider":"claude","observedAt":0,"source":"statusLine"}"#
        let limits = try JSONDecoder().decode(ProviderLimits.self, from: Data(json.utf8))
        #expect(limits.groups == nil)
        #expect(limits.source == .statusLine)
    }
}
