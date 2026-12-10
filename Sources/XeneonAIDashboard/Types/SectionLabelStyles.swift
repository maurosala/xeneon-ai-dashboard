import CoreGraphics

/// Colour of one count in a section label: plain cyan, amber for "waiting", green for ready answers, coral for
/// errors.
enum LabelTone {
    case plain
    case hot
    case ready
    case error
}

/// One count beside a section title: "1 WAITING", "2 WORKING".
struct LabelCount: Hashable {
    let text: String
    let tone: LabelTone
}
