import CoreGraphics

/// Look of a glass panel: `.cool` (cyan) for every panel, `.hot` (warm, brighter, full border) only for
/// "aspetta te" rows, the one warm signal of the dashboard, `.ready` (green, static) for "Risposta pronta" rows.
enum GlassTone {
    case cool
    case hot
    case ready
}

/// Colour of one count in a section label: plain cyan, amber for "aspetta te", green for ready answers, coral for
/// errors.
enum LabelTone {
    case plain
    case hot
    case ready
    case error
}

/// One count beside a section title: "1 ASPETTA TE", "2 AL LAVORO".
struct LabelCount: Hashable {
    let text: String
    let tone: LabelTone
}
