import AppKit

func printMetrics() {
    var cpu = CPUCounter()
    _ = cpu.sample()
    Thread.sleep(forTimeInterval: 1)
    guard let load = cpu.sample(), let memory = MemorySample.read()?.capacity, let storage = Capacity.storage()
    else {
        fputs("Unable to read system metrics.\n", stderr)
        exit(EXIT_FAILURE)
    }
    print(String(format: "CPU %.1f%%", load * 100))
    print("Chip temperature \(chipTemperatureText() ?? "unavailable")")
    print("Fan", fanText())
    print("Memory \(memory.description)")
    print("Swap used", MemorySample.swapUsed().map(MemoryDetails.amount) ?? "unavailable")
    print("Storage \(storage.description)")
}

if CommandLine.arguments.dropFirst() == ["--metrics"] {
    printMetrics()
} else if CommandLine.arguments.dropFirst() == ["--energy"] {
    guard let entries = EnergySampler.sample(limit: 15, significantOnly: false) else { exit(EXIT_FAILURE) }
    for entry in entries { print(String(format: "%.1f", entry.score), entry.name) }
} else {
    let application = NSApplication.shared
    let delegate = MoteApp()
    application.delegate = delegate
    application.setActivationPolicy(.accessory)
    application.run()
}
