import CoreGraphics

/// What differs between the regular quota cards and the compact ones of the Edge (`Theme.Quota.regular`,
/// `Theme.Quota.compact`); sizes in base points, multiplied by the layout scale.
struct QuotaCardStyle {
    /// Ring box (the mockup's 190-point viewBox scaled down): decoration, smaller than the remaining value beside it.
    let ringBox: CGFloat
    let ringGap: CGFloat
    /// Font size of the remaining percentage: the card's most prominent element.
    let remainingValue: CGFloat
    let valueGlow: CGFloat
    /// Between the rows of a card.
    let rowGap: CGFloat
    let paddingV: CGFloat
    /// Between the cards.
    let cardSpacing: CGFloat
    /// The reset beside "RESIDUO 38%" when the line has room, saving a row (otherwise under it, as always in the
    /// regular cards).
    let placesResetBesideValue: Bool
}

/// Look of a glass panel: `.cool` (cyan) for every panel, `.hot` (amber, brighter, full border) only for
/// "aspetta te" rows, the one pulsing signal of the dashboard, `.ready` (green, static) for "Risposta pronta" rows.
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
