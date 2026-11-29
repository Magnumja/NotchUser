import AppKit

/// Measures the same attributed text and NSTextFieldCell used by the live bubble.
enum NusyBubbleLayout {
    static let font = NSFont.systemFont(ofSize: 15, weight: .medium)
    static let textInset: CGFloat = 52
    static let trailingInset: CGFloat = 14
    static func attributed(_ text: String) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 3
        return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: paragraph])
    }
    struct Measurement { let size: CGSize; let textFrame: CGRect }
    static func measure(_ text: String, availableWidth: CGFloat, showsFace: Bool = true) -> Measurement {
        let leading: CGFloat = showsFace ? textInset : 14
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = font
        field.maximumNumberOfLines = 0
        field.attributedStringValue = attributed(text)
        let longest = text.components(separatedBy: .newlines).map {
            ($0 as NSString).size(withAttributes: [.font: font]).width
        }.max() ?? 0
        let width = min(520, max(120, availableWidth - 16), max(130, ceil(longest) + leading + trailingInset + 6))
        let textWidth = width - leading - trailingInset
        let measured = field.cell!.cellSize(forBounds: CGRect(x: 0, y: 0, width: textWidth, height: .greatestFiniteMagnitude))
        let textHeight = max(20, ceil(measured.height) + 2)
        let height = textHeight + 20
        return Measurement(size: CGSize(width: width, height: height),
                           textFrame: CGRect(x: leading, y: 10, width: textWidth, height: textHeight))
    }
}
