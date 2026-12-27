import AppKit

final class EnergyRankingView: NSStackView {
    private let rows = NSStackView()
    private let status = NSTextField(labelWithString: "…")

    private static let rowHeight: CGFloat = 17
    private static let rowLimit = 3

    init() {
        super.init(frame: .zero)
        // Battery glyph sits in the shared icon column; app rows line up with metric captions.
        orientation = .horizontal
        alignment = .top
        spacing = PanelMetrics.iconGap

        let battery = NSImageView()
        battery.image = NSImage(systemSymbolName: "battery.100percent", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        battery.contentTintColor = .systemGreen
        battery.imageScaling = .scaleProportionallyDown
        battery.setAccessibilityElement(true)
        battery.setAccessibilityLabel("電力への影響の上位3件")
        battery.setAccessibilityHelp("電力スコアが50を2回連続で超えたアプリです。")
        NSLayoutConstraint.activate([
            battery.widthAnchor.constraint(equalToConstant: PanelMetrics.iconColumn),
            battery.heightAnchor.constraint(equalToConstant: Self.rowHeight),
        ])

        status.font = .systemFont(ofSize: 12)
        status.textColor = .tertiaryLabelColor
        status.setAccessibilityLabel("計測中")
        rows.orientation = .vertical
        rows.alignment = .width
        rows.spacing = 2

        let content = NSView()
        rows.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(rows)
        NSLayoutConstraint.activate([
            rows.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            rows.topAnchor.constraint(equalTo: content.topAnchor),
        ])
        content.setContentHuggingPriority(.defaultLow, for: .horizontal)
        rows.addArrangedSubview(status)
        status.heightAnchor.constraint(equalToConstant: Self.rowHeight).isActive = true
        addArrangedSubview(battery)
        addArrangedSubview(content)
    }

    required init(coder: NSCoder) {
        fatalError("EnergyRankingView is created programmatically")
    }

    func display(_ entries: [EnergyEntry]?) {
        for row in rows.arrangedSubviews { row.removeFromSuperview() }
        guard let entries, !entries.isEmpty else {
            status.stringValue = "—"
            status.setAccessibilityLabel(entries == nil ? "取得できません" : "現在は目立つ項目がありません")
            rows.addArrangedSubview(status)
            return
        }
        for entry in entries.prefix(Self.rowLimit) {
            let icon = NSImageView()
            if let path = entry.bundlePath {
                icon.image = NSWorkspace.shared.icon(forFile: path)
                icon.imageScaling = .scaleProportionallyUpOrDown
            } else {
                icon.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
                icon.contentTintColor = .secondaryLabelColor
                icon.imageScaling = .scaleProportionallyDown
            }
            icon.setAccessibilityElement(false)
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 16),
                icon.heightAnchor.constraint(equalToConstant: 16),
            ])
            let name = NSTextField(labelWithString: entry.name)
            name.font = .systemFont(ofSize: 12)
            name.lineBreakMode = .byTruncatingTail
            name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let value = NSTextField(labelWithString: String(format: "%.1f", entry.score))
            value.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            value.toolTip = "電力への影響を示す相対スコアです。消費電力（W）とは異なります。"
            value.setAccessibilityHelp(value.toolTip)
            value.textColor = .secondaryLabelColor
            value.setContentCompressionResistancePriority(.required, for: .horizontal)
            let row = NSStackView(views: [icon, name, NSView(), value])
            row.alignment = .centerY
            row.spacing = 6
            row.heightAnchor.constraint(equalToConstant: Self.rowHeight).isActive = true
            rows.addArrangedSubview(row)
        }
    }
}
