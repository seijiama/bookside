import SwiftUI
import PDFKit
import CryptoKit
import BookshelfCore

struct BookSidebar: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "books.vertical").foregroundStyle(.secondary)
                Text("My Library").font(.system(size: 16, weight: .semibold))
                Spacer()
                if model.activeBook != nil {
                    ReaderIconButton(symbol: "scope", label: "Find the open book") { model.revealCurrentBook() }
                }
                Text("\(model.books.count)").font(.system(size: ReaderTokens.detailFont, weight: .medium)).monospacedDigit()
                    .foregroundStyle(.secondary).padding(.horizontal, 7).padding(.vertical, 3)
                    .background(ReaderStyle.muted, in: Capsule())
                    .accessibilityLabel(counted(model.books.count, "book"))
            }.padding(.horizontal, 20).frame(height: ReaderStyle.toolbarHeight)
            VStack(spacing: 3) {
                ForEach(ReadingStatus.allCases, id: \.self) { status in
                    Button { model.showReadingShelf(status) } label: {
                        HStack(spacing: 9) {
                            Image(systemName: status.symbol).frame(width: 18)
                            Text(status.title).fontWeight(.medium)
                            Spacer()
                            Text("\(model.bookCount(in: status))").monospacedDigit().foregroundStyle(.secondary)
                        }.font(.system(size: ReaderTokens.controlFont)).padding(.horizontal, 12).frame(height: 34)
                            .background(model.readingShelfVisible && model.shelfStatus == status ? ReaderStyle.selection : .clear,
                                        in: RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge))
                            .contentShape(RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge))
                    }.buttonStyle(.plain).accessibilityLabel(status.title + " shelf")
                        .accessibilityValue(counted(model.bookCount(in: status), "book"))
                        .accessibilityAddTraits(model.readingShelfVisible && model.shelfStatus == status ? .isSelected : [])
                }
            }.padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 10)
            ReaderSearchField(prompt: "Search title or category", label: "Book search", text: $model.libraryQuery)
                .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 16)
            HStack {
                Text(model.libraryQuery.isEmpty ? "All Books" : "Results")
                Spacer()
                if !model.libraryQuery.isEmpty { Text(counted(model.filteredBooks.count, "book")).monospacedDigit() }
                LibrarySortMenu(model: model, compact: true)
            }.font(.system(size: ReaderTokens.detailFont, weight: .medium)).foregroundStyle(.secondary)
                .padding(.horizontal, 20).padding(.bottom, 8)
            if model.isImporting {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Reading the PDF list.") }
                    .font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary).padding(16)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(model.filteredBooks) { book in
                            BookRow(book: book, currentPage: model.activeBook?.id == book.id ? model.page : nil, summary: model.readingSummary(book), noteCount: model.noteCount(book)) { model.selectBook(book) }
                                .id(book.id)
                                .contextMenu { ReadingActions(model: model, book: book) }
                        }
                    }.padding(.horizontal, 10).padding(.vertical, 2)
                }
                    .overlay {
                        if model.filteredBooks.isEmpty && !model.isImporting {
                            VStack(spacing: 10) {
                                Image(systemName: model.libraryQuery.isEmpty ? "books.vertical" : "magnifyingglass").font(.system(size: 24, weight: .light))
                                Text(model.libraryQuery.isEmpty ? "Add a PDF to start your library." : "No books match your search.")
                                    .font(.system(size: ReaderTokens.captionFont)).multilineTextAlignment(.center)
                            }.foregroundStyle(.secondary).padding(20).allowsHitTesting(false)
                        }
                    }
                    .onAppear { if let id = model.activeBook?.id { proxy.scrollTo(id, anchor: .center) } }
                    .onChange(of: model.libraryRevealRequest) { _, _ in
                        if let id = model.activeBook?.id {
                            Task { @MainActor in await Task.yield(); proxy.scrollTo(id, anchor: .center) }
                        }
                    }
            }
        }.background(ReaderMaterial())
    }
}

private struct BookRow: View {
    let book: Book
    let currentPage: Int?
    let summary: ReadingSummary
    let noteCount: NoteCount
    let action: () -> Void
    @State private var hovering = false
    private var selected: Bool { currentPage != nil }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                BookThumbnail(book: book).frame(width: 34, height: 48)
                    .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title).font(.system(size: ReaderTokens.controlFont, weight: selected ? .semibold : .medium))
                        .lineLimit(2).foregroundStyle(.primary)
                    if let currentPage {
                        Label("Open  p. \(currentPage)", systemImage: "book.fill")
                            .font(.system(size: ReaderTokens.detailFont, weight: .medium)).monospacedDigit()
                            .foregroundStyle(ReaderStyle.accent).lineLimit(1)
                    } else {
                        Text(summary.status == .reading ? "\(summary.label), p. \(book.lastPage)" : summary.label)
                            .font(.system(size: ReaderTokens.detailFont)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                NoteCountBadge(count: noteCount)
                if !FileAccess.hasLocalData(book.url) {
                    Image(systemName: "icloud.and.arrow.down").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
                        .accessibilityLabel("Needs download from iCloud")
                }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(selected ? ReaderStyle.selection : (hovering ? ReaderStyle.muted : .clear),
                            in: RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge))
        }.buttonStyle(.plain).onHover { hovering = $0 }
            .help(book.title).accessibilityLabel(book.title).accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityValue(summary.label + ", " + counted(noteCount.total, "note") + (currentPage.map { ", open at PDF page \($0)" } ?? ""))
    }
}

struct BookThumbnail: View {
    let book: Book
    @State private var image: NSImage?
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
            else { RoundedRectangle(cornerRadius: 3).fill(Color.accentColor.opacity(0.12)).overlay(Image(systemName: "book.closed").foregroundStyle(.secondary)) }
        }.clipped().clipShape(RoundedRectangle(cornerRadius: 3))
            .task(id: book.activePath, priority: .utility) {
                let loaded = await BookCoverLoader.shared.cover(for: book)
                guard !Task.isCancelled else { return }
                image = loaded
            }
    }
}

/// Serialize uncached cover rendering so opening a large library cannot launch
/// dozens of PDFKit parses alongside the book the user is trying to read.
private actor BookCoverLoader {
    static let shared = BookCoverLoader()
    private let cache = NSCache<NSString, NSImage>()
    func cover(for book: Book) -> NSImage? {
        guard !Task.isCancelled else { return nil }
        if let cover = cache.object(forKey: book.activePath as NSString) { return cover }
        let image: NSImage? = autoreleasepool {
            for source in [book.activePath, book.sourcePath] where source.hasPrefix(book.rootPath + "/") {
                let relative = String(source.dropFirst(book.rootPath.count + 1))
                for value in [relative, relative.decomposedStringWithCanonicalMapping] {
                    let digest = Insecure.SHA1.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined().prefix(20)
                    let cached = URL(fileURLWithPath: book.rootPath).appendingPathComponent(".bookshelf-cache/thumbs/\(digest).jpg")
                    if FileAccess.hasLocalData(cached), let cover = NSImage(contentsOf: cached) { return cover }
                }
            }
            guard !Task.isCancelled, book.isAvailable else { return nil }
            return PDFDocument(url: book.url)?.page(at: 0)?.thumbnail(of: CGSize(width: 90, height: 130), for: .mediaBox)
        }
        if let image { cache.countLimit = 80; cache.setObject(image, forKey: book.activePath as NSString) }
        return image
    }
}
