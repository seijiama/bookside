import SwiftUI
import BookshelfCore

struct ChatModelMenu: View {
    @ObservedObject var chat: BookChatModel
    var body: some View {
        Menu {
            ForEach(ChatBackend.allCases) { backend in
                Section(backend.title) {
                    choice("Auto", id: "", backend: backend)
                    ForEach(chat.models[backend] ?? []) { option in choice(option.label, id: option.id, backend: backend) }
                }
            }
        } label: {
            Text("\(chat.backend.title) / \(chat.modelTitle)").font(.system(size: ReaderTokens.captionFont, weight: .medium)).lineLimit(1)
        }.menuStyle(.borderlessButton).fixedSize()
            .accessibilityLabel("Runner and model").accessibilityValue("\(chat.backend.title) / \(chat.modelTitle)")
            .help("The runner and model Pi uses to answer")
            .disabled(chat.busy)
    }
    private func choice(_ label: String, id: String, backend: ChatBackend) -> some View {
        PiMenuChoice(title: label, selected: chat.backend == backend && chat.selectedModel == id) {
            chat.chooseBackend(backend); chat.chooseModel(id)
        }
    }
}

struct AgentConnectionSettingsView: View {
    @ObservedObject var chat: BookChatModel
    private func executor(_ backend: ChatBackend) -> String { backend == .claude ? "Claude Code" : "Codex" }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Pi explains using this book and your conversation. Answers come from the Claude Code or Codex account you connect below, through each service's official sign-in.")
                .font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            ReaderHairline()
            ForEach(ChatBackend.allCases) { backend in
                HStack(spacing: 12) {
                    Image(systemName: chat.accounts[backend]?.connected == true ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(chat.accounts[backend]?.connected == true ? Color.green : .secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(executor(backend)).font(.system(size: ReaderTokens.controlFont, weight: .medium))
                            if chat.backend == backend { Text("In use for chat").font(.system(size: ReaderTokens.footnoteFont)).foregroundStyle(.secondary) }
                        }
                        Text(chat.accounts[backend]?.label ?? (chat.checkingStatus ? "Checking" : "Not checked yet")).font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(chat.accounts[backend]?.connected == true ? "Reconnect" : "Connect") { chat.login(using: backend) }
                        .controlSize(.small).disabled(chat.busy || !AgentRuntime.ready)
                        .accessibilityLabel("Connect " + executor(backend) + " account")
                        .help("Opens the official \(executor(backend)) sign-in. The runner used for chat doesn't change.")
                }
            }
            if chat.operation == "login" {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Finish the \(executor(chat.loginBackend ?? chat.backend)) sign-in in your browser.").font(.caption)
                    if let url = chat.loginURL { Link("Open Sign-In", destination: url) }
                    Button("Cancel") { chat.stop() }.controlSize(.small)
                }
            }
            if let error = chat.errorMessage {
                HStack(alignment: .top) {
                    Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button { chat.errorMessage = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Dismiss error").help("Dismiss error")
                }
            }
            ReaderHairline()
            HStack {
                Text("Chat runner and model").font(.system(size: ReaderTokens.controlFont))
                Spacer(); ChatModelMenu(chat: chat)
            }
            HStack {
                if !AgentRuntime.ready { Text("Install Node.js and an official runner to connect.").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                if chat.checkingStatus { ProgressView().controlSize(.small) }
                // Rechecking also looks for Node.js again, so an install made while the app runs shows up.
                Button("Check Connection") { AgentRuntime.node.refresh(); Task { await chat.refreshConnections() } }.controlSize(.small).disabled(chat.busy || chat.checkingStatus)
            }
            ReaderHairline()
            Toggle(isOn: Binding(get: { !chat.usePi }, set: { chat.setPi(!$0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Skip Pi and ask the runner directly").font(.system(size: ReaderTokens.controlFont))
                    Text("An advanced setting for comparing answers. When it's off, Pi manages the conversation.").font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
                }
            }.toggleStyle(.switch).disabled(chat.busy)
        }.task { AgentRuntime.node.refresh(); await chat.refreshConnections() }
    }
}
