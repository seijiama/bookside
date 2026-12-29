/// "1 page", "3 pages". Interface text uses this wherever a count sits next to its noun.
public func counted(_ count: Int, _ noun: String) -> String {
    "\(count) \(noun)\(count == 1 ? "" : "s")"
}
