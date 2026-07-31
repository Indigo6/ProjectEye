import AppKit

private enum PreferencesKey {
    static let workMinutes = "workMinutes"
    static let restSeconds = "restSeconds"
}

private final class BreakWindowController: NSWindowController {
    let messageLabel = NSTextField(labelWithString: "")

    init(screen: NSScreen, target: AnyObject, restAction: Selector, skipAction: Selector) {
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.level = .screenSaver
        window.backgroundColor = NSColor(calibratedWhite: 0.06, alpha: 0.96)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isOpaque = false

        let content = NSView(frame: screen.frame)
        content.autoresizingMask = [.width, .height]

        let title = NSTextField(labelWithString: "该让眼睛休息一下了 😎")
        title.font = .systemFont(ofSize: 34, weight: .semibold)
        title.textColor = .white
        title.alignment = .center

        messageLabel.font = .monospacedDigitSystemFont(ofSize: 72, weight: .light)
        messageLabel.textColor = .white
        messageLabel.alignment = .center

        let hint = NSTextField(labelWithString: "请眺望至少 6 米外的地方")
        hint.font = .systemFont(ofSize: 18)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center

        let restButton = NSButton(title: "开始休息", target: target, action: restAction)
        restButton.bezelStyle = .rounded
        restButton.keyEquivalent = "\r"

        let skipButton = NSButton(title: "跳过", target: target, action: skipAction)
        skipButton.bezelStyle = .rounded
        skipButton.keyEquivalent = "\u{1b}"

        let buttons = NSStackView(views: [restButton, skipButton])
        buttons.orientation = .horizontal
        buttons.spacing = 16

        let stack = NSStackView(views: [title, messageLabel, hint, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            title.widthAnchor.constraint(greaterThanOrEqualToConstant: 520),
            messageLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 280)
        ])

        window.contentView = content
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

@main
final class ProjectEyeApp: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusLabel: NSMenuItem!
    private var pauseItem: NSMenuItem!
    private var tickTimer: Timer?
    private var breakWindows: [BreakWindowController] = []
    private var workRemaining = 0
    private var restRemaining: Int?
    private var isPaused = false

    private var workMinutes: Int {
        max(1, UserDefaults.standard.integer(forKey: PreferencesKey.workMinutes))
    }

    private var restSeconds: Int {
        max(1, UserDefaults.standard.integer(forKey: PreferencesKey.restSeconds))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerDefaults()
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        resetWorkTimer()
        tickTimer = Timer.scheduledTimer(
            timeInterval: 1,
            target: self,
            selector: #selector(tick),
            userInfo: nil,
            repeats: true
        )
        updateStatus()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tickTimer?.invalidate()
    }

    private func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            PreferencesKey.workMinutes: 20,
            PreferencesKey.restSeconds: 20
        ])
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "😎"
        statusItem.button?.toolTip = "Project Eye"

        let menu = NSMenu()
        statusLabel = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusLabel.isEnabled = false
        menu.addItem(statusLabel)
        menu.addItem(.separator())

        pauseItem = NSMenuItem(
            title: "暂停计时",
            action: #selector(togglePause),
            keyEquivalent: "p"
        )
        pauseItem.target = self
        menu.addItem(pauseItem)

        let restNow = NSMenuItem(
            title: "立即休息",
            action: #selector(showBreakPrompt),
            keyEquivalent: "r"
        )
        restNow.target = self
        menu.addItem(restNow)

        let preferences = NSMenuItem(
            title: "偏好设置…",
            action: #selector(showPreferences),
            keyEquivalent: ","
        )
        preferences.target = self
        menu.addItem(preferences)
        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "退出 Project Eye",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quit)
        statusItem.menu = menu
    }

    @objc private func tick() {
        guard !isPaused else {
            updateStatus()
            return
        }

        if let remaining = restRemaining {
            let next = remaining - 1
            restRemaining = next
            updateBreakWindows(message: "\(max(0, next))")
            if next <= 0 {
                finishRest()
            }
        } else if breakWindows.isEmpty {
            workRemaining -= 1
            if workRemaining <= 0 {
                showBreakPrompt()
            }
        }
        updateStatus()
    }

    @objc private func togglePause() {
        isPaused.toggle()
        pauseItem.title = isPaused ? "继续计时" : "暂停计时"
        updateStatus()
    }

    @objc private func showBreakPrompt() {
        guard breakWindows.isEmpty else { return }
        isPaused = false
        pauseItem.title = "暂停计时"
        restRemaining = nil

        breakWindows = NSScreen.screens.map {
            BreakWindowController(
                screen: $0,
                target: self,
                restAction: #selector(beginRest),
                skipAction: #selector(skipRest)
            )
        }
        updateBreakWindows(message: "\(restSeconds)")
        breakWindows.forEach { $0.showWindow(nil) }
        breakWindows.first?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func beginRest() {
        restRemaining = restSeconds
        updateBreakWindows(message: "\(restSeconds)")
    }

    @objc private func skipRest() {
        closeBreakWindows()
        resetWorkTimer()
        updateStatus()
    }

    private func finishRest() {
        closeBreakWindows()
        NSSound.beep()
        resetWorkTimer()
    }

    private func closeBreakWindows() {
        breakWindows.forEach { $0.close() }
        breakWindows.removeAll()
        restRemaining = nil
    }

    private func resetWorkTimer() {
        workRemaining = workMinutes * 60
    }

    private func updateBreakWindows(message: String) {
        breakWindows.forEach { $0.messageLabel.stringValue = message }
    }

    private func updateStatus() {
        if isPaused {
            statusLabel.title = "已暂停"
        } else if let rest = restRemaining {
            statusLabel.title = "休息中：\(format(seconds: rest))"
        } else if !breakWindows.isEmpty {
            statusLabel.title = "等待开始休息"
        } else {
            statusLabel.title = "距离休息：\(format(seconds: workRemaining))"
        }
        statusItem.button?.title = isPaused ? "😴" : "😎"
    }

    private func format(seconds: Int) -> String {
        String(format: "%02d:%02d", max(0, seconds) / 60, max(0, seconds) % 60)
    }

    @objc private func showPreferences() {
        let alert = NSAlert()
        alert.messageText = "Project Eye 偏好设置"
        alert.informativeText = "修改后将重新开始本轮工作计时。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")

        let workField = NSTextField(string: "\(workMinutes)")
        let restField = NSTextField(string: "\(restSeconds)")
        workField.alignment = .right
        restField.alignment = .right

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "提醒间隔（分钟）"), workField],
            [NSTextField(labelWithString: "休息时长（秒）"), restField]
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).width = 90
        grid.rowSpacing = 10
        alert.accessoryView = grid

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            guard
                let work = Int(workField.stringValue), (1...240).contains(work),
                let rest = Int(restField.stringValue), (1...3600).contains(rest)
            else {
                showInvalidPreferences()
                return
            }
            UserDefaults.standard.set(work, forKey: PreferencesKey.workMinutes)
            UserDefaults.standard.set(rest, forKey: PreferencesKey.restSeconds)
            closeBreakWindows()
            resetWorkTimer()
            updateStatus()
        }
    }

    private func showInvalidPreferences() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "设置值无效"
        alert.informativeText = "提醒间隔需为 1–240 分钟，休息时长需为 1–3600 秒。"
        alert.runModal()
    }
}
