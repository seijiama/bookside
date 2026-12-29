import SwiftUI
import BookshelfCore

struct NotesPanel: View {
    @ObservedObject var model: AppModel
    let book: Book
    private var choices: [(String, String)] { [("Pages", "pages"), ("Notes", "notes"), ("Quotes", "quotes"), ("Search", "search")] }

    var body: some View {
        VStack(spacing: 0) {
            ReaderPicker(choices: choices,
                         selection: $model.panelTab, label: "Book tools")
                .frame(height: 28)
                .padding(.horizontal, 16).frame(height: ReaderStyle.toolbarHeight + 8)
            Group {
                switch model.panelTab {
                case "pages": BookPagesSidebar(model: model)
                case "quotes": quotes
                case "search": search
                default: notebook
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.background(ReaderMaterial(material: .underWindowBackground))
    }

    private var notebook: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Label("Notes on This Book", systemImage: "square.and.pencil")
                        .font(.system(size: ReaderTokens.bodyFont, weight: .semibold))
                    NoteCountBadge(count: model.noteCount(book))
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        Image(systemName: model.hasUnsavedChanges ? "circle.dotted" : "checkmark")
                        Text(model.saveStatus)
                    }.font(.system(size: ReaderTokens.detailFont)).foregroundStyle(model.saveStatus == "Not saved" ? .orange : .secondary)
                }
            }.padding(18)
            ReaderHairline().padding(.horizontal, 18)
            ZStack(alignment: .topLeading) {
                if model.notebookText.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Write it in your own words.").font(.system(size: ReaderTokens.bodyFont))
                        Text("Keep what you understood and\nany open questions here.")
                            .font(.system(size: ReaderTokens.captionFont)).lineSpacing(6)
                    }.foregroundStyle(.secondary).padding(.horizontal, 22).padding(.top, 20)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(get: { model.notebookText }, set: { model.editNotebook($0) }))
                    .font(.system(size: ReaderTokens.bodyFont)).lineSpacing(8)
                    .scrollContentBackground(.hidden).padding(.horizontal, 14).padding(.vertical, 14)
                    .accessibilityLabel("Book notes").accessibilityIdentifier("book-note-editor")
            }.frame(maxHeight: .infinity)
            if model.saveStatus == "Not saved" {
                VStack(alignment: .leading, spacing: 8) {
                    Button("Save Again") { model.flushPendingSave() }
                    Button("Copy My Text and Reload") { model.loadNotebookAgain() }
                }.controlSize(.small).padding(14)
            }
            if !model.bookmarks.isEmpty {
                ReaderHairline().padding(.horizontal, 18)
                HStack(spacing: 8) {
                    Image(systemName: "bookmark").foregroundStyle(.secondary).accessibilityLabel("Bookmarks")
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(model.bookmarks, id: \.self) { n in
                                Button("p. \(n)") { model.goToPage(n) }.buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                    }.scrollIndicators(.hidden)
                }.font(.system(size: ReaderTokens.detailFont)).padding(14)
            }
        }
        .background(ReaderStyle.panel, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusPanel, style: .continuous))
        .modifier(ReaderSurfaceBorder(radius: ReaderTokens.radiusPanel))
        .padding(.horizontal, 12).padding(.bottom, 12)
    }

    private var quotes: some View {
        ScrollView {
            if model.highlights.isEmpty {
                panelPlaceholder(symbol: "text.quote", title: "Passages worth rereading",
                                 message: "Select text in the PDF to save a quote with your own comment.")
                Text("\(model.shortcuts[.highlight].label)  Save selection").font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
            }
            LazyVStack(spacing: 12) {
                ForEach(model.highlights) { highlight in HighlightCard(highlight: highlight, model: model) }
            }.padding(12)
        }
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                ReaderSearchField(prompt: "Search in this book", label: "Book search text", text: $model.searchQuery, submit: { model.searchBook() },
                                  focusRequest: $model.searchFieldFocusPending)
                ReaderIconButton(symbol: "arrow.turn.down.left", label: "Search book") { model.searchBook() }
                    .disabled(model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            VStack(alignment: .leading, spacing: 7) {
                Toggle("Ignore spacing", isOn: $model.ignoreSearchWhitespace)
                    .toggleStyle(.checkbox).font(.system(size: ReaderTokens.captionFont))
                    .help("Ignores the extra spaces and line breaks that OCR can leave between letters. The book's text is not changed.")
                    .onChange(of: model.ignoreSearchWhitespace) { _, _ in
                        if !model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { model.searchBook() }
                    }
                Text(model.ignoreSearchWhitespace ? "“read ing” is also found as “reading”." : "Finds text with exactly the spacing you type.")
                    .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
            }.padding(.horizontal, 4)
            ReaderHairline()
            if model.isSearching {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Searching the book.") }
                    .font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
            } else if !model.searchQuery.isEmpty {
                Text(counted(model.searchResults.count, "page")).font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
            }
            ScrollView {
                if model.searchQuery.isEmpty {
                    panelPlaceholder(symbol: "doc.text.magnifyingglass", title: "Search inside the book",
                                     message: "Enter a word or phrase you remember. Choose a result to go to its page.")
                }
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(model.searchResults) { hit in
                        Button { model.goToPage(hit.page) } label: {
                            VStack(alignment: .leading, spacing: 9) {
                                PageChip(page: hit.page)
                                Text(hit.text).font(.system(size: ReaderTokens.controlFont)).lineSpacing(5).lineLimit(7).foregroundStyle(.primary)
                            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                .background(ReaderStyle.panel, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge, style: .continuous))
                                .modifier(ReaderSurfaceBorder())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
            .onChange(of: model.searchQuery) { _, query in
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { model.searchBook() }
            }
    }

    private func panelPlaceholder(symbol: String, title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(.secondary)
                .frame(width: 50, height: 50).background(ReaderStyle.muted, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge))
            Text(title).font(.system(size: 16, weight: .medium))
            Text(message).font(.system(size: ReaderTokens.controlFont)).foregroundStyle(.secondary).lineSpacing(6)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(24).padding(.top, 12)
    }
}

struct HighlightCard: View {
    let highlight: Highlight
    @ObservedObject var model: AppModel
    @State private var confirmingDelete = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { model.goToPage(highlight.page) } label: { PageChip(page: highlight.page) }
                    .buttonStyle(.plain).help("Go to PDF p. \(highlight.page)")
                Spacer()
                ReaderIconButton(symbol: "trash", label: "Delete Quote") { confirmingDelete = true }
            }
            Text(highlight.quote).font(.system(size: ReaderTokens.controlFont)).lineSpacing(6).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            ReaderHairline()
            TextField("Your thoughts on this passage", text: Binding(get: { model.highlights.first(where: { $0.id == highlight.id })?.comment ?? highlight.comment }, set: { model.updateHighlight(highlight, comment: $0) }), axis: .vertical)
                .font(.system(size: ReaderTokens.controlFont)).textFieldStyle(.plain).lineLimit(2...8).accessibilityLabel("Your comment on the quote")
        }.padding(16).background(ReaderStyle.panel, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusPanel, style: .continuous))
            .modifier(ReaderSurfaceBorder(radius: ReaderTokens.radiusPanel))
            .confirmationDialog("Delete this quote and its comment?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) { model.deleteHighlight(highlight) }
            }
    }
}

/// A page number that moves within the same book. Arrows pointing out of the window are kept
/// for leaving the app, so in-book jumps use this chip.
struct PageChip: View {
    let page: Int
    var body: some View {
        Text("p. \(page)").font(.system(size: ReaderTokens.detailFont, weight: .medium)).monospacedDigit().foregroundStyle(.secondary)
            .padding(.horizontal, 7).frame(height: 20)
            .background(ReaderStyle.muted, in: Capsule())
            .accessibilityLabel("PDF p. \(page)")
    }
}
