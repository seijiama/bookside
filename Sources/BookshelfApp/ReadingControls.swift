import SwiftUI
import BookshelfCore

struct NoteCountBadge: View {
    let count: NoteCount
    var body: some View {
        if count.total > 0 {
            Text(count.badge).font(.system(size: ReaderTokens.detailFont, weight: .semibold)).monospacedDigit()
                .foregroundStyle(.white).padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
                .background(Color(red: 0.79, green: 0.13, blue: 0.18), in: Capsule())
                .accessibilityLabel(counted(count.total, "note")).help(count.description)
        }
    }
}

struct ReadingActions: View {
    @ObservedObject var model: AppModel
    let book: Book
    private var summary: ReadingSummary { model.readingSummary(book) }
    var body: some View {
        if summary.status != .reading {
            Button(summary.completedCount > 0 ? "Read Again" : "Start Reading", systemImage: "book") { model.startReading(book) }
        }
        if summary.status != .finished {
            Button("Mark as Finished", systemImage: "checkmark.circle") { model.completeReading(book) }
        }
        if summary.status == .reading {
            Button(summary.completedCount > 0 ? "Cancel This Reread" : "Move to Not Started") { model.shelveReading(book) }
        }
        if summary.status == .finished {
            Button("Undo Last Finish") { model.undoReadingCompletion(book) }
        }
        Divider()
        Button("Show Reading History", systemImage: "clock") { model.showReadingHistory(book) }
    }
}

struct ReadingHistoryView: View {
    @ObservedObject var model: AppModel
    let book: Book
    @Environment(\.dismiss) private var dismiss
    private var summary: ReadingSummary { model.readingSummary(book) }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Reading History").font(.system(size: 22, weight: .semibold))
                    Text(book.title).font(.system(size: ReaderTokens.controlFont)).foregroundStyle(.secondary).lineLimit(3)
                }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            HStack {
                Label(summary.label, systemImage: summary.status.symbol).font(.system(size: ReaderTokens.bodyFont, weight: .medium))
                Spacer()
                if summary.status == .reading && summary.completedCount > 0 {
                    Text("Finished \(counted(summary.completedCount, "time"))").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
                }
            }
            ReaderHairline()
            if model.historyEntries.isEmpty {
                Text("You haven't finished this book yet.\nChoose “Mark as Finished” when you do, and the date is recorded here.")
                    .font(.system(size: ReaderTokens.controlFont)).foregroundStyle(.secondary).lineSpacing(6).padding(.vertical, 24)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(model.historyEntries.enumerated()), id: \.element.id) { index, entry in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: "checkmark.circle").foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 7) {
                                    Text("Read-through \(model.historyEntries.count - index)").font(.system(size: ReaderTokens.bodyFont, weight: .medium))
                                    Text(Date(timeIntervalSince1970: entry.completedAt).formatted(date: .abbreviated, time: .shortened))
                                        .font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
                                    if let started = entry.startedAt {
                                        Text("Started: " + Date(timeIntervalSince1970: started).formatted(date: .abbreviated, time: .omitted))
                                            .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if index == 0 && summary.status == .finished {
                                    Button("Undo Finish") { model.undoReadingCompletion(book) }.controlSize(.small)
                                        .help("Removes the latest finish and moves the book back to Reading.")
                                }
                            }.padding(.vertical, 16)
                            ReaderHairline()
                        }
                    }
                }.frame(maxHeight: 360)
            }
        }.padding(28).frame(width: 480)
    }
}
