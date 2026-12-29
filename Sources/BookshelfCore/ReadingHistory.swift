import Foundation

public enum ReadingStatus: String, Codable, CaseIterable, Sendable {
    case unread, reading, finished

    public var title: String {
        switch self {
        case .unread: return "Not Started"
        case .reading: return "Reading"
        case .finished: return "Finished"
        }
    }
    public var symbol: String {
        switch self {
        case .unread: return "book.closed"
        case .reading: return "book"
        case .finished: return "checkmark.circle"
        }
    }
}

public struct ReadingSummary: Codable, Equatable, Sendable {
    public var status: ReadingStatus = .unread
    public var completedCount = 0
    public var startedAt: Double?
    public var lastCompletedAt: Double?
    public var updatedAt: Double = 0
    public init() {}
    public var label: String {
        switch status {
        case .unread: return status.title
        case .reading: return completedCount == 0 ? status.title : "Read-through \(completedCount + 1)"
        case .finished: return completedCount == 1 ? "Read once" : "Read \(completedCount) times"
        }
    }
}

public struct ReadingCompletion: Codable, Identifiable, Sendable {
    public let id: String
    public let bookID: String
    public let startedAt: Double?
    public let completedAt: Double
}

public struct NoteCount: Codable, Equatable, Sendable {
    public var notebook = 0
    public var excerpts = 0
    public init() {}
    public var total: Int { notebook + excerpts }
    public var badge: String { total > 99 ? "99+" : String(total) }
    public var description: String { "\(counted(notebook, "book note")), \(counted(excerpts, "quote"))" }
}
