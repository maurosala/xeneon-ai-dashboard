/// Minimal POSIX shell word handling for the commands we write into, and read back from, settings.json.
enum ShellSyntax {
    private static let singleQuote: Character = "'"
    private static let doubleQuote: Character = "\""
    private static let backslash: Character = "\\"

    /// Single-quotes `value`, escaping embedded single quotes as `'\''`.
    static func quoted(_ value: String) -> String {
        let quote = String(singleQuote)
        return quote + value.replacingOccurrences(of: quote, with: quote + #"\"# + quote + quote) + quote
    }

    /// The first `count` words of `command`, with quotes and backslash escapes removed.
    /// Expansions and operators are not interpreted: enough to recognise `<path> <subcommand>`.
    static func leadingWords(of command: String, count: Int) -> [String] {
        var words: [String] = []
        var current = ""
        var isInWord = false
        var quote: Character?
        var isEscaping = false

        for character in command {
            if isEscaping {
                current.append(character)
                isEscaping = false
            } else if let open = quote {
                if character == open {
                    quote = nil
                } else if character == backslash, open == doubleQuote {
                    isEscaping = true
                } else {
                    current.append(character)
                }
            } else if character == singleQuote || character == doubleQuote {
                quote = character
                isInWord = true
            } else if character == backslash {
                isEscaping = true
                isInWord = true
            } else if character.isWhitespace {
                guard isInWord else { continue }
                words.append(current)
                if words.count == count { return words }
                current = ""
                isInWord = false
            } else {
                current.append(character)
                isInWord = true
            }
        }
        if isInWord, words.count < count { words.append(current) }
        return words
    }
}
