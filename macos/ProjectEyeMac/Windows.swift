import AppKit

final class ActionButton: NSButton {
    var handler: (() -> Void)?

    convenience init(title: String, handler: @escaping () -> Void) {
        self.init(title: title, target: nil, action: #selector(performAction))
        self.handler = handler
        target = self
    }

    @objc private func performAction() { handler?() }
}

final class MainWindowController: NSWindowController {
    private let stateLabel = NSTextField(labelWithString: "准备中…")
    private let countdownLabel = NSTextField(labelWithString: "20:00")
    private let modeLabel = NSTextField(labelWithString: "20-20-20 护眼模式")

    init(
        togglePause: @escaping () -> Void,
        restNow: @escaping () -> Void,
        showStatistics: @escaping () -> Void,
        showPreferences: @escaping () -> Void
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Project Eye"
        window.minSize = NSSize(width: 480, height: 360)
        window.isReleasedWhenClosed = false
        super.init(window: window)

        let icon = NSTextField(labelWithString: "😎")
        icon.font = .systemFont(ofSize: 58)
        icon.alignment = .center

        let title = NSTextField(labelWithString: "Project Eye")
        title.font = .systemFont(ofSize: 28, weight: .semibold)
        title.alignment = .center

        modeLabel.font = .systemFont(ofSize: 15, weight: .medium)
        modeLabel.textColor = .secondaryLabelColor
        modeLabel.alignment = .center

        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 68, weight: .light)
        countdownLabel.textColor = .controlAccentColor
        countdownLabel.alignment = .center

        stateLabel.font = .systemFont(ofSize: 14)
        stateLabel.textColor = .secondaryLabelColor
        stateLabel.alignment = .center

        let actions = NSStackView(views: [
            ActionButton(title: "暂停/继续", handler: togglePause),
            ActionButton(title: "立即休息", handler: restNow),
            ActionButton(title: "数据统计", handler: showStatistics),
            ActionButton(title: "设置", handler: showPreferences)
        ])
        actions.orientation = .horizontal
        actions.alignment = .centerY
        actions.spacing = 12

        let hint = NSTextField(
            wrappingLabelWithString: "应用关闭窗口后仍会在菜单栏运行。再次点击 Dock 图标或菜单栏中的“打开主窗口”即可恢复。"
        )
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .tertiaryLabelColor
        hint.alignment = .center
        hint.maximumNumberOfLines = 2

        let stack = NSStackView(views: [
            icon, title, modeLabel, countdownLabel, stateLabel, actions, hint
        ])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 26, left: 30, bottom: 24, right: 30)
        window.contentView = stack
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(status: String, countdown: String, paused: Bool, tomato: Bool) {
        stateLabel.stringValue = status
        countdownLabel.stringValue = countdown
        modeLabel.stringValue = tomato ? "番茄时钟模式" : "20-20-20 护眼模式"
        countdownLabel.textColor = paused ? .secondaryLabelColor : .controlAccentColor
    }
}

final class BreakWindowController: NSWindowController {
    let countdownLabel = NSTextField(labelWithString: "")
    let screen: NSScreen
    private let settings: AppSettings
    private let restFinishedTitle: NSTextField
    private let restFinishedButton: ActionButton
    private let feedbackLabel: NSTextField
    private let workSummaryLabel: NSTextField
    private let snoozeStatusLabel: NSTextField
    private let confirmRestFinished: () -> Void

    init(
        screen: NSScreen,
        settings: AppSettings,
        todayCompletedBreaks: Int,
        todaySkipCount: Int,
        workSummary: String,
        beginRest: @escaping () -> Void,
        snoozeRest: @escaping (Int) -> Void,
        skipRest: @escaping () -> Void,
        confirmRestFinished: @escaping () -> Void
    ) {
        self.screen = screen
        self.settings = settings
        self.confirmRestFinished = confirmRestFinished
        let finishedTitle = NSTextField(labelWithString: "休息完成")
        let finishedButton = ActionButton(title: "休息完成，开始下一轮", handler: {})
        let feedback = NSTextField(labelWithString: "")
        let workLabel = NSTextField(labelWithString: workSummary)
        let snoozeStatus = NSTextField(labelWithString: "")
        restFinishedTitle = finishedTitle
        restFinishedButton = finishedButton
        feedbackLabel = feedback
        workSummaryLabel = workLabel
        snoozeStatusLabel = snoozeStatus
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.level = .screenSaver
        window.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(
            settings.overlayOpacity
        )
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isOpaque = false
        window.ignoresMouseEvents = settings.clickThroughOverlay && !settings.askBeforeRest

        let content = NSView(frame: screen.frame)
        content.autoresizingMask = [.width, .height]

        let reminder = NSTextField(wrappingLabelWithString: settings.resolvedReminderText)
        reminder.font = .systemFont(ofSize: CGFloat(min(settings.overlayTextSize, 26)), weight: .semibold)
        reminder.textColor = .labelColor
        reminder.alignment = .center
        reminder.maximumNumberOfLines = 4
        reminder.lineBreakMode = .byWordWrapping

        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 76, weight: .light)
        countdownLabel.textColor = NSColor(hex: settings.accentHex) ?? .controlAccentColor
        countdownLabel.alignment = .center

        feedback.font = .systemFont(ofSize: 20, weight: .semibold)
        feedback.textColor = .labelColor
        feedback.alignment = .center
        feedback.maximumNumberOfLines = 2
        feedback.lineBreakMode = .byWordWrapping
        if settings.resolvedShowReminderFeedback {
            feedback.stringValue = "今日已完成 \(todayCompletedBreaks) 次休息，已跳过 \(todaySkipCount) 次"
        }

        var views: [NSView] = [reminder, countdownLabel]
        workLabel.font = .systemFont(ofSize: 16)
        workLabel.textColor = .secondaryLabelColor
        workLabel.alignment = .center
        views.append(workLabel)
        if settings.resolvedShowReminderFeedback {
            views.append(feedback)
        }
        if settings.askBeforeRest {
            let restButton = ActionButton(title: "开始休息", handler: beginRest)
            restButton.bezelStyle = .rounded
            restButton.keyEquivalent = "\r"
            var buttons: [NSView] = [restButton]
            for minutes in [1, 5, 15, 30] {
                let button = ActionButton(title: "\(minutes)分钟后", handler: { snoozeRest(minutes) })
                button.bezelStyle = .rounded
                buttons.append(button)
            }
            if !settings.disableSkip {
                let skipButton = ActionButton(title: "跳过", handler: skipRest)
                skipButton.bezelStyle = .rounded
                skipButton.keyEquivalent = "\u{1b}"
                buttons.append(skipButton)
            }
            let row = NSStackView(views: buttons)
            row.orientation = .horizontal
            row.spacing = 10
            views.append(row)
            snoozeStatus.font = .systemFont(ofSize: 14)
            snoozeStatus.textColor = .secondaryLabelColor
            snoozeStatus.alignment = .center
            snoozeStatus.isHidden = true
            views.append(snoozeStatus)
        }
        views.append(finishedTitle)
        views.append(finishedButton)

        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: content.leadingAnchor, constant: 40),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -40),
            reminder.widthAnchor.constraint(lessThanOrEqualToConstant: 760),
            feedback.widthAnchor.constraint(lessThanOrEqualToConstant: 720),
            finishedTitle.widthAnchor.constraint(lessThanOrEqualToConstant: 760),
            countdownLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 300)
        ])
        window.contentView = content
        super.init(window: window)
        restFinishedTitle.font = .systemFont(ofSize: 30, weight: .semibold)
        restFinishedTitle.textColor = .labelColor
        restFinishedTitle.alignment = .center
        restFinishedTitle.maximumNumberOfLines = 2
        restFinishedTitle.lineBreakMode = .byWordWrapping
        restFinishedTitle.isHidden = true

        restFinishedButton.bezelStyle = .rounded
        restFinishedButton.font = .systemFont(ofSize: 17, weight: .medium)
        restFinishedButton.keyEquivalent = "\r"
        restFinishedButton.isHidden = true
        restFinishedButton.handler = confirmRestFinished
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func present(animated: Bool) {
        guard let window else { return }
        window.setFrame(screen.frame, display: true)
        if animated {
            window.alphaValue = 0
            showWindow(nil)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.3
                window.animator().alphaValue = 1
            }
        } else {
            showWindow(nil)
        }
        window.orderFrontRegardless()
    }

    func refreshFrame() {
        guard let window else { return }
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
    }

    func showRestFinished() {
        countdownLabel.stringValue = "00:00"
        restFinishedTitle.isHidden = false
        restFinishedButton.isHidden = false
        window?.ignoresMouseEvents = false
        window?.makeKeyAndOrderFront(nil)
    }

    func updateProgress(completedBreaks: Int, skipCount: Int) {
        guard settings.resolvedShowReminderFeedback else { return }
        feedbackLabel.stringValue = "今日已完成 \(completedBreaks) 次休息，已跳过 \(skipCount) 次"
    }

    func updateSnoozeStatus(minutes: Int) {
        snoozeStatusLabel.stringValue = "本次已延后 \(minutes) 分钟"
        snoozeStatusLabel.isHidden = minutes == 0
    }

    func updateWorkSummary(_ summary: String) {
        workSummaryLabel.stringValue = summary
    }
}

final class PreferencesWindowController: NSWindowController {
    var onSave: ((AppSettings) -> Void)?
    var onPreview: ((AppSettings) -> Void)?
    private var settings: AppSettings

    private let workMinutes = NSTextField()
    private let restSeconds = NSTextField()
    private let reminders = NSButton(checkboxWithTitle: "启用护眼提醒", target: nil, action: nil)
    private let sound = NSButton(checkboxWithTitle: "休息结束播放声音", target: nil, action: nil)
    private let soundPath = NSTextField()
    private let statistics = NSButton(checkboxWithTitle: "记录统计数据", target: nil, action: nil)
    private let leaveDetection = NSButton(checkboxWithTitle: "离开电脑时暂停计时", target: nil, action: nil)
    private let idleThreshold = NSTextField()
    private let launchAtLogin = NSButton(checkboxWithTitle: "登录时自动启动", target: nil, action: nil)

    private let fullscreenSkip = NSButton(checkboxWithTitle: "前台应用全屏时跳过提醒", target: nil, action: nil)
    private let processSkip = NSButton(checkboxWithTitle: "启用进程白名单", target: nil, action: nil)
    private let processList = NSTextField()
    private let disableSkip = NSButton(checkboxWithTitle: "禁止跳过休息", target: nil, action: nil)
    private let showReminderFeedback = NSButton(checkboxWithTitle: "提醒中显示休息提醒和今日进度", target: nil, action: nil)
    private let reminderText = NSTextField()
    private let skipThreshold = NSTextField()
    private let skipThresholdHint = NSTextField(wrappingLabelWithString: "0 关闭确认；1 每次确认；2 从连续第 2 次起确认，最高 10")
    private let askBeforeRest = NSButton(checkboxWithTitle: "开始休息前询问", target: nil, action: nil)
    private let confirmEnd = NSButton(checkboxWithTitle: "休息结束后先确认再开始下一轮", target: nil, action: nil)
    private let autoStart = NSButton(checkboxWithTitle: "询问超时后自动开始休息", target: nil, action: nil)
    private let promptTimeout = NSTextField()
    private let clickThrough = NSButton(checkboxWithTitle: "直接休息时允许鼠标穿透", target: nil, action: nil)

    private let preAlert = NSButton(checkboxWithTitle: "启用预提醒通知", target: nil, action: nil)
    private let preAlertSeconds = NSTextField()
    private let preAlertSound = NSButton(checkboxWithTitle: "预提醒播放声音", target: nil, action: nil)
    private let preAlertTitle = NSTextField()
    private let preAlertMessage = NSTextField()

    private let theme = NSPopUpButton()
    private let autoDark = NSButton(checkboxWithTitle: "按时间自动使用深色外观", target: nil, action: nil)
    private let darkStart = NSTextField()
    private let darkEnd = NSTextField()
    private let accent = NSTextField()
    private let opacity = NSTextField()
    private let textSize = NSTextField()
    private let animations = NSButton(checkboxWithTitle: "启用淡入动画", target: nil, action: nil)
    private let language = NSPopUpButton()

    private let tomato = NSButton(checkboxWithTitle: "启用番茄时钟模式", target: nil, action: nil)
    private let tomatoWork = NSTextField()
    private let tomatoShort = NSTextField()
    private let tomatoLong = NSTextField()
    private let tomatoInteractive = NSButton(checkboxWithTitle: "阶段切换时弹出交互提示", target: nil, action: nil)
    private let tomatoStartSound = NSButton(checkboxWithTitle: "工作开始声音", target: nil, action: nil)
    private let tomatoEndSound = NSButton(checkboxWithTitle: "工作结束声音", target: nil, action: nil)

    init(settings: AppSettings) {
        self.settings = settings
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 620),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Project Eye 设置"
        window.minSize = NSSize(width: 620, height: 500)
        super.init(window: window)
        configure()
        loadValues()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func configure() {
        guard let content = window?.contentView else { return }
        let tabs = NSTabView()
        tabs.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(tabs)

        tabs.addTabViewItem(tab(title: "通用", rows: [
            row("提醒间隔（分钟）", workMinutes),
            row("休息时长（秒）", restSeconds),
            single(reminders), single(sound),
            row("自定义声音路径", soundPath),
            single(statistics), single(leaveDetection),
            row("离开判定（秒）", idleThreshold),
            single(launchAtLogin)
        ]))
        tabs.addTabViewItem(tab(title: "行为", rows: [
            single(fullscreenSkip), single(processSkip),
            row("白名单（逗号分隔）", processList),
            single(disableSkip), single(askBeforeRest), single(autoStart),
            single(confirmEnd),
            row("询问超时（秒）", promptTimeout),
            single(clickThrough),
            single(showReminderFeedback),
            row("休息提醒和动作", reminderText),
            row("连续跳过确认阈值（0–10）", skipThreshold),
            single(skipThresholdHint),
            single(preAlert),
            row("提前通知（秒）", preAlertSeconds),
            single(preAlertSound),
            row("通知标题", preAlertTitle),
            row("通知内容", preAlertMessage)
        ]))
        tabs.addTabViewItem(tab(title: "外观", rows: [
            row("主题", theme),
            single(autoDark),
            row("深色开始（0–23 时）", darkStart),
            row("深色结束（0–23 时）", darkEnd),
            row("强调色（#RRGGBB）", accent),
            row("遮罩透明度（0.25–1）", opacity),
            row("提醒字号", textSize),
            single(animations),
            row("语言", language),
            single(ActionButton(title: "预览提醒窗口") { [weak self] in
                guard let self else { return }
                self.onPreview?(self.collectValues())
            })
        ]))
        tabs.addTabViewItem(tab(title: "番茄钟", rows: [
            single(tomato),
            row("工作时间（分钟）", tomatoWork),
            row("短休息（分钟）", tomatoShort),
            row("长休息（分钟）", tomatoLong),
            single(tomatoInteractive),
            single(tomatoStartSound),
            single(tomatoEndSound),
            row("暂停/继续快捷键", NSTextField(labelWithString: "⌥⌘P")),
            row("立即休息快捷键", NSTextField(labelWithString: "⌥⌘R")),
            row("切换番茄钟快捷键", NSTextField(labelWithString: "⌥⌘T"))
        ]))

        let save = ActionButton(title: "保存") { [weak self] in
            guard let self else { return }
            let value = self.collectValues()
            self.onSave?(value)
            self.close()
        }
        save.keyEquivalent = "\r"
        save.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(save)

        NSLayoutConstraint.activate([
            tabs.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            tabs.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            tabs.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            tabs.bottomAnchor.constraint(equalTo: save.topAnchor, constant: -12),
            save.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            save.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16)
        ])
    }

    private func tab(title: String, rows: [NSView]) -> NSTabViewItem {
        let item = NSTabViewItem()
        item.label = title
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let document = NSView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            stack.widthAnchor.constraint(greaterThanOrEqualToConstant: 580)
        ])

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.documentView = document

        // Without these constraints, the document view keeps a zero frame and the tab appears blank.
        NSLayoutConstraint.activate([
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor)
        ])
        item.view = scroll
        return item
    }

    private func row(_ title: String, _ control: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.alignment = .right
        label.widthAnchor.constraint(equalToConstant: 170).isActive = true
        control.widthAnchor.constraint(greaterThanOrEqualToConstant: 320).isActive = true
        let row = NSStackView(views: [label, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        return row
    }

    private func single(_ control: NSView) -> NSView {
        let spacer = NSView()
        spacer.widthAnchor.constraint(equalToConstant: 170).isActive = true
        let row = NSStackView(views: [spacer, control])
        row.orientation = .horizontal
        row.spacing = 12
        return row
    }

    private func loadValues() {
        workMinutes.integerValue = settings.workMinutes
        restSeconds.integerValue = settings.restSeconds
        set(reminders, settings.remindersEnabled)
        set(sound, settings.soundEnabled)
        soundPath.stringValue = settings.soundPath
        set(statistics, settings.statisticsEnabled)
        set(leaveDetection, settings.leaveDetectionEnabled)
        idleThreshold.integerValue = settings.idleThresholdSeconds
        set(launchAtLogin, settings.launchAtLogin)
        set(fullscreenSkip, settings.skipWhenFullscreen)
        set(processSkip, settings.processSkipEnabled)
        processList.stringValue = settings.processAllowlist.joined(separator: ", ")
        set(disableSkip, settings.disableSkip)
        set(showReminderFeedback, settings.resolvedShowReminderFeedback)
        reminderText.stringValue = settings.resolvedReminderText
        skipThreshold.integerValue = settings.resolvedConsecutiveSkipThreshold
        set(askBeforeRest, settings.askBeforeRest)
        set(confirmEnd, settings.confirmBeforeEndingRest)
        set(autoStart, settings.autoStartRest)
        promptTimeout.integerValue = settings.promptTimeoutSeconds
        set(clickThrough, settings.clickThroughOverlay)
        set(preAlert, settings.preAlertEnabled)
        preAlertSeconds.integerValue = settings.preAlertSeconds
        set(preAlertSound, settings.preAlertSound)
        preAlertTitle.stringValue = settings.preAlertTitle
        preAlertMessage.stringValue = settings.preAlertMessage
        theme.addItems(withTitles: ThemeMode.allCases.map(\.displayName))
        theme.selectItem(at: ThemeMode.allCases.firstIndex(of: settings.themeMode) ?? 0)
        set(autoDark, settings.autoDarkMode)
        darkStart.integerValue = settings.darkStartHour
        darkEnd.integerValue = settings.darkEndHour
        accent.stringValue = settings.accentHex
        opacity.doubleValue = settings.overlayOpacity
        textSize.doubleValue = settings.overlayTextSize
        set(animations, settings.animationsEnabled)
        language.addItems(withTitles: AppLanguage.allCases.map(\.displayName))
        language.selectItem(at: AppLanguage.allCases.firstIndex(of: settings.language) ?? 0)
        set(tomato, settings.tomatoEnabled)
        tomatoWork.integerValue = settings.tomatoWorkMinutes
        tomatoShort.integerValue = settings.tomatoShortRestMinutes
        tomatoLong.integerValue = settings.tomatoLongRestMinutes
        set(tomatoInteractive, settings.tomatoInteractive)
        set(tomatoStartSound, settings.tomatoStartSound)
        set(tomatoEndSound, settings.tomatoEndSound)
    }

    private func collectValues() -> AppSettings {
        var value = settings
        value.workMinutes = workMinutes.integerValue
        value.restSeconds = restSeconds.integerValue
        value.remindersEnabled = bool(reminders)
        value.soundEnabled = bool(sound)
        value.soundPath = soundPath.stringValue
        value.statisticsEnabled = bool(statistics)
        value.leaveDetectionEnabled = bool(leaveDetection)
        value.idleThresholdSeconds = idleThreshold.integerValue
        value.launchAtLogin = bool(launchAtLogin)
        value.skipWhenFullscreen = bool(fullscreenSkip)
        value.processSkipEnabled = bool(processSkip)
        value.processAllowlist = processList.stringValue.components(separatedBy: ",")
        value.disableSkip = bool(disableSkip)
        value.showReminderFeedback = bool(showReminderFeedback)
        value.reminderText = reminderText.stringValue
        value.consecutiveSkipThreshold = skipThreshold.integerValue
        value.askBeforeRest = bool(askBeforeRest)
        value.confirmBeforeEndingRest = bool(confirmEnd)
        value.autoStartRest = bool(autoStart)
        value.promptTimeoutSeconds = promptTimeout.integerValue
        value.clickThroughOverlay = bool(clickThrough)
        value.preAlertEnabled = bool(preAlert)
        value.preAlertSeconds = preAlertSeconds.integerValue
        value.preAlertSound = bool(preAlertSound)
        value.preAlertTitle = preAlertTitle.stringValue
        value.preAlertMessage = preAlertMessage.stringValue
        value.themeMode = ThemeMode.allCases[theme.indexOfSelectedItem.clamped(to: 0...(ThemeMode.allCases.count - 1))]
        value.autoDarkMode = bool(autoDark)
        value.darkStartHour = darkStart.integerValue
        value.darkEndHour = darkEnd.integerValue
        value.accentHex = accent.stringValue
        value.overlayOpacity = opacity.doubleValue
        value.overlayTextSize = textSize.doubleValue
        value.animationsEnabled = bool(animations)
        value.language = AppLanguage.allCases[language.indexOfSelectedItem.clamped(to: 0...(AppLanguage.allCases.count - 1))]
        value.tomatoEnabled = bool(tomato)
        value.tomatoWorkMinutes = tomatoWork.integerValue
        value.tomatoShortRestMinutes = tomatoShort.integerValue
        value.tomatoLongRestMinutes = tomatoLong.integerValue
        value.tomatoInteractive = bool(tomatoInteractive)
        value.tomatoStartSound = bool(tomatoStartSound)
        value.tomatoEndSound = bool(tomatoEndSound)
        value.sanitize()
        return value
    }

    private func set(_ button: NSButton, _ value: Bool) {
        button.state = value ? .on : .off
    }

    private func bool(_ button: NSButton) -> Bool { button.state == .on }
}

final class StatisticsWindowController: NSWindowController {
    private let store: StatisticsStore
    private let body: NSTextField

    init(store: StatisticsStore) {
        self.store = store
        self.body = NSTextField(wrappingLabelWithString: "")
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 420),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Project Eye 数据统计"
        super.init(window: window)

        let header = NSTextField(
            labelWithString: "日期          用眼       休息       跳过   完成   番茄   视力测试"
        )
        header.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        body.font = .monospacedSystemFont(ofSize: 13, weight: .regular)

        let export = ActionButton(title: "导出 CSV…") {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "ProjectEye-statistics.csv"
            if panel.runModal() == .OK, let url = panel.url {
                do { try store.exportCSV(to: url) }
                catch { NSAlert(error: error).runModal() }
            }
        }
        let clear = ActionButton(title: "清除数据…") { [weak self] in
            self?.confirmClear()
        }
        let actions = NSStackView(views: [export, clear])
        actions.orientation = .horizontal
        actions.spacing = 12
        let stack = NSStackView(views: [header, body, actions])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        window.contentView = stack
        reload()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func reload() {
        let bodyText = store.lastSevenDays.map { item -> String in
            let eye = item.eyeTestScores.isEmpty
                ? "—"
                : String(format: "%.0f", item.eyeTestScores.reduce(0, +) / Double(item.eyeTestScores.count))
            return String(
                format: "%@   %6.1f分   %6.1f分   %4d   %4d   %4d   %@",
                item.date,
                Double(item.workingSeconds) / 60,
                Double(item.restingSeconds) / 60,
                item.skipCount,
                item.completedBreaks,
                item.tomatoCount,
                eye
            )
        }.joined(separator: "\n")
        body.stringValue = bodyText.isEmpty ? "暂无统计数据" : bodyText
    }

    private func confirmClear() {
        let alert = NSAlert()
        alert.messageText = "清除统计数据？"
        alert.informativeText = "将删除所有本地统计记录，包括今日数据、番茄数据和视力测试记录。此操作无法撤销。"
        alert.addButton(withTitle: "清除")
        alert.addButton(withTitle: "取消")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        store.clearAll()
        reload()
    }
}

final class EyeTestWindowController: NSWindowController {
    var onFinish: ((Double) -> Void)?
    private let symbol = NSTextField(labelWithString: "E")
    private let progress = NSTextField(labelWithString: "")
    private var round = 0
    private var correct = 0
    private var direction = 0
    private let symbols = ["E", "Ǝ", "M", "W"]

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 460),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "简易视力测试"
        super.init(window: window)
        symbol.font = .systemFont(ofSize: 150, weight: .bold)
        symbol.alignment = .center
        progress.alignment = .center

        let buttons = NSStackView(views: [
            ActionButton(title: "左") { [weak self] in self?.answer(1) },
            ActionButton(title: "上") { [weak self] in self?.answer(0) },
            ActionButton(title: "下") { [weak self] in self?.answer(2) },
            ActionButton(title: "右") { [weak self] in self?.answer(3) }
        ])
        buttons.orientation = .horizontal
        buttons.spacing = 12
        let hint = NSTextField(
            wrappingLabelWithString: "站在舒适距离，选择符号开口方向。本测试仅供趋势记录，不能替代专业验光。"
        )
        hint.alignment = .center
        let stack = NSStackView(views: [symbol, progress, buttons, hint])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 20
        stack.edgeInsets = NSEdgeInsets(top: 30, left: 30, bottom: 30, right: 30)
        window.contentView = stack
        nextRound()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func answer(_ selected: Int) {
        if selected == direction { correct += 1 }
        round += 1
        if round >= 8 {
            let score = Double(correct) / 8 * 100
            onFinish?(score)
            let alert = NSAlert()
            alert.messageText = "测试完成"
            alert.informativeText = "方向识别得分：\(Int(score))%。该结果不能作为医学诊断。"
            alert.runModal()
            close()
        } else {
            nextRound()
        }
    }

    private func nextRound() {
        direction = Int.random(in: 0..<4)
        symbol.stringValue = symbols[direction]
        symbol.font = .systemFont(ofSize: CGFloat(max(42, 150 - round * 13)), weight: .bold)
        progress.stringValue = "第 \(round + 1) / 8 题"
    }
}
