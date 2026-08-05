import AppKit
import Foundation

enum AppLanguage: String, Codable, CaseIterable {
    case chinese
    case english

    var displayName: String { self == .chinese ? "中文" : "English" }
}

enum ThemeMode: String, Codable, CaseIterable {
    case system
    case light
    case dark

    var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

struct AppSettings: Codable, Equatable {
    var workMinutes = 20
    var restSeconds = 20
    var remindersEnabled = true
    var soundEnabled = true
    var soundPath = ""
    var statisticsEnabled = true
    var leaveDetectionEnabled = false
    var idleThresholdSeconds = 120
    var launchAtLogin = false

    var skipWhenFullscreen = true
    var processSkipEnabled = false
    var processAllowlist: [String] = []
    var disableSkip = false
    var askBeforeRest = true
    var autoStartRest = true
    var promptTimeoutSeconds = 20
    var clickThroughOverlay = false

    var preAlertEnabled = false
    var preAlertSeconds = 20
    var preAlertSound = true
    var preAlertTitle = "Project Eye"
    var preAlertMessage = "即将休息，请将视线移向至少 6 米外。"

    var themeMode = ThemeMode.system
    var autoDarkMode = false
    var darkStartHour = 18
    var darkEndHour = 6
    var accentHex = "#4F6BED"
    var overlayOpacity = 0.96
    var overlayTitle = "该让眼睛休息一下了 😎"
    var overlayMessage = "请眺望至少 6 米外的地方"
    var reminderAction: String?
    var consecutiveSkipThreshold: Int?
    var showReminderFeedback: Bool?
    var overlayTextSize = 34.0
    var animationsEnabled = true
    var language = AppLanguage.chinese

    var tomatoEnabled = false
    var tomatoWorkMinutes = 25
    var tomatoShortRestMinutes = 5
    var tomatoLongRestMinutes = 30
    var tomatoInteractive = false
    var tomatoStartSound = true
    var tomatoEndSound = true

    var pauseShortcut = "⌥⌘P"
    var restShortcut = "⌥⌘R"
    var tomatoShortcut = "⌥⌘T"

    static let defaults = AppSettings()

    var resolvedReminderAction: String {
        let value = reminderAction?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? "眺望远处固定目标，慢慢眨 10 次眼" : value
    }

    var resolvedConsecutiveSkipThreshold: Int {
        consecutiveSkipThreshold ?? 2
    }

    var resolvedShowReminderFeedback: Bool {
        showReminderFeedback ?? true
    }

    mutating func sanitize() {
        workMinutes = workMinutes.clamped(to: 1...240)
        restSeconds = restSeconds.clamped(to: 1...3600)
        idleThresholdSeconds = idleThresholdSeconds.clamped(to: 30...3600)
        promptTimeoutSeconds = promptTimeoutSeconds.clamped(to: 5...300)
        preAlertSeconds = preAlertSeconds.clamped(to: 5...300)
        darkStartHour = darkStartHour.clamped(to: 0...23)
        darkEndHour = darkEndHour.clamped(to: 0...23)
        overlayOpacity = overlayOpacity.clamped(to: 0.25...1)
        overlayTextSize = overlayTextSize.clamped(to: 18...72)
        tomatoWorkMinutes = tomatoWorkMinutes.clamped(to: 1...180)
        tomatoShortRestMinutes = tomatoShortRestMinutes.clamped(to: 1...60)
        tomatoLongRestMinutes = tomatoLongRestMinutes.clamped(to: 1...120)
        if let reminderAction, reminderAction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.reminderAction = nil
        }
        if let consecutiveSkipThreshold {
            self.consecutiveSkipThreshold = consecutiveSkipThreshold.clamped(to: 0...10)
        }
        processAllowlist = processAllowlist
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

final class SettingsStore {
    private(set) var settings: AppSettings
    private let fileURL: URL

    init(baseDirectory: URL? = nil) {
        let root = baseDirectory ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!.appendingPathComponent("ProjectEye", isDirectory: true)
        fileURL = root.appendingPathComponent("settings.json")
        try? FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        if
            let data = try? Data(contentsOf: fileURL),
            var decoded = try? JSONDecoder().decode(AppSettings.self, from: data)
        {
            decoded.sanitize()
            settings = decoded
        } else {
            settings = .defaults
        }
    }

    func save(_ newValue: AppSettings) throws {
        var value = newValue
        value.sanitize()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: fileURL, options: .atomic)
        settings = value
    }
}

struct DailyStatistics: Codable, Equatable {
    var date: String
    var workingSeconds = 0
    var restingSeconds = 0
    var skipCount = 0
    var completedBreaks = 0
    var tomatoCount = 0
    var tomatoRestartCount = 0
    var eyeTestScores: [Double] = []
}

final class StatisticsStore {
    private var records: [DailyStatistics] = []
    private let fileURL: URL
    private let calendar = Calendar.current

    init(baseDirectory: URL? = nil) {
        let root = baseDirectory ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!.appendingPathComponent("ProjectEye", isDirectory: true)
        fileURL = root.appendingPathComponent("statistics.json")
        try? FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        if
            let data = try? Data(contentsOf: fileURL),
            let decoded = try? JSONDecoder().decode([DailyStatistics].self, from: data)
        {
            records = decoded
        }
    }

    var allRecords: [DailyStatistics] {
        records.sorted { $0.date > $1.date }
    }

    var lastSevenDays: [DailyStatistics] {
        Array(allRecords.prefix(7))
    }

    func todayRecord() -> DailyStatistics {
        let key = Self.dateFormatter.string(from: Date())
        if let record = records.first(where: { $0.date == key }) {
            return record
        }
        return DailyStatistics(date: key)
    }

    func addWorking(seconds: Int) { updateToday { $0.workingSeconds += seconds } }
    func addResting(seconds: Int) { updateToday { $0.restingSeconds += seconds } }
    func addSkip() { updateToday { $0.skipCount += 1 } }
    func addCompletedBreak() { updateToday { $0.completedBreaks += 1 } }
    func addTomato() { updateToday { $0.tomatoCount += 1 } }
    func addTomatoRestart() { updateToday { $0.tomatoRestartCount += 1 } }
    func addEyeScore(_ score: Double) { updateToday { $0.eyeTestScores.append(score) } }

    func exportCSV(to url: URL) throws {
        var csv = "date,working_minutes,resting_minutes,skips,breaks,tomatoes,tomato_restarts,eye_score\n"
        for item in allRecords {
            let eyeAverage = item.eyeTestScores.isEmpty
                ? ""
                : String(format: "%.1f", item.eyeTestScores.reduce(0, +) / Double(item.eyeTestScores.count))
            csv += [
                item.date,
                String(format: "%.1f", Double(item.workingSeconds) / 60),
                String(format: "%.1f", Double(item.restingSeconds) / 60),
                "\(item.skipCount)",
                "\(item.completedBreaks)",
                "\(item.tomatoCount)",
                "\(item.tomatoRestartCount)",
                eyeAverage
            ].joined(separator: ",") + "\n"
        }
        try csv.write(to: url, atomically: true, encoding: .utf8)
    }

    private func updateToday(_ body: (inout DailyStatistics) -> Void) {
        let key = Self.dateFormatter.string(from: Date())
        if let index = records.firstIndex(where: { $0.date == key }) {
            body(&records[index])
        } else {
            var item = DailyStatistics(date: key)
            body(&item)
            records.append(item)
        }
        save()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(records) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

extension NSColor {
    convenience init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let rgb = Int(value, radix: 16) else { return nil }
        self.init(
            red: CGFloat((rgb >> 16) & 0xff) / 255,
            green: CGFloat((rgb >> 8) & 0xff) / 255,
            blue: CGFloat(rgb & 0xff) / 255,
            alpha: 1
        )
    }
}
