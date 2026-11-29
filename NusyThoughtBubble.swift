import AppKit
import QuartzCore
import SwiftUI

/// Screen coordinates are AppKit's bottom-up coordinates, including negative display origins.
enum NusyThoughtLayout {
    struct Placement {
        let frame: CGRect
        let body: CGRect
        let tip: CGPoint
        let textRect: CGRect
        let textHeight: CGFloat
        let above: Bool
        var actionsRect: CGRect = .zero
        var showsScrolling: Bool { textHeight > textRect.height + 1 }
    }
    static func attributed(_ text: String) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center; paragraph.lineBreakMode = .byWordWrapping; paragraph.lineSpacing = 3
        return NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: NSColor.white, .paragraphStyle: paragraph])
    }
    static func place(_ text: String, mascot: CGRect, visible: CGRect, actions: [NusyAction] = []) -> Placement {
        let font = NSFont.systemFont(ofSize: 15, weight: .medium)
        let longest = text.components(separatedBy: .newlines).map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let maxWidth = max(80, min(360, visible.width - 32))
        // Wide enough for the buttons, when there are any.
        let row = actions.isEmpty ? 0 : actions.map { ($0.title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]).width + 34 }.reduce(0, +) + 32
        let buttons: CGFloat = actions.isEmpty ? 0 : 38
        let width = min(maxWidth, max(140, ceil(longest) + 38, row))
        let measured = attributed(text).boundingRect(with: CGSize(width: width - 32, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading])
        let textHeight = max(20, ceil(measured.height) + 2)
        let wanted = max(46, textHeight + 24) + buttons
        let aboveSpace = visible.maxY - 8 - mascot.maxY - 6
        let belowSpace = mascot.minY - 6 - visible.minY - 8
        let above = aboveSpace >= wanted + 26 || aboveSpace >= belowSpace
        let height = min(wanted, max(46 + buttons, min(260 + buttons, (above ? aboveSpace : belowSpace) - 26)))
        let total = CGSize(width: width + 16, height: height + 34)
        let x = max(visible.minX + 8, min(mascot.midX - total.width / 2, visible.maxX - total.width - 8))
        let tipY = above ? mascot.maxY + 6 : mascot.minY - 6
        let desiredY = above ? tipY - 8 : tipY - total.height + 8
        let y = max(visible.minY + 8, min(desiredY, visible.maxY - total.height - 8))
        let body = CGRect(x: 8, y: above ? 26 : 8, width: width, height: height)
        return Placement(frame: CGRect(origin: CGPoint(x: x, y: y), size: total), body: body,
            tip: CGPoint(x: min(total.width - 8, max(8, mascot.midX - x)), y: above ? 8 : total.height - 8),
            textRect: CGRect(x: body.minX + 16, y: body.minY + 12 + buttons, width: body.width - 32, height: body.height - 24 - buttons), textHeight: textHeight, above: above,
            actionsRect: actions.isEmpty ? .zero : CGRect(x: body.minX + 8, y: body.minY + 10, width: body.width - 16, height: 28))
    }
    /// A single continuous outline: a rounded body flows into a short, curved teardrop tip.
    static func path(_ placement: Placement) -> CGPath {
        let body = CGRect(x: placement.body.minX, y: 26, width: placement.body.width, height: placement.body.height)
        let r: CGFloat = 18, x0 = body.minX, x1 = body.maxX, y0 = body.minY, y1 = body.maxY
        let attach = min(x1 - r - 14, max(x0 + r + 14, placement.tip.x))
        let tip = CGPoint(x: placement.tip.x, y: 8)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x0 + r, y: y0))
        path.addLine(to: CGPoint(x: attach - 13, y: y0))
        path.addCurve(to: tip, control1: CGPoint(x: attach - 5, y: y0), control2: CGPoint(x: tip.x - 4, y: tip.y + 6))
        path.addCurve(to: CGPoint(x: attach + 14, y: y0), control1: CGPoint(x: tip.x + 3, y: tip.y + 1), control2: CGPoint(x: attach + 4, y: y0))
        path.addLine(to: CGPoint(x: x1 - r, y: y0))
        path.addQuadCurve(to: CGPoint(x: x1, y: y0 + r), control: CGPoint(x: x1, y: y0))
        path.addLine(to: CGPoint(x: x1, y: y1 - r))
        path.addQuadCurve(to: CGPoint(x: x1 - r, y: y1), control: CGPoint(x: x1, y: y1))
        path.addLine(to: CGPoint(x: x0 + r, y: y1))
        path.addQuadCurve(to: CGPoint(x: x0, y: y1 - r), control: CGPoint(x: x0, y: y1))
        path.addLine(to: CGPoint(x: x0, y: y0 + r))
        path.addQuadCurve(to: CGPoint(x: x0 + r, y: y0), control: CGPoint(x: x0, y: y0))
        path.closeSubpath()
        if placement.above { return path }
        var mirror = CGAffineTransform(translationX: 0, y: placement.frame.height).scaledBy(x: 1, y: -1)
        return path.copy(using: &mirror)!
    }
}

/// The command field coming out of the loose mascot: below it, or above when there's no room.
enum NusyCommandLayout {
    static func place(_ size: CGSize, mascot: CGRect, visible: CGRect) -> (frame: CGRect, above: Bool, anchorX: CGFloat) {
        let gap: CGFloat = 8
        let above = mascot.minY - gap - size.height < visible.minY + 8
        let width = min(size.width, visible.width - 16)
        let x = max(visible.minX + 8, min(mascot.midX - width / 2, visible.maxX - width - 8))
        let wanted = above ? mascot.maxY + gap : mascot.minY - gap - size.height
        let y = max(visible.minY + 8, min(wanted, visible.maxY - size.height - 8))
        return (CGRect(x: x, y: y, width: width, height: size.height), above, min(1, max(0, (mascot.midX - x) / width)))
    }
}

/// A surface that closes on a click (the window isn't active, so the first click counts).
class NusyClickView: NSView {
    var onClick: () -> Void = {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onClick() }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
}

/// The bubble's window is never active: the first click is already a click.
private final class NusyFirstClickHost: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Long replies: dragging selects, a plain click closes.
private final class NusyReplyText: NSTextView {
    var onClick: () -> Void = {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)   // returns when the button is released
        if selectedRange().length == 0 { onClick() }
    }
}

/// The existing mascot is the speaker: the bubble never creates another pair of eyes.
final class NusyThoughtBubbleView: NusyClickView {
    private let shape = CAShapeLayer()
    private let scroll = NSScrollView()
    private let label = NusyReplyText(frame: .zero)
    private var scrolls = false
    private var shown: [NusySource] = []
    override var onClick: () -> Void { didSet { label.onClick = onClick } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        shape.fillColor = NSColor(white: 0.035, alpha: 1).cgColor
        shape.strokeColor = NSColor(white: 1, alpha: 0.12).cgColor; shape.lineWidth = 0.8
        shape.shadowColor = NSColor.black.cgColor; shape.shadowOpacity = 0.22
        shape.shadowRadius = 7; shape.shadowOffset = CGSize(width: 0, height: -2)
        layer?.addSublayer(shape)
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay
        label.isEditable = false; label.isSelectable = true; label.drawsBackground = false
        label.textContainerInset = .zero; label.textContainer?.lineFragmentPadding = 0
        label.isHorizontallyResizable = false; label.isVerticallyResizable = true
        label.textContainer?.widthTracksTextView = true
        scroll.documentView = label; addSubview(scroll)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private var row: NSHostingView<AnyView>?
    private func show(_ actions: [NusyAction], in rect: CGRect) {
        guard !actions.isEmpty else { row?.isHidden = true; return }
        let view = AnyView(NusyActionRow(actions: actions).frame(maxWidth: .infinity).environment(\.colorScheme, .dark))
        if let row { row.rootView = view } else { let r = NusyFirstClickHost(rootView: view); addSubview(r); row = r }
        row?.isHidden = false
        row?.frame = rect
    }
    /// Short replies: the whole bubble is one button. Long ones let their text take the mouse.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        if let row, !row.isHidden, row.frame.contains(p), let hit = row.hitTest(p) { return hit }
        return scrolls && scroll.frame.contains(p) ? scroll.hitTest(p) ?? self : bounds.contains(p) ? self : nil
    }
    func update(_ text: String, placement: NusyThoughtLayout.Placement, sources: [NusySource] = [], actions: [NusyAction] = []) {
        show(actions, in: placement.actionsRect)
        let changed = label.string != text || shown != sources || scroll.frame.width != placement.textRect.width
        frame = CGRect(origin: .zero, size: placement.frame.size)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        shape.frame = bounds; shape.path = NusyThoughtLayout.path(placement); shape.shadowPath = shape.path
        CATransaction.commit()
        scroll.frame = placement.textRect
        // With links, the text takes the mouse too (a click elsewhere on it still closes).
        scrolls = placement.showsScrolling || !sources.isEmpty
        shown = sources
        if changed {
            label.frame = CGRect(x: 0, y: 0, width: placement.textRect.width, height: max(placement.textRect.height, placement.textHeight))
            label.textContainer?.containerSize = CGSize(width: placement.textRect.width, height: .greatestFiniteMagnitude)
            let rich = NSMutableAttributedString(attributedString: NusyThoughtLayout.attributed(text))
            for s in sources {
                let r = (text as NSString).range(of: s.host, options: .backwards)
                if r.location != NSNotFound { rich.addAttributes([.link: s.url, .underlineStyle: NSUnderlineStyle.single.rawValue], range: r) }
            }
            label.linkTextAttributes = [.foregroundColor: NSColor.white, .cursor: NSCursor.pointingHand]
            label.textStorage?.setAttributedString(rich)
            let y = label.isFlipped ? 0 : max(0, label.frame.height - scroll.contentSize.height)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: y)); scroll.reflectScrolledClipView(scroll.contentView)
        }
    }
}
