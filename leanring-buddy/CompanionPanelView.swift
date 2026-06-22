//
//  CompanionPanelView.swift
//  leanring-buddy
//
//  The SwiftUI content hosted inside the menu bar panel. Shows the companion
//  voice status, push-to-talk shortcut, and quick settings. Designed to feel
//  like Loom's recording panel — dark, rounded, minimal, and special.
//

import SwiftUI

struct CompanionPanelView: View {
    @ObservedObject var companionManager: CompanionManager
    var presentation: CompanionPanelPresentation = .menuBar

    var body: some View {
        if presentation == .notchOnboarding {
            notchOnboardingBody
        } else {
            menuBarBody
        }
    }

    private var notchOnboardingBody: some View {
        CourseNotchOnboardingView(
            courseWorkspaceStore: companionManager.courseWorkspaceStore,
            currentStep: currentCourseOnboardingStep,
            allPermissionsGranted: companionManager.allPermissionsGranted,
            hasMicrophonePermission: companionManager.hasMicrophonePermission,
            hasScreenRecordingPermission: companionManager.hasScreenRecordingPermission,
            screenRecordingPermissionNeedsRelaunch: companionManager.screenRecordingPermissionNeedsRelaunch,
            hasAccessibilityPermission: companionManager.hasAccessibilityPermission,
            accessibilityPermissionNeedsRelaunch: companionManager.accessibilityPermissionNeedsRelaunch,
            hasScreenContentPermission: companionManager.hasScreenContentPermission,
            hasCompletedOnboarding: companionManager.hasCompletedOnboarding,
            onRequestNextPermission: {
                requestNextCoursePermission()
            },
            onRelaunchForAccessibilityPermission: {
                companionManager.relaunchForAccessibilityPermission()
            },
            onRelaunchForScreenPermission: {
                companionManager.relaunchForScreenRecordingPermission()
            },
            onStartClicky: {
                companionManager.triggerOnboarding()
            },
            onDismiss: {
                NotificationCenter.default.post(name: .clickyDismissPanel, object: nil)
            }
        )
    }

    private var menuBarBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            panelHeader
            Divider()
                .background(DS.Colors.borderSubtle)
                .padding(.horizontal, 16)

            if shouldShowCourseOnboarding {
                compactCourseSetupSection
                    .padding(.top, 16)
                    .padding(.horizontal, 16)
            } else {
                CourseWorkspacePanelSection(courseWorkspaceStore: companionManager.courseWorkspaceStore)
                    .padding(.top, 16)
                    .padding(.horizontal, 16)

                if companionManager.hasActiveDrawingSurface && !companionManager.isDrawingPreviewing {
                    drawingControlsSection
                        .padding(.top, 10)
                        .padding(.horizontal, 16)
                }

                permissionsCopySection
                    .padding(.top, 12)
                    .padding(.horizontal, 16)

                if !companionManager.allPermissionsGranted {
                    settingsSection
                        .padding(.top, 12)
                        .padding(.horizontal, 16)
                }
            }

            if companionManager.hasCompletedOnboarding && companionManager.allPermissionsGranted {
                runtimeControlsSection
                    .padding(.top, 12)
                    .padding(.horizontal, 16)

            }

            if !shouldShowCourseOnboarding && !companionManager.hasCompletedOnboarding && companionManager.allPermissionsGranted {
                Spacer()
                    .frame(height: 16)

                startButton
                    .padding(.horizontal, 16)
            }

            Spacer()
                .frame(height: 12)

            Divider()
                .background(DS.Colors.borderSubtle)
                .padding(.horizontal, 16)

            footerSection
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .padding(.top, 8)
        .frame(width: CompanionPanelPresentation.menuBar.width)
        .background(panelBackground)
    }

    // MARK: - Drawing Controls

    private var drawingControlsSection: some View {
        let controlState = panelDrawingControlState

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: companionManager.activeWhiteboard == nil ? "scribble.variable" : "rectangle.on.rectangle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 2) {
                    Text(companionManager.activeWhiteboard == nil ? "Drawing" : "Whiteboard")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)

                    Text(drawingStatusText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                drawingControlButton(
                    systemName: companionManager.isScreenAnnotationPinned ? "pin.slash.fill" : "pin.fill",
                    helpText: companionManager.isScreenAnnotationPinned ? "Let drawing fade" : "Keep drawing on screen",
                    isActive: companionManager.isScreenAnnotationPinned,
                    action: companionManager.toggleCurrentDrawingPin
                )

                drawingControlButton(
                    systemName: "arrow.uturn.backward",
                    helpText: "Undo last drawing step",
                    action: companionManager.undoCurrentDrawingStep
                )

                if controlState.hasSource {
                    drawingControlButton(
                        systemName: "doc.text.magnifyingglass",
                        helpText: "Open source",
                        action: companionManager.openCurrentSourceCard
                    )
                }

                drawingControlButton(
                    systemName: "rectangle.expand.vertical",
                    helpText: controlState.whiteboardHelpText,
                    isActive: controlState.hasWhiteboard,
                    isDisabled: !controlState.canOpenWhiteboard && !controlState.hasWhiteboard,
                    action: companionManager.openCurrentDrawingAsWhiteboard
                )

                drawingControlButton(
                    systemName: "checkmark.bubble",
                    helpText: controlState.quickCheckHelpText,
                    isDisabled: !controlState.canStartQuickCheck,
                    action: companionManager.startQuickCheckFromCurrentDrawing
                )

                drawingControlButton(
                    systemName: "square.and.arrow.down",
                    helpText: controlState.saveHelpText,
                    isActive: companionManager.lastDrawingNoteURL != nil,
                    isDisabled: !controlState.canSave,
                    action: companionManager.saveCurrentDrawingToCourseNotes
                )

                drawingControlButton(
                    systemName: "xmark",
                    helpText: "Clear drawing",
                    isDestructive: true,
                    action: companionManager.clearCurrentDrawing
                )

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(glassPanelBackground(cornerRadius: 9))
    }

    private var panelDrawingControlState: CoursePanelDrawingControlState {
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

    private var drawingStatusText: String {
        if let activeDrawingSession = companionManager.activeDrawingSession {
            return activeDrawingSession.statusLine(isSaved: companionManager.lastDrawingNoteURL != nil)
        }

        if companionManager.isDrawingPreviewing {
            return "Previewing"
        }

        if companionManager.lastDrawingNoteURL != nil {
            return "Saved to course notes"
        }

        if let contextLine = companionManager.activeDrawingSession?.contextLine,
           !contextLine.isEmpty {
            return contextLine
        }

        let markCount = companionManager.activeScreenAnnotations.count
        let hasWhiteboard = companionManager.activeWhiteboard != nil
        if hasWhiteboard && markCount == 0 {
            return companionManager.isScreenAnnotationPinned ? "Board pinned" : "Board fading"
        }

        let markText = markCount == 1 ? "1 mark" : "\(markCount) marks"
        if hasWhiteboard {
            return companionManager.isScreenAnnotationPinned ? "Board + \(markText) pinned" : "Board + \(markText) fading"
        }

        return companionManager.isScreenAnnotationPinned ? "\(markText) pinned" : "\(markText) fading"
    }

    private func drawingControlButton(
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
                .foregroundColor(drawingControlForegroundColor(
                    isActive: isActive,
                    isDestructive: isDestructive,
                    isDisabled: isDisabled
                ))
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(drawingControlBackgroundColor(isActive: isActive, isDisabled: isDisabled))
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .disabled(isDisabled)
        .help(helpText)
    }

    private func drawingControlForegroundColor(isActive: Bool, isDestructive: Bool, isDisabled: Bool) -> Color {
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

    private func drawingControlBackgroundColor(isActive: Bool, isDisabled: Bool) -> Color {
        if isDisabled {
            return Color.white.opacity(0.035)
        }
        return isActive ? DS.Colors.accent : Color.white.opacity(0.08)
    }

    // MARK: - Header

    private var panelHeader: some View {
        HStack {
            HStack(spacing: 8) {
                // Animated status dot
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: statusDotColor.opacity(0.6), radius: 4)

                Text("Clicky")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(DS.Colors.textPrimary)
            }

            Spacer()

            Text(statusText)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(DS.Colors.textTertiary)

            Button(action: {
                NotificationCenter.default.post(name: .clickyDismissPanel, object: nil)
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .frame(width: 20, height: 20)
                    .background(.thinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help("Close")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var compactCourseSetupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: "display")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Open setup at the notch")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)

                    Text("Clicky will guide course setup from the top of your screen.")
                        .font(.system(size: 11))
                        .foregroundColor(DS.Colors.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button(action: {
                NotificationCenter.default.post(name: .clickyDismissPanel, object: nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    NotificationCenter.default.post(name: .clickyShowPanel, object: nil)
                }
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.to.line.compact")
                        .font(.system(size: 11, weight: .bold))
                    Text("Show Notch Setup")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(DS.Colors.textOnAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: DS.CornerRadius.medium, style: .continuous)
                        .fill(DS.Colors.accent)
                )
            }
            .buttonStyle(.plain)
            .pointerCursor()
        }
        .padding(12)
        .background(glassPanelBackground(cornerRadius: DS.CornerRadius.medium))
    }

    // MARK: - Permissions Copy

    @ViewBuilder
    private var permissionsCopySection: some View {
        if companionManager.courseWorkspaceStore.activeWorkspace == nil {
            Text("Start with one course folder. Clicky will keep the course memory beside your files.")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(DS.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if companionManager.hasCompletedOnboarding && companionManager.allPermissionsGranted {
            Text("Hold Control+Option to ask about the lecture, slide, or PDF on screen.")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(DS.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if companionManager.allPermissionsGranted {
            Text("You're all set. Start Clicky when your course folder is ready.")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(DS.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if companionManager.hasCompletedOnboarding {
            // Permissions were revoked after onboarding — tell user to re-grant
            VStack(alignment: .leading, spacing: 6) {
                Text("Permissions needed")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(DS.Colors.textSecondary)

                Text("Some permissions were revoked. Grant the items below to keep using Clicky.")
                    .font(.system(size: 11))
                    .foregroundColor(DS.Colors.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Hi, I'm Clicky.")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(DS.Colors.textSecondary)

                Text("Add a course folder, then ask about the slides, notes, PDFs, and assignments already on your Mac.")
                    .font(.system(size: 11))
                    .foregroundColor(DS.Colors.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Clicky only captures your screen when you ask.")
                    .font(.system(size: 11))
                    .foregroundColor(DS.Colors.warningText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Email + Start Button

    @ViewBuilder
    private var startButton: some View {
        if !companionManager.hasCompletedOnboarding && companionManager.allPermissionsGranted {
            let hasCourseWorkspace = companionManager.courseWorkspaceStore.activeWorkspace != nil
            Button(action: {
                guard hasCourseWorkspace else { return }
                companionManager.triggerOnboarding()
            }) {
                Text(hasCourseWorkspace ? "Start Clicky" : "Add a Course First")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(DS.Colors.textOnAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: DS.CornerRadius.large, style: .continuous)
                            .fill(hasCourseWorkspace ? DS.Colors.accent : DS.Colors.accent.opacity(0.4))
                    )
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .disabled(!hasCourseWorkspace)
        }
    }

    // MARK: - Permissions

    private var settingsSection: some View {
        VStack(spacing: 2) {
            Text("PERMISSIONS")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(DS.Colors.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 6)

            microphonePermissionRow

            accessibilityPermissionRow

            screenRecordingPermissionRow

            if companionManager.hasScreenRecordingPermission || companionManager.screenRecordingPermissionNeedsRelaunch {
                screenContentPermissionRow
            }
        }
    }

    private var accessibilityPermissionRow: some View {
        let isGranted = companionManager.hasAccessibilityPermission
        return HStack {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isGranted ? DS.Colors.textTertiary : DS.Colors.warning)
                    .frame(width: 16)

                Text("Accessibility")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
            }

            Spacer()

            if isGranted {
                HStack(spacing: 4) {
                    Circle()
                        .fill(DS.Colors.success)
                        .frame(width: 6, height: 6)
                    Text("Granted")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.success)
                }
            } else {
                HStack(spacing: 6) {
                    Button(action: {
                        companionManager.requestAccessibilityPermission()
                    }) {
                        Text("Grant")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(DS.Colors.textOnAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(DS.Colors.accent)
                            )
                    }
                    .buttonStyle(.plain)
                    .pointerCursor()

                    if companionManager.accessibilityPermissionNeedsRelaunch {
                        Button(action: {
                            companionManager.relaunchForAccessibilityPermission()
                        }) {
                            Text("Reopen")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(DS.Colors.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(.plain)
                        .pointerCursor()
                    } else {
                    Button(action: {
                        // Reveals the app in Finder so the user can drag it into
                        // the Accessibility list if it doesn't appear automatically
                        // (common with unsigned dev builds).
                        WindowPositionManager.revealAppInFinder()
                        companionManager.requestAccessibilityPermission()
                    }) {
                        Text("Find App")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(.plain)
                    .pointerCursor()
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var screenRecordingPermissionRow: some View {
        let isGranted = companionManager.hasScreenRecordingPermission
        return HStack {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.dashed.badge.record")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isGranted ? DS.Colors.textTertiary : DS.Colors.warning)
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Screen Recording")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(DS.Colors.textSecondary)

                    Text(isGranted
                         ? "Only takes a screenshot when you use the hotkey"
                         : (companionManager.screenRecordingPermissionNeedsRelaunch
                            ? "Reopen Clicky after granting"
                            : "Enable \(WindowPositionManager.runningAppPermissionDisplayName) in the list"))
                        .font(.system(size: 10))
                        .foregroundColor(DS.Colors.textTertiary)
                }
            }

            Spacer()

            if isGranted {
                HStack(spacing: 4) {
                    Circle()
                        .fill(DS.Colors.success)
                        .frame(width: 6, height: 6)
                    Text("Granted")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.success)
                }
            } else {
                HStack(spacing: 6) {
                    if !companionManager.screenRecordingPermissionNeedsRelaunch {
                        Button(action: {
                            companionManager.requestScreenRecordingPermission()
                        }) {
                            Text("Grant")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(DS.Colors.textOnAccent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(DS.Colors.accent)
                                )
                        }
                        .buttonStyle(.plain)
                        .pointerCursor()
                    }

                    if companionManager.screenRecordingPermissionNeedsRelaunch {
                        Button(action: {
                            companionManager.relaunchForScreenRecordingPermission()
                        }) {
                            Text("Reopen")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(DS.Colors.textOnAccent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(DS.Colors.accent)
                                )
                        }
                        .buttonStyle(.plain)
                        .pointerCursor()
                    } else {
                        Button(action: {
                            WindowPositionManager.revealAppInFinder()
                            companionManager.requestScreenRecordingPermission()
                        }) {
                            Text("Find App")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(DS.Colors.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(.plain)
                        .pointerCursor()
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var screenContentPermissionRow: some View {
        let isGranted = companionManager.hasScreenContentPermission
        return HStack {
            HStack(spacing: 8) {
                Image(systemName: "eye")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isGranted ? DS.Colors.textTertiary : DS.Colors.warning)
                    .frame(width: 16)

                Text("Screen Content")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
            }

            Spacer()

            if isGranted {
                HStack(spacing: 4) {
                    Circle()
                        .fill(DS.Colors.success)
                        .frame(width: 6, height: 6)
                    Text("Granted")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.success)
                }
            } else {
                Button(action: {
                    companionManager.requestScreenContentPermission()
                }) {
                    Text("Grant")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(DS.Colors.textOnAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(DS.Colors.accent)
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }
        }
        .padding(.vertical, 6)
    }

    private var microphonePermissionRow: some View {
        let isGranted = companionManager.hasMicrophonePermission
        return HStack {
            HStack(spacing: 8) {
                Image(systemName: "mic")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isGranted ? DS.Colors.textTertiary : DS.Colors.warning)
                    .frame(width: 16)

                Text("Microphone")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
            }

            Spacer()

            if isGranted {
                HStack(spacing: 4) {
                    Circle()
                        .fill(DS.Colors.success)
                        .frame(width: 6, height: 6)
                    Text("Granted")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.success)
                }
            } else {
                Button(action: {
                    companionManager.requestMicrophonePermission()
                }) {
                    Text("Grant")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(DS.Colors.textOnAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(DS.Colors.accent)
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }
        }
        .padding(.vertical, 6)
    }

    private func permissionRow(
        label: String,
        iconName: String,
        isGranted: Bool,
        settingsURL: String
    ) -> some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isGranted ? DS.Colors.textTertiary : DS.Colors.warning)
                    .frame(width: 16)

                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
            }

            Spacer()

            if isGranted {
                HStack(spacing: 4) {
                    Circle()
                        .fill(DS.Colors.success)
                        .frame(width: 6, height: 6)
                    Text("Granted")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.success)
                }
            } else {
                Button(action: {
                    if let url = URL(string: settingsURL) {
                        NSWorkspace.shared.open(url)
                    }
                }) {
                    Text("Grant")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(DS.Colors.textOnAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(DS.Colors.accent)
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - Runtime Controls

    private var runtimeControlsSection: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: companionManager.isOverlayVisible ? "cursorarrow.rays" : "cursorarrow")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(companionManager.isOverlayVisible ? DS.Colors.accentText : DS.Colors.textTertiary)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Cursor")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)

                    Text(companionManager.isOverlayVisible ? "On screen" : "Docked")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                }

                Spacer(minLength: 8)

                if companionManager.isOverlayVisible {
                    glassPillButton(
                        title: "Dock",
                        systemName: "arrow.up.to.line.compact",
                        helpText: "Dock Clicky",
                        action: {
                            companionManager.dockClickyCursor()
                            NotificationCenter.default.post(name: .clickyDismissPanel, object: nil)
                        }
                    )
                } else {
                    glassPillButton(
                        title: "Show",
                        systemName: "cursorarrow.motionlines",
                        helpText: "Show Clicky",
                        isPrimary: true,
                        action: {
                            companionManager.setClickyCursorEnabled(true)
                        }
                    )
                }
            }

            Divider()
                .background(DS.Colors.borderSubtle.opacity(0.55))

            modelPickerRow
        }
        .padding(10)
        .background(glassPanelBackground(cornerRadius: 11))
    }

    private func glassPillButton(
        title: String,
        systemName: String,
        helpText: String,
        isPrimary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemName)
                    .font(.system(size: 10, weight: .bold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(isPrimary ? DS.Colors.textOnAccent : DS.Colors.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(isPrimary ? DS.Colors.accent : Color.white.opacity(0.075))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(Color.white.opacity(isPrimary ? 0.0 : 0.1), lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(helpText)
    }

    private var speechToTextProviderRow: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "mic.badge.waveform")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .frame(width: 16)

                Text("Speech to Text")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
            }

            Spacer()

            Text(companionManager.buddyDictationManager.transcriptionProviderDisplayName)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(DS.Colors.textTertiary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Model Picker

    private var modelPickerRow: some View {
        HStack {
            Text("Model")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(DS.Colors.textSecondary)

            Spacer()

            HStack(spacing: 0) {
                modelOptionButton(label: "Sonnet", modelID: "claude-sonnet-4-6")
                modelOptionButton(label: "Opus", modelID: "claude-opus-4-6")
            }
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.thinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 0.6)
            )
        }
        .padding(.vertical, 4)
    }

    private func modelOptionButton(label: String, modelID: String) -> some View {
        let isSelected = companionManager.selectedModel == modelID
        return Button(action: {
            companionManager.setSelectedModel(modelID)
        }) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(isSelected ? DS.Colors.textPrimary : DS.Colors.textTertiary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isSelected ? Color.white.opacity(0.1) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack {
            Button(action: {
                NSApp.terminate(nil)
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .medium))
                    Text("Quit")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(DS.Colors.textTertiary)
            }
            .buttonStyle(.plain)
            .pointerCursor()

            if companionManager.hasCompletedOnboarding {
                Spacer()

                Button(action: {
                    companionManager.replayOnboarding()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "play.circle")
                            .font(.system(size: 11, weight: .medium))
                        Text("Replay")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(DS.Colors.textTertiary)
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }
        }
    }

    // MARK: - Visual Helpers

    private var panelBackground: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(DS.Colors.background.opacity(0.72))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
                )
                .padding(.top, 6)

            PanelNotchShape()
                .fill(.ultraThinMaterial)
                .overlay(
                    PanelNotchShape()
                        .fill(DS.Colors.background.opacity(0.72))
                )
                .frame(width: 18, height: 9)
        }
        .shadow(color: Color.black.opacity(0.34), radius: 22, x: 0, y: 12)
        .shadow(color: Color.black.opacity(0.18), radius: 4, x: 0, y: 2)
    }

    private func glassPanelBackground(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.white.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.09), lineWidth: 0.8)
            )
    }

    private var shouldShowCourseOnboarding: Bool {
        !companionManager.isStudentCopilotReady
    }

    private var currentCourseOnboardingStep: CourseOnboardingStep {
        guard let activeWorkspace = companionManager.courseWorkspaceStore.activeWorkspace else {
            return .folder
        }

        if !companionManager.courseWorkspaceStore.hasConfirmedCourseName {
            return .name
        }

        if activeWorkspace.indexedDocumentCount == 0 {
            return .sources
        }

        if !companionManager.courseWorkspaceStore.hasLearnerOnboardingProfile {
            return .learner
        }

        if !companionManager.hasCompletedOnboarding,
           companionManager.courseWorkspaceStore.canvasContext.course == nil,
           companionManager.courseWorkspaceStore.canvasContext.discoveredCourses?.isEmpty == false {
            return .canvas
        }

        if !companionManager.hasCompletedOnboarding,
           !companionManager.courseWorkspaceStore.hasReviewedCanvasOnboarding {
            return .canvas
        }

        if !companionManager.allPermissionsGranted {
            return .access
        }

        if !companionManager.hasCompletedOnboarding {
            return .ask
        }

        return .ask
    }

    private func requestNextCoursePermission() {
        if !companionManager.hasMicrophonePermission {
            companionManager.requestMicrophonePermission()
            return
        }

        if !companionManager.hasAccessibilityPermission {
            if companionManager.accessibilityPermissionNeedsRelaunch {
                companionManager.relaunchForAccessibilityPermission()
            } else {
                companionManager.requestAccessibilityPermission()
            }
            return
        }

        if !companionManager.hasScreenRecordingPermission {
            if companionManager.screenRecordingPermissionNeedsRelaunch {
                companionManager.relaunchForScreenRecordingPermission()
            } else {
                companionManager.requestScreenRecordingPermission()
            }
            return
        }

        if !companionManager.hasScreenContentPermission {
            companionManager.requestScreenContentPermission()
        }
    }

    private var statusDotColor: Color {
        if !companionManager.isOverlayVisible {
            return DS.Colors.textTertiary
        }
        switch companionManager.voiceState {
        case .idle:
            return DS.Colors.success
        case .listening:
            return DS.Colors.blue400
        case .processing, .responding:
            return DS.Colors.blue400
        }
    }

    private var statusText: String {
        if companionManager.courseWorkspaceStore.activeWorkspace == nil {
            return "Course"
        }
        if !companionManager.isStudentCopilotReady {
            return "Setup"
        }
        if !companionManager.isOverlayVisible {
            return "Ready"
        }
        switch companionManager.voiceState {
        case .idle:
            return "Active"
        case .listening:
            return "Listening"
        case .processing:
            return "Processing"
        case .responding:
            return "Responding"
        }
    }

}

private struct PanelNotchShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
