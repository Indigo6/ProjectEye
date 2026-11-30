import AppKit
import Foundation

private enum TimerPhase {
    case standardWork
    case waitingForRest
    case resting
    case restFinished
    case tomatoWork
    case tomatoRest
}

final class ProjectEyeApp: NSObject, NSApplicationDelegate {
    private let settingsStore = SettingsStore()
    private let statisticsStore = StatisticsStore()
    private let workHistory = WorkHistoryStore()
    private let soundService = AppSoundService()
    private let notificationService = NotificationService()
    private let shortcutMonitor = ShortcutMonitor()

    private var statusItem: NSStatusItem!
    private var statusLabel: NSMenuItem!
    private var pauseItem: NSMenuItem!
    private var tomatoItem: NSMenuItem!
    private var tickTimer: Timer?
    private var breakWindows: [BreakWindowController] = []
    private var mainWindow: MainWindowController?
    private var preferencesWindow: PreferencesWindowController?
    private var statisticsWindow: StatisticsWindowController?
    private var eyeTestWindow: EyeTestWindowController?
    private var previewWindow: BreakWindowController?

    private var phase = TimerPhase.standardWork
    private var remaining = 0
    private var isPaused = false
    private var wasAway = false
    private var pauseUntil: Date?
    private var preAlertSent = false
    private var tomatoWorkCount = 0
    private var consecutiveSkips = 0
    private var shouldCountCurrentRest = true
    private var snoozedMinutes = 0

    private var settings: AppSettings { settingsStore.settings }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--self-test") {
            runSelfTest()
            exit(0)
        }

        NSApp.setActivationPolicy(.regular)
        notificationService.requestAuthorization()
        configureStatusItem()
        configureShortcuts()
        applyAppearance()
        configureMainWindow()
        resetCurrentMode(countRestart: false)
        workHistory.endUnconfirmed()
        tickTimer = Timer.scheduledTimer(
            timeInterval: 1,
            target: self,
            selector: #selector(tick),
            userInfo: nil,
            repeats: true
        )
        RunLoop.main.add(tickTimer!, forMode: .common)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        updateStatus()
        showMainWindow()
        runUISmokeTestIfRequested()
    }

    func applicationWillTerminate(_ notification: Notification) {
        workHistory.beginUnconfirmed()
        workHistory.save()
        tickTimer?.invalidate()
        shortcutMonitor.stop()
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        showMainWindow()
        return true
    }

    private func configureMainWindow() {
        mainWindow = MainWindowController(
            togglePause: { [weak self] in self?.togglePause() },
            restNow: { [weak self] in self?.showBreakPrompt() },
            showStatistics: { [weak self] in self?.showStatistics() },
            showPreferences: { [weak self] in self?.showPreferences() }
        )
        mainWindow?.window?.center()
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "😎"
        statusItem.button?.toolTip = "Project Eye"

        let menu = NSMenu()
        menu.addItem(menuItem("打开主窗口", #selector(showMainWindow), key: "o"))
        menu.addItem(.separator())
        statusLabel = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusLabel.isEnabled = false
        menu.addItem(statusLabel)
        menu.addItem(.separator())

        pauseItem = menuItem("暂停/继续", #selector(togglePause), key: "p")
        menu.addItem(pauseItem)
        menu.addItem(menuItem("暂停 15 分钟", #selector(pauseFifteenMinutes)))
        menu.addItem(menuItem("暂停 30 分钟", #selector(pauseThirtyMinutes)))
        menu.addItem(menuItem("暂停 1 小时", #selector(pauseOneHour)))
        menu.addItem(menuItem("暂停 2 小时", #selector(pauseTwoHours)))
        menu.addItem(menuItem("我刚休息过，重新计时", #selector(markRestNow)))
        menu.addItem(menuItem("立即休息", #selector(showBreakPrompt), key: "r"))

        tomatoItem = menuItem("切换番茄时钟", #selector(toggleTomatoMode), key: "t")
        menu.addItem(tomatoItem)
        menu.addItem(.separator())
        menu.addItem(menuItem("数据统计…", #selector(showStatistics)))
        menu.addItem(menuItem("简易视力测试…", #selector(showEyeTest)))
        menu.addItem(menuItem("偏好设置…", #selector(showPreferences), key: ","))
        menu.addItem(menuItem("检查更新…", #selector(checkForUpdates)))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(
            title: "退出 Project Eye",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))
        statusItem.menu = menu
    }

    @objc private func showMainWindow() {
        mainWindow?.showWindow(nil)
        mainWindow?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func runUISmokeTestIfRequested() {
        let environment = ProcessInfo.processInfo.environment
        guard environment["PROJECT_EYE_UI_TEST"] == "1" else {
            return
        }
        let resultPath = environment["PROJECT_EYE_UI_TEST_RESULT"]

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard self?.mainWindow?.window?.isVisible == true else {
                if let resultPath {
                    try? "not-visible\n".write(toFile: resultPath, atomically: true, encoding: .utf8)
                }
                fputs("Project Eye main window is not visible\n", stderr)
                exit(1)
            }
            guard let self else { exit(1) }
            for testPhase in [TimerPhase.waitingForRest, .resting, .restFinished] {
                self.phase = testPhase
                self.pause(for: 900)
                self.pauseUntil = Date().addingTimeInterval(-1)
                self.handleScheduledResume()
                guard self.breakWindows.count == NSScreen.screens.count,
                      !self.breakWindows.isEmpty else {
                    fputs("Project Eye failed to restore break windows after pause\n", stderr)
                    exit(1)
                }
                self.closeBreakWindows()
            }
            self.beginRest()
            guard self.remaining == self.recommendedRestSeconds else {
                fputs("Project Eye rest countdown did not match suggested duration\n", stderr)
                exit(1)
            }
            if let resultPath {
                try? "visible\n".write(toFile: resultPath, atomically: true, encoding: .utf8)
            }
            print("Project Eye main window is visible")
            exit(0)
        }
    }

    private func menuItem(
        _ title: String,
        _ action: Selector,
        key: String = ""
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func configureShortcuts() {
        shortcutMonitor.onPause = { [weak self] in self?.togglePause() }
        shortcutMonitor.onRest = { [weak self] in self?.showBreakPrompt() }
        shortcutMonitor.onTomato = { [weak self] in self?.toggleTomatoMode() }
        shortcutMonitor.start()
    }

    @objc private func tick() {
        workHistory.checkpoint()
        handleScheduledResume()
        handleAwayState()
        if isPaused || wasAway || !settings.remindersEnabled {
            workHistory.beginUnconfirmed()
        } else {
            workHistory.endUnconfirmed()
        }
        guard !isPaused, !wasAway, settings.remindersEnabled else {
            updateStatus()
            return
        }

        switch phase {
        case .standardWork:
            workHistory.tickWork()
            if settings.statisticsEnabled { statisticsStore.addWorking(seconds: 1) }
            sendPreAlertIfNeeded()
            remaining -= 1
            if remaining <= 0 { handleStandardWorkFinished() }
        case .waitingForRest:
            remaining -= 1
            if remaining <= 0, settings.autoStartRest { beginRest(automatic: true) }
        case .resting:
            if settings.statisticsEnabled { statisticsStore.addResting(seconds: 1) }
            remaining -= 1
            updateBreakWindows()
            if remaining <= 0 { finishStandardRest() }
        case .restFinished:
            break
        case .tomatoWork:
            workHistory.tickWork()
            if settings.statisticsEnabled { statisticsStore.addWorking(seconds: 1) }
            remaining -= 1
            if remaining <= 0 { finishTomatoWork() }
        case .tomatoRest:
            if settings.statisticsEnabled { statisticsStore.addResting(seconds: 1) }
            remaining -= 1
            if remaining <= 0 { finishTomatoRest() }
        }
        updateStatus()
    }

    private func handleScheduledResume() {
        if let pauseUntil, Date() >= pauseUntil {
            self.pauseUntil = nil
            isPaused = false
            restoreBreakWindowsIfNeeded()
        }
    }

    private func handleAwayState() {
        guard settings.leaveDetectionEnabled else {
            wasAway = false
            return
        }
        let away = SystemActivity.idleSeconds >= Double(settings.idleThresholdSeconds)
        if away != wasAway {
            wasAway = away
            if away {
                shouldCountCurrentRest = false
                closeBreakWindows()
            } else {
                guard !isPaused else { return }
                switch phase {
                case .resting, .restFinished:
                    if breakWindows.isEmpty {
                        breakWindows = NSScreen.screens.map { makeBreakWindow(screen: $0) }
                        breakWindows.forEach { $0.present(animated: settings.animationsEnabled) }
                        breakWindows.forEach { $0.window?.orderFrontRegardless() }
                        breakWindows.first?.window?.makeKeyAndOrderFront(nil)
                    }
                    updateBreakWindows()
                default:
                    resetCurrentMode(countRestart: false)
                }
            }
        }
    }

    private func sendPreAlertIfNeeded() {
        guard
            settings.preAlertEnabled,
            !preAlertSent,
            remaining <= settings.preAlertSeconds
        else { return }
        preAlertSent = true
        notificationService.notify(
            title: settings.preAlertTitle,
            body: settings.preAlertMessage.replacingOccurrences(
                of: "{t}",
                with: "\(remaining)"
            ),
            sound: settings.preAlertSound
        )
    }

    private func handleStandardWorkFinished() {
        if settings.skipWhenFullscreen, SystemActivity.isFrontmostApplicationFullscreen() {
            recordAutomaticSkip(reason: "全屏应用")
            return
        }
        if
            settings.processSkipEnabled,
            SystemActivity.isAllowlistedProcessRunning(settings.processAllowlist)
        {
            recordAutomaticSkip(reason: "白名单进程")
            return
        }
        showBreakPrompt()
    }

    private func recordAutomaticSkip(reason: String) {
        if settings.statisticsEnabled { statisticsStore.addSkip() }
        notificationService.notify(
            title: "Project Eye 已跳过本次提醒",
            body: "检测到\(reason)，计时已重新开始。",
            sound: false
        )
        resetStandardWork()
    }

    @objc private func showBreakPrompt() {
        guard breakWindows.isEmpty else { return }
        if settings.askBeforeRest {
            shouldCountCurrentRest = false
            phase = .waitingForRest
            remaining = settings.promptTimeoutSeconds
        } else {
            shouldCountCurrentRest = userIsPresent
            consecutiveSkips = 0
            phase = .resting
            remaining = recommendedRestSeconds
        }
        breakWindows = NSScreen.screens.map { makeBreakWindow(screen: $0) }
        updateBreakWindows()
        breakWindows.forEach { $0.present(animated: settings.animationsEnabled) }
        breakWindows.forEach { $0.window?.orderFrontRegardless() }
        breakWindows.first?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func beginRest() {
        beginRest(automatic: false)
    }

    private func beginRest(automatic: Bool) {
        consecutiveSkips = 0
        snoozedMinutes = 0
        phase = .resting
        remaining = recommendedRestSeconds
        shouldCountCurrentRest = automatic ? userIsPresent : true
        updateBreakWindows()
    }

    private func snoozeRest(minutes: Int) {
        snoozedMinutes += minutes
        closeBreakWindows()
        phase = .standardWork
        remaining = minutes * 60
        preAlertSent = true
        shouldCountCurrentRest = true
        updateStatus()
    }

    private func skipRest() {
        if settings.resolvedConsecutiveSkipThreshold > 0,
           consecutiveSkips + 1 >= settings.resolvedConsecutiveSkipThreshold
        {
            let today = statisticsStore.todayRecord()
            let alert = NSAlert()
            alert.messageText = "确定要连续跳过吗？"
            alert.informativeText = "今日已完成休息 \(today.completedBreaks) 次，已跳过 \(today.skipCount) 次。连续跳过可能让护眼提醒失效，仍要跳过吗？"
            alert.addButton(withTitle: "跳过")
            alert.addButton(withTitle: "取消")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        consecutiveSkips += 1
        snoozedMinutes = 0
        if settings.statisticsEnabled { statisticsStore.addSkip() }
        closeBreakWindows()
        resetStandardWork()
        updateStatus()
    }

    private func finishStandardRest() {
        if settings.confirmBeforeEndingRest {
            phase = .restFinished
            remaining = 0
            updateBreakWindows()
            updateStatus()
            return
        }
        completeStandardRest()
    }

    private func confirmRestFinished() {
        completeStandardRest()
    }

    private func completeStandardRest() {
        workHistory.confirmRest()
        closeBreakWindows()
        consecutiveSkips = 0
        if settings.statisticsEnabled, shouldCountCurrentRest, userIsPresent {
            statisticsStore.addCompletedBreak()
        }
        if settings.soundEnabled { soundService.play(path: settings.soundPath) }
        notificationService.notify(
            title: "休息完成",
            body: "做得很好，可以继续工作了。",
            sound: false
        )
        resetStandardWork()
    }

    private func resetStandardWork() {
        phase = .standardWork
        remaining = settings.workMinutes * 60
        preAlertSent = false
        shouldCountCurrentRest = true
        snoozedMinutes = 0
    }

    private func finishTomatoWork() {
        tomatoWorkCount += 1
        let longRest = tomatoWorkCount % 4 == 0
        if longRest, settings.statisticsEnabled { statisticsStore.addTomato() }
        phase = .tomatoRest
        remaining = (longRest ? settings.tomatoLongRestMinutes : settings.tomatoShortRestMinutes) * 60
        if settings.tomatoEndSound { soundService.play(path: settings.soundPath) }
        notificationService.notify(
            title: longRest ? "完成一组番茄" : "本轮工作完成",
            body: longRest
                ? "现在进行 \(settings.tomatoLongRestMinutes) 分钟长休息。"
                : "现在进行 \(settings.tomatoShortRestMinutes) 分钟短休息。"
        )
        if settings.tomatoInteractive {
            showTomatoDialog(
                title: "番茄工作完成",
                message: longRest ? "获得一个番茄，开始长休息。" : "开始短休息。"
            )
        }
    }

    private func finishTomatoRest() {
        phase = .tomatoWork
        remaining = settings.tomatoWorkMinutes * 60
        if settings.tomatoStartSound { soundService.play(path: settings.soundPath) }
        notificationService.notify(
            title: "番茄休息结束",
            body: "开始第 \(tomatoWorkCount % 4 + 1) / 4 轮工作。"
        )
    }

    private func showTomatoDialog(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "知道了")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func resetCurrentMode(countRestart: Bool) {
        closeBreakWindows()
        consecutiveSkips = 0
        isPaused = false
        pauseUntil = nil
        if settings.tomatoEnabled {
            phase = .tomatoWork
            remaining = settings.tomatoWorkMinutes * 60
            tomatoWorkCount = 0
            if countRestart, settings.statisticsEnabled {
                statisticsStore.addTomatoRestart()
            }
        } else {
            resetStandardWork()
        }
        updateStatus()
    }

    @objc private func togglePause() {
        isPaused.toggle()
        pauseUntil = nil
        if isPaused {
            workHistory.beginUnconfirmed()
        } else {
            workHistory.endUnconfirmed()
            restoreBreakWindowsIfNeeded()
        }
        updateStatus()
    }

    private func restoreBreakWindowsIfNeeded() {
        guard !isPaused, !wasAway, settings.remindersEnabled, breakWindows.isEmpty else { return }
        switch phase {
        case .waitingForRest, .resting, .restFinished:
            breakWindows = NSScreen.screens.map { makeBreakWindow(screen: $0) }
            updateBreakWindows()
            breakWindows.forEach { $0.present(animated: settings.animationsEnabled) }
            breakWindows.forEach { $0.window?.orderFrontRegardless() }
            breakWindows.first?.window?.makeKeyAndOrderFront(nil)
        default:
            break
        }
    }

    @objc private func pauseFifteenMinutes() { pause(for: 900) }
    @objc private func pauseThirtyMinutes() { pause(for: 1800) }
    @objc private func pauseOneHour() { pause(for: 3600) }
    @objc private func pauseTwoHours() { pause(for: 7200) }

    private func pause(for seconds: TimeInterval) {
        isPaused = true
        pauseUntil = Date().addingTimeInterval(seconds)
        workHistory.beginUnconfirmed()
        closeBreakWindows()
        updateStatus()
    }

    @objc private func markRestNow() {
        closeBreakWindows()
        workHistory.confirmRest()
        if isPaused || wasAway || !settings.remindersEnabled { workHistory.beginUnconfirmed() }
        if settings.tomatoEnabled {
            phase = .tomatoWork
            remaining = settings.tomatoWorkMinutes * 60
        } else {
            resetStandardWork()
        }
        updateStatus()
    }

    @objc private func toggleTomatoMode() {
        var value = settings
        value.tomatoEnabled.toggle()
        do {
            try settingsStore.save(value)
            resetCurrentMode(countRestart: value.tomatoEnabled)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func closeBreakWindows() {
        breakWindows.forEach { $0.close() }
        breakWindows.removeAll()
    }

    private func makeBreakWindow(screen: NSScreen) -> BreakWindowController {
        let today = statisticsStore.todayRecord()
        return BreakWindowController(
            screen: screen,
            settings: settings,
            todayCompletedBreaks: today.completedBreaks,
            todaySkipCount: today.skipCount,
            workSummary: workSummary,
            beginRest: { [weak self] in self?.beginRest() },
            snoozeRest: { [weak self] minutes in self?.snoozeRest(minutes: minutes) },
            skipRest: { [weak self] in self?.skipRest() },
            confirmRestFinished: { [weak self] in self?.confirmRestFinished() }
        )
    }

    @objc private func screenParametersDidChange() {
        guard !breakWindows.isEmpty else { return }
        // NSScreen instances and frames can both change when a display is attached.
        // Rebuild the set so every current screen gets a fresh overlay window.
        breakWindows.forEach { $0.close() }
        breakWindows = NSScreen.screens.map { makeBreakWindow(screen: $0) }
        breakWindows.forEach { $0.present(animated: false) }
        breakWindows.forEach { $0.refreshFrame() }
        updateBreakWindows()
    }

    private func updateBreakWindows() {
        let today = statisticsStore.todayRecord()
        breakWindows.forEach {
            $0.updateProgress(
                completedBreaks: today.completedBreaks,
                skipCount: today.skipCount
            )
            $0.updateSnoozeStatus(minutes: snoozedMinutes)
            $0.updateWorkSummary(workSummary)
        }
        if phase == .restFinished {
            breakWindows.forEach { $0.showRestFinished() }
        } else {
            breakWindows.forEach { $0.countdownLabel.stringValue = countdownText }
        }
    }

    private var userIsPresent: Bool {
        SystemActivity.idleSeconds < Double(settings.idleThresholdSeconds)
    }

    private var recommendedRestSeconds: Int {
        WorkHistoryStore.restSeconds(for: workHistory.knownSeconds, minimum: settings.restSeconds)
    }

    private var workSummary: String {
        let known = workHistory.knownSeconds / 60
        let unknown = workHistory.unconfirmedSeconds / 60
        let last = workHistory.lastConfirmedRest.map {
            DateFormatter.localizedString(from: $0, dateStyle: .short, timeStyle: .short)
        } ?? "尚无记录"
        return "上次休息：\(last)；已记录工作 \(known / 60) 小时 \(known % 60) 分钟；未确认 \(unknown / 60) 小时 \(unknown % 60) 分钟；本次建议休息 \(recommendedRestSeconds) 秒"
    }

    private var countdownText: String {
        let seconds = phase == .waitingForRest ? recommendedRestSeconds : remaining
        return format(seconds: seconds)
    }

    private func updateStatus() {
        guard statusLabel != nil else { return }
        let icon: String
        if wasAway {
            statusLabel.title = "检测到离开，计时已暂停"
            icon = "😴"
        } else if isPaused {
            if let pauseUntil {
                statusLabel.title = "暂停至 \(DateFormatter.localizedString(from: pauseUntil, dateStyle: .none, timeStyle: .short))"
            } else {
                statusLabel.title = "计时已暂停"
            }
            icon = "😴"
        } else if !settings.remindersEnabled {
            statusLabel.title = "护眼提醒已关闭"
            icon = "😵‍💫"
        } else {
            switch phase {
            case .standardWork:
                statusLabel.title = "距离休息：\(format(seconds: remaining))"
                icon = "😎"
            case .waitingForRest:
                statusLabel.title = "等待开始休息：\(countdownText)"
                icon = "👀"
            case .resting:
                statusLabel.title = "休息中：\(format(seconds: remaining))"
                icon = "🌿"
            case .restFinished:
                statusLabel.title = "休息完成，等待确认"
                icon = "✅"
            case .tomatoWork:
                statusLabel.title = "番茄工作 \(tomatoWorkCount % 4 + 1)/4：\(format(seconds: remaining))"
                icon = "🍅"
            case .tomatoRest:
                statusLabel.title = "番茄休息：\(format(seconds: remaining))"
                icon = "🌱"
            }
        }
        statusItem.button?.title = icon
        pauseItem.title = isPaused ? "继续计时" : "暂停计时"
        tomatoItem.state = settings.tomatoEnabled ? .on : .off
        mainWindow?.update(
            status: statusLabel.title,
            countdown: countdownText,
            paused: isPaused || wasAway || !settings.remindersEnabled,
            tomato: settings.tomatoEnabled
        )
    }

    private func format(seconds: Int) -> String {
        let safe = max(0, seconds)
        if safe >= 3600 {
            return String(format: "%02d:%02d:%02d", safe / 3600, (safe % 3600) / 60, safe % 60)
        }
        return String(format: "%02d:%02d", safe / 60, safe % 60)
    }

    @objc private func showPreferences() {
        let controller = PreferencesWindowController(settings: settings)
        controller.onSave = { [weak self] value in self?.saveSettings(value) }
        controller.onPreview = { [weak self] value in self?.preview(settings: value) }
        preferencesWindow = controller
        controller.showWindow(nil)
        controller.window?.center()
        NSApp.activate(ignoringOtherApps: true)
    }

    private func saveSettings(_ value: AppSettings) {
        do {
            let loginChanged = value.launchAtLogin != settings.launchAtLogin
            try settingsStore.save(value)
            if loginChanged {
                do { try LoginItemService.setEnabled(value.launchAtLogin) }
                catch {
                    let alert = NSAlert(error: error)
                    alert.informativeText = "登录启动设置失败，可在“系统设置 → 通用 → 登录项”中检查权限。"
                    alert.runModal()
                }
            }
            applyAppearance()
            resetCurrentMode(countRestart: value.tomatoEnabled)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func preview(settings: AppSettings) {
        previewWindow?.close()
        guard let screen = NSScreen.main else { return }
        let today = statisticsStore.todayRecord()
        let controller = BreakWindowController(
            screen: screen,
            settings: settings,
            todayCompletedBreaks: today.completedBreaks,
            todaySkipCount: today.skipCount,
            workSummary: workSummary,
            beginRest: { [weak self] in self?.closePreview() },
            snoozeRest: { [weak self] _ in self?.closePreview() },
            skipRest: { [weak self] in self?.closePreview() },
            confirmRestFinished: { [weak self] in self?.closePreview() }
        )
        controller.countdownLabel.stringValue = format(seconds: recommendedRestSeconds)
        previewWindow = controller
        controller.present(animated: settings.animationsEnabled)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func closePreview() {
        previewWindow?.close()
        previewWindow = nil
    }

    private func applyAppearance() {
        let mode: ThemeMode
        if settings.autoDarkMode {
            let hour = Calendar.current.component(.hour, from: Date())
            let start = settings.darkStartHour
            let end = settings.darkEndHour
            let isDark = start > end ? (hour >= start || hour < end) : (hour >= start && hour < end)
            mode = isDark ? .dark : .light
        } else {
            mode = settings.themeMode
        }
        switch mode {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    @objc private func showStatistics() {
        let controller = StatisticsWindowController(store: statisticsStore)
        statisticsWindow = controller
        controller.showWindow(nil)
        controller.window?.center()
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func showEyeTest() {
        let controller = EyeTestWindowController()
        controller.onFinish = { [weak self] score in
            if self?.settings.statisticsEnabled == true {
                self?.statisticsStore.addEyeScore(score)
            }
        }
        eyeTestWindow = controller
        controller.showWindow(nil)
        controller.window?.center()
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func checkForUpdates() {
        UpdateService.check { result in
            let alert = NSAlert()
            switch result {
            case .success(.none):
                alert.messageText = "已是最新版本"
                alert.informativeText = "当前没有可用更新。"
                alert.addButton(withTitle: "好")
            case let .success(.some(release)):
                alert.messageText = "发现新版本 \(release.tagName)"
                alert.informativeText = "将在浏览器中打开下载页面。"
                alert.addButton(withTitle: "打开")
                alert.addButton(withTitle: "取消")
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(release.htmlURL)
                }
                return
            case let .failure(error):
                alert.messageText = "检查更新失败"
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "好")
            }
            alert.runModal()
        }
    }

    private func runSelfTest() {
        let temporary = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProjectEye-self-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temporary) }
        do {
            var value = AppSettings.defaults
            value.workMinutes = -1
            value.restSeconds = 99999
            value.reminderText = "   "
            value.consecutiveSkipThreshold = 99
            value.sanitize()
            guard
                value.workMinutes == 1,
                value.restSeconds == 3600,
                value.reminderText == AppSettings.defaultReminderText,
                value.consecutiveSkipThreshold == 10
            else {
                throw SelfTestError.failed("settings sanitizer")
            }
            let testStore = SettingsStore(baseDirectory: temporary)
            try testStore.save(value)
            let reloaded = SettingsStore(baseDirectory: temporary)
            guard reloaded.settings == value else {
                throw SelfTestError.failed("settings round trip")
            }
            let legacyDirectory = FileManager.default.temporaryDirectory
                .appendingPathComponent("ProjectEye-self-test-legacy-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: legacyDirectory) }
            try FileManager.default.createDirectory(at: legacyDirectory, withIntermediateDirectories: true)
            let legacySettings = """
            {"workMinutes": 25, "restSeconds": 30, "reminderAction": "自定义休息动作", "overlayTitle": "该让眼睛休息一下了 😎", "overlayMessage": "请眺望至少 6 米外的地方"}
            """.data(using: .utf8)!
            try legacySettings.write(to: legacyDirectory.appendingPathComponent("settings.json"))
            let legacyStore = SettingsStore(baseDirectory: legacyDirectory)
            guard
                legacyStore.settings.workMinutes == 25,
                legacyStore.settings.restSeconds == 30,
                legacyStore.settings.resolvedReminderText == "自定义休息动作"
            else {
                throw SelfTestError.failed("legacy reminder migration")
            }
            let legacyDefaultSettings = """
            {"restSeconds": 45, "overlayTitle": "该让眼睛休息一下了 😎", "overlayMessage": "请眺望至少 6 米外的地方"}
            """.data(using: .utf8)!
            try legacyDefaultSettings.write(to: legacyDirectory.appendingPathComponent("settings.json"))
            let legacyDefaultStore = SettingsStore(baseDirectory: legacyDirectory)
            guard
                legacyDefaultStore.settings.restSeconds == 45,
                legacyDefaultStore.settings.resolvedReminderText == AppSettings.defaultReminderText
            else {
                throw SelfTestError.failed("legacy default reminder migration")
            }
            for (work, expected) in [(0, 20), (1200, 60), (1800, 90), (2700, 135), (3600, 180), (1801, 91)] {
                guard WorkHistoryStore.restSeconds(for: work, minimum: 20) == expected else {
                    throw SelfTestError.failed("proportional rest duration")
                }
            }
            guard WorkHistoryStore.restSeconds(for: 60, minimum: 90) == 90 else {
                throw SelfTestError.failed("minimum rest duration")
            }
            let statistics = StatisticsStore(baseDirectory: temporary)
            let history = WorkHistoryStore(baseDirectory: temporary)
            history.tickWork()
            history.beginUnconfirmed()
            history.endUnconfirmed()
            let historyReloaded = WorkHistoryStore(baseDirectory: temporary)
            guard historyReloaded.knownSeconds == 1 else {
                throw SelfTestError.failed("work history round trip")
            }
            historyReloaded.confirmRest()
            guard historyReloaded.knownSeconds == 0,
                  historyReloaded.unconfirmedSeconds == 0,
                  historyReloaded.lastConfirmedRest != nil else {
                throw SelfTestError.failed("work history rest reset")
            }
            let crashState = WorkHistoryState(knownSeconds: 120,
                lastCheckpoint: Date().addingTimeInterval(-3600))
            try JSONEncoder().encode(crashState).write(to: temporary.appendingPathComponent("work-history.json"))
            let recovered = WorkHistoryStore(baseDirectory: temporary)
            recovered.endUnconfirmed()
            guard recovered.knownSeconds == 120, recovered.unconfirmedSeconds >= 3600 else {
                throw SelfTestError.failed("unclean exit gap recovery")
            }
            statistics.addWorking(seconds: 60)
            statistics.addResting(seconds: 20)
            statistics.addSkip()
            statistics.addCompletedBreak()
            guard
                let today = statistics.allRecords.first,
                today.workingSeconds == 60,
                today.restingSeconds == 20,
                today.skipCount == 1,
                today.completedBreaks == 1,
                statistics.todayRecord().completedBreaks == 1
            else {
                throw SelfTestError.failed("statistics persistence")
            }
            statistics.clearAll()
            guard
                statistics.allRecords.isEmpty,
                statistics.todayRecord().workingSeconds == 0,
                statistics.todayRecord().completedBreaks == 0
            else {
                throw SelfTestError.failed("statistics clear")
            }
            print("ProjectEye self-test passed")
        } catch {
            fputs("ProjectEye self-test failed: \(error)\n", stderr)
            exit(1)
        }
    }
}

private enum SelfTestError: Error {
    case failed(String)
}

@main
private enum ProjectEyeMain {
    static func main() {
        let application = NSApplication.shared
        let delegate = ProjectEyeApp()
        application.delegate = delegate
        application.run()
        _ = delegate
    }
}
