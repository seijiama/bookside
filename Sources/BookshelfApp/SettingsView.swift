import SwiftUI
import BookshelfCore

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @AppStorage("readerAppearance") private var appearance = ReaderAppearance.system
    private var ocrReady: Bool { OCRService.executable() != nil }

    // A TabView in the Settings scene gives the standard toolbar tabs; the window title follows the tab.
    var body: some View {
        TabView(selection: $model.settingsTab) {
            page { general }.tabItem { Label("General", systemImage: "gearshape") }.tag("general")
            page { ai }.tabItem { Label("Pi", systemImage: "bubble.left.and.bubble.right") }.tag("ai")
            page { shortcuts }.tabItem { Label("Shortcuts", systemImage: "keyboard") }.tag("shortcuts")
        }.frame(width: 560, height: 600)
            .tint(ReaderStyle.accent)
            .preferredColorScheme(appearance.colorScheme)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView { VStack(alignment: .leading, spacing: 20) { content() }.padding(24) }
    }

    @ViewBuilder private var general: some View {
        HStack {
            Label("Appearance", systemImage: "circle.lefthalf.filled").font(.system(size: ReaderTokens.controlFont, weight: .medium))
            Spacer()
            ReaderPicker(choices: ReaderAppearance.allCases.map { ($0.title, $0) }, selection: $appearance, label: "Appearance")
                .frame(width: 220, height: 28)
        }
        settingsSection("Text Recognition", symbol: "text.viewfinder") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Uses Apple Vision to make a copy of the PDF with text you can select and search.")
                    .font(.system(size: ReaderTokens.controlFont)).foregroundStyle(.secondary).lineSpacing(5)
                HStack {
                    Text("Recognition language").font(.system(size: ReaderTokens.controlFont))
                    Spacer()
                    Picker("Recognition language", selection: $model.ocrLanguage) {
                        Text("Korean").tag("kor")
                        Text("English").tag("eng")
                        Text("Japanese").tag("jpn")
                        Text("Detect automatically").tag("und")
                    }.labelsHidden().frame(width: 150)
                        .onChange(of: model.ocrLanguage) { _, value in try? model.store.setSetting("ocrLanguage", value: value) }
                }
                ReaderHairline()
                HStack(spacing: 7) {
                    Image(systemName: ocrReady ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(ocrReady ? Color.green : Color.orange)
                    Text(ocrReady ? "OCR tools ready" : "OCR tools not installed")
                    Spacer()
                    Link("Installation Guide", destination: URL(string: "https://github.com/mkyt/OCRmyPDF-AppleOCR")!)
                }.font(.system(size: ReaderTokens.captionFont))
                Text("Recognize text or improve existing OCR from the book title menu in the toolbar or from the Book menu. Compare the result with the original, then choose which copy to use.")
                    .font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary).lineSpacing(4)
            }
        }
        HStack(spacing: 12) {
            Image(systemName: "internaldrive").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text("Notes and settings are stored on this Mac.").font(.system(size: ReaderTokens.captionFont))
                Text("Original PDFs and OCR copies stay in each book's folder.").font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Show in Finder") { NSWorkspace.shared.open(model.store.directory) }.controlSize(.small)
        }.padding(.horizontal, 4)
    }

    @ViewBuilder private var ai: some View {
        if AgentRuntime.bridgeURL != nil {
            settingsSection("Pi Connection", symbol: "bubble.left.and.bubble.right") { AgentConnectionSettingsView(chat: model.chat) }
        }
        settingsSection("External CLI / MCP", symbol: "link") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Connect the MCP server to an external CLI to find books, read pages, search text and look up your notes.")
                    .font(.system(size: ReaderTokens.controlFont)).foregroundStyle(.secondary).lineSpacing(5)
                HStack {
                    Label("Read-only connection", systemImage: "lock").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Copy MCP Command") {
                        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/bookside-cli")
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("\"\(url.path)\" mcp", forType: .string)
                    }.controlSize(.small)
                }
                Text(AgentRuntime.bridgeURL != nil ? "Use the MCP command above to reach your library from an external CLI. The app keeps each book's conversation on this Mac." : "Continue with questions and AI answers in the CLI you connected.")
                    .font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var shortcuts: some View {
        HStack {
            Text("Click a button, then press the keys you want. Press Escape to cancel or Delete to clear.").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
            Spacer()
            Button("Restore All Defaults") { model.resetShortcuts() }.controlSize(.small)
        }
        if let error = model.shortcutError { Text(error).font(.caption).foregroundStyle(.orange) }
        ForEach(ShortcutGroup.allCases) { group in
            settingsSection(group.title, symbol: group.symbol) {
                ForEach(group.actions) { action in shortcutRow(action) }
            }
        }
    }

    private func shortcutRow(_ action: ReaderAction) -> some View {
        HStack(spacing: 6) {
            Text(action.title).font(.system(size: ReaderTokens.controlFont))
            Spacer()
            ShortcutRecorder(label: model.shortcuts[action].label, action: action.title) { model.setShortcut($0, for: action) }
                .frame(width: 140, height: 28)
            Menu {
                Button("Restore Default (\(action.defaultBinding.label))") { model.restoreShortcut(action) }
                    .disabled(model.shortcuts[action] == action.defaultBinding)
                Button("No Shortcut") { model.setShortcut(AppKeyBinding.unassigned, for: action) }
                    .disabled(model.shortcuts[action].isUnassigned)
            } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Shortcut options for \(action.title)")
        }
    }
    private func settingsSection<Content: View>(_ title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(title, systemImage: symbol).font(.system(size: ReaderTokens.bodyFont, weight: .semibold))
            content()
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(ReaderStyle.panel, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusPanel, style: .continuous))
            .modifier(ReaderSurfaceBorder(radius: ReaderTokens.radiusPanel))
    }
}
