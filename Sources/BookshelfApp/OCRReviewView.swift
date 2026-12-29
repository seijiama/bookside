import SwiftUI
import PDFKit
import BookshelfCore

struct OCRReview: Identifiable {
    let id = UUID()
    let book: Book
    let result: OCRResult
}

struct OCRReviewView: View {
    @ObservedObject var model: AppModel
    let review: OCRReview
    @State private var page = 1
    @State private var pageEntry = "1"
    @State private var display = "text"
    @State private var phrase = ""
    @State private var beforeText = ""
    @State private var afterText = ""
    @State private var confirmed = false
    private var quality: OCRQuality { review.result.quality }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass").font(.system(size: 22, weight: .light))
                    .foregroundStyle(.secondary).frame(width: 44, height: 44)
                    .background(ReaderStyle.muted, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge))
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(review.result.mode.title): Result").font(.system(size: 18, weight: .semibold))
                    Text(review.book.title).font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text("Text found on \(quality.textPages) of \(quality.pageCount) pages").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
            }
            HStack(spacing: 24) {
                metric("Spacing issues", count: quality.spacingSuspectPages.count)
                metric("Less text", count: quality.textLossPages.count)
                if !(quality.textGrowthPages ?? []).isEmpty { metric("Much more text", count: quality.textGrowthPages?.count ?? 0) }
                metric("Extraction differences", count: quality.extractorDisagreementPages.count)
                    .help("Pages where two PDF text extractors returned different characters or a different reading order.")
                if !quality.renderingMismatchPages.isEmpty { metric("Visual differences", count: quality.renderingMismatchPages.count) }
                Spacer()
                Text("Visual check passed on \(counted(quality.renderedPages.count, "page"))").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
            }.padding(14)
                .background(ReaderStyle.panel, in: RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge, style: .continuous))
                .modifier(ReaderSurfaceBorder())
            Text(quality.popplerChecked
                ? "Spacing and the results of two extractors were compared on every page. The visual check covers a sample. Check the wording and reading order below."
                : "The second extractor check couldn't run on this Mac. Check the spacing, wording and reading order below.")
                .font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
            HStack {
                ReaderPicker(choices: [("Compare Text", "text"), ("View PDF", "pdf")], selection: $display, label: "Comparison view")
                    .frame(width: 210, height: 28)
                Spacer()
                Menu("Pages to Check") {
                    ForEach(quality.reviewPages.prefix(80), id: \.self) { number in Button("Page \(number)") { page = number } }
                }.fixedSize()
                TextField("Page", text: $pageEntry).textFieldStyle(.roundedBorder).frame(width: 52)
                    .accessibilityLabel("OCR comparison page number")
                    .onSubmit { page = min(max(Int(pageEntry) ?? page, 1), quality.pageCount); pageEntry = String(page) }
                Text("/ \(quality.pageCount)").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
                Stepper("Page", value: $page, in: 1...max(1, quality.pageCount)).labelsHidden().fixedSize()
            }
            HStack(spacing: 12) {
                comparison("Current PDF", text: beforeText, url: URL(fileURLWithPath: review.result.sourcePath))
                comparison("New OCR Copy", text: afterText, url: URL(fileURLWithPath: review.result.path))
            }.frame(maxHeight: .infinity)
            HStack {
                ReaderSearchField(prompt: "Type a phrase from the original to look for it on this page", label: "OCR check phrase", text: $phrase)
                if !phrase.isEmpty {
                    Label(afterText.contains(phrase) ? "Match" : "No match", systemImage: afterText.contains(phrase) ? "checkmark.circle" : "magnifyingglass")
                        .foregroundStyle(afterText.contains(phrase) ? Color.green : Color.orange).font(.system(size: ReaderTokens.captionFont)).frame(width: 110)
                }
            }
            if quality.needsReview {
                Toggle("I reviewed the pages that need checking", isOn: $confirmed).font(.system(size: ReaderTokens.captionFont))
                    .toggleStyle(.checkbox)
            }
            ReaderHairline()
            HStack {
                Button("Check Report") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: review.result.reportPath)]) }
                Spacer()
                Button("Keep Current PDF") { model.keepOriginalOCR() }.keyboardShortcut(.cancelAction)
                Button("Use This Result") { model.acceptOCRReview() }.buttonStyle(.borderedProminent)
                    .disabled(quality.needsReview && !confirmed).keyboardShortcut(.return, modifiers: [.command])
            }
            Text("The original file and your notes are kept. The new copy stays where you saved it even if you choose “Keep Current PDF”.")
                .font(.system(size: ReaderTokens.detailFont)).foregroundStyle(.secondary)
        }.padding(24).frame(width: 920, height: 720)
            .background(ReaderMaterial(material: .underWindowBackground)).tint(ReaderStyle.accent)
            .interactiveDismissDisabled()
            .onAppear { page = quality.reviewPages.first ?? 1; loadText() }
            .onChange(of: page) { _, _ in pageEntry = String(page); loadText() }
    }
    private func metric(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) { Text(title).foregroundStyle(.secondary); Text(counted(count, "page")).fontWeight(.medium).foregroundStyle(count > 0 ? Color.orange : Color.primary) }.font(.system(size: ReaderTokens.captionFont))
    }
    private func comparison(_ title: String, text: String, url: URL) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(title, systemImage: title == "Current PDF" ? "doc" : "doc.text")
                Spacer()
                Text("p. \(page)").monospacedDigit().foregroundStyle(.secondary)
            }.font(.system(size: ReaderTokens.captionFont, weight: .medium)).padding(.horizontal, 16).frame(height: 38)
            ReaderHairline()
            if display == "pdf" { OCRPagePreview(url: url, page: page) }
            else {
                ScrollView { Text(text.isEmpty ? "No text was extracted." : text).font(.system(size: ReaderTokens.controlFont)).lineSpacing(5).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(14) }
                    .background(Color(nsColor: .textBackgroundColor))
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(ReaderStyle.panel)
            .clipShape(RoundedRectangle(cornerRadius: ReaderTokens.radiusLarge, style: .continuous))
            .modifier(ReaderSurfaceBorder())
    }
    private func loadText() {
        beforeText = PDFDocument(url: URL(fileURLWithPath: review.result.sourcePath))?.page(at: page - 1)?.string ?? ""
        afterText = PDFDocument(url: URL(fileURLWithPath: review.result.path))?.page(at: page - 1)?.string ?? ""
    }
}

private struct OCRPagePreview: NSViewRepresentable {
    let url: URL
    let page: Int
    func makeNSView(context: Context) -> PDFView {
        let view = PDFView(); view.displayMode = .singlePage; view.autoScales = true; return view
    }
    func updateNSView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url { view.document = PDFDocument(url: url) }
        if let target = view.document?.page(at: page - 1) { view.go(to: target) }
        view.autoScales = true
    }
}
