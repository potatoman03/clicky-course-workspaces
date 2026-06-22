//
//  CourseNotchOnboardingView.swift
//  leanring-buddy
//
//  First-run course setup anchored below the Mac hardware notch.
//

import SwiftUI
import UniformTypeIdentifiers

enum CourseOnboardingStep: Int, CaseIterable, Identifiable {
    case folder
    case name
    case sources
    case learner
    case canvas
    case access
    case ask

    var id: Int { rawValue }
}

struct CourseNotchOnboardingView: View {
    @ObservedObject var courseWorkspaceStore: CourseWorkspaceStore

    let currentStep: CourseOnboardingStep
    let allPermissionsGranted: Bool
    let hasMicrophonePermission: Bool
    let hasScreenRecordingPermission: Bool
    let screenRecordingPermissionNeedsRelaunch: Bool
    let hasAccessibilityPermission: Bool
    let accessibilityPermissionNeedsRelaunch: Bool
    let hasScreenContentPermission: Bool
    let hasCompletedOnboarding: Bool
    let onRequestNextPermission: () -> Void
    let onRelaunchForAccessibilityPermission: () -> Void
    let onRelaunchForScreenPermission: () -> Void
    let onStartClicky: () -> Void
    let onDismiss: () -> Void

    @State private var isDropTargeted = false
    @State private var learnerStyle = "Visual"
    @State private var learnerPace = "Guided"
    @State private var learnerFocus = "Lecture"
    @State private var learnerSupport = "Examples"
    @State private var learnerCheckIn = "Check"
    @State private var learnerAnalogy = "Use"
    @State private var courseNameDraft = ""
    @State private var hasEditedCourseNameDraft = false
    @State private var hasAppliedLearnerRecommendation = false
    @State private var hasEditedLearnerSelection = false
    @State private var isLearnerAdvancedExpanded = false

    var body: some View {
        VStack(spacing: 10) {
            stageRow

            if let pendingDropDecision = courseWorkspaceStore.pendingDropDecision {
                pendingDropDecisionLane(pendingDropDecision)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if currentStep == .name {
                courseNameLane
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if currentStep == .learner {
                learnerSetupLane
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if currentStep == .canvas {
                canvasSetupLane
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if currentStep == .ask {
                readyHandoffLane
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if shouldShowDropLane {
                dropLane
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, shouldShowExpandedLane ? 12 : 14)
        .background(notchDockBackground)
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .frame(width: CompanionPanelPresentation.notchOnboarding.width)
        .onDrop(
            of: [UTType.fileURL.identifier],
            isTargeted: $isDropTargeted,
            perform: courseWorkspaceStore.handleDroppedItemProviders
        )
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: currentStep)
        .animation(.spring(response: 0.26, dampingFraction: 0.78), value: isDropTargeted)
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: courseWorkspaceStore.pendingDropDecision?.id)
        .onAppear {
            syncCourseNameDraftIfNeeded()
            applyRecommendedLearnerDefaultsIfNeeded()
            notifySizeDidChange()
        }
        .onChange(of: currentStep) {
            syncCourseNameDraftIfNeeded()
            applyRecommendedLearnerDefaultsIfNeeded()
            notifySizeDidChange()
        }
        .onChange(of: courseWorkspaceStore.activeWorkspace) {
            syncCourseNameDraftIfNeeded(force: true)
            notifySizeDidChange()
        }
        .onChange(of: courseWorkspaceStore.canvasContext) {
            if !hasEditedLearnerSelection {
                hasAppliedLearnerRecommendation = false
            }
            applyRecommendedLearnerDefaultsIfNeeded()
            notifySizeDidChange()
        }
        .onChange(of: courseWorkspaceStore.pendingDropDecision?.id) {
            notifySizeDidChange()
        }
        .onChange(of: isLearnerAdvancedExpanded) {
            notifySizeDidChange()
        }
    }

    private var notchDockBackground: some View {
        let dockShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        return ZStack {
            dockShape
                .fill(.ultraThinMaterial)

            dockShape
                .fill(Color.black.opacity(0.22))

            dockShape
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)

            dockShape
                .strokeBorder(Color.black.opacity(0.16), lineWidth: 0.6)
                .blendMode(.multiply)
        }
        .clipShape(dockShape)
        .overlay(
            dockShape
                .strokeBorder(isDropTargeted ? DS.Colors.accentText.opacity(0.62) : Color.white.opacity(0.10), lineWidth: 0.8)
        )
        .shadow(color: DS.Colors.accentText.opacity(isDropTargeted ? 0.10 : 0), radius: 8, x: 0, y: 3)
    }

    private var stageRow: some View {
        HStack(spacing: 13) {
            stageIcon

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    progressDots

                    Text(stageEyebrow)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)
                }

                Text(stageTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(DS.Colors.textPrimary)
                    .lineLimit(1)

                Text(stageSubtitle)
                    .font(.system(size: 11))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(currentStep)
            .transition(.opacity.combined(with: .move(edge: .trailing)))

            Spacer(minLength: 8)

            stageButton

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .pointerCursor()
        }
    }

    private var stageIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(stageTint.opacity(0.12))
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(.thinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                )

            Image(systemName: stageIconName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(stageTint)
        }
        .frame(width: 44, height: 44)
        .shadow(color: Color.black.opacity(0.16), radius: 8, x: 0, y: 4)
        .shadow(color: stageTint.opacity(0.08), radius: 6, x: 0, y: 2)
    }

    private var progressDots: some View {
        HStack(spacing: 4) {
            ForEach(CourseOnboardingStep.allCases) { step in
                Circle()
                    .fill(progressDotColor(for: step))
                    .frame(width: step == currentStep ? 7 : 5, height: step == currentStep ? 7 : 5)
            }
        }
    }

    private var stageButton: some View {
        Button(action: stageButtonAction) {
            HStack(spacing: 6) {
                Image(systemName: stageButtonIconName)
                    .font(.system(size: 10, weight: .bold))
                Text(stageButtonTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(DS.Colors.textOnAccent)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(stageButtonIsDisabled ? DS.Colors.accent.opacity(0.38) : DS.Colors.accent)
            )
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
            )
            .shadow(color: DS.Colors.accent.opacity(stageButtonIsDisabled ? 0 : 0.16), radius: 7, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .disabled(stageButtonIsDisabled)
    }

    private var dropLane: some View {
        HStack(spacing: 8) {
            Image(systemName: isDropTargeted ? "arrow.down.doc.fill" : "arrow.down.doc")
                .font(.system(size: 11, weight: .semibold))

            Text(dropLaneText)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)

            Spacer()

            if currentStep == .sources, let latestMaterialName = courseWorkspaceStore.latestMaterialName {
                Text(latestMaterialName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.success)
                    .lineLimit(1)
                    .frame(maxWidth: 130, alignment: .trailing)
            }
        }
        .foregroundColor(isDropTargeted ? DS.Colors.textPrimary : DS.Colors.textTertiary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(isDropTargeted ? 0.12 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? DS.Colors.accentText.opacity(0.85) : Color.white.opacity(0.11),
                    style: StrokeStyle(lineWidth: 0.8, dash: isDropTargeted ? [] : [5, 5])
                )
        )
    }

    private func pendingDropDecisionLane(_ decision: CoursePendingDropDecision) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 14)

                VStack(alignment: .leading, spacing: 2) {
                    Text(decision.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)
                        .lineLimit(1)

                    Text(decision.message)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Button(action: courseWorkspaceStore.cancelPendingDropDecision) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Cancel drop")
            }

            HStack(spacing: 7) {
                pendingDropButton(
                    title: decision.primaryTitle,
                    isPrimary: true,
                    action: courseWorkspaceStore.acceptPendingDropPrimaryAction
                )

                if let secondaryTitle = decision.secondaryTitle {
                    pendingDropButton(
                        title: secondaryTitle,
                        isPrimary: false,
                        action: courseWorkspaceStore.acceptPendingDropSecondaryAction
                    )
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.085))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(DS.Colors.accentText.opacity(0.36), lineWidth: 0.8)
        )
    }

    private func pendingDropButton(
        title: String,
        isPrimary: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(isPrimary ? DS.Colors.textOnAccent : DS.Colors.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isPrimary ? DS.Colors.accent : Color.white.opacity(0.07))
                )
                .overlay(
                    Capsule()
                        .stroke(isPrimary ? Color.white.opacity(0.16) : Color.white.opacity(0.12), lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    private var shouldShowDropLane: Bool {
        currentStep == .folder || currentStep == .sources
    }

    private var shouldShowExpandedLane: Bool {
        shouldShowDropLane
            || currentStep == .name
            || currentStep == .learner
            || currentStep == .canvas
            || currentStep == .ask
            || courseWorkspaceStore.pendingDropDecision != nil
    }

    private var courseNameLane: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.cursor")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DS.Colors.accentText)
                .frame(width: 14)

            TextField("Course name", text: courseNameBinding)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(DS.Colors.textPrimary)
                .lineLimit(1)

            if let folderName = courseWorkspaceStore.activeWorkspace?.rootFolderURL.lastPathComponent {
                Text(folderName)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)
                    .frame(maxWidth: 120, alignment: .trailing)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.075))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
        )
    }

    private var courseNameBinding: Binding<String> {
        Binding(
            get: { courseNameDraft },
            set: { newValue in
                courseNameDraft = newValue
                hasEditedCourseNameDraft = true
            }
        )
    }

    private var canvasSetupLane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 14)

                Text(canvasSetupStatusText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if !shouldOfferFastCanvasSkip {
                    Button(action: courseWorkspaceStore.skipCanvasOnboarding) {
                        Text("Later")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.07)))
                            .overlay(
                                Capsule()
                                    .stroke(Color.white.opacity(0.11), lineWidth: 0.7)
                            )
                    }
                    .buttonStyle(.plain)
                    .pointerCursor()
                }
            }

            if !discoveredCanvasCourses.isEmpty && courseWorkspaceStore.canvasContext.course == nil {
                VStack(spacing: 5) {
                    ForEach(discoveredCanvasCourses.prefix(3)) { course in
                        Button(action: {
                            courseWorkspaceStore.selectDiscoveredCanvasCourse(course)
                        }) {
                            HStack(spacing: 7) {
                                Image(systemName: "book.closed")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundColor(DS.Colors.accentText)
                                    .frame(width: 12)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(course.displayName)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(DS.Colors.textPrimary)
                                        .lineLimit(1)

                                    Text(course.gradeSummaryText)
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundColor(DS.Colors.textTertiary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 6)

                                Text("Pick")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(DS.Colors.accentText)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.white.opacity(0.055))
                            )
                        }
                        .buttonStyle(.plain)
                        .pointerCursor()
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
        )
    }

    private var learnerSetupLane: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: learnerModeIconName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(DS.Colors.info)
                    .frame(width: 14)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(learnerModeTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)
                        .lineLimit(1)

                    Text(learnerModeContractText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Button(action: {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        isLearnerAdvancedExpanded.toggle()
                    }
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: isLearnerAdvancedExpanded ? "checkmark" : "slider.horizontal.3")
                            .font(.system(size: 9, weight: .bold))

                        Text(isLearnerAdvancedExpanded ? "Done" : "Tune")
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundColor(DS.Colors.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.07)))
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.11), lineWidth: 0.7)
                    )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help(isLearnerAdvancedExpanded ? "Collapse learner tuning" : "Tune learner mode")
            }

            learnerCompactModeRow
            learnerRecommendationRow

            if isLearnerAdvancedExpanded {
                learnerTuningRows
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let learnerCanvasSignalText {
                learnerCanvasSignalRow(learnerCanvasSignalText)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
        )
    }

    private var learnerCompactModeRow: some View {
        HStack(spacing: 5) {
            learnerTraitPill(systemName: "sparkles", title: learnerStyle)
            learnerTraitPill(systemName: "arrow.forward", title: learnerPace)
            learnerTraitPill(systemName: "scope", title: learnerFocus)
            learnerTraitPill(systemName: "lifepreserver", title: learnerSupport)

            Spacer(minLength: 0)

            Text(hasEditedLearnerSelection ? "Custom" : "Ready")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(hasEditedLearnerSelection ? DS.Colors.accentText : DS.Colors.success)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Learner mode \(learnerModeTitle), \(learnerPreviewText)")
    }

    private var learnerRecommendationRow: some View {
        HStack(spacing: 7) {
            Image(systemName: selectedLearnerMatchesRecommendation ? "sparkles" : "slider.horizontal.3")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(selectedLearnerMatchesRecommendation ? DS.Colors.info : DS.Colors.accentText)
                .frame(width: 12)

            Text(selectedLearnerMatchesRecommendation ? "Recommended" : "Custom")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(selectedLearnerMatchesRecommendation ? DS.Colors.info : DS.Colors.accentText)
                .lineLimit(1)

            Text(learnerSelection.recommendationReasonText)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(DS.Colors.textTertiary)
                .lineLimit(1)

            Spacer(minLength: 0)

            if !selectedLearnerMatchesRecommendation {
                Button(action: {
                    applyRecommendedLearnerDefaults(force: true)
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                        isLearnerAdvancedExpanded = false
                    }
                }) {
                    Text("Reset")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(DS.Colors.textSecondary)
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.065)))
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.10), lineWidth: 0.7)
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Use Clicky's recommendation")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill((selectedLearnerMatchesRecommendation ? DS.Colors.info : DS.Colors.accentText).opacity(0.08))
        )
    }

    private var learnerTuningRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            learnerChoiceRow(
                title: "Learn",
                options: ["Visual", "Concept", "Formal"],
                selection: $learnerStyle
            )

            learnerChoiceRow(
                title: "Pace",
                options: ["Concise", "Guided"],
                selection: $learnerPace
            )

            learnerChoiceRow(
                title: "Focus",
                options: ["Lecture", "Exam", "HW"],
                selection: $learnerFocus
            )

            learnerChoiceRow(
                title: "Help",
                options: ["Examples", "Prereqs", "Mistakes"],
                selection: $learnerSupport
            )

            learnerChoiceRow(
                title: "Analogy",
                options: ["Use", "Skip"],
                selection: $learnerAnalogy
            )

            learnerChoiceRow(
                title: "Check",
                options: ["Check", "Practice", "Chill"],
                selection: $learnerCheckIn
            )
        }
    }

    private func learnerTraitPill(systemName: String, title: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemName)
                .font(.system(size: 8, weight: .bold))

            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundColor(DS.Colors.textSecondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.055))
        )
    }

    private var readyHandoffLane: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DS.Colors.success)
                .frame(width: 14)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(courseWorkspaceStore.learnerOnboardingHandoffSummary)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(DS.Colors.textPrimary)
                    .lineLimit(1)

                Text(courseWorkspaceStore.learnerPlanStatusText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(DS.Colors.success.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(DS.Colors.success.opacity(0.20), lineWidth: 0.8)
        )
    }

    private func learnerChoiceRow(
        title: String,
        options: [String],
        selection: Binding<String>
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(DS.Colors.textTertiary)
                .frame(width: 48, alignment: .leading)

            HStack(spacing: 5) {
                ForEach(options, id: \.self) { option in
                    learnerChoiceButton(
                        title: option,
                        isSelected: selection.wrappedValue == option,
                        action: {
                            hasEditedLearnerSelection = true
                            selection.wrappedValue = option
                        }
                    )
                }
            }

            Spacer(minLength: 0)
        }
    }

    private func learnerChoiceButton(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(isSelected ? DS.Colors.textOnAccent : DS.Colors.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isSelected ? DS.Colors.accent : Color.white.opacity(0.07))
                )
                .overlay(
                    Capsule()
                        .stroke(isSelected ? Color.white.opacity(0.18) : Color.white.opacity(0.10), lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    private func learnerCanvasSignalRow(_ text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkles")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(DS.Colors.info)
                .frame(width: 12)

            Text("Canvas tuned")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(DS.Colors.info)
                .lineLimit(1)

            Text(text)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(DS.Colors.textTertiary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(DS.Colors.info.opacity(0.09))
        )
    }

    private var stageEyebrow: String {
        switch currentStep {
        case .folder:
            return "Course setup"
        case .name:
            return "Course name"
        case .sources:
            return "\(indexedDocumentCount) sources"
        case .learner:
            return "Learner setup"
        case .canvas:
            return "Optional"
        case .access:
            return "Private by default"
        case .ask:
            return "Ready"
        }
    }

    private var stageTitle: String {
        switch currentStep {
        case .folder:
            return "Choose the course folder"
        case .name:
            return "Name this course"
        case .sources:
            return "Add slides and notes"
        case .learner:
            return "Tune Clicky for you"
        case .canvas:
            return shouldOfferFastCanvasSkip ? "Canvas can wait" : "Connect Canvas?"
        case .access:
            return nextPermissionTitle
        case .ask:
            return "Ask from any slide"
        }
    }

    private var stageSubtitle: String {
        switch currentStep {
        case .folder:
            return "Clicky keeps its memory beside the files you already use."
        case .name:
            return "This label appears in source cards and course memory."
        case .sources:
            return "Drop PDFs, decks, notes, readings, or assignments here."
        case .learner:
            return "Clicky adapts answers, checks, and drawings for this course."
        case .canvas:
            return shouldOfferFastCanvasSkip
                ? "Start with local files now; add Canvas from the course shelf later."
                : "Add due dates, exams, files, and grades when useful."
        case .access:
            return nextPermissionSubtitle
        case .ask:
            return "Ready as \(courseWorkspaceStore.learnerOnboardingHandoffSummary)."
        }
    }

    private var stageIconName: String {
        switch currentStep {
        case .folder:
            return "folder"
        case .name:
            return "text.book.closed"
        case .sources:
            return "doc.text.magnifyingglass"
        case .learner:
            return "person.crop.circle.badge.checkmark"
        case .canvas:
            return "calendar.badge.clock"
        case .access:
            return "lock.open"
        case .ask:
            return "cursorarrow.rays"
        }
    }

    private var stageTint: Color {
        switch currentStep {
        case .folder, .name, .sources:
            return DS.Colors.accentText
        case .learner, .canvas:
            return DS.Colors.info
        case .access:
            if allPermissionsGranted {
                return DS.Colors.success
            }
            if shouldRelaunchForNextPermission {
                return DS.Colors.info
            }
            return DS.Colors.warningText
        case .ask:
            return DS.Colors.success
        }
    }

    private var stageButtonTitle: String {
        switch currentStep {
        case .folder:
            return "Choose"
        case .name:
            return "Use"
        case .sources:
            return "Add Files"
        case .learner:
            return "Save"
        case .canvas:
            return shouldOfferFastCanvasSkip ? "Later" : "Connect"
        case .access:
            return nextPermissionButtonTitle
        case .ask:
            return "Start"
        }
    }

    private var stageButtonIconName: String {
        switch currentStep {
        case .folder:
            return "folder"
        case .name:
            return "checkmark"
        case .sources:
            return "plus"
        case .learner:
            return "checkmark"
        case .canvas:
            return shouldOfferFastCanvasSkip ? "arrow.right" : "link"
        case .access:
            if shouldRelaunchForNextPermission {
                return "arrow.clockwise"
            }
            return "lock.open"
        case .ask:
            return "play.fill"
        }
    }

    private var stageButtonIsDisabled: Bool {
        switch currentStep {
        case .name:
            return courseNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .access:
            return allPermissionsGranted
        case .ask:
            return !canStartClicky
        case .folder, .sources, .learner, .canvas:
            return false
        }
    }

    private func stageButtonAction() {
        switch currentStep {
        case .folder:
            courseWorkspaceStore.chooseCourseFolder()
        case .name:
            courseWorkspaceStore.confirmCourseName(courseNameDraft)
            hasEditedCourseNameDraft = false
        case .sources:
            courseWorkspaceStore.chooseCourseMaterialFiles()
        case .learner:
            courseWorkspaceStore.applyLearnerOnboardingSelection(learnerSelection)
        case .canvas:
            if shouldOfferFastCanvasSkip {
                courseWorkspaceStore.skipCanvasOnboarding()
            } else {
                courseWorkspaceStore.revealCanvasSetup()
            }
        case .access:
            if shouldRelaunchForNextPermission {
                relaunchForNextPermission()
                return
            }
            onRequestNextPermission()
        case .ask:
            onStartClicky()
        }
    }

    private var dropLaneText: String {
        if isDropTargeted {
            return currentStep == .folder ? "Let go to use this course" : "Let go to add these files"
        }

        return currentStep == .folder ? "Drop course folder here" : "Drop course files here"
    }

    private var nextPermissionTitle: String {
        if !hasMicrophonePermission {
            return "Let Clicky hear you"
        }
        if !hasAccessibilityPermission {
            return "Let Clicky point"
        }
        if !hasScreenRecordingPermission {
            return "Let Clicky see slides"
        }
        if !hasScreenContentPermission {
            return "Confirm screen content"
        }
        return "Access is ready"
    }

    private var nextPermissionSubtitle: String {
        if !hasMicrophonePermission {
            return "Microphone is only used while you hold the shortcut."
        }
        if !hasAccessibilityPermission {
            return "Pointer access lets Clicky draw attention to the right place."
        }
        if !hasScreenRecordingPermission {
            return "Turn on \(WindowPositionManager.runningAppPermissionDisplayName) in Screen Recording — not HeyClicky or another Clicky build."
        }
        if !hasScreenContentPermission {
            return "This keeps answers grounded in the active screen."
        }
        return "Clicky has the access it needs."
    }

    private var nextPermissionButtonTitle: String {
        if !hasMicrophonePermission {
            return "Mic"
        }
        if !hasAccessibilityPermission {
            return "Pointer"
        }
        if !hasScreenRecordingPermission {
            return "Screen"
        }
        if !hasScreenContentPermission {
            return "Content"
        }
        return "Ready"
    }

    private var shouldRelaunchForNextPermission: Bool {
        false
    }

    private func relaunchForNextPermission() {
    }

    private func progressDotColor(for step: CourseOnboardingStep) -> Color {
        if isStepCompleted(step) {
            return DS.Colors.success
        }

        if step == currentStep {
            return DS.Colors.accentText
        }

        return Color.white.opacity(0.24)
    }

    private func isStepCompleted(_ step: CourseOnboardingStep) -> Bool {
        switch step {
        case .folder:
            return courseWorkspaceStore.activeWorkspace != nil
        case .name:
            return courseWorkspaceStore.hasConfirmedCourseName
        case .sources:
            return indexedDocumentCount > 0
        case .learner:
            return courseWorkspaceStore.hasLearnerOnboardingProfile
        case .canvas:
            return courseWorkspaceStore.canvasContext.course != nil
                || courseWorkspaceStore.canvasContext.onboardingChoice == .later
        case .access:
            return allPermissionsGranted
        case .ask:
            return hasCompletedOnboarding
        }
    }

    private var indexedDocumentCount: Int {
        courseWorkspaceStore.activeWorkspace?.indexedDocumentCount ?? 0
    }

    private var canStartClicky: Bool {
        courseWorkspaceStore.activeWorkspace != nil && allPermissionsGranted
    }

    private func notifySizeDidChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .clickyNotchOnboardingSizeDidChange, object: nil)
        }
    }

    private var canvasSetupStatusText: String {
        switch courseWorkspaceStore.canvasContext.syncState {
        case .connected:
            return "Canvas connected for this course"
        case .syncing:
            return "Canvas is syncing this course"
        case .needsAuthorization:
            return "Saved course; token needed"
        case .discovered:
            let count = discoveredCanvasCourses.count
            return "\(count) Canvas course\(count == 1 ? "" : "s") found"
        case .error:
            return "Canvas needs attention"
        case .disconnected:
            return shouldOfferFastCanvasSkip
                ? "Local files are enough for this MVP"
                : "Assignments and exam dates can shape help"
        }
    }

    private var discoveredCanvasCourses: [CanvasDiscoveredCourse] {
        courseWorkspaceStore.canvasContext.discoveredCourses ?? []
    }

    private var shouldOfferFastCanvasSkip: Bool {
        courseWorkspaceStore.canvasContext.course == nil
            && discoveredCanvasCourses.isEmpty
            && courseWorkspaceStore.canvasContext.syncState == .disconnected
    }

    private var learnerSelection: CourseLearnerOnboardingSelection {
        CourseLearnerOnboardingSelection.notchSelection(
            styleChoice: learnerStyle,
            paceChoice: learnerPace,
            focusChoice: learnerFocus,
            supportChoice: learnerSupport,
            checkInChoice: learnerCheckIn,
            analogyChoice: learnerAnalogy,
            previewText: learnerPreviewText,
            recommendation: recommendedLearnerSelection
        )
    }

    private var recommendedLearnerSelection: CourseLearnerOnboardingSelection {
        courseWorkspaceStore.recommendedLearnerOnboardingSelection()
    }

    private var learnerCanvasSignalText: String? {
        CourseLearnerOnboardingSelection.canvasSignalCue(from: recommendedLearnerSelection)
    }

    private var selectedLearnerMatchesRecommendation: Bool {
        let selected = learnerSelection
        let recommendation = recommendedLearnerSelection
        return selected.preferredStyle == recommendation.preferredStyle
            && selected.answerLength == recommendation.answerLength
            && selected.quizFrequency == recommendation.quizFrequency
            && selected.analogyPreference == recommendation.analogyPreference
            && selected.studyFocus == recommendation.studyFocus
            && selected.supportPreference == recommendation.supportPreference
    }

    private func syncCourseNameDraftIfNeeded(force: Bool = false) {
        guard let activeWorkspace = courseWorkspaceStore.activeWorkspace else {
            courseNameDraft = ""
            hasEditedCourseNameDraft = false
            return
        }

        guard force || !hasEditedCourseNameDraft || courseNameDraft.isEmpty else {
            return
        }

        courseNameDraft = activeWorkspace.displayName
        hasEditedCourseNameDraft = false
    }

    private func applyRecommendedLearnerDefaultsIfNeeded() {
        applyRecommendedLearnerDefaults(force: false)
    }

    private func applyRecommendedLearnerDefaults(force: Bool) {
        guard currentStep == .learner,
              force || (!hasAppliedLearnerRecommendation && !hasEditedLearnerSelection) else {
            return
        }

        let recommendation = recommendedLearnerSelection
        learnerStyle = CourseLearnerOnboardingSelection.notchStyleChoice(for: recommendation.preferredStyle)
        learnerPace = recommendation.answerLength == "concise" ? "Concise" : "Guided"
        learnerFocus = CourseLearnerOnboardingSelection.notchFocusChoice(for: recommendation.studyFocus)
        learnerSupport = CourseLearnerOnboardingSelection.notchSupportChoice(for: recommendation.supportPreference)
        learnerCheckIn = recommendation.quizFrequency == "low" ? "Chill" : "Check"
        learnerAnalogy = CourseLearnerOnboardingSelection.notchAnalogyChoice(for: recommendation.analogyPreference)
        hasAppliedLearnerRecommendation = true
        if force {
            hasEditedLearnerSelection = false
        }
    }

    private var learnerPreviewText: String {
        let style: String
        switch learnerStyle {
        case "Formal":
            style = "derivations"
        case "Concept":
            style = "intuition"
        default:
            style = "diagrams"
        }

        let pace = learnerPace == "Concise" ? "quick answers" : "guided steps"
        let focus = learnerFocus == "HW" ? "coursework" : learnerFocus.lowercased()
        let support = learnerSupport == "Prereqs" ? "prereqs" : learnerSupport.lowercased()
        let analogy = learnerAnalogy == "Skip" ? ", no analogies" : ""
        return "\(style), \(pace), \(focus), \(support)\(analogy)"
    }

    private var learnerModeTitle: String {
        learnerSelection.modePreviewTitle
    }

    private var learnerModeIconName: String {
        switch learnerStyle {
        case "Formal":
            return "function"
        case "Concept":
            return "lightbulb"
        default:
            return "sparkle.magnifyingglass"
        }
    }

    private var learnerModeContractText: String {
        learnerSelection.modePreviewContractText
    }
}
