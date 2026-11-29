import AppKit

/// Conversation content lives below the camera inside the notch's existing silhouette.
enum NusyReplyLayout {
    struct Display { let id: CGDirectDisplayID; let hasNotch: Bool }
    static func preferredDisplay(_ screens: [Display], main: CGDirectDisplayID?, showOnAllScreens: Bool) -> CGDirectDisplayID? {
        let available = screens.filter { $0.hasNotch || showOnAllScreens }
        return available.first(where: { $0.id == main })?.id
            ?? available.first(where: { $0.hasNotch })?.id ?? available.first?.id
    }

    /// What each line of an answer is: what it says first, what follows, and where it came from.
    enum Role { case only, title, body, caption, lead }
    static func roles(_ text: String) -> [(line: String, role: Role)] {
        let lines = text.components(separatedBy: "\n")
        guard lines.count > 1 else {
            // A long single answer: its first sentence stands out, the rest reads lighter.
            if text.count > 70, let r = text.range(of: #"^.{12,110}?[.:!?](?=\s)"#, options: .regularExpression), r.upperBound < text.endIndex {
                return [(String(text[r]), .lead), (String(text[r.upperBound...]).trimmingCharacters(in: .whitespaces), .body)]
            }
            return [(text, .only)]
        }
        return lines.enumerated().map { n, l in
            if n == lines.count - 1, l.range(of: #"^(?:Fontes?|Sources?|Fuentes?): "#, options: .regularExpression) != nil { return (l, .caption) }
            if n == 0, l.count <= 72 { return (l, lines.count == 2 && lines[1].range(of: #"^(?:Fontes?|Sources?|Fuentes?): "#, options: .regularExpression) != nil ? .only : .title) }
            return (l, .body)
        }
    }
    static func font(_ r: Role) -> NSFont {
        switch r {
        case .only: return NusyBubbleLayout.font
        case .title: return .systemFont(ofSize: 15, weight: .semibold)
        case .body: return .systemFont(ofSize: 13.5, weight: .medium)
        case .caption: return .systemFont(ofSize: 11.5, weight: .medium)
        case .lead: return .systemFont(ofSize: 15, weight: .semibold)
        }
    }
    static func styled(_ text: String) -> NSAttributedString {
        let out = NSMutableAttributedString(), paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 3
        let all = roles(text)
        for (n, l) in all.enumerated() {
            // The lead and what follows it are one paragraph.
            let joint = l.role == .lead ? " " : n < all.count - 1 ? "\n" : ""
            out.append(NSAttributedString(string: l.line + joint, attributes: [.font: font(l.role), .paragraphStyle: paragraph]))
        }
        return out
    }

    struct Measurement {
        let size: CGSize
        let textWidth: CGFloat
        let textHeight: CGFloat
        let viewportHeight: CGFloat
        let textTop: CGFloat
    }
    /// A row of buttons under the text, and the space above it.
    static let buttonsHeight: CGFloat = 38
    static func measure(_ text: String, notch: CGSize, availableWidth: CGFloat = 560, buttons: Bool = false) -> Measurement {
        // A stable width avoids making every recognized word move the eyes and text.
        // Longer answers get the notch's full width: two lines read better than four narrow ones.
        let roomy = text.count > 60
        let width = min(470, max(200, availableWidth - 16), max(roomy ? 470 : 360, notch.width + 80))
        let textWidth = width - 24 * 2 - 36 - 12
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = NusyBubbleLayout.font
        field.maximumNumberOfLines = 0
        field.attributedStringValue = styled(text)
        let height = max(24, ceil(field.cell!.cellSize(forBounds: CGRect(x: 0, y: 0, width: textWidth, height: .greatestFiniteMagnitude)).height) + 2)
        let viewport = min(280, height)
        let top = notch.height + 12
        return Measurement(size: CGSize(width: width, height: top + viewport + 20 + (buttons ? buttonsHeight : 0)),
                           textWidth: textWidth, textHeight: height, viewportHeight: viewport, textTop: top)
    }
}
