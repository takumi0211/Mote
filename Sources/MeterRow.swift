import AppKit

enum PanelMetrics {
    static let iconColumn: CGFloat = 18
    static let iconGap: CGFloat = 7
}

final class MeterRow: NSStackView {
    enum Detail {
        case history, progress, valueOnly
    }

    private let valueLabel = NSTextField(labelWithString: "計測中")
    private let history: MetricHistoryView?
    private let bar: CapacityBar?
    private let barRow: NSStackView?
    private let tiled: Bool

    init(title: String, symbol: String, tint: NSColor, detail: Detail = .progress) {
        tiled = detail == .history
        history = tiled ? MetricHistoryView(tint: tint, title: title) : nil
        bar = detail == .progress ? CapacityBar(tint: tint, title: title) : nil
        barRow = bar.map { NSStackView(views: [$0]) }
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .width

        let caption = NSTextField(labelWithString: title)
        caption.lineBreakMode = .byTruncatingTail
        let icon = NSImageView()
        icon.contentTintColor = tint
        icon.imageScaling = .scaleProportionallyDown
        icon.setAccessibilityElement(false)
        valueLabel.lineBreakMode = .byTruncatingTail
        caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        valueLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        if let history {
            // Compact tile: small caption, prominent figure, chart.
            spacing = 2
            edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 9, right: 10)
            caption.font = .systemFont(ofSize: 11, weight: .medium)
            caption.textColor = .secondaryLabelColor
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 13),
                icon.heightAnchor.constraint(equalToConstant: 13),
                valueLabel.heightAnchor.constraint(equalToConstant: 20),
            ])
            let header = NSStackView(views: [icon, caption, NSView()])
            header.alignment = .centerY
            header.spacing = 4
            addArrangedSubview(header)
            addArrangedSubview(valueLabel)
            setCustomSpacing(6, after: valueLabel)
            addArrangedSubview(history)
            show("計測中")
        } else {
            spacing = 6
            caption.font = .systemFont(ofSize: 12, weight: .medium)
            valueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            valueLabel.textColor = .secondaryLabelColor
            valueLabel.alignment = .right
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: PanelMetrics.iconColumn),
                icon.heightAnchor.constraint(equalToConstant: 16),
            ])
            let header = NSStackView(views: [icon, caption, NSView(), valueLabel])
            header.alignment = .centerY
            header.spacing = PanelMetrics.iconGap
            addArrangedSubview(header)
            if let barRow {
                barRow.edgeInsets = NSEdgeInsets(
                    top: 0, left: PanelMetrics.iconColumn + PanelMetrics.iconGap,
                    bottom: 0, right: 0)
                addArrangedSubview(barRow)
            }
        }
    }

    required init(coder: NSCoder) {
        fatalError("MeterRow is created programmatically")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard tiled else { return }
        NSColor.labelColor.withAlphaComponent(0.05).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func update(value: String, fraction: Double? = nil) {
        show(value)
        barRow?.isHidden = fraction == nil
        bar?.fraction = fraction ?? 0
    }

    func record(value: String, fraction: Double?, at time: TimeInterval) {
        show(value)
        history?.record(fraction: fraction, at: time)
    }

    private func show(_ value: String) {
        valueLabel.toolTip = value
        guard tiled else {
            valueLabel.stringValue = value
            return
        }
        valueLabel.attributedStringValue = Self.figure(value)
    }

    /// Leading number large, unit and remainder small: "37" + "%", "12.3" + " / 16.0 GiB".
    private static func figure(_ value: String) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let quiet: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph,
        ]
        let split = value.firstIndex { !($0.isNumber || $0 == ".") } ?? value.endIndex
        guard split != value.startIndex else { return NSAttributedString(string: value, attributes: quiet) }
        let text = NSMutableAttributedString(
            string: String(value[..<split]),
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraph,
            ])
        text.append(NSAttributedString(string: String(value[split...]), attributes: quiet))
        return text
    }
}
