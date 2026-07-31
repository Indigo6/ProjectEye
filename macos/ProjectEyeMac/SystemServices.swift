import AppKit
import CoreGraphics
import Foundation
import ServiceManagement
import UserNotifications

enum SystemActivity {
    static var idleSeconds: TimeInterval {
        CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: .null
        )
    }

    static func isFrontmostApplicationFullscreen() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        for window in windows {
            guard
                let ownerPID = window[kCGWindowOwnerPID as String] as? Int,
                ownerPID == Int(app.processIdentifier),
                let layer = window[kCGWindowLayer as String] as? Int,
                layer == 0,
                let boundsObject = window[kCGWindowBounds as String]
            else { continue }
            let boundsDictionary = boundsObject as! CFDictionary
            guard let bounds = CGRect(dictionaryRepresentation: boundsDictionary) else {
                continue
            }
            if NSScreen.screens.contains(where: {
                abs($0.frame.width - bounds.width) < 3 &&
                abs($0.frame.height - bounds.height) < 3
            }) {
                return true
            }
        }
        return false
    }

    static func isAllowlistedProcessRunning(_ allowlist: [String]) -> Bool {
        let wanted = Set(allowlist.map { $0.lowercased() })
        guard !wanted.isEmpty else { return false }
        return NSWorkspace.shared.runningApplications.contains { app in
            let candidates = [
                app.localizedName,
                app.bundleIdentifier,
                app.executableURL?.deletingPathExtension().lastPathComponent
            ].compactMap { $0?.lowercased() }
            return candidates.contains(where: wanted.contains)
        }
    }
}

enum LoginItemService {
    static var isSupported: Bool {
        if #available(macOS 13.0, *) { return true }
        return false
    }

    static func setEnabled(_ enabled: Bool) throws {
        guard #available(macOS 13.0, *) else { return }
        if enabled {
            if SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            }
        } else if SMAppService.mainApp.status == .enabled {
            try SMAppService.mainApp.unregister()
        }
    }
}

final class AppSoundService {
    func play(path: String = "") {
        if !path.isEmpty, let sound = NSSound(contentsOfFile: path, byReference: true) {
            sound.play()
        } else {
            NSSound.beep()
        }
    }
}

final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound]
        ) { _, _ in }
    }

    func notify(title: String, body: String, sound: Bool = true) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound { content.sound = .default }
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

final class ShortcutMonitor {
    var onPause: (() -> Void)?
    var onRest: (() -> Void)?
    var onTomato: (() -> Void)?
    private var globalMonitor: Any?
    private var localMonitor: Any?

    func start() {
        stop()
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) {
            [weak self] event in self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
            [weak self] event in
            self?.handle(event)
            return event
        }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
    }

    private func handle(_ event: NSEvent) {
        let required: NSEvent.ModifierFlags = [.command, .option]
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).isSuperset(of: required) else {
            return
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "p": DispatchQueue.main.async { self.onPause?() }
        case "r": DispatchQueue.main.async { self.onRest?() }
        case "t": DispatchQueue.main.async { self.onTomato?() }
        default: break
        }
    }
}

struct ReleaseInfo: Decodable {
    let tagName: String
    let htmlURL: URL

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
    }
}

enum UpdateService {
    static func check(completion: @escaping (Result<ReleaseInfo?, Error>) -> Void) {
        let url = URL(string: "https://api.github.com/repos/Indigo6/ProjectEye/releases/latest")!
        var request = URLRequest(url: url)
        request.setValue("ProjectEye-macOS", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            do {
                let release = try JSONDecoder().decode(ReleaseInfo.self, from: data ?? Data())
                let current = Bundle.main.object(
                    forInfoDictionaryKey: "CFBundleShortVersionString"
                ) as? String ?? "0"
                DispatchQueue.main.async {
                    completion(.success(release.tagName.contains(current) ? nil : release))
                }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }.resume()
    }
}
