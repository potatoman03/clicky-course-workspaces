//
//  OverlayWindow.swift
//  leanring-buddy
//
//  System-wide transparent overlay window for blue glowing cursor.
//  One OverlayWindow is created per screen so the cursor buddy
//  seamlessly follows the cursor across multiple monitors.
//

import AppKit
import AVFoundation
import SwiftUI

class OverlayWindow: NSWindow {
    init(screen: NSScreen) {
        // Create window covering entire screen
        super.init(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        // Make window transparent and non-interactive
        self.isOpaque = false
        self.backgroundColor = .clear
        self.level = .screenSaver  // Always on top, above submenus and popups
        self.ignoresMouseEvents = true  // Click-through
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        self.isReleasedWhenClosed = false
        self.hasShadow = false

        // Important: Allow the window to appear even when app is not active
        self.hidesOnDeactivate = false

        // Cover the entire screen
        self.setFrame(screen.frame, display: true)

        // Make sure it's on the right screen
        if let screenForWindow = NSScreen.screens.first(where: { $0.frame == screen.frame }) {
            self.setFrameOrigin(screenForWindow.frame.origin)
        }
    }

    // Prevent window from becoming key (no focus stealing)
    override var canBecomeKey: Bool {
        return false
    }

    override var canBecomeMain: Bool {
        return false
    }
}

final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hitView = super.hitTest(point)
        return hitView === self ? nil : hitView
    }
}

// Cursor-like triangle shape (equilateral)
struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let size = min(rect.width, rect.height)
        let height = size * sqrt(3.0) / 2.0

        // Top vertex
        path.move(to: CGPoint(x: rect.midX, y: rect.midY - height / 1.5))
        // Bottom left vertex
        path.addLine(to: CGPoint(x: rect.midX - size / 2, y: rect.midY + height / 3))
        // Bottom right vertex
        path.addLine(to: CGPoint(x: rect.midX + size / 2, y: rect.midY + height / 3))
        path.closeSubpath()
        return path
    }
}

// PreferenceKey for tracking bubble size
struct SizePreferenceKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

struct NavigationBubbleSizePreferenceKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

/// The buddy's behavioral mode. Controls whether it follows the cursor,
/// is flying toward a detected UI element, or is pointing at an element.
enum BuddyNavigationMode {
    /// Default — buddy follows the mouse cursor with spring animation
    case followingCursor
    /// Buddy is animating toward a detected UI element location
    case navigatingToTarget
    /// Buddy has arrived at the target and is pointing at it with a speech bubble
    case pointingAtTarget
}

// SwiftUI view for the blue glowing cursor pointer.
// Each screen gets its own BlueCursorView. The view checks whether
// the cursor is currently on THIS screen and only shows the buddy
// triangle when it is. During voice interaction, the triangle is
// replaced by a waveform (listening), spinner (processing), or
// streaming text bubble (responding).
struct BlueCursorView: View {
    let screenFrame: CGRect
    let isFirstAppearance: Bool
    @ObservedObject var companionManager: CompanionManager

    @State private var cursorPosition: CGPoint
    @State private var isCursorOnThisScreen: Bool

    init(screenFrame: CGRect, isFirstAppearance: Bool, companionManager: CompanionManager) {
        self.screenFrame = screenFrame
        self.isFirstAppearance = isFirstAppearance
        self.companionManager = companionManager

        // Seed the cursor position from the current mouse location so the
        // buddy doesn't flash at (0,0) before onAppear fires.
        let mouseLocation = NSEvent.mouseLocation
        let localX = mouseLocation.x - screenFrame.origin.x
        let localY = screenFrame.height - (mouseLocation.y - screenFrame.origin.y)
        _cursorPosition = State(initialValue: CGPoint(x: localX + 35, y: localY + 25))
        _isCursorOnThisScreen = State(initialValue: screenFrame.contains(mouseLocation))
    }
    @State private var timer: Timer?
    @State private var welcomeText: String = ""
    @State private var showWelcome: Bool = true
    @State private var bubbleSize: CGSize = .zero
    @State private var bubbleOpacity: Double = 1.0
    @State private var cursorOpacity: Double = 0.0

    // MARK: - Buddy Navigation State

    /// The buddy's current behavioral mode (following cursor, navigating, or pointing).
    @State private var buddyNavigationMode: BuddyNavigationMode = .followingCursor

    /// The rotation angle of the triangle in degrees. Default is -35° (cursor-like).
    /// Changes to face the direction of travel when navigating to a target.
    @State private var triangleRotationDegrees: Double = -35.0

    /// Speech bubble text shown when pointing at a detected element.
    @State private var navigationBubbleText: String = ""
    @State private var navigationBubbleOpacity: Double = 0.0
    @State private var navigationBubbleSize: CGSize = .zero

    /// The cursor position at the moment navigation started, used to detect
    /// if the user moves the cursor enough to cancel the navigation.
    @State private var cursorPositionWhenNavigationStarted: CGPoint = .zero

    /// Timer driving the frame-by-frame bezier arc flight animation.
    /// Invalidated when the flight completes, is canceled, or the view disappears.
    @State private var navigationAnimationTimer: Timer?

    /// Scale factor applied to the buddy triangle during flight. Grows to ~1.3x
    /// at the midpoint of the arc and shrinks back to 1.0x on landing, creating
    /// an energetic "swooping" feel.
    @State private var buddyFlightScale: CGFloat = 1.0

    /// Scale factor for the navigation speech bubble's pop-in entrance.
    /// Starts at 0.5 and springs to 1.0 when the first character appears.
    @State private var navigationBubbleScale: CGFloat = 1.0

    /// True when the buddy is flying BACK to the cursor after pointing.
    /// Only during the return flight can cursor movement cancel the animation.
    @State private var isReturningToCursor: Bool = false
    @State private var isDockingToMenuBar: Bool = false
    @State private var handledCursorDockTargetID: UUID?
    @State private var lastFocusedSourcePreviewKey: String?

    // MARK: - Onboarding Video Layout

    private let onboardingVideoPlayerWidth: CGFloat = 330
    private let onboardingVideoPlayerHeight: CGFloat = 186
    private let courseWhiteboardWidth: CGFloat = 302
    private let learningArtifactWidth: CGFloat = 292
    private let learningArtifactEstimatedHeight: CGFloat = 154
    private let drawingControlBarWidth: CGFloat = 330
    private let sourceLinkedDrawingControlBarWidth: CGFloat = 364
    private let drawingControlBarHeight: CGFloat = 34
    private let drawingConfirmationBarWidth: CGFloat = 232

    private let fullWelcomeMessage = "hey! i'm clicky"

    private let navigationPointerPhrases = [
        "right here!",
        "this one!",
        "over here!",
        "click this!",
        "here it is!",
        "found it!"
    ]

    var body: some View {
        ZStack {
            // Nearly transparent background (helps with compositing)
            Color.black.opacity(0.001)
                .allowsHitTesting(false)

            ForEach(screenAnnotationsForThisScreen) { annotation in
                CourseScreenAnnotationOverlayView(
                    annotation: annotation,
                    localRect: localAnnotationRect(for: annotation),
                    isPreviewing: companionManager.isDrawingPreviewing
                )
                    .allowsHitTesting(false)
            }

            if shouldShowCourseWhiteboard,
               let whiteboard = companionManager.activeWhiteboard {
                CourseWhiteboardOverlayView(
                    whiteboard: whiteboard,
                    isPreviewing: companionManager.isDrawingPreviewing
                )
                    .id(whiteboard.id)
                    .frame(width: courseWhiteboardWidth)
                    .position(courseWhiteboardPosition)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    .animation(.spring(response: 0.24, dampingFraction: 0.82, blendDuration: 0), value: whiteboard.id)
                    .animation(.spring(response: 0.22, dampingFraction: 0.8, blendDuration: 0), value: cursorPosition)
                    .allowsHitTesting(false)
            }

            if shouldShowLearningArtifact,
               let artifact = companionManager.activeLearningArtifact {
                CourseLearningArtifactView(
                    artifact: artifact,
                    canSave: companionManager.courseWorkspaceStore.activeWorkspace != nil,
                    isSaved: companionManager.lastLearningArtifactNoteURL != nil,
                    onSave: companionManager.saveCurrentLearningArtifactToCourseNotes,
                    onDismiss: companionManager.dismissCurrentLearningArtifact
                )
                    .id(artifact.id)
                    .frame(width: learningArtifactWidth)
                    .position(learningArtifactPosition)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    .animation(.spring(response: 0.24, dampingFraction: 0.82, blendDuration: 0), value: artifact.id)
                    .animation(.spring(response: 0.22, dampingFraction: 0.8, blendDuration: 0), value: cursorPosition)
            }

            if shouldShowDrawingConfirmationBar {
                CourseDrawingConfirmationBarView(
                    contextLine: companionManager.activeDrawingSession?.confirmationLine ?? "Preview · Preview from the screen",
                    onConfirm: companionManager.confirmDrawingPreview,
                    onDismiss: companionManager.cancelDrawingPreview
                )
                    .frame(width: drawingConfirmationBarWidth, height: drawingControlBarHeight)
                    .position(drawingControlBarPosition(width: drawingConfirmationBarWidth))
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .animation(.spring(response: 0.22, dampingFraction: 0.82), value: companionManager.isDrawingAwaitingConfirmation)
            } else if shouldShowDrawingControlBar {
                let controlState = overlayDrawingControlState
                CourseDrawingControlBarView(
                    contextLine: companionManager.activeDrawingSession?.statusLine(
                        isSaved: companionManager.lastDrawingNoteURL != nil
                    ) ?? "Drawing",
                    symbolName: companionManager.activeDrawingSession?.groundingState.symbolName ?? "scribble.variable",
                    isPinned: companionManager.isScreenAnnotationPinned,
                    isSaved: companionManager.lastDrawingNoteURL != nil,
                    controlState: controlState,
                    onTogglePin: companionManager.toggleCurrentDrawingPin,
                    onUndo: companionManager.undoCurrentDrawingStep,
                    onOpenSource: companionManager.openCurrentSourceCard,
                    onOpenWhiteboard: companionManager.openCurrentDrawingAsWhiteboard,
                    onQuickCheck: companionManager.startQuickCheckFromCurrentDrawing,
                    onSave: companionManager.saveCurrentDrawingToCourseNotes,
                    onClear: companionManager.clearCurrentDrawing
                )
                    .frame(width: currentDrawingControlBarWidth, height: drawingControlBarHeight)
                    .position(drawingControlBarPosition(width: currentDrawingControlBarWidth))
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .animation(.spring(response: 0.22, dampingFraction: 0.82), value: companionManager.isScreenAnnotationPinned)
                    .animation(.spring(response: 0.22, dampingFraction: 0.82), value: companionManager.lastDrawingNoteURL)
            }

            // Welcome speech bubble (first launch only)
            if isCursorOnThisScreen && showWelcome && !welcomeText.isEmpty {
                Text(welcomeText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(DS.Colors.overlayCursorBlue)
                            .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.5), radius: 6, x: 0, y: 0)
                    )
                    .fixedSize()
                    .overlay(
                        GeometryReader { geo in
                            Color.clear
                                .preference(key: SizePreferenceKey.self, value: geo.size)
                        }
                    )
                    .opacity(bubbleOpacity)
                    .position(x: cursorPosition.x + 10 + (bubbleSize.width / 2), y: cursorPosition.y + 18)
                    .animation(.spring(response: 0.2, dampingFraction: 0.6, blendDuration: 0), value: cursorPosition)
                    .animation(.easeOut(duration: 0.5), value: bubbleOpacity)
                    .onPreferenceChange(SizePreferenceKey.self) { newSize in
                        bubbleSize = newSize
                    }
            }

            // Onboarding video — always in the view tree so opacity animation works
            // reliably. When no player exists or opacity is 0, nothing is visible.
            // allowsHitTesting(false) prevents it from intercepting clicks.
            OnboardingVideoPlayerView(player: companionManager.onboardingVideoPlayer)
                .frame(width: onboardingVideoPlayerWidth, height: onboardingVideoPlayerHeight)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: Color.black.opacity(0.4 * companionManager.onboardingVideoOpacity), radius: 12, x: 0, y: 6)
                .opacity(isCursorOnThisScreen ? companionManager.onboardingVideoOpacity : 0)
                .position(
                    x: cursorPosition.x + 10 + (onboardingVideoPlayerWidth / 2),
                    y: cursorPosition.y + 18 + (onboardingVideoPlayerHeight / 2)
                )
                .animation(.spring(response: 0.2, dampingFraction: 0.6, blendDuration: 0), value: cursorPosition)
                .animation(.easeInOut(duration: 2.0), value: companionManager.onboardingVideoOpacity)
                .allowsHitTesting(false)

            // Onboarding prompt — "press control + option and say hi" streamed after video ends
            if isCursorOnThisScreen && companionManager.showOnboardingPrompt && !companionManager.onboardingPromptText.isEmpty {
                Text(companionManager.onboardingPromptText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(DS.Colors.overlayCursorBlue)
                            .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.5), radius: 6, x: 0, y: 0)
                    )
                    .fixedSize()
                    .overlay(
                        GeometryReader { geo in
                            Color.clear
                                .preference(key: SizePreferenceKey.self, value: geo.size)
                        }
                    )
                    .opacity(companionManager.onboardingPromptOpacity)
                    .position(x: cursorPosition.x + 10 + (bubbleSize.width / 2), y: cursorPosition.y + 18)
                    .animation(.spring(response: 0.2, dampingFraction: 0.6, blendDuration: 0), value: cursorPosition)
                    .animation(.easeOut(duration: 0.4), value: companionManager.onboardingPromptOpacity)
                    .onPreferenceChange(SizePreferenceKey.self) { newSize in
                        bubbleSize = newSize
                    }
            }

            if shouldShowCourseSourceCardOnThisScreen,
               let sourceCard = companionManager.currentSourceCard {
                CourseSourceCardView(
                    sourceCard: sourceCard,
                    isPinned: companionManager.isSourceCardPinned,
                    isPreviewExpanded: companionManager.isSourceCardPreviewExpanded,
                    onTogglePin: companionManager.toggleCurrentSourceCardPin,
                    onTogglePreview: companionManager.toggleCurrentSourceCardPreview,
                    onVisualHelp: companionManager.askForVisualHelpFromCurrentSourceCard,
                    onOpen: companionManager.openCurrentSourceCard,
                    onOpenSupportingSource: companionManager.openCurrentSupportingSource,
                    onAskCurrentWork: companionManager.courseWorkspaceStore.showCurrentContinuityAskInCommandDock,
                    onDismiss: companionManager.dismissCurrentSourceCard
                )
                .frame(maxHeight: sourcePreviewDrawerFrame.height, alignment: .top)
                .position(sourcePreviewDrawerPosition)
                .transition(.opacity.combined(with: .move(edge: .trailing)))
                .onAppear {
                    focusSourcePreviewIfNeeded(sourceCardID: sourceCard.id)
                }
                .onChange(of: companionManager.isSourceCardPreviewExpanded) { _, _ in
                    focusSourcePreviewIfNeeded(sourceCardID: sourceCard.id)
                }
                .onChange(of: sourceCard.id) { _, newID in
                    lastFocusedSourcePreviewKey = nil
                    focusSourcePreviewIfNeeded(sourceCardID: newID)
                }
            }

            // Navigation pointer bubble — shown when buddy arrives at a detected element.
            // Pops in with a scale-bounce (0.5x → 1.0x spring) and a bright initial
            // glow that settles, creating a "materializing" effect.
            if buddyNavigationMode == .pointingAtTarget && !navigationBubbleText.isEmpty {
                Text(navigationBubbleText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(DS.Colors.overlayCursorBlue)
                            .shadow(
                                color: DS.Colors.overlayCursorBlue.opacity(0.5 + (1.0 - navigationBubbleScale) * 1.0),
                                radius: 6 + (1.0 - navigationBubbleScale) * 16,
                                x: 0, y: 0
                            )
                    )
                    .fixedSize()
                    .overlay(
                        GeometryReader { geo in
                            Color.clear
                                .preference(key: NavigationBubbleSizePreferenceKey.self, value: geo.size)
                        }
                    )
                    .scaleEffect(navigationBubbleScale)
                    .opacity(navigationBubbleOpacity)
                    .position(x: cursorPosition.x + 10 + (navigationBubbleSize.width / 2), y: cursorPosition.y + 18)
                    .animation(.spring(response: 0.2, dampingFraction: 0.6, blendDuration: 0), value: cursorPosition)
                    .animation(.spring(response: 0.4, dampingFraction: 0.6), value: navigationBubbleScale)
                    .animation(.easeOut(duration: 0.5), value: navigationBubbleOpacity)
                    .onPreferenceChange(NavigationBubbleSizePreferenceKey.self) { newSize in
                        navigationBubbleSize = newSize
                    }
            }

            // Blue triangle cursor — shown when idle or while TTS is playing (responding).
            // All three states (triangle, waveform, spinner) stay in the view tree
            // permanently and cross-fade via opacity so SwiftUI doesn't remove/re-insert
            // them (which caused a visible cursor "pop").
            //
            // During cursor following: fast spring animation for snappy tracking.
            // During navigation: NO implicit animation — the frame-by-frame bezier
            // timer controls position directly at 60fps for a smooth arc flight.
            Triangle()
                .fill(DS.Colors.overlayCursorBlue)
                .frame(width: 16, height: 16)
                .rotationEffect(.degrees(triangleRotationDegrees))
                .shadow(color: DS.Colors.overlayCursorBlue, radius: 8 + (buddyFlightScale - 1.0) * 20, x: 0, y: 0)
                .scaleEffect(buddyFlightScale)
                .opacity(buddyIsVisibleOnThisScreen && shouldShowBuddyTriangle ? cursorOpacity : 0)
                .position(cursorPosition)
                .animation(
                    buddyNavigationMode == .followingCursor
                        ? .spring(response: 0.2, dampingFraction: 0.6, blendDuration: 0)
                        : nil,
                    value: cursorPosition
                )
                .animation(.easeIn(duration: 0.25), value: companionManager.voiceState)
                .animation(
                    buddyNavigationMode == .navigatingToTarget ? nil : .easeInOut(duration: 0.3),
                    value: triangleRotationDegrees
                )

            // Blue waveform — replaces the triangle while listening
            BlueCursorWaveformView(audioPowerLevel: companionManager.currentAudioPowerLevel)
                .opacity(buddyIsVisibleOnThisScreen && companionManager.voiceState == .listening ? cursorOpacity : 0)
                .position(cursorPosition)
                .animation(.spring(response: 0.2, dampingFraction: 0.6, blendDuration: 0), value: cursorPosition)
                .animation(.easeIn(duration: 0.15), value: companionManager.voiceState)

            // Blue spinner — shown while the AI is processing (transcription + Claude + waiting for TTS)
            BlueCursorSpinnerView()
                .opacity(buddyIsVisibleOnThisScreen && companionManager.voiceState == .processing ? cursorOpacity : 0)
                .position(cursorPosition)
                .animation(.spring(response: 0.2, dampingFraction: 0.6, blendDuration: 0), value: cursorPosition)
                .animation(.easeIn(duration: 0.15), value: companionManager.voiceState)

        }
        .frame(width: screenFrame.width, height: screenFrame.height)
        .ignoresSafeArea()
        .onAppear {
            // Set initial cursor position immediately before starting animation
            let mouseLocation = NSEvent.mouseLocation
            isCursorOnThisScreen = screenFrame.contains(mouseLocation)

            let swiftUIPosition = convertScreenPointToSwiftUICoordinates(mouseLocation)
            self.cursorPosition = CGPoint(x: swiftUIPosition.x + 35, y: swiftUIPosition.y + 25)

            startTrackingCursor()

            // Only show welcome message on first appearance (app start)
            // and only if the cursor starts on this screen
            if isFirstAppearance && isCursorOnThisScreen {
                withAnimation(.easeIn(duration: 2.0)) {
                    self.cursorOpacity = 1.0
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    self.bubbleOpacity = 0.0
                    startWelcomeAnimation()
                }
            } else {
                self.cursorOpacity = 1.0
            }

            startDockingToCurrentMenuBarTargetIfNeeded()
        }
        .onDisappear {
            timer?.invalidate()
            navigationAnimationTimer?.invalidate()
            companionManager.tearDownOnboardingVideo()
        }
        .onChange(of: companionManager.detectedElementScreenLocation) { _, newLocation in
            // When a UI element location is detected, navigate the buddy to
            // that position so it points at the element.
            guard let screenLocation = newLocation,
                  let displayFrame = companionManager.detectedElementDisplayFrame else {
                return
            }

            // Only navigate if the target is on THIS screen
            guard screenFrame.contains(CGPoint(x: displayFrame.midX, y: displayFrame.midY))
                  || displayFrame == screenFrame else {
                return
            }

            startNavigatingToElement(screenLocation: screenLocation)
        }
        .onChange(of: companionManager.cursorDockTargetID) { _, newID in
            guard companionManager.cursorDockTargetScreenLocation != nil,
                  companionManager.cursorDockTargetDisplayFrame != nil else {
                cancelDockingToMenuBarIfNeeded()
                return
            }
            startDockingToCurrentMenuBarTargetIfNeeded(targetID: newID)
        }
    }

    /// Whether the buddy triangle should be visible on this screen.
    /// True when cursor is on this screen during normal following, or
    /// when navigating/pointing at a target on this screen. When another
    /// screen is navigating (detectedElementScreenLocation is set but this
    /// screen isn't the one animating), hide the cursor so only one buddy
    /// is ever visible at a time.
    private var buddyIsVisibleOnThisScreen: Bool {
        switch buddyNavigationMode {
        case .followingCursor:
            if let dockDisplayFrame = companionManager.cursorDockTargetDisplayFrame {
                return NotchDockGeometry.displayFrame(dockDisplayFrame, matches: screenFrame)
            }

            // If another screen's BlueCursorView is navigating to an element,
            // hide the cursor on this screen to prevent a duplicate buddy
            if companionManager.detectedElementScreenLocation != nil {
                return false
            }
            return isCursorOnThisScreen
        case .navigatingToTarget, .pointingAtTarget:
            return true
        }
    }

    private var shouldShowCourseSourceCard: Bool {
        guard !showWelcome || welcomeText.isEmpty else { return false }
        guard !companionManager.showOnboardingVideo else { return false }
        return companionManager.voiceState == .processing
            || companionManager.voiceState == .responding
            || companionManager.isSourceCardPinned
            || companionManager.isSourceCardPreviewExpanded
            || companionManager.isSourceCardLingering
            || companionManager.isSourceCardTeachingHold
            || companionManager.shouldShowSourceCardForActiveDrawing
    }

    private var shouldShowCourseSourceCardOnThisScreen: Bool {
        guard shouldShowCourseSourceCard else { return false }

        if companionManager.isSourceCardPreviewExpanded,
           let sourcePreviewDisplayFrame = companionManager.sourcePreviewDisplayFrame {
            return NotchDockGeometry.displayFrame(sourcePreviewDisplayFrame, matches: screenFrame)
        }

        return buddyIsVisibleOnThisScreen
    }

    private var shouldShowBuddyTriangle: Bool {
        if isDockingToMenuBar {
            return true
        }

        switch companionManager.voiceState {
        case .idle, .responding:
            return true
        case .listening, .processing:
            return false
        }
    }

    private var sourcePreviewDrawerFrame: CGRect {
        let cardWidth: CGFloat = companionManager.isSourceCardPreviewExpanded
            ? CourseSourceCardView.expandedWidth / 2
            : CourseSourceCardView.compactWidth / 2
        let hasSupportingSource = companionManager.currentSourceCard?.supportingSource != nil
        let supportingSourceHeight: CGFloat = hasSupportingSource ? (companionManager.isSourceCardPreviewExpanded ? 44 : 22) : 0
        let expandedCardHeight: CGFloat = (companionManager.currentSourceCard?.thumbnailPath == nil ? 392 : 568) + supportingSourceHeight
        let cardHeight: CGFloat = companionManager.isSourceCardPreviewExpanded ? expandedCardHeight : 80 + supportingSourceHeight
        let width = min(screenFrame.width - 28, cardWidth * 2)
        let height = min(screenFrame.height - sourcePreviewDrawerTopInset - 14, cardHeight)

        return CGRect(
            x: screenFrame.width - width - 14,
            y: sourcePreviewDrawerTopInset,
            width: width,
            height: height
        )
    }

    private var sourcePreviewDrawerPosition: CGPoint {
        CGPoint(x: sourcePreviewDrawerFrame.midX, y: sourcePreviewDrawerFrame.midY)
    }

    private var sourcePreviewDrawerTopInset: CGFloat {
        max(58, min(86, screenFrame.height * 0.075))
    }

    private var shouldShowCourseWhiteboard: Bool {
        guard companionManager.activeWhiteboard != nil else { return false }
        guard !showWelcome || welcomeText.isEmpty else { return false }
        guard !companionManager.showOnboardingVideo else { return false }

        if let sourcePreviewDisplayFrame = companionManager.sourcePreviewDisplayFrame,
           NotchDockGeometry.displayFrame(sourcePreviewDisplayFrame, matches: screenFrame) {
            return true
        }

        if companionManager.activeDrawingSession?.groundingState == .courseSource,
           companionManager.currentSourceCard != nil,
           shouldShowCourseSourceCardOnThisScreen {
            return true
        }

        return buddyIsVisibleOnThisScreen
    }

    private var shouldShowLearningArtifact: Bool {
        guard companionManager.activeLearningArtifact != nil else { return false }
        guard !showWelcome || welcomeText.isEmpty else { return false }
        guard !companionManager.showOnboardingVideo else { return false }
        return buddyIsVisibleOnThisScreen
    }

    private var shouldShowDrawingControlBar: Bool {
        guard companionManager.hasActiveDrawingSurface else { return false }
        guard !companionManager.isDrawingPreviewing else { return false }
        guard !showWelcome || welcomeText.isEmpty else { return false }
        guard !companionManager.showOnboardingVideo else { return false }
        return shouldShowCourseWhiteboard || !screenAnnotationsForThisScreen.isEmpty
    }

    private var shouldShowDrawingConfirmationBar: Bool {
        guard companionManager.hasActiveDrawingSurface else { return false }
        guard companionManager.isDrawingAwaitingConfirmation else { return false }
        guard !showWelcome || welcomeText.isEmpty else { return false }
        guard !companionManager.showOnboardingVideo else { return false }
        return shouldShowCourseWhiteboard || !screenAnnotationsForThisScreen.isEmpty
    }

    private var overlayDrawingControlState: CoursePanelDrawingControlState {
        CoursePanelDrawingControlState.make(
            session: companionManager.activeDrawingSession,
            sourceCard: companionManager.currentSourceCard,
            hasWhiteboard: companionManager.activeWhiteboard != nil,
            hasActiveDrawingSurface: companionManager.hasActiveDrawingSurface,
            isDrawingPreviewing: companionManager.isDrawingPreviewing,
            isSaved: companionManager.lastDrawingNoteURL != nil,
            hasWorkspace: companionManager.courseWorkspaceStore.activeWorkspace != nil
        )
    }

    private var currentDrawingControlBarWidth: CGFloat {
        overlayDrawingControlState.hasSource
            ? sourceLinkedDrawingControlBarWidth
            : drawingControlBarWidth
    }

    private var courseWhiteboardPosition: CGPoint {
        let estimatedHeight = courseWhiteboardEstimatedHeight
        let halfWidth = courseWhiteboardWidth / 2
        let halfHeight = estimatedHeight / 2

        let preferredPosition: CGPoint
        if companionManager.currentSourceCard != nil {
            let leftOfSourcePaneX = sourcePreviewDrawerFrame.minX - halfWidth - 14
            let canFitLeftOfSourcePane = leftOfSourcePaneX >= halfWidth + 10
            preferredPosition = CGPoint(
                x: canFitLeftOfSourcePane ? leftOfSourcePaneX : sourcePreviewDrawerFrame.midX,
                y: sourcePreviewDrawerFrame.midY
            )
        } else {
            preferredPosition = CGPoint(
                x: cursorPosition.x + 168,
                y: cursorPosition.y + 168
            )
        }

        return CGPoint(
            x: max(halfWidth + 10, min(preferredPosition.x, screenFrame.width - halfWidth - 10)),
            y: max(halfHeight + 38, min(preferredPosition.y, screenFrame.height - halfHeight - 12))
        )
    }

    private var courseWhiteboardEstimatedHeight: CGFloat {
        let stepCount = max(companionManager.activeWhiteboard?.steps.count ?? 0, 1)
        return min(238, max(128, 82 + CGFloat(stepCount * 31)))
    }

    private var learningArtifactPosition: CGPoint {
        let halfWidth = learningArtifactWidth / 2
        let halfHeight = learningArtifactEstimatedHeight / 2

        let preferredPosition: CGPoint
        if shouldShowCourseWhiteboard {
            preferredPosition = CGPoint(
                x: courseWhiteboardPosition.x,
                y: courseWhiteboardPosition.y + (courseWhiteboardEstimatedHeight / 2) + halfHeight + 10
            )
        } else if companionManager.currentSourceCard != nil {
            preferredPosition = CGPoint(
                x: sourcePreviewDrawerFrame.midX,
                y: min(
                    screenFrame.height - halfHeight - 12,
                    sourcePreviewDrawerFrame.maxY + halfHeight + 10
                )
            )
        } else {
            preferredPosition = CGPoint(
                x: cursorPosition.x + 166,
                y: cursorPosition.y + 142
            )
        }

        return CGPoint(
            x: max(halfWidth + 10, min(preferredPosition.x, screenFrame.width - halfWidth - 10)),
            y: max(halfHeight + 12, min(preferredPosition.y, screenFrame.height - halfHeight - 12))
        )
    }

    private func focusSourcePreviewIfNeeded(sourceCardID: String) {
        guard companionManager.isSourceCardPreviewExpanded else { return }

        let focusKey = "\(sourceCardID)-\(Int(sourcePreviewDrawerFrame.midX))-\(Int(sourcePreviewDrawerFrame.midY))"
        guard focusKey != lastFocusedSourcePreviewKey else { return }
        lastFocusedSourcePreviewKey = focusKey
        companionManager.focusCursorOnSourcePreview(
            localFrame: sourcePreviewDrawerFrame,
            displayFrame: screenFrame
        )
    }

    private func drawingControlBarPosition(width: CGFloat) -> CGPoint {
        let halfWidth = width / 2
        let halfHeight = drawingControlBarHeight / 2

        if shouldShowCourseWhiteboard {
            return CGPoint(
                x: max(halfWidth + 10, min(courseWhiteboardPosition.x, screenFrame.width - halfWidth - 10)),
                y: max(halfHeight + 12, courseWhiteboardPosition.y - (courseWhiteboardEstimatedHeight / 2) - halfHeight - 8)
            )
        }

        if let bounds = annotationLocalBounds {
            return CGPoint(
                x: max(halfWidth + 10, min(bounds.midX, screenFrame.width - halfWidth - 10)),
                y: max(halfHeight + 12, bounds.minY - halfHeight - 10)
            )
        }

        return CGPoint(
            x: max(halfWidth + 10, min(cursorPosition.x + 120, screenFrame.width - halfWidth - 10)),
            y: max(halfHeight + 12, min(cursorPosition.y + 82, screenFrame.height - halfHeight - 12))
        )
    }

    private var annotationLocalBounds: CGRect? {
        let localRects = screenAnnotationsForThisScreen.map(localAnnotationRect)
        guard let firstRect = localRects.first else { return nil }

        return localRects.dropFirst().reduce(firstRect) { partialBounds, nextRect in
            partialBounds.union(nextRect)
        }
    }

    private var screenAnnotationsForThisScreen: [CourseScreenAnnotation] {
        companionManager.activeScreenAnnotations.filter { annotation in
            annotation.displayFrame == screenFrame || screenFrame.intersects(annotation.rect)
        }
    }

    private func localAnnotationRect(for annotation: CourseScreenAnnotation) -> CGRect {
        let x = annotation.rect.minX - screenFrame.origin.x
        let y = (screenFrame.origin.y + screenFrame.height) - annotation.rect.maxY
        return CGRect(x: x, y: y, width: annotation.rect.width, height: annotation.rect.height)
    }

    // MARK: - Cursor Tracking

    private func startTrackingCursor() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.016, repeats: true) { _ in
            MainActor.assumeIsolated {
                let mouseLocation = NSEvent.mouseLocation
                self.isCursorOnThisScreen = self.screenFrame.contains(mouseLocation)

                // During forward flight or pointing, the buddy is NOT interrupted by
                // mouse movement — it completes its full animation and return flight.
                // Only during the RETURN flight do we allow cursor movement to cancel
                // (so the buddy snaps to following if the user moves while it's flying back).
                if self.buddyNavigationMode == .navigatingToTarget && self.isReturningToCursor {
                    let currentMouseInSwiftUI = self.convertScreenPointToSwiftUICoordinates(mouseLocation)
                    let distanceFromNavigationStart = hypot(
                        currentMouseInSwiftUI.x - self.cursorPositionWhenNavigationStarted.x,
                        currentMouseInSwiftUI.y - self.cursorPositionWhenNavigationStarted.y
                    )
                    if distanceFromNavigationStart > 100 {
                        cancelNavigationAndResumeFollowing()
                    }
                    return
                }

                // During forward navigation or pointing, just skip cursor tracking
                if self.buddyNavigationMode != .followingCursor {
                    return
                }

                // Normal cursor following
                let swiftUIPosition = self.convertScreenPointToSwiftUICoordinates(mouseLocation)
                let buddyX = swiftUIPosition.x + 35
                let buddyY = swiftUIPosition.y + 25
                self.cursorPosition = CGPoint(x: buddyX, y: buddyY)
            }
        }
    }

    /// Converts a macOS screen point (AppKit, bottom-left origin) to SwiftUI
    /// coordinates (top-left origin) relative to this screen's overlay window.
    private func convertScreenPointToSwiftUICoordinates(_ screenPoint: CGPoint) -> CGPoint {
        let x = screenPoint.x - screenFrame.origin.x
        let y = (screenFrame.origin.y + screenFrame.height) - screenPoint.y
        return CGPoint(x: x, y: y)
    }

    // MARK: - Element Navigation

    /// Starts animating the buddy toward a detected UI element location.
    private func startNavigatingToElement(screenLocation: CGPoint) {
        // Don't interrupt welcome animation
        guard !showWelcome || welcomeText.isEmpty else { return }

        // Convert the AppKit screen location to SwiftUI coordinates for this screen
        let targetInSwiftUI = convertScreenPointToSwiftUICoordinates(screenLocation)

        // Offset the target so the buddy sits beside the element rather than
        // directly on top of it — 8px to the right, 12px below.
        let offsetTarget = CGPoint(
            x: targetInSwiftUI.x + 8,
            y: targetInSwiftUI.y + 12
        )

        // Clamp target to screen bounds with padding
        let clampedTarget = CGPoint(
            x: max(20, min(offsetTarget.x, screenFrame.width - 20)),
            y: max(20, min(offsetTarget.y, screenFrame.height - 20))
        )

        // Record the current cursor position so we can detect if the user
        // moves the mouse enough to cancel the return flight
        let mouseLocation = NSEvent.mouseLocation
        cursorPositionWhenNavigationStarted = convertScreenPointToSwiftUICoordinates(mouseLocation)

        // Enter navigation mode — stop cursor following
        buddyNavigationMode = .navigatingToTarget
        isReturningToCursor = false

        animateBezierFlightArc(to: clampedTarget) {
            guard self.buddyNavigationMode == .navigatingToTarget else { return }
            self.startPointingAtElement()
        }
    }

    /// Sends the buddy back into its top-screen home before the transient overlay hides.
    private func startDockingToCurrentMenuBarTargetIfNeeded(targetID: UUID? = nil) {
        let currentID = targetID ?? companionManager.cursorDockTargetID
        guard handledCursorDockTargetID != currentID else { return }
        guard let screenLocation = companionManager.cursorDockTargetScreenLocation,
              let displayFrame = companionManager.cursorDockTargetDisplayFrame else {
            return
        }
        guard NotchDockGeometry.displayFrame(displayFrame, matches: screenFrame) else {
            return
        }

        handledCursorDockTargetID = currentID
        startDockingToMenuBar(screenLocation: screenLocation)
    }

    private func cancelDockingToMenuBarIfNeeded() {
        guard isDockingToMenuBar else { return }

        navigationAnimationTimer?.invalidate()
        navigationAnimationTimer = nil
        isDockingToMenuBar = false
        isReturningToCursor = false
        buddyNavigationMode = .followingCursor
        buddyFlightScale = 1.0
        triangleRotationDegrees = -35.0
        navigationBubbleText = ""
        navigationBubbleOpacity = 0.0
        navigationBubbleScale = 1.0
        cursorOpacity = 1.0
    }

    /// Sends the buddy back into its top-screen home before the transient overlay hides.
    private func startDockingToMenuBar(screenLocation: CGPoint) {
        if showWelcome && !welcomeText.isEmpty {
            showWelcome = false
            welcomeText = ""
            bubbleOpacity = 0.0
        }

        navigationAnimationTimer?.invalidate()
        navigationBubbleText = ""
        navigationBubbleOpacity = 0.0
        navigationBubbleScale = 1.0
        isReturningToCursor = false
        isDockingToMenuBar = true
        buddyNavigationMode = .navigatingToTarget

        let targetRect = companionManager.cursorDockTargetScreenFrame.map(convertScreenRectToSwiftUIRect)
        let menuBarTarget = convertScreenPointToSwiftUICoordinates(screenLocation)
        let overlaySize = CGSize(width: screenFrame.width, height: screenFrame.height)
        let finalTarget = NotchDockGeometry.overlayDockFinalTarget(
            menuBarTarget: menuBarTarget,
            targetRect: targetRect,
            overlaySize: overlaySize
        )
        let visibleLandingTarget = NotchDockGeometry.overlayDockVisibleLandingTarget(
            finalTarget: finalTarget,
            targetRect: targetRect,
            overlaySize: overlaySize
        )

        if !isCursorOnThisScreen {
            cursorPosition = CGPoint(
                x: visibleLandingTarget.x,
                y: max(80, min(visibleLandingTarget.y + 140, screenFrame.height - 40))
            )
        }

        buddyFlightScale = 1.0
        triangleRotationDegrees = -35.0
        withAnimation(.easeOut(duration: 0.12)) {
            cursorOpacity = 1.0
        }

        animateBezierFlightArc(to: visibleLandingTarget, durationRange: 0.34...0.72) {
            self.triangleRotationDegrees = -35.0
            withAnimation(.spring(response: 0.18, dampingFraction: 0.74, blendDuration: 0)) {
                self.buddyFlightScale = 0.88
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                guard self.isDockingToMenuBar else { return }
                withAnimation(.spring(response: 0.24, dampingFraction: 0.72, blendDuration: 0)) {
                    self.cursorPosition = finalTarget
                    self.buddyFlightScale = 0.58
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                guard self.isDockingToMenuBar else { return }
                self.companionManager.playMenuBarDockCatchAnimation()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
                guard self.isDockingToMenuBar else { return }
                withAnimation(.easeIn(duration: 0.14)) {
                    self.buddyFlightScale = 0.04
                    self.cursorOpacity = 0.0
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.44) {
                guard self.isDockingToMenuBar else { return }
                self.isDockingToMenuBar = false
                self.buddyNavigationMode = .followingCursor
                self.buddyFlightScale = 1.0
                self.companionManager.finishCursorDockingIntoMenuBar()
            }
        }
    }

    private func convertScreenRectToSwiftUIRect(_ screenRect: CGRect) -> CGRect {
        let localTopLeft = convertScreenPointToSwiftUICoordinates(
            CGPoint(x: screenRect.minX, y: screenRect.maxY)
        )
        let localBottomRight = convertScreenPointToSwiftUICoordinates(
            CGPoint(x: screenRect.maxX, y: screenRect.minY)
        )
        return CGRect(
            x: localTopLeft.x,
            y: localTopLeft.y,
            width: localBottomRight.x - localTopLeft.x,
            height: localBottomRight.y - localTopLeft.y
        )
    }

    /// Animates the buddy along a quadratic bezier arc from its current position
    /// to the specified destination. The triangle rotates to face its direction
    /// of travel (tangent to the curve) each frame, scales up at the midpoint
    /// for a "swooping" feel, and the glow intensifies during flight.
    private func animateBezierFlightArc(
        to destination: CGPoint,
        durationRange: ClosedRange<Double> = 0.6...1.4,
        onComplete: @escaping () -> Void
    ) {
        navigationAnimationTimer?.invalidate()

        let startPosition = cursorPosition
        let endPosition = destination

        let deltaX = endPosition.x - startPosition.x
        let deltaY = endPosition.y - startPosition.y
        let distance = hypot(deltaX, deltaY)

        // Flight duration scales with distance: short hops are quick, long
        // flights are more dramatic. Docking uses a tighter range so it does
        // not get cut off by the transient overlay fade.
        let flightDurationSeconds = min(max(distance / 800.0, durationRange.lowerBound), durationRange.upperBound)
        let frameInterval: Double = 1.0 / 60.0
        let totalFrames = Int(flightDurationSeconds / frameInterval)
        var currentFrame = 0

        // Control point for the quadratic bezier arc. Offset the midpoint
        // upward (negative Y in SwiftUI) so the buddy flies in a parabolic arc.
        let midPoint = CGPoint(
            x: (startPosition.x + endPosition.x) / 2.0,
            y: (startPosition.y + endPosition.y) / 2.0
        )
        let arcHeight = min(distance * 0.2, 80.0)
        let controlPoint = CGPoint(x: midPoint.x, y: midPoint.y - arcHeight)

        navigationAnimationTimer = Timer.scheduledTimer(withTimeInterval: frameInterval, repeats: true) { _ in
            currentFrame += 1

            if currentFrame > totalFrames {
                self.navigationAnimationTimer?.invalidate()
                self.navigationAnimationTimer = nil
                self.cursorPosition = endPosition
                self.buddyFlightScale = 1.0
                onComplete()
                return
            }

            // Linear progress 0→1 over the flight duration
            let linearProgress = Double(currentFrame) / Double(totalFrames)

            // Smoothstep easeInOut: 3t² - 2t³ (Hermite interpolation)
            let t = linearProgress * linearProgress * (3.0 - 2.0 * linearProgress)

            // Quadratic bezier: B(t) = (1-t)²·P0 + 2(1-t)t·P1 + t²·P2
            let oneMinusT = 1.0 - t
            let bezierX = oneMinusT * oneMinusT * startPosition.x
                        + 2.0 * oneMinusT * t * controlPoint.x
                        + t * t * endPosition.x
            let bezierY = oneMinusT * oneMinusT * startPosition.y
                        + 2.0 * oneMinusT * t * controlPoint.y
                        + t * t * endPosition.y

            self.cursorPosition = CGPoint(x: bezierX, y: bezierY)

            // Rotation: face the direction of travel by computing the tangent
            // to the bezier curve. B'(t) = 2(1-t)(P1-P0) + 2t(P2-P1)
            let tangentX = 2.0 * oneMinusT * (controlPoint.x - startPosition.x)
                         + 2.0 * t * (endPosition.x - controlPoint.x)
            let tangentY = 2.0 * oneMinusT * (controlPoint.y - startPosition.y)
                         + 2.0 * t * (endPosition.y - controlPoint.y)
            // +90° offset because the triangle's "tip" points up at 0° rotation,
            // and atan2 returns 0° for rightward movement
            self.triangleRotationDegrees = atan2(tangentY, tangentX) * (180.0 / .pi) + 90.0

            // Scale pulse: sin curve peaks at midpoint of the flight.
            // Buddy grows to ~1.3x at the apex, then shrinks back to 1.0x on landing.
            let scalePulse = sin(linearProgress * .pi)
            self.buddyFlightScale = 1.0 + scalePulse * 0.3
        }
    }

    /// Transitions to pointing mode — shows a speech bubble with a bouncy
    /// scale-in entrance and variable-speed character streaming.
    private func startPointingAtElement() {
        buddyNavigationMode = .pointingAtTarget

        // Rotate back to default pointer angle now that we've arrived
        triangleRotationDegrees = -35.0

        // Reset navigation bubble state — start small for the scale-bounce entrance
        navigationBubbleText = ""
        navigationBubbleOpacity = 1.0
        navigationBubbleSize = .zero
        navigationBubbleScale = 0.5

        // Use custom bubble text from the companion manager (e.g. onboarding demo)
        // if available, otherwise fall back to a random pointer phrase
        let pointerPhrase = companionManager.detectedElementBubbleText
            ?? navigationPointerPhrases.randomElement()
            ?? "right here!"

        let holdDuration: TimeInterval = companionManager.shouldHoldCursorOnSourcePreview ? 8.0 : 3.0
        streamNavigationBubbleCharacter(phrase: pointerPhrase, characterIndex: 0) {
            // All characters streamed — hold longer when Clicky is anchoring
            // an explanation to the source drawer, then fly back.
            DispatchQueue.main.asyncAfter(deadline: .now() + holdDuration) {
                guard self.buddyNavigationMode == .pointingAtTarget else { return }
                self.navigationBubbleOpacity = 0.0
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    guard self.buddyNavigationMode == .pointingAtTarget else { return }
                    self.startFlyingBackToCursor()
                }
            }
        }
    }

    /// Streams the navigation bubble text one character at a time with variable
    /// delays (30–60ms) for a natural "speaking" rhythm.
    private func streamNavigationBubbleCharacter(
        phrase: String,
        characterIndex: Int,
        onComplete: @escaping () -> Void
    ) {
        guard buddyNavigationMode == .pointingAtTarget else { return }
        guard characterIndex < phrase.count else {
            onComplete()
            return
        }

        let charIndex = phrase.index(phrase.startIndex, offsetBy: characterIndex)
        navigationBubbleText.append(phrase[charIndex])

        // On the first character, trigger the scale-bounce entrance
        if characterIndex == 0 {
            navigationBubbleScale = 1.0
        }

        let characterDelay = Double.random(in: 0.03...0.06)
        DispatchQueue.main.asyncAfter(deadline: .now() + characterDelay) {
            self.streamNavigationBubbleCharacter(
                phrase: phrase,
                characterIndex: characterIndex + 1,
                onComplete: onComplete
            )
        }
    }

    /// Flies the buddy back to the current cursor position after pointing is done.
    private func startFlyingBackToCursor() {
        let mouseLocation = NSEvent.mouseLocation
        let cursorInSwiftUI = convertScreenPointToSwiftUICoordinates(mouseLocation)
        let cursorWithTrackingOffset = CGPoint(x: cursorInSwiftUI.x + 35, y: cursorInSwiftUI.y + 25)

        cursorPositionWhenNavigationStarted = cursorInSwiftUI

        buddyNavigationMode = .navigatingToTarget
        isReturningToCursor = true

        animateBezierFlightArc(to: cursorWithTrackingOffset) {
            self.finishNavigationAndResumeFollowing()
        }
    }

    /// Cancels an in-progress navigation because the user moved the cursor.
    private func cancelNavigationAndResumeFollowing() {
        navigationAnimationTimer?.invalidate()
        navigationAnimationTimer = nil
        navigationBubbleText = ""
        navigationBubbleOpacity = 0.0
        navigationBubbleScale = 1.0
        buddyFlightScale = 1.0
        finishNavigationAndResumeFollowing()
    }

    /// Returns the buddy to normal cursor-following mode after navigation completes.
    private func finishNavigationAndResumeFollowing() {
        navigationAnimationTimer?.invalidate()
        navigationAnimationTimer = nil
        buddyNavigationMode = .followingCursor
        isReturningToCursor = false
        triangleRotationDegrees = -35.0
        buddyFlightScale = 1.0
        navigationBubbleText = ""
        navigationBubbleOpacity = 0.0
        navigationBubbleScale = 1.0
        companionManager.clearDetectedElementLocation()
    }

    // MARK: - Welcome Animation

    private func startWelcomeAnimation() {
        withAnimation(.easeIn(duration: 0.4)) {
            self.bubbleOpacity = 1.0
        }

        var currentIndex = 0
        Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { timer in
            guard currentIndex < self.fullWelcomeMessage.count else {
                timer.invalidate()
                // Hold the text for 2 seconds, then fade it out
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    self.bubbleOpacity = 0.0
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    self.showWelcome = false
                    // Start the onboarding video right after the welcome text disappears
                    self.companionManager.setupOnboardingVideo()
                }
                return
            }

            let index = self.fullWelcomeMessage.index(self.fullWelcomeMessage.startIndex, offsetBy: currentIndex)
            self.welcomeText.append(self.fullWelcomeMessage[index])
            currentIndex += 1
        }
    }
}

private struct CourseScreenAnnotationOverlayView: View {
    let annotation: CourseScreenAnnotation
    let localRect: CGRect
    let isPreviewing: Bool

    @State private var isVisible = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            annotationPrimitive

            if annotation.kind != .label,
               annotation.kind != .equation,
               annotation.kind != .stepStack,
               let label = annotation.label,
               !label.isEmpty {
                annotationBadge(label)
            }
        }
        .frame(width: localRect.width, height: localRect.height)
        .position(x: localRect.midX, y: localRect.midY)
        .opacity(isVisible ? (isPreviewing ? 0.84 : 1) : 0)
        .scaleEffect(isVisible ? (isPreviewing ? 0.996 : 1) : 0.985)
        .animation(.spring(response: 0.26, dampingFraction: 0.82), value: isVisible)
        .animation(.easeOut(duration: 0.18), value: isPreviewing)
        .onAppear {
            isVisible = true
        }
    }

    @ViewBuilder
    private var annotationPrimitive: some View {
        switch annotation.kind {
        case .highlight:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(fillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(strokeColor, style: strokeStyle)
                )
                .shadow(color: shadowColor, radius: 10, x: 0, y: 4)
        case .draw:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(fillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(
                            strokeColor,
                            style: strokeStyle
                        )
                )
                .shadow(color: shadowColor, radius: 10, x: 0, y: 4)
        case .arrow:
            CourseArrowAnnotationShape()
                .stroke(
                    strokeColor,
                    style: strokeStyle
                )
                .shadow(color: shadowColor, radius: 8, x: 0, y: 3)
        case .underline:
            CourseUnderlineAnnotationShape()
                .stroke(
                    strokeColor,
                    style: strokeStyle
                )
                .shadow(color: shadowColor, radius: 7, x: 0, y: 2)
        case .circle:
            Ellipse()
                .fill(fillColor)
                .overlay(
                    Ellipse()
                        .stroke(
                            strokeColor,
                            style: strokeStyle
                        )
                )
                .shadow(color: shadowColor, radius: 10, x: 0, y: 4)
        case .label:
            CourseScreenLabelAnnotationView(text: annotation.label ?? annotation.kind.displayName)
                .shadow(color: shadowColor, radius: 10, x: 0, y: 4)
        case .path:
            CourseDependencyPathAnnotationShape()
                .stroke(
                    strokeColor,
                    style: StrokeStyle(
                        lineWidth: strokeWidth,
                        lineCap: .round,
                        lineJoin: .round,
                        dash: isPreviewing ? [5, 5] : [7, 5]
                    )
                )
                .shadow(color: shadowColor, radius: 8, x: 0, y: 3)
        case .equation:
            CourseEquationAnnotationView(text: annotation.label ?? annotation.kind.displayName)
                .shadow(color: shadowColor, radius: 10, x: 0, y: 4)
        case .stepStack:
            CourseStepStackAnnotationView(text: annotation.label ?? annotation.kind.displayName)
                .shadow(color: shadowColor, radius: 10, x: 0, y: 4)
        }
    }

    private func annotationBadge(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(DS.Colors.overlayCursorBlue.opacity(0.92))
            )
            .offset(x: 8, y: -13)
    }

    private var cornerRadius: CGFloat {
        switch annotation.kind {
        case .highlight, .underline:
            return 8
        case .circle:
            return 999
        case .draw, .arrow, .label, .path, .equation, .stepStack:
            return 10
        }
    }

    private var strokeWidth: CGFloat {
        switch annotation.kind {
        case .highlight, .underline:
            return 1.5
        case .arrow, .path:
            return 2.4
        case .draw, .circle, .label, .equation, .stepStack:
            return 2.2
        }
    }

    private var strokeStyle: StrokeStyle {
        StrokeStyle(
            lineWidth: strokeWidth,
            lineCap: .round,
            lineJoin: .round,
            dash: isPreviewing ? [6, 5] : []
        )
    }

    private var fillColor: Color {
        let previewScale = isPreviewing ? 0.82 : 1
        switch annotation.kind {
        case .highlight:
            return DS.Colors.overlayCursorBlue.opacity(0.12 * previewScale)
        case .label, .equation, .stepStack:
            return DS.Colors.overlayCursorBlue.opacity(0.18 * previewScale)
        case .draw, .arrow, .underline, .circle, .path:
            return DS.Colors.overlayCursorBlue.opacity(0.05 * previewScale)
        }
    }

    private var strokeColor: Color {
        let previewScale = isPreviewing ? 0.9 : 1
        switch annotation.kind {
        case .highlight:
            return DS.Colors.overlayCursorBlue.opacity(0.72 * previewScale)
        case .underline:
            return DS.Colors.overlayCursorBlue.opacity(0.82 * previewScale)
        case .draw, .arrow, .circle, .label, .path, .equation, .stepStack:
            return DS.Colors.overlayCursorBlue.opacity(0.9 * previewScale)
        }
    }

    private var shadowColor: Color {
        let previewScale = isPreviewing ? 0.74 : 1
        switch annotation.kind {
        case .highlight, .underline:
            return DS.Colors.overlayCursorBlue.opacity(0.18 * previewScale)
        case .draw, .arrow, .circle, .label, .path, .equation, .stepStack:
            return DS.Colors.overlayCursorBlue.opacity(0.24 * previewScale)
        }
    }
}

private struct CourseScreenLabelAnnotationView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundColor(.white)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(DS.Colors.overlayCursorBlue.opacity(0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
            )
    }
}

private struct CourseEquationAnnotationView: View {
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Text("fx")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(DS.Colors.textOnAccent)
                .frame(width: 21, height: 21)
                .background(Circle().fill(DS.Colors.overlayCursorBlue.opacity(0.92)))

            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.62)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(DS.Colors.surface1.opacity(0.90))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(DS.Colors.overlayCursorBlue.opacity(0.72), lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(DS.Colors.overlayCursorBlue.opacity(0.92))
                .frame(width: 3)
                .padding(.vertical, 8)
        }
    }
}

private struct CourseStepStackAnnotationView: View {
    let text: String

    private var steps: [String] {
        text
            .split(separator: "|", omittingEmptySubsequences: false)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(4)
            .map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 6) {
                    Text("\(index + 1)")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundColor(DS.Colors.textOnAccent)
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(DS.Colors.overlayCursorBlue.opacity(0.92)))

                    Text(step)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(DS.Colors.surface1.opacity(0.90))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(DS.Colors.overlayCursorBlue.opacity(0.72), lineWidth: 1)
        )
    }
}

private struct CourseUnderlineAnnotationShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let horizontalInset = min(max(rect.width * 0.06, 5), 16)
        let baselineY = min(rect.maxY - 3, rect.minY + max(rect.height * 0.72, 5))
        let start = CGPoint(x: rect.minX + horizontalInset, y: baselineY)
        let end = CGPoint(x: rect.maxX - horizontalInset, y: baselineY)
        let controlOffset = min(max(rect.height * 0.18, 1.5), 6)

        path.move(to: start)
        path.addQuadCurve(
            to: end,
            control: CGPoint(x: rect.midX, y: baselineY + controlOffset)
        )
        return path
    }
}

private struct CourseArrowAnnotationShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset = min(max(min(rect.width, rect.height) * 0.12, 5), 18)
        let start = CGPoint(x: rect.minX + inset, y: rect.minY + max(rect.height * 0.30, inset))
        let end = CGPoint(x: rect.maxX - inset, y: rect.maxY - max(rect.height * 0.24, inset))

        path.move(to: start)
        path.addLine(to: end)
        addArrowHead(to: &path, at: end, from: start, in: rect)
        return path
    }

    private func addArrowHead(to path: inout Path, at end: CGPoint, from start: CGPoint, in rect: CGRect) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let length = min(max(min(rect.width, rect.height) * 0.22, 8), 18)
        let wingAngle = CGFloat.pi * 0.80
        let firstWing = CGPoint(
            x: end.x + cos(angle + wingAngle) * length,
            y: end.y + sin(angle + wingAngle) * length
        )
        let secondWing = CGPoint(
            x: end.x + cos(angle - wingAngle) * length,
            y: end.y + sin(angle - wingAngle) * length
        )

        path.move(to: firstWing)
        path.addLine(to: end)
        path.addLine(to: secondWing)
    }
}

private struct CourseDependencyPathAnnotationShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset = min(max(min(rect.width, rect.height) * 0.10, 6), 18)
        let start = CGPoint(x: rect.minX + inset, y: rect.maxY - inset)
        let end = CGPoint(x: rect.maxX - inset, y: rect.minY + inset)
        let controlOne = CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY - inset)
        let controlTwo = CGPoint(x: rect.minX + rect.width * 0.62, y: rect.minY + inset)

        path.move(to: start)
        path.addCurve(to: end, control1: controlOne, control2: controlTwo)
        addArrowHead(to: &path, at: end, from: controlTwo, in: rect)
        return path
    }

    private func addArrowHead(to path: inout Path, at end: CGPoint, from start: CGPoint, in rect: CGRect) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let length = min(max(min(rect.width, rect.height) * 0.18, 7), 15)
        let wingAngle = CGFloat.pi * 0.78
        let firstWing = CGPoint(
            x: end.x + cos(angle + wingAngle) * length,
            y: end.y + sin(angle + wingAngle) * length
        )
        let secondWing = CGPoint(
            x: end.x + cos(angle - wingAngle) * length,
            y: end.y + sin(angle - wingAngle) * length
        )

        path.move(to: firstWing)
        path.addLine(to: end)
        path.addLine(to: secondWing)
    }
}

private struct CourseWhiteboardOverlayView: View {
    let whiteboard: CourseWhiteboard
    let isPreviewing: Bool

    @State private var isVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 18)

                Text(whiteboard.title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(DS.Colors.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }

            if !whiteboard.steps.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(whiteboard.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(index + 1)")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundColor(DS.Colors.textOnAccent)
                                .frame(width: 16, height: 16)
                                .background(Circle().fill(DS.Colors.overlayCursorBlue.opacity(0.92)))

                            Text(step)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(DS.Colors.textSecondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(DS.Colors.surface1.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(DS.Colors.accentText.opacity(0.32), lineWidth: 0.8)
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(DS.Colors.overlayCursorBlue.opacity(0.92))
                .frame(width: 3)
                .padding(.vertical, 10)
        }
        .shadow(color: Color.black.opacity(0.24), radius: 14, x: 0, y: 8)
        .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.08), radius: 18, x: 0, y: 5)
        .opacity(isVisible ? (isPreviewing ? 0.68 : 1) : 0)
        .scaleEffect(isVisible ? (isPreviewing ? 0.988 : 1) : 0.975, anchor: .topLeading)
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: isVisible)
        .animation(.easeOut(duration: 0.18), value: isPreviewing)
        .onAppear {
            isVisible = true
        }
    }
}

private struct CourseLearningArtifactView: View {
    let artifact: CourseLearningArtifact
    let canSave: Bool
    let isSaved: Bool
    let onSave: () -> Void
    let onDismiss: () -> Void

    @State private var isVisible = false
    @State private var isHintVisible = false
    @State private var isAnswerVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: artifact.kind.symbolName)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 18, height: 18)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(artifact.kind.displayName.uppercased())
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(DS.Colors.textTertiary)
                            .lineLimit(1)

                        if let sourceTitle = compactSourceTitle {
                            Text(sourceTitle)
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(DS.Colors.accentText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(DS.Colors.accentText.opacity(0.10))
                                )
                        }
                    }

                    Text(artifact.title)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(DS.Colors.textPrimary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(DS.Colors.warningText)
                        .frame(width: 22, height: 22)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Dismiss checkpoint")
            }

            Text(artifact.prompt)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(DS.Colors.textSecondary)
                .lineSpacing(2)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)

            if isHintVisible, let hint = artifact.hint {
                artifactDetailRow(
                    title: "Hint",
                    text: hint,
                    systemName: "lightbulb"
                )
            }

            if isAnswerVisible, let answer = artifact.answer {
                artifactDetailRow(
                    title: "Answer",
                    text: answer,
                    systemName: "checkmark.seal"
                )
            }

            HStack(spacing: 7) {
                if artifact.hint != nil {
                    artifactButton(
                        title: isHintVisible ? "Hide Hint" : "Hint",
                        systemName: "lightbulb",
                        isActive: isHintVisible
                    ) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isHintVisible.toggle()
                        }
                    }
                }

                if artifact.answer != nil {
                    artifactButton(
                        title: isAnswerVisible ? "Hide Answer" : "Answer",
                        systemName: "checkmark.seal",
                        isActive: isAnswerVisible
                    ) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isAnswerVisible.toggle()
                        }
                    }
                }

                Spacer(minLength: 0)

                artifactIconButton(
                    systemName: isSaved ? "checkmark.circle.fill" : "square.and.arrow.down",
                    helpText: saveHelpText,
                    isActive: isSaved,
                    isDisabled: !canSave || isSaved,
                    action: onSave
                )
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(DS.Colors.surface1.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(DS.Colors.accentText.opacity(0.32), lineWidth: 0.8)
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(DS.Colors.accentText.opacity(0.92))
                .frame(width: 3)
                .padding(.vertical, 10)
        }
        .shadow(color: Color.black.opacity(0.24), radius: 14, x: 0, y: 8)
        .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.08), radius: 18, x: 0, y: 5)
        .opacity(isVisible ? 1 : 0)
        .scaleEffect(isVisible ? 1 : 0.975, anchor: .topLeading)
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: isVisible)
        .onAppear {
            isVisible = true
        }
    }

    private var compactSourceTitle: String? {
        guard let sourceTitle = artifact.sourceTitle else { return nil }
        let collapsed = sourceTitle
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else { return nil }
        guard collapsed.count > 28 else { return collapsed }

        let endIndex = collapsed.index(collapsed.startIndex, offsetBy: 28)
        return String(collapsed[..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
    }

    private func artifactDetailRow(title: String, text: String, systemName: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: systemName)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(DS.Colors.accentText)
                .frame(width: 14, height: 14)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)

                Text(text)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineSpacing(1.5)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(DS.Colors.borderSubtle.opacity(0.72), lineWidth: 0.7)
        )
    }

    private func artifactButton(
        title: String,
        systemName: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemName)
                    .font(.system(size: 9, weight: .bold))

                Text(title)
                    .font(.system(size: 9, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundColor(isActive ? DS.Colors.textOnAccent : DS.Colors.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(isActive ? DS.Colors.accent : Color.white.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(title)
    }

    private var saveHelpText: String {
        if isSaved {
            return "Saved to course notes"
        }
        if !canSave {
            return "Choose a course folder before saving"
        }
        return "Save checkpoint to course notes"
    }

    private func artifactIconButton(
        systemName: String,
        helpText: String,
        isActive: Bool,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(artifactIconButtonForeground(isActive: isActive, isDisabled: isDisabled))
                .frame(width: 24, height: 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActive ? DS.Colors.accent : Color.white.opacity(isDisabled ? 0.035 : 0.08))
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .disabled(isDisabled)
        .help(helpText)
    }

    private func artifactIconButtonForeground(isActive: Bool, isDisabled: Bool) -> Color {
        if isDisabled {
            return DS.Colors.textTertiary.opacity(0.45)
        }
        if isActive {
            return DS.Colors.textOnAccent
        }
        return DS.Colors.textSecondary
    }
}

private struct CourseDrawingConfirmationBarView: View {
    let contextLine: String
    let onConfirm: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Draw this?")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(1)

                Text(contextLine)
                    .font(.system(size: 8, weight: .semibold, design: .rounded))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            Spacer(minLength: 0)

            drawingDecisionButton(
                systemName: "checkmark",
                helpText: "Draw this",
                isPrimary: true,
                action: onConfirm
            )

            drawingDecisionButton(
                systemName: "xmark",
                helpText: "Dismiss preview",
                isPrimary: false,
                action: onDismiss
            )
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(DS.Colors.surface1.opacity(0.95))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(DS.Colors.accentText.opacity(0.34), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 12, x: 0, y: 6)
        .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.10), radius: 16, x: 0, y: 4)
    }

    private func drawingDecisionButton(
        systemName: String,
        helpText: String,
        isPrimary: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(isPrimary ? DS.Colors.textOnAccent : DS.Colors.textTertiary)
                .frame(width: 22, height: 22)
                .background(
                    Circle()
                        .fill(isPrimary ? DS.Colors.accent : Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(helpText)
    }
}

private struct CourseDrawingControlBarView: View {
    let contextLine: String
    let symbolName: String
    let isPinned: Bool
    let isSaved: Bool
    let controlState: CoursePanelDrawingControlState
    let onTogglePin: () -> Void
    let onUndo: () -> Void
    let onOpenSource: () -> Void
    let onOpenWhiteboard: () -> Void
    let onQuickCheck: () -> Void
    let onSave: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: symbolName)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 12, height: 12)

                Text(contextLine)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
            }
            .frame(width: 126, alignment: .leading)

            Spacer(minLength: 0)

            drawingButton(
                systemName: isPinned ? "pin.slash.fill" : "pin.fill",
                helpText: isPinned ? "Let drawing fade" : "Keep drawing on screen",
                isActive: isPinned,
                action: onTogglePin
            )

            drawingButton(
                systemName: "arrow.uturn.backward",
                helpText: "Undo last drawing step",
                action: onUndo
            )

            if controlState.hasSource {
                drawingButton(
                    systemName: "doc.text.magnifyingglass",
                    helpText: "Open source",
                    action: onOpenSource
                )
            }

            drawingButton(
                systemName: "rectangle.expand.vertical",
                helpText: controlState.whiteboardHelpText,
                isActive: controlState.hasWhiteboard,
                isDisabled: !controlState.canOpenWhiteboard && !controlState.hasWhiteboard,
                action: onOpenWhiteboard
            )

            drawingButton(
                systemName: "checkmark.bubble",
                helpText: controlState.quickCheckHelpText,
                isDisabled: !controlState.canStartQuickCheck,
                action: onQuickCheck
            )

            drawingButton(
                systemName: isSaved ? "checkmark.circle.fill" : "square.and.arrow.down",
                helpText: controlState.saveHelpText,
                isActive: isSaved,
                isDisabled: !controlState.canSave,
                action: onSave
            )

            drawingButton(
                systemName: "xmark",
                helpText: "Clear drawing",
                isDestructive: true,
                action: onClear
            )
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(DS.Colors.surface1.opacity(0.94))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(DS.Colors.accentText.opacity(0.30), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 12, x: 0, y: 6)
        .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.08), radius: 16, x: 0, y: 4)
    }

    private func drawingButton(
        systemName: String,
        helpText: String,
        isActive: Bool = false,
        isDestructive: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(buttonForegroundColor(
                    isActive: isActive,
                    isDestructive: isDestructive,
                    isDisabled: isDisabled
                ))
                .frame(width: 24, height: 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(buttonBackgroundColor(isActive: isActive, isDisabled: isDisabled))
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .disabled(isDisabled)
        .help(helpText)
    }

    private func buttonForegroundColor(isActive: Bool, isDestructive: Bool, isDisabled: Bool) -> Color {
        if isDisabled {
            return DS.Colors.textTertiary.opacity(0.45)
        }
        if isActive {
            return DS.Colors.textOnAccent
        }
        if isDestructive {
            return DS.Colors.warningText
        }
        return DS.Colors.textSecondary
    }

    private func buttonBackgroundColor(isActive: Bool, isDisabled: Bool) -> Color {
        if isDisabled {
            return Color.white.opacity(0.035)
        }
        return isActive ? DS.Colors.accent : Color.white.opacity(0.08)
    }
}

// MARK: - Blue Cursor Waveform

/// A small blue waveform that replaces the triangle cursor while
/// the user is holding the push-to-talk shortcut and speaking.
private struct BlueCursorWaveformView: View {
    let audioPowerLevel: CGFloat

    private let barCount = 5
    private let listeningBarProfile: [CGFloat] = [0.4, 0.7, 1.0, 0.7, 0.4]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 36.0)) { timelineContext in
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<barCount, id: \.self) { barIndex in
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(DS.Colors.overlayCursorBlue)
                        .frame(
                            width: 2,
                            height: barHeight(
                                for: barIndex,
                                timelineDate: timelineContext.date
                            )
                        )
                }
            }
            .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.6), radius: 6, x: 0, y: 0)
            .animation(.linear(duration: 0.08), value: audioPowerLevel)
        }
    }

    private func barHeight(for barIndex: Int, timelineDate: Date) -> CGFloat {
        let animationPhase = CGFloat(timelineDate.timeIntervalSinceReferenceDate * 3.6) + CGFloat(barIndex) * 0.35
        let normalizedAudioPowerLevel = max(audioPowerLevel - 0.008, 0)
        let easedAudioPowerLevel = pow(min(normalizedAudioPowerLevel * 2.85, 1), 0.76)
        let reactiveHeight = easedAudioPowerLevel * 10 * listeningBarProfile[barIndex]
        let idlePulse = (sin(animationPhase) + 1) / 2 * 1.5
        return 3 + reactiveHeight + idlePulse
    }
}

// MARK: - Blue Cursor Spinner

/// A small blue spinning indicator that replaces the triangle cursor
/// while the AI is processing a voice input.
private struct BlueCursorSpinnerView: View {
    @State private var isSpinning = false

    var body: some View {
        Circle()
            .trim(from: 0.15, to: 0.85)
            .stroke(
                AngularGradient(
                    colors: [
                        DS.Colors.overlayCursorBlue.opacity(0.0),
                        DS.Colors.overlayCursorBlue
                    ],
                    center: .center
                ),
                style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
            )
            .frame(width: 14, height: 14)
            .rotationEffect(.degrees(isSpinning ? 360 : 0))
            .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.6), radius: 6, x: 0, y: 0)
            .onAppear {
                withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) {
                    isSpinning = true
                }
            }
    }
}

// Manager for overlay windows — creates one per screen so the cursor
// buddy seamlessly follows the cursor across multiple monitors.
@MainActor
class OverlayWindowManager {
    private var overlayWindows: [OverlayWindow] = []
    var hasShownOverlayBefore = false

    static func contentFrame(for screenFrame: CGRect) -> CGRect {
        CGRect(origin: .zero, size: screenFrame.size)
    }

    func showOverlay(onScreens screens: [NSScreen], companionManager: CompanionManager) {
        // Hide any existing overlays
        hideOverlay()

        // Track if this is the first time showing overlay (welcome message)
        let isFirstAppearance = !hasShownOverlayBefore
        hasShownOverlayBefore = true

        // Create one overlay window per screen
        for screen in screens {
            let window = OverlayWindow(screen: screen)

            let contentView = BlueCursorView(
                screenFrame: screen.frame,
                isFirstAppearance: isFirstAppearance,
                companionManager: companionManager
            )

            let hostingView = PassthroughHostingView(rootView: contentView)
            hostingView.frame = Self.contentFrame(for: screen.frame)
            hostingView.autoresizingMask = [.width, .height]
            window.contentView = hostingView

            overlayWindows.append(window)
            window.orderFrontRegardless()
        }
    }

    func hideOverlay() {
        for window in overlayWindows {
            window.orderOut(nil)
            window.contentView = nil
        }
        overlayWindows.removeAll()
    }

    func setOverlayAcceptsMouseEvents(_ acceptsMouseEvents: Bool) {
        for window in overlayWindows {
            window.ignoresMouseEvents = !acceptsMouseEvents
        }
    }

    /// Fades out overlay windows over `duration` seconds, then removes them.
    func fadeOutAndHideOverlay(duration: TimeInterval = 0.4) {
        let windowsToFade = overlayWindows
        overlayWindows.removeAll()

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            for window in windowsToFade {
                window.animator().alphaValue = 0
            }
        }, completionHandler: {
            for window in windowsToFade {
                window.orderOut(nil)
                window.contentView = nil
            }
        })
    }

    func isShowingOverlay() -> Bool {
        return !overlayWindows.isEmpty
    }
}

// MARK: - Onboarding Video Player

/// NSViewRepresentable wrapping an AVPlayerLayer so HLS video plays
/// inside SwiftUI. Uses a custom NSView subclass to keep the player
/// layer sized to the view's bounds automatically.
private struct OnboardingVideoPlayerView: NSViewRepresentable {
    let player: AVPlayer?

    func makeNSView(context: Context) -> AVPlayerNSView {
        let view = AVPlayerNSView()
        view.player = player
        return view
    }

    func updateNSView(_ nsView: AVPlayerNSView, context: Context) {
        nsView.player = player
    }
}

private class AVPlayerNSView: NSView {
    var player: AVPlayer? {
        didSet { playerLayer.player = player }
    }

    private let playerLayer = AVPlayerLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }
}
