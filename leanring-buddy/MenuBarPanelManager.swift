//
//  MenuBarPanelManager.swift
//  leanring-buddy
//
//  Manages the NSStatusItem (menu bar icon) and a custom borderless NSPanel
//  that drops down below it when clicked. The panel hosts a SwiftUI view
//  (CompanionPanelView) via NSHostingView. Uses the same NSPanel pattern as
//  FloatingSessionButton and GlobalPushToTalkOverlay for consistency.
//
//  The panel is non-activating so it does not steal focus from the user's
//  current app, and auto-dismisses when the user clicks outside.
//

import AppKit
import QuartzCore
import SwiftUI

/// Custom NSPanel subclass that can become the key window even with
/// .nonactivatingPanel style, allowing text fields to receive focus.
private class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private struct HardwareNotchMetrics {
    let centerX: CGFloat
    let bottomY: CGFloat
    let width: CGFloat
}

struct NotchDockGeometry {
    static let commandDockIconHomeInsetX: CGFloat = CourseCommandDockView.clickyBadgeIconCenterX
    static let commandDockIconHomeEdgeInset: CGFloat = 6
    static let commandDockReceiverSide: CGFloat = 34
    static let commandDockDragHotZoneEdgeInset: CGFloat = 12

    static func hardwareCenterX(in screenFrame: CGRect) -> CGFloat {
        screenFrame.midX
    }

    static func hardwareAnchorCenterX(
        rawGapCenterX: CGFloat,
        normalizedGapCenterX: CGFloat,
        screenFrame: CGRect
    ) -> CGFloat {
        let physicalMidpoint = hardwareCenterX(in: screenFrame)
        let plausibleCandidates = [rawGapCenterX, normalizedGapCenterX].filter { candidate in
            candidate >= screenFrame.minX - 1 && candidate <= screenFrame.maxX + 1
        }
        let bestCandidate = plausibleCandidates.min { lhs, rhs in
            abs(lhs - physicalMidpoint) < abs(rhs - physicalMidpoint)
        }
        // The hardware notch is physically centered. Auxiliary top-area
        // metadata can drift when macOS reports menu-bar-safe regions, so only
        // trust it for tiny coordinate normalization differences.
        let maximumTrustedDrift = min(max(screenFrame.width * 0.025, 18), 36)

        guard let bestCandidate,
              abs(bestCandidate - physicalMidpoint) <= maximumTrustedDrift else {
            return physicalMidpoint
        }

        return bestCandidate
    }

    static func centeredOriginX(
        centerX: CGFloat,
        width: CGFloat,
        screenFrame: CGRect,
        edgeInset: CGFloat
    ) -> CGFloat {
        min(
            max(centerX - (width / 2), screenFrame.minX + edgeInset),
            screenFrame.maxX - width - edgeInset
        )
    }

    static func commandDockIconHomeFrame(in panelFrame: CGRect) -> CGRect {
        let targetSide = min(
            max(CourseCommandDockView.badgeHomeSide + 4, 30),
            max(panelFrame.height - 14, 30)
        )
        let halfSide = targetSide / 2
        let centerX = min(
            max(panelFrame.minX + commandDockIconHomeInsetX, panelFrame.minX + halfSide + commandDockIconHomeEdgeInset),
            panelFrame.maxX - halfSide - commandDockIconHomeEdgeInset
        )

        return CGRect(
            x: centerX - halfSide,
            y: panelFrame.midY - halfSide,
            width: targetSide,
            height: targetSide
        )
    }

    static func commandDockReceiverFrame(in panelFrame: CGRect) -> CGRect {
        let targetSide = min(
            max(commandDockReceiverSide, 28),
            max(panelFrame.height - 14, 28)
        )
        let halfSide = targetSide / 2
        let centerX = panelFrame.midX
        let centerY = panelFrame.maxY - halfSide - 5

        return CGRect(
            x: centerX - halfSide,
            y: centerY - halfSide,
            width: targetSide,
            height: targetSide
        )
    }

    static func commandDockCursorHomeFrame(in panelFrame: CGRect) -> CGRect {
        commandDockIconHomeFrame(in: panelFrame)
    }

    static func commandDockTargetPanelFrame(
        currentFrame: CGRect,
        expandedFrame: CGRect?,
        isHiding: Bool
    ) -> CGRect {
        guard !isHiding, let expandedFrame else {
            return currentFrame
        }

        return expandedFrame
    }

    static func commandDockDragHotZoneFrame(
        centerX: CGFloat,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        safeAreaTopInset: CGFloat,
        notchWidth: CGFloat?
    ) -> CGRect {
        let safeBandHeight = max(safeAreaTopInset, screenFrame.maxY - visibleFrame.maxY)
        let hotZoneHeight = min(max(safeBandHeight + 88, 96), 138)
        let hotZoneWidth = min(
            screenFrame.width - (commandDockDragHotZoneEdgeInset * 2),
            max(CourseCommandDockView.preferredWidth + 112, (notchWidth ?? 0) + 260)
        )
        return CGRect(
            x: centeredOriginX(
                centerX: centerX,
                width: hotZoneWidth,
                screenFrame: screenFrame,
                edgeInset: commandDockDragHotZoneEdgeInset
            ),
            y: screenFrame.maxY - hotZoneHeight,
            width: hotZoneWidth,
            height: hotZoneHeight
        )
    }

    static func displayFrame(_ displayFrame: CGRect, matches screenFrame: CGRect) -> Bool {
        let tolerance: CGFloat = 1
        if
            abs(displayFrame.minX - screenFrame.minX) <= tolerance
            && abs(displayFrame.minY - screenFrame.minY) <= tolerance
            && abs(displayFrame.width - screenFrame.width) <= tolerance
            && abs(displayFrame.height - screenFrame.height) <= tolerance {
            return true
        }

        let screenSizedTolerance = max(tolerance, min(screenFrame.width, screenFrame.height) * 0.02)
        guard
            abs(displayFrame.width - screenFrame.width) <= screenSizedTolerance,
            abs(displayFrame.height - screenFrame.height) <= screenSizedTolerance
        else {
            return false
        }

        let targetCenter = CGPoint(x: displayFrame.midX, y: displayFrame.midY)
        let screenCenter = CGPoint(x: screenFrame.midX, y: screenFrame.midY)
        return abs(targetCenter.x - screenCenter.x) <= screenSizedTolerance
            && abs(targetCenter.y - screenCenter.y) <= screenSizedTolerance
    }

    static func overlayDockFinalTarget(
        menuBarTarget: CGPoint,
        targetRect: CGRect?,
        overlaySize: CGSize
    ) -> CGPoint {
        guard let targetRect else {
            return CGPoint(
                x: max(10, min(menuBarTarget.x, overlaySize.width - 10)),
                y: max(6, min(menuBarTarget.y, 18))
            )
        }

        return CGPoint(
            x: max(targetRect.minX + 4, min(targetRect.midX, targetRect.maxX - 4)),
            y: max(targetRect.minY + 4, min(targetRect.midY, targetRect.maxY - 4))
        )
    }

    static func overlayDockVisibleLandingTarget(
        finalTarget: CGPoint,
        targetRect: CGRect?,
        overlaySize: CGSize
    ) -> CGPoint {
        let landingY: CGFloat
        if let targetRect {
            let closeApproachOffset = min(max(targetRect.height * 0.32, 6), 12)
            landingY = max(12, min(targetRect.maxY + closeApproachOffset, overlaySize.height - 12))
        } else {
            landingY = max(28, min(finalTarget.y + 18, overlaySize.height - 12))
        }

        return CGPoint(
            x: max(10, min(finalTarget.x, overlaySize.width - 10)),
            y: landingY
        )
    }
}

private struct NotchPanelFrames {
    let expanded: NSRect
    let collapsedInSafeAreaBand: NSRect
}

private struct CommandDockFrames {
    let displayFrame: NSRect
    let expanded: NSRect
    let collapsedInSafeAreaBand: NSRect
}

private struct CompanionCursorDockTarget {
    let screenLocation: CGPoint
    let screenFrame: CGRect
    let displayFrame: CGRect
    let shouldPulseStatusItem: Bool
}

private struct CursorDockCatchView: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(DS.Colors.accentSubtle.opacity(0.88))
                .overlay(
                    Circle()
                        .stroke(DS.Colors.accentText.opacity(0.58), lineWidth: 1.1)
                )
                .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.38), radius: 9, x: 0, y: 0)

            Image(systemName: "cursorarrow.motionlines")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(DS.Colors.accentText)
                .shadow(color: DS.Colors.overlayCursorBlue.opacity(0.55), radius: 6, x: 0, y: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@MainActor
final class MenuBarPanelManager: NSObject {
    private static let cursorDockReceiverAutoDismissDelay: TimeInterval = 1.65
    private static let dragSummonedCommandDockDismissDelay: TimeInterval = 1.15

    private var statusItem: NSStatusItem?
    private var panel: NSPanel?
    private var commandDockPanel: NSPanel?
    private var clickOutsideMonitor: Any?
    private var dragSummonGlobalMonitor: Any?
    private var dragSummonLocalMonitor: Any?
    private var dismissPanelObserver: NSObjectProtocol?
    private var showPanelObserver: NSObjectProtocol?
    private var showCommandDockObserver: NSObjectProtocol?
    private var showTransientCommandDockObserver: NSObjectProtocol?
    private var dismissCommandDockObserver: NSObjectProtocol?
    private var toggleCommandDockObserver: NSObjectProtocol?
    private var notchOnboardingSizeObserver: NSObjectProtocol?
    private var activePresentation: CompanionPanelPresentation?
    private var latestCursorDockTargetShouldPulseStatusItem = true
    private var latestCursorDockCatchFrame: NSRect?
    private var cursorDockCatchPanel: NSPanel?
    private var cursorDockCatchHideWorkItem: DispatchWorkItem?
    private var commandDockAutoDismissWorkItem: DispatchWorkItem?
    private var commandDockHideGeneration = 0
    private var isCommandDockHiding = false
    private var didOpenCommandDockFromDragHotZone = false

    private let companionManager: CompanionManager

    init(companionManager: CompanionManager) {
        self.companionManager = companionManager
        super.init()
        companionManager.refreshMenuBarDockTarget = { [weak self] in
            self?.prepareCursorDockHome() ?? false
        }
        companionManager.playMenuBarDockCatch = { [weak self] in
            self?.playStatusItemDockCatch()
        }
        companionManager.onAllPermissionsGrantedDidChange = { [weak self] in
            self?.syncPanelPresentationIfNeeded()
        }
        createStatusItem()
        installDragSummonMonitor()

        dismissPanelObserver = NotificationCenter.default.addObserver(
            forName: .clickyDismissPanel,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hidePanel()
                self?.hideCommandDock()
            }
        }

        showPanelObserver = NotificationCenter.default.addObserver(
            forName: .clickyShowPanel,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hideCommandDock()
                self?.showPanel()
            }
        }

        showCommandDockObserver = NotificationCenter.default.addObserver(
            forName: .clickyShowCommandDock,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.showCommandDock()
            }
        }

        showTransientCommandDockObserver = NotificationCenter.default.addObserver(
            forName: .clickyShowTransientCommandDock,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.showCommandDock(autoDismissAfter: 2.3)
            }
        }

        dismissCommandDockObserver = NotificationCenter.default.addObserver(
            forName: .clickyDismissCommandDock,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hideCommandDock()
            }
        }

        toggleCommandDockObserver = NotificationCenter.default.addObserver(
            forName: .clickyToggleCommandDock,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.toggleCommandDock()
            }
        }

        notchOnboardingSizeObserver = NotificationCenter.default.addObserver(
            forName: .clickyNotchOnboardingSizeDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.resizeVisibleNotchPanelToFit(animated: true)
            }
        }
    }

    deinit {
        if let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = dragSummonGlobalMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = dragSummonLocalMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let observer = dismissPanelObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = showPanelObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = showCommandDockObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = showTransientCommandDockObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = dismissCommandDockObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = toggleCommandDockObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = notchOnboardingSizeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        cursorDockCatchHideWorkItem?.cancel()
        cursorDockCatchHideWorkItem = nil
        if let cursorDockCatchPanel {
            Task { @MainActor [cursorDockCatchPanel] in
                cursorDockCatchPanel.orderOut(nil)
            }
        }
        cursorDockCatchPanel = nil
        commandDockAutoDismissWorkItem?.cancel()
        commandDockAutoDismissWorkItem = nil
    }

    private func installDragSummonMonitor() {
        let eventMask: NSEvent.EventTypeMask = [.leftMouseDragged, .leftMouseUp]
        dragSummonGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: eventMask) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleDragSummonEvent(event)
            }
        }
        dragSummonLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: eventMask) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleDragSummonEvent(event)
            }
            return event
        }
    }

    // MARK: - Status Item

    private func createStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        guard let button = statusItem?.button else { return }

        button.image = makeClickyMenuBarIcon()
        button.image?.isTemplate = true
        button.wantsLayer = true
        button.action = #selector(statusItemClicked)
        button.target = self

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.updateCompanionDockTarget()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.updateCompanionDockTarget()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.updateCompanionDockTarget()
        }
    }

    /// Draws the clicky triangle as a menu bar icon. Uses the same shape
    /// and rotation as the in-app cursor so the menu bar icon matches.
    private func makeClickyMenuBarIcon() -> NSImage {
        let iconSize: CGFloat = 18
        let image = NSImage(size: NSSize(width: iconSize, height: iconSize))
        image.lockFocus()

        let triangleSize = iconSize * 0.7
        let cx = iconSize * 0.50
        let cy = iconSize * 0.50
        let height = triangleSize * sqrt(3.0) / 2.0

        let top = CGPoint(x: cx, y: cy + height / 1.5)
        let bottomLeft = CGPoint(x: cx - triangleSize / 2, y: cy - height / 3)
        let bottomRight = CGPoint(x: cx + triangleSize / 2, y: cy - height / 3)

        let angle = 35.0 * .pi / 180.0
        func rotate(_ point: CGPoint) -> CGPoint {
            let dx = point.x - cx, dy = point.y - cy
            let cosA = CGFloat(cos(angle)), sinA = CGFloat(sin(angle))
            return CGPoint(x: cx + cosA * dx - sinA * dy, y: cy + sinA * dx + cosA * dy)
        }

        let path = NSBezierPath()
        path.move(to: rotate(top))
        path.line(to: rotate(bottomLeft))
        path.line(to: rotate(bottomRight))
        path.close()

        NSColor.black.setFill()
        path.fill()

        image.unlockFocus()
        return image
    }

    /// Opens the panel automatically on app launch so the user sees
    /// permissions and the start button right away.
    func showPanelOnLaunch() {
        // Small delay so the status item has time to appear in the menu bar
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.showPanel()
        }
    }

    @objc private func statusItemClicked() {
        updateCompanionDockTarget()

        if shouldRouteStatusItemClickToCommandDock {
            if let commandDockPanel, commandDockPanel.isVisible {
                hideCommandDock()
            } else {
                hidePanel()
                showCommandDock()
            }
            return
        }

        if let panel, panel.isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    // MARK: - Panel Lifecycle

    private func showPanel() {
        updateCompanionDockTarget()

        let presentation = preferredPresentation
        ClickyDebugLog.write("panel showPanel preferred=\(presentation) active=\(String(describing: activePresentation)) workspace=\(companionManager.courseWorkspaceStore.activeWorkspace?.displayName ?? "nil") completed=\(companionManager.hasCompletedOnboarding) ready=\(companionManager.allPermissionsGranted) courseReady=\(companionManager.isStudentCopilotReady)")
        if panel == nil || activePresentation != presentation {
            recreatePanel(presentation: presentation)
        }

        switch presentation {
        case .menuBar:
            positionPanelBelowStatusItem()
            panel?.makeKeyAndOrderFront(nil)
            panel?.orderFrontRegardless()
        case .notchOnboarding:
            showNotchPanelFromSafeAreaBand()
        }

        installClickOutsideMonitor()
    }

    private func hidePanel() {
        removeClickOutsideMonitor()
        ClickyDebugLog.write("panel hidePanel active=\(String(describing: activePresentation)) workspace=\(companionManager.courseWorkspaceStore.activeWorkspace?.displayName ?? "nil") completed=\(companionManager.hasCompletedOnboarding) ready=\(companionManager.allPermissionsGranted) courseReady=\(companionManager.isStudentCopilotReady)")

        if activePresentation == .notchOnboarding {
            hideNotchPanelIntoSafeAreaBand()
        } else {
            panel?.orderOut(nil)
        }
    }

    /// Recreates the panel when permission state changes which panel surface
    /// should be visible, for example after the access step completes.
    private func syncPanelPresentationIfNeeded() {
        guard let panel, panel.isVisible else { return }

        let presentation = preferredPresentation
        guard activePresentation != presentation else { return }

        recreatePanel(presentation: presentation)
        switch presentation {
        case .menuBar:
            positionPanelBelowStatusItem()
            panel.makeKeyAndOrderFront(nil)
            panel.orderFrontRegardless()
        case .notchOnboarding:
            showNotchPanelFromSafeAreaBand()
        }
    }

    private func handleDragSummonEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDragged:
            summonCommandDockIfDragIsInTopHotZone()
        case .leftMouseUp:
            scheduleDragSummonedDockDismissIfNeeded()
        default:
            break
        }
    }

    private func summonCommandDockIfDragIsInTopHotZone() {
        let mouseLocation = NSEvent.mouseLocation
        guard isPointInCommandDockDragHotZone(mouseLocation) else { return }

        guard canShowCommandDock else {
            if panel?.isVisible != true {
                showPanel()
            }
            return
        }

        if commandDockPanel?.isVisible == true, !isCommandDockHiding {
            cancelCommandDockAutoDismiss()
            return
        }

        didOpenCommandDockFromDragHotZone = true
        showCommandDock()
    }

    private func scheduleDragSummonedDockDismissIfNeeded() {
        guard didOpenCommandDockFromDragHotZone else { return }
        didOpenCommandDockFromDragHotZone = false

        guard companionManager.courseWorkspaceStore.pendingDropDecision == nil else { return }
        scheduleCommandDockAutoDismiss(after: Self.dragSummonedCommandDockDismissDelay)
    }

    private func isPointInCommandDockDragHotZone(_ point: CGPoint) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) })
            ?? screenForNotchPresentation() else {
            return false
        }

        return commandDockDragHotZoneFrame(for: screen).contains(point)
    }

    private func commandDockDragHotZoneFrame(for screen: NSScreen) -> CGRect {
        let notchMetrics = hardwareNotchMetrics(for: screen)
        return NotchDockGeometry.commandDockDragHotZoneFrame(
            centerX: notchMetrics?.centerX ?? NotchDockGeometry.hardwareCenterX(in: screen.frame),
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            safeAreaTopInset: screen.safeAreaInsets.top,
            notchWidth: notchMetrics?.width
        )
    }

    private func toggleCommandDock() {
        if let commandDockPanel, commandDockPanel.isVisible {
            hideCommandDock()
        } else {
            showCommandDock()
        }
    }

    private var canShowCommandDock: Bool {
        companionManager.isStudentCopilotReady
    }

    private var shouldRouteStatusItemClickToCommandDock: Bool {
        canShowCommandDock
    }

    private func showCommandDock(autoDismissAfter delay: TimeInterval? = nil) {
        guard canShowCommandDock else {
            ClickyDebugLog.write("dock blocked delay=\(String(describing: delay)) workspace=\(companionManager.courseWorkspaceStore.activeWorkspace?.displayName ?? "nil") completed=\(companionManager.hasCompletedOnboarding) ready=\(companionManager.allPermissionsGranted) courseReady=\(companionManager.isStudentCopilotReady)")
            hideCommandDock()
            if activePresentation != .notchOnboarding || panel?.isVisible != true {
                showPanel()
            }
            return
        }
        ClickyDebugLog.write("dock showCommandDock delay=\(String(describing: delay)) workspace=\(companionManager.courseWorkspaceStore.activeWorkspace?.displayName ?? "nil") completed=\(companionManager.hasCompletedOnboarding) ready=\(companionManager.allPermissionsGranted) courseReady=\(companionManager.isStudentCopilotReady)")

        let commandDockWasVisible = commandDockPanel?.isVisible == true
        let commandDockWasTransient = commandDockAutoDismissWorkItem != nil
        let commandDockWasHiding = isCommandDockHiding
        commandDockHideGeneration += 1
        let showGeneration = commandDockHideGeneration
        isCommandDockHiding = false
        if delay == nil {
            cancelCommandDockAutoDismiss()
        }
        forceHidePanelForCommandDock()
        if commandDockPanel == nil {
            recreateCommandDockPanel()
        }

        let dockFrames = commandDockFrames()
        if commandDockWasVisible {
            if let dockFrames {
                setCommandDockFrame(dockFrames.expanded, display: true)
            } else {
                positionCommandDockPanel()
            }
            commandDockPanel?.alphaValue = 1
            commandDockPanel?.orderFrontRegardless()
            updateCompanionDockTarget()
        } else {
            if let dockFrames {
                setCommandDockFrame(dockFrames.collapsedInSafeAreaBand, display: true)
            } else {
                positionCommandDockPanel()
            }

            commandDockPanel?.alphaValue = 0
            commandDockPanel?.makeKeyAndOrderFront(nil)
            commandDockPanel?.orderFrontRegardless()
            updateCompanionDockTarget()

            NSAnimationContext.runAnimationGroup { context in
                context.duration = dockFrames == nil ? 0.18 : 0.34
                context.timingFunction = dockFrames == nil
                    ? CAMediaTimingFunction(name: .easeOut)
                    : CAMediaTimingFunction(controlPoints: 0.18, 0.96, 0.2, 1.0)
                if let dockFrames {
                    commandDockPanel?.animator().setFrame(dockFrames.expanded, display: true)
                }
                commandDockPanel?.animator().alphaValue = 1
            } completionHandler: { [weak self, weak commandDockPanel] in
                Task { @MainActor [weak self, weak commandDockPanel] in
                    guard let self,
                          self.commandDockHideGeneration == showGeneration,
                          commandDockPanel?.isVisible == true else {
                        return
                    }

                    if let dockFrames = self.commandDockFrames() {
                        self.setCommandDockFrame(dockFrames.expanded, display: false)
                    }
                    self.updateCompanionDockTarget()
                }
            }
        }

        if commandDockWasVisible {
            pinVisibleCommandDockToNotchOnNextRunLoop()
        }

        if let delay, (!commandDockWasVisible || commandDockWasTransient || commandDockWasHiding) {
            scheduleCommandDockAutoDismiss(after: delay)
        }
    }

    private func hideCommandDock() {
        cancelCommandDockAutoDismiss()
        guard let commandDockPanel, commandDockPanel.isVisible else { return }
        ClickyDebugLog.write("dock hideCommandDock workspace=\(companionManager.courseWorkspaceStore.activeWorkspace?.displayName ?? "nil") completed=\(companionManager.hasCompletedOnboarding) ready=\(companionManager.allPermissionsGranted) courseReady=\(companionManager.isStudentCopilotReady)")
        let dockFrames = commandDockFrames()
        commandDockHideGeneration += 1
        let hideGeneration = commandDockHideGeneration
        isCommandDockHiding = true

        NSAnimationContext.runAnimationGroup { context in
            context.duration = dockFrames == nil ? 0.14 : 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            if let dockFrames {
                commandDockPanel.animator().setFrame(dockFrames.collapsedInSafeAreaBand, display: true)
            }
            commandDockPanel.animator().alphaValue = 0
        } completionHandler: { [weak self, weak commandDockPanel] in
            Task { @MainActor [weak self, weak commandDockPanel] in
                guard let self, self.commandDockHideGeneration == hideGeneration else { return }
                commandDockPanel?.orderOut(nil)
                commandDockPanel?.alphaValue = 1
                if let dockFrames {
                    self.setCommandDockFrame(dockFrames.expanded, display: false)
                }
                self.isCommandDockHiding = false
                self.updateCompanionDockTarget()
            }
        }
    }

    private func forceHidePanelForCommandDock() {
        removeClickOutsideMonitor()
        guard let panel else { return }
        panel.animator().alphaValue = panel.alphaValue
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    private func scheduleCommandDockAutoDismiss(after delay: TimeInterval) {
        commandDockAutoDismissWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.hideCommandDock()
            }
        }
        commandDockAutoDismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func cancelCommandDockAutoDismiss() {
        commandDockAutoDismissWorkItem?.cancel()
        commandDockAutoDismissWorkItem = nil
    }

    private func recreateCommandDockPanel() {
        commandDockPanel?.orderOut(nil)

        let commandDockView = CourseCommandDockView(
            courseWorkspaceStore: companionManager.courseWorkspaceStore,
            companionManager: companionManager,
            onAsk: { [weak self] question in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.cancelCommandDockAutoDismiss()
                    self.pinVisibleCommandDockToNotchOnNextRunLoop()
                    self.updateCompanionDockTarget()
                    self.companionManager.submitTypedQuestion(question, keepsCommandDockVisible: true)
                }
            },
            onShowPanel: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.hideCommandDock()
                    self?.showPanel()
                }
            },
            onDismiss: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.hideCommandDock()
                }
            }
        )
            .environment(\.colorScheme, .dark)

        let hostingView = NSHostingView(rootView: commandDockView)
        hostingView.frame = NSRect(
            x: 0,
            y: 0,
            width: CourseCommandDockView.preferredWidth,
            height: CourseCommandDockView.preferredHeight
        )
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = .clear

        let dockPanel = KeyablePanel(
            contentRect: hostingView.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        dockPanel.isFloatingPanel = true
        dockPanel.level = .statusBar
        dockPanel.isOpaque = false
        dockPanel.backgroundColor = .clear
        dockPanel.hasShadow = false
        dockPanel.hidesOnDeactivate = false
        dockPanel.isExcludedFromWindowsMenu = true
        dockPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        dockPanel.isRestorable = false
        dockPanel.isMovableByWindowBackground = false
        dockPanel.titleVisibility = .hidden
        dockPanel.titlebarAppearsTransparent = true
        dockPanel.contentView = hostingView

        commandDockPanel = dockPanel
    }

    private func recreatePanel(presentation: CompanionPanelPresentation) {
        panel?.orderOut(nil)
        panel = nil
        activePresentation = presentation

        let companionPanelView = CompanionPanelView(
            companionManager: companionManager,
            presentation: presentation
        )
            .environment(\.colorScheme, .dark)
            .frame(width: presentation.width)

        let hostingView = NSHostingView(rootView: companionPanelView)
        hostingView.frame = NSRect(x: 0, y: 0, width: presentation.width, height: presentation.fallbackHeight)
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = .clear

        let styleMask: NSWindow.StyleMask = presentation == .notchOnboarding
            ? [.borderless]
            : [.borderless, .nonactivatingPanel]

        let menuBarPanel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: presentation.width, height: presentation.fallbackHeight),
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )

        menuBarPanel.isFloatingPanel = true
        menuBarPanel.level = presentation == .notchOnboarding ? .statusBar : .floating
        menuBarPanel.ignoresMouseEvents = false
        menuBarPanel.acceptsMouseMovedEvents = true
        menuBarPanel.isOpaque = false
        menuBarPanel.backgroundColor = .clear
        menuBarPanel.hasShadow = false
        menuBarPanel.hidesOnDeactivate = false
        menuBarPanel.isExcludedFromWindowsMenu = true
        menuBarPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        menuBarPanel.isRestorable = false
        menuBarPanel.isMovableByWindowBackground = false
        menuBarPanel.titleVisibility = .hidden
        menuBarPanel.titlebarAppearsTransparent = true

        menuBarPanel.contentView = hostingView
        panel = menuBarPanel
    }

    private func positionPanelBelowStatusItem() {
        guard let panel else { return }
        guard let buttonWindow = statusItem?.button?.window else { return }
        updateCompanionDockTarget()

        let statusItemFrame = buttonWindow.frame
        let panelWidth = activePresentation?.width ?? CompanionPanelPresentation.menuBar.width
        let gapBelowMenuBar: CGFloat = 4

        // Calculate the panel's content height from the hosting view's fitting size
        // so the panel snugly wraps the SwiftUI content instead of using a fixed height.
        let fittingSize = panel.contentView?.fittingSize ?? CGSize(
            width: panelWidth,
            height: CompanionPanelPresentation.menuBar.fallbackHeight
        )
        let actualPanelHeight = fittingSize.height

        // Horizontally center the panel beneath the status item icon
        let panelOriginX = statusItemFrame.midX - (panelWidth / 2)
        let panelOriginY = statusItemFrame.minY - actualPanelHeight - gapBelowMenuBar

        panel.setFrame(
            NSRect(x: panelOriginX, y: panelOriginY, width: panelWidth, height: actualPanelHeight),
            display: true
        )
    }

    @discardableResult
    private func updateCompanionDockTarget() -> Bool {
        if let dockTarget = commandDockCursorDockTarget()
            ?? topSafeAreaCursorDockTarget()
            ?? statusItemCursorDockTarget() {
            applyCursorDockTarget(dockTarget)
            return true
        }

        latestCursorDockCatchFrame = nil
        companionManager.clearMenuBarDockTarget()
        return false
    }

    @discardableResult
    private func prepareCursorDockHome() -> Bool {
        if let dockTarget = prepareCommandDockCursorDockHome()
            ?? topSafeAreaCursorDockTarget()
            ?? statusItemCursorDockTarget() {
            applyCursorDockTarget(dockTarget)
            return true
        }

        latestCursorDockCatchFrame = nil
        companionManager.clearMenuBarDockTarget()
        return false
    }

    private func applyCursorDockTarget(_ dockTarget: CompanionCursorDockTarget) {
        latestCursorDockTargetShouldPulseStatusItem = dockTarget.shouldPulseStatusItem
        latestCursorDockCatchFrame = dockTarget.screenFrame
        companionManager.setMenuBarDockTarget(
            screenLocation: dockTarget.screenLocation,
            screenFrame: dockTarget.screenFrame,
            displayFrame: dockTarget.displayFrame
        )
    }

    private func prepareCommandDockCursorDockHome() -> CompanionCursorDockTarget? {
        guard companionManager.courseWorkspaceStore.activeWorkspace != nil else {
            return commandDockCursorDockTarget()
        }

        if let commandDockPanel, commandDockPanel.isVisible, !isCommandDockHiding {
            positionCommandDockPanel()
            if commandDockAutoDismissWorkItem != nil {
                scheduleCommandDockAutoDismiss(after: Self.cursorDockReceiverAutoDismissDelay)
            }
            return commandDockCursorDockTarget()
        }

        return commandDockSafeAreaCursorDockTarget() ?? topSafeAreaCursorDockTarget()
    }

    private func commandDockSafeAreaCursorDockTarget() -> CompanionCursorDockTarget? {
        guard companionManager.courseWorkspaceStore.activeWorkspace != nil else { return nil }
        if commandDockPanel == nil {
            recreateCommandDockPanel()
        }
        guard let dockFrames = commandDockFrames() else { return nil }

        let targetFrame = NotchDockGeometry.commandDockReceiverFrame(in: dockFrames.collapsedInSafeAreaBand)
        guard targetFrame.width > 4, targetFrame.height > 4 else { return nil }

        return CompanionCursorDockTarget(
            screenLocation: CGPoint(x: targetFrame.midX, y: targetFrame.midY),
            screenFrame: targetFrame,
            displayFrame: dockFrames.displayFrame,
            shouldPulseStatusItem: false
        )
    }

    private func commandDockCursorDockTarget(allowHidden: Bool = false) -> CompanionCursorDockTarget? {
        guard let commandDockPanel else {
            return nil
        }
        guard allowHidden || commandDockPanel.isVisible else { return nil }

        let dockFrames = commandDockFrames()
        guard let screen = screenForNotchPresentation()
            ?? commandDockPanel.screen
            ?? NSScreen.main else {
            return nil
        }
        let panelFrame = NotchDockGeometry.commandDockTargetPanelFrame(
            currentFrame: commandDockPanel.frame,
            expandedFrame: dockFrames?.expanded,
            isHiding: isCommandDockHiding
        )
        guard panelFrame.width > 40, panelFrame.height > 12 else { return nil }
        let targetFrame = isCommandDockHiding
            ? NotchDockGeometry.commandDockReceiverFrame(in: panelFrame)
            : NotchDockGeometry.commandDockCursorHomeFrame(in: panelFrame)
        let displayFrame = dockFrames?.displayFrame ?? screen.frame

        return CompanionCursorDockTarget(
            screenLocation: CGPoint(x: targetFrame.midX, y: targetFrame.midY),
            screenFrame: targetFrame,
            displayFrame: displayFrame,
            shouldPulseStatusItem: false
        )
    }

    private func statusItemCursorDockTarget() -> CompanionCursorDockTarget? {
        guard let button = statusItem?.button,
              let buttonWindow = button.window,
              let screen = buttonWindow.screen else {
            return nil
        }

        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonRectInScreen = buttonWindow.convertToScreen(buttonRectInWindow)
        guard buttonRectInScreen.width > 2, buttonRectInScreen.height > 2 else {
            return nil
        }

        return CompanionCursorDockTarget(
            screenLocation: CGPoint(x: buttonRectInScreen.midX, y: buttonRectInScreen.midY),
            screenFrame: buttonRectInScreen.insetBy(dx: -2, dy: -2),
            displayFrame: screen.frame,
            shouldPulseStatusItem: true
        )
    }

    private func topSafeAreaCursorDockTarget() -> CompanionCursorDockTarget? {
        guard let screen = screenForNotchPresentation(), screen.safeAreaInsets.top > 0 else {
            return nil
        }

        let screenFrame = screen.frame
        let visibleFrame = screen.visibleFrame
        let notchMetrics = hardwareNotchMetrics(for: screen)
        let safeBandHeight = max(screen.safeAreaInsets.top, screenFrame.maxY - visibleFrame.maxY)
        guard safeBandHeight > 0 else { return nil }

        let anchorX = notchMetrics?.centerX ?? NotchDockGeometry.hardwareCenterX(in: screenFrame)
        let anchorTopY = notchMetrics?.bottomY ?? visibleFrame.maxY
        let targetWidth: CGFloat = 34
        let targetHeight = min(max(safeBandHeight - 8, 22), 30)
        let targetTopY = screenFrame.maxY - 4
        let targetOriginY = min(
            max(anchorTopY + 2, targetTopY - targetHeight),
            screenFrame.maxY - targetHeight - 2
        )
        let targetFrame = NSRect(
            x: clampedOriginX(centerX: anchorX, width: targetWidth, in: screenFrame, edgeInset: 8),
            y: targetOriginY,
            width: targetWidth,
            height: targetHeight
        )

        return CompanionCursorDockTarget(
            screenLocation: CGPoint(x: targetFrame.midX, y: targetFrame.midY),
            screenFrame: targetFrame,
            displayFrame: screenFrame,
            shouldPulseStatusItem: false
        )
    }

    private func playStatusItemDockCatch() {
        guard latestCursorDockTargetShouldPulseStatusItem else {
            playCursorDockCatch()
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            return
        }

        guard let button = statusItem?.button else { return }

        button.wantsLayer = true
        let previousTintColor = button.contentTintColor
        button.contentTintColor = NSColor.systemBlue

        let scaleAnimation = CAKeyframeAnimation(keyPath: "transform.scale")
        scaleAnimation.values = [1.0, 1.24, 0.9, 1.0]
        scaleAnimation.keyTimes = [0.0, 0.34, 0.68, 1.0]
        scaleAnimation.duration = 0.36
        scaleAnimation.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeOut)
        ]

        let opacityAnimation = CAKeyframeAnimation(keyPath: "opacity")
        opacityAnimation.values = [1.0, 0.76, 1.0]
        opacityAnimation.keyTimes = [0.0, 0.45, 1.0]
        opacityAnimation.duration = 0.28
        opacityAnimation.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeIn)
        ]

        button.layer?.add(scaleAnimation, forKey: "clickyDockCatchScale")
        button.layer?.add(opacityAnimation, forKey: "clickyDockCatchOpacity")

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { [weak button] in
            button?.contentTintColor = previousTintColor
        }
    }

    private func playCursorDockCatch() {
        let dockTargetFrame: NSRect
        if let latestCursorDockCatchFrame {
            dockTargetFrame = latestCursorDockCatchFrame
        } else if let fallbackDockFrame = topSafeAreaCursorDockTarget()?.screenFrame {
            dockTargetFrame = fallbackDockFrame
        } else {
            return
        }

        cursorDockCatchHideWorkItem?.cancel()
        let homeFrame = dockTargetFrame.insetBy(dx: -4, dy: -3)
        let startFrame = homeFrame.insetBy(dx: 5, dy: 3)
        let peakFrame = homeFrame.insetBy(dx: -5, dy: -4)

        let catchPanel: NSPanel
        if let existingPanel = cursorDockCatchPanel {
            catchPanel = existingPanel
        } else {
            let hostingView = NSHostingView(rootView: CursorDockCatchView())
            hostingView.frame = NSRect(origin: .zero, size: homeFrame.size)

            catchPanel = NSPanel(
                contentRect: homeFrame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            catchPanel.isFloatingPanel = true
            catchPanel.level = .statusBar
            catchPanel.isOpaque = false
            catchPanel.backgroundColor = .clear
            catchPanel.hasShadow = false
            catchPanel.hidesOnDeactivate = false
            catchPanel.isExcludedFromWindowsMenu = true
            catchPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            catchPanel.isRestorable = false
            catchPanel.ignoresMouseEvents = true
            catchPanel.contentView = hostingView
            cursorDockCatchPanel = catchPanel
        }

        catchPanel.contentView?.frame = NSRect(origin: .zero, size: homeFrame.size)
        catchPanel.alphaValue = 0
        catchPanel.setFrame(startFrame, display: true)
        catchPanel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.08
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            catchPanel.animator().alphaValue = 1
            catchPanel.animator().setFrame(peakFrame, display: true)
        } completionHandler: {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                catchPanel.animator().setFrame(homeFrame, display: true)
            } completionHandler: {
                let hideWorkItem = DispatchWorkItem { [weak self, weak catchPanel] in
                    Task { @MainActor [weak self, weak catchPanel] in
                        NSAnimationContext.runAnimationGroup { context in
                            context.duration = 0.16
                            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                            catchPanel?.animator().alphaValue = 0
                        } completionHandler: {
                            Task { @MainActor [weak self, weak catchPanel] in
                                catchPanel?.orderOut(nil)
                                catchPanel?.alphaValue = 1
                                self?.cursorDockCatchHideWorkItem = nil
                            }
                        }
                    }
                }
                Task { @MainActor in
                    self.cursorDockCatchHideWorkItem = hideWorkItem
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.26, execute: hideWorkItem)
                }
            }
        }
    }

    private func positionPanelBelowScreenNotch() {
        guard let panel, let frames = notchPanelFrames() else { return }
        panel.setFrame(frames.expanded, display: true)
    }

    private func positionCommandDockPanel() {
        guard let commandDockPanel else { return }
        if let dockFrames = commandDockFrames() {
            setCommandDockFrame(dockFrames.expanded, display: true)
            return
        }

        let screen = screenForNotchPresentation()
        let screenFrame = screen?.frame ?? NSScreen.main?.frame ?? .zero
        let visibleFrame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? screenFrame
        let fittingSize = commandDockPanel.contentView?.fittingSize ?? CGSize(
            width: CourseCommandDockView.preferredWidth,
            height: CourseCommandDockView.preferredHeight
        )
        let dockWidth = CourseCommandDockView.preferredWidth
        let dockHeight = max(fittingSize.height, CourseCommandDockView.preferredHeight)
        let notchMetrics = hardwareNotchMetrics(for: screen)
        let anchorX = notchMetrics?.centerX ?? NotchDockGeometry.hardwareCenterX(in: screenFrame)
        let anchorTopY = notchMetrics?.bottomY ?? visibleFrame.maxY
        let originX = clampedOriginX(
            centerX: anchorX,
            width: dockWidth,
            in: screenFrame,
            edgeInset: 10
        )
        let originY = max(
            screenFrame.minY + 10,
            anchorTopY - dockHeight - (notchMetrics == nil ? 6 : 3)
        )

        setCommandDockFrame(
            NSRect(x: originX, y: originY, width: dockWidth, height: dockHeight),
            display: true
        )
    }

    private func setCommandDockFrame(_ frame: NSRect, display: Bool) {
        guard let commandDockPanel else { return }
        commandDockPanel.setFrame(frame, display: display)
        commandDockPanel.contentView?.frame = NSRect(origin: .zero, size: frame.size)
    }

    private func pinVisibleCommandDockToNotchOnNextRunLoop() {
        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let commandDockPanel = self.commandDockPanel,
                  commandDockPanel.isVisible else {
                return
            }

            self.positionCommandDockPanel()
            self.updateCompanionDockTarget()
        }
    }

    private func commandDockFrames() -> CommandDockFrames? {
        guard let commandDockPanel else { return nil }

        let screen = screenForNotchPresentation()
        let screenFrame = screen?.frame ?? NSScreen.main?.frame ?? .zero
        let visibleFrame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? screenFrame
        let fittingSize = commandDockPanel.contentView?.fittingSize ?? CGSize(
            width: CourseCommandDockView.preferredWidth,
            height: CourseCommandDockView.preferredHeight
        )
        let dockWidth = CourseCommandDockView.preferredWidth
        let dockHeight = max(fittingSize.height, CourseCommandDockView.preferredHeight)
        let notchMetrics = hardwareNotchMetrics(for: screen)
        let anchorX = notchMetrics?.centerX ?? NotchDockGeometry.hardwareCenterX(in: screenFrame)
        let anchorTopY = notchMetrics?.bottomY ?? visibleFrame.maxY
        let edgeInset: CGFloat = 10
        let expandedFrame = NSRect(
            x: clampedOriginX(centerX: anchorX, width: dockWidth, in: screenFrame, edgeInset: edgeInset),
            y: max(screenFrame.minY + edgeInset, anchorTopY - dockHeight - (notchMetrics == nil ? 6 : 3)),
            width: dockWidth,
            height: dockHeight
        )

        let safeBandHeight = max(screen?.safeAreaInsets.top ?? 0, screenFrame.maxY - visibleFrame.maxY)
        let collapsedWidth = min(max((notchMetrics?.width ?? 140) + 34, 172), dockWidth - 112)
        let collapsedHeight = min(max(safeBandHeight - 9, 20), 28)
        let collapsedTopY = screenFrame.maxY - 4
        let collapsedFrame = NSRect(
            x: clampedOriginX(centerX: anchorX, width: collapsedWidth, in: screenFrame, edgeInset: edgeInset),
            y: min(
                max(anchorTopY + 2, collapsedTopY - collapsedHeight),
                screenFrame.maxY - collapsedHeight - 2
            ),
            width: collapsedWidth,
            height: collapsedHeight
        )

        return CommandDockFrames(
            displayFrame: screenFrame,
            expanded: expandedFrame,
            collapsedInSafeAreaBand: collapsedFrame
        )
    }

    private func showNotchPanelFromSafeAreaBand() {
        ClickyDebugLog.write("panel showNotchPanel workspace=\(companionManager.courseWorkspaceStore.activeWorkspace?.displayName ?? "nil") completed=\(companionManager.hasCompletedOnboarding) ready=\(companionManager.allPermissionsGranted) courseReady=\(companionManager.isStudentCopilotReady)")
        guard let panel, let frames = notchPanelFrames() else {
            positionPanelBelowScreenNotch()
            NSApp.activate(ignoringOtherApps: true)
            panel?.makeKeyAndOrderFront(nil)
            panel?.orderFrontRegardless()
            return
        }

        if panel.isVisible {
            panel.alphaValue = 1
            positionPanelBelowScreenNotch()
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            panel.orderFrontRegardless()
            return
        }

        panel.alphaValue = 0
        panel.setFrame(frames.expanded, display: true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        pinVisibleNotchPanelToNotchOnNextRunLoop()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.38
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.18, 0.96, 0.2, 1.0)
            panel.animator().alphaValue = 1
        }
    }

    private func resizeVisibleNotchPanelToFit(animated: Bool) {
        guard activePresentation == .notchOnboarding,
              let panel,
              panel.isVisible,
              let frames = notchPanelFrames() else {
            return
        }

        let currentFrame = panel.frame
        guard abs(currentFrame.origin.x - frames.expanded.origin.x) > 0.5
            || abs(currentFrame.origin.y - frames.expanded.origin.y) > 0.5
            || abs(currentFrame.width - frames.expanded.width) > 0.5
            || abs(currentFrame.height - frames.expanded.height) > 0.5 else {
            return
        }

        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.84, 0.24, 1.0)
                panel.animator().setFrame(frames.expanded, display: true)
            }
        } else {
            panel.setFrame(frames.expanded, display: true)
        }
    }

    private func pinVisibleNotchPanelToNotchOnNextRunLoop() {
        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let panel = self.panel,
                  panel.isVisible,
                  self.activePresentation == .notchOnboarding else {
                return
            }

            self.positionPanelBelowScreenNotch()
        }
    }

    private func hideNotchPanelIntoSafeAreaBand() {
        ClickyDebugLog.write("panel hideNotchPanel workspace=\(companionManager.courseWorkspaceStore.activeWorkspace?.displayName ?? "nil") completed=\(companionManager.hasCompletedOnboarding) ready=\(companionManager.allPermissionsGranted) courseReady=\(companionManager.isStudentCopilotReady)")
        guard let panel, panel.isVisible, let frames = notchPanelFrames() else {
            panel?.orderOut(nil)
            return
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(frames.collapsedInSafeAreaBand, display: true)
            panel.animator().alphaValue = 0
        } completionHandler: {
            panel.orderOut(nil)
            panel.alphaValue = 1
        }
    }

    private func notchPanelFrames() -> NotchPanelFrames? {
        guard let panel else { return nil }

        let screen = screenForNotchPresentation()
        let screenFrame = screen?.frame ?? NSScreen.main?.frame ?? .zero
        let visibleFrame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? screenFrame
        let panelWidth = activePresentation?.width ?? CompanionPanelPresentation.notchOnboarding.width
        let fittingSize = panel.contentView?.fittingSize ?? CGSize(
            width: panelWidth,
            height: CompanionPanelPresentation.notchOnboarding.fallbackHeight
        )
        let actualPanelHeight = fittingSize.height
        let notchMetrics = hardwareNotchMetrics(for: screen)
        let anchorX = notchMetrics?.centerX ?? NotchDockGeometry.hardwareCenterX(in: screenFrame)
        let anchorTopY = notchMetrics?.bottomY ?? visibleFrame.maxY
        let gapBelowHardwareNotch: CGFloat = notchMetrics == nil ? 4 : 2
        let edgeInset: CGFloat = 8
        let expandedOriginX = clampedOriginX(
            centerX: anchorX,
            width: panelWidth,
            in: screenFrame,
            edgeInset: edgeInset
        )
        let expandedOriginY = max(
            screenFrame.minY + edgeInset,
            anchorTopY - actualPanelHeight - gapBelowHardwareNotch
        )
        let expandedFrame = NSRect(
            x: expandedOriginX,
            y: expandedOriginY,
            width: panelWidth,
            height: actualPanelHeight
        )

        let safeBandHeight = max(screen?.safeAreaInsets.top ?? 0, screenFrame.maxY - visibleFrame.maxY)
        let collapsedWidth = min(
            max((notchMetrics?.width ?? 150) + 52, 218),
            panelWidth - 64
        )
        let collapsedHeight = min(max(safeBandHeight - 8, 22), 30)
        let collapsedOriginX = clampedOriginX(
            centerX: anchorX,
            width: collapsedWidth,
            in: screenFrame,
            edgeInset: edgeInset
        )
        let collapsedTopY = screenFrame.maxY - 4
        let collapsedOriginY = min(
            max(anchorTopY + 2, collapsedTopY - collapsedHeight),
            screenFrame.maxY - collapsedHeight - 2
        )
        let collapsedFrame = NSRect(
            x: collapsedOriginX,
            y: collapsedOriginY,
            width: collapsedWidth,
            height: collapsedHeight
        )

        return NotchPanelFrames(expanded: expandedFrame, collapsedInSafeAreaBand: collapsedFrame)
    }

    private func clampedOriginX(centerX: CGFloat, width: CGFloat, in screenFrame: NSRect, edgeInset: CGFloat) -> CGFloat {
        NotchDockGeometry.centeredOriginX(
            centerX: centerX,
            width: width,
            screenFrame: screenFrame,
            edgeInset: edgeInset
        )
    }

    private func screenForNotchPresentation() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation

        if let statusScreen = statusItem?.button?.window?.screen,
           hardwareNotchMetrics(for: statusScreen) != nil {
            return statusScreen
        }

        if let mouseScreen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }),
           hardwareNotchMetrics(for: mouseScreen) != nil {
            return mouseScreen
        }

        if let panel,
           panel.isVisible,
           let panelScreen = panel.screen,
           hardwareNotchMetrics(for: panelScreen) != nil {
            return panelScreen
        }

        if let commandDockPanel,
           commandDockPanel.isVisible,
           let panelScreen = commandDockPanel.screen,
           hardwareNotchMetrics(for: panelScreen) != nil {
            return panelScreen
        }

        return NSScreen.screens.first { hardwareNotchMetrics(for: $0) != nil }
            ?? NSScreen.screens.first { $0.frame.contains(mouseLocation) }
            ?? statusItem?.button?.window?.screen
            ?? NSScreen.main
    }

    private func hardwareNotchMetrics(for screen: NSScreen?) -> HardwareNotchMetrics? {
        guard let screen, screen.safeAreaInsets.top > 0 else { return nil }
        let screenFrame = screen.frame

        guard let leftArea = screen.auxiliaryTopLeftArea,
              let rightArea = screen.auxiliaryTopRightArea,
              !leftArea.isEmpty,
              !rightArea.isEmpty else {
            return HardwareNotchMetrics(
                centerX: NotchDockGeometry.hardwareCenterX(in: screenFrame),
                bottomY: screenFrame.maxY - screen.safeAreaInsets.top,
                width: 0
            )
        }

        let normalizedLeftArea = normalizedAuxiliaryTopArea(leftArea, for: screenFrame)
        let normalizedRightArea = normalizedAuxiliaryTopArea(rightArea, for: screenFrame)
        guard normalizedRightArea.minX > normalizedLeftArea.maxX else {
            return HardwareNotchMetrics(
                centerX: NotchDockGeometry.hardwareCenterX(in: screenFrame),
                bottomY: screenFrame.maxY - screen.safeAreaInsets.top,
                width: 0
            )
        }

        let notchWidth = normalizedRightArea.minX - normalizedLeftArea.maxX
        let rawGapCenterX = (leftArea.maxX + rightArea.minX) / 2
        let normalizedGapCenterX = (normalizedLeftArea.maxX + normalizedRightArea.minX) / 2

        return HardwareNotchMetrics(
            centerX: NotchDockGeometry.hardwareAnchorCenterX(
                rawGapCenterX: rawGapCenterX,
                normalizedGapCenterX: normalizedGapCenterX,
                screenFrame: screenFrame
            ),
            bottomY: min(normalizedLeftArea.minY, normalizedRightArea.minY),
            width: notchWidth
        )
    }

    private func normalizedAuxiliaryTopArea(_ area: NSRect, for screenFrame: NSRect) -> NSRect {
        // Depending on display arrangement, macOS may report auxiliary notch
        // areas in either screen-local or global coordinates. Keep the raw
        // center available above, but normalize here for width and vertical
        // safe-area math.
        let appearsScreenLocalX = area.minX >= -1
            && area.maxX <= screenFrame.width + 1
            && abs(screenFrame.minX) > 0.5
        let appearsScreenLocalY = area.minY >= -1
            && area.maxY <= screenFrame.height + 1
            && abs(screenFrame.minY) > 0.5

        return area.offsetBy(
            dx: appearsScreenLocalX ? screenFrame.minX : 0,
            dy: appearsScreenLocalY ? screenFrame.minY : 0
        )
    }

    private var preferredPresentation: CompanionPanelPresentation {
        if !companionManager.isStudentCopilotReady {
            return .notchOnboarding
        }

        return .menuBar
    }

    private var shouldKeepNotchOnboardingOpen: Bool {
        activePresentation == .notchOnboarding
            && !companionManager.isStudentCopilotReady
    }

    // MARK: - Click Outside Dismissal

    /// Installs a global event monitor that hides the panel when the user clicks
    /// anywhere outside it — the same transient dismissal behavior as NSPopover.
    /// Uses a short delay so that system permission dialogs (triggered by Grant
    /// buttons in the panel) don't immediately dismiss the panel when they appear.
    private func installClickOutsideMonitor() {
        removeClickOutsideMonitor()

        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self, let panel = self.panel else { return }

            // Check if the click is inside the status item button — if so, the
            // statusItemClicked handler will toggle the panel, so don't also hide.
            let clickLocation = NSEvent.mouseLocation
            if panel.frame.contains(clickLocation) {
                return
            }

            // Delay dismissal slightly to avoid closing the panel when
            // a system permission dialog appears (e.g. microphone access).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                guard panel.isVisible else { return }
                guard !self.shouldKeepNotchOnboardingOpen else { return }

                // If permissions aren't all granted yet, a system dialog
                // may have focus — don't dismiss during onboarding.
                if !self.companionManager.allPermissionsGranted && !NSApp.isActive {
                    return
                }

                self.hidePanel()
            }
        }
    }

    private func removeClickOutsideMonitor() {
        if let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
            clickOutsideMonitor = nil
        }
    }
}
