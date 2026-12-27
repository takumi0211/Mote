import AppKit

@main
struct Checks {
    @MainActor static func main() {
        let baseline: [UInt32] = [0, 0, 0, 0]
        precondition(CPUCounter.load(current: [2, 1, 6, 1], baseline: baseline) == 0.4)
        precondition(CPUCounter.load(current: baseline, baseline: baseline) == nil)
        precondition(CPUCounter.load(current: baseline, baseline: [1, 0, 0, 0]) == nil)
        precondition(CPUCounter.load(current: [1, 0, 2, 0], baseline: [.max, 0, 0, 0]) == 0.5)
        precondition(Capacity(used: 5, total: 0).fraction == 0)
        let memory = MemorySample.make(
            internalPages: 2, purgeablePages: 3, wiredPages: 2,
            compressedPages: 1, pageSize: 4096, total: 8192)
        precondition(memory.app == 0 && memory.compressed == 4096 && memory.capacity.fraction == 1)
        let large = MemorySample.make(
            internalPages: .max, purgeablePages: 0, wiredPages: .max,
            compressedPages: .max, pageSize: .max, total: .max)
        precondition(large.capacity.used == .max)
        precondition(MemoryDetails.amount(0) == "0 GiB" && MemoryDetails.amount(1) == "<1 MiB")
        precondition(!readChipTemperature(nil) && !readFanRPM(nil))

        var history = MetricHistory(duration: 600)
        history.record(0.9, at: 0)
        history.record(0.3, at: 1)
        precondition(!history.samples.last!.startsSegment)
        history.record(nil, at: 1.1)
        history.record(0.4, at: 2)
        precondition(history.samples.last!.startsSegment)
        history.record(0.5, at: 600)
        precondition(history.range == 0.3...0.9 && history.samples.last!.startsSegment)
        history.record(0.5, at: 601)
        precondition(history.range == 0.3...0.5)
        history.record(.nan, at: 1300)
        precondition(history.range == nil)
        history.record(0.2, at: 1500)
        history.record(0.3, at: 5)
        precondition(history.samples.count == 1)
        checkEnergy()
        print("CPU, memory, sensors, history and energy checks passed.")
        if CommandLine.arguments.contains("--ui") { checkUI() }
    }

    static func checkEnergy() {
        let output = """
            PID PPID POWER COMMAND
            10 1 0 Demo
            PID PPID POWER COMMAND
            10 1 10 Demo
            11 10 50 Helper
            20 1 50 Other
            PID PPID POWER COMMAND
            10 1 100 Demo
            10 1 20 Demo
            11 10 60 Helper
            20 1 80 Other
            21 22 8 With Spaces
            22 21 nan Invalid
            30 10 100 top
            """
        func rank(_ text: String, _ significant: Bool, _ limit: Int = 3) -> [EnergyEntry]? {
            EnergySampler.rank(text, excluding: 30, limit: limit, significantOnly: significant) { pid in
                switch pid {
                case 10: return "/Applications/Demo.app/Contents/MacOS/Demo"
                case 20: return "/Applications/Other.app/Contents/MacOS/Other"
                default: return ""
                }
            }
        }
        let result = rank(output, true)!
        precondition(result.count == 1 && result.first?.score == 70)
        precondition(rank(output, false)?.last?.name == "With Spaces")
        precondition(rank(output, true, -1)?.isEmpty == true)
        precondition(rank("partial sample", false) == nil)
    }

    @MainActor static func checkUI() {
        _ = NSApplication.shared
        let section = RevealSection(MemoryDetails())
        section.goal = 150
        section.apply(0.5)
        precondition(section.height == 75 && !section.content.isHidden)
        section.start = section.height
        section.goal = 0
        section.apply(0)
        precondition(section.height == 75)
        section.apply(1)
        precondition(section.content.isHidden && section.height == 0)
        let thermal = ThermalDetails()
        thermal.sample()
        _ = thermal.refresh()
        precondition(thermal.fittingSize.height > 0)
        print("AppKit disclosure reversal and thermal layout passed.")
    }
}
