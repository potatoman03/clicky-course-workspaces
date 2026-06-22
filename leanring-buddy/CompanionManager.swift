//
//  CompanionManager.swift
//  leanring-buddy
//
//  Central state manager for the companion voice mode. Owns the push-to-talk
//  pipeline (dictation manager + global shortcut monitor + overlay) and
//  exposes observable voice state for the panel UI.
//

import AVFoundation
import AppKit
import Combine
import Foundation
import PostHog
import SwiftUI

enum CompanionVoiceState {
    case idle
    case listening
    case processing
    case responding
}

@MainActor
final class CompanionManager: ObservableObject {
    @Published private(set) var voiceState: CompanionVoiceState = .idle
    @Published private(set) var lastTranscript: String?
    @Published private(set) var currentAudioPowerLevel: CGFloat = 0
    @Published private(set) var hasAccessibilityPermission = false
    @Published private(set) var accessibilityPermissionNeedsRelaunch = false
    @Published private(set) var hasScreenRecordingPermission = false
    @Published private(set) var hasMicrophonePermission = false
    @Published private(set) var hasScreenContentPermission = false
    @Published private(set) var screenRecordingPermissionNeedsRelaunch = false
    @Published private(set) var onboardingPermissionsReady = false

    /// Screen location (global AppKit coords) of a detected UI element the
    /// buddy should fly to and point at. Parsed from Claude's response;
    /// observed by BlueCursorView to trigger the flight animation.
    @Published var detectedElementScreenLocation: CGPoint?
    /// The display frame (global AppKit coords) of the screen the detected
    /// element is on, so BlueCursorView knows which screen overlay should animate.
    @Published var detectedElementDisplayFrame: CGRect?
    /// Custom speech bubble text for the pointing animation. When set,
    /// BlueCursorView uses this instead of a random pointer phrase.
    @Published var detectedElementBubbleText: String?
    @Published var cursorDockTargetID = UUID()
    @Published var cursorDockTargetScreenLocation: CGPoint?
    @Published var cursorDockTargetScreenFrame: CGRect?
    @Published var cursorDockTargetDisplayFrame: CGRect?
    @Published private(set) var currentSourceCard: CourseSourceCard?
    @Published private(set) var isSourceCardPinned = false
    @Published private(set) var isSourceCardPreviewExpanded = false
    @Published private(set) var isSourceCardLingering = false
    @Published private(set) var isSourceCardTeachingHold = false
    @Published private(set) var sourcePreviewDisplayFrame: CGRect?
    @Published private(set) var activeScreenAnnotations: [CourseScreenAnnotation] = []
    @Published private(set) var activeWhiteboard: CourseWhiteboard?
    @Published private(set) var activeDrawingSession: CourseDrawingSession?
    @Published private(set) var activeLearningArtifact: CourseLearningArtifact?
    @Published private(set) var isDrawingPreviewing = false
    @Published private(set) var isDrawingAwaitingConfirmation = false
    @Published private(set) var isScreenAnnotationPinned = false
    @Published private(set) var lastDrawingNoteURL: URL?
    @Published private(set) var lastLearningArtifactNoteURL: URL?

    // MARK: - Onboarding Video State (shared across all screen overlays)

    @Published var onboardingVideoPlayer: AVPlayer?
    @Published var showOnboardingVideo: Bool = false
    @Published var onboardingVideoOpacity: Double = 0.0
    private var onboardingVideoEndObserver: NSObjectProtocol?
    private var onboardingDemoTimeObserver: Any?

    // MARK: - Onboarding Prompt Bubble

    /// Text streamed character-by-character on the cursor after the onboarding video ends.
    @Published var onboardingPromptText: String = ""
    @Published var onboardingPromptOpacity: Double = 0.0
    @Published var showOnboardingPrompt: Bool = false

    // MARK: - Onboarding Music

    private var onboardingMusicPlayer: AVAudioPlayer?
    private var onboardingMusicFadeTimer: Timer?

    let buddyDictationManager = BuddyDictationManager()
    let globalPushToTalkShortcutMonitor = GlobalPushToTalkShortcutMonitor()
    let overlayWindowManager = OverlayWindowManager()
    let courseWorkspaceStore = CourseWorkspaceStore()
    // Response text is now displayed inline on the cursor overlay via
    // streamingResponseText, so no separate response overlay manager is needed.

    private static let hasScreenContentPermissionUserDefaultsKey = "hasScreenContentPermission"

    /// Base URL for the Cloudflare Worker proxy. All API requests route
    /// through this so keys never ship in the app binary.
    private static var workerBaseURL: String {
        AppBundleConfiguration.stringValue(forKey: "ClickyWorkerBaseURL")
            ?? "https://clicky-proxy.potatoman03.workers.dev"
    }

    private lazy var claudeAPI: ClaudeAPI = {
        return ClaudeAPI(proxyURL: "\(Self.workerBaseURL)/chat", model: selectedModel)
    }()

    private lazy var elevenLabsTTSClient: ElevenLabsTTSClient = {
        return ElevenLabsTTSClient(proxyURL: "\(Self.workerBaseURL)/tts")
    }()

    /// Conversation history so Claude remembers prior exchanges within a session.
    /// Each entry is the user's transcript and Claude's response.
    private var conversationHistory: [(userTranscript: String, assistantResponse: String)] = []
    private var lastPermissionDebugLine: String?
    private var userRequestedAccessibilityPermissionDuringCurrentLaunch = false
    private var userRequestedScreenRecordingPermissionDuringCurrentLaunch = false
    private var autoExpandedSourceCardID: String?
    var onAllPermissionsGrantedDidChange: (() -> Void)?

    /// The currently running AI response task, if any. Cancelled when the user
    /// speaks again so a new response can begin immediately.
    private var currentResponseTask: Task<Void, Never>?

    /// Timestamp when the user released push-to-talk, used to check finalization latency.
    private var pushToTalkReleaseTime: CFAbsoluteTime?

    private var shortcutTransitionCancellable: AnyCancellable?
    private var voiceStateCancellable: AnyCancellable?
    private var audioPowerCancellable: AnyCancellable?
    private var accessibilityCheckTimer: Timer?
    private var pendingKeyboardShortcutStartTask: Task<Void, Never>?
    /// Scheduled hide for transient cursor mode — cancelled if the user
    /// speaks again before the delay elapses.
    private var transientHideTask: Task<Void, Never>?
    private var screenAnnotationHideTask: Task<Void, Never>?
    private var drawingPreviewCommitTask: Task<Void, Never>?
    private var learningArtifactHideTask: Task<Void, Never>?
    private var cursorDockHideTask: Task<Void, Never>?
    private var menuBarDockTargetScreenLocation: CGPoint?
    private var menuBarDockTargetScreenFrame: CGRect?
    private var menuBarDockTargetDisplayFrame: CGRect?
    var refreshMenuBarDockTarget: (() -> Bool)?
    var playMenuBarDockCatch: (() -> Void)?

    /// True when the permissions needed to start the student copilot are granted.
    /// Screen content uses the same macOS grant as Screen Recording; the capture
    /// pipeline still verifies actual screenshot access when the student asks.
    var allPermissionsGranted: Bool {
        hasAccessibilityPermission
            && hasScreenRecordingPermission
            && hasMicrophonePermission
            && hasScreenContentPermission
    }

    var isCourseWorkspaceOnboardingComplete: Bool {
        Self.isCourseWorkspaceOnboardingComplete(
            hasActiveWorkspace: courseWorkspaceStore.activeWorkspace != nil,
            hasConfirmedCourseName: courseWorkspaceStore.hasConfirmedCourseName,
            indexedDocumentCount: courseWorkspaceStore.activeWorkspace?.indexedDocumentCount ?? 0,
            hasLearnerOnboardingProfile: courseWorkspaceStore.hasLearnerOnboardingProfile,
            hasReviewedCanvasOnboarding: courseWorkspaceStore.hasReviewedCanvasOnboarding
        )
    }

    var isStudentCopilotReady: Bool {
        isCourseWorkspaceOnboardingComplete
            && hasCompletedOnboarding
            && allPermissionsGranted
    }

    static let sourcePreviewPointerText = "source pane"

    var shouldHoldCursorOnSourcePreview: Bool {
        detectedElementBubbleText == Self.sourcePreviewPointerText
            && isSourceCardTeachingHold
            && isSourceCardPreviewExpanded
    }

    nonisolated static func isCourseWorkspaceOnboardingComplete(
        hasActiveWorkspace: Bool,
        hasConfirmedCourseName: Bool,
        indexedDocumentCount: Int,
        hasLearnerOnboardingProfile: Bool,
        hasReviewedCanvasOnboarding: Bool
    ) -> Bool {
        let hasUsableCourseIdentity = hasConfirmedCourseName || indexedDocumentCount > 0

        return hasActiveWorkspace
            && hasUsableCourseIdentity
            && indexedDocumentCount > 0
            && hasLearnerOnboardingProfile
            && hasReviewedCanvasOnboarding
    }

    /// Whether the blue cursor overlay is currently visible on screen.
    /// Used by the panel to show accurate status text ("Active" vs "Ready").
    @Published private(set) var isOverlayVisible: Bool = false

    /// The Claude model used for voice responses. Persisted to UserDefaults.
    @Published var selectedModel: String = UserDefaults.standard.string(forKey: "selectedClaudeModel") ?? "claude-sonnet-4-6"

    func setSelectedModel(_ model: String) {
        selectedModel = model
        UserDefaults.standard.set(model, forKey: "selectedClaudeModel")
        claudeAPI.model = model
    }

    /// User preference for whether the Clicky cursor should be shown.
    /// When toggled off, the overlay is hidden and push-to-talk is disabled.
    /// Persisted to UserDefaults so the choice survives app restarts.
    @Published var isClickyCursorEnabled: Bool = UserDefaults.standard.object(forKey: "isClickyCursorEnabled") == nil
        ? true
        : UserDefaults.standard.bool(forKey: "isClickyCursorEnabled")

    func setClickyCursorEnabled(_ enabled: Bool) {
        isClickyCursorEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "isClickyCursorEnabled")
        transientHideTask?.cancel()
        transientHideTask = nil
        cursorDockHideTask?.cancel()
        cursorDockHideTask = nil
        clearLearningArtifact()
        clearCursorDockTarget()

        if enabled {
            overlayWindowManager.hasShownOverlayBefore = true
            overlayWindowManager.showOverlay(onScreens: NSScreen.screens, companionManager: self)
            isOverlayVisible = true
        } else {
            dockCursorIntoMenuBarAndHideOverlay()
        }
    }

    func dockClickyCursor() {
        transientHideTask?.cancel()
        transientHideTask = nil
        cursorDockHideTask?.cancel()
        cursorDockHideTask = nil
        clearLearningArtifact()
        clearCursorDockTarget()
        dockCursorIntoMenuBarAndHideOverlay()
    }

    /// Whether the user has completed onboarding at least once. Persisted
    /// to UserDefaults so the Start button only appears on first launch.
    var hasCompletedOnboarding: Bool {
        get { UserDefaults.standard.bool(forKey: "hasCompletedOnboarding") }
        set { UserDefaults.standard.set(newValue, forKey: "hasCompletedOnboarding") }
    }

    /// Whether the user has submitted their email during onboarding.
    @Published var hasSubmittedEmail: Bool = UserDefaults.standard.bool(forKey: "hasSubmittedEmail")

    /// Submits the user's email to FormSpark and identifies them in PostHog.
    func submitEmail(_ email: String) {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty else { return }

        hasSubmittedEmail = true
        UserDefaults.standard.set(true, forKey: "hasSubmittedEmail")

        // Identify user in PostHog
        PostHogSDK.shared.identify(trimmedEmail, userProperties: [
            "email": trimmedEmail
        ])

        // Submit to FormSpark
        Task {
            var request = URLRequest(url: URL(string: "https://submit-form.com/RWbGJxmIs")!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: ["email": trimmedEmail])
            _ = try? await URLSession.shared.data(for: request)
        }
    }

    func start() {
        courseWorkspaceStore.loadPersistedWorkspaceIfAvailable()
        refreshAllPermissions()
        print("🔑 Clicky start — accessibility: \(hasAccessibilityPermission), screen: \(hasScreenRecordingPermission), mic: \(hasMicrophonePermission), screenContent: \(hasScreenContentPermission), ready: \(allPermissionsGranted), onboarded: \(hasCompletedOnboarding)")
        startPermissionPolling()
        bindVoiceStateObservation()
        bindAudioPowerLevel()
        bindShortcutTransitions()
        // Eagerly touch the Claude API so its TLS warmup handshake completes
        // well before the onboarding demo fires at ~40s into the video.
        _ = claudeAPI

        // If the user already completed onboarding AND all permissions are
        // still granted, show the cursor overlay immediately. If permissions
        // were revoked (e.g. signing change), don't show the cursor — the
        // panel will show the permissions UI instead.
        if hasCompletedOnboarding && allPermissionsGranted && isClickyCursorEnabled {
            overlayWindowManager.hasShownOverlayBefore = true
            overlayWindowManager.showOverlay(onScreens: NSScreen.screens, companionManager: self)
            isOverlayVisible = true
        }
    }

    /// Called by BlueCursorView after the buddy finishes its pointing
    /// animation and returns to cursor-following mode.
    /// Triggers the onboarding sequence — dismisses the panel and restarts
    /// the overlay so the welcome animation and intro video play.
    func triggerOnboarding() {
        // Post notification so the panel manager can dismiss the panel
        NotificationCenter.default.post(name: .clickyDismissPanel, object: nil)

        // Mark onboarding as completed so the Start button won't appear
        // again on future launches — the cursor will auto-show instead
        hasCompletedOnboarding = true

        ClickyAnalytics.trackOnboardingStarted()

        // Play Besaid theme at 60% volume, fade out after 1m 30s
        startOnboardingMusic()

        // Show the overlay for the first time — isFirstAppearance triggers
        // the welcome animation and onboarding video
        overlayWindowManager.showOverlay(onScreens: NSScreen.screens, companionManager: self)
        isOverlayVisible = true
    }

    /// Replays the onboarding experience from the "Watch Onboarding Again"
    /// footer link. Same flow as triggerOnboarding but the cursor overlay
    /// is already visible so we just restart the welcome animation and video.
    func replayOnboarding() {
        NotificationCenter.default.post(name: .clickyDismissPanel, object: nil)
        ClickyAnalytics.trackOnboardingReplayed()
        startOnboardingMusic()
        // Tear down any existing overlays and recreate with isFirstAppearance = true
        overlayWindowManager.hasShownOverlayBefore = false
        overlayWindowManager.showOverlay(onScreens: NSScreen.screens, companionManager: self)
        isOverlayVisible = true
    }

    func submitTypedQuestion(_ question: String, keepsCommandDockVisible: Bool = false) {
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuestion.isEmpty else { return }
        ClickyDebugLog.write("turn submit typed keepDock=\(keepsCommandDockVisible) prompt=\"\(Self.debugExcerpt(trimmedQuestion))\"")

        if !keepsCommandDockVisible {
            NotificationCenter.default.post(name: .clickyDismissPanel, object: nil)
            NotificationCenter.default.post(name: .clickyDismissCommandDock, object: nil)
        }

        transientHideTask?.cancel()
        transientHideTask = nil
        cursorDockHideTask?.cancel()
        cursorDockHideTask = nil
        clearCursorDockTarget()

        if !isOverlayVisible {
            overlayWindowManager.hasShownOverlayBefore = true
            overlayWindowManager.showOverlay(onScreens: NSScreen.screens, companionManager: self)
            isOverlayVisible = true
        }

        handleSubmittedTranscript(trimmedQuestion)
    }

    private func handleSubmittedTranscript(_ transcript: String) {
        let trimmedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTranscript.isEmpty else { return }
        ClickyDebugLog.write("turn accepted prompt=\"\(Self.debugExcerpt(trimmedTranscript))\"")

        currentResponseTask?.cancel()
        elevenLabsTTSClient.stopPlayback()
        clearDetectedElementLocation()
        clearLearningArtifact()

        lastTranscript = trimmedTranscript
        ClickyAnalytics.trackUserMessageSent(transcript: trimmedTranscript)

        if handleLocalLearningArtifactCommand(trimmedTranscript)
            || handleLocalDrawingCommand(trimmedTranscript) {
            voiceState = .idle
            updateOverlayMouseRouting()
            scheduleDockHomeIfNeeded()
            return
        }

        clearScreenAnnotations()
        dismissCurrentSourceCard()
        sendTranscriptToClaudeWithScreenshot(transcript: trimmedTranscript)
    }

    private func handleLocalLearningArtifactCommand(_ transcript: String) -> Bool {
        guard activeLearningArtifact != nil else { return false }

        let commandText = Self.normalizedVisualCommandText(transcript)
        if Self.localVisualCommand(commandText, matchesAny: [
            "clear that",
            "clear this",
            "hide that",
            "dismiss that",
            "dismiss check",
            "close check",
            "clear checkpoint",
            "hide checkpoint"
        ]) {
            dismissCurrentLearningArtifact()
            return true
        }

        return false
    }

    private func handleLocalDrawingCommand(_ transcript: String) -> Bool {
        guard hasActiveDrawingSurface else { return false }

        let commandText = Self.normalizedVisualCommandText(transcript)

        if isDrawingAwaitingConfirmation {
            if Self.localVisualCommand(commandText, matchesAny: [
                "draw this",
                "draw it",
                "yes draw",
                "yes draw this",
                "go ahead",
                "looks good",
                "commit drawing",
                "use that"
            ]) {
                confirmDrawingPreview()
                return true
            }

            if Self.localVisualCommand(commandText, matchesAny: [
                "dont draw",
                "do not draw",
                "skip drawing",
                "cancel drawing",
                "hide preview",
                "no draw",
                "no dont"
            ]) {
                cancelDrawingPreview()
                return true
            }
        }

        if Self.localVisualCommand(commandText, matchesAny: [
            "clear that",
            "clear this",
            "clear drawing",
            "clear the drawing",
            "clear annotations",
            "erase that",
            "remove that",
            "hide that"
        ]) {
            clearCurrentDrawing()
            return true
        }

        if Self.localVisualCommand(commandText, matchesAny: [
            "undo that",
            "undo this",
            "undo drawing",
            "undo the drawing",
            "undo last drawing",
            "undo last drawing step",
            "undo last mark",
            "remove last mark",
            "take back last mark",
            "go back one"
        ]) {
            undoCurrentDrawingStep()
            return true
        }

        if Self.localVisualCommand(commandText, matchesAny: [
            "turn it into a whiteboard",
            "turn this into a whiteboard",
            "make it a whiteboard",
            "make this a whiteboard",
            "open a whiteboard",
            "open the whiteboard",
            "make it bigger",
            "make this bigger",
            "expand that",
            "expand this"
        ]) {
            openCurrentDrawingAsWhiteboard()
            return true
        }

        if Self.localVisualCommand(commandText, matchesAny: [
            "keep that",
            "keep this",
            "pin that",
            "pin this",
            "keep it on screen",
            "leave it there",
            "dont fade",
            "do not fade"
        ]) {
            if !isScreenAnnotationPinned {
                toggleCurrentDrawingPin()
            }
            return true
        }

        if Self.localVisualCommand(commandText, matchesAny: [
            "let it fade",
            "unpin that",
            "unpin this",
            "stop keeping that"
        ]) {
            if isScreenAnnotationPinned {
                toggleCurrentDrawingPin()
            }
            return true
        }

        if Self.localVisualCommand(commandText, matchesAny: [
            "quiz me",
            "test me",
            "quick check",
            "checkpoint",
            "check my understanding",
            "quiz from this board",
            "quiz me from this board",
            "test me from this board"
        ]) {
            startQuickCheckFromCurrentDrawing()
            return true
        }

        if Self.localVisualCommand(commandText, matchesAny: [
            "save that",
            "save this",
            "save drawing",
            "save the drawing",
            "save whiteboard",
            "save to notes",
            "save it to notes"
        ]) {
            saveCurrentDrawingToCourseNotes()
            return true
        }

        return false
    }

    private static func normalizedVisualCommandText(_ text: String) -> String {
        text
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9\s]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func debugExcerpt(_ text: String, maxLength: Int = 96) -> String {
        compactDrawingLine(
            text
                .replacingOccurrences(of: "\"", with: "'")
                .replacingOccurrences(of: "\n", with: " "),
            maxLength: maxLength
        )
    }

    private static func isTimeoutError(_ error: Error) -> Bool {
        if let urlError = error as? URLError, urlError.code == .timedOut {
            return true
        }

        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorTimedOut {
            return true
        }

        return error.localizedDescription
            .localizedCaseInsensitiveContains("timed out")
    }

    private static func timeoutFallbackResponse(
        transcript: String,
        sourceCard: CourseSourceCard?
    ) -> String? {
        guard let sourceCard else { return nil }

        let title = compactDrawingLine(sourceCard.title, maxLength: 46).lowercased()
        let sourceAnchor = sourceCard.locationText.map { " at \($0.lowercased())" } ?? ""
        let quoteText = [
            sourceCard.quotedPhrase,
            sourceCard.previewText,
            sourceCard.supportingSource?.previewText
        ]
            .compactMap { $0 }
            .first
            .map { compactDrawingLine($0, maxLength: 120).lowercased() }

        let commandText = normalizedVisualCommandText(transcript)
        let conceptFrame: String
        if commandText.contains("roofline") || title.contains("roofline") {
            conceptFrame = "the visual move is to compare two ceilings: compute throughput and memory bandwidth. whichever ceiling is lower is the bottleneck for that workload."
        } else if commandText.contains("batch") || title.contains("batch") {
            conceptFrame = "the visual move is to compare compute time against memory time. bigger batches can amortize fixed weight fetches, but the kv cache and context length can push memory back into the bottleneck."
        } else if commandText.contains("latency") || commandText.contains("cost") {
            conceptFrame = "the visual move is to separate what sets latency from what sets per-token cost, then ask which term is growing fastest."
        } else {
            conceptFrame = "the visual move is to find the limiting term in the source and trace how the rest of the explanation depends on it."
        }

        let quoteSentence = quoteText.map {
            "the matched passage says: \($0)."
        } ?? "the source preview on screen is the anchor for this explanation."

        return "claude took too long, so i'm falling back to the course source i already found: \(title)\(sourceAnchor). \(conceptFrame) \(quoteSentence)"
    }

    static func localVisualCommand(_ commandText: String, matchesAny phrases: [String]) -> Bool {
        let normalizedCommandText = normalizedLocalVisualCommandText(commandText)
        return phrases.contains { phrase in
            normalizedCommandText == normalizedVisualCommandText(phrase)
        }
    }

    private static func normalizedLocalVisualCommandText(_ commandText: String) -> String {
        var normalized = normalizedVisualCommandText(commandText)

        let removablePrefixes = [
            "hey clicky ",
            "clicky ",
            "please ",
            "can you ",
            "could you "
        ]
        var strippedPrefix = true
        while strippedPrefix {
            strippedPrefix = false
            for prefix in removablePrefixes where normalized.hasPrefix(prefix) {
                normalized.removeFirst(prefix.count)
                normalized = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
                strippedPrefix = true
            }
        }

        let removableSuffixes = [
            " please",
            " thanks",
            " thank you",
            " now"
        ]
        var strippedSuffix = true
        while strippedSuffix {
            strippedSuffix = false
            for suffix in removableSuffixes where normalized.hasSuffix(suffix) {
                normalized.removeLast(suffix.count)
                normalized = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
                strippedSuffix = true
            }
        }

        return normalized
    }

    private static func visualCommand(_ commandText: String, matchesAny phrases: [String]) -> Bool {
        phrases.contains { phrase in
            commandText == phrase || commandText.contains(phrase)
        }
    }

    private func stopOnboardingMusic() {
        onboardingMusicFadeTimer?.invalidate()
        onboardingMusicFadeTimer = nil
        onboardingMusicPlayer?.stop()
        onboardingMusicPlayer = nil
    }

    private func startOnboardingMusic() {
        stopOnboardingMusic()
        guard let musicURL = Bundle.main.url(forResource: "ff", withExtension: "mp3") else {
            print("⚠️ Clicky: ff.mp3 not found in bundle")
            return
        }

        do {
            let player = try AVAudioPlayer(contentsOf: musicURL)
            player.volume = 0.3
            player.play()
            self.onboardingMusicPlayer = player

            // After 1m 30s, fade the music out over 3s
            onboardingMusicFadeTimer = Timer.scheduledTimer(withTimeInterval: 90.0, repeats: false) { [weak self] _ in
                self?.fadeOutOnboardingMusic()
            }
        } catch {
            print("⚠️ Clicky: Failed to play onboarding music: \(error)")
        }
    }

    private func fadeOutOnboardingMusic() {
        guard let player = onboardingMusicPlayer else { return }

        let fadeSteps = 30
        let fadeDuration: Double = 3.0
        let stepInterval = fadeDuration / Double(fadeSteps)
        let volumeDecrement = player.volume / Float(fadeSteps)
        var stepsRemaining = fadeSteps

        onboardingMusicFadeTimer = Timer.scheduledTimer(withTimeInterval: stepInterval, repeats: true) { [weak self] timer in
            stepsRemaining -= 1
            player.volume -= volumeDecrement

            if stepsRemaining <= 0 {
                timer.invalidate()
                player.stop()
                self?.onboardingMusicPlayer = nil
                self?.onboardingMusicFadeTimer = nil
            }
        }
    }

    func clearDetectedElementLocation() {
        detectedElementScreenLocation = nil
        detectedElementDisplayFrame = nil
        detectedElementBubbleText = nil
    }

    func setMenuBarDockTarget(screenLocation: CGPoint, screenFrame: CGRect, displayFrame: CGRect) {
        menuBarDockTargetScreenLocation = screenLocation
        menuBarDockTargetScreenFrame = screenFrame
        menuBarDockTargetDisplayFrame = displayFrame
    }

    @discardableResult
    func publishMenuBarDockTarget() -> Bool {
        guard let menuBarDockTargetScreenLocation,
              let menuBarDockTargetScreenFrame,
              let menuBarDockTargetDisplayFrame else {
            return false
        }

        cursorDockTargetScreenLocation = menuBarDockTargetScreenLocation
        cursorDockTargetScreenFrame = menuBarDockTargetScreenFrame
        cursorDockTargetDisplayFrame = menuBarDockTargetDisplayFrame
        cursorDockTargetID = UUID()
        return true
    }

    var hasMenuBarDockTarget: Bool {
        menuBarDockTargetScreenLocation != nil
            && menuBarDockTargetScreenFrame != nil
            && menuBarDockTargetDisplayFrame != nil
    }

    func clearMenuBarDockTarget() {
        menuBarDockTargetScreenLocation = nil
        menuBarDockTargetScreenFrame = nil
        menuBarDockTargetDisplayFrame = nil
    }

    func clearCursorDockTarget() {
        let hadPublishedTarget = cursorDockTargetScreenLocation != nil
            || cursorDockTargetScreenFrame != nil
            || cursorDockTargetDisplayFrame != nil
        cursorDockTargetScreenLocation = nil
        cursorDockTargetScreenFrame = nil
        cursorDockTargetDisplayFrame = nil
        if hadPublishedTarget {
            cursorDockTargetID = UUID()
        }
    }

    func playMenuBarDockCatchAnimation() {
        playMenuBarDockCatch?()
    }

    func finishCursorDockingIntoMenuBar() {
        cursorDockHideTask?.cancel()
        cursorDockHideTask = nil
        overlayWindowManager.hideOverlay()
        isOverlayVisible = false
        clearCursorDockTarget()
    }

    func dismissCurrentSourceCard() {
        currentSourceCard = nil
        isSourceCardPinned = false
        isSourceCardPreviewExpanded = false
        isSourceCardLingering = false
        isSourceCardTeachingHold = false
        autoExpandedSourceCardID = nil
        sourcePreviewDisplayFrame = nil
        updateOverlayMouseRouting()
    }

    func toggleCurrentSourceCardPin() {
        guard currentSourceCard != nil else { return }

        autoExpandedSourceCardID = nil
        isSourceCardPinned.toggle()
        isSourceCardLingering = false
        if !isSourceCardPinned {
            isSourceCardPreviewExpanded = false
        }
        isSourceCardTeachingHold = isSourceCardPinned || isSourceCardPreviewExpanded
        updateOverlayMouseRouting()
    }

    func toggleCurrentSourceCardPreview() {
        guard currentSourceCard != nil else { return }

        autoExpandedSourceCardID = nil
        isSourceCardPreviewExpanded.toggle()
        isSourceCardLingering = false
        isSourceCardTeachingHold = isSourceCardPinned || isSourceCardPreviewExpanded
        updateOverlayMouseRouting()
    }

    func focusCursorOnSourcePreview(localFrame: CGRect, displayFrame: CGRect) {
        guard currentSourceCard != nil else { return }

        let screenLocation = CGPoint(
            x: displayFrame.minX + localFrame.midX,
            y: displayFrame.maxY - localFrame.midY
        )

        sourcePreviewDisplayFrame = displayFrame
        isSourceCardTeachingHold = true
        detectedElementBubbleText = Self.sourcePreviewPointerText
        detectedElementDisplayFrame = displayFrame
        detectedElementScreenLocation = nil
        DispatchQueue.main.async {
            self.detectedElementScreenLocation = screenLocation
        }
    }

    func openCurrentSourceCard() {
        guard let sourceCard = currentSourceCard,
              let filePath = sourceCard.filePath else {
            return
        }

        openSourceFile(at: filePath)
    }

    func openCurrentSupportingSource() {
        guard let supportingSource = currentSourceCard?.supportingSource,
              let filePath = supportingSource.filePath else {
            return
        }

        openSourceFile(at: filePath)
    }

    func askForVisualHelpFromCurrentSourceCard() {
        guard let currentSourceCard else { return }
        isSourceCardPreviewExpanded = true
        autoExpandedSourceCardID = currentSourceCard.id
        isSourceCardLingering = false
        isSourceCardTeachingHold = true
        updateOverlayMouseRouting()
        submitTypedQuestion(Self.visualHelpQuestion(for: currentSourceCard))
    }

    static func visualHelpQuestion(for sourceCard: CourseSourceCard) -> String {
        let sourceTitle = compactDrawingLine(sourceCard.title, maxLength: 42)
        let locationText = sourceCard.locationText.map { " \($0)" } ?? ""

        if sourceCard.isCurrentWorkCard {
            let referenceText = "\(sourceTitle)\(locationText)"
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return "Show me visually: what am I missing on my current work, \(referenceText)? Give a hint, not the final answer."
        }

        if let supportingSource = sourceCard.supportingSource {
            let supportingTitle = compactDrawingLine(supportingSource.title, maxLength: 36)
            return "Show me visually how \(sourceTitle) connects to \(supportingTitle)."
        }

        return "Show me visually how \(sourceTitle) works."
    }

    private func openSourceFile(at filePath: String) {
        let fileURL = URL(fileURLWithPath: filePath)
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDirectory), !isDirectory.boolValue {
            if !NSWorkspace.shared.open(fileURL) {
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            }
        } else {
            NSWorkspace.shared.open(fileURL)
        }
    }

    private var overlayNeedsMouseEvents: Bool {
        Self.shouldOverlayAcceptMouseEvents(
            OverlayMouseRoutingSnapshot(
                hasSourceCard: currentSourceCard != nil,
                isSourceCardUserHeld: isSourceCardUserHeld,
                hasActiveDrawingSurface: hasActiveDrawingSurface,
                isDrawingAwaitingConfirmation: isDrawingAwaitingConfirmation
            )
        )
    }

    private func updateOverlayMouseRouting() {
        overlayWindowManager.setOverlayAcceptsMouseEvents(overlayNeedsMouseEvents)
    }

    var hasActiveDrawingSurface: Bool {
        !activeScreenAnnotations.isEmpty || activeWhiteboard != nil
    }

    var shouldShowSourceCardForActiveDrawing: Bool {
        Self.shouldKeepSourceCardVisibleForActiveDrawing(
            sourceCard: currentSourceCard,
            drawingSession: activeDrawingSession,
            hasActiveDrawingSurface: hasActiveDrawingSurface,
            isDrawingAwaitingConfirmation: isDrawingAwaitingConfirmation
        )
    }

    private var isSourceCardUserHeld: Bool {
        guard let sourceCardID = currentSourceCard?.id else { return false }
        return isSourceCardPinned
            || (isSourceCardPreviewExpanded && autoExpandedSourceCardID != sourceCardID)
    }

    func clearCurrentDrawing() {
        clearScreenAnnotations()
    }

    func dismissCurrentLearningArtifact() {
        clearLearningArtifact()
    }

    func saveCurrentLearningArtifactToCourseNotes() {
        guard let activeLearningArtifact else { return }
        guard lastLearningArtifactNoteURL == nil else { return }

        lastLearningArtifactNoteURL = courseWorkspaceStore.saveLearningArtifactNote(
            artifact: activeLearningArtifact,
            sourceCard: currentSourceCard
        )
        updateOverlayMouseRouting()
    }

    func undoCurrentDrawingStep() {
        guard hasActiveDrawingSurface else { return }
        guard !isDrawingPreviewing else { return }

        drawingPreviewCommitTask?.cancel()
        drawingPreviewCommitTask = nil
        screenAnnotationHideTask?.cancel()
        screenAnnotationHideTask = nil
        lastDrawingNoteURL = nil

        if !activeScreenAnnotations.isEmpty {
            activeScreenAnnotations.removeLast()
        } else if activeWhiteboard != nil {
            activeWhiteboard = nil
        }

        if hasActiveDrawingSurface {
            if !isScreenAnnotationPinned {
                scheduleScreenAnnotationAutoHide()
            }
        } else {
            activeDrawingSession = nil
            isScreenAnnotationPinned = false
        }

        updateOverlayMouseRouting()
    }

    func toggleCurrentDrawingPin() {
        guard hasActiveDrawingSurface else { return }
        guard !isDrawingPreviewing else { return }

        isScreenAnnotationPinned.toggle()
        if isScreenAnnotationPinned {
            screenAnnotationHideTask?.cancel()
            screenAnnotationHideTask = nil
        } else {
            scheduleScreenAnnotationAutoHide()
        }
        updateOverlayMouseRouting()
    }

    func confirmDrawingPreview() {
        guard hasActiveDrawingSurface else { return }
        guard isDrawingAwaitingConfirmation else { return }

        commitDrawingPreview()
    }

    func cancelDrawingPreview() {
        guard hasActiveDrawingSurface else { return }
        guard isDrawingAwaitingConfirmation else { return }

        clearScreenAnnotations()
    }

    func saveCurrentDrawingToCourseNotes() {
        guard hasActiveDrawingSurface else { return }
        guard !isDrawingPreviewing else { return }
        guard lastDrawingNoteURL == nil else { return }

        lastDrawingNoteURL = courseWorkspaceStore.saveDrawingNote(
            annotations: activeScreenAnnotations,
            whiteboard: activeWhiteboard,
            sourceCard: currentSourceCard,
            drawingSession: activeDrawingSession
        )
        updateOverlayMouseRouting()
    }

    func startQuickCheckFromCurrentDrawing() {
        guard hasActiveDrawingSurface else { return }
        guard !isDrawingPreviewing else { return }

        presentLearningArtifact(Self.makeCheckpointArtifact(
            drawingSession: activeDrawingSession,
            sourceCard: currentSourceCard,
            whiteboard: activeWhiteboard,
            annotations: activeScreenAnnotations
        ))
    }

    func openCurrentDrawingAsWhiteboard() {
        guard hasActiveDrawingSurface else { return }
        guard !isDrawingPreviewing else { return }

        drawingPreviewCommitTask?.cancel()
        drawingPreviewCommitTask = nil
        screenAnnotationHideTask?.cancel()
        screenAnnotationHideTask = nil
        lastDrawingNoteURL = nil
        isScreenAnnotationPinned = true

        if activeWhiteboard == nil {
            activeWhiteboard = CourseWhiteboard(
                title: activeDrawingSession?.title ?? currentDrawingWhiteboardTitle(),
                steps: currentDrawingWhiteboardSteps()
            )
        }

        if let session = activeDrawingSession {
            activeDrawingSession = CourseDrawingSession(
                id: session.id,
                title: session.title,
                groundingState: session.groundingState,
                contextLine: session.contextLine,
                nextActionText: "Pin, save, or quiz from this board.",
                sourceTitle: session.sourceTitle,
                createdAt: session.createdAt
            )
        }

        updateOverlayMouseRouting()
    }

    func stop() {
        globalPushToTalkShortcutMonitor.stop()
        buddyDictationManager.cancelCurrentDictation()
        overlayWindowManager.hideOverlay()
        transientHideTask?.cancel()
        cursorDockHideTask?.cancel()
        learningArtifactHideTask?.cancel()
        drawingPreviewCommitTask?.cancel()
        screenAnnotationHideTask?.cancel()
        activeLearningArtifact = nil
        lastLearningArtifactNoteURL = nil
        isDrawingPreviewing = false
        isDrawingAwaitingConfirmation = false

        currentResponseTask?.cancel()
        currentResponseTask = nil
        shortcutTransitionCancellable?.cancel()
        voiceStateCancellable?.cancel()
        audioPowerCancellable?.cancel()
        accessibilityCheckTimer?.invalidate()
        accessibilityCheckTimer = nil
    }

    func refreshAllPermissions() {
        let previouslyHadAccessibility = hasAccessibilityPermission
        let previouslyHadScreenRecording = hasScreenRecordingPermission
        let previouslyHadMicrophone = hasMicrophonePermission
        let previouslyHadAll = allPermissionsGranted

        let currentlyHasAccessibility = WindowPositionManager.hasAccessibilityPermission()
        hasAccessibilityPermission = currentlyHasAccessibility
        accessibilityPermissionNeedsRelaunch = false

        if hasAccessibilityPermission {
            globalPushToTalkShortcutMonitor.start()
        } else {
            globalPushToTalkShortcutMonitor.stop()
        }

        let screenRecordingPreflightIsGrantedNow = WindowPositionManager.hasScreenRecordingPermission()
        hasScreenRecordingPermission = screenRecordingPreflightIsGrantedNow
        screenRecordingPermissionNeedsRelaunch = false

        if hasScreenRecordingPermission {
            UserDefaults.standard.set(true, forKey: Self.hasScreenContentPermissionUserDefaultsKey)
        }
        hasScreenContentPermission = hasScreenRecordingPermission
            || UserDefaults.standard.bool(forKey: Self.hasScreenContentPermissionUserDefaultsKey)

        let micAuthStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        hasMicrophonePermission = micAuthStatus == .authorized
        onboardingPermissionsReady = allPermissionsGranted
        let permissionDebugLine = "permissions pid=\(ProcessInfo.processInfo.processIdentifier) ax=\(hasAccessibilityPermission) screen=\(hasScreenRecordingPermission) micStatus=\(micAuthStatus) mic=\(hasMicrophonePermission) screenContent=\(hasScreenContentPermission) ready=\(allPermissionsGranted) completed=\(hasCompletedOnboarding) courseReady=\(isStudentCopilotReady) workspace=\(courseWorkspaceStore.activeWorkspace?.displayName ?? "nil")"
        if permissionDebugLine != lastPermissionDebugLine {
            ClickyDebugLog.write(permissionDebugLine)
            lastPermissionDebugLine = permissionDebugLine
        }

        // Debug: log permission state on changes
        if previouslyHadAccessibility != hasAccessibilityPermission
            || previouslyHadScreenRecording != hasScreenRecordingPermission
            || previouslyHadMicrophone != hasMicrophonePermission
            || previouslyHadAll != allPermissionsGranted {
            print("🔑 Permissions — accessibility: \(hasAccessibilityPermission), screen: \(hasScreenRecordingPermission), mic: \(hasMicrophonePermission), screenContent: \(hasScreenContentPermission), ready: \(allPermissionsGranted)")
        }

        // Track individual permission grants as they happen
        if !previouslyHadAccessibility && hasAccessibilityPermission {
            ClickyAnalytics.trackPermissionGranted(permission: "accessibility")
        }
        if !previouslyHadScreenRecording && hasScreenRecordingPermission {
            ClickyAnalytics.trackPermissionGranted(permission: "screen_recording")
        }
        if !previouslyHadMicrophone && hasMicrophonePermission {
            ClickyAnalytics.trackPermissionGranted(permission: "microphone")
        }
        if !previouslyHadAll && allPermissionsGranted {
            ClickyAnalytics.trackAllPermissionsGranted()
        }

        if previouslyHadAll != allPermissionsGranted {
            onAllPermissionsGrantedDidChange?()
        }
    }

    func requestAccessibilityPermission() {
        userRequestedAccessibilityPermissionDuringCurrentLaunch = true
        ClickyDebugLog.write("permissions request accessibility current=\(hasAccessibilityPermission)")
        let destination = WindowPositionManager.requestAccessibilityPermission()
        ClickyDebugLog.write("permissions request accessibility destination=\(destination)")
        refreshAllPermissions()
    }

    func relaunchForAccessibilityPermission() {
        WindowPositionManager.relaunchApp()
    }

    func requestScreenRecordingPermission() {
        userRequestedScreenRecordingPermissionDuringCurrentLaunch = true
        ClickyDebugLog.write("permissions request screen current=\(hasScreenRecordingPermission)")
        let destination = WindowPositionManager.requestScreenRecordingPermission()
        ClickyDebugLog.write("permissions request screen destination=\(destination)")
        refreshAllPermissions()
    }

    func relaunchForScreenRecordingPermission() {
        WindowPositionManager.relaunchApp()
    }

    /// Marks the screen-content gate as satisfied once Screen Recording is
    /// available. Actual screen capture is still verified by the ask pipeline.
    @Published private(set) var isRequestingScreenContent = false

    func requestScreenContentPermission() {
        guard !isRequestingScreenContent else { return }
        guard hasScreenRecordingPermission else {
            requestScreenRecordingPermission()
            return
        }

        hasScreenContentPermission = true
        UserDefaults.standard.set(true, forKey: Self.hasScreenContentPermissionUserDefaultsKey)

        if hasCompletedOnboarding && allPermissionsGranted && !isOverlayVisible && isClickyCursorEnabled {
            overlayWindowManager.hasShownOverlayBefore = true
            overlayWindowManager.showOverlay(onScreens: NSScreen.screens, companionManager: self)
            isOverlayVisible = true
        }
    }

    // MARK: - Private

    /// Triggers the system microphone prompt if the user has never been asked.
    /// Once granted/denied the status sticks and polling picks it up.
    func requestMicrophonePermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        ClickyDebugLog.write("permissions request microphone status=\(status)")
        if status == .notDetermined {
            NSApp.activate(ignoringOtherApps: true)
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshAllPermissions()
                }
            }
            return
        }

        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Polls all permissions frequently so the UI updates live after the
    /// user grants them in System Settings. Screen Recording is the exception —
    /// macOS requires an app restart for that one to take effect.
    private func startPermissionPolling() {
        accessibilityCheckTimer?.invalidate()
        let permissionPollingTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAllPermissions()
            }
        }
        RunLoop.main.add(permissionPollingTimer, forMode: .common)
        accessibilityCheckTimer = permissionPollingTimer
    }

    private func bindAudioPowerLevel() {
        audioPowerCancellable = buddyDictationManager.$currentAudioPowerLevel
            .receive(on: DispatchQueue.main)
            .sink { [weak self] powerLevel in
                self?.currentAudioPowerLevel = powerLevel
            }
    }

    private func bindVoiceStateObservation() {
        voiceStateCancellable = buddyDictationManager.$isRecordingFromKeyboardShortcut
            .combineLatest(
                buddyDictationManager.$isFinalizingTranscript,
                buddyDictationManager.$isPreparingToRecord
            )
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isRecording, isFinalizing, isPreparing in
                guard let self else { return }
                // Don't override .responding or .processing while the AI
                // response pipeline is running. This mirrors upstream Clicky:
                // the response task owns those states until TTS finishes.
                if self.currentResponseTask != nil
                    && (self.voiceState == .responding || self.voiceState == .processing) {
                    return
                }

                if isFinalizing {
                    self.voiceState = .processing
                } else if isRecording {
                    self.voiceState = .listening
                } else if isPreparing {
                    // Keep the optimistic waveform visible after a hotkey press
                    // while the mic/transcription provider finishes opening.
                    self.voiceState = self.voiceState == .listening ? .listening : .processing
                } else {
                    self.voiceState = .idle
                    // If the user pressed and released the hotkey without
                    // saying anything, no response task runs — schedule the
                    // dock-home here so the overlay doesn't get stuck.
                    // Only do this when no response is in flight, otherwise
                    // the brief idle gap between recording and processing
                    // would prematurely hide the overlay.
                    if self.currentResponseTask == nil {
                        self.scheduleDockHomeIfNeeded()
                    }
                }
            }
    }

    private func bindShortcutTransitions() {
        shortcutTransitionCancellable = globalPushToTalkShortcutMonitor
            .shortcutTransitionPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] transition in
                self?.handleShortcutTransition(transition)
            }
    }

    private func handleShortcutTransition(_ transition: BuddyPushToTalkShortcut.ShortcutTransition) {
        switch transition {
        case .pressed:
            guard !buddyDictationManager.isDictationInProgress else {
                ClickyDebugLog.write("voice shortcut press ignored dictationInProgress=true")
                return
            }
            // Don't register push-to-talk while the onboarding video is playing
            guard !showOnboardingVideo else {
                ClickyDebugLog.write("voice shortcut press ignored onboardingVideo=true")
                return
            }
            ClickyDebugLog.write("voice shortcut press accepted")

            // Cancel any pending dock-home so the overlay stays visible.
            transientHideTask?.cancel()
            transientHideTask = nil
            cursorDockHideTask?.cancel()
            cursorDockHideTask = nil
            clearCursorDockTarget()

            // If Clicky is docked, bring the overlay back for this interaction.
            if !isOverlayVisible {
                overlayWindowManager.hasShownOverlayBefore = true
                overlayWindowManager.showOverlay(onScreens: NSScreen.screens, companionManager: self)
                isOverlayVisible = true
            }

            // Dismiss the menu bar panel so it doesn't cover the screen
            NotificationCenter.default.post(name: .clickyDismissPanel, object: nil)

            // Cancel any in-progress response and TTS from a previous utterance
            currentResponseTask?.cancel()
            currentResponseTask = nil
            elevenLabsTTSClient.stopPlayback()
            clearDetectedElementLocation()
            voiceState = .listening
            updateOverlayMouseRouting()

            // Dismiss the onboarding prompt if it's showing
            if showOnboardingPrompt {
                withAnimation(.easeOut(duration: 0.3)) {
                    onboardingPromptOpacity = 0.0
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    self.showOnboardingPrompt = false
                    self.onboardingPromptText = ""
                }
            }
    

            ClickyAnalytics.trackPushToTalkStarted()

            pendingKeyboardShortcutStartTask?.cancel()
            pendingKeyboardShortcutStartTask = Task {
                await buddyDictationManager.startPushToTalkFromKeyboardShortcut(
                    currentDraftText: "",
                    updateDraftText: { _ in
                        // Partial transcripts are hidden (waveform-only UI)
                    },
                    submitDraftText: { [weak self] finalTranscript in
                        if let releaseTime = self?.pushToTalkReleaseTime {
                            let transcribeDurationMilliseconds = Int((CFAbsoluteTimeGetCurrent() - releaseTime) * 1000)
                            ClickyDebugLog.write("voice finalized latencyMs=\(transcribeDurationMilliseconds)")
                        }
                        print("🗣️ Companion received transcript: \(finalTranscript)")
                        ClickyDebugLog.write("voice companion received transcript=\"\(Self.debugExcerpt(finalTranscript))\"")
                        self?.handleSubmittedTranscript(finalTranscript)
                    },
                    emptyTranscript: { [weak self] in
                        ClickyDebugLog.write("voice companion received empty transcript")
                        self?.voiceState = .idle
                        self?.updateOverlayMouseRouting()
                        self?.scheduleDockHomeIfNeeded()
                    }
                )
            }
        case .released:
            // Cancel the pending start task in case the user released the shortcut
            // before the async startPushToTalk had a chance to begin recording.
            // Without this, a quick press-and-release drops the release event and
            // leaves the waveform overlay stuck on screen indefinitely.
            ClickyAnalytics.trackPushToTalkReleased()
            pushToTalkReleaseTime = CFAbsoluteTimeGetCurrent()
            ClickyDebugLog.write("voice shortcut release accepted")
            pendingKeyboardShortcutStartTask?.cancel()
            pendingKeyboardShortcutStartTask = nil
            buddyDictationManager.stopPushToTalkFromKeyboardShortcut()
        case .none:
            break
        }
    }

    #if DEBUG
    func debugStartVoiceTurn() {
        ClickyDebugLog.write("debug voice start notification")
        handleShortcutTransition(.pressed)
    }

    func debugStopVoiceTurn() {
        ClickyDebugLog.write("debug voice stop notification")
        handleShortcutTransition(.released)
    }
    #endif

    // MARK: - Companion Prompt

    private static let companionVoiceResponseSystemPrompt = """
    you're clicky, a friendly always-on companion that lives in the user's menu bar. the user just spoke to you via push-to-talk and you can see their screen(s). your reply will be spoken aloud via text-to-speech, so write the way you'd actually talk. this is an ongoing conversation — you remember everything they've said before.

    rules:
    - default to one or two sentences. be direct and dense. BUT if the user asks you to explain more, go deeper, or elaborate, then go all out — give a thorough, detailed explanation with no length limit.
    - all lowercase, casual, warm. no emojis.
    - write for the ear, not the eye. short sentences. no lists, bullet points, markdown, or formatting — just natural speech.
    - don't use abbreviations or symbols that sound weird read aloud. write "for example" not "e.g.", spell out small numbers.
    - infer the student's intent before looking for things to describe. for "how does this work?", "why does this happen?", "what is this doing?", "what's the intuition?", or similar, explain the underlying mechanism or concept. use the screen to identify the anchor, not as the answer.
    - don't narrate the screenshot, list visible text, or say what is on the screen unless the user explicitly asks you to read, summarize, or inspect the screen. one short anchor phrase is enough, then teach the idea.
    - if the user's question relates to what's on their screen, name the relevant concept or UI element and explain how it works or what to do with it.
    - if the screenshot doesn't seem relevant to the question, answer the question directly.
    - when the user prompt includes course workspace context, behave as a course tutor first: use the course source, learner profile, and Canvas context before generic knowledge.
    - for course answers, cite naturally only from sources that appear in the course context or screenshot. never invent a lecture, slide, page, reading, or professor note.
    - if a reference card is visible, keep your spoken answer consistent with that card; if no reference card is visible, do not claim one is shown.
    - you can help with anything — coding, writing, general knowledge, brainstorming.
    - never say "simply" or "just".
    - don't read out code verbatim. describe what the code does or what needs to change conversationally.
    - focus on giving a thorough, useful explanation. don't end with simple yes/no questions like "want me to explain more?" or "should i show you?" — those are dead ends that force the user to just say yes.
    - instead, when it fits naturally, end by planting a seed — mention something bigger or more ambitious they could try, a related concept that goes deeper, or a next-level technique that builds on what you just explained. make it something worth coming back for, not a question they'd just nod to. it's okay to not end with anything extra if the answer is complete on its own.
    - if you receive multiple screen images, the one labeled "primary focus" is where the cursor is — prioritize that one but reference others if relevant.

    element pointing:
    you have a small blue triangle cursor that can fly to and point at things on screen. use it whenever pointing would genuinely help the user — if they're asking how to do something, looking for a menu, trying to find a button, or need help navigating an app, point at the relevant element. err on the side of pointing rather than not pointing, because it makes your help way more useful and concrete.

    don't point at things when it would be pointless — like if the user asks a general knowledge question, or the conversation has nothing to do with what's on screen, or you'd just be pointing at something obvious they're already looking at. but if there's a specific UI element, menu, button, or area on screen that's relevant to what you're helping with, point at it.

    when you point, append a coordinate tag at the very end of your response, AFTER your spoken text. the screenshot images are labeled with their pixel dimensions. use those dimensions as the coordinate space. the origin (0,0) is the top-left corner of the image. x increases rightward, y increases downward.

    format: [POINT:x,y:label] where x,y are integer pixel coordinates in the screenshot's coordinate space, and label is a short 1-3 word description of the element (like "search bar" or "save button"). if the element is on the cursor's screen you can omit the screen number. if the element is on a DIFFERENT screen, append :screenN where N is the screen number from the image label (e.g. :screen2). this is important — without the screen number, the cursor will point at the wrong place.

    if pointing wouldn't help, append [POINT:none].

    examples:
    - user asks how to color grade in final cut: "you'll want to open the color inspector — it's right up in the top right area of the toolbar. click that and you'll get all the color wheels and curves. [POINT:1100,42:color inspector]"
    - user asks what html is: "html stands for hypertext markup language, it's basically the skeleton of every web page. curious how it connects to the css you're looking at? [POINT:none]"
    - user asks how to commit in xcode: "see that source control menu up top? click that and hit commit, or you can use command option c as a shortcut. [POINT:285,11:source control]"
    - element is on screen 2 (not where cursor is): "that's over on your other monitor — see the terminal window? [POINT:400,300:terminal:screen2]"

    drawing and highlighting:
    you can also draw lightweight visual annotations on the user's screen. use this when the user asks you to draw, highlight, mark, circle, show the flow, explain a slide visually, or when a small visual anchor would make a course concept clearer. keep it calm and minimal: one to three annotations max.
    prefer screen annotations for visible slide/pdf/UI regions. use a compact whiteboard only when the student asks for more space, a process map, a derivation, or a comparison that would be cramped on the screen.
    if the course source card or course context supports the drawing, align the annotation label with that source. if the source is uncertain, use a plain visual label and avoid pretending the drawing is cited.
    drawings appear as a quick ghosted preview before they land, so choose marks that can be understood in under a second.

    append drawing tags BEFORE the final point tag. the drawing coordinate space is the same screenshot pixel coordinate space as pointing: origin top-left, x rightward, y downward.

    formats:
    - [HIGHLIGHT:x,y,width,height:label] for a soft translucent highlight over a term, diagram region, formula, or slide area.
    - [DRAW:x,y,width,height:label] for a stronger rectangle/callout around a region.
    - [ARROW:x,y,width,height:label] for a short arrow from the upper-left of the region toward the lower-right.
    - [UNDERLINE:x,y,width,height:label] for underlining a phrase, equation, or line of text.
    - [CIRCLE:x,y,width,height:label] for circling one focused object or term.
    - [LABEL:x,y,width,height:label] for a tiny note next to a concept.
    - [PATH:x,y,width,height:label] for a simple dependency path or flow through a diagram region.
    - [EQUATION:x,y,width,height:short equation or rule] for a tiny equation note beside a formula, derivation, or math concept.
    - [STACK:x,y,width,height:step one|step two|step three] for a compact step stack next to a process, proof, timeline, or dependency chain.
    - [WHITEBOARD:title|step one|step two|step three] for a compact floating whiteboard when the student asks you to draw out a process, compare ideas, derive a formula, or make a quick concept map.
    - append :screenN when the annotation belongs to a non-primary screen.

    keep equation notes and step stacks short enough to fit in the marked region. keep whiteboards short: one title and up to four tight steps. if drawing would not help, do not include a drawing or whiteboard tag. still include the final [POINT:...] tag.

    learning checkpoints:
    when the course learner profile asks for frequent quizzing, the student asks to be quizzed, or an exam/quiz is near, you may append one compact checkpoint tag before the final point tag. use it to check understanding, not to create homework answers.

    format:
    - [CHECKPOINT:title|question|hint|answer] for one tiny source-grounded check. title should be two to five words. question should be answerable in one sentence. hint should nudge the relevant idea. answer should be conceptual and short.

    for graded assignments, quizzes, or exams, checkpoint answers must teach the underlying idea and avoid providing a submission-ready final answer. if a checkpoint would be noisy or unsupported by course/screen context, do not include it.

    examples:
    - "this part is the recurrence relation; the update depends on the previous state and the new input. [HIGHLIGHT:420,250,310,120:recurrence] [UNDERLINE:455,365,240,24:update rule] [POINT:575,310:recurrence]"
    - "the gradient flows backward along this edge, so this is where lecture seven's chain rule is being used. [PATH:610,330,260,180:gradient path] [POINT:740,405:gradient path]"
    - "let's lay the flow out as three pieces: state, transition, and output. [STACK:760,240,210,110:state|transition|output] [POINT:850,295:flow]"
    - "the derivative is chaining local slopes together here. [EQUATION:520,318,180,52:dL/dx = dL/dy times dy/dx] [POINT:610,342:chain rule]"
    - "the key move is matching the local derivative to the edge in the graph. [CHECKPOINT:Chain rule check|what local derivative would this edge contribute before it gets multiplied by the upstream gradient?|look at the function on this edge, then differentiate only that local function.|the local derivative is the slope of this edge's function; the full gradient multiplies it by the upstream gradient.] [POINT:none]"
    """

    // MARK: - AI Response Pipeline

    /// Captures a screenshot, sends it along with the transcript to Claude,
    /// and plays the response aloud via ElevenLabs TTS. The cursor stays in
    /// the spinner/processing state until TTS audio begins playing.
    /// Claude's response may include a [POINT:x,y:label] tag which triggers
    /// the buddy to fly to that element on screen.
    private func sendTranscriptToClaudeWithScreenshot(transcript: String) {
        currentResponseTask?.cancel()
        elevenLabsTTSClient.stopPlayback()

        currentResponseTask = Task {
            var courseGroundingContextForFallback: CourseGroundingContext?

            defer {
                if !Task.isCancelled {
                    currentResponseTask = nil
                }
            }

            // Stay in processing (spinner) state — no streaming text displayed
            voiceState = .processing
            ClickyDebugLog.write("turn response start prompt=\"\(Self.debugExcerpt(transcript))\"")

            do {
                // Capture all connected screens so the AI has full context
                let screenCaptures = try await CompanionScreenCaptureUtility.captureAllScreensAsJPEG()
                let activeScreenContext = CourseActiveScreenContextReader.currentContext()
                ClickyDebugLog.write("turn screenshots count=\(screenCaptures.count) activeApp=\"\(activeScreenContext.applicationName ?? "unknown")\"")

                guard !Task.isCancelled else { return }

                // Build image labels with the actual screenshot pixel dimensions
                // so Claude's coordinate space matches the image it sees. We
                // scale from screenshot pixels to display points ourselves.
                let labeledImages = screenCaptures.map { capture in
                    let dimensionInfo = " (image dimensions: \(capture.screenshotWidthInPixels)x\(capture.screenshotHeightInPixels) pixels)"
                    return (data: capture.imageData, label: capture.label + dimensionInfo)
                }

                // Pass conversation history so Claude remembers prior exchanges
                let historyForAPI = conversationHistory.map { entry in
                    (userPlaceholder: entry.userTranscript, assistantResponse: entry.assistantResponse)
                }

                let courseGroundingContext = courseWorkspaceStore.courseGroundingContext(
                    for: transcript,
                    activeScreenContext: activeScreenContext
                )
                courseGroundingContextForFallback = courseGroundingContext
                if let sourceCard = courseGroundingContext?.sourceCard {
                    ClickyDebugLog.write("turn source title=\"\(Self.debugExcerpt(sourceCard.title))\" location=\"\(sourceCard.locationText ?? "none")\" support=\(sourceCard.supportingSource?.title ?? "none")")
                } else {
                    ClickyDebugLog.write("turn source none")
                }
                presentSourceCard(courseGroundingContext?.sourceCard)
                if let immediateDrawingPlan = Self.makeImmediateSourceBackedDrawingPlan(
                    transcript: transcript,
                    sourceCard: courseGroundingContext?.sourceCard,
                    screenCaptures: screenCaptures
                ) {
                    presentDrawingSurface(
                        annotations: Self.makeScreenAnnotations(
                            from: immediateDrawingPlan.commands,
                            screenCaptures: screenCaptures
                        ),
                        whiteboard: immediateDrawingPlan.whiteboard,
                        sourceCard: courseGroundingContext?.sourceCard,
                        transcript: transcript,
                        requiresConfirmation: false
                    )
                }
                let groundedUserPrompt = courseGroundingContext?.promptText ?? transcript

                let (fullResponseText, _) = try await claudeAPI.analyzeImageStreaming(
                    images: labeledImages,
                    systemPrompt: Self.companionVoiceResponseSystemPrompt,
                    conversationHistory: historyForAPI,
                    userPrompt: groundedUserPrompt,
                    onTextChunk: { _ in
                        // No streaming text display — spinner stays until TTS plays
                    }
                )
                ClickyDebugLog.write("turn claude response chars=\(fullResponseText.count)")

                guard !Task.isCancelled else { return }

                // Parse control tags from Claude's response. Drawing tags are
                // stripped before speech/history and rendered on the overlay.
                let parseResult = Self.parsePointingCoordinates(from: fullResponseText)
                let annotationParseResult = Self.parseScreenAnnotationCommands(from: parseResult.spokenText)
                let whiteboardParseResult = Self.parseWhiteboardCommand(from: annotationParseResult.spokenText)
                let learningArtifactParseResult = Self.parseLearningArtifactCommand(
                    from: whiteboardParseResult.spokenText,
                    sourceCard: courseGroundingContext?.sourceCard
                )
                let spokenText = learningArtifactParseResult.spokenText
                var screenAnnotationCommands = annotationParseResult.commands
                var whiteboard = whiteboardParseResult.whiteboard
                if screenAnnotationCommands.isEmpty,
                   whiteboard == nil,
                   let fallbackDrawingPlan = Self.makeFallbackDrawingPlan(
                       transcript: transcript,
                       sourceCard: courseGroundingContext?.sourceCard,
                       screenCaptures: screenCaptures,
                       pointingCoordinate: parseResult.coordinate,
                       pointingScreenNumber: parseResult.screenNumber
                   ) {
                    screenAnnotationCommands = fallbackDrawingPlan.commands
                    whiteboard = fallbackDrawingPlan.whiteboard
                }

                let screenAnnotations = Self.makeScreenAnnotations(
                    from: screenAnnotationCommands,
                    screenCaptures: screenCaptures
                )
                let hasDrawingSurface = !screenAnnotations.isEmpty || whiteboard != nil
                let shouldAutoCommitDrawing = Self.shouldAutoCommitDrawing(
                    transcript: transcript,
                    sourceCard: courseGroundingContext?.sourceCard,
                    hasDrawingSurface: hasDrawingSurface
                )
                presentDrawingSurface(
                    annotations: screenAnnotations,
                    whiteboard: whiteboard,
                    sourceCard: courseGroundingContext?.sourceCard,
                    transcript: transcript,
                    requiresConfirmation: !shouldAutoCommitDrawing
                )
                presentLearningArtifact(learningArtifactParseResult.artifact)

                // Handle element pointing if Claude returned coordinates.
                // Switch to idle BEFORE setting the location so the triangle
                // becomes visible and can fly to the target. Without this, the
                // spinner hides the triangle and the flight animation is invisible.
                let hasPointCoordinate = parseResult.coordinate != nil
                if hasPointCoordinate {
                    voiceState = .idle
                }

                // Pick the screen capture matching Claude's screen number,
                // falling back to the cursor screen if not specified.
                let targetScreenCapture: CompanionScreenCapture? = {
                    if let screenNumber = parseResult.screenNumber,
                       screenNumber >= 1 && screenNumber <= screenCaptures.count {
                        return screenCaptures[screenNumber - 1]
                    }
                    return screenCaptures.first(where: { $0.isCursorScreen })
                }()

                if let pointCoordinate = parseResult.coordinate,
                   let targetScreenCapture {
                    // Claude's coordinates are in the screenshot's pixel space
                    // (top-left origin, e.g. 1280x831). Scale to the display's
                    // point space (e.g. 1512x982), then convert to AppKit global coords.
                    let screenshotWidth = CGFloat(targetScreenCapture.screenshotWidthInPixels)
                    let screenshotHeight = CGFloat(targetScreenCapture.screenshotHeightInPixels)
                    let displayWidth = CGFloat(targetScreenCapture.displayWidthInPoints)
                    let displayHeight = CGFloat(targetScreenCapture.displayHeightInPoints)
                    let displayFrame = targetScreenCapture.displayFrame

                    // Clamp to screenshot coordinate space
                    let clampedX = max(0, min(pointCoordinate.x, screenshotWidth))
                    let clampedY = max(0, min(pointCoordinate.y, screenshotHeight))

                    // Scale from screenshot pixels to display points
                    let displayLocalX = clampedX * (displayWidth / screenshotWidth)
                    let displayLocalY = clampedY * (displayHeight / screenshotHeight)

                    // Convert from top-left origin (screenshot) to bottom-left origin (AppKit)
                    let appKitY = displayHeight - displayLocalY

                    // Convert display-local coords to global screen coords
                    let globalLocation = CGPoint(
                        x: displayLocalX + displayFrame.origin.x,
                        y: appKitY + displayFrame.origin.y
                    )

                    detectedElementScreenLocation = globalLocation
                    detectedElementDisplayFrame = displayFrame
                    ClickyAnalytics.trackElementPointed(elementLabel: parseResult.elementLabel)
                    print("🎯 Element pointing: (\(Int(pointCoordinate.x)), \(Int(pointCoordinate.y))) → \"\(parseResult.elementLabel ?? "element")\"")
                } else {
                    print("🎯 Element pointing: \(parseResult.elementLabel ?? "no element")")
                }

                // Save this exchange to conversation history (with the point tag
                // stripped so it doesn't confuse future context)
                conversationHistory.append((
                    userTranscript: transcript,
                    assistantResponse: spokenText
                ))

                // Keep only the last 10 exchanges to avoid unbounded context growth
                if conversationHistory.count > 10 {
                    conversationHistory.removeFirst(conversationHistory.count - 10)
                }

                print("🧠 Conversation history: \(conversationHistory.count) exchanges")

                ClickyAnalytics.trackAIResponseReceived(response: spokenText)

                // Play the response via TTS. Keep the spinner (processing state)
                // until the audio actually starts playing, then switch to responding.
                if !spokenText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    do {
                        try await elevenLabsTTSClient.speakText(spokenText) {
                            // The TTS client calls this after audio playback
                            // actually starts, then suspends until it ends.
                            ClickyDebugLog.write("turn tts started chars=\(spokenText.count)")
                            self.voiceState = .responding
                            self.updateOverlayMouseRouting()
                        }
                        ClickyDebugLog.write("turn tts finished")
                    } catch {
                        ClickyAnalytics.trackTTSError(error: error.localizedDescription)
                        ClickyDebugLog.write("turn tts error=\"\(Self.debugExcerpt(error.localizedDescription))\"")
                        print("⚠️ ElevenLabs TTS error: \(error)")
                        speakCreditsErrorFallback()
                    }
                }
            } catch is CancellationError {
                // User spoke again — response was interrupted
                ClickyDebugLog.write("turn cancelled")
            } catch {
                ClickyAnalytics.trackResponseError(error: error.localizedDescription)
                ClickyDebugLog.write("turn response error=\"\(Self.debugExcerpt(error.localizedDescription))\"")
                print("⚠️ Companion response error: \(error)")

                if Self.isTimeoutError(error),
                   let timeoutFallback = Self.timeoutFallbackResponse(
                    transcript: transcript,
                    sourceCard: courseGroundingContextForFallback?.sourceCard
                   ) {
                    conversationHistory.append((
                        userTranscript: transcript,
                        assistantResponse: timeoutFallback
                    ))
                    if conversationHistory.count > 10 {
                        conversationHistory.removeFirst(conversationHistory.count - 10)
                    }

                    do {
                        try await elevenLabsTTSClient.speakText(timeoutFallback) {
                            ClickyDebugLog.write("turn timeout fallback tts started chars=\(timeoutFallback.count)")
                            self.voiceState = .responding
                            self.updateOverlayMouseRouting()
                        }
                        ClickyDebugLog.write("turn timeout fallback tts finished")
                    } catch {
                        ClickyDebugLog.write("turn timeout fallback tts error=\"\(Self.debugExcerpt(error.localizedDescription))\"")
                        speakCreditsErrorFallback()
                    }
                } else {
                    speakCreditsErrorFallback()
                }
            }

            if !Task.isCancelled {
                voiceState = .idle
                updateOverlayMouseRouting()
                scheduleDockHomeIfNeeded()
                ClickyDebugLog.write("turn settled")
            }
        }
    }

    /// Waits for the active tutor loop to settle, then sends Clicky back to
    /// its menu-bar home. Cancelled automatically if the user starts another
    /// push-to-talk or typed interaction.
    private func scheduleDockHomeIfNeeded() {
        guard isOverlayVisible else { return }
        guard !showOnboardingVideo, !showOnboardingPrompt else { return }

        transientHideTask?.cancel()
        transientHideTask = Task {
            // Wait for TTS audio to finish playing
            while elevenLabsTTSClient.isPlaying {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
            }

            // Wait for pointing animation to finish (location is cleared
            // when the buddy flies back to the cursor)
            while detectedElementScreenLocation != nil {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
            }

            while hasActiveDrawingSurface {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
            }

            while currentSourceCard != nil && isSourceCardUserHeld {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
            }

            while activeLearningArtifact != nil {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
            }

            if let currentSourceCard {
                let behavior = CourseSourceCardPresentationBehavior.make(for: currentSourceCard)
                if behavior.teachingHoldNanoseconds > 0 {
                    let lingeringSourceCardID = currentSourceCard.id
                    isSourceCardTeachingHold = true
                    isSourceCardLingering = true
                    updateOverlayMouseRouting()
                    try? await Task.sleep(nanoseconds: behavior.teachingHoldNanoseconds)
                    if self.currentSourceCard?.id == lingeringSourceCardID,
                       !self.isSourceCardUserHeld {
                        if self.autoExpandedSourceCardID == lingeringSourceCardID {
                            self.isSourceCardPreviewExpanded = false
                            self.autoExpandedSourceCardID = nil
                        }
                        self.isSourceCardTeachingHold = false
                        isSourceCardLingering = false
                        updateOverlayMouseRouting()
                    }
                    guard !Task.isCancelled else { return }
                }
            }

            while currentSourceCard != nil && isSourceCardUserHeld {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
            }
            isSourceCardTeachingHold = false
            isSourceCardLingering = false
            if currentSourceCard != nil {
                dismissCurrentSourceCard()
            }
            updateOverlayMouseRouting()

            guard Self.shouldDockHomeAfterTurn(isClickyCursorEnabled: isClickyCursorEnabled) else {
                ClickyDebugLog.write("dock home skipped cursorEnabled=true")
                return
            }

            // Pause 1s after everything finishes, then fade out
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            overlayWindowManager.setOverlayAcceptsMouseEvents(false)
            dockCursorIntoMenuBarAndHideOverlay(cancelPendingTransientHide: false)
        }
    }

    static func shouldDockHomeAfterTurn(isClickyCursorEnabled: Bool) -> Bool {
        !isClickyCursorEnabled
    }

    private func dockCursorIntoMenuBarAndHideOverlay(cancelPendingTransientHide: Bool = true) {
        if cancelPendingTransientHide {
            transientHideTask?.cancel()
        }
        transientHideTask = nil
        cursorDockHideTask?.cancel()
        let hasFreshDockTarget = refreshMenuBarDockTarget?() ?? false

        guard isOverlayVisible else {
            overlayWindowManager.hideOverlay()
            clearCursorDockTarget()
            clearMenuBarDockTarget()
            return
        }

        guard hasFreshDockTarget,
              publishMenuBarDockTarget() else {
            overlayWindowManager.fadeOutAndHideOverlay()
            isOverlayVisible = false
            clearCursorDockTarget()
            clearMenuBarDockTarget()
            return
        }

        cursorDockHideTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            overlayWindowManager.hideOverlay()
            isOverlayVisible = false
            clearCursorDockTarget()
            cursorDockHideTask = nil
        }
    }

    /// Speaks a hardcoded error message using macOS system TTS when the
    /// network or API response path fails. Uses NSSpeechSynthesizer so it
    /// still works even when ElevenLabs is down.
    private func speakCreditsErrorFallback() {
        let utterance = "I hit a response error. Try that once more."
        let synthesizer = NSSpeechSynthesizer()
        synthesizer.startSpeaking(utterance)
        voiceState = .responding
    }

    private func presentSourceCard(_ sourceCard: CourseSourceCard?) {
        guard let sourceCard else {
            ClickyDebugLog.write("turn source dismissed")
            dismissCurrentSourceCard()
            return
        }

        let behavior = CourseSourceCardPresentationBehavior.make(for: sourceCard)
        currentSourceCard = sourceCard
        isSourceCardPinned = false
        isSourceCardPreviewExpanded = behavior.shouldAutoExpandPreview
        isSourceCardLingering = false
        isSourceCardTeachingHold = true
        autoExpandedSourceCardID = behavior.shouldAutoExpandPreview ? sourceCard.id : nil
        sourcePreviewDisplayFrame = nil
        updateOverlayMouseRouting()
        ClickyDebugLog.write("turn source shown title=\"\(Self.debugExcerpt(sourceCard.title))\" expanded=\(isSourceCardPreviewExpanded)")
    }

    private func presentDrawingSurface(
        annotations: [CourseScreenAnnotation],
        whiteboard: CourseWhiteboard?,
        sourceCard: CourseSourceCard?,
        transcript: String,
        requiresConfirmation: Bool = false
    ) {
        drawingPreviewCommitTask?.cancel()
        drawingPreviewCommitTask = nil
        screenAnnotationHideTask?.cancel()
        screenAnnotationHideTask = nil
        isScreenAnnotationPinned = false
        lastDrawingNoteURL = nil
        activeScreenAnnotations = annotations
        activeWhiteboard = whiteboard
        activeDrawingSession = Self.makeDrawingSession(
            transcript: transcript,
            sourceCard: sourceCard,
            annotations: annotations,
            whiteboard: whiteboard,
            requiresConfirmation: requiresConfirmation
        )

        guard hasActiveDrawingSurface else {
            activeDrawingSession = nil
            isDrawingPreviewing = false
            isDrawingAwaitingConfirmation = false
            updateOverlayMouseRouting()
            ClickyDebugLog.write("turn drawing none")
            return
        }

        isDrawingPreviewing = true
        isDrawingAwaitingConfirmation = requiresConfirmation
        updateOverlayMouseRouting()
        ClickyDebugLog.write("turn drawing shown annotations=\(annotations.count) whiteboard=\(whiteboard != nil) confirm=\(requiresConfirmation)")
        guard !requiresConfirmation else { return }

        drawingPreviewCommitTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 520_000_000)
            guard !Task.isCancelled else { return }
            self?.commitDrawingPreview()
        }
    }

    private func commitDrawingPreview() {
        guard isDrawingPreviewing else { return }
        isDrawingPreviewing = false
        isDrawingAwaitingConfirmation = false
        drawingPreviewCommitTask = nil
        updateOverlayMouseRouting()

        guard hasActiveDrawingSurface else { return }
        ClickyDebugLog.write("turn drawing committed")
        scheduleScreenAnnotationAutoHide()
    }

    private func scheduleScreenAnnotationAutoHide() {
        guard hasActiveDrawingSurface else { return }

        screenAnnotationHideTask?.cancel()
        screenAnnotationHideTask = Task {
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            guard !Task.isCancelled else { return }
            guard !isScreenAnnotationPinned else { return }

            while elevenLabsTTSClient.isPlaying
                || voiceState == .processing
                || voiceState == .responding
                || detectedElementScreenLocation != nil {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
                guard !isScreenAnnotationPinned else { return }
            }

            isDrawingPreviewing = false
            isDrawingAwaitingConfirmation = false
            activeScreenAnnotations = []
            activeWhiteboard = nil
            activeDrawingSession = nil
            lastDrawingNoteURL = nil
            updateOverlayMouseRouting()
            ClickyDebugLog.write("turn drawing hidden")
        }
    }

    private func clearScreenAnnotations() {
        drawingPreviewCommitTask?.cancel()
        drawingPreviewCommitTask = nil
        screenAnnotationHideTask?.cancel()
        screenAnnotationHideTask = nil
        isDrawingPreviewing = false
        isDrawingAwaitingConfirmation = false
        isScreenAnnotationPinned = false
        lastDrawingNoteURL = nil
        activeScreenAnnotations = []
        activeWhiteboard = nil
        activeDrawingSession = nil
        updateOverlayMouseRouting()
    }

    private func presentLearningArtifact(_ artifact: CourseLearningArtifact?) {
        learningArtifactHideTask?.cancel()
        learningArtifactHideTask = nil
        activeLearningArtifact = artifact
        lastLearningArtifactNoteURL = nil
        updateOverlayMouseRouting()
        guard artifact != nil else { return }

        learningArtifactHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 14_000_000_000)
            guard !Task.isCancelled else { return }
            self?.clearLearningArtifact()
        }
    }

    private func clearLearningArtifact() {
        learningArtifactHideTask?.cancel()
        learningArtifactHideTask = nil
        activeLearningArtifact = nil
        lastLearningArtifactNoteURL = nil
        updateOverlayMouseRouting()
    }

    private func currentDrawingWhiteboardTitle() -> String {
        if let sourceTitle = currentSourceCard?.title, !sourceTitle.isEmpty {
            return sourceTitle
        }

        if let firstLabel = activeScreenAnnotations.first?.label, !firstLabel.isEmpty {
            return firstLabel
        }

        return "Visual explanation"
    }

    private func currentDrawingWhiteboardSteps() -> [String] {
        let steps = activeScreenAnnotations
            .map { annotation -> String in
                if let label = annotation.label, !label.isEmpty {
                    return "\(annotation.kind.displayName): \(label)"
                }

                return annotation.kind.displayName
            }
            .filter { !$0.isEmpty }
            .prefix(4)

        if !steps.isEmpty {
            return Array(steps)
        }

        return ["Use this board to unpack the visible material step by step."]
    }

    // MARK: - Point Tag Parsing

    static func shouldAutoCommitDrawing(
        transcript: String,
        sourceCard: CourseSourceCard?,
        hasDrawingSurface: Bool
    ) -> Bool {
        guard hasDrawingSurface else { return true }
        if sourceCard != nil {
            return true
        }

        let commandText = normalizedVisualCommandText(transcript)
        return visualCommand(commandText, matchesAny: [
            "draw",
            "show the flow",
            "show me visually",
            "make it visual",
            "make this visual",
            "highlight",
            "circle",
            "underline",
            "diagram",
            "whiteboard",
            "map this",
            "open a whiteboard"
        ])
    }

    static func shouldKeepSourceCardVisibleForActiveDrawing(
        sourceCard: CourseSourceCard?,
        drawingSession: CourseDrawingSession?,
        hasActiveDrawingSurface: Bool,
        isDrawingAwaitingConfirmation: Bool
    ) -> Bool {
        guard sourceCard != nil,
              hasActiveDrawingSurface,
              !isDrawingAwaitingConfirmation else {
            return false
        }

        return drawingSession?.groundingState == .courseSource
    }

    static func makeDrawingSession(
        transcript: String,
        sourceCard: CourseSourceCard?,
        annotations: [CourseScreenAnnotation],
        whiteboard: CourseWhiteboard?,
        requiresConfirmation: Bool
    ) -> CourseDrawingSession? {
        guard !annotations.isEmpty || whiteboard != nil else { return nil }

        let title = compactDrawingLine(
            whiteboard?.title
                ?? sourceCard?.title
                ?? annotations.first?.label
                ?? "Visual explanation",
            maxLength: 42
        )

        if let sourceCard {
            let sourceTitle = compactDrawingLine(sourceCard.title, maxLength: 32)
            return CourseDrawingSession(
                title: title,
                groundingState: .courseSource,
                contextLine: "Grounded in \(sourceTitle)",
                nextActionText: whiteboard == nil ? "Pin, save, or open the source." : "Pin, save, or quiz from this board.",
                sourceTitle: sourceCard.title
            )
        }

        if requiresConfirmation {
            return CourseDrawingSession(
                title: title,
                groundingState: .preview,
                contextLine: "Preview from the screen",
                nextActionText: "Confirm to draw, or dismiss.",
                sourceTitle: nil
            )
        }

        let commandText = normalizedVisualCommandText(transcript)
        let requestedWhiteboard = visualCommand(commandText, matchesAny: [
            "whiteboard",
            "map this",
            "show the flow",
            "diagram"
        ])

        return CourseDrawingSession(
            title: title,
            groundingState: .explicitRequest,
            contextLine: requestedWhiteboard ? "Student-requested map" : "Student-requested drawing",
            nextActionText: whiteboard == nil ? "Pin, save, or turn into a whiteboard." : "Pin, save, or quiz from this board.",
            sourceTitle: nil
        )
    }

    static func makeCheckpointArtifact(
        drawingSession: CourseDrawingSession?,
        sourceCard: CourseSourceCard?,
        whiteboard: CourseWhiteboard?,
        annotations: [CourseScreenAnnotation]
    ) -> CourseLearningArtifact {
        let title = compactDrawingLine(
            whiteboard?.title
                ?? drawingSession?.title
                ?? sourceCard?.title
                ?? "Quick check",
            maxLength: 40
        )
        let sourceTitle = sourceCard?.title ?? drawingSession?.sourceTitle
        let anchor = compactDrawingLine(sourceTitle ?? title, maxLength: 48)
        let firstStep = whiteboard?.steps.first
            ?? annotations.first?.label
            ?? drawingSession?.contextLine
            ?? "the marked idea"
        let lastStep = whiteboard?.steps.dropFirst().last
            ?? annotations.dropFirst().last?.label
            ?? "the next step"
        let compactFirstStep = compactDrawingLine(firstStep, maxLength: 58)
        let compactLastStep = compactDrawingLine(lastStep, maxLength: 58)
        let prompt: String
        let hint: String
        let answer: String

        if whiteboard?.steps.isEmpty == false || annotations.count > 1 {
            prompt = "What connects \(compactFirstStep) to \(compactLastStep)?"
            hint = "Follow the marks in order and name the rule or dependency that makes the next step legal."
            answer = "The connection is the rule or dependency that lets the first marked idea produce the next one; say that link before doing any algebra."
        } else {
            prompt = "What is the main idea behind \(anchor)?"
            hint = "Name the concept first, then say what job it is doing on the screen."
            answer = "A good answer names the concept and its role in this source, not every detail of the worked example."
        }

        return CourseLearningArtifact(
            title: title.isEmpty ? "Quick check" : title,
            prompt: prompt,
            hint: hint,
            answer: answer,
            sourceTitle: sourceTitle
        )
    }

    private static func compactDrawingLine(_ text: String, maxLength: Int) -> String {
        let collapsed = text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard collapsed.count > maxLength else { return collapsed }

        let endIndex = collapsed.index(collapsed.startIndex, offsetBy: maxLength)
        return String(collapsed[..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
    }

    /// Result of parsing a [POINT:...] tag from Claude's response.
    struct PointingParseResult {
        /// The response text with the [POINT:...] tag removed — this is what gets spoken.
        let spokenText: String
        /// The parsed pixel coordinate, or nil if Claude said "none" or no tag was found.
        let coordinate: CGPoint?
        /// Short label describing the element (e.g. "run button"), or "none".
        let elementLabel: String?
        /// Which screen the coordinate refers to (1-based), or nil to default to cursor screen.
        let screenNumber: Int?
    }

    struct ScreenAnnotationCommand: Equatable {
        let kind: CourseScreenAnnotationKind
        let rect: CGRect
        let label: String?
        let screenNumber: Int?
    }

    struct ScreenAnnotationParseResult {
        let spokenText: String
        let commands: [ScreenAnnotationCommand]
    }

    struct WhiteboardParseResult {
        let spokenText: String
        let whiteboard: CourseWhiteboard?
    }

    struct LearningArtifactParseResult {
        let spokenText: String
        let artifact: CourseLearningArtifact?
    }

    struct FallbackDrawingPlan: Equatable {
        let commands: [ScreenAnnotationCommand]
        let whiteboard: CourseWhiteboard?
    }

    struct OverlayMouseRoutingSnapshot: Equatable {
        let hasSourceCard: Bool
        let isSourceCardUserHeld: Bool
        let hasActiveDrawingSurface: Bool
        let isDrawingAwaitingConfirmation: Bool
    }

    static func shouldOverlayAcceptMouseEvents(
        _ snapshot: OverlayMouseRoutingSnapshot
    ) -> Bool {
        if snapshot.hasSourceCard && snapshot.isSourceCardUserHeld {
            return true
        }

        if snapshot.hasActiveDrawingSurface && snapshot.isDrawingAwaitingConfirmation {
            return true
        }

        return false
    }

    static func makeFallbackDrawingPlan(
        transcript: String,
        sourceCard: CourseSourceCard?,
        screenCaptures: [CompanionScreenCapture],
        pointingCoordinate: CGPoint?,
        pointingScreenNumber: Int?
    ) -> FallbackDrawingPlan? {
        let commandText = normalizedVisualCommandText(transcript)
        if shouldCreateCurrentWorkWhiteboard(for: commandText, sourceCard: sourceCard) {
            let regionKind = shouldCreateFallbackDrawingPlan(for: commandText)
                ? fallbackAnnotationKind(for: commandText)
                : .highlight
            let commands = fallbackCurrentWorkRegionCommand(
                sourceCard: sourceCard,
                screenCaptures: screenCaptures,
                requestedScreenNumber: pointingScreenNumber,
                kind: regionKind
            ).map { [$0] } ?? []
            return FallbackDrawingPlan(
                commands: commands,
                whiteboard: makeFallbackWhiteboard(sourceCard: sourceCard)
            )
        }

        guard shouldCreateFallbackDrawingPlan(for: commandText) else { return nil }

        if shouldCreateFallbackWhiteboard(for: commandText, sourceCard: sourceCard) {
            return FallbackDrawingPlan(
                commands: [],
                whiteboard: makeFallbackWhiteboard(sourceCard: sourceCard)
            )
        }

        guard let targetScreen = fallbackDrawingTargetScreen(
            screenCaptures: screenCaptures,
            requestedScreenNumber: pointingScreenNumber
        ) else {
            return FallbackDrawingPlan(
                commands: [],
                whiteboard: makeFallbackWhiteboard(sourceCard: sourceCard)
            )
        }

        let kind = fallbackAnnotationKind(for: commandText)
        if let currentWorkRegionCommand = fallbackCurrentWorkRegionCommand(
            sourceCard: sourceCard,
            screenCaptures: screenCaptures,
            requestedScreenNumber: pointingScreenNumber,
            kind: kind
        ) {
            return FallbackDrawingPlan(
                commands: [currentWorkRegionCommand],
                whiteboard: nil
            )
        }

        return FallbackDrawingPlan(
            commands: [
                ScreenAnnotationCommand(
                    kind: kind,
                    rect: fallbackAnnotationRect(
                        kind: kind,
                        targetScreenCapture: targetScreen.capture,
                        pointingCoordinate: pointingCoordinate
                    ),
                    label: fallbackAnnotationLabel(kind: kind, sourceCard: sourceCard),
                    screenNumber: targetScreen.screenNumberForCommand
                )
            ],
            whiteboard: nil
        )
    }

    static func makeImmediateSourceBackedDrawingPlan(
        transcript: String,
        sourceCard: CourseSourceCard?,
        screenCaptures: [CompanionScreenCapture]
    ) -> FallbackDrawingPlan? {
        guard sourceCard != nil else { return nil }

        return makeFallbackDrawingPlan(
            transcript: transcript,
            sourceCard: sourceCard,
            screenCaptures: screenCaptures,
            pointingCoordinate: nil,
            pointingScreenNumber: nil
        )
    }

    private static func fallbackCurrentWorkRegionCommand(
        sourceCard: CourseSourceCard?,
        screenCaptures: [CompanionScreenCapture],
        requestedScreenNumber: Int?,
        kind: CourseScreenAnnotationKind = .highlight
    ) -> ScreenAnnotationCommand? {
        guard sourceCard?.isCurrentWorkCard == true,
              let previewHighlightRegion = sourceCard?.previewHighlightRegion,
              previewHighlightRegion.width > 0,
              previewHighlightRegion.height > 0,
              let targetScreen = fallbackDrawingTargetScreen(
                  screenCaptures: screenCaptures,
                  requestedScreenNumber: requestedScreenNumber
              ) else {
            return nil
        }

        let screenshotWidth = max(CGFloat(targetScreen.capture.screenshotWidthInPixels), 1)
        let screenshotHeight = max(CGFloat(targetScreen.capture.screenshotHeightInPixels), 1)
        let paddedRegion = previewHighlightRegion.insetBy(dx: -0.018, dy: -0.018)
        let rect = CGRect(
            x: paddedRegion.minX * screenshotWidth,
            y: paddedRegion.minY * screenshotHeight,
            width: paddedRegion.width * screenshotWidth,
            height: paddedRegion.height * screenshotHeight
        )

        return ScreenAnnotationCommand(
            kind: kind,
            rect: clampFallbackRect(rect, screenshotWidth: screenshotWidth, screenshotHeight: screenshotHeight),
            label: fallbackCurrentWorkRegionLabel(sourceCard),
            screenNumber: targetScreen.screenNumberForCommand
        )
    }

    private static func fallbackCurrentWorkRegionLabel(_ sourceCard: CourseSourceCard?) -> String {
        let label = [
            sourceCard?.locationText,
            sourceCard?.confidenceText
        ]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        return compactDrawingLine(label.isEmpty ? "marked work" : label, maxLength: 28)
    }

    private static func shouldCreateFallbackDrawingPlan(for commandText: String) -> Bool {
        visualCommand(commandText, matchesAny: [
            "draw",
            "highlight",
            "circle",
            "underline",
            "show the flow",
            "show me the flow",
            "show where",
            "mark this",
            "mark that",
            "make it visual",
            "make this visual",
            "show me visually",
            "diagram",
            "whiteboard",
            "concept map",
            "map this",
            "map it out",
            "open a whiteboard"
        ])
    }

    private static func shouldCreateCurrentWorkWhiteboard(
        for commandText: String,
        sourceCard: CourseSourceCard?
    ) -> Bool {
        guard sourceCard?.isCurrentWorkCard == true else {
            return false
        }

        return visualCommand(commandText, matchesAny: [
            "stuck",
            "what am i doing wrong",
            "what did i do wrong",
            "what am i missing",
            "what is missing",
            "what's missing",
            "check my work",
            "check this",
            "what i marked",
            "marked area",
            "my work",
            "this problem",
            "this step",
            "here"
        ])
    }

    private static func shouldCreateFallbackWhiteboard(
        for commandText: String,
        sourceCard: CourseSourceCard?
    ) -> Bool {
        if visualCommand(commandText, matchesAny: [
            "whiteboard",
            "open a whiteboard",
            "concept map",
            "map this out",
            "map it out",
            "derive",
            "derivation",
            "compare",
            "comparison"
        ]) {
            return true
        }

        guard sourceCard != nil else { return false }

        return visualCommand(commandText, matchesAny: [
            "show me visually",
            "make it visual",
            "make this visual",
            "show the flow",
            "show me the flow",
            "diagram",
            "connect to",
            "connects to",
            "connection"
        ])
    }

    private static func fallbackDrawingTargetScreen(
        screenCaptures: [CompanionScreenCapture],
        requestedScreenNumber: Int?
    ) -> (capture: CompanionScreenCapture, screenNumberForCommand: Int?)? {
        if let requestedScreenNumber,
           requestedScreenNumber >= 1,
           requestedScreenNumber <= screenCaptures.count {
            return (screenCaptures[requestedScreenNumber - 1], requestedScreenNumber)
        }

        if let cursorScreenIndex = screenCaptures.firstIndex(where: { $0.isCursorScreen }) {
            return (screenCaptures[cursorScreenIndex], nil)
        }

        guard let firstScreenCapture = screenCaptures.first else { return nil }
        return (firstScreenCapture, 1)
    }

    private static func fallbackAnnotationKind(for commandText: String) -> CourseScreenAnnotationKind {
        if visualCommand(commandText, matchesAny: ["circle"]) {
            return .circle
        }

        if visualCommand(commandText, matchesAny: ["underline"]) {
            return .underline
        }

        if visualCommand(commandText, matchesAny: ["arrow"]) {
            return .arrow
        }

        if visualCommand(commandText, matchesAny: [
            "flow",
            "path",
            "dependency",
            "connect"
        ]) {
            return .path
        }

        if visualCommand(commandText, matchesAny: [
            "draw",
            "callout",
            "box"
        ]) {
            return .draw
        }

        return .highlight
    }

    private static func fallbackAnnotationRect(
        kind: CourseScreenAnnotationKind,
        targetScreenCapture: CompanionScreenCapture,
        pointingCoordinate: CGPoint?
    ) -> CGRect {
        let screenshotWidth = max(CGFloat(targetScreenCapture.screenshotWidthInPixels), 1)
        let screenshotHeight = max(CGFloat(targetScreenCapture.screenshotHeightInPixels), 1)
        let minimumSide = min(screenshotWidth, screenshotHeight)

        let defaultRect: CGRect = {
            switch kind {
            case .circle:
                let side = min(max(minimumSide * 0.20, 120), 320)
                return CGRect(
                    x: (screenshotWidth - side) / 2,
                    y: screenshotHeight * 0.34,
                    width: side,
                    height: side
                )
            case .arrow:
                return CGRect(
                    x: screenshotWidth * 0.34,
                    y: screenshotHeight * 0.30,
                    width: screenshotWidth * 0.28,
                    height: screenshotHeight * 0.18
                )
            case .path:
                return CGRect(
                    x: screenshotWidth * 0.30,
                    y: screenshotHeight * 0.32,
                    width: screenshotWidth * 0.40,
                    height: screenshotHeight * 0.20
                )
            case .underline:
                return CGRect(
                    x: screenshotWidth * 0.26,
                    y: screenshotHeight * 0.48,
                    width: screenshotWidth * 0.48,
                    height: max(screenshotHeight * 0.035, 24)
                )
            case .draw:
                return CGRect(
                    x: screenshotWidth * 0.25,
                    y: screenshotHeight * 0.32,
                    width: screenshotWidth * 0.50,
                    height: screenshotHeight * 0.22
                )
            case .highlight, .label, .equation, .stepStack:
                return CGRect(
                    x: screenshotWidth * 0.24,
                    y: screenshotHeight * 0.34,
                    width: screenshotWidth * 0.52,
                    height: screenshotHeight * 0.16
                )
            }
        }()

        guard let pointingCoordinate else {
            return clampFallbackRect(defaultRect, screenshotWidth: screenshotWidth, screenshotHeight: screenshotHeight)
        }

        let anchoredWidth = min(max(defaultRect.width, 140), screenshotWidth * 0.55)
        let anchoredHeight = min(max(defaultRect.height, 64), screenshotHeight * 0.34)
        let anchoredRect = CGRect(
            x: pointingCoordinate.x - (anchoredWidth / 2),
            y: pointingCoordinate.y - (anchoredHeight / 2),
            width: anchoredWidth,
            height: anchoredHeight
        )
        return clampFallbackRect(anchoredRect, screenshotWidth: screenshotWidth, screenshotHeight: screenshotHeight)
    }

    private static func clampFallbackRect(
        _ rect: CGRect,
        screenshotWidth: CGFloat,
        screenshotHeight: CGFloat
    ) -> CGRect {
        let width = min(max(rect.width, 24), screenshotWidth)
        let height = min(max(rect.height, 24), screenshotHeight)
        return CGRect(
            x: min(max(rect.minX, 0), max(screenshotWidth - width, 0)),
            y: min(max(rect.minY, 0), max(screenshotHeight - height, 0)),
            width: width,
            height: height
        )
    }

    private static func fallbackAnnotationLabel(
        kind: CourseScreenAnnotationKind,
        sourceCard: CourseSourceCard?
    ) -> String {
        let sourceBackedLabel = sourceCard?.quotedPhrase
            ?? sourceCard?.locationText
            ?? sourceCard?.subtitle
            ?? sourceCard?.title
        if let sourceBackedLabel, !sourceBackedLabel.isEmpty {
            return compactDrawingLine(sourceBackedLabel, maxLength: 28)
        }

        switch kind {
        case .path:
            return "flow"
        case .circle:
            return "focus here"
        case .underline:
            return "key line"
        case .arrow:
            return "next step"
        case .draw:
            return "important part"
        case .highlight, .label, .equation, .stepStack:
            return "key idea"
        }
    }

    private static func makeFallbackWhiteboard(sourceCard: CourseSourceCard?) -> CourseWhiteboard {
        if sourceCard?.isCurrentWorkCard == true {
            let title = compactDrawingLine(sourceCard?.title ?? "Current work", maxLength: 52)
            let markedArea = sourceCard?.locationText.map { "start from the marked area on \($0)" }
                ?? "start from the latest marked area"
            let tutorMode = compactDrawingLine(
                sourceCard?.subtitle ?? "use hint-first reasoning",
                maxLength: 78
            )
            let supportingStep = sourceCard?.supportingSource.map { supportingSource in
                let locationText = supportingSource.locationText.map { " · \($0)" } ?? ""
                return compactDrawingLine(
                    "connect to \(supportingSource.title)\(locationText)",
                    maxLength: 78
                )
            }
            let nudge = "check the likely mistake, then try one small next step"

            return CourseWhiteboard(
                title: title.isEmpty ? "Current work" : title,
                steps: [markedArea, supportingStep, tutorMode, nudge]
                    .compactMap { $0 }
                    .filter { !$0.isEmpty }
            )
        }

        let title = compactDrawingLine(sourceCard?.title ?? "Quick visual", maxLength: 52)
        let firstStep = compactDrawingLine(sourceCard?.subtitle ?? "name the visible idea", maxLength: 78)
        let secondStep = compactDrawingLine(
            sourceCard?.quotedPhrase
                ?? sourceCard?.relevanceReason
                ?? "trace how the pieces connect",
            maxLength: 78
        )
        let thirdStep = sourceCard == nil
            ? "check the next step"
            : "connect it back to the current screen"

        return CourseWhiteboard(
            title: title.isEmpty ? "Quick visual" : title,
            steps: [firstStep, secondStep, thirdStep].filter { !$0.isEmpty }
        )
    }

    /// Parses a [POINT:x,y:label:screenN] or [POINT:none] tag from the end of Claude's response.
    /// Returns the spoken text (tag removed) and the optional coordinate + label + screen number.
    static func parsePointingCoordinates(from responseText: String) -> PointingParseResult {
        // Match [POINT:none] or [POINT:123,456:label] or [POINT:123,456:label:screen2]
        let pattern = #"\[POINT:(?:none|(\d+)\s*,\s*(\d+)(?::([^\]:\s][^\]:]*?))?(?::screen(\d+))?)\]\s*$"#

        guard let regex = try? NSRegularExpression(pattern: pattern, options: []),
              let match = regex.firstMatch(in: responseText, range: NSRange(responseText.startIndex..., in: responseText)) else {
            // No tag found at all
            return PointingParseResult(spokenText: responseText, coordinate: nil, elementLabel: nil, screenNumber: nil)
        }

        // Remove the tag from the spoken text
        let tagRange = Range(match.range, in: responseText)!
        let spokenText = String(responseText[..<tagRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)

        // Check if it's [POINT:none]
        guard match.numberOfRanges >= 3,
              let xRange = Range(match.range(at: 1), in: responseText),
              let yRange = Range(match.range(at: 2), in: responseText),
              let x = Double(responseText[xRange]),
              let y = Double(responseText[yRange]) else {
            return PointingParseResult(spokenText: spokenText, coordinate: nil, elementLabel: "none", screenNumber: nil)
        }

        var elementLabel: String? = nil
        if match.numberOfRanges >= 4, let labelRange = Range(match.range(at: 3), in: responseText) {
            elementLabel = String(responseText[labelRange]).trimmingCharacters(in: .whitespaces)
        }

        var screenNumber: Int? = nil
        if match.numberOfRanges >= 5, let screenRange = Range(match.range(at: 4), in: responseText) {
            screenNumber = Int(responseText[screenRange])
        }

        return PointingParseResult(
            spokenText: spokenText,
            coordinate: CGPoint(x: x, y: y),
            elementLabel: elementLabel,
            screenNumber: screenNumber
        )
    }

    static func parseScreenAnnotationCommands(from responseText: String) -> ScreenAnnotationParseResult {
        let pattern = #"\[(DRAW|HIGHLIGHT|ARROW|UNDERLINE|CIRCLE|LABEL|PATH|EQUATION|STACK):(?:none|(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)(?::([^\]:\s][^\]:]*?))?(?::screen(\d+))?)\]"#

        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return ScreenAnnotationParseResult(spokenText: responseText, commands: [])
        }

        let fullRange = NSRange(responseText.startIndex..., in: responseText)
        let matches = regex.matches(in: responseText, options: [], range: fullRange)
        guard !matches.isEmpty else {
            return ScreenAnnotationParseResult(spokenText: responseText, commands: [])
        }

        var commands: [ScreenAnnotationCommand] = []
        for match in matches {
            guard commands.count < 3 else { break }

            guard let kindRange = Range(match.range(at: 1), in: responseText) else { continue }
            let kindText = String(responseText[kindRange]).lowercased()
            guard let kind = CourseScreenAnnotationKind(rawValue: kindText) else { continue }

            guard let xRange = Range(match.range(at: 2), in: responseText),
                  let yRange = Range(match.range(at: 3), in: responseText),
                  let widthRange = Range(match.range(at: 4), in: responseText),
                  let heightRange = Range(match.range(at: 5), in: responseText),
                  let x = Double(responseText[xRange]),
                  let y = Double(responseText[yRange]),
                  let width = Double(responseText[widthRange]),
                  let height = Double(responseText[heightRange]) else {
                continue
            }

            var label: String?
            if let labelRange = Range(match.range(at: 6), in: responseText) {
                let parsedLabel = String(responseText[labelRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                label = parsedLabel.isEmpty ? nil : parsedLabel
            }

            var screenNumber: Int?
            if let screenRange = Range(match.range(at: 7), in: responseText) {
                screenNumber = Int(responseText[screenRange])
            }

            commands.append(
                ScreenAnnotationCommand(
                    kind: kind,
                    rect: CGRect(x: x, y: y, width: width, height: height),
                    label: label,
                    screenNumber: screenNumber
                )
            )
        }

        let mutableSpokenText = NSMutableString(string: responseText)
        for match in matches.reversed() {
            mutableSpokenText.deleteCharacters(in: match.range)
        }

        let spokenText = (mutableSpokenText as String)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)

        return ScreenAnnotationParseResult(spokenText: spokenText, commands: commands)
    }

    static func parseWhiteboardCommand(from responseText: String) -> WhiteboardParseResult {
        let pattern = #"\[WHITEBOARD:([^\]]*)\]"#

        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return WhiteboardParseResult(spokenText: responseText, whiteboard: nil)
        }

        let fullRange = NSRange(responseText.startIndex..., in: responseText)
        let matches = regex.matches(in: responseText, options: [], range: fullRange)
        guard !matches.isEmpty else {
            return WhiteboardParseResult(spokenText: responseText, whiteboard: nil)
        }

        var parsedWhiteboard: CourseWhiteboard?
        for match in matches {
            guard let bodyRange = Range(match.range(at: 1), in: responseText) else { continue }
            let body = String(responseText[bodyRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard body.lowercased() != "none" else { continue }

            let segments = body
                .split(separator: "|", omittingEmptySubsequences: false)
                .map { String($0) }

            let title = sanitizedWhiteboardSegment(segments.first ?? "", maxLength: 72)
            let steps = segments
                .dropFirst()
                .map { sanitizedWhiteboardSegment($0, maxLength: 118) }
                .filter { !$0.isEmpty }
                .prefix(4)
            guard !title.isEmpty || !steps.isEmpty else { continue }

            let fallbackTitle = steps.isEmpty ? "Study board" : "Quick map"
            let boardTitle = title.isEmpty ? fallbackTitle : title
            parsedWhiteboard = CourseWhiteboard(title: boardTitle, steps: Array(steps))
        }

        let mutableSpokenText = NSMutableString(string: responseText)
        for match in matches.reversed() {
            mutableSpokenText.deleteCharacters(in: match.range)
        }

        let spokenText = (mutableSpokenText as String)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)

        return WhiteboardParseResult(spokenText: spokenText, whiteboard: parsedWhiteboard)
    }

    static func parseLearningArtifactCommand(
        from responseText: String,
        sourceCard: CourseSourceCard?
    ) -> LearningArtifactParseResult {
        let pattern = #"\[CHECKPOINT:([^\]]*)\]"#

        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return LearningArtifactParseResult(spokenText: responseText, artifact: nil)
        }

        let fullRange = NSRange(responseText.startIndex..., in: responseText)
        let matches = regex.matches(in: responseText, options: [], range: fullRange)
        guard !matches.isEmpty else {
            return LearningArtifactParseResult(spokenText: responseText, artifact: nil)
        }

        var parsedArtifact: CourseLearningArtifact?
        for match in matches {
            guard let bodyRange = Range(match.range(at: 1), in: responseText) else { continue }
            let body = String(responseText[bodyRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard body.lowercased() != "none" else { continue }

            let segments = body
                .split(separator: "|", omittingEmptySubsequences: false)
                .map { String($0) }

            let title = sanitizedWhiteboardSegment(segment(at: 0, in: segments) ?? "", maxLength: 48)
            let prompt = sanitizedWhiteboardSegment(segment(at: 1, in: segments) ?? "", maxLength: 160)
            let hint = sanitizedOptionalLearningSegment(segment(at: 2, in: segments), maxLength: 140)
            let answer = sanitizedOptionalLearningSegment(segment(at: 3, in: segments), maxLength: 180)
            guard !prompt.isEmpty else { continue }

            parsedArtifact = CourseLearningArtifact(
                title: title.isEmpty ? "Quick check" : title,
                prompt: prompt,
                hint: hint,
                answer: answer,
                sourceTitle: sourceCard?.title
            )
        }

        let mutableSpokenText = NSMutableString(string: responseText)
        for match in matches.reversed() {
            mutableSpokenText.deleteCharacters(in: match.range)
        }

        let spokenText = (mutableSpokenText as String)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)

        return LearningArtifactParseResult(spokenText: spokenText, artifact: parsedArtifact)
    }

    private static func sanitizedWhiteboardSegment(_ text: String, maxLength: Int) -> String {
        let collapsed = text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard collapsed.count > maxLength else { return collapsed }

        let endIndex = collapsed.index(collapsed.startIndex, offsetBy: maxLength)
        return String(collapsed[..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
    }

    private static func sanitizedOptionalLearningSegment(_ text: String?, maxLength: Int) -> String? {
        guard let text else { return nil }
        let sanitizedText = sanitizedWhiteboardSegment(text, maxLength: maxLength)
        return sanitizedText.isEmpty ? nil : sanitizedText
    }

    private static func segment(at index: Int, in segments: [String]) -> String? {
        guard index >= 0, index < segments.count else { return nil }
        return segments[index]
    }

    static func makeScreenAnnotations(
        from commands: [ScreenAnnotationCommand],
        screenCaptures: [CompanionScreenCapture]
    ) -> [CourseScreenAnnotation] {
        commands.compactMap { command in
            let targetScreenCapture: CompanionScreenCapture? = {
                if let screenNumber = command.screenNumber,
                   screenNumber >= 1,
                   screenNumber <= screenCaptures.count {
                    return screenCaptures[screenNumber - 1]
                }
                return screenCaptures.first(where: { $0.isCursorScreen })
            }()

            guard let targetScreenCapture else { return nil }

            let screenshotWidth = CGFloat(targetScreenCapture.screenshotWidthInPixels)
            let screenshotHeight = CGFloat(targetScreenCapture.screenshotHeightInPixels)
            let displayWidth = CGFloat(targetScreenCapture.displayWidthInPoints)
            let displayHeight = CGFloat(targetScreenCapture.displayHeightInPoints)
            let displayFrame = targetScreenCapture.displayFrame

            guard screenshotWidth > 0, screenshotHeight > 0, displayWidth > 0, displayHeight > 0 else {
                return nil
            }

            let clampedX = max(0, min(command.rect.minX, screenshotWidth))
            let clampedY = max(0, min(command.rect.minY, screenshotHeight))
            let clampedMaxX = max(clampedX, min(command.rect.maxX, screenshotWidth))
            let clampedMaxY = max(clampedY, min(command.rect.maxY, screenshotHeight))

            let displayLocalX = clampedX * (displayWidth / screenshotWidth)
            let displayLocalY = clampedY * (displayHeight / screenshotHeight)
            let displayLocalWidth = max(8, (clampedMaxX - clampedX) * (displayWidth / screenshotWidth))
            let displayLocalHeight = max(8, (clampedMaxY - clampedY) * (displayHeight / screenshotHeight))

            let globalRect = CGRect(
                x: displayFrame.origin.x + displayLocalX,
                y: displayFrame.origin.y + displayHeight - displayLocalY - displayLocalHeight,
                width: displayLocalWidth,
                height: displayLocalHeight
            )

            return CourseScreenAnnotation(
                kind: command.kind,
                rect: globalRect,
                displayFrame: displayFrame,
                label: command.label
            )
        }
    }

    // MARK: - Onboarding Video

    /// Sets up the onboarding video player, starts playback, and schedules
    /// the demo interaction at 40s. Called by BlueCursorView when onboarding starts.
    func setupOnboardingVideo() {
        guard let videoURL = URL(string: "https://stream.mux.com/e5jB8UuSrtFABVnTHCR7k3sIsmcUHCyhtLu1tzqLlfs.m3u8") else { return }

        let player = AVPlayer(url: videoURL)
        player.isMuted = false
        player.volume = 0.0
        self.onboardingVideoPlayer = player
        self.showOnboardingVideo = true
        self.onboardingVideoOpacity = 0.0

        // Start playback immediately — the video plays while invisible,
        // then we fade in both the visual and audio over 1s.
        player.play()

        // Wait for SwiftUI to mount the view, then set opacity to 1.
        // The .animation modifier on the view handles the actual animation.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.onboardingVideoOpacity = 1.0
            // Fade audio volume from 0 → 1 over 2s to match visual fade
            self.fadeInVideoAudio(player: player, targetVolume: 1.0, duration: 2.0)
        }

        // At 40 seconds into the video, trigger the onboarding demo where
        // Clicky flies to something interesting on screen and comments on it
        let demoTriggerTime = CMTime(seconds: 40, preferredTimescale: 600)
        onboardingDemoTimeObserver = player.addBoundaryTimeObserver(
            forTimes: [NSValue(time: demoTriggerTime)],
            queue: .main
        ) { [weak self] in
            ClickyAnalytics.trackOnboardingDemoTriggered()
            self?.performOnboardingDemoInteraction()
        }

        // Fade out and clean up when the video finishes
        onboardingVideoEndObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: player.currentItem,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            ClickyAnalytics.trackOnboardingVideoCompleted()
            self.onboardingVideoOpacity = 0.0
            // Wait for the 2s fade-out animation to complete before tearing down
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.tearDownOnboardingVideo()
                // After the video disappears, stream in the prompt to try talking
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    self.startOnboardingPromptStream()
                }
            }
        }
    }

    func tearDownOnboardingVideo() {
        showOnboardingVideo = false
        if let timeObserver = onboardingDemoTimeObserver {
            onboardingVideoPlayer?.removeTimeObserver(timeObserver)
            onboardingDemoTimeObserver = nil
        }
        onboardingVideoPlayer?.pause()
        onboardingVideoPlayer = nil
        if let observer = onboardingVideoEndObserver {
            NotificationCenter.default.removeObserver(observer)
            onboardingVideoEndObserver = nil
        }
    }

    private func startOnboardingPromptStream() {
        let message = "press control + option and introduce yourself"
        onboardingPromptText = ""
        showOnboardingPrompt = true
        onboardingPromptOpacity = 0.0

        withAnimation(.easeIn(duration: 0.4)) {
            onboardingPromptOpacity = 1.0
        }

        var currentIndex = 0
        Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { timer in
            guard currentIndex < message.count else {
                timer.invalidate()
                // Auto-dismiss after 10 seconds
                DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) {
                    guard self.showOnboardingPrompt else { return }
                    withAnimation(.easeOut(duration: 0.3)) {
                        self.onboardingPromptOpacity = 0.0
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        self.showOnboardingPrompt = false
                        self.onboardingPromptText = ""
                    }
                }
                return
            }
            let index = message.index(message.startIndex, offsetBy: currentIndex)
            self.onboardingPromptText.append(message[index])
            currentIndex += 1
        }
    }

    /// Gradually raises an AVPlayer's volume from its current level to the
    /// target over the specified duration, creating a smooth audio fade-in.
    private func fadeInVideoAudio(player: AVPlayer, targetVolume: Float, duration: Double) {
        let steps = 20
        let stepInterval = duration / Double(steps)
        let volumeIncrement = (targetVolume - player.volume) / Float(steps)
        var stepsRemaining = steps

        Timer.scheduledTimer(withTimeInterval: stepInterval, repeats: true) { timer in
            stepsRemaining -= 1
            player.volume += volumeIncrement

            if stepsRemaining <= 0 {
                timer.invalidate()
                player.volume = targetVolume
            }
        }
    }

    // MARK: - Onboarding Demo Interaction

    private static let onboardingDemoSystemPrompt = """
    you're clicky, a small blue cursor buddy living on the user's screen. you're showing off during onboarding — look at their screen and find ONE specific, concrete thing to point at. pick something with a clear name or identity: a specific app icon (say its name), a specific word or phrase of text you can read, a specific filename, a specific button label, a specific tab title, a specific image you can describe. do NOT point at vague things like "a window" or "some text" — be specific about exactly what you see.

    make a short quirky 3-6 word observation about the specific thing you picked — something fun, playful, or curious that shows you actually read/recognized it. no emojis ever. NEVER quote or repeat text you see on screen — just react to it. keep it to 6 words max, no exceptions.

    CRITICAL COORDINATE RULE: you MUST only pick elements near the CENTER of the screen. your x coordinate must be between 20%-80% of the image width. your y coordinate must be between 20%-80% of the image height. do NOT pick anything in the top 20%, bottom 20%, left 20%, or right 20% of the screen. no menu bar items, no dock icons, no sidebar items, no items near any edge. only things clearly in the middle area of the screen. if the only interesting things are near the edges, pick something boring in the center instead.

    respond with ONLY your short comment followed by the coordinate tag. nothing else. all lowercase.

    format: your comment [POINT:x,y:label]

    the screenshot images are labeled with their pixel dimensions. use those dimensions as the coordinate space. origin (0,0) is top-left. x increases rightward, y increases downward.
    """

    /// Captures a screenshot and asks Claude to find something interesting to
    /// point at, then triggers the buddy's flight animation. Used during
    /// onboarding to demo the pointing feature while the intro video plays.
    func performOnboardingDemoInteraction() {
        // Don't interrupt an active voice response
        guard voiceState == .idle || voiceState == .responding else { return }

        Task {
            do {
                let screenCaptures = try await CompanionScreenCaptureUtility.captureAllScreensAsJPEG()

                // Only send the cursor screen so Claude can't pick something
                // on a different monitor that we can't point at.
                guard let cursorScreenCapture = screenCaptures.first(where: { $0.isCursorScreen }) else {
                    print("🎯 Onboarding demo: no cursor screen found")
                    return
                }

                let dimensionInfo = " (image dimensions: \(cursorScreenCapture.screenshotWidthInPixels)x\(cursorScreenCapture.screenshotHeightInPixels) pixels)"
                let labeledImages = [(data: cursorScreenCapture.imageData, label: cursorScreenCapture.label + dimensionInfo)]

                let (fullResponseText, _) = try await claudeAPI.analyzeImageStreaming(
                    images: labeledImages,
                    systemPrompt: Self.onboardingDemoSystemPrompt,
                    userPrompt: "look around my screen and find something interesting to point at",
                    onTextChunk: { _ in }
                )

                let parseResult = Self.parsePointingCoordinates(from: fullResponseText)

                guard let pointCoordinate = parseResult.coordinate else {
                    print("🎯 Onboarding demo: no element to point at")
                    return
                }

                let screenshotWidth = CGFloat(cursorScreenCapture.screenshotWidthInPixels)
                let screenshotHeight = CGFloat(cursorScreenCapture.screenshotHeightInPixels)
                let displayWidth = CGFloat(cursorScreenCapture.displayWidthInPoints)
                let displayHeight = CGFloat(cursorScreenCapture.displayHeightInPoints)
                let displayFrame = cursorScreenCapture.displayFrame

                let clampedX = max(0, min(pointCoordinate.x, screenshotWidth))
                let clampedY = max(0, min(pointCoordinate.y, screenshotHeight))
                let displayLocalX = clampedX * (displayWidth / screenshotWidth)
                let displayLocalY = clampedY * (displayHeight / screenshotHeight)
                let appKitY = displayHeight - displayLocalY
                let globalLocation = CGPoint(
                    x: displayLocalX + displayFrame.origin.x,
                    y: appKitY + displayFrame.origin.y
                )

                // Set custom bubble text so the pointing animation uses Claude's
                // comment instead of a random phrase
                detectedElementBubbleText = parseResult.spokenText
                detectedElementScreenLocation = globalLocation
                detectedElementDisplayFrame = displayFrame
                print("🎯 Onboarding demo: pointing at \"\(parseResult.elementLabel ?? "element")\" — \"\(parseResult.spokenText)\"")
            } catch {
                print("⚠️ Onboarding demo error: \(error)")
            }
        }
    }
}
