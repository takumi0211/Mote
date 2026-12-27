import AppKit

/// Time-ordered samples within a fixed window. Missing readings split the trace into segments.
struct MetricHistory {
    struct Sample {
        let time: TimeInterval
        let fraction: Double
        let startsSegment: Bool
    }

    /// Samples at least this far apart are not connected, e.g. across sleep.
    private static let maximumGap: TimeInterval = 1.8

    let duration: TimeInterval
    private(set) var samples: [Sample] = []
    private(set) var latestTime: TimeInterval = 0
    private var missedReading = false

    init(duration: TimeInterval) {
        self.duration = duration
    }

    var range: ClosedRange<Double>? {
        guard var low = samples.first?.fraction else { return nil }
        var high = low
        for sample in samples {
            low = min(low, sample.fraction)
            high = max(high, sample.fraction)
        }
        return low...high
    }

    mutating func record(_ fraction: Double?, at time: TimeInterval) {
        // A clock that moved backwards invalidates the existing timeline.
        if time < latestTime { samples.removeAll(keepingCapacity: true) }
        latestTime = time

        let cutoff = time - duration
        let expired = samples.firstIndex { $0.time >= cutoff } ?? samples.count
        samples.removeFirst(expired)

        guard let fraction, fraction.isFinite else {
            missedReading = true
            return
        }
        let gap = samples.last.map { time - $0.time } ?? .infinity
        samples.append(
            Sample(
                time: time, fraction: fraction,
                startsSegment: missedReading || gap >= Self.maximumGap))
        missedReading = false
    }
}

final class MetricHistoryView: NSView {
    /// Maps fractions to vertical positions inside the drawing area.
    private struct Plot {
        let rect: NSRect
        let low: Double
        let high: Double

        func y(_ fraction: Double) -> CGFloat {
            rect.minY + rect.height * CGFloat((fraction - low) / (high - low))
        }
    }

    private struct TickLabel {
        let fraction: Double
        let text: NSAttributedString
        let size: NSSize

        init(degrees: Double) {
            fraction = degrees / MetricHistoryView.temperatureScale
            text = NSAttributedString(
                string: String(format: "%.0f°", degrees),
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ])
            size = text.size()
        }
    }

    /// Temperatures are recorded as fractions of this many degrees Celsius.
    private static let temperatureScale = 150.0
    private static let temperatureLabels = [50.0, 75.0, 100.0].map { TickLabel(degrees: $0) }
    private static let axisWidth: CGFloat = 27
    private static let labelRightEdge: CGFloat = 23

    private let temperatureAxis: Bool
    private let tint: NSColor
    private var history: MetricHistory

    var visibleDuration: TimeInterval {
        guard temperatureAxis, let first = history.samples.first else { return history.duration }
        return min(history.duration, max(10, ceil(history.latestTime - first.time)))
    }

    var maximum: Double? { history.range?.upperBound }

    init(tint: NSColor, title: String, duration: TimeInterval = 120, temperatureAxis: Bool = false) {
        history = MetricHistory(duration: duration)
        self.temperatureAxis = temperatureAxis
        self.tint = tint
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("\(title)の直近2分の使用率グラフ")
        setAccessibilityHelp("縦軸は0から100パーセント。右端が現在です。")
    }

    required init?(coder: NSCoder) {
        fatalError("MetricHistoryView is created programmatically")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 30)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func record(fraction: Double?, at time: TimeInterval) {
        history.record(fraction, at: time)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        // The enclosing tile supplies the background.
        let plot = makePlot()
        if temperatureAxis {
            drawLabels(in: plot)
            drawGuides(at: Self.temperatureLabels.map { $0.fraction }, in: plot)
        } else {
            drawGuides(at: [0.5], in: plot)
        }
        drawHistory(in: plot)
    }

    private func makePlot() -> Plot {
        var rect = NSRect(x: bounds.minX, y: bounds.minY + 1, width: bounds.width - 2, height: bounds.height - 3)
        guard temperatureAxis else { return Plot(rect: rect, low: 0, high: 1) }
        rect = rect.insetBy(dx: 0, dy: 5)
        rect.origin.x += Self.axisWidth
        rect.size.width -= Self.axisWidth

        // Show 25–125° by default, widening only when a sample falls outside.
        let low = 25 / Self.temperatureScale
        let high = 125 / Self.temperatureScale
        let range = history.range ?? low...high
        return Plot(rect: rect, low: range.lowerBound < low ? 0 : low, high: range.upperBound > high ? 1 : high)
    }

    private func drawLabels(in plot: Plot) {
        for label in Self.temperatureLabels {
            label.text.draw(
                at: NSPoint(
                    x: Self.labelRightEdge - label.size.width,
                    y: plot.y(label.fraction) - label.size.height / 2))
        }
    }

    private func drawGuides(at fractions: [Double], in plot: Plot) {
        let guides = NSBezierPath()
        for fraction in fractions {
            let y = plot.y(fraction)
            guides.move(to: NSPoint(x: plot.rect.minX, y: y))
            guides.line(to: NSPoint(x: plot.rect.maxX, y: y))
        }
        guides.lineWidth = 0.5
        guides.setLineDash([1.5, 2.5], count: 2, phase: 0)
        NSColor.tertiaryLabelColor.withAlphaComponent(0.5).setStroke()
        guides.stroke()
    }

    private func drawHistory(in plot: Plot) {
        guard !history.samples.isEmpty else { return }
        let chart = plot.rect
        let span = visibleDuration
        let trace = NSBezierPath()
        let area = NSBezierPath()
        var endpoint: NSPoint?
        for sample in history.samples {
            let age = (history.latestTime - sample.time) / span
            let point = NSPoint(x: chart.maxX - chart.width * CGFloat(age), y: plot.y(sample.fraction))
            // The oldest retained sample always opens a segment, even if its predecessor expired.
            if endpoint != nil, !sample.startsSegment {
                trace.line(to: point)
                area.line(to: point)
            } else {
                if let endpoint {
                    area.line(to: NSPoint(x: endpoint.x, y: chart.minY))
                    area.close()
                }
                trace.move(to: point)
                area.move(to: NSPoint(x: point.x, y: chart.minY))
                area.line(to: point)
            }
            endpoint = point
        }
        if let endpoint {
            area.line(to: NSPoint(x: endpoint.x, y: chart.minY))
            area.close()
        }
        if area.bounds.width > 0 {
            let fill = NSGradient(starting: tint.withAlphaComponent(0.0), ending: tint.withAlphaComponent(0.17))
            fill?.draw(in: area, angle: 90)
        }
        tint.setStroke()
        trace.lineCapStyle = .round
        trace.lineJoinStyle = .round
        trace.lineWidth = temperatureAxis ? 1.6 : 1.25
        trace.stroke()
        if let endpoint {
            tint.setFill()
            NSBezierPath(ovalIn: NSRect(x: endpoint.x - 1.75, y: endpoint.y - 1.75, width: 3.5, height: 3.5)).fill()
        }
    }
}

final class CapacityBar: NSView {
    private let tint: NSColor
    var fraction = 0.0 {
        didSet {
            setAccessibilityValue(String(format: "%.0f%%", fraction * 100))
            needsDisplay = true
        }
    }

    init(tint: NSColor, title: String) {
        self.tint = tint
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.progressIndicator)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) {
        fatalError("CapacityBar is created programmatically")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 4)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSColor.labelColor.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        let clamped = CGFloat(min(1, max(0, fraction)))
        guard clamped > 0 else { return }
        var filled = bounds
        filled.size.width = max(bounds.height, bounds.width * clamped)
        tint.setFill()
        NSBezierPath(roundedRect: filled, xRadius: radius, yRadius: radius).fill()
    }
}
