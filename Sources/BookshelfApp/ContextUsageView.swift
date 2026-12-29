import SwiftUI
import BookshelfCore

/// Token detail for the latest request, opened from the Pi menu rather than kept in the panel header.
struct ContextUsageDetails: View {
    let usage: AgentContextUsage?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Context of the Last Request").font(.headline)
            if let usage {
                if let model = usage.model { Text(model).font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary).textSelection(.enabled) }
                if let fraction = usage.fraction {
                    ProgressView(value: fraction).tint(fraction > 0.9 ? .orange : ReaderStyle.accent)
                        .accessibilityLabel("Context used").accessibilityValue(String(format: "%.1f%%", fraction * 100))
                }
                Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 8) {
                    row("Input", usage.inputTokens)
                    row("Output", usage.outputTokens)
                    if let cached = usage.cachedInputTokens { row("Cached input", cached) }
                    if let maximum = usage.contextWindow { row("Context size", maximum) }
                }.font(.system(size: ReaderTokens.captionFont))
                if usage.contextWindow == nil { Text("This runner didn't report its context size.").font(.caption).foregroundStyle(.secondary) }
            } else { Text("Shows the token usage the runner reports after an answer. Conversations from older versions may have no usage record.").font(.system(size: ReaderTokens.captionFont)).fixedSize(horizontal: false, vertical: true) }
            Divider()
            Text("These are the input and output of the last request. A new question sends the current page and up to 12 recent messages. The full conversation stays on this Mac.")
                .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(18).frame(width: 300)
    }
    /// Short form for the Pi menu item, e.g. "12.3k / 200k (6.2%)".
    static func summary(_ usage: AgentContextUsage?) -> String? {
        guard let usage else { return nil }
        let total = compact(usage.usedTokens) + (usage.contextWindow.map { " / " + compact($0) } ?? " tokens")
        return usage.fraction.map { total + String(format: " (%.1f%%)", $0 * 100) } ?? total
    }
    private func row(_ label: String, _ count: Int) -> some View { GridRow { Text(label).foregroundStyle(.secondary); Text(count.formatted() + " tokens").monospacedDigit() } }
    private static func compact(_ value: Int) -> String {
        func short(_ number: Double, _ unit: String) -> String { String(format: number >= 100 ? "%.0f" : "%.1f", number) + unit }
        return value >= 1_000_000 ? short(Double(value) / 1_000_000, "M") : value >= 1000 ? short(Double(value) / 1000, "k") : String(value)
    }
}
