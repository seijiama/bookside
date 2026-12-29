import SwiftUI
import BookshelfCore

/// Menu item that shows the native checkmark for the current choice. The Pi composer's
/// scope, explanation and model menus all mark their selection this way.
struct PiMenuChoice: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View { Toggle(title, isOn: Binding(get: { selected }, set: { _ in action() })) }
}

enum PiExplanation: String, CaseIterable, Identifiable {
    case auto, explain, compare, visualize, trace, check, pretest
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: return "Auto"
        case .explain: return "Plain Explanation"
        case .compare: return "Comparison Table"
        case .visualize: return "Visual"
        case .trace: return "Find Where I'm Stuck"
        case .check: return "Check My Explanation"
        case .pretest: return "Pre-Reading Questions"
        }
    }
    /// Tutoring modes run over several turns: Pi asks, the reader answers in the next message.
    /// They stay selected so each answer is read under the same protocol, and end when the reader
    /// picks another mode or starting prompt, switches books or clears the conversation.
    var isTutoring: Bool { self == .trace || self == .check || self == .pretest }
    /// The mode after choosing a starting prompt. A plain prompt leaves a tutoring mode
    /// because it is a new question, not an answer to Pi's last check.
    func starting(_ requested: PiExplanation?) -> PiExplanation { requested ?? (isTutoring ? .auto : self) }
    var placeholder: String {
        switch self {
        case .trace: return "Ask about a sentence you're stuck on, or answer Pi's question."
        case .check: return "Explain it in your own words, or rework the part Pi pointed out."
        case .pretest: return "Ask about the pages you've read so far. Write guesses under each question."
        default: return "Ask Pi about this book."
        }
    }
    init(skill: String) { self = PiExplanation(rawValue: skill) ?? .auto }
}

/// A starting prompt fills the composer and may switch the explanation mode. Nothing is sent
/// until the reader sends it.
struct PiStarter: Equatable {
    let title: String
    let prompt: String
    var mode: PiExplanation? = nil

    static let fixed: [PiStarter] = [
        PiStarter(title: "Explain this page simply", prompt: "Explain the key points of this page in simple terms, with a small example."),
        PiStarter(title: "Summarize this chapter", prompt: "Summarize the key points of the chapter I'm reading."),
        PiStarter(title: "Quiz me", prompt: "Give me a 3-question quiz on what I've read so far. Put the answers separately at the end."),
    ]
    static let check = PiStarter(title: "Check my explanation", prompt: "I'll explain this in my own words. Check it against the relevant pages of this book.\n\nMy explanation: ", mode: .check)
    /// The stuck sentence goes into the question itself, so later answers keep it in the
    /// conversation history after the selection is gone.
    static func trace(selection: String) -> PiStarter {
        let sentence = selection.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let quote = sentence.count > 200 ? String(sentence.prefix(200)) + "…" : sentence
        return PiStarter(title: "I'm stuck on this sentence", prompt: "“\(quote)”\nI'm stuck on this sentence. Find the concepts it depends on earlier in this book.", mode: .trace)
    }
    /// Pre-reading questions for the chapter the reader is opening. The page range in the
    /// question tells Pi which pages lie ahead.
    static func pretest(chapter: BookOutlineEntry) -> PiStarter {
        let title = chapter.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (title.isEmpty ? "this chapter" : "“\(title)”") + " (pp. \(chapter.startPage)–\(chapter.endPage))"
        return PiStarter(title: "Get pre-reading questions", prompt: "Give me 2 or 3 pre-reading questions to try before I read \(name). It's fine if I get them wrong.", mode: .pretest)
    }
    /// The trace prompt needs a selected sentence; the check prompt leaves room for the reader's own words.
    static func all(selection: String) -> [PiStarter] {
        let stuck = selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : [trace(selection: selection)]
        return stuck + fixed + [check]
    }
}

struct PiSuggestions: View {
    var selection = ""
    let choose: (PiStarter) -> Void
    var body: some View {
        let items = PiStarter.all(selection: selection)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chips(items) }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { start in
                    HStack(spacing: 6) { chips(Array(items[start..<min(start + 2, items.count)])) }
                }
            }
            VStack(alignment: .leading, spacing: 6) { chips(items) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func chips(_ items: [PiStarter]) -> some View {
        ForEach(items, id: \.title) { item in
            Button(item.title) { choose(item) }
                .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                .help((item.mode.map { "Switch to \($0.title) and fill in: " } ?? "Fill in: ") + item.prompt)
        }
    }
}

/// Offered only at the start of an outline chapter. Choosing it fills the composer like any
/// starting prompt; closing it stops the offer for this book until the app restarts.
struct PiPretestOffer: View {
    let chapter: BookOutlineEntry
    let choose: (PiStarter) -> Void
    let decline: () -> Void
    var body: some View {
        let starter = PiStarter.pretest(chapter: chapter)
        HStack(spacing: 2) {
            Button(starter.title) { choose(starter) }
                .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                .help("Switch to Pre-Reading Questions and fill in: " + starter.prompt)
            ReaderIconButton(symbol: "xmark", label: "Dismiss pre-reading suggestion", compact: true, action: decline)
        }.accessibilityElement(children: .contain).accessibilityIdentifier("pi-pretest-offer")
    }
}

/// Pre-reading questions under Pi's reply. An answer and its page stay hidden until the reader's
/// position reaches that page; then the guess and the answer sit together for comparison.
struct PiPretestCard: View {
    let set: PretestSet
    let commitGuess: (_ question: String, _ guess: String) -> Void
    let openPage: (Int) -> Void
    var body: some View {
        let revealed = set.questions.filter { $0.revealed != nil }.count
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("Pre-Reading Questions").font(.system(size: ReaderTokens.captionFont, weight: .semibold))
                Spacer(minLength: 4)
                if !set.questions.isEmpty {
                    Text("\(revealed) of \(set.questions.count) revealed").font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            ForEach(Array(set.questions.enumerated()), id: \.element.id) { index, item in
                PiPretestRow(number: index + 1, item: item, commit: { commitGuess(item.id, $0) }, openPage: openPage)
            }
            if set.dropped > 0 {
                Text(set.questions.isEmpty ? "There are no questions to show, because no answer page could be confirmed." : "Left out \(counted(set.dropped, "question")) because the answer page couldn't be confirmed.")
                    .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(ReaderStyle.panel, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusMedium, style: .continuous))
            .modifier(ReaderSurfaceBorder(radius: ReaderTokens.radiusMedium))
            .accessibilityElement(children: .contain).accessibilityIdentifier("pi-pretest-card")
    }
}

private struct PiPretestRow: View {
    let number: Int
    let item: PretestQuestion
    let commit: (String) -> Void
    let openPage: (Int) -> Void
    @State private var guess = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(number). \(item.question)").font(.system(size: ReaderTokens.bodyFont, weight: .medium)).lineSpacing(3)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if item.revealed == nil {
                TextField("Guess before you read", text: $guess, axis: .vertical)
                    .textFieldStyle(.roundedBorder).font(.system(size: ReaderTokens.controlFont)).lineLimit(1...4)
                    .onChange(of: guess) { _, value in commit(value) }
                    .accessibilityLabel("Guess for question \(number)")
                Label("The answer appears when you reach its page.", systemImage: "lock")
                    .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
            } else {
                Button("Answer on p. \(item.answerPage)") { openPage(item.answerPage) }
                    .buttonStyle(.plain).foregroundStyle(ReaderStyle.accent).font(.system(size: ReaderTokens.detailFont, weight: .semibold))
                    .help("Go to p. \(item.answerPage)")
                Text(item.answer).font(.system(size: ReaderTokens.controlFont)).lineSpacing(3)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Text("Your guess: " + ((item.guess?.isEmpty ?? true) ? "none" : item.guess!))
                    .font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.onAppear { guess = item.guess ?? "" }
    }
}

/// Shown in place of suggestions when Pi cannot answer yet. Sign-in itself stays in Settings.
struct PiConnectionNotice: View {
    let block: PiComposerBlock
    let connect: () -> Void
    let recheck: () -> Void
    private var title: String {
        switch block {
        case .nodeMissing: return "Node.js is required"
        case .bridgeMissing: return "The Pi module is missing"
        case .accountDisconnected(let backend): return "Connect your \(backend.title) account"
        default: return "The connection couldn't be checked"
        }
    }
    private var detail: String {
        switch block {
        case .nodeMissing: return "Pi runs Claude Code or Codex with Node.js 22.19 or later. Install it, then check the connection again."
        case .bridgeMissing: return "This build doesn't include the Pi module. Reinstall Bookside."
        case .accountDisconnected(let backend):
            return "Pi answers through the official \(backend == .claude ? "Claude Code" : "Codex") sign-in. Connect an account or choose another runner in Settings > Pi."
        default: return "Check your account and runner in Settings > Pi."
        }
    }
    var body: some View {
        PiGutterRow { PiStatusMark(kind: .needsYou) } content: {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: ReaderTokens.controlFont, weight: .semibold))
                Text(detail).font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Connect", action: connect).buttonStyle(.borderedProminent)
                        .help("Opens the Pi tab in Settings.")
                    if block != .bridgeMissing { Button("Check Again", action: recheck).help("Checks the connection again.") }
                }.controlSize(.small).padding(.top, 2)
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("pi-connection-card")
    }
}

/// Transcript layout: status marks sit in a narrow leading column and every line of text starts after it.
enum PiTranscript {
    static let gutter: CGFloat = 18
}

struct PiGutterRow<Mark: View, Content: View>: View {
    private let alignment: VerticalAlignment
    private let mark: Mark
    private let content: Content
    init(alignment: VerticalAlignment = .firstTextBaseline, @ViewBuilder mark: () -> Mark, @ViewBuilder content: () -> Content) {
        self.alignment = alignment; self.mark = mark(); self.content = content()
    }
    var body: some View {
        HStack(alignment: alignment, spacing: 0) {
            mark.frame(width: PiTranscript.gutter, alignment: .leading)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Status vocabulary shared by steps, turns and connection notices:
/// spinner while running, orange ring when the reader has to act, green dot when done.
struct PiStatusMark: View {
    enum Kind { case running, needsYou, done, settled }
    let kind: Kind
    var body: some View {
        switch kind {
        case .running: ProgressView().controlSize(.mini).accessibilityLabel("In progress")
        case .needsYou: Image(systemName: "smallcircle.filled.circle").font(.system(size: ReaderTokens.footnoteFont, weight: .semibold)).foregroundStyle(.orange)
        case .done: Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(.green)
        case .settled: Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(.tertiary)
        }
    }
}

/// One tool step: "● Read book (pp. 27–29)" with its result "└ Read 3 pages" underneath.
struct PiStepRow: View {
    let step: ChatStep
    private var mark: PiStatusMark.Kind {
        switch step.state {
        case "running": return .running
        case "done": return .done
        case "failed": return .needsYou
        default: return .settled
        }
    }
    private var stateLabel: String {
        switch step.state {
        case "running": return "In progress"
        case "done": return "Done"
        case "failed": return "Not finished"
        default: return "Stopped"
        }
    }
    var body: some View {
        PiGutterRow { PiStatusMark(kind: mark) } content: {
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title).fontWeight(.semibold) + Text(step.detail.map { " (\($0))" } ?? "").foregroundStyle(.secondary)
                if let result = step.result, !result.isEmpty { Text("└ " + result).foregroundStyle(.secondary) }
            }.font(.system(size: ReaderTokens.captionFont)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel([step.title, step.detail, stateLabel, step.result].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

/// Muted line that closes a turn, e.g. "Worked for 12s, finished 9:41 PM, Claude / Sonnet".
enum PiTurnWording {
    static func duration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total < 60 { return "\(total)s" }
        if total < 3600 { return total % 60 == 0 ? "\(total / 60)m" : "\(total / 60)m \(total % 60)s" }
        let minutes = total % 3600 / 60
        return minutes == 0 ? "\(total / 3600)h" : "\(total / 3600)h \(minutes)m"
    }
    static func clock(_ time: Double, now: Date = Date()) -> String {
        let date = Date(timeIntervalSince1970: time)
        return Calendar.current.isDate(date, inSameDayAs: now)
            ? date.formatted(date: .omitted, time: .shortened) : date.formatted(date: .abbreviated, time: .shortened)
    }
    /// Replies saved before turns were timed only name their state and speaker.
    static func finished(_ message: BookChatMessage, speaker: String, now: Date = Date()) -> String {
        var parts: [String] = []
        if let finished = message.finished { parts.append("Worked for " + duration(finished - message.created)) }
        switch message.state {
        case "complete": if let finished = message.finished { parts.append("finished " + clock(finished, now: now)) }
        case "failed": parts.append(parts.isEmpty ? "Not finished" : "not finished")
        default: parts.append(parts.isEmpty ? "Stopped" : "stopped")
        }
        return (parts + [speaker]).joined(separator: ", ")
    }
    static func running(started: Double, writing: Bool, now: Date) -> String {
        (writing ? "Writing, " : "Thinking, ") + duration(now.timeIntervalSince1970 - started)
    }
}
