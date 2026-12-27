import AppKit

final class MoteApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let memoryDetails = MemoryDetails()
    private let disclosure = DetailButton()
    private let thermalButton = DetailButton()
    private let thermal = ThermalDetails()
    private var latestMemory: MemorySample?
    private let popover = NSPopover()
    private let cpuRow = MeterRow(title: "CPU", symbol: "cpu", tint: .systemBlue, detail: .history)
    private let memoryRow = MeterRow(title: "メモリ", symbol: "memorychip", tint: .systemPurple, detail: .history)
    private let temperatureRow = MeterRow(
        title: "チップ温度", symbol: "thermometer.medium",
        tint: .systemOrange, detail: .valueOnly)
    private let storageRow = MeterRow(title: "ストレージ", symbol: "internaldrive", tint: .systemTeal)
    private let energyRanking = EnergyRankingView()
    private lazy var memorySection = RevealSection(memoryDetails)
    private lazy var thermalSection = RevealSection(thermal)
    private lazy var energySection = RevealSection(energyRanking)
    private lazy var sections = [memorySection, thermalSection, energySection]
    private var link: CADisplayLink?
    private var motionStart = 0.0
    private weak var panelStack: NSStackView?
    private var energySampleInFlight = false
    private var lastEnergySuccess: TimeInterval?
    private var nextEnergySample: TimeInterval = 0
    private var statusItem: NSStatusItem?
    private var cpu = CPUCounter()
    private var metricsTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configurePopover()
        let item = NSStatusBar.system.statusItem(withLength: 74)
        statusItem = item
        if let button = item.button {
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.toolTip = "Mote"
            button.target = self
            button.action = #selector(togglePopover)
        }

        updateMetrics()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.updateMetrics()
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        metricsTimer = timer
    }

    private func configurePopover() {
        let tiles = NSStackView(views: [cpuRow, disclosure])
        tiles.orientation = .horizontal
        tiles.distribution = .fillEqually
        tiles.alignment = .height
        tiles.spacing = 8

        let separator = NSBox()
        separator.boxType = .separator

        let quit = NSButton(title: "Moteを終了", target: self, action: #selector(quitApp))
        quit.bezelStyle = .rounded
        quit.controlSize = .small
        quit.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        let footer = NSStackView(views: [NSView(), quit])

        let stack = NSStackView(views: [
            tiles, memorySection, thermalButton, thermalSection, energySection, storageRow, separator, footer,
        ])
        configureDisclosure(
            disclosure, row: memoryRow, details: memorySection,
            key: "memoryExpanded", title: "メモリ", tint: .systemPurple)
        configureDisclosure(
            thermalButton, row: temperatureRow, details: thermalSection,
            key: "thermalExpanded", title: "チップ温度", tint: .systemOrange)
        tiles.widthAnchor.constraint(equalToConstant: 260).isActive = true
        memoryDetails.widthAnchor.constraint(equalToConstant: 260).isActive = true
        thermal.widthAnchor.constraint(equalToConstant: 260).isActive = true
        thermalButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 24).isActive = true
        for section in sections { section.widthAnchor.constraint(equalToConstant: 260).isActive = true }
        panelStack = stack
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 12
        stack.setCustomSpacing(10, after: tiles)
        stack.setCustomSpacing(0, after: memorySection)
        stack.setCustomSpacing(8, after: thermalButton)
        stack.setCustomSpacing(0, after: thermalSection)
        stack.setCustomSpacing(0, after: energySection)
        stack.setCustomSpacing(8, after: separator)
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 10, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let controller = NSViewController()
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 284, height: 220))
        controller.view.wantsLayer = true
        controller.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: controller.view.topAnchor),

        ])
        controller.view.layoutSubtreeIfNeeded()
        popover.contentViewController = controller
        popover.animates = false
        resizePanel(immediate: true)
        popover.behavior = .transient
        popover.delegate = self
    }

    private func configureDisclosure(
        _ button: DetailButton, row: MeterRow, details: RevealSection,
        key: String, title: String, tint: NSColor
    ) {
        button.isBordered = false
        button.setAccessibilityRole(.disclosureTriangle)
        button.title = ""
        button.setContentHuggingPriority(.init(1), for: .horizontal)
        button.tint = tint
        button.chevron.contentTintColor = .secondaryLabelColor
        button.target = self
        button.action = #selector(toggleDetails(_:))
        button.translatesAutoresizingMaskIntoConstraints = false
        if let header = row.arrangedSubviews.first as? NSStackView {
            header.addArrangedSubview(button.chevron)
        }
        button.addSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: button.topAnchor),
            row.bottomAnchor.constraint(equalTo: button.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: button.trailingAnchor),
        ])
        button.key = key
        button.label = title
        button.details = details
        details.expanded = UserDefaults.standard.bool(forKey: key)
        button.updateChevron()
    }

    @objc private func toggleDetails(_ button: DetailButton) {
        guard let details = button.details else { return }
        details.expanded.toggle()
        UserDefaults.standard.set(details.expanded, forKey: button.key)
        button.updateChevron()
        updatePopoverMetrics()
        resizePanel()
    }

    private func resizePanel(immediate: Bool = false) {
        let targets = sections.map { section -> CGFloat in
            guard section.expanded else { return 0 }
            section.content.isHidden = false
            return ceil(section.content.fittingSize.height) + 10
        }
        if !immediate && targets == sections.map({ $0.goal }) { return }
        for (section, target) in zip(sections, targets) {
            section.start = section.height
            section.goal = target
        }
        link?.invalidate()
        link = nil
        if immediate || !popover.isShown || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            render(1)
            return
        }
        motionStart = CACurrentMediaTime()
        guard let panelStack else { return }
        let clock = panelStack.displayLink(target: self, selector: #selector(step(_:)))
        link = clock
        clock.add(to: .main, forMode: .common)
    }

    @objc private func step(_ clock: CADisplayLink) {
        let t = min(1, max(0, (clock.targetTimestamp - motionStart) / 0.21))
        render(t * t * (3 - 2 * t))
        if t >= 1 {
            clock.invalidate()
            link = nil
        }
    }

    private func render(_ progress: CGFloat) {
        guard let stack = panelStack else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            for section in sections { section.apply(progress) }
            let size = NSSize(width: 284, height: ceil(stack.fittingSize.height))
            if popover.contentSize != size { popover.contentSize = size }
            popover.contentViewController?.view.layoutSubtreeIfNeeded()
        }
    }

    private func updateMetrics() {
        let time = Date.timeIntervalSinceReferenceDate
        let load = cpu.sample()
        let cpuValue = load.map { String(format: "%.0f%%", $0 * 100) }
        cpuRow.record(value: cpuValue ?? "計測中", fraction: load, at: time)

        thermal.sample()
        latestMemory = MemorySample.read()
        let memory = latestMemory?.capacity
        let memoryValue = memory.map { String(format: "%.0f%%", $0.fraction * 100) }
        statusItem?.button?.title = "RAM " + (memoryValue ?? "–")
        statusItem?.button?.setAccessibilityLabel("Mote、メモリ使用率 " + (memoryValue ?? "取得できません"))
        disclosure.setAccessibilityValue(memory?.description ?? "取得できません")
        memoryRow.record(value: memory?.description ?? "取得できません", fraction: memory?.fraction, at: time)
        if popover.isShown {
            updatePopoverMetrics()
            refreshEnergy(at: ProcessInfo.processInfo.systemUptime)
        }
    }

    private func updatePopoverMetrics() {
        if memorySection.expanded { memoryDetails.update(latestMemory) }
        temperatureRow.update(value: thermal.current)
        thermalButton.setAccessibilityValue(thermal.current)
        if thermalSection.expanded && thermal.refresh() { resizePanel() }
        let storage = Capacity.storage()
        storageRow.update(value: storage?.description ?? "取得できません", fraction: storage?.fraction)
    }

    private func refreshEnergy(at time: TimeInterval) {
        guard !energySampleInFlight, time >= nextEnergySample else { return }
        energySampleInFlight = true
        nextEnergySample = time + 8
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let entries = EnergySampler.sample()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                energySampleInFlight = false
                let now = ProcessInfo.processInfo.systemUptime
                // Keep the last ranking through one transient failure, then expire it.
                if entries != nil {
                    lastEnergySuccess = now
                } else if let lastEnergySuccess, now - lastEnergySuccess < 15 {
                    return
                }
                let visible = entries?.isEmpty == false
                if visible { energyRanking.display(entries) }
                energySection.expanded = visible
                resizePanel()
            }
        }
    }

    @objc private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(button)
            return
        }
        if let lastEnergySuccess, ProcessInfo.processInfo.systemUptime - lastEnergySuccess >= 15 {
            energySection.expanded = false
        }
        updatePopoverMetrics()
        resizePanel(immediate: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        refreshEnergy(at: ProcessInfo.processInfo.systemUptime)
    }

    func popoverDidClose(_ notification: Notification) {
        resizePanel(immediate: true)
        statusItem?.button?.highlight(false)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
