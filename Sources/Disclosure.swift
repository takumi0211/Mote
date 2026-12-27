import AppKit

// Keep the contents at their natural size while revealing only the visible portion.
final class RevealSection: NSView {
    let content: NSView
    private lazy var extent = heightAnchor.constraint(equalToConstant: 0)
    var expanded = false
    var start: CGFloat = 0
    var goal: CGFloat = 0
    private(set) var height: CGFloat = 0

    init(_ content: NSView) {
        self.content = content
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(content)
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            extent,
            content.topAnchor.constraint(equalTo: topAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init(coder: NSCoder) { fatalError() }

    func apply(_ t: CGFloat) {
        let value = (start + (goal - start) * t).rounded()
        height = value
        extent.constant = value
        content.alphaValue = min(1, extent.constant / 44)
        content.isHidden = value == 0
    }
}

final class DetailButton: NSButton {
    let chevron = NSImageView()
    var key = ""
    var label = ""
    var tint: NSColor = .systemPurple
    weak var details: RevealSection?

    func updateChevron() {
        let hidden = details?.expanded != true
        chevron.image = NSImage(
            systemSymbolName: hidden ? "chevron.down" : "chevron.up", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
        setAccessibilityExpanded(!hidden)
        toolTip = label + (hidden ? "の詳細を表示" : "の詳細を閉じる")
        setAccessibilityLabel(toolTip)
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func draw(_ dirtyRect: NSRect) {
        if isHighlighted {
            tint.withAlphaComponent(0.065).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
