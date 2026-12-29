import SwiftUI
import PDFKit
import BookshelfCore

struct ReaderWindow: View {
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings
    var body: some View {
        VStack(spacing: 0) {
            if let message = model.errorMessage {
                HStack(alignment: .top) {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                    Text(message).font(.system(size: ReaderTokens.captionFont)).textSelection(.enabled)
                    Spacer()
                    Button { model.errorMessage = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain).accessibilityLabel("Dismiss error")
                }.padding(12).background(Color.orange.opacity(0.08))
                Divider()
            }
            if model.ocrRunning {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(model.ocrMessage).font(.system(size: ReaderTokens.captionFont))
                    Spacer()
                    Button("Cancel") { model.cancelOCR() }.controlSize(.small)
                }.padding(.horizontal, 18).padding(.vertical, 10).background(Color.accentColor.opacity(0.06))
                Divider()
            }
            if model.isReadingBook, let book = model.activeBook {
                ReaderWorkspaceSplit(model: model, book: book)
            } else {
                HSplitView {
                    if model.sidebarVisible { BookSidebar(model: model).frame(minWidth: 220, idealWidth: ReaderTokens.sidebarWidth, maxWidth: 340) }
                    if model.readingShelfVisible { ReadingShelfView(model: model).frame(minWidth: 450, maxWidth: .infinity, maxHeight: .infinity) }
                    else { EmptyLibraryView(model: model).frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
            }
            if let information = model.information {
                Divider()
                HStack(spacing: 12) {
                    Text(information).lineLimit(2)
                    Spacer()
                    Button { model.information = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless).accessibilityLabel("Dismiss message")
                }.font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 8)
            }
        }
        .frame(minWidth: 1000, minHeight: 650)
        .background(TextInputObserver(model: model).frame(width: 0, height: 0))
        .background(ReaderMaterial(material: .underWindowBackground))
        .tint(ReaderStyle.accent)
        .toolbar {
            // The sidebar toggle stays first so it does not move when the Library button appears.
            ToolbarItemGroup(placement: .navigation) {
                Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) { model.sidebarVisible.toggle() } } label: { Image(systemName: "sidebar.left") }.help(model.shortcutHint(.leftSidebar)).accessibilityLabel(ReaderAction.leftSidebar.title)
                if model.isReadingBook {
                    Button { model.showLibrary() } label: { Label("Library", systemImage: "chevron.left").labelStyle(.titleAndIcon) }
                        .help(model.shortcutHint(.library)).accessibilityLabel("Back to library")
                }
            }
            // The library screens carry their own large heading, so only the reader gets a centered title.
            if model.isReadingBook, let book = model.activeBook {
                ToolbarItem(placement: .principal) { BookTitleMenu(model: model, book: book) }
            }
            // On macOS .primaryAction sits at the leading edge; a flexible space pushes these tools to the trailing edge.
            ToolbarItem { Spacer() }
            ToolbarItemGroup {
                if model.isReadingBook { ReaderToolbarControls(model: model) }
                else {
                    Menu { Button("Add PDFs…") { model.chooseFiles() }; Button("Add Folder…") { model.chooseFiles(folder: true) } } label: { Image(systemName: "plus") }
                        .help("Add to library").accessibilityLabel("Add to library")
                }
                // The library has no Pi panel, so its toggle appears only while reading.
                if model.isReadingBook && AgentRuntime.bridgeURL != nil {
                    Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) { model.toggleAIPanel() } } label: { Image(systemName: "sidebar.right") }.help(model.shortcutHint(.aiPanel)).accessibilityLabel(ReaderAction.aiPanel.title)
                }
            }
        }
        // Settings has one home, the app's Settings window (⌘,). Panels that need it set showSettings.
        .onChange(of: model.showSettings) { _, show in if show { openSettings(); model.showSettings = false } }
        .sheet(item: $model.historyBook) { book in ReadingHistoryView(model: model, book: book) }
        .sheet(item: $model.ocrReview) { review in OCRReviewView(model: model, review: review) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.reloadLibrary() }
        .onDisappear { model.flushPendingSave(); model.savePositionNow() }
    }
}

struct ReaderSurface: View {
    @ObservedObject var model: AppModel
    let book: Book
    @State private var pageEntry = "1"
    @FocusState private var textReaderFocused: Bool
    @FocusState private var pageEntryFocused: Bool
    @State private var textScrollTarget = TextScrollTarget()
    private var pageCount: Int { model.document?.pageCount ?? book.pageCount }
    private var progress: Double { pageCount > 0 ? min(Double(model.page) / Double(pageCount), 1) : 0 }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                if model.isOpening {
                    ProgressView("Opening the book.").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.document != nil {
                    if model.textMode { readableText } else { PDFReaderView(model: model) }
                } else { unavailableBook }
                if !model.selection.isEmpty && !model.textMode { selectionActions }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            pageControls
        }.background(ReaderStyle.panel)
        .clipShape(RoundedRectangle(cornerRadius: ReaderTokens.radiusPanel, style: .continuous))
        .modifier(ReaderSurfaceBorder(radius: ReaderTokens.radiusPanel))
        .onChange(of: model.page) { _, number in pageEntry = String(number) }
        .onChange(of: model.pageEntryRequest) { _, _ in pageEntryFocused = true }
        .onAppear { pageEntry = String(model.page) }
    }

    private var readableText: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("PDF p. \(model.page)").font(.system(size: ReaderTokens.captionFont, weight: .medium)).foregroundStyle(ReaderStyle.accent)
                    Text(pageText).font(.system(size: 17)).lineSpacing(9).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.padding(32).frame(maxWidth: 720)
                    .background(ReaderStyle.panel, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge, style: .continuous))
                    .modifier(ReaderSurfaceBorder())
                    .padding(24).frame(maxWidth: .infinity).id("text-page-top")
                    .background(TextScrollAnchor(target: textScrollTarget).frame(width: 0, height: 0))
            }.background(ReaderStyle.canvas)
                .focusable().focused($textReaderFocused)
                .focusEffectDisabled()
                .overlay(alignment: .top) {
                    if textReaderFocused { Rectangle().fill(ReaderStyle.accent.opacity(0.55)).frame(height: 1).allowsHitTesting(false) }
                }
                .onKeyPress(phases: [.down, .repeat], action: turnTextPage)
                .simultaneousGesture(TapGesture().onEnded { textReaderFocused = true })
                .task {
                    // The segmented control finishes its own focus update after mounting this view.
                    await Task.yield()
                    guard !Task.isCancelled, model.textMode else { return }
                    textReaderFocused = true
                }
                .onChange(of: model.readerFocusRequest) { _, _ in textReaderFocused = true }
                .onChange(of: model.page) { _, _ in proxy.scrollTo("text-page-top", anchor: .top) }
        }
    }

    private var pageText: String {
        let text = model.document?.page(at: model.page - 1)?.string ?? ""
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "This page has no text. Click the book title in the toolbar to recognize text." : text
    }

    private func turnTextPage(_ press: KeyPress) -> KeyPress.Result {
        let modifiers = press.modifiers.intersection([.command, .option, .control, .shift])
        guard modifiers.isEmpty || (press.key == .space && modifiers == .shift) else { return .ignored }
        let target: Int
        switch press.key {
        case .leftArrow, .pageUp: target = model.page - 1
        case .rightArrow, .pageDown: target = model.page + 1
        case .space: target = model.page + (modifiers == .shift ? -1 : 1)
        case .home: target = 1
        case .end: target = pageCount
        case .upArrow: textScrollTarget.scroll(by: -48); return .handled
        case .downArrow: textScrollTarget.scroll(by: 48); return .handled
        default: return .ignored
        }
        model.goToPage(target)
        return .handled
    }

    private var unavailableBook: some View {
        VStack(spacing: 16) {
            Image(systemName: book.isAvailable ? "doc.questionmark" : "icloud.and.arrow.down").font(.system(size: 35, weight: .light)).foregroundStyle(.secondary)
            Text(book.title).font(.title3)
            Text(book.isAvailable ? "Try opening the file again." : "This book must be downloaded from iCloud.").foregroundStyle(.secondary)
            HStack {
                if !book.isAvailable { Button("Request Download") { model.downloadBook() } }
                Button("Open Again") { model.selectBook(book) }
                Button("Show in Finder") { model.revealSource() }
            }
        }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var selectionActions: some View {
        HStack(spacing: 14) {
            Image(systemName: "text.quote").foregroundStyle(ReaderStyle.accent)
            Text("\(counted(model.selection.reduce(0) { $0 + $1.quote.count }, "character")) selected").font(.system(size: ReaderTokens.captionFont))
            Divider().frame(height: 18)
            Button("Save Quote") { model.saveSelection() }
                .buttonStyle(.borderless).font(.system(size: ReaderTokens.captionFont, weight: .semibold)).accessibilityLabel("Save Quote")
            ReaderIconButton(symbol: "xmark", label: "Clear selection") { model.selection = []; model.pdfView?.clearSelection() }
        }.padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusPanel, style: .continuous))
            .modifier(ReaderSurfaceBorder(radius: ReaderTokens.radiusPanel))
            .shadow(color: .black.opacity(0.10), radius: 12, y: 4).padding(.bottom, 20)
    }

    private var pageControls: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                Rectangle().fill(ReaderStyle.muted)
                    .overlay(alignment: .leading) { Rectangle().fill(Color.primary.opacity(0.25)).frame(width: geometry.size.width * progress) }
            }.frame(height: 2).accessibilityHidden(true)
            HStack(spacing: 12) {
                ReaderIconButton(symbol: model.bookmarks.contains(model.page) ? "bookmark.fill" : "bookmark",
                                 label: model.bookmarks.contains(model.page) ? "Remove Bookmark" : "Add Bookmark",
                                 selected: model.bookmarks.contains(model.page)) { model.toggleBookmark() }
                    .disabled(model.document == nil)
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    pageButton(forward: false)
                    HStack(spacing: 6) {
                        TextField("Page", text: $pageEntry)
                            .focused($pageEntryFocused)
                            .textFieldStyle(.plain).font(.system(size: ReaderTokens.bodyFont, weight: .semibold)).monospacedDigit()
                            .multilineTextAlignment(.center).frame(width: 48, height: 28)
                            .background(ReaderStyle.muted, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusMedium))
                            .onSubmit { if let number = Int(pageEntry) { model.goToPage(number, focusReader: true) }; pageEntry = String(model.page) }
                            .accessibilityLabel("Page number").help("Type a page number and press Return")
                        Text("/ \(pageCount)").font(.system(size: ReaderTokens.captionFont)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    pageButton(forward: true)
                }
                Spacer(minLength: 0)
                // Balances the bookmark button so the page controls stay centered.
                Color.clear.frame(width: ReaderTokens.controlSize, height: ReaderTokens.controlSize).accessibilityHidden(true)
            }.padding(.horizontal, 18).frame(height: ReaderStyle.footerHeight)
        }
    }

    private func pageButton(forward: Bool) -> some View {
        ReaderIconButton(symbol: forward ? "chevron.right" : "chevron.left", label: forward ? "Next page" : "Previous page") {
            model.goToPage(model.page + (forward ? 1 : -1), focusReader: true)
        }
            .disabled(model.document == nil || (forward ? model.page >= pageCount : model.page <= 1))
            .help(forward ? "Next page (Right Arrow)" : "Previous page (Left Arrow)")
            .accessibilityLabel(forward ? "Next page" : "Previous page")
    }
}

struct EmptyLibraryView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "book.pages").font(.system(size: 42, weight: .light)).foregroundStyle(.secondary)
                .frame(width: 88, height: 88).background(.regularMaterial, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusPanel))
            Text("Ideas start with a book").font(.system(size: 24, weight: .medium))
            Text("Read a PDF, save passages and put them in your own words.").font(.system(size: ReaderTokens.controlFont)).foregroundStyle(.secondary)
            HStack(spacing: 12) { Button("Add PDFs…") { model.chooseFiles() }.buttonStyle(.borderedProminent); Button("Add Folder…") { model.chooseFiles(folder: true) } }.padding(.top, 10)
            if !model.books.isEmpty { Text("Choose a book to read from the library on the left.").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary) }
            Text("Originals stay where they are. Notes stay on this Mac.").font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.tertiary).padding(.top, 35)
        }
    }
}

/// Menu key equivalents reach the menu before a text view sees the key, so the model needs to know
/// when an editor has focus. Option-arrow page commands are disabled then and keep moving the caret.
struct TextInputObserver: NSViewRepresentable {
    let model: AppModel
    func makeNSView(context: Context) -> ObserverView { ObserverView() }
    func updateNSView(_ view: ObserverView, context: Context) {
        view.onChange = { [weak model] editing in if model?.textInputActive != editing { model?.textInputActive = editing } }
    }
    final class ObserverView: NSView {
        var onChange: ((Bool) -> Void)?
        private var observation: NSKeyValueObservation?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observation = window?.observe(\.firstResponder, options: [.initial, .new]) { [weak self] window, _ in
                let editing = (window.firstResponder as? NSTextView)?.isEditable == true
                DispatchQueue.main.async { self?.onChange?(editing) }
            }
        }
    }
}

/// The book title opens the book's menu, as in Preview: reading status, where the file lives,
/// OCR and export are gathered here instead of a second header row.
struct BookTitleMenu: View {
    @ObservedObject var model: AppModel
    let book: Book
    private var summary: ReadingSummary { model.readingSummary(book) }
    var body: some View {
        Menu {
            Section(summary.label) { ReadingActions(model: model, book: book) }
            Divider()
            Button("Show in Library") { model.revealCurrentBook() }
            Button("Show in Finder") { model.revealSource() }
            Divider()
            Section(model.isInspecting ? "Checking text" : book.textStatus) {
                Button("Recognize Text…") { model.startOCR() }
                    .disabled(model.ocrRunning || !book.isAvailable || (book.pageCount > 0 && book.textPages == book.pageCount))
                Button("Improve Existing OCR…") { model.startOCR(mode: .replaceText) }.disabled(model.ocrRunning || !book.isAvailable)
                Button("Review New OCR Copy…") { model.reviewLatestOCR() }.disabled(model.ocrRunning)
                Button("Use Original PDF") { model.useOriginalPDF() }.disabled(model.ocrRunning || book.ocrPath == nil)
            }
            Divider()
            Button("Export Notes…") { model.exportNotes() }
            Button("Continue with AI") { model.copyContext() }
                .help("Copies a prompt about this book and your notes to paste into another AI app.")
        } label: {
            Text(book.title).font(.system(size: ReaderTokens.controlFont, weight: .semibold)).lineLimit(1).truncationMode(.middle)
        }
        .menuStyle(.borderlessButton).frame(maxWidth: 420)
        .help(book.title).accessibilityLabel("\(book.title), book menu").accessibilityIdentifier("current-book-title")
    }
}

/// View mode, page layout, zoom and find sit in the window toolbar like Preview's.
struct ReaderToolbarControls: View {
    @ObservedObject var model: AppModel
    var body: some View {
        ReaderPicker(choices: [("PDF", false), ("Text", true)], selection: $model.textMode, label: "View mode")
            .frame(width: 112, height: 24).disabled(model.document == nil)
        if !model.textMode {
            Menu {
                Picker("Page display", selection: $model.continuousReading) {
                    Text("Single Page").tag(false)
                    Text("Continuous Scroll").tag(true)
                }.pickerStyle(.inline)
            } label: {
                Label(model.continuousReading ? "Continuous Scroll" : "Single Page", systemImage: model.continuousReading ? "rectangle.stack" : "rectangle.portrait")
            }.help("Page display").accessibilityLabel("Page display")
            ControlGroup {
                Button { model.zoom(.zoomOut) } label: { Image(systemName: "minus.magnifyingglass") }
                    .help(model.shortcutHint(.zoomOut)).accessibilityLabel(ReaderAction.zoomOut.title)
                Menu {
                    Button(ReaderAction.actualSize.title) { model.zoom(.actualSize) }
                    Toggle(ReaderAction.zoomToFit.title, isOn: Binding(get: { model.zoomFits }, set: { if $0 { model.zoom(.fit) } }))
                    Divider()
                    Button(ReaderAction.zoomIn.title) { model.zoom(.zoomIn) }
                    Button(ReaderAction.zoomOut.title) { model.zoom(.zoomOut) }
                } label: { Text(model.zoomLabel).monospacedDigit() }
                    .help("Zoom level").accessibilityLabel("Zoom level \(model.zoomLabel)")
                Button { model.zoom(.zoomIn) } label: { Image(systemName: "plus.magnifyingglass") }
                    .help(model.shortcutHint(.zoomIn)).accessibilityLabel(ReaderAction.zoomIn.title)
            }.disabled(!model.canZoom)
        }
        Button { model.findInBook() } label: { Image(systemName: "magnifyingglass") }
            .help(model.shortcutHint(.search)).accessibilityLabel(ReaderAction.search.title)
    }
}
