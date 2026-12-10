import Foundation

/// Unified line diff of a configuration file, shown before `setup` / `teardown` write it.
/// Longest-common-subsequence based: fine for config files of a few hundred lines.
public enum ConfigDiff {
    private static let missingFile = "/dev/null"
    private static let oldHeader = "--- "
    private static let newHeader = "+++ "
    private static let hunkMarker = "@@"
    private static let lineBreak = "\n"
    private static let samePrefix = " "
    private static let removedPrefix = "-"
    private static let addedPrefix = "+"

    /// Empty when the texts have the same lines. A nil text is a missing file, shown as `/dev/null`.
    public static func unified(before: String?, after: String?, path: String, context: Int = 3) -> String {
        guard before != after else { return "" }
        let edits = editScript(from: lines(of: before), to: lines(of: after))
        let hunks = hunkRanges(of: edits, context: max(context, 0))
        guard !hunks.isEmpty else { return "" }
        var output = oldHeader + (before == nil ? missingFile : path) + lineBreak
        output += newHeader + (after == nil ? missingFile : path) + lineBreak
        for range in hunks {
            output += header(for: range, in: edits) + lineBreak
            output += edits[range].map { $0.text + lineBreak }.joined()
        }
        return output
    }

    // MARK: - Edit script

    private enum Edit {
        case same(String)
        case removed(String)
        case added(String)

        var isChange: Bool {
            if case .same = self { return false }
            return true
        }
        var countsInOld: Bool {
            if case .added = self { return false }
            return true
        }
        var countsInNew: Bool {
            if case .removed = self { return false }
            return true
        }
        var text: String {
            switch self {
            case .same(let line): return ConfigDiff.samePrefix + line
            case .removed(let line): return ConfigDiff.removedPrefix + line
            case .added(let line): return ConfigDiff.addedPrefix + line
            }
        }
    }

    private static func lines(of text: String?) -> [String] {
        guard let text, !text.isEmpty else { return [] }
        var lines = text.components(separatedBy: lineBreak)
        if text.hasSuffix(lineBreak) { lines.removeLast() }
        return lines
    }

    /// Walks the LCS table; at a mismatch, removals come before additions.
    private static func editScript(from old: [String], to new: [String]) -> [Edit] {
        let width = new.count + 1
        // common[i * width + j]: length of the LCS of old[i...] and new[j...]
        var common = [Int](repeating: 0, count: (old.count + 1) * width)
        for i in stride(from: old.count - 1, through: 0, by: -1) {
            for j in stride(from: new.count - 1, through: 0, by: -1) {
                common[i * width + j] = old[i] == new[j]
                    ? common[(i + 1) * width + j + 1] + 1
                    : max(common[(i + 1) * width + j], common[i * width + j + 1])
            }
        }
        var edits: [Edit] = []
        var i = 0, j = 0
        while i < old.count || j < new.count {
            if i < old.count, j < new.count, old[i] == new[j] {
                edits.append(.same(old[i])); i += 1; j += 1
            } else if i < old.count, j == new.count || common[(i + 1) * width + j] >= common[i * width + j + 1] {
                edits.append(.removed(old[i])); i += 1
            } else {
                edits.append(.added(new[j])); j += 1
            }
        }
        return edits
    }

    // MARK: - Hunks

    /// Changes closer than `2 * context` unchanged lines share a hunk.
    private static func hunkRanges(of edits: [Edit], context: Int) -> [Range<Int>] {
        let changes = edits.indices.filter { edits[$0].isChange }
        guard var first = changes.first, var last = changes.first else { return [] }
        var ranges: [Range<Int>] = []
        func close() { ranges.append(max(first - context, 0)..<min(last + context + 1, edits.count)) }
        for index in changes.dropFirst() {
            if index - last - 1 > 2 * context {
                close()
                first = index
            }
            last = index
        }
        close()
        return ranges
    }

    /// `@@ -start,count +start,count @@`; an empty side starts at the line before it (0 for an empty file).
    private static func header(for range: Range<Int>, in edits: [Edit]) -> String {
        let oldBefore = edits[..<range.lowerBound].filter(\.countsInOld).count
        let newBefore = edits[..<range.lowerBound].filter(\.countsInNew).count
        let oldCount = edits[range].filter(\.countsInOld).count
        let newCount = edits[range].filter(\.countsInNew).count
        let oldStart = oldCount == 0 ? oldBefore : oldBefore + 1
        let newStart = newCount == 0 ? newBefore : newBefore + 1
        return "\(hunkMarker) -\(oldStart),\(oldCount) +\(newStart),\(newCount) \(hunkMarker)"
    }
}
