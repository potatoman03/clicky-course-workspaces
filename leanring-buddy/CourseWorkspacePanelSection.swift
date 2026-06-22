//
//  CourseWorkspacePanelSection.swift
//  leanring-buddy
//
//  Compact course shelf for adding and tracking a local course workspace.
//

import SwiftUI
import UniformTypeIdentifiers

struct CourseWorkspacePanelSection: View {
    @ObservedObject var courseWorkspaceStore: CourseWorkspaceStore
    @State private var isDropTargeted = false
    @State private var isCanvasSetupExpanded = false
    @State private var isLearnerSetupExpanded = false
    @State private var learnerStyle = "Visual"
    @State private var learnerPace = "Guided"
    @State private var learnerFocus = "Lecture"
    @State private var learnerSupport = "Examples"
    @State private var learnerCheckIn = "Check"
    @State private var learnerAnalogy = "Use"
    @State private var canvasURLText = ""
    @State private var canvasCourseIDText = ""
    @State private var canvasCourseNameText = ""
    @State private var canvasAccessTokenText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let pendingDropDecision = courseWorkspaceStore.pendingDropDecision {
                pendingDropDecisionView(pendingDropDecision)
            }

            if let activeWorkspace = courseWorkspaceStore.activeWorkspace {
                activeCourseContent(activeWorkspace)
            } else {
                emptyCourseContent
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: DS.CornerRadius.medium, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: DS.CornerRadius.medium, style: .continuous)
                        .fill(isDropTargeted ? DS.Colors.accentSubtle.opacity(0.82) : Color.white.opacity(0.035))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.CornerRadius.medium, style: .continuous)
                .stroke(isDropTargeted ? DS.Colors.accentText : Color.white.opacity(0.09), lineWidth: 0.8)
        )
        .onDrop(
            of: [UTType.fileURL.identifier],
            isTargeted: $isDropTargeted,
            perform: courseWorkspaceStore.handleDroppedItemProviders
        )
        .onAppear {
            syncLearnerSetupFromProfile()
        }
        .onChange(of: courseWorkspaceStore.activeWorkspace?.id) {
            isLearnerSetupExpanded = false
            syncLearnerSetupFromProfile()
        }
    }

    private var emptyCourseContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Add course folder")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)
                    Text("Drag files here or choose a folder.")
                        .font(.system(size: 11))
                        .foregroundColor(DS.Colors.textTertiary)
                }
            }

            Button(action: {
                courseWorkspaceStore.chooseCourseFolder()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Choose Folder")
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
    }

    private func pendingDropDecisionView(_ decision: CoursePendingDropDecision) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.down.doc")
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

                Spacer(minLength: 6)

                Button(action: courseWorkspaceStore.cancelPendingDropDecision) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(0.055)))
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
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(DS.Colors.accentSubtle.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(DS.Colors.accentText.opacity(0.34), lineWidth: 0.7)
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
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isPrimary ? DS.Colors.accent : Color.white.opacity(0.07))
                )
                .overlay(
                    Capsule()
                        .stroke(isPrimary ? Color.white.opacity(0.14) : DS.Colors.borderSubtle, lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    private func activeCourseContent(_ activeWorkspace: CourseWorkspace) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 2) {
                    Text(activeWorkspace.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)
                        .lineLimit(1)

                    Text("\(activeWorkspace.indexedDocumentCount) sources")
                        .font(.system(size: 11))
                        .foregroundColor(DS.Colors.textTertiary)
                }

                Spacer()

                HStack(spacing: 4) {
                    Circle()
                        .fill(DS.Colors.success)
                        .frame(width: 6, height: 6)
                    Text(activeWorkspace.ingestionState.displayText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.success)
                }
            }

            if let latestMaterialName = courseWorkspaceStore.latestMaterialName {
                Text("Added \(latestMaterialName)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(1)
            }

            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(courseMemoryColor(for: activeWorkspace))
                    .frame(width: 12)

                Text(courseMemoryStatusText(for: activeWorkspace))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(courseMemoryColor(for: activeWorkspace))
                    .lineLimit(1)
            }

            courseOwnershipRow(activeWorkspace)

            learnerProfileRow

            if isLearnerSetupExpanded {
                learnerSetupSection
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            learnerPlanRow

            continuityFollowRow

            if !courseWorkspaceStore.recentMaterialRecords.isEmpty {
                recentSourcesSection
            }

            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(canvasStatusColor)
                    .frame(width: 12)

                Text(canvasStatusText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(canvasStatusColor)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Button(action: {
                    toggleCanvasSetup()
                }) {
                    Text(canvasSetupButtonTitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(DS.Colors.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }

            if let nextCanvasItemText {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(DS.Colors.textTertiary)
                        .frame(width: 12)

                    Text(nextCanvasItemText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)
                }
            }

            if let canvasGradeText {
                HStack(spacing: 6) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(DS.Colors.textTertiary)
                        .frame(width: 12)

                    Text(canvasGradeText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)
                }
            }

            if let canvasResourceText {
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(DS.Colors.textTertiary)
                        .frame(width: 12)

                    Text(canvasResourceText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)
                }
            }

            if isCanvasSetupExpanded {
                canvasSetupSection
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Text(courseWorkspaceStore.latestStatusMessage)
                .font(.system(size: 11))
                .foregroundColor(DS.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 7) {
                courseActionTextButton(
                    title: "Switch",
                    systemName: "arrow.triangle.2.circlepath",
                    helpText: "Switch course folder",
                    action: courseWorkspaceStore.chooseCourseFolder
                )

                Spacer(minLength: 6)

                courseActionIconButton(
                    systemName: "folder",
                    helpText: "Open course folder",
                    action: courseWorkspaceStore.openActiveCourseFolder
                )

                courseActionIconButton(
                    systemName: "text.book.closed",
                    helpText: "Open course wiki",
                    action: courseWorkspaceStore.openCourseWiki
                )

                courseActionIconButton(
                    systemName: "square.and.arrow.up",
                    helpText: "Export course memory",
                    action: courseWorkspaceStore.exportCourseMemoryArchive
                )

                courseActionIconButton(
                    systemName: "pencil",
                    helpText: "Rename course",
                    action: courseWorkspaceStore.renameActiveCourse
                )

                courseActionIconButton(
                    systemName: "arrow.clockwise",
                    helpText: "Refresh course memory",
                    action: courseWorkspaceStore.refreshCourseMemoryNow
                )

                courseActionIconButton(
                    systemName: "arrow.up.to.line.compact",
                    helpText: "Show command dock",
                    action: {
                        NotificationCenter.default.post(name: .clickyToggleCommandDock, object: nil)
                    }
                )

                courseActionIconButton(
                    systemName: "ellipsis",
                    helpText: "More course memory actions",
                    action: courseWorkspaceStore.showCourseMemoryActions
                )
            }
        }
    }

    private func courseOwnershipRow(_ workspace: CourseWorkspace) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "externaldrive.badge.checkmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(DS.Colors.textTertiary)
                .frame(width: 12)

            Text("Memory lives in \(workspace.workspaceFolderURL.lastPathComponent) beside your files")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(DS.Colors.textTertiary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button(action: courseWorkspaceStore.openCourseWiki) {
                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.white.opacity(0.055)))
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help("Open course wiki")
        }
    }

    private var recentSourcesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(courseWorkspaceStore.recentMaterialRecords.prefix(3)) { materialRecord in
                recentSourceRow(materialRecord)
            }
        }
        .padding(.vertical, 2)
    }

    private func recentSourceRow(_ materialRecord: CourseMaterialRecord) -> some View {
        Button(action: { courseWorkspaceStore.openCourseMaterial(materialRecord) }) {
            HStack(spacing: 7) {
                Image(systemName: sourceIconName(for: materialRecord))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .frame(width: 14)

                VStack(alignment: .leading, spacing: 1) {
                    Text(materialRecord.fileName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(DS.Colors.textSecondary)
                        .lineLimit(1)

                    Text(sourceDetailText(for: materialRecord))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(sourceStatusText(for: materialRecord))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(sourceStatusColor(for: materialRecord))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(sourceStatusColor(for: materialRecord).opacity(0.10))
                    )

                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary.opacity(0.72))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help("Open \(materialRecord.fileName)")
    }

    private func courseActionTextButton(
        title: String,
        systemName: String,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemName)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(DS.Colors.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(helpText)
    }

    private func courseActionIconButton(
        systemName: String,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(DS.Colors.textSecondary)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(helpText)
    }

    private var learnerProfileRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "person.crop.circle")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(DS.Colors.textTertiary)
                .frame(width: 12)

            Text("Learns: \(courseWorkspaceStore.learnerProfileSummary)")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(DS.Colors.textSecondary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button(action: toggleLearnerSetup) {
                Image(systemName: isLearnerSetupExpanded ? "checkmark.circle.fill" : "slider.horizontal.3")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(isLearnerSetupExpanded ? DS.Colors.accentText : DS.Colors.textTertiary)
                    .frame(width: 20, height: 20)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.055))
                    )
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help(isLearnerSetupExpanded ? "Close learner tuning" : "Tune learner profile")

            Button(action: courseWorkspaceStore.openLearnerProfile) {
                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .frame(width: 20, height: 20)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.055))
                    )
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help("Open learner profile")
        }
    }

    private var learnerSetupSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: learnerModeIconName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(DS.Colors.info)
                    .frame(width: 12)

                VStack(alignment: .leading, spacing: 1) {
                    Text(learnerModeTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)
                        .lineLimit(1)

                    Text(learnerModeContractText)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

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

            if let learnerCanvasSignalText {
                learnerSignalRow(learnerCanvasSignalText)
            }

            HStack(spacing: 7) {
                Button(action: saveLearnerSetup) {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                        Text("Save")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(DS.Colors.textOnAccent)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(DS.Colors.accent))
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.16), lineWidth: 0.7)
                    )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Save learner profile")

                Button(action: syncLearnerSetupFromProfile) {
                    Text("Reset")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(DS.Colors.textSecondary)
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.07)))
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.10), lineWidth: 0.7)
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Reset to saved learner profile")

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(DS.Colors.info.opacity(0.18), lineWidth: 0.7)
        )
    }

    private func learnerChoiceRow(
        title: String,
        options: [String],
        selection: Binding<String>
    ) -> some View {
        HStack(spacing: 7) {
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(DS.Colors.textTertiary)
                .frame(width: 44, alignment: .leading)

            HStack(spacing: 4) {
                ForEach(options, id: \.self) { option in
                    learnerChoiceButton(
                        title: option,
                        isSelected: selection.wrappedValue == option,
                        action: {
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
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(isSelected ? DS.Colors.textOnAccent : DS.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isSelected ? DS.Colors.accent : Color.white.opacity(0.07))
                )
                .overlay(
                    Capsule()
                        .stroke(isSelected ? Color.white.opacity(0.16) : Color.white.opacity(0.10), lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    private func learnerSignalRow(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(DS.Colors.info)
                .frame(width: 10)

            Text("Canvas tuned")
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(DS.Colors.info)
                .lineLimit(1)

            Text(text)
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(DS.Colors.textTertiary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(DS.Colors.info.opacity(0.08))
        )
    }

    private var learnerPlanRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "map")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(DS.Colors.textTertiary)
                .frame(width: 12)

            Text(courseWorkspaceStore.learnerPlanStatusText)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(DS.Colors.textTertiary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
    }

    private var continuityFollowRow: some View {
        HStack(spacing: 6) {
            Image(systemName: courseWorkspaceStore.isContinuityFollowingPaused ? "pause.circle" : "pencil")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(courseWorkspaceStore.isContinuityFollowingPaused ? DS.Colors.textTertiary : DS.Colors.accentText)
                .frame(width: 12)

            Text(continuityFollowStatusText)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(courseWorkspaceStore.isContinuityFollowingPaused ? DS.Colors.textTertiary : DS.Colors.textSecondary)
                .lineLimit(1)

            Spacer(minLength: 8)

            if let session = courseWorkspaceStore.continuitySession {
                if courseWorkspaceStore.commandDockSuggestedQuestion != nil {
                    Button(action: courseWorkspaceStore.showCurrentContinuityAskInCommandDock) {
                        Image(systemName: "text.bubble.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(DS.Colors.accentText)
                            .frame(width: 20, height: 20)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.055))
                            )
                    }
                    .buttonStyle(.plain)
                    .pointerCursor()
                    .help(courseWorkspaceStore.commandDockSuggestedQuestion.map { "Ask: \($0)" } ?? "Ask about current work")
                }

                Button(action: courseWorkspaceStore.openCurrentContinuityWork) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(DS.Colors.accentText)
                        .frame(width: 20, height: 20)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.055))
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Open \(session.fileDisplayName)")
            }

            Button(action: courseWorkspaceStore.toggleContinuityFollowing) {
                Image(systemName: courseWorkspaceStore.isContinuityFollowingPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(courseWorkspaceStore.isContinuityFollowingPaused ? DS.Colors.textTertiary : DS.Colors.accentText)
                    .frame(width: 20, height: 20)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.055))
                    )
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help(courseWorkspaceStore.isContinuityFollowingPaused ? "Resume Follow My Pencil" : "Pause Follow My Pencil")
        }
    }

    private var continuityFollowStatusText: String {
        if courseWorkspaceStore.isContinuityFollowingPaused {
            return "Follow My Pencil paused"
        }

        if let session = courseWorkspaceStore.continuitySession {
            return "Following \(session.commandDockLine)"
        }

        return "Edit a worksheet to follow"
    }

    private func toggleLearnerSetup() {
        if !isLearnerSetupExpanded {
            syncLearnerSetupFromProfile()
        }

        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            isLearnerSetupExpanded.toggle()
        }
    }

    private func saveLearnerSetup() {
        courseWorkspaceStore.applyLearnerOnboardingSelection(learnerSelection)
        syncLearnerSetupFromProfile()

        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            isLearnerSetupExpanded = false
        }
    }

    private func syncLearnerSetupFromProfile() {
        let selection = courseWorkspaceStore.currentLearnerOnboardingSelection()
        learnerStyle = CourseLearnerOnboardingSelection.notchStyleChoice(for: selection.preferredStyle)
        learnerPace = selection.answerLength == "concise" ? "Concise" : "Guided"
        learnerFocus = CourseLearnerOnboardingSelection.notchFocusChoice(for: selection.studyFocus)
        learnerSupport = CourseLearnerOnboardingSelection.notchSupportChoice(for: selection.supportPreference)
        learnerCheckIn = selection.quizFrequency == "low" ? "Chill" : "Check"
        learnerAnalogy = CourseLearnerOnboardingSelection.notchAnalogyChoice(for: selection.analogyPreference)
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
            recommendation: courseWorkspaceStore.currentLearnerOnboardingSelection()
        )
    }

    private var learnerCanvasSignalText: String? {
        CourseLearnerOnboardingSelection.canvasSignalCue(
            from: courseWorkspaceStore.recommendedLearnerOnboardingSelection()
        )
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
        if learnerFocus == "Exam" {
            switch learnerStyle {
            case "Formal":
                return "Derivation exam coach"
            case "Concept":
                return "Concept exam coach"
            default:
                return "Diagram exam coach"
            }
        }

        if learnerFocus == "HW" {
            return learnerSupport == "Mistakes" ? "Mistake-check coach" : "Coursework coach"
        }

        switch learnerStyle {
        case "Formal":
            return "Derivation coach"
        case "Concept":
            return "Concept bridge"
        default:
            return "Diagram guide"
        }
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
        var moves = [learnerPreviewText]

        if learnerCheckIn == "Chill" {
            moves.append("low-pressure checks")
        } else {
            moves.append("one checkpoint")
        }

        if learnerSupport == "Mistakes" {
            moves.append("catch likely mistakes")
        }

        return moves.joined(separator: " · ")
    }

    private var canvasSetupSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            canvasTextField("Canvas course URL", text: $canvasURLText)

            HStack(spacing: 8) {
                canvasTextField("Course ID", text: $canvasCourseIDText)
                canvasTextField("Course name", text: $canvasCourseNameText)
            }

            canvasTextField("Access token", text: $canvasAccessTokenText, isSecure: true)

            if hasDiscoveredCanvasCourses {
                discoveredCanvasCoursesSection
            }

            if let canvasErrorText {
                Text(canvasErrorText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.warningText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 7) {
                Button(action: discoverCanvasCourses) {
                    HStack(spacing: 5) {
                        Image(systemName: courseWorkspaceStore.isCanvasSyncing ? "hourglass" : "magnifyingglass")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Find")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(DS.Colors.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .disabled(courseWorkspaceStore.isCanvasSyncing)
                .help("Find active Canvas courses")

                Button(action: syncCanvas) {
                    HStack(spacing: 5) {
                        Image(systemName: courseWorkspaceStore.isCanvasSyncing ? "hourglass" : "arrow.clockwise")
                            .font(.system(size: 10, weight: .semibold))
                        Text(courseWorkspaceStore.isCanvasSyncing ? "Syncing" : "Sync")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(DS.Colors.textOnAccent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(courseWorkspaceStore.isCanvasSyncing ? DS.Colors.accent.opacity(0.55) : DS.Colors.accent)
                    )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .disabled(courseWorkspaceStore.isCanvasSyncing)

                Button(action: {
                    courseWorkspaceStore.revealCanvasSetup()
                }) {
                    Image(systemName: "folder")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(DS.Colors.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(
                            Circle()
                                .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Open Canvas context folder")

                if courseWorkspaceStore.canvasContext.course != nil || hasDiscoveredCanvasCourses {
                    Button(action: disconnectCanvas) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(DS.Colors.warningText)
                            .frame(width: 24, height: 24)
                            .background(
                                Circle()
                                    .stroke(DS.Colors.borderSubtle, lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(.plain)
                    .pointerCursor()
                    .help("Disconnect Canvas")
                }

                Spacer()
            }
        }
        .padding(.top, 2)
    }

    private var discoveredCanvasCoursesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Active Canvas courses")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(DS.Colors.textTertiary)
                .lineLimit(1)

            ForEach(discoveredCanvasCourses.prefix(4)) { course in
                discoveredCanvasCourseRow(course)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(DS.Colors.borderSubtle.opacity(0.72), lineWidth: 0.6)
        )
    }

    private func discoveredCanvasCourseRow(_ course: CanvasDiscoveredCourse) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "book.closed")
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(DS.Colors.accentText)
                .frame(width: 12)

            VStack(alignment: .leading, spacing: 1) {
                Text(course.displayName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(1)

                Text(course.gradeSummaryText)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Button(action: {
                selectDiscoveredCanvasCourse(course)
            }) {
                Text("Pick")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(DS.Colors.accentText)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(DS.Colors.accentSubtle.opacity(0.68))
                    )
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .help("Use this Canvas course for the folder")
        }
    }

    @ViewBuilder
    private func canvasTextField(
        _ placeholder: String,
        text: Binding<String>,
        isSecure: Bool = false
    ) -> some View {
        Group {
            if isSecure {
                SecureField(placeholder, text: text)
            } else {
                TextField(placeholder, text: text)
            }
        }
        .textFieldStyle(.plain)
        .font(.system(size: 11, weight: .medium))
        .foregroundColor(DS.Colors.textPrimary)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(DS.Colors.borderSubtle.opacity(0.8), lineWidth: 0.6)
        )
    }

    private func courseMemoryStatusText(for workspace: CourseWorkspace) -> String {
        switch workspace.ingestionState {
        case .added:
            return "Added to course memory"
        case .textReady:
            return "Sources are searchable"
        case .previewReady:
            return "Sources are searchable"
        case .linked:
            return "Linking concepts"
        case .complete:
            return "Ready for questions"
        }
    }

    private func sourceIconName(for materialRecord: CourseMaterialRecord) -> String {
        let extensionText = URL(fileURLWithPath: materialRecord.fileName).pathExtension.lowercased()

        switch extensionText {
        case "pdf":
            return "doc.richtext"
        case "ppt", "pptx", "key":
            return "rectangle.on.rectangle"
        case "md", "txt", "rtf", "doc", "docx":
            return "doc.text"
        case "csv":
            return "tablecells"
        case "ipynb":
            return "curlybraces"
        default:
            return "doc"
        }
    }

    private func sourceDetailText(for materialRecord: CourseMaterialRecord) -> String {
        if materialRecord.tags?.contains("unsupported") == true {
            return "Saved reference"
        }

        if materialRecord.tags?.contains(where: { ["assignment", "exam", "quiz"].contains($0) }) == true {
            return "Coursework source"
        }

        if let pageCount = materialRecord.pageCount {
            let unit = sourcePageUnit(for: materialRecord)
            return "\(pageCount) \(unit)\(pageCount == 1 ? "" : "s")"
        }

        if materialRecord.sourceSnippets?.isEmpty == false {
            return "Searchable"
        }

        if let relativePath = materialRecord.relativePath,
           !relativePath.isEmpty,
           relativePath != materialRecord.fileName {
            return relativePath
        }

        return "In course folder"
    }

    private func sourcePageUnit(for materialRecord: CourseMaterialRecord) -> String {
        let lowercasedName = materialRecord.fileName.lowercased()
        if lowercasedName.contains("slide")
            || lowercasedName.contains("lecture")
            || ["ppt", "pptx", "key"].contains(URL(fileURLWithPath: materialRecord.fileName).pathExtension.lowercased()) {
            return "slide"
        }

        return "page"
    }

    private func sourceStatusText(for materialRecord: CourseMaterialRecord) -> String {
        switch materialRecord.ingestionState {
        case .added:
            return materialRecord.tags?.contains("unsupported") == true ? "Reference" : "Added"
        case .textReady:
            return "Searchable"
        case .previewReady:
            return "Searchable"
        case .linked:
            return "Linking"
        case .complete:
            return "Ready"
        }
    }

    private func sourceStatusColor(for materialRecord: CourseMaterialRecord) -> Color {
        switch materialRecord.ingestionState {
        case .added:
            return DS.Colors.textTertiary
        case .textReady, .previewReady:
            return DS.Colors.accentText
        case .linked:
            return DS.Colors.warningText
        case .complete:
            return DS.Colors.success
        }
    }

    private func courseMemoryColor(for workspace: CourseWorkspace) -> Color {
        switch workspace.ingestionState {
        case .added, .textReady, .previewReady:
            return DS.Colors.accentText
        case .linked:
            return DS.Colors.warningText
        case .complete:
            return DS.Colors.success
        }
    }

    private var canvasStatusText: String {
        if let course = courseWorkspaceStore.canvasContext.course {
            return "\(course.courseName) Canvas"
        }

        if hasDiscoveredCanvasCourses {
            let count = discoveredCanvasCourses.count
            return "\(count) Canvas course\(count == 1 ? "" : "s") found"
        }

        if courseWorkspaceStore.canvasContext.onboardingChoice == .later {
            return "Canvas later"
        }

        return courseWorkspaceStore.canvasContext.syncState.displayText
    }

    private var canvasSetupButtonTitle: String {
        if courseWorkspaceStore.isCanvasSyncing {
            return "Syncing"
        }
        if courseWorkspaceStore.canvasContext.course == nil && hasDiscoveredCanvasCourses {
            return "Pick"
        }
        if courseWorkspaceStore.canvasContext.onboardingChoice == .later {
            return "Add"
        }
        return courseWorkspaceStore.canvasContext.course == nil ? "Connect" : "Edit"
    }

    private var canvasErrorText: String? {
        switch courseWorkspaceStore.canvasContext.syncState {
        case .needsAuthorization, .error:
            return courseWorkspaceStore.canvasContext.lastErrorMessage
        case .disconnected, .discovered, .connected, .syncing:
            return nil
        }
    }

    private var nextCanvasItemText: String? {
        let upcomingItem = courseWorkspaceStore.canvasContext.upcomingItems
            .prioritizedCanvasItems()
            .first
        guard let upcomingItem else { return nil }

        let dueText: String
        if let dueAt = upcomingItem.dueAt {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .short
            dueText = formatter.localizedString(for: dueAt, relativeTo: Date())
        } else {
            dueText = "no due date"
        }

        return "\(upcomingItem.kind.displayName): \(upcomingItem.title) · \(dueText)"
    }

    private var canvasGradeText: String? {
        guard courseWorkspaceStore.canvasContext.gradeSignal?.state == .available,
              let displayText = courseWorkspaceStore.canvasContext.gradeSignal?.compactDisplayText else {
            return nil
        }

        return "Grade: \(displayText)"
    }

    private var canvasResourceText: String? {
        courseWorkspaceStore.canvasContext.resources?.canvasPanelSummaryText
    }

    private var canvasStatusColor: Color {
        switch courseWorkspaceStore.canvasContext.syncState {
        case .disconnected:
            return DS.Colors.textTertiary
        case .needsAuthorization, .error:
            return DS.Colors.warningText
        case .discovered, .syncing:
            return DS.Colors.accentText
        case .connected:
            return DS.Colors.success
        }
    }

    private var discoveredCanvasCourses: [CanvasDiscoveredCourse] {
        courseWorkspaceStore.canvasContext.discoveredCourses ?? []
    }

    private var hasDiscoveredCanvasCourses: Bool {
        !discoveredCanvasCourses.isEmpty
    }

    private func toggleCanvasSetup() {
        if !isCanvasSetupExpanded {
            seedCanvasFieldsFromContext()
        }

        withAnimation(.easeInOut(duration: 0.18)) {
            isCanvasSetupExpanded.toggle()
        }
    }

    private func seedCanvasFieldsFromContext() {
        guard let course = courseWorkspaceStore.canvasContext.course else {
            if canvasURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let discoveredCourse = discoveredCanvasCourses.first {
                canvasURLText = discoveredCourse.baseURLString
            } else if discoveredCanvasCourses.isEmpty {
                canvasURLText = ""
            }
            canvasCourseIDText = ""
            canvasCourseNameText = ""
            canvasAccessTokenText = ""
            return
        }

        let baseURLString = course.baseURLString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        canvasURLText = "\(baseURLString)/courses/\(course.courseID)"
        canvasCourseIDText = course.courseID
        canvasCourseNameText = course.courseName
        canvasAccessTokenText = ""
    }

    private func selectDiscoveredCanvasCourse(_ course: CanvasDiscoveredCourse) {
        courseWorkspaceStore.selectDiscoveredCanvasCourse(course)
        canvasURLText = course.courseURLString
        canvasCourseIDText = course.id
        canvasCourseNameText = course.displayName
    }

    private func discoverCanvasCourses() {
        Task {
            await courseWorkspaceStore.discoverCanvasCourses(
                canvasURLText: canvasURLText,
                accessTokenText: canvasAccessTokenText
            )
            canvasAccessTokenText = ""
            seedCanvasFieldsFromContext()
        }
    }

    private func syncCanvas() {
        Task {
            await courseWorkspaceStore.connectCanvasCourse(
                canvasURLText: canvasURLText,
                courseIDText: canvasCourseIDText,
                courseNameText: canvasCourseNameText,
                accessTokenText: canvasAccessTokenText
            )
            canvasAccessTokenText = ""
            seedCanvasFieldsFromContext()
        }
    }

    private func disconnectCanvas() {
        courseWorkspaceStore.disconnectCanvasCourse()
        seedCanvasFieldsFromContext()
    }
}
