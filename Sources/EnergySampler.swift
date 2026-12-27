import AppKit
import Darwin

struct EnergyEntry {
    let name: String
    let bundlePath: String?
    var score: Double
}

enum EnergySampler {
    private struct ProcessReading {
        let pid: Int32
        let parent: Int32
        let score: Double
        let command: String
    }

    static let significantScore = 50.0
    private static let sampleCount = 3

    static func sample(limit: Int = 3, significantOnly: Bool = true) -> [EnergyEntry]? {
        guard let (output, samplerPID) = runTop() else { return nil }
        return rank(
            output, excluding: samplerPID, limit: limit, significantOnly: significantOnly,
            pathForPID: executablePath)
    }

    static func rank(
        _ output: String, excluding samplerPID: Int32, limit: Int, significantOnly: Bool,
        pathForPID: (Int32) -> String
    ) -> [EnergyEntry]? {
        guard let samples = parseSamples(output) else { return nil }
        let latest = aggregate(samples.latest, excluding: samplerPID, pathForPID: pathForPID)
        if !significantOnly { return Array(latest.prefix(max(0, limit))) }
        let previous = aggregate(samples.previous, excluding: samplerPID, pathForPID: pathForPID)
        return significantEntries(previous: previous, latest: latest, limit: limit)
    }

    // MARK: - Process sampling

    private static func runTop() -> (output: String, pid: Int32)? {
        let top = Process()
        top.executableURL = URL(fileURLWithPath: "/usr/bin/top")
        top.arguments = ["-l", String(sampleCount), "-s", "2", "-o", "power", "-stats", "pid,ppid,power,command"]
        top.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "C"]) { _, new in new }
        let output = Pipe()
        top.standardOutput = output
        top.standardError = FileHandle.nullDevice
        do {
            try top.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            top.waitUntilExit()
            guard top.terminationStatus == 0 else { return nil }
            return (String(decoding: data, as: UTF8.self), top.processIdentifier)
        } catch {
            return nil
        }
    }

    private static func executablePath(_ pid: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return "" }
        return String(cString: buffer)
    }

    // MARK: - Parsing

    /// Returns the last two samples, or nil if either is missing or has no valid rows.
    private static func parseSamples(_ output: String) -> (previous: [ProcessReading], latest: [ProcessReading])? {
        let lines = output.split(whereSeparator: \.isNewline)
        let headers = lines.indices.filter { lines[$0].hasPrefix("PID") && lines[$0].contains("POWER") }
        guard headers.count == sampleCount else { return nil }
        let previousHeader = headers[sampleCount - 2]
        let latestHeader = headers[sampleCount - 1]
        let previous = parseRows(lines[(previousHeader + 1)..<latestHeader])
        let latest = parseRows(lines[(latestHeader + 1)...])
        guard !previous.isEmpty, !latest.isEmpty else { return nil }
        return (previous, latest)
    }

    /// Skips malformed rows and keeps only the last row for each PID.
    private static func parseRows(_ lines: ArraySlice<Substring>) -> [ProcessReading] {
        var readings: [Int32: ProcessReading] = [:]
        for line in lines {
            guard let reading = parseRow(line) else { continue }
            readings[reading.pid] = reading
        }
        return readings.values.sorted { $0.pid < $1.pid }
    }

    private static func parseRow(_ line: Substring) -> ProcessReading? {
        let columns = line.split(maxSplits: 3, whereSeparator: \.isWhitespace)
        guard columns.count == 4,
            let pid = Int32(columns[0]), pid >= 0,
            let parent = Int32(columns[1]), parent >= 0
        else { return nil }
        // Keep rows with an unusable score at zero: they still link children to their app.
        let score = Double(columns[2]) ?? 0
        return ProcessReading(
            pid: pid, parent: parent, score: score.isFinite ? max(0, score) : 0,
            command: columns[3].trimmingCharacters(in: .whitespaces))
    }

    // MARK: - Aggregation

    static func significantEntries(previous: [EnergyEntry], latest: [EnergyEntry], limit: Int) -> [EnergyEntry] {
        let priorEntries = mergeByBundlePath(previous)
        let sustained = mergeByBundlePath(latest).compactMap { path, entry -> EnergyEntry? in
            guard let prior = priorEntries[path]?.score,
                prior > significantScore, entry.score > significantScore
            else { return nil }
            return EnergyEntry(name: entry.name, bundlePath: path, score: (prior + entry.score) / 2)
        }
        return Array(sustained.sorted(by: higherImpact).prefix(max(0, limit)))
    }

    /// Sums entries sharing a bundle path, ignoring non-app entries and non-finite scores.
    private static func mergeByBundlePath(_ entries: [EnergyEntry]) -> [String: EnergyEntry] {
        var merged: [String: EnergyEntry] = [:]
        for entry in entries where entry.score.isFinite {
            guard let path = entry.bundlePath else { continue }
            if merged[path] != nil {
                merged[path]?.score += entry.score
            } else {
                merged[path] = entry
            }
        }
        return merged
    }

    /// Groups readings by owning app, falling back to the executable or command name.
    private static func aggregate(
        _ readings: [ProcessReading], excluding sampler: Int32,
        pathForPID: (Int32) -> String
    ) -> [EnergyEntry] {
        var parents: [Int32: Int32] = [:]
        for reading in readings { parents[reading.pid] = reading.parent }

        var paths: [Int32: String] = [:]
        var groups: [String: EnergyEntry] = [:]
        for reading in readings where reading.pid != sampler && reading.score > 0 {
            var pid = reading.pid
            var visited = Set<Int32>()
            var appPath: String?
            while pid > 1 && visited.insert(pid).inserted {
                let path = paths[pid] ?? pathForPID(pid)
                paths[pid] = path
                if let boundary = path.range(of: ".app/") {
                    appPath = String(path[..<path.index(before: boundary.upperBound)])
                    break
                }
                pid = parents[pid] ?? 0
            }

            let executable = paths[reading.pid] ?? ""
            let key = appPath ?? (executable.isEmpty ? reading.command : executable)
            if groups[key] != nil {
                groups[key]?.score += reading.score
                continue
            }
            var name = executable.isEmpty ? reading.command : (executable as NSString).lastPathComponent
            if let appPath {
                let bundle = Bundle(path: appPath)
                name =
                    (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? ((appPath as NSString).lastPathComponent as NSString).deletingPathExtension
            }
            groups[key] = EnergyEntry(name: name, bundlePath: appPath, score: reading.score)
        }
        return groups.values.sorted(by: higherImpact)
    }

    private static func higherImpact(_ first: EnergyEntry, _ second: EnergyEntry) -> Bool {
        if first.score != second.score { return first.score > second.score }
        return first.name.localizedStandardCompare(second.name) == .orderedAscending
    }
}
