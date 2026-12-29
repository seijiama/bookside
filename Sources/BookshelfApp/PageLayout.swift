import PDFKit

/// How the original PDF is laid out. Text view always shows one page at a time.
enum PageLayout: String, CaseIterable, Identifiable {
    case single, twoPages, continuous
    var id: String { rawValue }
    var title: String {
        switch self {
        case .single: return "Single Page"
        case .twoPages: return "Two Pages"
        case .continuous: return "Continuous Scroll"
        }
    }
    var symbol: String {
        switch self {
        case .single: return "rectangle.portrait"
        case .twoPages: return "rectangle.split.2x1"
        case .continuous: return "rectangle.stack"
        }
    }
    var displayMode: PDFDisplayMode {
        switch self {
        case .single: return .singlePage
        case .twoPages: return .twoUp
        case .continuous: return .singlePageContinuous
        }
    }
    /// Pages on screen together with `page`. As in a printed book, page 1 stands alone and
    /// facing pages pair as 2–3, 4–5; PDFView's `displaysAsBook` uses the same pairs.
    func pages(showing page: Int, of pageCount: Int) -> ClosedRange<Int> {
        guard self == .twoPages, page > 1 else { return page...page }
        let left = page - page % 2
        return left...max(left, min(left + 1, pageCount))
    }
    /// The page to open for one turn. At either end of the book this is `page` itself.
    func turn(from page: Int, forward: Bool, of pageCount: Int) -> Int {
        let shown = pages(showing: page, of: pageCount)
        if forward { return shown.upperBound < pageCount ? shown.upperBound + 1 : page }
        return shown.lowerBound > 1 ? pages(showing: shown.lowerBound - 1, of: pageCount).lowerBound : page
    }
}
