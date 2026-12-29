import SwiftUI
import BookshelfCore

struct ChatPageRangeEditor: View {
    let pageCount: Int
    let currentPage: Int
    let selected: ClosedRange<Int>?
    let apply: (ClosedRange<Int>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var first = ""
    @State private var last = ""
    private var range: ClosedRange<Int>? {
        guard let a = Int(first), let b = Int(last), a >= 1, b >= a, b <= pageCount else { return nil }
        return a...b
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Page range for questions").font(.headline)
            Text("Use PDF page numbers. The AI searches and reads only inside this range.").font(.system(size: ReaderTokens.captionFont)).foregroundStyle(.secondary)
            HStack {
                TextField("First page", text: $first).accessibilityLabel("First page of the question range")
                Text("~")
                TextField("Last page", text: $last).accessibilityLabel("Last page of the question range")
            }.textFieldStyle(.roundedBorder)
            Text("Choose pages from 1 to \(pageCount).").font(.caption).foregroundStyle(range == nil ? .orange : .secondary)
            HStack { Spacer(); Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply Range") { if let range { apply(range); dismiss() } }.buttonStyle(.borderedProminent).disabled(range == nil).keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 370)
            .onAppear { first = String(selected?.lowerBound ?? currentPage); last = String(selected?.upperBound ?? min(pageCount, currentPage + 4)) }
    }
}

struct ChatReadingSources: View {
    let reading: BookReadingCoverage
    let selectPage: (Int) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(reading.scope.title) / read \(reading.readPages.count) of \(reading.scope.pageCount) pages")
                .font(.system(size: ReaderTokens.footnoteFont)).foregroundStyle(.secondary)
                .help("Pages that were read in full. Pages seen only as search snippets are not counted.")
            if !reading.emptyPages.isEmpty {
                Text("\(counted(reading.emptyPages.count, "page")) without text").font(.system(size: ReaderTokens.footnoteFont)).foregroundStyle(.orange)
            }
            if !reading.sourcePages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 6) {
                        ForEach(reading.sourcePages, id: \.self) { page in
                            Button("p. \(page)") { selectPage(page) }.buttonStyle(.bordered).controlSize(.mini)
                                .accessibilityLabel("Go to source page \(page)")
                        }
                    }
                }.frame(height: 24)
            }
        }.padding(.top, 4)
    }
}
