import SwiftUI
import DashboardCore

/// The content of a Claude request, as the hook relay sent it over the private socket (memory only): the questions
/// with their options, the proposed plan and the notification message in Ubuntu, the permission's tool and command in
/// amber-bordered field boxes.
struct RequestTextFacts: View {
    let text: RequestText
    /// The tool of a permission whose text names none (`SessionSnapshot.requestTool`).
    let fallbackTool: String?
    let scale: CGFloat

    var body: some View {
        switch text.kind {
        case .question:
            QuestionFacts(questions: text.questions, scale: scale)
        case .plan:
            if let plan = text.text { PlanFact(plan: plan, scale: scale) }
        case .permission:
            PermissionFacts(tool: text.toolName ?? fallbackTool, summary: text.text, scale: scale)
        case .notification:
            if let message = text.text {
                // Whole: already bounded (`RequestTextLimits.notificationMessage`).
                DetailFact(label: Copy.factMessage, prose: message, scale: scale)
            }
        case .failure:
            FailureFact(kind: text.failure, details: text.text, scale: scale)
        }
    }
}

/// Each question: "QUESTION · <header>" over its text, then "OPTIONS" (· "MULTIPLE ANSWERS ALLOWED") over "· label" lines.
private struct QuestionFacts: View {
    let questions: [RequestQuestion]
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.questionGap * scale) {
            ForEach(Array(questions.enumerated()), id: \.offset) { _, question in
                VStack(alignment: .leading, spacing: Theme.Detail.factGap * scale) {
                    // Whole: already bounded (`RequestTextLimits.question`).
                    DetailFact(label: Copy.questionLabel(header: question.header), prose: question.question, scale: scale)
                    if !question.options.isEmpty {
                        DetailFact(label: Copy.optionsLabel(multiSelect: question.multiSelect), scale: scale) {
                            OptionLines(options: question.options, scale: scale)
                        }
                    }
                }
            }
        }
    }
}

/// "· Italiano" per option, one line each, indented under their label.
private struct OptionLines: View {
    let options: [String]
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.optionGap * scale) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                DetailProse(text: Copy.option(option), lineLimit: 1, scale: scale)
            }
        }
        .padding(.leading, Theme.Detail.optionIndent * scale)
    }
}

/// "PROPOSED PLAN" over the plan, at most `Theme.Detail.planLines` lines, cut at the tail.
private struct PlanFact: View {
    let plan: String
    let scale: CGFloat

    var body: some View {
        DetailFact(label: Copy.factPlan, prose: plan, lineLimit: Theme.Detail.planLines, scale: scale)
    }
}

/// "TOOL" in an amber-bordered field box, then "COMMAND" (`Bash`) or "REQUEST" with what the tool would act on.
private struct PermissionFacts: View {
    let tool: String?
    let summary: String?
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.factGap * scale) {
            if let tool {
                DetailFact(label: Copy.factTool, text: tool, tint: Theme.Palette.waiting, scale: scale)
            }
            if let summary {
                DetailFact(
                    label: Copy.requestSummaryLabel(tool: tool), text: summary, tint: Theme.Palette.waiting,
                    lineLimit: Theme.Detail.commandLines, scale: scale
                )
            }
        }
    }
}

/// "ERROR": the category of the API error that ended the turn ("Unknown error" without one) in a coral-bordered field
/// box, then its details when Claude gave them.
struct FailureFact: View {
    let kind: StopFailureKind?
    let details: String?
    let scale: CGFloat

    var body: some View {
        DetailFact(label: Copy.factError, scale: scale) {
            VStack(alignment: .leading, spacing: Theme.Detail.factLabelGap * scale) {
                FieldBox(
                    text: Copy.stopFailure(kind ?? .unknown), tint: Theme.Palette.error, textColor: Theme.Palette.error,
                    scale: scale
                )
                if let details {
                    DetailProse(text: details, lineLimit: Theme.Detail.factLines, scale: scale)
                }
            }
        }
    }
}
