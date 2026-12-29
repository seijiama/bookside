import SwiftUI
import BookshelfCore

struct ReadingShelfView: View {
    @ObservedObject var model: AppModel
    private let columns = [GridItem(.adaptive(minimum: 280, maximum: 440), spacing: 16, alignment: .top)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.shelfStatus.title).font(.system(size: 24, weight: .semibold))
                        .accessibilityIdentifier("reading-shelf-heading")
                    Text("\(counted(model.shelfBooks.count, "book")), \(model.sortPreferences.label)")
                        .font(.system(size: ReaderTokens.controlFont)).foregroundStyle(.secondary)
                }
                Spacer()
                LibrarySortMenu(model: model)
                if model.activeBook != nil {
                    Button("Open Book") { model.readingShelfVisible = false }
                        .controlSize(.large).accessibilityLabel("Back to the open book")
                }
            }.padding(28)
            ReaderHairline().padding(.horizontal, 28)
            if model.shelfBooks.isEmpty { emptyShelf }
            else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                        ForEach(model.shelfBooks) { book in ReadingBookCard(book: book, model: model) }
                    }.padding(28)
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var emptyShelf: some View {
        VStack(spacing: 16) {
            Image(systemName: model.shelfStatus.symbol).font(.system(size: 40, weight: .light)).foregroundStyle(.secondary)
                .frame(width: 84, height: 84)
                .background(ReaderStyle.muted, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusPanel))
            Text(model.libraryQuery.isEmpty ? emptyTitle : "No books match your search.")
                .font(.system(size: 20, weight: .medium))
            Text(model.libraryQuery.isEmpty ? emptyMessage : "Clear the search to see every book on this shelf.")
                .font(.system(size: ReaderTokens.controlFont)).foregroundStyle(.secondary).lineSpacing(6).multilineTextAlignment(.center)
            if !model.libraryQuery.isEmpty {
                Button("Clear Search") { model.libraryQuery = "" }.controlSize(.large)
            } else {
                Button("Show All Books") { model.showLibrary() }.buttonStyle(.borderedProminent).controlSize(.large)
            }
        }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var emptyTitle: String {
        switch model.shelfStatus {
        case .unread: return model.books.isEmpty ? "Add books to your library" : "You've started every book"
        case .reading: return "Books you're reading appear here"
        case .finished: return "Keep a record of the books you finish"
        }
    }
    private var emptyMessage: String {
        switch model.shelfStatus {
        case .unread: return "New PDFs appear here."
        case .reading: return "Open a book in the library or choose “Start Reading”.\nYou'll see your place and how many times you've read it."
        case .finished: return "Choose “Mark as Finished” in a book's menu to move it here.\nEarlier read-throughs are kept when you read it again."
        }
    }
}

private struct ReadingBookCard: View {
    let book: Book
    @ObservedObject var model: AppModel
    private var summary: ReadingSummary { model.readingSummary(book) }
    private var count: NoteCount { model.noteCount(book) }
    private var progress: Double { book.pageCount > 0 ? min(max(Double(book.lastPage) / Double(book.pageCount), 0), 1) : 0 }
    private var openLabel: String {
        switch summary.status {
        case .unread: return "Open Book"
        case .reading: return "Continue Reading"
        case .finished: return "Open Again"
        }
    }
    private func open() {
        if summary.status == .unread { model.startReading(book) }
        else { model.selectBook(book) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 4) {
                Button(action: open) {
                    HStack(alignment: .top, spacing: 16) {
                        BookThumbnail(book: book).frame(width: 56, height: 80)
                            .shadow(color: .black.opacity(0.09), radius: 3, y: 2)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(book.title).font(.system(size: 16, weight: .semibold)).lineLimit(3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(model.activeBook?.id == book.id ? "Open now" : book.displayCategory)
                                .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }.frame(height: 84, alignment: .top).frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("\(book.title) \(openLabel)")
                Menu { ReadingActions(model: model, book: book) } label: {
                    Image(systemName: "ellipsis").font(.system(size: ReaderTokens.bodyFont)).frame(width: 24, height: 28)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Change reading status of \(book.title)")
            }
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label(summary.label, systemImage: summary.status.symbol).font(.system(size: ReaderTokens.captionFont, weight: .medium))
                    Spacer()
                    if summary.status == .reading && book.pageCount > 0 {
                        Text("\(Int((progress * 100).rounded()))%").font(.system(size: ReaderTokens.captionFont)).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                if summary.status == .reading {
                    ProgressView(value: progress).tint(ReaderStyle.accent).accessibilityHidden(true)
                    Text(book.pageCount > 0 ? "PDF p. \(book.lastPage) of \(book.pageCount)" : "Pages not checked yet")
                        .font(.system(size: ReaderTokens.detailFont)).monospacedDigit().foregroundStyle(.secondary)
                } else {
                    Text(summary.lastCompletedAt.map { "Last finished " + Date(timeIntervalSince1970: $0).formatted(date: .abbreviated, time: .omitted) }
                         ?? "Your progress is recorded once you start reading.")
                        .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
                }
            }.frame(height: 60, alignment: .top)
            ReaderHairline()
            HStack(spacing: 8) {
                Button(action: open) { Label(openLabel, systemImage: "book.pages").font(.system(size: ReaderTokens.captionFont, weight: .medium)) }
                    .buttonStyle(.plain).accessibilityLabel("\(book.title) \(openLabel)")
                Spacer(minLength: 4)
                if !FileAccess.hasLocalData(book.url) {
                    Image(systemName: "icloud.and.arrow.down").foregroundStyle(.secondary).accessibilityLabel("Needs download from iCloud")
                }
                if count.total > 0 {
                    Button { model.showNotes(book) } label: {
                        HStack(spacing: 5) { Image(systemName: "note.text").foregroundStyle(.secondary); NoteCountBadge(count: count) }
                    }.buttonStyle(.plain).help(count.description)
                        .accessibilityLabel("Show \(counted(count.total, "note")) on \(book.title)")
                }
            }.frame(height: 24)
        }.foregroundStyle(.primary).padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(ReaderStyle.panel, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusPanel, style: .continuous))
            .modifier(ReaderSurfaceBorder(radius: ReaderTokens.radiusPanel))
    }
}
