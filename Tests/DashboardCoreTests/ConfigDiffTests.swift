import Testing
@testable import DashboardCore

struct ConfigDiffTests {
    private let path = "/tmp/x/hooks.json"

    @Test func newFileDiffAgainstDevNull() {
        let diff = ConfigDiff.unified(before: nil, after: "{\n  \"a\" : 1\n}\n", path: path)
        #expect(diff == """
            --- /dev/null
            +++ \(path)
            @@ -0,0 +1,3 @@
            +{
            +  "a" : 1
            +}

            """)
    }

    @Test func deletedFileDiffAgainstDevNull() {
        let diff = ConfigDiff.unified(before: "{\n}\n", after: nil, path: path)
        #expect(diff == """
            --- \(path)
            +++ /dev/null
            @@ -1,2 +0,0 @@
            -{
            -}

            """)
    }

    @Test func contextAndHunkHeaders() {
        let before = (1...12).map { "line \($0)" }.joined(separator: "\n") + "\n"
        var lines = (1...12).map { "line \($0)" }
        lines[1] = "line two"          // change near the top
        lines.insert("inserted", at: 10) // insertion near the bottom, far from the first change
        let after = lines.joined(separator: "\n") + "\n"

        let diff = ConfigDiff.unified(before: before, after: after, path: path, context: 2)
        #expect(diff == """
            --- \(path)
            +++ \(path)
            @@ -1,4 +1,4 @@
             line 1
            -line 2
            +line two
             line 3
             line 4
            @@ -9,4 +9,5 @@
             line 9
             line 10
            +inserted
             line 11
             line 12

            """)
    }

    @Test func nearbyChangesShareOneHunk() {
        let before = "a\nb\nc\nd\ne\n"
        let after = "a\nB\nc\nD\ne\n"
        let diff = ConfigDiff.unified(before: before, after: after, path: path, context: 1)
        #expect(diff.components(separatedBy: "@@ -").count == 2)
        #expect(diff.contains("@@ -1,5 +1,5 @@"))
    }

    @Test func identicalTextsGiveEmptyDiff() {
        #expect(ConfigDiff.unified(before: "same\n", after: "same\n", path: path).isEmpty)
        #expect(ConfigDiff.unified(before: nil, after: nil, path: path).isEmpty)
    }
}
