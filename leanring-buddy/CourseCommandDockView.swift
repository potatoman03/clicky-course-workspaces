//
//  CourseCommandDockView.swift
//  leanring-buddy
//
//  Compact top-screen dock for adding files to the active course workspace.
//

import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct CourseCommandDockView: View {
    static let preferredWidth: CGFloat = 540
    static let preferredHeight: CGFloat = 62
    static let horizontalPadding: CGFloat = 12
    static let badgeHomeSide: CGFloat = 28
    static let badgeIconSide: CGFloat = 17
    static let clickyBadgeIconCenterX: CGFloat = horizontalPadding + (badgeHomeSide / 2)

    @ObservedObject var courseWorkspaceStore: CourseWorkspaceStore
    @ObservedObject var companionManager: CompanionManager
    let onAsk: (String) -> Void
    let onShowPanel: () -> Void
    let onDismiss: () -> Void

    @State private var isDropTargeted = false
    @State private var typedQuestion = ""

    var body: some View {
        HStack(spacing: 10) {
            courseBadge

            Divider()
                .frame(height: 24)
                .background(DS.Colors.borderSubtle)

            askOrDropLane

            HStack(spacing: 6) {
                if let continuitySession = courseWorkspaceStore.continuitySession {
                    dockIconButton(
                        systemName: "scribble.variable",
                        helpText: "Draw hint for current work",
                        isActive: true,
                        action: { onAsk(continuitySession.suggestedVisualQuestion) }
                    )

                    dockIconButton(
                        systemName: "doc.text.magnifyingglass",
                        helpText: "Open \(continuitySession.fileDisplayName)",
                        isActive: true,
                        action: courseWorkspaceStore.openCurrentContinuityWork
                    )

                    if let relatedSource = courseWorkspaceStore.commandDockContinuityRelatedSource {
                        dockIconButton(
                            systemName: "arrow.triangle.branch",
                            helpText: "Open \(relatedSource.title)",
                            action: courseWorkspaceStore.openCurrentContinuityRelatedSource
                        )
                    }
                }

                if courseWorkspaceStore.activeWorkspace != nil {
                    dockIconButton(
                        systemName: courseWorkspaceStore.isContinuityFollowingPaused ? "play.fill" : "pause.fill",
                        helpText: courseWorkspaceStore.isContinuityFollowingPaused ? "Resume Follow My Pencil" : "Pause Follow My Pencil",
                        isActive: !courseWorkspaceStore.isContinuityFollowingPaused,
                        action: courseWorkspaceStore.toggleContinuityFollowing
                    )

                    dockIconButton(
                        systemName: "text.book.closed",
                        helpText: "Open course wiki",
                        action: courseWorkspaceStore.openCourseWiki
                    )
                }

                dockIconButton(
                    systemName: "doc.badge.plus",
                    helpText: "Add course files",
                    action: courseWorkspaceStore.chooseCourseMaterialFiles
                )

                dockIconButton(
                    systemName: "slider.horizontal.3",
                    helpText: "Open course panel",
                    action: onShowPanel
                )

                dockIconButton(
                    systemName: "xmark",
                    helpText: "Hide dock",
                    isDestructive: true,
                    action: onDismiss
                )
            }
        }
        .padding(.horizontal, Self.horizontalPadding)
        .frame(width: Self.preferredWidth, height: Self.preferredHeight)
        .background(
            Capsule(style: .continuous)
                .fill(DS.Colors.surface1.opacity(isDropTargeted ? 0.98 : 0.94))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(
                    isDropTargeted ? DS.Colors.accentText.opacity(0.85) : DS.Colors.borderSubtle,
                    lineWidth: isDropTargeted ? 1.1 : 0.8
                )
        )
        .shadow(color: Color.black.opacity(isDropTargeted ? 0.24 : 0.16), radius: 14, x: 0, y: 8)
        .onDrop(
            of: [UTType.fileURL.identifier],
            isTargeted: $isDropTargeted,
            perform: handleDrop
        )
        .animation(.easeInOut(duration: 0.16), value: isDropTargeted)
        .onAppear(perform: consumePrefilledQuestion)
        .onChange(of: courseWorkspaceStore.commandDockPrefillQuestion) { _, _ in
            consumePrefilledQuestion()
        }
    }

    private var courseBadge: some View {
        Button(action: courseBadgeAction) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(DS.Colors.accentSubtle.opacity(0.42))
                        .overlay(
                            Circle()
                                .stroke(DS.Colors.accentText.opacity(0.22), lineWidth: 0.7)
                        )

                    Image(systemName: "cursorarrow.motionlines")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(DS.Colors.accentText)
                        .frame(width: Self.badgeIconSide, height: Self.badgeIconSide)
                }
                .frame(width: Self.badgeHomeSide, height: Self.badgeHomeSide)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Clicky")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)

                    Text(courseTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)
                        .lineLimit(1)
                }
                .frame(width: 104, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(courseBadgeHelpText)
        .accessibilityLabel(courseBadgeHelpText)
    }

    private func courseBadgeAction() {
        if courseWorkspaceStore.activeWorkspace != nil {
            courseWorkspaceStore.openLearnerProfile()
        } else {
            onShowPanel()
        }
    }

    private var courseBadgeHelpText: String {
        courseWorkspaceStore.activeWorkspace == nil
            ? "Open course setup"
            : "Open learner profile"
    }

    @ViewBuilder
    private var askOrDropLane: some View {
        if let pendingDropDecision = courseWorkspaceStore.pendingDropDecision, !isDropTargeted {
            pendingDropLane(pendingDropDecision)
        } else {
            defaultAskOrDropLane
        }
    }

    private var defaultAskOrDropLane: some View {
        HStack(spacing: 7) {
            Image(systemName: askLaneIconName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(isDropTargeted ? DS.Colors.accentText : DS.Colors.textTertiary)
                .frame(width: 16)

            if isDropTargeted {
                dropCopy
            } else {
                askField
            }

            Spacer(minLength: 0)

            if !isDropTargeted {
                Button(action: submitAskLaneAction) {
                    Image(systemName: askSubmitSystemName)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(askSubmitButtonColor)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .disabled(!canSubmitAskLaneAction)
                .help(askSubmitHelpText)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 42)
        .background(
            Capsule(style: .continuous)
                .fill(isDropTargeted ? DS.Colors.accentSubtle.opacity(0.9) : Color.white.opacity(0.055))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(
                    isDropTargeted ? DS.Colors.accentText.opacity(0.6) : DS.Colors.borderSubtle,
                    style: StrokeStyle(lineWidth: 0.8, dash: isDropTargeted ? [] : [5, 5])
                )
        )
    }

    private func pendingDropLane(_ decision: CoursePendingDropDecision) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(DS.Colors.accentText)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 1) {
                Text(decision.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(DS.Colors.textPrimary)
                    .lineLimit(1)

                Text(decision.message)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            HStack(spacing: 5) {
                pendingDropButton(
                    title: decision.primaryTitle,
                    isPrimary: true,
                    action: { completePendingDropAction(courseWorkspaceStore.acceptPendingDropPrimaryAction) }
                )

                if let secondaryTitle = decision.secondaryTitle {
                    pendingDropButton(
                        title: secondaryTitle,
                        isPrimary: false,
                        action: { completePendingDropAction(courseWorkspaceStore.acceptPendingDropSecondaryAction) }
                    )
                }

                Button(action: {
                    courseWorkspaceStore.cancelPendingDropDecision()
                    scheduleDismissAfterDropIfSettled()
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Cancel drop")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 42)
        .background(
            Capsule(style: .continuous)
                .fill(DS.Colors.accentSubtle.opacity(0.74))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(DS.Colors.accentText.opacity(0.36), lineWidth: 0.8)
        )
    }

    private func pendingDropButton(
        title: String,
        isPrimary: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(isPrimary ? DS.Colors.textOnAccent : DS.Colors.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(isPrimary ? DS.Colors.accent : Color.white.opacity(0.075))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(isPrimary ? Color.white.opacity(0.12) : DS.Colors.borderSubtle, lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(title)
    }

    private var dropCopy: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Add to course")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(DS.Colors.accentText)
                .lineLimit(1)

            Text(dropSecondaryText)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(DS.Colors.textTertiary)
                .lineLimit(1)
        }
    }

    private var askField: some View {
        VStack(alignment: .leading, spacing: 1) {
            TextField("Ask about this screen", text: $typedQuestion)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(DS.Colors.textPrimary)
                .lineLimit(1)
                .onSubmit(submitTypedQuestion)

            if typedQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let activeDrawingDockStatus {
                    drawingStatusRow(activeDrawingDockStatus)
                } else if let pinnedSourceCard {
                    pinnedSourceRow(pinnedSourceCard)
                } else if let continuitySession = courseWorkspaceStore.continuitySession {
                    continuityWorkRow(continuitySession)
                } else if let nextCanvasItem = nextCanvasItem {
                    nextCanvasItemRow(nextCanvasItem)
                } else {
                    Text(isDropTargeted ? "Add to course" : dockPrimaryText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var canSubmitTypedQuestion: Bool {
        !typedQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var pinnedSourceCard: CourseSourceCard? {
        guard companionManager.isSourceCardPinned else { return nil }
        return companionManager.currentSourceCard
    }

    private var activeDrawingDockStatus: CourseCommandDockDrawingStatus? {
        CourseCommandDockDrawingStatus.make(
            session: companionManager.activeDrawingSession,
            hasWhiteboard: companionManager.activeWhiteboard != nil,
            isAwaitingConfirmation: companionManager.isDrawingAwaitingConfirmation,
            isPinned: companionManager.isScreenAnnotationPinned,
            isSaved: companionManager.lastDrawingNoteURL != nil
        )
    }

    private var askLaneIconName: String {
        if isDropTargeted {
            return "arrow.down.doc.fill"
        }
        if let activeDrawingDockStatus {
            return activeDrawingDockStatus.symbolName
        }
        if pinnedSourceCard != nil {
            return "bookmark.fill"
        }
        if courseWorkspaceStore.isContinuityFollowingPaused {
            return "pause.circle"
        }
        if courseWorkspaceStore.continuitySession != nil {
            return "pencil"
        }
        if nextCanvasItem != nil {
            return "calendar.badge.clock"
        }
        return "text.bubble"
    }

    private var askSubmitSystemName: String {
        if canSubmitTypedQuestion {
            return "arrow.up.circle.fill"
        }

        if let activeDrawingDockStatus {
            return activeDrawingDockStatus.submitSystemName
        }

        return "arrow.up.circle.fill"
    }

    private var askSubmitButtonColor: Color {
        if canSubmitAskLaneAction {
            return DS.Colors.accentText
        }

        return DS.Colors.textTertiary.opacity(0.5)
    }

    private var canSubmitAskLaneAction: Bool {
        canSubmitTypedQuestion
            || activeDrawingDockStatus != nil
            || pinnedSourceCard != nil
            || courseWorkspaceStore.commandDockSuggestedQuestion != nil
    }

    private var askSubmitHelpText: String {
        if canSubmitTypedQuestion {
            return "Ask Clicky"
        }

        if let activeDrawingDockStatus {
            return activeDrawingDockStatus.submitHelpText
        }

        if pinnedSourceCard != nil {
            return "Open pinned source"
        }

        if let suggestedQuestion = courseWorkspaceStore.commandDockSuggestedQuestion {
            return "Ask: \(suggestedQuestion)"
        }

        return "Ask Clicky"
    }

    private func drawingStatusRow(_ status: CourseCommandDockDrawingStatus) -> some View {
        Button(action: submitDrawingDockAction) {
            HStack(alignment: .center, spacing: 5) {
                Text(status.label)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(DS.Colors.accentText)
                    .lineLimit(1)
                    .frame(width: 40, alignment: .leading)

                VStack(alignment: .leading, spacing: 0) {
                    Text(status.title)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(DS.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)

                    Text(status.detail)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }

                Image(systemName: status.submitSystemName)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary.opacity(0.8))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(status.submitHelpText)
    }

    private func pinnedSourceRow(_ sourceCard: CourseSourceCard) -> some View {
        Button(action: openPinnedSourceCard) {
            HStack(spacing: 4) {
                Text("Pinned")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(DS.Colors.accentText)
                    .lineLimit(1)

                Text(pinnedSourceTitle(sourceCard))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)

                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary.opacity(sourceCard.filePath == nil ? 0.35 : 0.8))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor(isEnabled: sourceCard.filePath != nil)
        .disabled(sourceCard.filePath == nil)
        .help(sourceCard.filePath == nil ? "Pinned source" : "Open pinned source")
    }

    private func continuityWorkRow(_ continuitySession: ContinuityWorksheetSession) -> some View {
        Button(action: {
            if let suggestedQuestion = courseWorkspaceStore.commandDockSuggestedQuestion {
                onAsk(suggestedQuestion)
            }
        }) {
            HStack(spacing: 4) {
                Text(continuitySession.commandDockContextLabel)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(continuitySession.safetyMode == .courseworkHinting ? DS.Colors.warningText : DS.Colors.accentText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)

                Text(continuitySession.commandDockLine)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)

                Text(continuitySession.commandDockSignalLabel)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary.opacity(0.86))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                if let actionText = courseWorkspaceStore.commandDockSuggestedActionText {
                    Text(actionText)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(DS.Colors.accentText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.74)
                }

                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary.opacity(0.8))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(courseWorkspaceStore.commandDockSuggestedQuestion.map { "Ask: \($0)" } ?? "Ask about current work")
    }

    private func pinnedSourceTitle(_ sourceCard: CourseSourceCard) -> String {
        if let locationText = sourceCard.locationText {
            return "\(sourceCard.title) - \(locationText)"
        }

        return sourceCard.title
    }

    private func nextCanvasItemRow(_ upcomingItem: CanvasUpcomingItem) -> some View {
        Button(action: {
            openCanvasItem(upcomingItem)
        }) {
            HStack(spacing: 4) {
                Text(nextCanvasItemKindLabel(upcomingItem))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(nextCanvasItemColor(upcomingItem))
                    .lineLimit(1)

                Text(nextCanvasItemTitle(upcomingItem))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)

                if let compactLearnerPlanText {
                    Text("· \(compactLearnerPlanText)")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary.opacity(0.82))
                        .lineLimit(1)
                        .minimumScaleFactor(0.74)
                }

                if upcomingItem.htmlURLString != nil {
                    Image(systemName: "arrow.up.forward")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary.opacity(0.8))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor(isEnabled: upcomingItem.htmlURLString != nil)
        .disabled(upcomingItem.htmlURLString == nil)
        .help(upcomingItem.htmlURLString == nil ? "Next Canvas item" : "Open Canvas item")
    }

    private var nextCanvasItem: CanvasUpcomingItem? {
        courseWorkspaceStore.canvasContext.upcomingItems
            .prioritizedCanvasItems()
            .first
    }

    private func nextCanvasItemKindLabel(_ upcomingItem: CanvasUpcomingItem) -> String {
        switch upcomingItem.kind {
        case .exam:
            return "Next exam"
        case .quiz:
            return "Next quiz"
        case .assignment:
            return "Next due"
        case .file:
            return "Canvas file"
        case .page:
            return "Canvas page"
        case .module:
            return "Canvas module"
        case .event:
            return "Canvas event"
        }
    }

    private func nextCanvasItemTitle(_ upcomingItem: CanvasUpcomingItem) -> String {
        let dueText: String
        if let dueAt = upcomingItem.dueAt {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .short
            dueText = formatter.localizedString(for: dueAt, relativeTo: Date())
        } else {
            dueText = "no due date"
        }

        return "\(upcomingItem.title) - \(dueText)"
    }

    private func nextCanvasItemColor(_ upcomingItem: CanvasUpcomingItem) -> Color {
        if upcomingItem.kind == .exam || upcomingItem.kind == .quiz {
            return DS.Colors.warningText
        }

        guard let dueAt = upcomingItem.dueAt else {
            return DS.Colors.accentText
        }

        let hoursUntilDue = dueAt.timeIntervalSinceNow / 3600
        return hoursUntilDue <= 72 ? DS.Colors.warningText : DS.Colors.accentText
    }

    private func openCanvasItem(_ upcomingItem: CanvasUpcomingItem) {
        guard let htmlURLString = upcomingItem.htmlURLString,
              let htmlURL = URL(string: htmlURLString) else {
            return
        }

        NSWorkspace.shared.open(htmlURL)
    }

    private func openPinnedSourceCard() {
        guard pinnedSourceCard?.filePath != nil else { return }
        companionManager.openCurrentSourceCard()
    }

    private func dockIconButton(
        systemName: String,
        helpText: String,
        isActive: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(dockIconButtonForeground(isActive: isActive, isDestructive: isDestructive))
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(isActive ? DS.Colors.accentSubtle.opacity(0.72) : Color.white.opacity(0.075))
                )
                .overlay(
                    Circle()
                        .stroke(isActive ? DS.Colors.accentText.opacity(0.36) : Color.clear, lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(helpText)
    }

    private func dockIconButtonForeground(isActive: Bool, isDestructive: Bool) -> Color {
        if isDestructive {
            return DS.Colors.warningText
        }

        if isActive {
            return DS.Colors.accentText
        }

        return DS.Colors.textSecondary
    }

    private func handleDrop(_ itemProviders: [NSItemProvider]) -> Bool {
        let acceptedDrop = courseWorkspaceStore.handleDroppedItemProviders(itemProviders)
        guard acceptedDrop else { return false }

        scheduleDismissAfterDropIfSettled()
        return true
    }

    private func completePendingDropAction(_ action: () -> Void) {
        action()
        scheduleDismissAfterDropIfSettled()
    }

    private func scheduleDismissAfterDropIfSettled(attempt: Int = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard courseWorkspaceStore.pendingDropDecision == nil else { return }
            if courseWorkspaceStore.isImporting, attempt < 4 {
                scheduleDismissAfterDropIfSettled(attempt: attempt + 1)
                return
            }

            onDismiss()
        }
    }

    private func submitTypedQuestion() {
        let trimmedQuestion = typedQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuestion.isEmpty else { return }

        typedQuestion = ""
        onAsk(trimmedQuestion)
    }

    private func consumePrefilledQuestion() {
        guard let prefilledQuestion = courseWorkspaceStore.commandDockPrefillQuestion else {
            return
        }
        let question = prefilledQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else {
            courseWorkspaceStore.consumeCommandDockPrefillQuestion()
            return
        }

        typedQuestion = question
        courseWorkspaceStore.consumeCommandDockPrefillQuestion()
    }

    private func submitAskLaneAction() {
        let trimmedQuestion = typedQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuestion.isEmpty {
            typedQuestion = ""
            onAsk(trimmedQuestion)
            return
        }

        if activeDrawingDockStatus != nil {
            submitDrawingDockAction()
            return
        }

        if pinnedSourceCard != nil {
            openPinnedSourceCard()
            return
        }

        if let suggestedQuestion = courseWorkspaceStore.commandDockSuggestedQuestion {
            onAsk(suggestedQuestion)
        }
    }

    private func submitDrawingDockAction() {
        guard activeDrawingDockStatus != nil else { return }

        if companionManager.isDrawingAwaitingConfirmation {
            companionManager.confirmDrawingPreview()
            return
        }

        companionManager.startQuickCheckFromCurrentDrawing()
    }

    private var courseTitle: String {
        courseWorkspaceStore.activeWorkspace?.displayName ?? "Course"
    }

    private var dockPrimaryText: String {
        if courseWorkspaceStore.isImporting {
            return "Adding to course..."
        }

        if courseWorkspaceStore.isContinuityFollowingPaused {
            return "Follow My Pencil paused"
        }

        if let continuitySession = courseWorkspaceStore.continuitySession {
            return "Following \(continuitySession.commandDockLine)"
        }

        if let commandDockLearnerHandoffLine = courseWorkspaceStore.commandDockLearnerHandoffLine {
            return commandDockLearnerHandoffLine
        }

        if let commandDockStatusLine = courseWorkspaceStore.commandDockStatusLine {
            return commandDockStatusLine
        }

        if let latestMaterialName = courseWorkspaceStore.latestMaterialName {
            return "Ready: \(latestMaterialName)"
        }

        if let commandDockLearnerPlanLine = courseWorkspaceStore.commandDockLearnerPlanLine {
            return commandDockLearnerPlanLine
        }

        return "Drop files or ask"
    }

    private var dockSecondaryText: String {
        if courseWorkspaceStore.isImporting {
            return "Preparing course memory"
        }

        if courseWorkspaceStore.latestMaterialName != nil {
            return courseWorkspaceStore.latestStatusMessage
        }

        if let compactLearnerPlanText,
           nextCanvasItem != nil {
            return compactLearnerPlanText
        }

        if let activeWorkspace = courseWorkspaceStore.activeWorkspace {
            return "\(activeWorkspace.indexedDocumentCount) sources - \(activeWorkspace.ingestionState.displayText)"
        }

        return courseWorkspaceStore.latestStatusMessage
    }

    private var compactLearnerPlanText: String? {
        guard let planLine = courseWorkspaceStore.commandDockLearnerPlanLine else {
            return nil
        }

        let compactLine = planLine
            .replacingOccurrences(of: "Plan: ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return compactLine.isEmpty ? nil : compactLine
    }

    private var dropSecondaryText: String {
        if courseWorkspaceStore.activeWorkspace == nil {
            return "Let go to start a course"
        }

        return "Let go to add files or a folder"
    }
}
