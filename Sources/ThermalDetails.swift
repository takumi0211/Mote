import AppKit

func temperatureText(_ value: Double) -> String { String(format: "%.1f °C", value) }

func fanText() -> String {
    var rpm = 0.0
    guard readFanRPM(&rpm) else { return "取得不可" }
    return rpm < 0.5 ? "停止中" : String(format: "%.0f rpm", rpm)
}

final class ThermalDetails: NSStackView {
    private let graph = MetricHistoryView(tint: .systemOrange, title: "チップ温度", duration: 600, temperatureAxis: true)
    private let start = NSTextField(labelWithString: "温度履歴")
    private let peak = NSTextField(labelWithString: "–")
    private let fan = NSTextField(labelWithString: "–")
    private let state = NSTextField(labelWithString: "–")
    private let warning = NSTextField(labelWithString: "熱による性能制限の可能性があります")
    private(set) var current = "計測中"

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .width
        spacing = 7
        edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 12, right: 12)
        graph.setAccessibilityLabel("直近10分のチップ温度")
        graph.setAccessibilityHelp("右端が現在です。欠測期間は空白です。")
        graph.toolTip = "最大10分間の温度履歴。スリープ中や欠測時は空白です。"
        graph.heightAnchor.constraint(equalToConstant: 64).isActive = true
        start.font = .systemFont(ofSize: 11, weight: .medium)
        start.textColor = .secondaryLabelColor
        let title = NSTextField(labelWithString: "最高")
        title.font = start.font
        title.textColor = start.textColor
        peak.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let header = NSStackView(views: [start, NSView(), title, peak])
        header.alignment = .firstBaseline
        header.spacing = 5
        addArrangedSubview(header)
        addArrangedSubview(graph)
        let line = NSBox()
        line.boxType = .separator
        addArrangedSubview(line)
        setCustomSpacing(10, after: line)
        for (symbol, title, value) in [
            ("fan", "ファン回転数", fan),
            ("waveform.path.ecg", "macOSの熱状態", state),
        ] {
            let icon = NSImageView()
            icon.setAccessibilityElement(false)
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 11, weight: .medium))
            icon.contentTintColor = .secondaryLabelColor
            icon.widthAnchor.constraint(equalToConstant: 15).isActive = true
            let name = NSTextField(labelWithString: title)
            name.font = .systemFont(ofSize: 12)
            value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            name.setAccessibilityElement(false)
            value.setAccessibilityLabel(title)
            let row = NSStackView(views: [icon, name, NSView(), value])
            row.alignment = .centerY
            row.spacing = 5
            addArrangedSubview(row)
        }
        state.toolTip = "macOSの熱状態を表示します。スロットリングの有無は直接測定できません。"
        warning.alignment = .left
        warning.font = .systemFont(ofSize: 11, weight: .medium)
        warning.isHidden = true
        addArrangedSubview(warning)
    }

    required init(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemOrange.withAlphaComponent(0.07).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill()
    }

    func sample() {
        var value = 0.0
        let valid = readChipTemperature(&value)
        current = valid ? temperatureText(value) : "取得不可"
        graph.record(fraction: valid ? value / 150 : nil, at: Date.timeIntervalSinceReferenceDate)
    }

    func refresh() -> Bool {
        let seconds = Int(graph.visibleDuration)
        start.stringValue =
            seconds == 0
            ? "計測中"
            : seconds < 60 ? "直近\(seconds)秒" : "直近\(seconds / 60)分" + (seconds % 60 == 0 ? "" : "\(seconds % 60)秒")
        peak.stringValue = graph.maximum.map { temperatureText($0 * 150) } ?? "–"
        graph.setAccessibilityValue("現在 " + current + "、最高 " + peak.stringValue)
        fan.stringValue = fanText()
        let old = warning.isHidden
        let level = ProcessInfo.processInfo.thermalState
        switch level {
        case .nominal: state.stringValue = "正常"
        case .fair: state.stringValue = "やや高い"
        case .serious: state.stringValue = "高い"
        case .critical: state.stringValue = "非常に高い"
        @unknown default: state.stringValue = "取得不可"
        }
        state.textColor = .labelColor
        warning.isHidden = level != .serious && level != .critical
        return old != warning.isHidden
    }
}
