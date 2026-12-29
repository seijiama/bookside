import AppKit
let url = URL(fileURLWithPath: CommandLine.arguments[1])
var box = CGRect(x: 0, y: 0, width: 432, height: 648)
let context = CGContext(url as CFURL, mediaBox: &box, nil)!
for page in 1...12 {
    context.beginPDFPage(nil)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let title: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 26)]
    let body: [NSAttributedString.Key: Any] = [.font: NSFont(name: "Georgia", size: 13)!]
    ((page == 1 ? "Sample Book" : "Page \(page)") as NSString).draw(at: CGPoint(x: 50, y: 560), withAttributes: title)
    for line in 0..<18 { ("Synthetic line \(line + 1) of page \(page) for checking the reader." as NSString).draw(at: CGPoint(x: 50, y: 510 - line * 24), withAttributes: body) }
    ("\(page)" as NSString).draw(at: CGPoint(x: 212, y: 30), withAttributes: body)
    NSGraphicsContext.restoreGraphicsState()
    context.endPDFPage()
}
context.closePDF()
