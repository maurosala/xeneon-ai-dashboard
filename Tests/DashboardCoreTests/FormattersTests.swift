import Foundation
import Testing
@testable import DashboardCore

private let minute: TimeInterval = 60
private let hour: TimeInterval = 3600
private let day: TimeInterval = 86_400

@Test func durationUnderOneMinuteIsLessThanOneMinute() {
    #expect(DurationFormatter.short(0) == "<1m")
    #expect(DurationFormatter.short(59) == "<1m")
    #expect(DurationFormatter.short(-30) == "<1m")
}

@Test func durationInMinutes() {
    #expect(DurationFormatter.short(6 * minute) == "6m")
    #expect(DurationFormatter.short(59 * minute + 59) == "59m")
}

@Test func durationInHoursAndMinutes() {
    #expect(DurationFormatter.short(hour + 48 * minute) == "1h 48m")
    #expect(DurationFormatter.short(2 * hour) == "2h")
    #expect(DurationFormatter.short(23 * hour + 59 * minute) == "23h 59m")
}

@Test func durationInDaysAndHours() {
    #expect(DurationFormatter.short(3 * day + 5 * hour + 10 * minute) == "3g 5h")
    #expect(DurationFormatter.short(day) == "1g")
}

@Test func tokensBelowOneThousandArePlain() {
    #expect(TokenFormatter.compact(0) == "0")
    #expect(TokenFormatter.compact(950) == "950")
    #expect(TokenFormatter.compact(999) == "999")
}

@Test func tokensUseItalianDecimalComma() {
    #expect(TokenFormatter.compact(4_100_000) == "4,1M")
    #expect(TokenFormatter.compact(12_300) == "12,3k")
    #expect(TokenFormatter.compact(1_234_567) == "1,2M")
}

@Test func tokensDropTrailingZeroDecimal() {
    #expect(TokenFormatter.compact(12_000) == "12k")
    #expect(TokenFormatter.compact(3_000_000) == "3M")
}

@Test func tokensAboveOneHundredUnitsHaveNoDecimals() {
    #expect(TokenFormatter.compact(123_456) == "123k")
    #expect(TokenFormatter.compact(250_600_000) == "251M")
}

@Test func tokensRoundingUpPromotesToNextUnit() {
    #expect(TokenFormatter.compact(999_960) == "1M")
    #expect(TokenFormatter.compact(1_500_000_000) == "1,5B")
}

@Test func negativeTokensFormatAsZero() {
    #expect(TokenFormatter.compact(-5) == "0")
}

@Test func percentRoundsToWholeNumber() {
    #expect(PercentFormatter.whole(62) == "62%")
    #expect(PercentFormatter.whole(33.5) == "34%")
    #expect(PercentFormatter.whole(9.4) == "9%")
    #expect(PercentFormatter.whole(-1) == "0%")
}

@Test func fractionFormatsAsWholePercent() {
    #expect(PercentFormatter.whole(fraction: 0.38) == "38%")
    #expect(PercentFormatter.whole(fraction: 0.175) == "18%")
}
