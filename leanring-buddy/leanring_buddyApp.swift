//
//  leanring_buddyApp.swift
//  leanring-buddy
//
//  Menu bar-only companion app. No dock icon, no main window — just an
//  always-available status item in the macOS menu bar. Clicking the icon
//  opens a floating panel with companion voice controls.
//

import ServiceManagement
import SwiftUI
import Sparkle

@main
struct leanring_buddyApp: App {
    @NSApplicationDelegateAdaptor(CompanionAppDelegate.self) var appDelegate

    var body: some Scene {
        // The app lives entirely in the menu bar panel managed by the AppDelegate.
        // This empty Settings scene satisfies SwiftUI's requirement for at least
        // one scene but is never shown (LSUIElement=true removes the app menu).
        Settings {
            EmptyView()
        }
    }
}

/// Manages the companion lifecycle: creates the menu bar panel and starts
/// the companion voice pipeline on launch.
@MainActor
final class CompanionAppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarPanelManager: MenuBarPanelManager?
    private let companionManager = CompanionManager()
    private var sparkleUpdaterController: SPUStandardUpdaterController?
    #if DEBUG
    private var debugSubmitQuestionObserver: NSObjectProtocol?
    private var debugStartVoiceTurnObserver: NSObjectProtocol?
    private var debugStopVoiceTurnObserver: NSObjectProtocol?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        print("🎯 Clicky: Starting...")
        print("🎯 Clicky: Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown")")

        UserDefaults.standard.register(defaults: ["NSInitialToolTipDelay": 0])

        ClickyAnalytics.configure()
        ClickyAnalytics.trackAppOpened()

        menuBarPanelManager = MenuBarPanelManager(companionManager: companionManager)
        companionManager.start()
        let didActivateLaunchCourse = activateLaunchCourseFolderIfRequested()
        // Auto-open the panel if the user still needs to do something:
        // either they haven't onboarded yet, or permissions were revoked.
        if !companionManager.isStudentCopilotReady {
            menuBarPanelManager?.showPanelOnLaunch()
        } else if didActivateLaunchCourse {
            NotificationCenter.default.post(name: .clickyShowTransientCommandDock, object: nil)
        }
        #if DEBUG
        installDebugAutomationHooks()
        #endif
        #if DEBUG
        print("🎯 Clicky: Skipping login item registration for Debug build")
        #else
        registerAsLoginItemIfNeeded()
        #endif
        // startSparkleUpdater()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        companionManager.refreshAllPermissions()
    }

    func applicationWillTerminate(_ notification: Notification) {
        #if DEBUG
        if let debugSubmitQuestionObserver {
            DistributedNotificationCenter.default().removeObserver(debugSubmitQuestionObserver)
        }
        if let debugStartVoiceTurnObserver {
            DistributedNotificationCenter.default().removeObserver(debugStartVoiceTurnObserver)
        }
        if let debugStopVoiceTurnObserver {
            DistributedNotificationCenter.default().removeObserver(debugStopVoiceTurnObserver)
        }
        #endif
        companionManager.stop()
    }

    #if DEBUG
    private func installDebugAutomationHooks() {
        debugSubmitQuestionObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("ClickyDebugSubmitQuestion"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let question = notification.userInfo?["question"] as? String else { return }
            Task { @MainActor [weak self] in
                self?.companionManager.submitTypedQuestion(question)
            }
        }

        debugStartVoiceTurnObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("ClickyDebugStartVoiceTurn"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.companionManager.debugStartVoiceTurn()
            }
        }

        debugStopVoiceTurnObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("ClickyDebugStopVoiceTurn"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.companionManager.debugStopVoiceTurn()
            }
        }
    }
    #endif

    /// Registers the app as a login item so it launches automatically on
    /// startup. Uses SMAppService which shows the app in System Settings >
    /// General > Login Items, letting the user toggle it off if they want.
    private func registerAsLoginItemIfNeeded() {
        let loginItemService = SMAppService.mainApp
        if loginItemService.status != .enabled {
            do {
                try loginItemService.register()
                print("🎯 Clicky: Registered as login item")
            } catch {
                print("⚠️ Clicky: Failed to register as login item: \(error)")
            }
        }
    }

    @discardableResult
    private func activateLaunchCourseFolderIfRequested() -> Bool {
        guard let courseFolderURL = Self.courseFolderURLFromLaunchArguments(ProcessInfo.processInfo.arguments) else {
            return false
        }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: courseFolderURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            print("⚠️ Clicky: Ignoring missing --course-folder \(courseFolderURL.path)")
            return false
        }

        companionManager.courseWorkspaceStore.createWorkspace(for: courseFolderURL)
        print("🎯 Clicky: Activated course folder from launch argument: \(courseFolderURL.path)")
        return true
    }

    nonisolated static func courseFolderURLFromLaunchArguments(_ arguments: [String]) -> URL? {
        let optionNames = ["--course-folder", "--clicky-course-folder"]
        for (index, argument) in arguments.enumerated() {
            if optionNames.contains(argument),
               index + 1 < arguments.count {
                return normalizedCourseFolderURL(from: arguments[index + 1])
            }

            for optionName in optionNames {
                let prefix = "\(optionName)="
                if argument.hasPrefix(prefix) {
                    return normalizedCourseFolderURL(from: String(argument.dropFirst(prefix.count)))
                }
            }
        }

        return nil
    }

    private nonisolated static func normalizedCourseFolderURL(from path: String) -> URL? {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPath.isEmpty else { return nil }

        let expandedPath = (trimmedPath as NSString).expandingTildeInPath
        let absolutePath = expandedPath.hasPrefix("/")
            ? expandedPath
            : URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent(expandedPath)
                .path
        return URL(fileURLWithPath: absolutePath, isDirectory: true).standardizedFileURL
    }

    private func startSparkleUpdater() {
        let updaterController = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        self.sparkleUpdaterController = updaterController

        do {
            try updaterController.updater.start()
        } catch {
            print("⚠️ Clicky: Sparkle updater failed to start: \(error)")
        }
    }
}
