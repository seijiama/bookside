import SwiftUI

enum LibrarySort: String, CaseIterable, Codable {
    case recentlyRead, recentlyFinished, recentlyAdded, title, notes, readCount
    var title: String {
        switch self {
        case .recentlyRead: return "Recently Read"
        case .recentlyFinished: return "Recently Finished"
        case .recentlyAdded: return "Recently Added"
        case .title: return "Title"
        case .notes: return "Most Notes"
        case .readCount: return "Most Read"
        }
    }
}

struct LibrarySortPreferences: Codable, Equatable {
    var criterion: LibrarySort = .recentlyRead
    var ascending = false
    var label: String {
        if criterion == .title { return ascending ? "Title A–Z" : "Title Z–A" }
        guard ascending else { return criterion.title }
        switch criterion {
        case .recentlyRead: return "Read Longest Ago"
        case .recentlyFinished: return "Finished Longest Ago"
        case .recentlyAdded: return "Added Longest Ago"
        case .notes: return "Fewest Notes"
        case .readCount: return "Least Read"
        case .title: return "Title A–Z"
        }
    }
}

struct LibrarySortMenu: View {
    @ObservedObject var model: AppModel
    var compact = false
    var body: some View {
        Menu {
            Picker("Sort By", selection: Binding(get: { model.sortPreferences.criterion }, set: { model.setSort($0) })) {
                ForEach(LibrarySort.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Divider()
            Picker("Order", selection: Binding(get: { model.sortPreferences.ascending }, set: { model.setSortAscending($0) })) {
                Text("Ascending").tag(true)
                Text("Descending").tag(false)
            }
        } label: {
            if compact { Image(systemName: "arrow.up.arrow.down").frame(width: 24, height: 24) }
            else { Label(model.sortPreferences.label, systemImage: "arrow.up.arrow.down").font(.system(size: ReaderTokens.captionFont)) }
        }.menuStyle(.borderlessButton).fixedSize().help("Sort: " + model.sortPreferences.label)
            .accessibilityLabel(compact ? "Sort all books" : "Sort books").accessibilityValue(model.sortPreferences.label)
    }
}
