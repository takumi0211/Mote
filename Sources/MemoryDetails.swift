import AppKit

final class MemoryBar: NSView {
    static let colors: [NSColor] = [.systemPurple, .systemIndigo, .systemTeal]
    var fractions: [Double] = [] { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).addClip()
        NSColor.labelColor.withAlphaComponent(0.09).setFill()
        bounds.fill()
        var x: CGFloat = 0
        for (fraction, color) in zip(fractions, Self.colors) {
            let width = bounds.width * fraction
            color.setFill()
            NSRect(x: x, y: 0, width: max(0, width - 0.5), height: bounds.height).fill()
            x += width
        }
    }
}

final class MemoryDetails: NSStackView {
    private let bar = MemoryBar()
    private let labels = (0..<4).map { _ in NSTextField(labelWithString: "–") }

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .width
        spacing = 7
        edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        bar.setAccessibilityElement(false)
        bar.heightAnchor.constraint(equalToConstant: 8).isActive = true
        addArrangedSubview(bar)
        setCustomSpacing(11, after: bar)
        for (i, title) in ["アプリメモリ", "確保されているメモリ", "圧縮メモリ", "スワップ使用量"].enumerated() {
            let swap = i == 3
            if swap {
                let line = NSBox()
                line.boxType = .separator
                addArrangedSubview(line)
                setCustomSpacing(10, after: line)
            }
            let icon = NSImageView()
            icon.setAccessibilityElement(false)
            icon.image = NSImage(
                systemSymbolName: swap ? "internaldrive" : "circle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: swap ? 11 : 7, weight: .medium))
            icon.contentTintColor = swap ? .secondaryLabelColor : MemoryBar.colors[i]
            icon.widthAnchor.constraint(equalToConstant: 15).isActive = true
            let name = NSTextField(labelWithString: title)
            name.font = .systemFont(ofSize: 12, weight: swap ? .medium : .regular)
            let value = labels[i]
            value.font = .monospacedDigitSystemFont(ofSize: swap ? 14 : 12, weight: swap ? .semibold : .medium)
            name.setAccessibilityElement(false)
            value.setAccessibilityLabel(title)
            let row = NSStackView(views: [icon, name, NSView(), value])
            row.alignment = .centerY
            row.spacing = 5
            row.toolTip =
                [
                    "アプリが使用するメモリの推定値", "RAMに常駐する必要があるメモリ（Wired）",
                    "圧縮後にRAMを占めるサイズ", "メモリの退避に使っているディスク容量",
                ][i]
            value.setAccessibilityHelp(row.toolTip)
            addArrangedSubview(row)
        }
    }

    required init(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemPurple.withAlphaComponent(0.065).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill()
    }

    static func amount(_ bytes: UInt64) -> String {
        if bytes == 0 { return "0 GiB" }
        if bytes < 1_048_576 { return "<1 MiB" }
        if bytes < 107_374_182 { return String(format: "%.0f MiB", Double(bytes) / 1_048_576) }
        return String(format: "%.2f GiB", Double(bytes) / 1_073_741_824)
    }

    func update(_ sample: MemorySample?) {
        if let sample {
            let values = [sample.app, sample.wired, sample.compressed]
            bar.fractions = values.map { Double($0) / Double(sample.capacity.total) }
            for (value, label) in zip(values, labels) { label.stringValue = Self.amount(value) }
        } else {
            bar.fractions = []
            for label in labels.prefix(3) { label.stringValue = "–" }
        }
        labels[3].stringValue = MemorySample.swapUsed().map(Self.amount) ?? "取得不可"
    }
}
