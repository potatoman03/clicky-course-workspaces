//
//  CourseLearnerProfileStore.swift
//  leanring-buddy
//
//  Maintains a course-local learner profile beside the student's files.
//

import Foundation

struct CourseLearnerOnboardingSelection: Equatable {
    var preferredStyle: String
    var answerLength: String
    var quizFrequency: String
    var analogyPreference: String
    var studyFocus: String
    var supportPreference: String
    var onboardingPath: String
    var onboardingCue: String

    static let visualDefault = CourseLearnerOnboardingSelection(
        preferredStyle: "visual and diagram-first",
        answerLength: "step-by-step",
        quizFrequency: "frequent",
        analogyPreference: "use analogies",
        studyFocus: "lecture comprehension",
        supportPreference: "examples-first",
        onboardingPath: "notch quick setup",
        onboardingCue: "visual, guided, frequent checkpoints"
    )

    var modePreviewTitle: String {
        if studyFocus == "exam prep" {
            switch preferredStyle {
            case "formal derivation":
                return "Derivation exam coach"
            case "conceptual intuition":
                return "Concept exam coach"
            case "visual and diagram-first":
                return "Diagram exam coach"
            default:
                return "Exam coach"
            }
        }

        if studyFocus == "coursework support" {
            return supportPreference == "mistake-checking"
                ? "Mistake-check coach"
                : "Coursework coach"
        }

        switch preferredStyle {
        case "formal derivation":
            return "Derivation coach"
        case "conceptual intuition":
            return "Concept bridge"
        case "visual and diagram-first":
            return "Diagram guide"
        default:
            return "Source-grounded tutor"
        }
    }

    var modePreviewContractText: String {
        var moves: [String] = []

        switch preferredStyle {
        case "formal derivation":
            moves.append("derivations")
        case "conceptual intuition":
            moves.append("big-picture first")
        default:
            moves.append("diagrams")
        }

        moves.append(answerLength == "concise" ? "quick answers" : "guided steps")

        switch studyFocus {
        case "exam prep":
            moves.append("exam prep")
        case "coursework support":
            moves.append("coursework")
        default:
            moves.append("lecture")
        }

        switch supportPreference {
        case "needs prerequisite refresh":
            moves.append("prereq refresh")
        case "mistake-checking":
            moves.append("mistake checks")
        default:
            moves.append("examples")
        }

        if quizFrequency == "frequent" {
            moves.append("checkpoints")
        } else {
            moves.append("low-pressure checks")
        }

        if analogyPreference == "avoid analogies" {
            moves.append("no analogies")
        }

        return moves.joined(separator: " · ")
    }

    var recommendationReasonText: String {
        if let canvasSignal = Self.canvasSignalCue(from: self) {
            return Self.compactPreviewText(canvasSignal, maxLength: 74)
        }

        switch studyFocus {
        case "exam prep":
            return "Built for exam review and quick checkpoints."
        case "coursework support":
            return supportPreference == "mistake-checking"
                ? "Built to catch likely mistakes before full solutions."
                : "Built for homework help with course examples."
        default:
            return "A calm visual default that Clicky can retune from your questions."
        }
    }

    static func notchSelection(
        styleChoice: String,
        paceChoice: String,
        focusChoice: String,
        supportChoice: String,
        checkInChoice: String,
        analogyChoice: String,
        previewText: String,
        recommendation: CourseLearnerOnboardingSelection
    ) -> CourseLearnerOnboardingSelection {
        let metadata = notchOnboardingMetadata(
            previewText: previewText,
            recommendation: recommendation
        )

        return CourseLearnerOnboardingSelection(
            preferredStyle: preferredStyleValue(forNotchChoice: styleChoice),
            answerLength: answerLengthValue(forNotchChoice: paceChoice),
            quizFrequency: quizFrequencyValue(forNotchChoice: checkInChoice),
            analogyPreference: analogyPreferenceValue(forNotchChoice: analogyChoice),
            studyFocus: studyFocusValue(forNotchChoice: focusChoice),
            supportPreference: supportPreferenceValue(forNotchChoice: supportChoice),
            onboardingPath: metadata.path,
            onboardingCue: metadata.cue
        )
    }

    static func preferredStyleValue(forNotchChoice choice: String) -> String {
        switch choice {
        case "Formal":
            return "formal derivation"
        case "Concept":
            return "conceptual intuition"
        default:
            return "visual and diagram-first"
        }
    }

    static func answerLengthValue(forNotchChoice choice: String) -> String {
        choice == "Concise" ? "concise" : "step-by-step"
    }

    static func quizFrequencyValue(forNotchChoice choice: String) -> String {
        switch choice {
        case "Practice", "Check":
            return "frequent"
        default:
            return "low"
        }
    }

    static func analogyPreferenceValue(forNotchChoice choice: String) -> String {
        choice == "Skip" ? "avoid analogies" : "use analogies"
    }

    static func studyFocusValue(forNotchChoice choice: String) -> String {
        switch choice {
        case "Exam":
            return "exam prep"
        case "HW":
            return "coursework support"
        default:
            return "lecture comprehension"
        }
    }

    static func supportPreferenceValue(forNotchChoice choice: String) -> String {
        switch choice {
        case "Prereqs":
            return "needs prerequisite refresh"
        case "Mistakes":
            return "mistake-checking"
        default:
            return "examples-first"
        }
    }

    static func notchStyleChoice(for preferredStyle: String) -> String {
        switch preferredStyle {
        case "formal derivation":
            return "Formal"
        case "conceptual intuition":
            return "Concept"
        default:
            return "Visual"
        }
    }

    static func notchFocusChoice(for studyFocus: String) -> String {
        switch studyFocus {
        case "exam prep":
            return "Exam"
        case "coursework support":
            return "HW"
        default:
            return "Lecture"
        }
    }

    static func notchSupportChoice(for supportPreference: String) -> String {
        switch supportPreference {
        case "needs prerequisite refresh":
            return "Prereqs"
        case "mistake-checking":
            return "Mistakes"
        default:
            return "Examples"
        }
    }

    static func notchAnalogyChoice(for analogyPreference: String) -> String {
        analogyPreference == "avoid analogies" ? "Skip" : "Use"
    }

    static func notchOnboardingMetadata(
        previewText: String,
        recommendation: CourseLearnerOnboardingSelection
    ) -> (path: String, cue: String) {
        let signalCue = canvasSignalCue(from: recommendation)
        let path = signalCue == nil ? "notch quick setup" : recommendation.onboardingPath
        var seenCues = Set<String>()
        let cue = [previewText, signalCue]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seenCues.insert($0).inserted }
            .joined(separator: "; ")

        return (path, cue.isEmpty ? previewText : cue)
    }

    static func canvasSignalCue(from recommendation: CourseLearnerOnboardingSelection) -> String? {
        guard recommendation.onboardingPath.contains("Canvas signals") else { return nil }

        let cueParts = recommendation.onboardingCue
            .components(separatedBy: ";")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != visualDefault.onboardingCue }

        guard !cueParts.isEmpty else { return nil }
        return cueParts.joined(separator: "; ")
    }

    static func recommended(
        for canvasContext: CanvasCourseContext,
        fallback: CourseLearnerOnboardingSelection = .visualDefault,
        now: Date = Date()
    ) -> CourseLearnerOnboardingSelection {
        var selection = fallback
        var recommendationSignals: [String] = []

        if let priorityItem = canvasContext.upcomingItems.prioritizedCanvasItems(relativeTo: now).first {
            switch priorityItem.kind {
            case .exam, .quiz:
                selection.studyFocus = "exam prep"
                selection.quizFrequency = "frequent"
                selection.answerLength = "step-by-step"
                recommendationSignals.append("upcoming \(priorityItem.kind.displayName.lowercased()): \(priorityItem.title)")
            case .assignment:
                selection.studyFocus = "coursework support"
                selection.supportPreference = "mistake-checking"
                selection.answerLength = "step-by-step"
                selection.quizFrequency = "frequent"
                recommendationSignals.append("next assignment: \(priorityItem.title)")
            case .event:
                recommendationSignals.append("course event: \(priorityItem.title)")
            case .file, .page, .module:
                recommendationSignals.append("course material: \(priorityItem.title)")
            }
        }

        if let currentScore = canvasContext.gradeSignal?.currentScore ?? canvasContext.gradeSignal?.finalScore {
            if currentScore < 75 {
                selection.answerLength = "step-by-step"
                selection.quizFrequency = "frequent"
                selection.supportPreference = "needs prerequisite refresh"
                recommendationSignals.append("extra step-by-step support")
            } else if currentScore < 88 {
                selection.answerLength = "step-by-step"
                selection.quizFrequency = "frequent"
                recommendationSignals.append("guided grade support")
            } else {
                recommendationSignals.append("steady grade support")
            }
        } else if let discoveredCourses = canvasContext.discoveredCourses,
                  !discoveredCourses.isEmpty,
                  canvasContext.course == nil {
            recommendationSignals.append("\(discoveredCourses.count) Canvas courses found")
        }

        if canvasContext.resources?.isEmpty == false {
            recommendationSignals.append("Canvas course map ready")
        }

        if !recommendationSignals.isEmpty {
            selection.onboardingPath = "notch quick setup with Canvas signals"
            selection.onboardingCue = [
                selection.onboardingCue,
                recommendationSignals.joined(separator: ", ")
            ]
                .filter { !$0.isEmpty }
                .joined(separator: "; ")
        }

        return selection
    }

    private static func compactPreviewText(_ text: String, maxLength: Int) -> String {
        let collapsed = text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > maxLength else { return collapsed }

        let endIndex = collapsed.index(collapsed.startIndex, offsetBy: maxLength)
        return String(collapsed[..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
    }
}

struct CourseLearnerProfileStore {
    private let fileManager = FileManager.default

    func summaryText(workspace: CourseWorkspace) -> String {
        let profile = (try? loadProfile(workspace: workspace)) ?? LearnerProfile(courseID: workspace.id)
        return profile.summaryText
    }

    func planStatusText(workspace: CourseWorkspace) -> String {
        let profile = (try? loadProfile(workspace: workspace)) ?? LearnerProfile(courseID: workspace.id)
        return profile.opusExecutionPlan.panelSummaryText
    }

    func onboardingSelection(
        workspace: CourseWorkspace,
        fallback: CourseLearnerOnboardingSelection
    ) -> CourseLearnerOnboardingSelection {
        let profile = (try? loadProfile(workspace: workspace)) ?? LearnerProfile(courseID: workspace.id)
        guard profile.onboardingCompleted else { return fallback }

        return CourseLearnerOnboardingSelection(
            preferredStyle: resolvedLearnerProfileValue(profile.preferredStyle, fallback: fallback.preferredStyle),
            answerLength: resolvedLearnerProfileValue(profile.answerLength, fallback: fallback.answerLength),
            quizFrequency: resolvedLearnerProfileValue(profile.quizFrequency, fallback: fallback.quizFrequency),
            analogyPreference: resolvedLearnerProfileValue(profile.analogyPreference, fallback: fallback.analogyPreference),
            studyFocus: resolvedLearnerProfileValue(profile.studyFocus, fallback: fallback.studyFocus),
            supportPreference: resolvedLearnerProfileValue(profile.supportPreference, fallback: fallback.supportPreference),
            onboardingPath: resolvedLearnerProfileValue(profile.onboardingPath, fallback: fallback.onboardingPath),
            onboardingCue: resolvedLearnerProfileValue(profile.onboardingCue, fallback: fallback.onboardingCue)
        )
    }

    func hasCompletedOnboarding(workspace: CourseWorkspace) -> Bool {
        ((try? loadProfile(workspace: workspace)) ?? LearnerProfile(courseID: workspace.id)).onboardingCompleted
    }

    func ensureProfileExists(workspace: CourseWorkspace) throws -> URL {
        let profile = try loadProfile(workspace: workspace)
        try write(profile: profile, workspace: workspace)
        return learnerURL(for: workspace)
    }

    @discardableResult
    func applyOnboardingSelection(
        _ selection: CourseLearnerOnboardingSelection,
        workspace: CourseWorkspace,
        canvasContext: CanvasCourseContext?
    ) throws -> String {
        var profile = try loadProfile(workspace: workspace)
        profile.apply(selection: selection, canvasContext: canvasContext)
        try write(profile: profile, workspace: workspace)
        return profile.onboardingSummary
    }

    func refreshCanvasContext(
        workspace: CourseWorkspace,
        canvasContext: CanvasCourseContext
    ) throws {
        var profile = try loadProfile(workspace: workspace)
        profile.applyCanvasContext(canvasContext)
        try write(profile: profile, workspace: workspace)
    }

    func updateProfileIfNeeded(
        from transcript: String,
        workspace: CourseWorkspace
    ) throws -> String? {
        guard let signal = LearnerPreferenceSignal(transcript: transcript) else {
            return nil
        }

        var profile = try loadProfile(workspace: workspace)
        let previousProfile = profile
        profile.apply(signal: signal)

        guard profile != previousProfile else {
            return nil
        }

        try write(profile: profile, workspace: workspace)
        return signal.summary
    }

    private func loadProfile(workspace: CourseWorkspace) throws -> LearnerProfile {
        let profileURL = existingProfileURL(for: workspace)
        guard let profileURL,
              let text = try? String(contentsOf: profileURL, encoding: .utf8) else {
            return LearnerProfile(courseID: workspace.id)
        }

        let frontmatter = parseFrontmatter(from: text)
        return LearnerProfile(
            courseID: frontmatter["course_id"] ?? workspace.id,
            onboardingCompleted: parseBool(frontmatter["onboarding_completed"]) ?? false,
            setupSource: frontmatter["setup_source"] ?? "implicit",
            planningModel: frontmatter["planning_model"] ?? "claude-opus",
            preferredStyle: frontmatter["preferred_style"] ?? "unknown",
            answerLength: frontmatter["answer_length"] ?? "concise",
            quizFrequency: frontmatter["quiz_frequency"] ?? "unknown",
            analogyPreference: frontmatter["analogy_preference"] ?? "unknown",
            studyFocus: frontmatter["study_focus"] ?? "unknown",
            supportPreference: frontmatter["support_preference"] ?? "unknown",
            onboardingPath: frontmatter["onboarding_path"] ?? "unknown",
            onboardingCue: frontmatter["onboarding_cue"] ?? "unknown",
            canvasCourseName: frontmatter["canvas_course_name"] ?? "not connected",
            canvasPriority: frontmatter["canvas_priority"] ?? "not synced",
            canvasGradeSignal: frontmatter["canvas_grade_signal"] ?? "grades not synced yet",
            canvasCourseLoadSignal: frontmatter["canvas_course_load_signal"] ?? "not synced",
            canvasResourceSignal: frontmatter["canvas_resource_signal"] ?? "materials not connected",
            lastPreferenceSignal: frontmatter["last_preference_signal"] ?? "none",
            lastUpdated: frontmatter["last_updated"] ?? "never"
        )
    }

    private func resolvedLearnerProfileValue(_ value: String, fallback: String) -> String {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty || trimmedValue == "unknown" ? fallback : trimmedValue
    }

    private func write(profile: LearnerProfile, workspace: CourseWorkspace) throws {
        try fileManager.createDirectory(at: workspace.workspaceFolderURL, withIntermediateDirectories: true)
        let text = render(profile: profile, workspace: workspace)
        try text.write(to: learnerURL(for: workspace), atomically: true, encoding: .utf8)
        try text.write(to: legacyProfileURL(for: workspace), atomically: true, encoding: .utf8)
    }

    private func render(profile: LearnerProfile, workspace: CourseWorkspace) -> String {
        let opusPlan = profile.opusPlan
        let executionPlan = profile.opusExecutionPlan
        let learnerMode = profile.learnerModeCard
        return """
        ---
        type: Learner Profile
        course_id: "\(escapedYAML(profile.courseID))"
        onboarding_completed: \(profile.onboardingCompleted)
        setup_source: "\(escapedYAML(profile.setupSource))"
        planning_model: "\(escapedYAML(profile.planningModel))"
        preferred_style: "\(escapedYAML(profile.preferredStyle))"
        answer_length: "\(escapedYAML(profile.answerLength))"
        quiz_frequency: "\(escapedYAML(profile.quizFrequency))"
        analogy_preference: "\(escapedYAML(profile.analogyPreference))"
        study_focus: "\(escapedYAML(profile.studyFocus))"
        support_preference: "\(escapedYAML(profile.supportPreference))"
        onboarding_path: "\(escapedYAML(profile.onboardingPath))"
        onboarding_cue: "\(escapedYAML(profile.onboardingCue))"
        canvas_course_name: "\(escapedYAML(profile.canvasCourseName))"
        canvas_priority: "\(escapedYAML(profile.canvasPriority))"
        canvas_grade_signal: "\(escapedYAML(profile.canvasGradeSignal))"
        canvas_course_load_signal: "\(escapedYAML(profile.canvasCourseLoadSignal))"
        canvas_resource_signal: "\(escapedYAML(profile.canvasResourceSignal))"
        learner_mode: "\(escapedYAML(learnerMode.title))"
        learner_mode_summary: "\(escapedYAML(learnerMode.summary))"
        learner_mode_reason: "\(escapedYAML(learnerMode.reason))"
        live_tutor_contract: "\(escapedYAML(learnerMode.liveTutorContract))"
        opus_support_level: "\(escapedYAML(opusPlan.supportLevel))"
        opus_teaching_move: "\(escapedYAML(opusPlan.teachingMove))"
        opus_visual_policy: "\(escapedYAML(opusPlan.visualPolicy))"
        opus_checkpoint_cadence: "\(escapedYAML(opusPlan.checkpointCadence))"
        opus_canvas_policy: "\(escapedYAML(opusPlan.canvasPolicy))"
        opus_course_map_policy: "\(escapedYAML(opusPlan.courseMapPolicy))"
        opus_next_action: "\(escapedYAML(opusPlan.nextAction))"
        opus_execution_focus: "\(escapedYAML(executionPlan.focus))"
        opus_execution_sequence: "\(escapedYAML(executionPlan.sequence))"
        opus_execution_source_strategy: "\(escapedYAML(executionPlan.sourceStrategy))"
        opus_execution_checkpoint: "\(escapedYAML(executionPlan.checkpoint))"
        last_preference_signal: "\(escapedYAML(profile.lastPreferenceSignal))"
        last_updated: "\(escapedYAML(profile.lastUpdated))"
        ---

        # Learner

        - Course: \(workspace.displayName)
        - Onboarding: \(profile.onboardingCompleted ? "complete" : "pending")
        - Planning model: Claude Opus
        - Preferred style: \(profile.preferredStyle)
        - Answer length: \(profile.answerLength)
        - Quiz frequency: \(profile.quizFrequency)
        - Analogies: \(profile.analogyPreference)
        - Study focus: \(profile.studyFocus)
        - Support: \(profile.supportPreference)
        - Onboarding cue: \(profile.onboardingCue)
        - Recent signal: \(profile.lastPreferenceSignal)

        ## Learner Mode

        - Mode: \(learnerMode.title)
        - Summary: \(learnerMode.summary)
        - Why this mode: \(learnerMode.reason)
        - Live tutor contract: \(learnerMode.liveTutorContract)

        ## Opus Learning Plan

        Use Claude Opus-style planning to tailor explanations before answering: identify the student's current course task, choose the smallest useful teaching move, decide whether a diagram/whiteboard/checkpoint question helps, and keep the answer grounded in the course sources below.

        ## Current Opus Plan

        - Support level: \(opusPlan.supportLevel)
        - Teaching move: \(opusPlan.teachingMove)
        - Visual policy: \(opusPlan.visualPolicy)
        - Checkpoint cadence: \(opusPlan.checkpointCadence)
        - Canvas policy: \(opusPlan.canvasPolicy)
        - Course map policy: \(opusPlan.courseMapPolicy)
        - Safety guardrail: \(opusPlan.safetyGuardrail)
        - Next best action: \(opusPlan.nextAction)

        ## Current Opus Execution Plan

        - Focus: \(executionPlan.focus)
        - Sequence: \(executionPlan.sequence)
        - Source strategy: \(executionPlan.sourceStrategy)
        - Checkpoint: \(executionPlan.checkpoint)

        ## How Clicky Will Teach

        - Start from: \(executionPlan.focus)
        - Teaching flow: \(executionPlan.sequence)
        - Sources: \(executionPlan.sourceStrategy)
        - Visuals and checks: \(opusPlan.visualPolicy); \(executionPlan.checkpoint)
        - Canvas and safety: \(opusPlan.canvasPolicy); \(opusPlan.safetyGuardrail)
        - Retune anytime: say "make it more visual", "go step by step", "quiz me", or "no analogies".

        ## Canvas Signals

        - Canvas course: \(profile.canvasCourseName)
        - Current priority: \(profile.canvasPriority)
        - Grade signal: \(profile.canvasGradeSignal)
        - Course load signal: \(profile.canvasCourseLoadSignal)
        - Resource signal: \(profile.canvasResourceSignal)

        Clicky should adapt explanations to these preferences when teaching from this course.
        """
    }

    private func existingProfileURL(for workspace: CourseWorkspace) -> URL? {
        let learnerURL = learnerURL(for: workspace)
        if fileManager.fileExists(atPath: learnerURL.path) {
            return learnerURL
        }

        let legacyProfileURL = legacyProfileURL(for: workspace)
        if fileManager.fileExists(atPath: legacyProfileURL.path) {
            return legacyProfileURL
        }

        return nil
    }

    private func learnerURL(for workspace: CourseWorkspace) -> URL {
        workspace.workspaceFolderURL.appendingPathComponent("learner.md")
    }

    private func legacyProfileURL(for workspace: CourseWorkspace) -> URL {
        workspace.workspaceFolderURL.appendingPathComponent("learner-profile.md")
    }

    private func parseFrontmatter(from text: String) -> [String: String] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.first == "---" else { return [:] }

        var values: [String: String] = [:]
        for line in lines.dropFirst() {
            if line == "---" {
                break
            }

            guard let separatorIndex = line.firstIndex(of: ":") else { continue }
            let key = line[..<separatorIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            let rawValue = line[line.index(after: separatorIndex)...].trimmingCharacters(in: .whitespacesAndNewlines)
            values[key] = rawValue.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }

        return values
    }

    private func parseBool(_ value: String?) -> Bool? {
        guard let value else { return nil }
        switch value.lowercased() {
        case "true", "yes", "1":
            return true
        case "false", "no", "0":
            return false
        default:
            return nil
        }
    }

    private func escapedYAML(_ text: String) -> String {
        text.replacingOccurrences(of: "\"", with: "\\\"")
    }
}

private struct LearnerProfile: Equatable {
    var courseID: String
    var onboardingCompleted = false
    var setupSource = "implicit"
    var planningModel = "claude-opus"
    var preferredStyle = "unknown"
    var answerLength = "concise"
    var quizFrequency = "unknown"
    var analogyPreference = "unknown"
    var studyFocus = "unknown"
    var supportPreference = "unknown"
    var onboardingPath = "unknown"
    var onboardingCue = "unknown"
    var canvasCourseName = "not connected"
    var canvasPriority = "not synced"
    var canvasGradeSignal = "grades not synced yet"
    var canvasCourseLoadSignal = "not synced"
    var canvasResourceSignal = "materials not connected"
    var lastPreferenceSignal = "none"
    var lastUpdated = "never"

    var opusPlan: LearnerOpusPlan {
        LearnerOpusPlan(profile: self)
    }

    var opusExecutionPlan: LearnerOpusExecutionPlan {
        LearnerOpusExecutionPlan(profile: self, opusPlan: opusPlan)
    }

    var learnerModeCard: LearnerModeCard {
        LearnerModeCard(profile: self, opusPlan: opusPlan)
    }

    var summaryText: String {
        var parts: [String] = []

        if onboardingCompleted {
            parts.append(learnerModeCard.title)
        }

        if preferredStyle != "unknown" {
            parts.append(preferredStyle)
        }

        parts.append(answerLength == "concise" ? "concise answers" : answerLength)

        if quizFrequency != "unknown" {
            parts.append("quizzing \(quizFrequency)")
        }

        if studyFocus != "unknown" {
            parts.append(studyFocus)
        }

        if supportPreference != "unknown" {
            parts.append(supportPreference)
        }

        if canvasCourseName != "not connected" {
            parts.append("Canvas \(canvasCourseName)")
        }

        return parts.joined(separator: " · ")
    }

    var onboardingSummary: String {
        "style: \(preferredStyle), pace: \(answerLength), check-ins: \(quizFrequency), support: \(supportPreference)"
    }

    mutating func apply(selection: CourseLearnerOnboardingSelection, canvasContext: CanvasCourseContext?) {
        onboardingCompleted = true
        setupSource = "learner_onboarding"
        planningModel = "claude-opus"
        preferredStyle = selection.preferredStyle
        answerLength = selection.answerLength
        quizFrequency = selection.quizFrequency
        analogyPreference = selection.analogyPreference
        studyFocus = selection.studyFocus
        supportPreference = selection.supportPreference
        onboardingPath = selection.onboardingPath
        onboardingCue = selection.onboardingCue
        lastPreferenceSignal = onboardingSummary
        lastUpdated = ISO8601DateFormatter().string(from: Date())

        if let canvasContext {
            applyCanvasContext(canvasContext)
        }
    }

    mutating func apply(signal: LearnerPreferenceSignal) {
        if let preferredStyle = signal.preferredStyle {
            self.preferredStyle = preferredStyle
        }
        if let answerLength = signal.answerLength {
            self.answerLength = answerLength
        }
        if let quizFrequency = signal.quizFrequency {
            self.quizFrequency = quizFrequency
        }
        if let analogyPreference = signal.analogyPreference {
            self.analogyPreference = analogyPreference
        }
        if let studyFocus = signal.studyFocus {
            self.studyFocus = studyFocus
        }
        if let supportPreference = signal.supportPreference {
            self.supportPreference = supportPreference
        }

        lastPreferenceSignal = signal.summary
        lastUpdated = ISO8601DateFormatter().string(from: Date())
    }

    mutating func applyCanvasContext(_ canvasContext: CanvasCourseContext) {
        if let course = canvasContext.course {
            canvasCourseName = course.courseName
        } else if let discoveredCourses = canvasContext.discoveredCourses,
                  !discoveredCourses.isEmpty {
            canvasCourseName = "\(discoveredCourses.count) active Canvas course\(discoveredCourses.count == 1 ? "" : "s") discovered"
        } else {
            canvasCourseName = "not connected"
        }

        if let priorityItem = canvasContext.upcomingItems.prioritizedCanvasItems().first {
            let dueText: String
            if let dueAt = priorityItem.dueAt {
                let formatter = RelativeDateTimeFormatter()
                formatter.unitsStyle = .short
                dueText = formatter.localizedString(for: dueAt, relativeTo: Date())
            } else {
                dueText = "no due date"
            }

            canvasPriority = "\(priorityItem.kind.displayName): \(priorityItem.title) (\(dueText))"
        } else if canvasContext.course == nil,
                  canvasContext.discoveredCourses?.isEmpty == false {
            canvasPriority = "choose the matching Canvas course for this folder"
        } else if canvasContext.course == nil {
            canvasPriority = "Canvas is not connected"
        } else {
            canvasPriority = "no synced Canvas exam, quiz, or assignment"
        }

        let gradedItems = canvasContext.upcomingItems.filter(\.needsCourseworkSafety)
        if gradedItems.isEmpty {
            if let discoveredCourses = canvasContext.discoveredCourses,
               !discoveredCourses.isEmpty,
               canvasContext.course == nil {
                let visibleGradeCount = discoveredCourses.filter { $0.gradeSummaryText != "grades not visible" }.count
                canvasCourseLoadSignal = "\(discoveredCourses.count) active Canvas course\(discoveredCourses.count == 1 ? "" : "s") discovered; grades visible for \(visibleGradeCount)"
            } else {
                canvasCourseLoadSignal = canvasContext.course == nil ? "not synced" : "no synced graded due dates"
            }
        } else {
            canvasCourseLoadSignal = "\(gradedItems.count) synced graded item\(gradedItems.count == 1 ? "" : "s")"
        }

        if let gradeSignal = canvasContext.gradeSignal {
            canvasGradeSignal = gradeSignal.learnerProfileText
        } else if let discoveredCourses = canvasContext.discoveredCourses,
                  !discoveredCourses.isEmpty,
                  canvasContext.course == nil {
            canvasGradeSignal = discoveredCourses
                .prefix(3)
                .map(\.compactPromptText)
                .joined(separator: "; ")
        } else {
            canvasGradeSignal = "grades not synced yet"
        }

        canvasResourceSignal = Self.canvasResourceSignal(for: canvasContext)
        lastUpdated = ISO8601DateFormatter().string(from: Date())
    }

    private static func canvasResourceSignal(for canvasContext: CanvasCourseContext) -> String {
        guard let resources = canvasContext.resources,
              !resources.isEmpty else {
            if canvasContext.course == nil,
               canvasContext.discoveredCourses?.isEmpty == false {
                return "materials not selected yet"
            }

            return canvasContext.course == nil ? "materials not connected" : "materials not synced yet"
        }

        let summary = resources.canvasPanelSummaryText ?? "\(resources.count) Canvas resource\(resources.count == 1 ? "" : "s")"
        let moduleAnchors = resources
            .filter { $0.kind == .module }
            .prefix(2)
            .map(\.title)
        let fileAnchors = resources
            .filter { $0.kind == .file }
            .prefix(2)
            .map(\.title)
        let anchors = Array(moduleAnchors) + Array(fileAnchors)
        guard !anchors.isEmpty else { return summary }
        return "\(summary); anchors: \(anchors.joined(separator: ", "))"
    }
}

private struct LearnerModeCard: Equatable {
    let title: String
    let summary: String
    let reason: String
    let liveTutorContract: String

    init(profile: LearnerProfile, opusPlan: LearnerOpusPlan) {
        title = Self.title(for: profile)
        summary = Self.summary(for: profile)
        reason = Self.reason(for: profile)
        liveTutorContract = Self.liveTutorContract(for: profile, opusPlan: opusPlan)
    }

    private static func title(for profile: LearnerProfile) -> String {
        if profile.studyFocus == "exam prep" {
            switch profile.preferredStyle {
            case "formal derivation":
                return "Derivation exam coach"
            case "conceptual intuition":
                return "Concept exam coach"
            case "visual and diagram-first":
                return "Diagram exam coach"
            default:
                return "Exam coach"
            }
        }

        if profile.studyFocus == "coursework support" {
            return profile.supportPreference == "mistake-checking"
                ? "Mistake-check coach"
                : "Coursework coach"
        }

        switch profile.preferredStyle {
        case "formal derivation":
            return "Derivation coach"
        case "conceptual intuition":
            return "Concept bridge"
        case "visual and diagram-first":
            return "Diagram guide"
        default:
            return "Source-grounded tutor"
        }
    }

    private static func summary(for profile: LearnerProfile) -> String {
        let style = profile.preferredStyle == "unknown" ? "source-grounded" : profile.preferredStyle
        let pace = profile.answerLength == "concise" ? "quick answers" : "guided steps"
        let checks = profile.quizFrequency == "frequent" ? "frequent checkpoints" : "low-pressure checks"
        let support = profile.supportPreference == "unknown" ? "course-source support" : profile.supportPreference
        let focus = profile.studyFocus == "unknown" ? "current lecture" : profile.studyFocus
        return "\(style), \(pace), \(checks), \(support), focused on \(focus)"
    }

    private static func reason(for profile: LearnerProfile) -> String {
        var signals = [
            "onboarding: \(profile.preferredStyle)",
            "pace: \(profile.answerLength)",
            "focus: \(profile.studyFocus)",
            "support: \(profile.supportPreference)"
        ]

        if profile.canvasCourseName == "not connected" {
            signals.append("Canvas: not connected")
        } else if profile.canvasPriority.contains("choose") {
            signals.append("Canvas: course list discovered")
        } else {
            signals.append("Canvas: \(profile.canvasPriority)")
            if profile.canvasGradeSignal != "grades not synced yet" {
                signals.append("grades: \(profile.canvasGradeSignal)")
            }
        }

        return signals.joined(separator: "; ")
    }

    private static func liveTutorContract(for profile: LearnerProfile, opusPlan: LearnerOpusPlan) -> String {
        var moves: [String] = []

        if profile.answerLength == "step-by-step" {
            moves.append("walk in small steps")
        } else {
            moves.append("answer quickly first")
        }

        if profile.preferredStyle == "visual and diagram-first" {
            moves.append("draw or highlight when the screen has a useful target")
        } else if profile.preferredStyle == "formal derivation" {
            moves.append("name assumptions before equations")
        } else if profile.preferredStyle == "conceptual intuition" {
            moves.append("start with the big idea")
        }

        if profile.supportPreference == "needs prerequisite refresh" {
            moves.append("refresh prerequisites before the new concept")
        } else if profile.supportPreference == "mistake-checking" {
            moves.append("call out likely mistakes")
        } else if profile.supportPreference == "examples-first" {
            moves.append("use one concrete course example")
        }

        if profile.quizFrequency == "frequent" || profile.studyFocus == "exam prep" {
            moves.append("end with one checkpoint")
        }

        if opusPlan.canvasPolicy.contains("prioritize") {
            moves.append("connect relevant material to the next Canvas priority")
        }

        return moves.joined(separator: "; ")
    }
}

private struct LearnerOpusPlan: Equatable {
    let supportLevel: String
    let teachingMove: String
    let visualPolicy: String
    let checkpointCadence: String
    let canvasPolicy: String
    let courseMapPolicy: String
    let safetyGuardrail: String
    let nextAction: String

    var panelSummaryText: String {
        if courseMapPolicy.contains("Canvas module/page/file map") {
            return "Plan: course map ready"
        }

        if canvasPolicy.contains("prioritize") {
            return "Plan: Canvas priority ready"
        }

        if supportLevel.hasPrefix("high support") {
            return "Plan: high support"
        }

        if supportLevel.hasPrefix("guided support") {
            return "Plan: guided support"
        }

        return "Plan: source-grounded tutor"
    }

    init(profile: LearnerProfile) {
        supportLevel = Self.supportLevel(for: profile)
        teachingMove = Self.teachingMove(for: profile)
        visualPolicy = Self.visualPolicy(for: profile)
        checkpointCadence = Self.checkpointCadence(for: profile)
        canvasPolicy = Self.canvasPolicy(for: profile)
        courseMapPolicy = Self.courseMapPolicy(for: profile)
        safetyGuardrail = Self.safetyGuardrail(for: profile)
        nextAction = Self.nextAction(for: profile)
    }

    private static func supportLevel(for profile: LearnerProfile) -> String {
        if profile.supportPreference == "needs prerequisite refresh" {
            return "high support: start with prerequisite refresh, then explain the visible concept"
        }

        if let score = gradeScore(from: profile.canvasGradeSignal) {
            if score < 75 {
                return "high support: slow down, use examples, and check understanding"
            }
            if score < 88 {
                return "guided support: explain the main move, then test one weak spot"
            }
            return "maintenance support: keep answers efficient and deepen only when asked"
        }

        if profile.answerLength == "step-by-step" {
            return "guided support: walk through the concept in small steps"
        }

        return "normal support: answer directly and adapt when the student asks"
    }

    private static func teachingMove(for profile: LearnerProfile) -> String {
        switch profile.preferredStyle {
        case "formal derivation":
            return "derive the rule, name each assumption, then connect it back to the slide"
        case "visual and diagram-first":
            return "anchor on the visible slide, use a small diagram or screen mark when it clarifies"
        case "conceptual intuition":
            return "name the big idea first, then give one concrete course example"
        default:
            if profile.supportPreference == "examples-first" {
                return "start with one worked micro-example, then summarize the rule"
            }
            return "name the concept, explain the main move, and cite the course source"
        }
    }

    private static func visualPolicy(for profile: LearnerProfile) -> String {
        if profile.preferredStyle == "visual and diagram-first" {
            return "prefer one small highlight, path, or whiteboard when the screen has a useful target"
        }
        if profile.preferredStyle == "formal derivation" {
            return "use equation notes only when they reduce verbal clutter"
        }
        return "draw only when the student asks or when the visual target is obvious"
    }

    private static func checkpointCadence(for profile: LearnerProfile) -> String {
        switch profile.quizFrequency {
        case "frequent":
            return "offer one quick checkpoint after explanations, especially before exams or quizzes"
        case "low":
            return "avoid unsolicited quizzes; use examples instead"
        default:
            return "ask a checkpoint only when the student is preparing for graded work"
        }
    }

    private static func canvasPolicy(for profile: LearnerProfile) -> String {
        if profile.canvasCourseName == "not connected" {
            return "Canvas is not connected; do not infer deadlines, grades, or course files"
        }

        if profile.canvasCourseName.contains("Canvas course") && profile.canvasPriority.contains("choose") {
            return "Canvas course list is discovered; use it to tailor setup and ask the student to pick the matching course before inferring due dates"
        }

        if hasActiveGradedWork(profile) {
            return "prioritize \(profile.canvasPriority) when relevant, but teach concepts instead of completing graded work"
        }

        return "use Canvas course context lightly; no synced graded deadline is currently driving the answer"
    }

    private static func courseMapPolicy(for profile: LearnerProfile) -> String {
        if hasSyncedCanvasResources(profile) {
            return "use the Canvas module/page/file map to route vague screen questions to the nearest lecture, reading, or file before answering"
        }

        if profile.canvasResourceSignal == "materials not selected yet" {
            return "wait for the selected Canvas course before using Canvas materials"
        }

        if profile.canvasCourseName == "not connected" {
            return "use local course folder sources; Canvas course materials are not connected"
        }

        return "use local course files first; Canvas material map is not synced yet"
    }

    private static func safetyGuardrail(for profile: LearnerProfile) -> String {
        if hasActiveGradedWork(profile) {
            return "for assignments, quizzes, and exams, coach the underlying ideas and do not produce a full submission-ready answer"
        }

        return "ground claims in course files or visible screen content; do not invent unsynced Canvas details"
    }

    private static func nextAction(for profile: LearnerProfile) -> String {
        if profile.canvasCourseName == "not connected" {
            return "use the course folder first; invite Canvas only when deadlines would help"
        }

        if profile.canvasPriority.contains("choose") {
            return "help the student select the matching Canvas course, then sync assignments and grade signals"
        }

        if hasActiveGradedWork(profile) {
            return "connect the current material to the next Canvas priority, then give one practice check"
        }

        if hasSyncedCanvasResources(profile) {
            return "use the closest Canvas module, page, or file as the course map, then answer from the matching local or Canvas source"
        }

        if profile.studyFocus == "lecture comprehension" {
            return "explain the current lecture moment and connect it to one earlier source"
        }

        return "answer from the course source, then update the learner profile if the student states a preference"
    }

    private static func hasActiveGradedWork(_ profile: LearnerProfile) -> Bool {
        let priority = profile.canvasPriority.lowercased()
        let load = profile.canvasCourseLoadSignal.lowercased()
        return priority.contains("assignment")
            || priority.contains("quiz")
            || priority.contains("exam")
            || load.contains("graded item")
    }

    private static func hasSyncedCanvasResources(_ profile: LearnerProfile) -> Bool {
        profile.canvasResourceSignal.lowercased().contains("canvas:")
    }

    private static func gradeScore(from text: String) -> Double? {
        guard let percentRange = text.range(of: #"(\d+(?:\.\d+)?)%"#, options: .regularExpression) else {
            return nil
        }

        let percentText = text[percentRange]
            .trimmingCharacters(in: CharacterSet(charactersIn: "%"))
        return Double(percentText)
    }
}

private struct LearnerOpusExecutionPlan: Equatable {
    let focus: String
    let sequence: String
    let sourceStrategy: String
    let checkpoint: String

    var panelSummaryText: String {
        if let priorityTitle = Self.activePriorityTitle(fromFocus: focus) {
            return "Plan: \(priorityTitle) prep"
        }

        if focus.contains("Select the matching Canvas course") {
            return "Plan: pick Canvas course"
        }

        if sourceStrategy.contains("Canvas module/page/file map") {
            return "Plan: course map ready"
        }

        if focus.contains("Use the selected Canvas course identity") {
            return "Plan: Canvas course selected"
        }

        if focus.contains("Help with coursework") {
            return "Plan: coursework coach"
        }

        if sequence.contains("guided steps") {
            return "Plan: guided support"
        }

        return "Plan: source-grounded tutor"
    }

    init(profile: LearnerProfile, opusPlan: LearnerOpusPlan) {
        focus = Self.focus(for: profile)
        sequence = Self.sequence(for: profile, opusPlan: opusPlan)
        sourceStrategy = Self.sourceStrategy(for: profile)
        checkpoint = Self.checkpoint(for: profile)
    }

    private static func focus(for profile: LearnerProfile) -> String {
        if let priorityTitle = activePriorityTitle(from: profile.canvasPriority) {
            return "Connect the visible material to \(priorityTitle) without solving graded work"
        }

        if profile.canvasPriority.contains("choose") {
            return "Select the matching Canvas course before using deadlines or grades"
        }

        if hasSyncedCanvasResources(profile) {
            return "Use the Canvas course map to locate the nearest lecture, reading, or file"
        }

        if profile.canvasCourseName != "not connected",
           profile.canvasPriority == "no synced Canvas exam, quiz, or assignment" {
            return "Use the selected Canvas course identity while keeping deadlines unsynced"
        }

        if profile.studyFocus == "exam prep" {
            return "Turn the current source into an exam-ready mental model"
        }

        if profile.studyFocus == "coursework support" {
            return "Help with coursework while avoiding submission-ready answers"
        }

        return "Explain the current course material from local sources"
    }

    private static func sequence(for profile: LearnerProfile, opusPlan: LearnerOpusPlan) -> String {
        var steps = ["start from the visible screen or best course source"]

        if profile.answerLength == "step-by-step" {
            steps.append("walk through the concept in guided steps")
        } else {
            steps.append("answer directly in a short pass")
        }

        if profile.preferredStyle == "visual and diagram-first" {
            steps.append("add one highlight or whiteboard sketch when it clarifies")
        } else if profile.preferredStyle == "formal derivation" {
            steps.append("show the assumption before the equation")
        } else if profile.preferredStyle == "conceptual intuition" {
            steps.append("name the big idea before details")
        }

        if profile.supportPreference == "mistake-checking" {
            steps.append("call out likely mistakes before revealing the next step")
        }

        if opusPlan.canvasPolicy.contains("prioritize") {
            steps.append("tie the concept to the Canvas priority only when relevant")
        }

        return steps.joined(separator: " -> ")
    }

    private static func sourceStrategy(for profile: LearnerProfile) -> String {
        if hasSyncedCanvasResources(profile) {
            return "route vague questions through the Canvas module/page/file map, then cite the matching local or Canvas source"
        }

        if profile.canvasPriority.contains("choose") {
            return "use discovered Canvas courses only to guide setup; do not infer due dates until a course is selected"
        }

        if profile.canvasCourseName != "not connected" {
            return "use local course files first; Canvas identifies the course but the material map is not synced yet"
        }

        return "use local course folder sources and visible screen content first"
    }

    private static func checkpoint(for profile: LearnerProfile) -> String {
        if hasActiveGradedWork(profile) {
            return "end with one concept check tied to the upcoming graded item"
        }

        if profile.studyFocus == "coursework support" {
            return "end with one concept check tied to the homework task"
        }

        if profile.quizFrequency == "frequent" {
            return "offer one quick checkpoint after the explanation"
        }

        if profile.quizFrequency == "low" {
            return "avoid unsolicited quizzing; offer an example instead"
        }

        return "ask a checkpoint only if the student seems to be preparing for graded work"
    }

    private static func activePriorityTitle(from text: String) -> String? {
        let prefixes = ["Quiz: ", "Exam: ", "Assignment: "]
        guard let prefix = prefixes.first(where: { text.hasPrefix($0) }) else { return nil }
        let remainder = String(text.dropFirst(prefix.count))
        let title = remainder.split(separator: "(").first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let title, !title.isEmpty else { return nil }
        return title
    }

    private static func activePriorityTitle(fromFocus focus: String) -> String? {
        let prefix = "Connect the visible material to "
        let suffix = " without solving graded work"
        guard focus.hasPrefix(prefix), focus.hasSuffix(suffix) else { return nil }
        let title = focus
            .dropFirst(prefix.count)
            .dropLast(suffix.count)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }

    private static func hasActiveGradedWork(_ profile: LearnerProfile) -> Bool {
        let priority = profile.canvasPriority.lowercased()
        let load = profile.canvasCourseLoadSignal.lowercased()
        return priority.contains("assignment")
            || priority.contains("quiz")
            || priority.contains("exam")
            || load.contains("graded item")
    }

    private static func hasSyncedCanvasResources(_ profile: LearnerProfile) -> Bool {
        profile.canvasResourceSignal.lowercased().contains("canvas:")
    }
}

private struct LearnerPreferenceSignal {
    let preferredStyle: String?
    let answerLength: String?
    let quizFrequency: String?
    let analogyPreference: String?
    let studyFocus: String?
    let supportPreference: String?
    let summary: String

    init?(transcript: String) {
        let normalizedTranscript = Self.normalized(transcript)

        let preferredStyle = Self.preferredStyle(from: normalizedTranscript)
        let answerLength = Self.answerLength(from: normalizedTranscript)
        let quizFrequency = Self.quizFrequency(from: normalizedTranscript)
        let analogyPreference = Self.analogyPreference(from: normalizedTranscript)
        let studyFocus = Self.studyFocus(from: normalizedTranscript)
        let supportPreference = Self.supportPreference(from: normalizedTranscript)

        let summaryParts = [
            preferredStyle.map { "style: \($0)" },
            answerLength.map { "length: \($0)" },
            quizFrequency.map { "quizzing: \($0)" },
            analogyPreference.map { "analogies: \($0)" },
            studyFocus.map { "focus: \($0)" },
            supportPreference.map { "support: \($0)" }
        ].compactMap { $0 }

        guard !summaryParts.isEmpty else { return nil }

        self.preferredStyle = preferredStyle
        self.answerLength = answerLength
        self.quizFrequency = quizFrequency
        self.analogyPreference = analogyPreference
        self.studyFocus = studyFocus
        self.supportPreference = supportPreference
        summary = summaryParts.joined(separator: ", ")
    }

    private static func preferredStyle(from text: String) -> String? {
        if containsAny(["show the math", "derive", "derivation", "proof", "formal"], in: text) {
            return "formal derivation"
        }
        if containsAny(["visual", "diagram", "draw", "whiteboard", "show the flow", "make it visual", "circle", "highlight"], in: text) {
            return "visual and diagram-first"
        }
        if containsAny(["intuition", "big picture", "why does this matter", "conceptual"], in: text) {
            return "conceptual intuition"
        }
        return nil
    }

    private static func answerLength(from text: String) -> String? {
        if containsAny(["step by step", "slow down", "walk me through", "from scratch", "more detail", "explain every"], in: text) {
            return "step-by-step"
        }
        if containsAny(["be concise", "keep it concise", "make it concise", "brief", "quick", "short answer", "shorter", "one sentence", "tl dr", "tldr"], in: text) {
            return "concise"
        }
        return nil
    }

    private static func quizFrequency(from text: String) -> String? {
        if containsAny(["do not quiz", "dont quiz", "don't quiz", "stop quizzing", "no quiz"], in: text) {
            return "low"
        }
        if containsAny(["quiz me", "test me", "more quizzes", "practice problem", "practice questions", "ask me questions"], in: text) {
            return "frequent"
        }
        return nil
    }

    private static func analogyPreference(from text: String) -> String? {
        if containsAny(["no analogies", "no analogy", "dont use analogies", "don't use analogies", "dont give me analogies", "don't give me analogies", "stop giving me analogies", "skip analogies", "without analogies"], in: text) {
            return "avoid analogies"
        }
        if containsAny(["use analogies", "use an analogy", "give me an analogy", "metaphor", "real world example", "real-world example"], in: text) {
            return "use analogies"
        }
        return nil
    }

    private static func studyFocus(from text: String) -> String? {
        if containsAny(["exam", "midterm", "final", "test coming", "study guide", "exam prep", "prepare for the test"], in: text) {
            return "exam prep"
        }
        if containsAny(["homework", "assignment", "problem set", "pset", "graded", "rubric"], in: text) {
            return "coursework support"
        }
        if containsAny(["lecture", "slide", "reading", "chapter", "notes", "what is going on here"], in: text) {
            return "lecture comprehension"
        }
        return nil
    }

    private static func supportPreference(from text: String) -> String? {
        if containsAny(["i am confused", "i'm confused", "lost", "stuck", "i dont get", "i don't get", "doesn't make sense", "doesnt make sense"], in: text) {
            return "needs prerequisite refresh"
        }
        if containsAny(["example", "worked example", "show an example", "give me an example", "walk through an example"], in: text) {
            return "examples-first"
        }
        if containsAny(["check my work", "what did i do wrong", "debug my solution", "find my mistake"], in: text) {
            return "mistake-checking"
        }
        return nil
    }

    private static func normalized(_ text: String) -> String {
        text
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "-", with: " ")
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
    }

    private static func containsAny(_ candidates: [String], in text: String) -> Bool {
        candidates.contains { candidate in
            text.contains(candidate)
        }
    }
}
