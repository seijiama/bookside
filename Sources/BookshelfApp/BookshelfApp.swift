import SwiftUI
import BookshelfCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model else { return .terminateNow }
        guard !model.chat.importingAssets else { model.information = "Files are still being saved. You can quit when that finishes."; return .terminateCancel }
        guard model.flushPendingSave() else { return .terminateCancel }
        model.chat.stop()
        guard model.chat.persist() else { return .terminateCancel }
        model.savePositionNow()
        if model.ocrRunning {
            let alert = NSAlert(); alert.messageText = "Text recognition is in progress."
            alert.informativeText = "Cancel it and quit Bookside? The original PDF is kept."
            alert.addButton(withTitle: "Keep Working"); alert.addButton(withTitle: "Cancel and Quit")
            guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
            model.cancelOCR()
            Task {
                for _ in 0..<100 {
                    if !model.ocrRunning { NSApp.reply(toApplicationShouldTerminate: true); return }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                NSApp.reply(toApplicationShouldTerminate: false)
                model.errorMessage = "Waiting for OCR to stop. Try quitting again in a moment."
            }
            return .terminateLater
        }
        return .terminateNow
    }
}

@main struct BookshelfApp: App {
    @StateObject private var model = AppModel()
    @AppStorage("readerAppearance") private var appearance = ReaderAppearance.system
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    init() {
        PreferenceMigration.migrateCurrentInstallation()
        // Every window shows the same library state, so window tabs would only duplicate it.
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    var body: some Scene {
        WindowGroup("Library") {
            ReaderWindow(model: model)
                .preferredColorScheme(appearance.colorScheme)
                .onAppear { delegate.model = model }
                .onOpenURL { url in
                    guard let scheme = url.scheme, ["bookside", "bookshelf"].contains(scheme), url.host == "book", let id = url.pathComponents.last, let book = try? model.store.book(id) else { return }
                    model.selectBook(book)
                    if let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "page" })?.value, let page = Int(raw) {
                        Task { for _ in 0..<100 { if model.document != nil && model.activeBook?.id == id { model.goToPage(page); return }; try? await Task.sleep(for: .milliseconds(100)) } }
                    }
                }
        }
        .defaultSize(width: 1380, height: 900)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add PDFs…") { model.chooseFiles() }.keyboardShortcut("o")
                Button("Add Folder…") { model.chooseFiles(folder: true) }.keyboardShortcut("o", modifiers: [.command, .shift])
            }
            // Close lives in the save group, so the note commands follow it instead of replacing it.
            CommandGroup(after: .saveItem) {
                item(.saveNote) { model.flushPendingSave() }
                Button("Export Notes…") { model.exportNotes() }.disabled(model.activeBook == nil)
            }
            CommandGroup(after: .textEditing) {
                Menu("Find") {
                    item(.search) { model.findInBook() }.disabled(model.activeBook == nil)
                    item(.findNext) { model.findNext() }.disabled(model.activeBook == nil)
                    item(.findPrevious) { model.findNext(forward: false) }.disabled(model.activeBook == nil)
                }
            }
            CommandGroup(after: .sidebar) {
                item(.leftSidebar, title: model.sidebarVisible ? "Hide Sidebar" : "Show Sidebar") { model.sidebarVisible.toggle() }
                item(.aiPanel, title: model.isReadingBook && model.aiPanelVisible ? "Hide Pi Panel" : "Show Pi Panel") { model.toggleAIPanel() }
                    .disabled(AgentRuntime.bridgeURL == nil || model.activeBook == nil)
                Divider()
                item(.pages) { model.openBookTool("pages") }.disabled(model.activeBook == nil)
                item(.notes) { model.openBookTool("notes") }.disabled(model.activeBook == nil)
                item(.excerpts) { model.openBookTool("quotes") }.disabled(model.activeBook == nil)
                Divider()
                item(.zoomIn) { model.zoom(.zoomIn) }.disabled(!model.canZoom)
                item(.zoomOut) { model.zoom(.zoomOut) }.disabled(!model.canZoom)
                item(.actualSize) { model.zoom(.actualSize) }.disabled(!model.canZoom)
                item(.zoomToFit) { model.zoom(.fit) }.disabled(!model.canZoom)
                Divider()
            }
            CommandMenu("Go") {
                item(.library) { model.showLibrary() }
                Divider()
                item(.previousPage) { model.goToPage(model.page - 1, focusReader: true) }.disabled(model.document == nil || model.textInputActive)
                item(.nextPage) { model.goToPage(model.page + 1, focusReader: true) }.disabled(model.document == nil || model.textInputActive)
                item(.goToPage, title: "Go to Page…") { model.requestPageEntry() }.disabled(!model.isReadingBook || model.document == nil)
                Divider()
                item(.focusReader) { model.focusReader() }.disabled(model.document == nil)
            }
            CommandMenu("Book") {
                item(.bookmark) { model.toggleBookmark() }.disabled(model.document == nil)
                item(.highlight) { model.saveSelection() }.disabled(model.selection.isEmpty)
                Divider()
                Button("Show in Library") { model.revealCurrentBook() }.disabled(model.activeBook == nil)
                Button("Show in Finder") { model.revealSource() }.disabled(model.activeBook == nil)
                Divider()
                Button("Recognize Text…") { model.startOCR() }.disabled(model.activeBook == nil || model.ocrRunning)
                Button("Improve Existing OCR…") { model.startOCR(mode: .replaceText) }.disabled(model.activeBook == nil || model.ocrRunning)
                Button("Review New OCR Copy…") { model.reviewLatestOCR() }.disabled(model.activeBook == nil || model.ocrRunning)
                Button("Use Original PDF") { model.useOriginalPDF() }.disabled(model.activeBook?.ocrPath == nil || model.ocrRunning)
                Divider()
                Button("Continue with AI") { model.copyContext() }.disabled(model.activeBook == nil)
            }
            HelpCommands()
        }
        Window(KeyboardShortcutsList.windowTitle, id: KeyboardShortcutsList.windowID) {
            KeyboardShortcutsList(model: model).preferredColorScheme(appearance.colorScheme)
        }
        .windowResizability(.contentSize)
        // The Help menu opens this list; a Window menu entry would repeat it.
        .commandsRemoved()
        Settings { SettingsView(model: model).preferredColorScheme(appearance.colorScheme) }
    }
    /// Menu items for remappable actions read their keys from the user's shortcut settings.
    private func item(_ action: ReaderAction, title: String? = nil, perform: @escaping () -> Void) -> some View {
        Button(title ?? action.title, action: perform).keyboardShortcut(model.shortcuts[action].value)
    }
}

struct HelpCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Bookside Keyboard Shortcuts") { openWindow(id: KeyboardShortcutsList.windowID) }
        }
    }
}
