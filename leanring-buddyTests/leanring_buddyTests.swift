//
//  leanring_buddyTests.swift
//  leanring-buddyTests
//
//  Created by thorfinn on 3/2/26.
//

import CoreGraphics
import Foundation
import AppKit
import PDFKit
import Testing
@testable import Clicky

@MainActor
struct leanring_buddyTests {

    @Test func firstPermissionRequestUsesSystemPromptOnly() async throws {
        let presentationDestination = WindowPositionManager.permissionRequestPresentationDestination(
            hasPermissionNow: false,
            hasAttemptedSystemPrompt: false
        )

        #expect(presentationDestination == .systemPrompt)
    }

    @Test func repeatedPermissionRequestOpensSystemSettings() async throws {
        let presentationDestination = WindowPositionManager.permissionRequestPresentationDestination(
            hasPermissionNow: false,
            hasAttemptedSystemPrompt: true
        )

        #expect(presentationDestination == .systemSettings)
    }

    @Test func knownGrantedScreenRecordingPermissionSkipsTheGate() async throws {
        let shouldTreatPermissionAsGranted = WindowPositionManager.shouldTreatScreenRecordingPermissionAsGrantedForSessionLaunch(
            hasScreenRecordingPermissionNow: false,
            hasPreviouslyConfirmedScreenRecordingPermission: true
        )

        #expect(shouldTreatPermissionAsGranted)
    }

    @Test func screenRecordingResolutionUsesCurrentPreflightState() async throws {
        #expect(!WindowPositionManager.resolvedScreenRecordingPermission(
            hasScreenRecordingPermissionNow: false,
            wasGrantedEarlierInCurrentSession: true,
            hasPreviouslyConfirmedScreenRecordingPermission: false
        ))
        #expect(WindowPositionManager.resolvedScreenRecordingPermission(
            hasScreenRecordingPermissionNow: true,
            wasGrantedEarlierInCurrentSession: false,
            hasPreviouslyConfirmedScreenRecordingPermission: false
        ))
        #expect(!WindowPositionManager.resolvedScreenRecordingPermission(
            hasScreenRecordingPermissionNow: false,
            wasGrantedEarlierInCurrentSession: false,
            hasPreviouslyConfirmedScreenRecordingPermission: false
        ))
    }

    @Test func accessibilityResolutionUsesCurrentTrustedState() async throws {
        #expect(!WindowPositionManager.resolvedAccessibilityPermission(
            hasAccessibilityPermissionNow: false,
            wasGrantedEarlierInCurrentSession: true
        ))
        #expect(WindowPositionManager.resolvedAccessibilityPermission(
            hasAccessibilityPermissionNow: true,
            wasGrantedEarlierInCurrentSession: false
        ))
        #expect(!WindowPositionManager.resolvedAccessibilityPermission(
            hasAccessibilityPermissionNow: false,
            wasGrantedEarlierInCurrentSession: false
        ))
    }

    @Test func accessibilityPermissionDoesNotUseSyntheticRelaunchGate() async throws {
        #expect(!WindowPositionManager.permissionNeedsRelaunch(
            hasPermissionNow: false,
            pendingRelaunchLaunchID: "launch-a",
            currentLaunchID: "launch-a"
        ))
        #expect(!WindowPositionManager.permissionNeedsRelaunch(
            hasPermissionNow: true,
            pendingRelaunchLaunchID: "launch-a",
            currentLaunchID: "launch-a"
        ))
        #expect(!WindowPositionManager.permissionNeedsRelaunch(
            hasPermissionNow: false,
            pendingRelaunchLaunchID: "launch-a",
            currentLaunchID: "launch-b"
        ))
    }

    @Test func screenRecordingPermissionDoesNotUseSyntheticRelaunchGate() async throws {
        #expect(!WindowPositionManager.screenRecordingPermissionNeedsRelaunch(
            hasPermissionNow: false,
            pendingRelaunchLaunchID: "launch-a",
            currentLaunchID: "launch-a"
        ))
        #expect(!WindowPositionManager.screenRecordingPermissionNeedsRelaunch(
            hasPermissionNow: true,
            pendingRelaunchLaunchID: "launch-a",
            currentLaunchID: "launch-a"
        ))
        #expect(!WindowPositionManager.screenRecordingPermissionNeedsRelaunch(
            hasPermissionNow: false,
            pendingRelaunchLaunchID: "launch-a",
            currentLaunchID: "launch-b"
        ))
    }

    @Test func courseWorkspaceOnboardingAcceptsIndexedWorkspaceIdentity() async throws {
        #expect(CompanionManager.isCourseWorkspaceOnboardingComplete(
            hasActiveWorkspace: true,
            hasConfirmedCourseName: true,
            indexedDocumentCount: 1,
            hasLearnerOnboardingProfile: true,
            hasReviewedCanvasOnboarding: true
        ))
        #expect(CompanionManager.isCourseWorkspaceOnboardingComplete(
            hasActiveWorkspace: true,
            hasConfirmedCourseName: false,
            indexedDocumentCount: 1,
            hasLearnerOnboardingProfile: true,
            hasReviewedCanvasOnboarding: true
        ))
        #expect(!CompanionManager.isCourseWorkspaceOnboardingComplete(
            hasActiveWorkspace: true,
            hasConfirmedCourseName: true,
            indexedDocumentCount: 0,
            hasLearnerOnboardingProfile: true,
            hasReviewedCanvasOnboarding: true
        ))
        #expect(!CompanionManager.isCourseWorkspaceOnboardingComplete(
            hasActiveWorkspace: true,
            hasConfirmedCourseName: true,
            indexedDocumentCount: 1,
            hasLearnerOnboardingProfile: false,
            hasReviewedCanvasOnboarding: true
        ))
        #expect(!CompanionManager.isCourseWorkspaceOnboardingComplete(
            hasActiveWorkspace: true,
            hasConfirmedCourseName: true,
            indexedDocumentCount: 1,
            hasLearnerOnboardingProfile: true,
            hasReviewedCanvasOnboarding: false
        ))
    }

    @Test func launchCourseFolderArgumentParsesDemoCoursePath() async throws {
        let courseURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-demo-launch-course-\(UUID().uuidString)", isDirectory: true)
            .standardizedFileURL
        let parsedSpacedURL = try #require(CompanionAppDelegate.courseFolderURLFromLaunchArguments([
            "Clicky",
            "--course-folder",
            courseURL.path
        ]))
        let parsedEqualsURL = try #require(CompanionAppDelegate.courseFolderURLFromLaunchArguments([
            "Clicky",
            "--clicky-course-folder=\(courseURL.path)"
        ]))

        #expect(parsedSpacedURL.path == courseURL.path)
        #expect(parsedEqualsURL.path == courseURL.path)
        #expect(CompanionAppDelegate.courseFolderURLFromLaunchArguments(["Clicky"]) == nil)
    }

    @Test func courseIngestionStateUsesStudentFriendlyLabels() async throws {
        #expect(CourseWorkspaceIngestionState.added.displayText == "Added")
        #expect(CourseWorkspaceIngestionState.textReady.displayText == "Searchable")
        #expect(CourseWorkspaceIngestionState.previewReady.displayText == "Searchable")
        #expect(CourseWorkspaceIngestionState.linked.displayText == "Linking")
        #expect(CourseWorkspaceIngestionState.complete.displayText == "Ready")
    }

    @Test func courseIngestionStateDecodesLegacyFriendlyValues() async throws {
        let decoder = JSONDecoder()

        let searchableState = try decoder.decode(CourseWorkspaceIngestionState.self, from: Data(#""searchable""#.utf8))
        let linkingState = try decoder.decode(CourseWorkspaceIngestionState.self, from: Data(#""linking""#.utf8))
        let readyState = try decoder.decode(CourseWorkspaceIngestionState.self, from: Data(#""ready""#.utf8))

        #expect(searchableState == .textReady)
        #expect(linkingState == .linked)
        #expect(readyState == .complete)
    }

    @Test func batchImportStatusDoesNotOverclaimSavedReferencesAsSearchable() async throws {
        let searchableRecord = courseMaterialRecord(
            id: "lecture",
            fileName: "lecture-9.pdf",
            tags: ["course", "source"]
        )
        let savedReference = courseMaterialRecord(
            id: "diagram",
            fileName: "diagram.heic",
            tags: ["course", "source", "reference", "unsupported"]
        )

        let message = CourseWorkspaceStore.batchImportStatusMessage(
            addedRecords: [searchableRecord, savedReference],
            updatedRecords: [],
            folderName: "dropped files"
        )

        #expect(message == "Added 2 files from dropped files. 1 searchable now; 1 saved as a reference.")
    }

    @Test func batchImportStatusMarksReferenceOnlyBatchesAsNotSearchableYet() async throws {
        let firstReference = courseMaterialRecord(
            id: "photo",
            fileName: "whiteboard-photo.heic",
            tags: ["course", "source", "reference", "unsupported"]
        )
        let secondReference = courseMaterialRecord(
            id: "archive",
            fileName: "old-notes.zip",
            tags: ["course", "source", "reference", "unsupported"]
        )

        let message = CourseWorkspaceStore.batchImportStatusMessage(
            addedRecords: [firstReference, secondReference],
            updatedRecords: [],
            folderName: "saved references"
        )

        #expect(message == "Saved 2 references from saved references. I cannot search inside them yet.")
    }

    @Test func droppingFolderWithActiveCourseAsksAddFilesOrUseAsCourse() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-active-folder-drop-test-\(UUID().uuidString)", isDirectory: true)
        let activeCourseURL = rootURL.appendingPathComponent("CS 229", isDirectory: true)
        let droppedFolderURL = rootURL.appendingPathComponent("Lecture Pack", isDirectory: true)
        try FileManager.default.createDirectory(at: activeCourseURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: droppedFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try """
        Chain rule review.
        Backpropagation multiplies local derivatives.
        """.write(
            to: droppedFolderURL.appendingPathComponent("lecture-7.md"),
            atomically: true,
            encoding: .utf8
        )

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: activeCourseURL)

        store.handleDroppedURL(droppedFolderURL)

        let decision = try #require(store.pendingDropDecision)
        #expect(decision.title == "Add this folder to CS 229?")
        #expect(decision.message.contains("Import 1 readable file from Lecture Pack"))
        #expect(decision.primaryTitle == "Add Files")
        #expect(decision.secondaryTitle == "Use as Course")
        #expect(store.latestStatusMessage == "Choose whether to add these files or switch courses.")

        store.acceptPendingDropPrimaryAction()

        #expect(store.pendingDropDecision == nil)
        #expect(store.activeWorkspace?.rootFolderURL.standardizedFileURL.path == activeCourseURL.standardizedFileURL.path)
        #expect(store.recentMaterialRecords.contains { $0.fileName == "lecture-7.md" })
        #expect(store.latestStatusMessage.contains("Added 1 file from Lecture Pack"))
    }

    @Test func acceptingUseAsCourseForDroppedFolderSwitchesWorkspace() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-active-folder-switch-test-\(UUID().uuidString)", isDirectory: true)
        let activeCourseURL = rootURL.appendingPathComponent("CS 229", isDirectory: true)
        let droppedFolderURL = rootURL.appendingPathComponent("Math 51", isDirectory: true)
        try FileManager.default.createDirectory(at: activeCourseURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: droppedFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try "Linear algebra notes.".write(
            to: droppedFolderURL.appendingPathComponent("matrix-notes.md"),
            atomically: true,
            encoding: .utf8
        )

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: activeCourseURL)
        store.handleDroppedURL(droppedFolderURL)

        let decision = try #require(store.pendingDropDecision)
        #expect(decision.secondaryTitle == "Use as Course")

        store.acceptPendingDropSecondaryAction()

        #expect(store.pendingDropDecision == nil)
        #expect(store.activeWorkspace?.rootFolderURL.standardizedFileURL.path == droppedFolderURL.standardizedFileURL.path)
        #expect(store.activeWorkspace?.displayName == "Math 51")
        #expect(store.recentMaterialRecords.contains { $0.fileName == "matrix-notes.md" })
    }

    @Test func learnerPreferenceUpdateAppliesToCurrentGroundingPrompt() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-profile-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let context = store.courseGroundingContext(
            for: "explain this visually and quiz me after each idea",
            activeScreenContext: nil
        )

        #expect(context?.promptText.contains("Just learned from this request: style: visual and diagram-first, quizzing: frequent") == true)
        #expect(context?.promptText.contains("If the learner profile just changed, follow it immediately in this answer") == true)
        #expect(store.learnerProfileSummary.contains("visual and diagram-first"))
        #expect(store.learnerProfileSummary.contains("quizzing frequent"))
    }

    @Test func learnerPreferenceUpdatePersistsConciseNoAnalogiesAndSurfacesDockStatus() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-profile-analogy-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let context = store.courseGroundingContext(
            for: "don't give me analogies and keep it concise",
            activeScreenContext: nil
        )

        let workspaceFolderURL = courseFolderURL.appendingPathComponent(".clicky-course", isDirectory: true)
        let learnerURL = workspaceFolderURL.appendingPathComponent("learner.md")
        let learnerText = try String(contentsOf: learnerURL, encoding: .utf8)

        #expect(context?.promptText.contains("Just learned from this request: length: concise, analogies: avoid analogies") == true)
        #expect(context?.promptText.contains("If the learner profile just changed, follow it immediately in this answer") == true)
        #expect(learnerText.contains("answer_length: \"concise\""))
        #expect(learnerText.contains("analogy_preference: \"avoid analogies\""))
        #expect(learnerText.contains("last_preference_signal: \"length: concise, analogies: avoid analogies\""))
        #expect(store.latestStatusMessage == "Learner profile updated: length: concise, analogies: avoid analogies.")
        #expect(store.commandDockStatusLine == "Learner memory updated")
    }

    @Test func learnerPreferenceUpdateReplansTutorModeFromNaturalLanguage() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-profile-replan-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let context = store.courseGroundingContext(
            for: "make it visual, go step by step, quiz me, and when I am on homework check my work for mistakes with no analogies",
            activeScreenContext: nil
        )

        let learnerURL = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("learner.md")
        let learnerText = try String(contentsOf: learnerURL, encoding: .utf8)

        #expect(context?.promptText.contains("Just learned from this request: style: visual and diagram-first, length: step-by-step, quizzing: frequent, analogies: avoid analogies, focus: coursework support, support: mistake-checking") == true)
        #expect(learnerText.contains("learner_mode: \"Mistake-check coach\""))
        #expect(learnerText.contains("preferred_style: \"visual and diagram-first\""))
        #expect(learnerText.contains("answer_length: \"step-by-step\""))
        #expect(learnerText.contains("quiz_frequency: \"frequent\""))
        #expect(learnerText.contains("analogy_preference: \"avoid analogies\""))
        #expect(learnerText.contains("study_focus: \"coursework support\""))
        #expect(learnerText.contains("support_preference: \"mistake-checking\""))
        #expect(learnerText.contains("opus_execution_focus: \"Help with coursework while avoiding submission-ready answers\""))
        #expect(learnerText.contains("call out likely mistakes before revealing the next step"))
        #expect(learnerText.contains("opus_execution_checkpoint: \"end with one concept check tied to the homework task\""))
        #expect(store.learnerPlanStatusText == "Plan: coursework coach")
        #expect(store.commandDockStatusLine == "Learner memory updated")
    }

    @Test func notchLearnerOnboardingCanExplicitlySkipAnalogies() async throws {
        let selection = CourseLearnerOnboardingSelection.notchSelection(
            styleChoice: "Visual",
            paceChoice: "Guided",
            focusChoice: "Lecture",
            supportChoice: "Examples",
            checkInChoice: "Check",
            analogyChoice: "Skip",
            previewText: "diagrams, guided steps, lecture, examples, no analogies",
            recommendation: .visualDefault
        )

        #expect(selection.preferredStyle == "visual and diagram-first")
        #expect(selection.answerLength == "step-by-step")
        #expect(selection.quizFrequency == "frequent")
        #expect(selection.analogyPreference == "avoid analogies")
        #expect(selection.studyFocus == "lecture comprehension")
        #expect(selection.supportPreference == "examples-first")
        #expect(selection.onboardingCue.contains("no analogies"))
    }

    @Test func notchLearnerOnboardingAnalogyChoiceWinsOverFormalStyle() async throws {
        let selection = CourseLearnerOnboardingSelection.notchSelection(
            styleChoice: "Formal",
            paceChoice: "Concise",
            focusChoice: "Exam",
            supportChoice: "Prereqs",
            checkInChoice: "Chill",
            analogyChoice: "Use",
            previewText: "derivations, quick answers, exam, prereqs",
            recommendation: .visualDefault
        )

        #expect(selection.preferredStyle == "formal derivation")
        #expect(selection.answerLength == "concise")
        #expect(selection.quizFrequency == "low")
        #expect(selection.analogyPreference == "use analogies")
        #expect(selection.studyFocus == "exam prep")
        #expect(selection.supportPreference == "needs prerequisite refresh")
    }

    @Test func learnerOnboardingWritesLearnerMarkdownAndPromptUsesIt() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-learner-onboarding-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)
        store.applyLearnerOnboardingSelection(CourseLearnerOnboardingSelection(
            preferredStyle: "visual and diagram-first",
            answerLength: "step-by-step",
            quizFrequency: "frequent",
            analogyPreference: "use analogies",
            studyFocus: "exam prep",
            supportPreference: "examples-first",
            onboardingPath: "notch quick setup",
            onboardingCue: "diagrams, guided steps, exam, examples"
        ))

        let workspaceFolderURL = courseFolderURL.appendingPathComponent(".clicky-course", isDirectory: true)
        let learnerURL = workspaceFolderURL.appendingPathComponent("learner.md")
        let legacyURL = workspaceFolderURL.appendingPathComponent("learner-profile.md")
        let learnerText = try String(contentsOf: learnerURL, encoding: .utf8)

        #expect(FileManager.default.fileExists(atPath: legacyURL.path))
        #expect(store.hasLearnerOnboardingProfile)
        #expect(learnerText.contains("onboarding_completed: true"))
        #expect(learnerText.contains("planning_model: \"claude-opus\""))
        #expect(learnerText.contains("onboarding_path: \"notch quick setup\""))
        #expect(learnerText.contains("onboarding_cue: \"diagrams, guided steps, exam, examples\""))
        #expect(learnerText.contains("learner_mode: \"Diagram exam coach\""))
        #expect(learnerText.contains("learner_mode_summary: \"visual and diagram-first, guided steps, frequent checkpoints, examples-first, focused on exam prep\""))
        #expect(learnerText.contains("learner_mode_reason: \"onboarding: visual and diagram-first; pace: step-by-step; focus: exam prep; support: examples-first; Canvas: not connected\""))
        #expect(learnerText.contains("live_tutor_contract: \"walk in small steps; draw or highlight when the screen has a useful target; use one concrete course example; end with one checkpoint\""))
        #expect(learnerText.contains("opus_execution_focus: \"Turn the current source into an exam-ready mental model\""))
        #expect(learnerText.contains("opus_execution_sequence: \"start from the visible screen or best course source -> walk through the concept in guided steps -> add one highlight or whiteboard sketch when it clarifies\""))
        #expect(learnerText.contains("opus_execution_source_strategy: \"use local course folder sources and visible screen content first\""))
        #expect(learnerText.contains("opus_execution_checkpoint: \"offer one quick checkpoint after the explanation\""))
        #expect(learnerText.contains("## Learner Mode"))
        #expect(learnerText.contains("## How Clicky Will Teach"))
        #expect(learnerText.contains("## Opus Learning Plan"))
        #expect(learnerText.contains("## Current Opus Plan"))
        #expect(learnerText.contains("## Current Opus Execution Plan"))
        #expect(learnerText.contains("- Mode: Diagram exam coach"))
        #expect(learnerText.contains("- Live tutor contract: walk in small steps; draw or highlight when the screen has a useful target; use one concrete course example; end with one checkpoint"))
        #expect(learnerText.contains("- Start from: Turn the current source into an exam-ready mental model"))
        #expect(learnerText.contains("- Sources: use local course folder sources and visible screen content first"))
        #expect(learnerText.contains("- Visuals and checks: prefer one small highlight, path, or whiteboard when the screen has a useful target; offer one quick checkpoint after the explanation"))
        #expect(learnerText.contains("- Retune anytime: say \"make it more visual\", \"go step by step\", \"quiz me\", or \"no analogies\"."))
        #expect(learnerText.contains("- Focus: Turn the current source into an exam-ready mental model"))
        #expect(learnerText.contains("opus_visual_policy: \"prefer one small highlight, path, or whiteboard when the screen has a useful target\""))
        #expect(learnerText.contains("- Teaching move: anchor on the visible slide, use a small diagram or screen mark when it clarifies"))
        #expect(learnerText.contains("- Checkpoint cadence: offer one quick checkpoint after explanations, especially before exams or quizzes"))
        #expect(learnerText.contains("Study focus: exam prep"))
        #expect(learnerText.contains("Support: examples-first"))
        #expect(learnerText.contains("Onboarding cue: diagrams, guided steps, exam, examples"))

        let context = store.courseGroundingContext(
            for: "help me prepare for the exam from this slide",
            activeScreenContext: nil
        )

        #expect(context?.promptText.contains("Opus Learning Plan") == true)
        #expect(context?.promptText.contains("Learner Mode") == true)
        #expect(context?.promptText.contains("How Clicky Will Teach") == true)
        #expect(context?.promptText.contains("Current Opus Plan") == true)
        #expect(context?.promptText.contains("Current Opus Execution Plan") == true)
        #expect(context?.promptText.contains("Live tutor contract: walk in small steps") == true)
        #expect(context?.promptText.contains("Retune anytime: say") == true)
        #expect(context?.promptText.contains("Focus: Turn the current source into an exam-ready mental model") == true)
        #expect(context?.promptText.contains("Checkpoint cadence: offer one quick checkpoint") == true)
        #expect(context?.promptText.contains("Before answering, silently execute the Current Opus Execution Plan from learner.md") == true)
        #expect(context?.promptText.contains("Grade signal: grades not synced yet") == true)
        #expect(store.learnerProfileSummary.contains("Diagram exam coach"))
        #expect(store.learnerProfileSummary.contains("visual and diagram-first"))
        #expect(store.learnerProfileSummary.contains("exam prep"))
        #expect(store.learnerProfileSummary.contains("examples-first"))
        #expect(store.learnerOnboardingHandoffSummary == "Diagram exam coach · visual and diagram-first · step-by-step · quizzing frequent")
        #expect(store.commandDockStatusLine == "Learner memory updated")
        #expect(store.commandDockLearnerHandoffLine == "Learns: Diagram exam coach")
        #expect(store.commandDockLearnerPlanLine == "Plan: guided support")
    }

    @Test func currentLearnerOnboardingSelectionRoundTripsSavedProfile() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-learner-retune-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)
        store.applyLearnerOnboardingSelection(CourseLearnerOnboardingSelection(
            preferredStyle: "formal derivation",
            answerLength: "concise",
            quizFrequency: "low",
            analogyPreference: "avoid analogies",
            studyFocus: "coursework support",
            supportPreference: "mistake-checking",
            onboardingPath: "course shelf tune",
            onboardingCue: "derivations, quick answers, coursework, mistakes, no analogies"
        ))

        let selection = store.currentLearnerOnboardingSelection()
        #expect(selection.preferredStyle == "formal derivation")
        #expect(selection.answerLength == "concise")
        #expect(selection.quizFrequency == "low")
        #expect(selection.analogyPreference == "avoid analogies")
        #expect(selection.studyFocus == "coursework support")
        #expect(selection.supportPreference == "mistake-checking")
        #expect(selection.onboardingPath == "course shelf tune")
        #expect(selection.onboardingCue == "derivations, quick answers, coursework, mistakes, no analogies")
        #expect(store.learnerProfileSummary.contains("Mistake-check coach"))
        #expect(store.learnerPlanStatusText == "Plan: coursework coach")
        #expect(store.commandDockStatusLine == "Learner memory saved")
        #expect(store.commandDockLearnerHandoffLine == "Learns: Mistake-check coach")
        #expect(store.commandDockLearnerPlanLine == "Plan: coursework coach")

        let learnerText = try String(
            contentsOf: courseFolderURL
                .appendingPathComponent(".clicky-course", isDirectory: true)
                .appendingPathComponent("learner.md"),
            encoding: .utf8
        )
        #expect(learnerText.contains("preferred_style: \"formal derivation\""))
        #expect(learnerText.contains("answer_length: \"concise\""))
        #expect(learnerText.contains("analogy_preference: \"avoid analogies\""))
    }

    @Test func learnerOnboardingRecommendationUsesCanvasPriorityAndGradeSignals() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let examContext = CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: "https://canvas.example",
                courseID: "42",
                courseName: "CS 229",
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: [
                CanvasUpcomingItem(
                    id: "midterm",
                    title: "Midterm",
                    kind: .exam,
                    dueAt: now.addingTimeInterval(48 * 3600),
                    pointsPossible: 100,
                    htmlURLString: nil,
                    lockedForUser: false,
                    sourceResource: nil
                )
            ],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: CanvasGradeSignal(
                state: .available,
                currentGrade: "C",
                currentScore: 72,
                finalGrade: nil,
                finalScore: nil,
                htmlURLString: nil,
                message: nil,
                updatedAt: now
            ),
            onboardingChoice: .setupOpened,
            discoveredCourses: nil,
            resources: nil
        )

        let examRecommendation = CourseLearnerOnboardingSelection.recommended(
            for: examContext,
            now: now
        )
        #expect(examRecommendation.studyFocus == "exam prep")
        #expect(examRecommendation.answerLength == "step-by-step")
        #expect(examRecommendation.quizFrequency == "frequent")
        #expect(examRecommendation.supportPreference == "needs prerequisite refresh")
        #expect(examRecommendation.onboardingPath == "notch quick setup with Canvas signals")
        #expect(examRecommendation.onboardingCue.contains("upcoming exam: Midterm"))
        #expect(examRecommendation.onboardingCue.contains("extra step-by-step support"))
        #expect(examRecommendation.modePreviewTitle == "Diagram exam coach")
        #expect(examRecommendation.modePreviewContractText.contains("exam prep"))
        #expect(examRecommendation.recommendationReasonText.contains("upcoming exam: Midterm"))

        var homeworkContext = examContext
        homeworkContext.upcomingItems = [
            CanvasUpcomingItem(
                id: "hw4",
                title: "Homework 4",
                kind: .assignment,
                dueAt: now.addingTimeInterval(36 * 3600),
                pointsPossible: 10,
                htmlURLString: nil,
                lockedForUser: false,
                sourceResource: nil
            )
        ]
        homeworkContext.gradeSignal = CanvasGradeSignal(
            state: .available,
            currentGrade: "B",
            currentScore: 84,
            finalGrade: nil,
            finalScore: nil,
            htmlURLString: nil,
            message: nil,
            updatedAt: now
        )

        let homeworkRecommendation = CourseLearnerOnboardingSelection.recommended(
            for: homeworkContext,
            now: now
        )
        #expect(homeworkRecommendation.studyFocus == "coursework support")
        #expect(homeworkRecommendation.supportPreference == "mistake-checking")
        #expect(homeworkRecommendation.answerLength == "step-by-step")
        #expect(homeworkRecommendation.quizFrequency == "frequent")
        #expect(homeworkRecommendation.onboardingCue.contains("next assignment: Homework 4"))
        #expect(homeworkRecommendation.onboardingCue.contains("guided grade support"))
        #expect(homeworkRecommendation.modePreviewTitle == "Mistake-check coach")
        #expect(homeworkRecommendation.modePreviewContractText.contains("mistake checks"))
        #expect(homeworkRecommendation.recommendationReasonText.contains("next assignment: Homework 4"))

        let metadata = CourseLearnerOnboardingSelection.notchOnboardingMetadata(
            previewText: "diagrams, guided steps, coursework, mistakes",
            recommendation: homeworkRecommendation
        )
        #expect(metadata.path == "notch quick setup with Canvas signals")
        #expect(metadata.cue.contains("diagrams, guided steps, coursework, mistakes"))
        #expect(metadata.cue.contains("next assignment: Homework 4"))
        #expect(metadata.cue.contains("guided grade support"))
    }

    @Test func canvasContextRefreshAddsCanvasSignalsToLearnerMarkdown() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-learner-canvas-test-\(UUID().uuidString)", isDirectory: true)
        let workspaceFolderURL = courseFolderURL.appendingPathComponent(".clicky-course", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let workspace = CourseWorkspace(
            id: "cs229",
            displayName: "CS 229",
            rootFolderPath: courseFolderURL.path,
            workspaceFolderPath: workspaceFolderURL.path,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            indexedDocumentCount: 0,
            ingestionState: .complete
        )
        let learnerStore = CourseLearnerProfileStore()
        _ = try learnerStore.ensureProfileExists(workspace: workspace)
        _ = try learnerStore.applyOnboardingSelection(
            .visualDefault,
            workspace: workspace,
            canvasContext: nil
        )

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let canvasContext = CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: "https://canvas.example",
                courseID: "42",
                courseName: "CS 229 Machine Learning",
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: [
                CanvasUpcomingItem(
                    id: "quiz-3",
                    title: "Quiz 3",
                    kind: .quiz,
                    dueAt: now.addingTimeInterval(24 * 3600),
                    pointsPossible: 10,
                    htmlURLString: "https://canvas.example/courses/42/quizzes/3",
                    lockedForUser: false,
                    sourceResource: nil
                )
            ],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: CanvasGradeSignal(
                state: .available,
                currentGrade: "A",
                currentScore: 94.2,
                finalGrade: nil,
                finalScore: nil,
                htmlURLString: "https://canvas.example/courses/42/grades",
                message: nil,
                updatedAt: now
            ),
            resources: [
                CanvasCourseResource(
                    id: "module-9",
                    title: "Week 9 Backprop",
                    kind: .module,
                    htmlURLString: nil,
                    parentTitle: "active",
                    mimeType: nil,
                    sizeBytes: nil,
                    lockedForUser: false,
                    updatedAt: nil,
                    sourceResource: "canvas/modules/module-9"
                ),
                CanvasCourseResource(
                    id: "page-gradient",
                    title: "Gradient notes",
                    kind: .page,
                    htmlURLString: "https://canvas.example/courses/42/pages/gradient-notes",
                    parentTitle: "Week 9 Backprop",
                    mimeType: nil,
                    sizeBytes: nil,
                    lockedForUser: false,
                    updatedAt: nil,
                    sourceResource: "canvas/pages/gradient-notes"
                ),
                CanvasCourseResource(
                    id: "file-9",
                    title: "lecture9.pdf",
                    kind: .file,
                    htmlURLString: "https://canvas.example/courses/42/files/9",
                    parentTitle: "Week 9 Backprop",
                    mimeType: "application/pdf",
                    sizeBytes: 92_000,
                    lockedForUser: false,
                    updatedAt: nil,
                    sourceResource: "canvas/files/file-9"
                )
            ]
        )

        try learnerStore.refreshCanvasContext(workspace: workspace, canvasContext: canvasContext)

        let learnerText = try String(
            contentsOf: workspaceFolderURL.appendingPathComponent("learner.md"),
            encoding: .utf8
        )
        #expect(learnerText.contains("canvas_course_name: \"CS 229 Machine Learning\""))
        #expect(learnerText.contains("canvas_priority: \"Quiz: Quiz 3"))
        #expect(learnerText.contains("canvas_grade_signal: \"current A (94.2%)\""))
        #expect(learnerText.contains("canvas_course_load_signal: \"1 synced graded item\""))
        #expect(learnerText.contains("canvas_resource_signal: \"Canvas: 1 module · 1 page · 1 file; anchors: Week 9 Backprop, lecture9.pdf\""))
        #expect(learnerText.contains("learner_mode: \"Diagram guide\""))
        #expect(learnerText.contains("learner_mode_reason: \"onboarding: visual and diagram-first; pace: step-by-step; focus: lecture comprehension; support: examples-first; Canvas: Quiz: Quiz 3"))
        #expect(learnerText.contains("grades: current A (94.2%)\""))
        #expect(learnerText.contains("live_tutor_contract: \"walk in small steps; draw or highlight when the screen has a useful target; use one concrete course example; end with one checkpoint; connect relevant material to the next Canvas priority\""))
        #expect(learnerText.contains("opus_execution_focus: \"Connect the visible material to Quiz 3 without solving graded work\""))
        #expect(learnerText.contains("opus_execution_sequence: \"start from the visible screen or best course source -> walk through the concept in guided steps -> add one highlight or whiteboard sketch when it clarifies -> tie the concept to the Canvas priority only when relevant\""))
        #expect(learnerText.contains("opus_execution_source_strategy: \"route vague questions through the Canvas module/page/file map, then cite the matching local or Canvas source\""))
        #expect(learnerText.contains("opus_execution_checkpoint: \"end with one concept check tied to the upcoming graded item\""))
        #expect(learnerText.contains("opus_support_level: \"maintenance support: keep answers efficient and deepen only when asked\""))
        #expect(learnerText.contains("opus_canvas_policy: \"prioritize Quiz: Quiz 3"))
        #expect(learnerText.contains("opus_course_map_policy: \"use the Canvas module/page/file map to route vague screen questions to the nearest lecture, reading, or file before answering\""))
        #expect(learnerText.contains("- Focus: Connect the visible material to Quiz 3 without solving graded work"))
        #expect(learnerText.contains("- Source strategy: route vague questions through the Canvas module/page/file map, then cite the matching local or Canvas source"))
        #expect(learnerText.contains("- Course map policy: use the Canvas module/page/file map to route vague screen questions to the nearest lecture, reading, or file before answering"))
        #expect(learnerText.contains("- Resource signal: Canvas: 1 module · 1 page · 1 file; anchors: Week 9 Backprop, lecture9.pdf"))
        #expect(learnerText.contains("- Safety guardrail: for assignments, quizzes, and exams, coach the underlying ideas and do not produce a full submission-ready answer"))
        #expect(learnerStore.planStatusText(workspace: workspace) == "Plan: Quiz 3 prep")
    }

    @Test func groundingPromptRefreshesLearnerMarkdownFromLocalCanvasContext() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-prompt-local-canvas-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        try """
        # Lecture 2

        Sign distribution means distributing the negative across every term.
        """.write(
            to: courseFolderURL.appendingPathComponent("Lecture 2 - Sign Distribution.md"),
            atomically: true,
            encoding: .utf8
        )

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)
        store.applyLearnerOnboardingSelection(.visualDefault)

        let workspace = try #require(store.activeWorkspace)
        let learnerURL = workspace.workspaceFolderURL.appendingPathComponent("learner.md")
        let learnerTextBefore = try String(contentsOf: learnerURL, encoding: .utf8)
        #expect(learnerTextBefore.contains("canvas_course_name: \"not connected\""))

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let canvasContext = CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: "https://canvas.demo.local",
                courseID: "demo-cs101",
                courseName: "Clicky Demo Course",
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: [
                CanvasUpcomingItem(
                    id: "demo-hw4",
                    title: "Homework 4",
                    kind: .assignment,
                    dueAt: Date(timeIntervalSince1970: 1_900_000_000),
                    pointsPossible: 10,
                    htmlURLString: "https://canvas.demo.local/courses/demo-cs101/assignments/hw4",
                    lockedForUser: false,
                    sourceResource: "canvas/assignments/demo-hw4"
                )
            ],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: CanvasGradeSignal(
                state: .available,
                currentGrade: "B+",
                currentScore: 87,
                finalGrade: nil,
                finalScore: nil,
                htmlURLString: "https://canvas.demo.local/courses/demo-cs101/grades",
                message: nil,
                updatedAt: now
            ),
            onboardingChoice: .setupOpened,
            discoveredCourses: nil,
            resources: [
                CanvasCourseResource(
                    id: "lecture-2",
                    title: "Lecture 2 - Sign Distribution",
                    kind: .page,
                    htmlURLString: nil,
                    parentTitle: "Week 2",
                    mimeType: nil,
                    sizeBytes: nil,
                    lockedForUser: false,
                    updatedAt: now,
                    sourceResource: "canvas/pages/lecture-2"
                )
            ]
        )
        try CourseCanvasContextStore().save(canvasContext, for: workspace)

        let groundingContext = try #require(store.courseGroundingContext(
            for: "Clicky, explain sign distribution",
            activeScreenContext: nil
        ))
        let learnerTextAfter = try String(contentsOf: learnerURL, encoding: .utf8)

        #expect(groundingContext.promptText.contains("Course priority: Assignment \"Homework 4\""))
        #expect(groundingContext.promptText.contains("For this graded work, teach the underlying ideas"))
        #expect(groundingContext.promptText.contains("Canvas course resources:"))
        #expect(groundingContext.promptText.contains("Page: Lecture 2 - Sign Distribution"))
        #expect(learnerTextAfter.contains("canvas_course_name: \"Clicky Demo Course\""))
        #expect(learnerTextAfter.contains("canvas_priority: \"Assignment: Homework 4"))
        #expect(learnerTextAfter.contains("canvas_grade_signal: \"current B+ (87%)\""))
        #expect(learnerTextAfter.contains("canvas_resource_signal: \"Canvas: 1 page\""))
        #expect(learnerTextAfter.contains("opus_execution_focus: \"Connect the visible material to Homework 4 without solving graded work\""))
        #expect(store.learnerPlanStatusText == "Plan: Homework 4 prep")
    }

    @Test func discoveredCanvasCoursesUpdateLearnerMarkdownBeforeCourseSelection() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-learner-canvas-discovery-test-\(UUID().uuidString)", isDirectory: true)
        let workspaceFolderURL = courseFolderURL.appendingPathComponent(".clicky-course", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let workspace = CourseWorkspace(
            id: "student-folder",
            displayName: "Course Folder",
            rootFolderPath: courseFolderURL.path,
            workspaceFolderPath: workspaceFolderURL.path,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            indexedDocumentCount: 0,
            ingestionState: .complete
        )
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let canvasContext = CanvasCourseContext(
            syncState: .discovered,
            course: nil,
            upcomingItems: [],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: nil,
            onboardingChoice: .setupOpened,
            discoveredCourses: [
                CanvasDiscoveredCourse(
                    id: "42",
                    name: "Machine Learning",
                    courseCode: "CS 229",
                    workflowState: "available",
                    baseURLString: "https://canvas.example",
                    currentGrade: "A",
                    currentScore: 94.2,
                    finalGrade: nil,
                    finalScore: nil,
                    htmlURLString: "https://canvas.example/courses/42/grades",
                    updatedAt: now
                ),
                CanvasDiscoveredCourse(
                    id: "51",
                    name: "Linear Algebra",
                    courseCode: "MATH 51",
                    workflowState: "available",
                    baseURLString: "https://canvas.example",
                    currentGrade: nil,
                    currentScore: nil,
                    finalGrade: nil,
                    finalScore: nil,
                    htmlURLString: nil,
                    updatedAt: now
                )
            ]
        )
        let learnerStore = CourseLearnerProfileStore()
        _ = try learnerStore.applyOnboardingSelection(
            .visualDefault,
            workspace: workspace,
            canvasContext: canvasContext
        )

        let learnerText = try String(
            contentsOf: workspaceFolderURL.appendingPathComponent("learner.md"),
            encoding: .utf8
        )

        #expect(learnerText.contains("canvas_course_name: \"2 active Canvas courses discovered\""))
        #expect(learnerText.contains("canvas_priority: \"choose the matching Canvas course for this folder\""))
        #expect(learnerText.contains("canvas_course_load_signal: \"2 active Canvas courses discovered; grades visible for 1\""))
        #expect(learnerText.contains("canvas_grade_signal: \"CS 229: Machine Learning — current A (94.2%); MATH 51: Linear Algebra — grades not visible\""))
        #expect(learnerText.contains("canvas_resource_signal: \"materials not selected yet\""))
        #expect(learnerText.contains("learner_mode: \"Diagram guide\""))
        #expect(learnerText.contains("learner_mode_reason: \"onboarding: visual and diagram-first; pace: step-by-step; focus: lecture comprehension; support: examples-first; Canvas: course list discovered\""))
        #expect(learnerText.contains("opus_execution_focus: \"Select the matching Canvas course before using deadlines or grades\""))
        #expect(learnerText.contains("opus_execution_source_strategy: \"use discovered Canvas courses only to guide setup; do not infer due dates until a course is selected\""))
        #expect(learnerText.contains("opus_canvas_policy: \"Canvas course list is discovered; use it to tailor setup and ask the student to pick the matching course before inferring due dates\""))
        #expect(learnerText.contains("opus_course_map_policy: \"wait for the selected Canvas course before using Canvas materials\""))
        #expect(learnerText.contains("opus_next_action: \"help the student select the matching Canvas course, then sync assignments and grade signals\""))
        #expect(learnerStore.planStatusText(workspace: workspace) == "Plan: pick Canvas course")
    }

    @Test func selectingDiscoveredCanvasCoursePersonalizesLearnerWithoutOverclaimingSync() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-canvas-select-discovered-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)
        store.applyLearnerOnboardingSelection(.visualDefault)

        let discoveredCourse = CanvasDiscoveredCourse(
            id: "42",
            name: "Machine Learning",
            courseCode: "CS 229",
            workflowState: "available",
            baseURLString: "https://canvas.example",
            currentGrade: "A",
            currentScore: 94.2,
            finalGrade: nil,
            finalScore: nil,
            htmlURLString: "https://canvas.example/courses/42/grades",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )

        store.selectDiscoveredCanvasCourse(discoveredCourse)

        let workspaceFolderURL = courseFolderURL.appendingPathComponent(".clicky-course", isDirectory: true)
        let learnerText = try String(
            contentsOf: workspaceFolderURL.appendingPathComponent("learner.md"),
            encoding: .utf8
        )
        let canvasIndexText = try String(
            contentsOf: workspaceFolderURL
                .appendingPathComponent("okf", isDirectory: true)
                .appendingPathComponent("canvas", isDirectory: true)
                .appendingPathComponent("index.md"),
            encoding: .utf8
        )

        #expect(store.canvasContext.syncState == .connected)
        #expect(store.canvasContext.course?.courseName == "CS 229: Machine Learning")
        #expect(store.canvasContext.gradeSignal?.learnerProfileText == "current A (94.2%)")
        #expect(store.canvasContext.upcomingItems.isEmpty)
        #expect(store.latestStatusMessage == "Canvas course selected: CS 229: Machine Learning.")
        #expect(learnerText.contains("canvas_course_name: \"CS 229: Machine Learning\""))
        #expect(learnerText.contains("canvas_priority: \"no synced Canvas exam, quiz, or assignment\""))
        #expect(learnerText.contains("canvas_grade_signal: \"current A (94.2%)\""))
        #expect(learnerText.contains("learner_mode_reason: \"onboarding: visual and diagram-first; pace: step-by-step; focus: lecture comprehension; support: examples-first; Canvas: no synced Canvas exam, quiz, or assignment; grades: current A (94.2%)\""))
        #expect(learnerText.contains("opus_execution_focus: \"Use the selected Canvas course identity while keeping deadlines unsynced\""))
        #expect(learnerText.contains("opus_execution_source_strategy: \"use local course files first; Canvas identifies the course but the material map is not synced yet\""))
        #expect(store.learnerPlanStatusText == "Plan: Canvas course selected")
        #expect(canvasIndexText.contains("Status: Canvas connected"))
        #expect(canvasIndexText.contains("* CS 229: Machine Learning — available — current A (94.2%)"))
        #expect(canvasIndexText.contains("No Canvas due dates have been synced yet."))
    }

    @Test func optionalCanvasOnboardingCanBeSkippedWithoutConnecting() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-canvas-skip-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-1.md")
        try "# Lecture 1\n\nGradient descent starts with a loss function."
            .write(to: lectureURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)
        store.applyLearnerOnboardingSelection(.visualDefault)

        #expect(!store.hasReviewedCanvasOnboarding)
        #expect(store.canvasContext.syncState == .disconnected)

        store.skipCanvasOnboarding()

        #expect(store.hasReviewedCanvasOnboarding)
        #expect(store.canvasContext.syncState == .disconnected)
        #expect(store.canvasContext.onboardingChoice == .later)
        #expect(store.latestStatusMessage == "Canvas skipped for now. You can connect it later.")

        let context = try #require(store.courseGroundingContext(
            for: "what is going on in this lecture?",
            activeScreenContext: nil
        ))
        #expect(context.promptText.contains("Canvas is not connected; do not infer exams or deadlines."))
    }

    @Test func confirmingCourseNameMarksSetupStepReviewed() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-course-name-confirm-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        #expect(!store.hasConfirmedCourseName)
        let inferredName = try #require(store.activeWorkspace?.displayName)

        store.confirmCourseName(inferredName)

        #expect(store.hasConfirmedCourseName)
        #expect(store.activeWorkspace?.displayName == inferredName)
        #expect(store.latestStatusMessage == "Course name saved: \(inferredName).")
    }

    @Test func courseMemoryIndexURLPointsAtReadableOKFIndex() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-course-memory-index-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-1.md")
        try "# Lecture 1\n\nGradient descent starts with a loss function."
            .write(to: lectureURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let memoryFolderURL = try #require(store.activeCourseMemoryFolderURL)
        let memoryIndexURL = try #require(store.activeCourseMemoryIndexURL)
        let activeWikiURL = try #require(store.activeCourseWikiURL)
        let memoryIndexText = try String(contentsOf: memoryIndexURL, encoding: .utf8)
        let aboutURL = memoryFolderURL.appendingPathComponent("about.md")
        let aboutText = try String(contentsOf: aboutURL, encoding: .utf8)
        let wikiURL = memoryFolderURL
            .appendingPathComponent("wiki", isDirectory: true)
            .appendingPathComponent("index.md")
        let wikiText = try String(contentsOf: wikiURL, encoding: .utf8)
        let manifestData = try Data(contentsOf: memoryFolderURL.appendingPathComponent("manifest.json"))
        let manifestObject = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        let entrypoints = manifestObject?["entrypoints"] as? [String]

        #expect(memoryFolderURL.lastPathComponent == "okf")
        #expect(memoryIndexURL.lastPathComponent == "index.md")
        #expect(memoryIndexURL.deletingLastPathComponent().path == memoryFolderURL.path)
        #expect(activeWikiURL.path == wikiURL.path)
        #expect(memoryIndexText.contains("# Course Memory"))
        #expect(memoryIndexText.contains("[About](about.md)"))
        #expect(memoryIndexText.contains("[Course Wiki](wiki/)"))
        #expect(memoryIndexText.contains("lecture-1.md"))
        #expect(aboutText.contains("type: \"Course Workspace Bundle\""))
        #expect(aboutText.contains("resource: \"index.md\""))
        #expect(aboutText.contains("markdown files with YAML frontmatter"))
        #expect(aboutText.contains("[Course wiki](wiki/index.md)"))
        #expect(wikiText.contains("# Course Wiki"))
        #expect(wikiText.contains("## Tutor Handoff"))
        #expect(wikiText.contains("## Ask Clicky"))
        #expect(wikiText.contains("[About this bundle](../about.md)"))
        #expect(wikiText.contains("lecture-1.md"))
        #expect(entrypoints?.contains("about.md") == true)
        #expect(entrypoints?.contains("wiki/index.md") == true)
    }

    @Test func openingCourseWikiWithoutCourseShowsFriendlyStatus() async throws {
        let store = CourseWorkspaceStore()

        store.openCourseWiki()

        #expect(store.latestStatusMessage == "Choose a course folder first.")
    }

    @Test func courseWikiRefreshesAfterLearnerOnboarding() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-course-wiki-learner-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-2-chain-rule.md")
        try "# Lecture 2\n\nThe chain rule composes local derivatives."
            .write(to: lectureURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)
        store.applyLearnerOnboardingSelection(CourseLearnerOnboardingSelection(
            preferredStyle: "visual and diagram-first",
            answerLength: "step-by-step",
            quizFrequency: "frequent",
            analogyPreference: "use analogies",
            studyFocus: "exam prep",
            supportPreference: "examples-first",
            onboardingPath: "notch quick setup",
            onboardingCue: "diagrams, guided steps, exam, examples"
        ))

        let workspace = try #require(store.activeWorkspace)
        let wikiURL = workspace.workspaceFolderURL
            .appendingPathComponent("okf", isDirectory: true)
            .appendingPathComponent("wiki", isDirectory: true)
            .appendingPathComponent("index.md")
        let wikiText = try String(contentsOf: wikiURL, encoding: .utf8)
        let logText = try String(
            contentsOf: workspace.workspaceFolderURL
                .appendingPathComponent("okf", isDirectory: true)
                .appendingPathComponent("log.md"),
            encoding: .utf8
        )

        #expect(wikiText.contains("- Learner mode: Diagram exam coach"))
        #expect(wikiText.contains("- Learner summary: visual and diagram-first"))
        #expect(wikiText.contains("- Opus focus: Turn the current source into an exam-ready mental model"))
        #expect(wikiText.contains("- Source strategy: use local course folder sources and visible screen content first"))
        #expect(wikiText.contains("- Canvas course: not connected"))
        #expect(wikiText.contains("lecture-2-chain-rule.md"))
        #expect(logText.contains("Updated learner profile for"))
    }

    @Test func renamingCourseUpdatesManifestAndGroundingPrompt() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-course-name-rename-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-1.md")
        try "# Lecture 1\n\nGradient descent starts with a loss function."
            .write(to: lectureURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        store.confirmCourseName("CS 229 Machine Learning")

        let workspace = try #require(store.activeWorkspace)
        let manifestData = try Data(contentsOf: workspace.workspaceFolderURL.appendingPathComponent("manifest.json"))
        let manifestObject = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        #expect(store.latestStatusMessage == "Renamed course to CS 229 Machine Learning.")

        let context = try #require(store.courseGroundingContext(
            for: "what is going on here?",
            activeScreenContext: nil
        ))

        #expect(store.hasConfirmedCourseName)
        #expect(store.activeWorkspace?.displayName == "CS 229 Machine Learning")
        #expect(manifestObject?["displayName"] as? String == "CS 229 Machine Learning")
        #expect(context.promptText.contains("- Course: CS 229 Machine Learning"))
    }

    @Test func vagueScreenQuestionWithoutActiveCourseMatchAsksForAnchor() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-vague-anchor-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-9-backprop.md")
        try """
        # Lecture 9

        Backpropagation sends gradients backward through a neural network using local derivatives.
        """.write(to: lectureURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let context = try #require(store.courseGroundingContext(
            for: "what is going on here?",
            activeScreenContext: nil
        ))

        #expect(context.promptText.contains("- No exact course file matched the active window yet."))
        #expect(context.promptText.contains("- Current-source confidence: clarification needed."))
        #expect(context.promptText.contains("Ask one short question to anchor the lecture/page"))
        #expect(context.promptText.contains("use lecture-9-backprop.md only as a tentative candidate"))
        #expect(context.promptText.contains("- Mode: live lecture copilot"))
        #expect(context.promptText.contains("- Guidance: No exact active course source matched the screen yet."))
        #expect(!context.promptText.contains("- Guidance: Treat the visible slide/page/document as the anchor"))
        #expect(context.sourceCard == nil)
    }

    @Test func activeWindowCourseMatchKeepsCurrentSourceAnchor() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-active-anchor-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-9-backprop.md")
        try """
        # Lecture 9

        Backpropagation sends gradients backward through a neural network using local derivatives.
        """.write(to: lectureURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let activeScreenContext = CourseActiveScreenContext(
            applicationName: "Preview",
            bundleIdentifier: "com.apple.Preview",
            windowTitle: "lecture-9-backprop.md",
            documentHints: ["lecture-9-backprop.md"],
            pageHint: 3
        )
        let context = try #require(store.courseGroundingContext(
            for: "what is going on here?",
            activeScreenContext: activeScreenContext
        ))

        #expect(context.promptText.contains("- Likely current source: lecture-9-backprop.md, page/slide 3"))
        #expect(context.promptText.contains("- Current-source confidence: active window matched lecture-9-backprop.md, page/slide 3."))
        #expect(context.promptText.contains("- Guidance: Treat the visible slide/page/document as the anchor"))
        #expect(context.sourceCard?.title.contains("lecture-9-backprop") == true)
        #expect(context.sourceCard?.eyebrow == "Visible Source")
        #expect(context.sourceCard?.confidenceText == "Visible page 3")
        #expect(context.promptText.contains("- Visible reference card: Visible Source ·"))
        #expect(context.promptText.contains("Confidence: Visible page 3"))
    }

    @Test func howDoesThisWorkUsesScreenAsAnchorNotAnswer() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-mechanism-intent-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-5-attention.md")
        try """
        # Lecture 5

        Attention scores compare a query against keys, then use the resulting weights to mix values.
        """.write(to: lectureURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let activeScreenContext = CourseActiveScreenContext(
            applicationName: "Preview",
            bundleIdentifier: "com.apple.Preview",
            windowTitle: "lecture-5-attention.md",
            documentHints: ["lecture-5-attention.md"],
            pageHint: 12
        )
        let context = try #require(store.courseGroundingContext(
            for: "how does this work?",
            activeScreenContext: activeScreenContext
        ))

        #expect(context.promptText.contains("- Mode: mechanism explanation"))
        #expect(context.promptText.contains("Use the visible slide/page/document only to identify the topic, then teach the mechanism"))
        #expect(context.promptText.contains("Do not merely summarize what is on screen."))
        #expect(context.promptText.contains("Use the visible screen to identify the current topic, document, page, or region; do not treat a description of the screen as the answer."))
        #expect(context.promptText.contains("For \"how/why/how does this work\" questions, explain the mechanism"))
        #expect(context.promptText.contains("- Likely current source: lecture-5-attention.md, page/slide 12"))
    }

    @Test func savingVisualNoteUpdatesStudentNotesManifestAndLog() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-visual-note-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let annotation = CourseScreenAnnotation(
            kind: .highlight,
            rect: CGRect(x: 10, y: 20, width: 100, height: 50),
            displayFrame: CGRect(x: 0, y: 0, width: 800, height: 600),
            label: "activation"
        )
        let whiteboard = CourseWhiteboard(
            title: "Backprop",
            steps: ["start at loss", "send gradients backward"]
        )
        let drawingSession = CourseDrawingSession(
            title: "Backprop",
            groundingState: .courseSource,
            contextLine: "Grounded in lecture-9-backprop",
            nextActionText: "Pin, save, or quiz from this board.",
            sourceTitle: "lecture-9-backprop"
        )

        let noteURL = store.saveDrawingNote(
            annotations: [annotation],
            whiteboard: whiteboard,
            sourceCard: nil,
            drawingSession: drawingSession
        )

        #expect(noteURL != nil)
        let noteText = try String(contentsOf: try #require(noteURL), encoding: .utf8)
        #expect(noteText.contains("clicky_drawing_grounding: \"courseSource\""))
        #expect(noteText.contains("clicky_drawing_status: \"Saved · Source\""))
        #expect(noteText.contains("clicky_drawing_context: \"Grounded in lecture-9-backprop\""))
        #expect(noteText.contains("- Drawing context: Grounded in lecture-9-backprop"))
        #expect(noteText.contains("- Drawing status: Saved · Source"))
        #expect(noteText.contains("- Next action: Pin, save, or quiz from this board."))

        let okfURL = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("okf", isDirectory: true)
        let manifestData = try Data(contentsOf: okfURL.appendingPathComponent("manifest.json"))
        let manifestObject = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        #expect(manifestObject?["student_note_count"] as? Int == 1)

        let logText = try String(contentsOf: okfURL.appendingPathComponent("log.md"), encoding: .utf8)
        #expect(logText.contains("Saved visual note"))
        #expect(logText.contains(noteURL?.lastPathComponent ?? "missing-note"))

        let indexText = try String(
            contentsOf: okfURL.appendingPathComponent("student-notes/index.md"),
            encoding: .utf8
        )
        #expect(indexText.contains("whiteboard"))
        #expect(indexText.contains("2 whiteboard steps"))
        #expect(indexText.contains("Backprop"))
    }

    @Test func savingCheckpointArtifactUpdatesStudentNotesManifestAndLog() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-checkpoint-note-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let artifact = CourseLearningArtifact(
            title: "Chain rule check",
            prompt: "What local derivative sits on this edge?",
            hint: "Differentiate the local edge before multiplying upstream.",
            answer: "The local derivative is the edge's own slope, then upstream gradient multiplies it.",
            sourceTitle: "Lecture 7, Slide 22"
        )
        let sourceCard = courseSourceCard()

        let noteURL = store.saveLearningArtifactNote(
            artifact: artifact,
            sourceCard: sourceCard
        )

        #expect(noteURL != nil)
        let noteText = try String(contentsOf: try #require(noteURL), encoding: .utf8)
        #expect(noteText.contains("clicky_note_kind: \"checkpoint\""))
        #expect(noteText.contains("clicky_artifact_kind: \"checkpoint\""))
        #expect(noteText.contains("clicky_artifact_title: \"Chain rule check\""))
        #expect(noteText.contains("clicky_checkpoint_prompt: \"What local derivative sits on this edge?\""))
        #expect(noteText.contains("# Quick Check"))
        #expect(noteText.contains("# Hint"))
        #expect(noteText.contains("# Answer"))
        #expect(noteText.contains("- Source title: Lecture 7, Slide 22"))
        #expect(noteText.contains("- Source context: Chain rule over computational graphs"))

        let okfURL = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("okf", isDirectory: true)
        let manifestData = try Data(contentsOf: okfURL.appendingPathComponent("manifest.json"))
        let manifestObject = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        #expect(manifestObject?["student_note_count"] as? Int == 1)

        let logText = try String(contentsOf: okfURL.appendingPathComponent("log.md"), encoding: .utf8)
        #expect(logText.contains("Saved quick check"))
        #expect(logText.contains(noteURL?.lastPathComponent ?? "missing-note"))

        let indexText = try String(
            contentsOf: okfURL.appendingPathComponent("student-notes/index.md"),
            encoding: .utf8
        )
        #expect(indexText.contains("checkpoint"))
        #expect(indexText.contains("Chain rule check"))
        #expect(indexText.contains("Lecture 7, Slide 22"))
    }

    @Test func groundingContextRecallsRelevantCheckpointNotesWithoutDistractors() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-checkpoint-recall-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let artifact = CourseLearningArtifact(
            title: "Chain rule check",
            prompt: "What local derivative sits on this edge?",
            hint: "Differentiate the local edge before multiplying upstream.",
            answer: "The local derivative is the edge's own slope, then upstream gradient multiplies it.",
            sourceTitle: "Lecture 7, Slide 22"
        )
        let noteURL = try #require(store.saveLearningArtifactNote(
            artifact: artifact,
            sourceCard: courseSourceCard()
        ))
        let notesFolderURL = noteURL.deletingLastPathComponent()
        let unrelatedNoteURL = notesFolderURL.appendingPathComponent("zzzz-unrelated-checkpoint.md")
        let unrelatedNoteText = """
        ---
        type: "Student Note"
        title: "Clicky Quick Check: Bayes rule distractor"
        description: "Saved unrelated probability checkpoint."
        tags: ["student-note", "checkpoint"]
        timestamp: "2026-06-18T00:00:00Z"
        clicky_note_kind: "checkpoint"
        clicky_artifact_kind: "checkpoint"
        clicky_artifact_title: "Bayes rule distractor"
        clicky_checkpoint_prompt: "How do priors update posteriors?"
        clicky_checkpoint_answer: "Bayes rule combines a prior with likelihood evidence."
        clicky_source_title: "Lecture 2, Slide 5"
        ---

        # Quick Check

        # Prompt

        How do priors update posteriors?

        # Answer

        Bayes rule combines a prior with likelihood evidence.
        """
        try unrelatedNoteText.write(to: unrelatedNoteURL, atomically: true, encoding: .utf8)

        let groundingContext = try #require(store.courseGroundingContext(
            for: "Quiz me on the chain rule local derivative edge.",
            activeScreenContext: nil
        ))

        #expect(groundingContext.promptText.contains("Course memory snippets:"))
        #expect(groundingContext.promptText.contains("Chain rule check"))
        #expect(groundingContext.promptText.contains("What local derivative sits on this edge?"))
        #expect(groundingContext.promptText.contains("The local derivative is the edge's own slope"))
        #expect(!groundingContext.promptText.contains("Bayes rule distractor"))
        #expect(!groundingContext.promptText.contains("How do priors update posteriors?"))

        let sourceCard = try #require(groundingContext.sourceCard)
        #expect(sourceCard.eyebrow == "Saved Checkpoint")
        #expect(sourceCard.title == "Chain rule check")
        let sourceCardFilePath = try #require(sourceCard.filePath)
        #expect(URL(fileURLWithPath: sourceCardFilePath).resolvingSymlinksInPath().path == noteURL.resolvingSymlinksInPath().path)
        #expect(sourceCard.locationText == "checkpoint")
        #expect(sourceCard.confidenceText == "Memory")
        #expect(sourceCard.quotedPhrase == "What local derivative sits on this edge?")
        #expect(sourceCard.previewText?.contains("The local derivative is the edge's own slope") == true)

        let supportingSource = try #require(sourceCard.supportingSource)
        #expect(supportingSource.title == "Lecture 7, Slide 22")
        #expect(supportingSource.locationText == "Slide 22")
        #expect(supportingSource.filePath == "/tmp/lecture-7.pdf")
    }

    @Test func courseFolderWatcherIgnoresGeneratedCourseMemoryEvents() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-watch-filter-test-\(UUID().uuidString)", isDirectory: true)
        let okfPath = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("okf/manifest.json")
            .path
        let lecturePath = courseFolderURL
            .appendingPathComponent("lectures", isDirectory: true)
            .appendingPathComponent("lecture-9.pdf")
            .path

        #expect(CourseFolderWatchEventFilter.shouldRefresh(
            changedPaths: [],
            rootFolderPath: courseFolderURL.path
        ))
        #expect(!CourseFolderWatchEventFilter.shouldRefresh(
            changedPaths: [okfPath],
            rootFolderPath: courseFolderURL.path
        ))
        #expect(CourseFolderWatchEventFilter.shouldRefresh(
            changedPaths: [lecturePath],
            rootFolderPath: courseFolderURL.path
        ))
        #expect(CourseFolderWatchEventFilter.shouldRefresh(
            changedPaths: [okfPath, lecturePath],
            rootFolderPath: courseFolderURL.path
        ))
    }

    @Test func refreshingWorkspaceDiscoversFilesAddedDirectlyToCourseFolder() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-direct-folder-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-9.md")
        try """
        # Lecture 9

        Gradient descent updates each parameter by stepping opposite the gradient.
        """.write(to: lectureURL, atomically: true, encoding: .utf8)

        store.refreshActiveWorkspaceFromDisk()

        let okfURL = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("okf", isDirectory: true)
        let sourceMapURL = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("source-map.json")
        let workspaceManifestURL = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("manifest.json")
        let sourceMapData = try Data(contentsOf: sourceMapURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let materialRecords = try decoder.decode([CourseMaterialRecord].self, from: sourceMapData)

        #expect(materialRecords.count == 1)
        #expect(materialRecords.first?.fileName == "lecture-9.md")
        #expect(materialRecords.first?.textPreview?.contains("Gradient descent") == true)
        #expect(materialRecords.first?.okfConceptPath?.hasPrefix("lectures/") == true)

        let workspaceManifestData = try Data(contentsOf: workspaceManifestURL)
        let workspaceManifestObject = try JSONSerialization.jsonObject(with: workspaceManifestData) as? [String: Any]
        #expect(workspaceManifestObject?["indexedDocumentCount"] as? Int == 1)

        let manifestData = try Data(contentsOf: okfURL.appendingPathComponent("manifest.json"))
        let manifestObject = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        #expect(manifestObject?["source_count"] as? Int == 1)

        let conceptPath = try #require(materialRecords.first?.okfConceptPath)
        let conceptText = try String(contentsOf: okfURL.appendingPathComponent(conceptPath), encoding: .utf8)
        #expect(conceptText.contains("Course Lecture"))
        #expect(conceptText.contains("Gradient descent"))

        let logText = try String(contentsOf: okfURL.appendingPathComponent("log.md"), encoding: .utf8)
        #expect(logText.contains("Added lecture-9.md from the course folder."))
        #expect(store.latestMaterialName == "lecture-9.md")
        #expect(store.latestStatusMessage.contains("Searchable now"))
    }

    @Test func refreshingWorkspaceUpdatesEditedCourseFolderFilePreviewAndHash() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-edited-folder-file-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-9.md")
        try """
        # Lecture 9

        Old preview about batch gradient descent.
        """.write(to: lectureURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let sourceMapURL = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("source-map.json")
        let okfURL = courseFolderURL
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .appendingPathComponent("okf", isDirectory: true)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let initialRecords = try decoder.decode(
            [CourseMaterialRecord].self,
            from: Data(contentsOf: sourceMapURL)
        )
        let initialRecord = try #require(initialRecords.first)
        let initialHash = try #require(initialRecord.contentHash)
        let initialConceptPath = try #require(initialRecord.okfConceptPath)

        try """
        # Lecture 9

        Fresh preview about Newton updates and curvature checks.
        The student should compare the Hessian term before trusting the step.
        """.write(to: lectureURL, atomically: true, encoding: .utf8)

        store.refreshActiveWorkspaceFromDisk()

        let updatedRecords = try decoder.decode(
            [CourseMaterialRecord].self,
            from: Data(contentsOf: sourceMapURL)
        )
        let updatedRecord = try #require(updatedRecords.first)

        #expect(updatedRecord.fileName == "lecture-9.md")
        #expect(updatedRecord.textPreview?.contains("Fresh preview") == true)
        #expect(updatedRecord.textPreview?.contains("Old preview") == false)
        #expect(updatedRecord.sourceSnippets?.contains { $0.text.contains("Hessian term") } == true)
        #expect(updatedRecord.contentHash != initialHash)
        #expect(updatedRecord.okfConceptPath == initialConceptPath)
        #expect(updatedRecord.relativePath == "lecture-9.md")
        #expect(updatedRecord.fileSizeBytes != nil)
        #expect(updatedRecord.lastModifiedAt != nil)

        let conceptText = try String(contentsOf: okfURL.appendingPathComponent(initialConceptPath), encoding: .utf8)
        #expect(conceptText.contains("Fresh preview"))
        #expect(!conceptText.contains("Old preview"))

        let logText = try String(contentsOf: okfURL.appendingPathComponent("log.md"), encoding: .utf8)
        #expect(logText.contains("Updated lecture-9.md from the course folder."))
        #expect(store.latestMaterialName == "lecture-9.md")
        #expect(store.latestStatusMessage.contains("Updated lecture-9.md"))
    }

    @Test func newlyAddedCourseNoteBecomesGroundedSourceCard() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-new-note-grounding-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let homeworkURL = courseFolderURL.appendingPathComponent("HW4.pdf")
        try writeSignDistributionPDF(to: homeworkURL, width: 220)

        let lectureTwoURL = courseFolderURL.appendingPathComponent("Lecture 2 - Sign Distribution.md")
        try """
        # Lecture 2 - Sign Distribution

        Distribute the negative before isolating x.
        """.write(to: lectureTwoURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let practiceNoteURL = courseFolderURL.appendingPathComponent("Lecture 10 - Practice Check.md")
        try """
        # Lecture 10 - Practice Check

        This newly added practice note connects HW4 to sign distribution.
        Name the algebra rule first, then check the sign before isolating the variable.
        """.write(to: practiceNoteURL, atomically: true, encoding: .utf8)

        store.refreshActiveWorkspaceFromDisk()

        let groundingContext = try #require(store.courseGroundingContext(
            for: "Clicky, how does this new practice note connect to HW4?",
            activeScreenContext: nil
        ))
        let sourceCard = try #require(groundingContext.sourceCard)

        #expect(sourceCard.title.contains("Lecture 10 - Practice Check"))
        #expect(sourceCard.previewText?.contains("newly added practice note") == true)
        #expect(groundingContext.promptText.contains("Lecture 10 - Practice Check.md"))
        #expect(groundingContext.promptText.contains("HW4"))
    }

    @Test func groundingContextShowsEarlierLectureAsSupportingSourceForConnectionPrompt() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-connection-source-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureSevenURL = courseFolderURL.appendingPathComponent("lecture-7-chain-rule.md")
        try """
        # Lecture 7

        Chain rule composes local derivatives through computational graphs.
        """.write(to: lectureSevenURL, atomically: true, encoding: .utf8)

        let lectureNineURL = courseFolderURL.appendingPathComponent("lecture-9-backprop.md")
        try """
        # Lecture 9

        Backpropagation sends gradients backward through a neural network using local derivatives.
        """.write(to: lectureNineURL, atomically: true, encoding: .utf8)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let activeScreenContext = CourseActiveScreenContext(
            applicationName: "Preview",
            bundleIdentifier: "com.apple.Preview",
            windowTitle: "lecture-9-backprop.md",
            documentHints: ["lecture-9-backprop.md"],
            pageHint: nil
        )
        let groundingContext = try #require(store.courseGroundingContext(
            for: "what does this build on from an earlier lecture?",
            activeScreenContext: activeScreenContext
        ))
        let sourceCard = try #require(groundingContext.sourceCard)
        let supportingSource = try #require(sourceCard.supportingSource)

        #expect(sourceCard.title.contains("lecture-9-backprop"))
        #expect(supportingSource.title.contains("lecture-7-chain-rule"))
        #expect(supportingSource.previewText?.contains("Chain rule") == true)
        #expect(supportingSource.subtitle.contains("Earlier lecture"))
        #expect(groundingContext.promptText.contains("Connects to:"))
        #expect(groundingContext.promptText.contains("lecture-7-chain-rule"))
    }

    @Test func screenAnnotationParserKeepsSpokenTextCleanAndCapsMarks() async throws {
        let response = """
        This is the gradient path. [HIGHLIGHT:100,120,300,80:loss term] [PATH:180,260,220,140:backward flow:screen2] [CIRCLE:420,180,90,90:local derivative] [DRAW:20,20,60,60:extra] [POINT:300,200:gradient]
        """

        let pointingParseResult = CompanionManager.parsePointingCoordinates(from: response)
        let annotationParseResult = CompanionManager.parseScreenAnnotationCommands(from: pointingParseResult.spokenText)

        #expect(pointingParseResult.coordinate == CGPoint(x: 300, y: 200))
        #expect(pointingParseResult.elementLabel == "gradient")
        #expect(annotationParseResult.spokenText == "This is the gradient path.")
        #expect(annotationParseResult.commands.count == 3)
        #expect(annotationParseResult.commands[0].kind == .highlight)
        #expect(annotationParseResult.commands[0].label == "loss term")
        #expect(annotationParseResult.commands[1].kind == .path)
        #expect(annotationParseResult.commands[1].screenNumber == 2)
        #expect(annotationParseResult.commands[2].kind == .circle)
    }

    @Test func whiteboardParserBuildsCompactBoardAndStripsTag() async throws {
        let response = "Let's map it. [WHITEBOARD:Backward pass|start at loss|multiply local derivatives|send gradients left] [POINT:none]"

        let pointingParseResult = CompanionManager.parsePointingCoordinates(from: response)
        let whiteboardParseResult = CompanionManager.parseWhiteboardCommand(from: pointingParseResult.spokenText)

        #expect(pointingParseResult.coordinate == nil)
        #expect(whiteboardParseResult.spokenText == "Let's map it.")
        #expect(whiteboardParseResult.whiteboard?.title == "Backward pass")
        #expect(whiteboardParseResult.whiteboard?.steps == [
            "start at loss",
            "multiply local derivatives",
            "send gradients left"
        ])
    }

    @Test func fallbackDrawingPlanAddsSourceGroundedHighlightWhenModelSkipsDrawing() async throws {
        let screenCapture = CompanionScreenCapture(
            imageData: Data(),
            label: "primary focus",
            isCursorScreen: true,
            displayWidthInPoints: 1000,
            displayHeightInPoints: 500,
            displayFrame: CGRect(x: 50, y: 100, width: 1000, height: 500),
            screenshotWidthInPixels: 2000,
            screenshotHeightInPixels: 1000
        )

        let plan = try #require(CompanionManager.makeFallbackDrawingPlan(
            transcript: "can you highlight where the chain rule is here",
            sourceCard: courseSourceCard(),
            screenCaptures: [screenCapture],
            pointingCoordinate: CGPoint(x: 600, y: 240),
            pointingScreenNumber: nil
        ))

        #expect(plan.whiteboard == nil)
        #expect(plan.commands.count == 1)
        #expect(plan.commands[0].kind == .highlight)
        #expect(plan.commands[0].label?.contains("Chain rule") == true)
        #expect(abs(plan.commands[0].rect.midX - 600) < 0.001)
        #expect(abs(plan.commands[0].rect.midY - 240) < 0.001)
        #expect(plan.commands[0].screenNumber == nil)

        let annotations = CompanionManager.makeScreenAnnotations(
            from: plan.commands,
            screenCaptures: [screenCapture]
        )
        #expect(annotations.count == 1)
        #expect(annotations[0].kind == .highlight)
        #expect(annotations[0].displayFrame == screenCapture.displayFrame)
    }

    @Test func fallbackDrawingPlanCreatesCompactWhiteboardForMapRequest() async throws {
        let plan = try #require(CompanionManager.makeFallbackDrawingPlan(
            transcript: "map this out on a whiteboard",
            sourceCard: courseSourceCard(),
            screenCaptures: [],
            pointingCoordinate: nil,
            pointingScreenNumber: nil
        ))

        #expect(plan.commands.isEmpty)
        #expect(plan.whiteboard?.title == "Lecture 7, Slide 22")
        #expect(plan.whiteboard?.steps.contains("Chain rule over computational graphs") == true)
        #expect(plan.whiteboard?.steps.contains("connect it back to the current screen") == true)
    }

    @Test func visualSourceFallbackCreatesWhiteboardInsteadOfLooseScreenBox() async throws {
        let screenCapture = CompanionScreenCapture(
            imageData: Data(),
            label: "primary focus",
            isCursorScreen: true,
            displayWidthInPoints: 1000,
            displayHeightInPoints: 500,
            displayFrame: CGRect(x: 0, y: 0, width: 1000, height: 500),
            screenshotWidthInPixels: 2000,
            screenshotHeightInPixels: 1000
        )

        let plan = try #require(CompanionManager.makeFallbackDrawingPlan(
            transcript: "Show me visually how Lecture 7 connects to Lecture 2.",
            sourceCard: courseSourceCard(),
            screenCaptures: [screenCapture],
            pointingCoordinate: nil,
            pointingScreenNumber: nil
        ))

        #expect(plan.commands.isEmpty)
        #expect(plan.whiteboard?.title == "Lecture 7, Slide 22")
        #expect(plan.whiteboard?.steps.contains("Chain rule over computational graphs") == true)
        #expect(plan.whiteboard?.steps.contains("connect it back to the current screen") == true)
    }

    @Test func immediateSourceBackedDrawingPlanHighlightsCurrentWorkBeforeModelReturns() async throws {
        let screenCapture = CompanionScreenCapture(
            imageData: Data(),
            label: "current worksheet",
            isCursorScreen: true,
            displayWidthInPoints: 1000,
            displayHeightInPoints: 500,
            displayFrame: CGRect(x: 0, y: 0, width: 1000, height: 500),
            screenshotWidthInPixels: 2000,
            screenshotHeightInPixels: 1000
        )

        let plan = try #require(CompanionManager.makeImmediateSourceBackedDrawingPlan(
            transcript: "Show me visually: what am I missing on my current work, HW4.pdf page 2? Give a hint, not the final answer.",
            sourceCard: currentWorkSourceCard(),
            screenCaptures: [screenCapture]
        ))

        #expect(plan.commands.count == 1)
        #expect(plan.commands.first?.kind == .highlight)
        #expect(plan.commands.first?.label == "page 2 · Page detected")
        #expect(plan.whiteboard?.title == "HW4.pdf")
        #expect(plan.whiteboard?.steps.contains("connect to Lecture 2 · Slide 11") == true)

        let annotations = CompanionManager.makeScreenAnnotations(
            from: plan.commands,
            screenCaptures: [screenCapture]
        )
        #expect(annotations.count == 1)
        #expect(abs((annotations.first?.rect.minX ?? 0) - 182) < 0.001)
    }

    @Test func immediateSourceBackedDrawingPlanWaitsWhenQuestionIsNotVisual() async throws {
        let plan = CompanionManager.makeImmediateSourceBackedDrawingPlan(
            transcript: "what is going on here?",
            sourceCard: courseSourceCard(),
            screenCaptures: []
        )

        #expect(plan == nil)
    }

    @Test func immediateSourceBackedDrawingPlanRequiresCourseSource() async throws {
        let screenCapture = CompanionScreenCapture(
            imageData: Data(),
            label: "primary focus",
            isCursorScreen: true,
            displayWidthInPoints: 1000,
            displayHeightInPoints: 500,
            displayFrame: CGRect(x: 0, y: 0, width: 1000, height: 500),
            screenshotWidthInPixels: 2000,
            screenshotHeightInPixels: 1000
        )

        let plan = CompanionManager.makeImmediateSourceBackedDrawingPlan(
            transcript: "show me visually",
            sourceCard: nil,
            screenCaptures: [screenCapture]
        )

        #expect(plan == nil)
    }

    @Test func sourceCardCurrentWorkPredicateOnlyMatchesContinuityCards() async throws {
        #expect(currentWorkSourceCard().isCurrentWorkCard)
        #expect(!courseSourceCard().isCurrentWorkCard)

        let lowercasedCurrentWorkCard = CourseSourceCard(
            id: "current-work-lowercase",
            eyebrow: " current work ",
            title: "Practice.pdf",
            subtitle: "Latest work",
            relevanceReason: nil,
            quotedPhrase: nil,
            filePath: "/tmp/Practice.pdf",
            thumbnailPath: nil,
            previewHighlightRegion: nil,
            previewText: nil,
            locationText: "page 1",
            confidenceText: "Latest update",
            supportingSource: nil
        )

        #expect(lowercasedCurrentWorkCard.isCurrentWorkCard)
    }

    @Test func continuityVisualQuestionUsesHintFirstCurrentWorkLanguage() async throws {
        let session = ContinuityWorksheetSession(
            id: "continuity-hw4",
            courseID: "demo-course",
            sourceFileURL: URL(fileURLWithPath: "/tmp/HW4.pdf"),
            fileDisplayName: "HW4.pdf",
            canvasAssignmentID: "hw4",
            canvasAssignmentTitle: "Homework 4",
            canvasAssignmentDueAt: nil,
            activePageIndex: 1,
            latestMarkupRegion: CGRect(x: 0.2, y: 0.5, width: 0.4, height: 0.25),
            printedPromptText: nil,
            handwritingPreviewText: "1 PDF markup annotation detected",
            mathOCRText: nil,
            changedAt: Date(timeIntervalSince1970: 0),
            relatedSourceIDs: ["lecture-2"],
            learnerMode: "Mistake-check coach",
            safetyMode: .courseworkHinting,
            previewThumbnailPath: nil
        )

        #expect(session.suggestedVisualQuestion == "Show me visually: what am I missing on my current work, Homework 4 page 2? Give a hint, not the final answer.")
        #expect(session.suggestedVisualQuestion.contains("my current work"))
    }

    @Test func sourceCardVisualHelpQuestionKeepsCurrentWorkHintFirst() async throws {
        let currentWorkQuestion = CompanionManager.visualHelpQuestion(for: currentWorkSourceCard())
        #expect(currentWorkQuestion == "Show me visually: what am I missing on my current work, HW4.pdf page 2? Give a hint, not the final answer.")

        var sourceCard = courseSourceCard()
        sourceCard.supportingSource = CourseSupportingSource(
            title: "Lecture 2",
            subtitle: "Earlier lecture on sign distribution.",
            filePath: "/tmp/lecture-2.pdf",
            locationText: "Slide 11",
            previewText: "Distribute the negative before isolating x."
        )

        #expect(CompanionManager.visualHelpQuestion(for: sourceCard) == "Show me visually how Lecture 7, Slide 22 connects to Lecture 2.")
    }

    @Test func sourceCardPresentationLingersForUsefulReferencePreviews() async throws {
        let behavior = CourseSourceCardPresentationBehavior.make(for: courseSourceCard())

        #expect(behavior.hasUsefulPreview)
        #expect(behavior.shouldAutoExpandPreview)
        #expect(behavior.teachingHoldNanoseconds == CourseSourceCardPresentationBehavior.usefulPreviewTeachingHoldNanoseconds)
    }

    @Test func sourceCardPresentationLingersForCurrentWorkEvenWithoutTextPreview() async throws {
        let currentWorkCard = CourseSourceCard(
            id: "current-work-no-preview",
            eyebrow: "Current Work",
            title: "HW4.pdf",
            subtitle: "Latest work",
            relevanceReason: nil,
            quotedPhrase: nil,
            filePath: "/tmp/HW4.pdf",
            thumbnailPath: nil,
            previewHighlightRegion: nil,
            previewText: nil,
            locationText: "page 2",
            confidenceText: "Latest update",
            supportingSource: nil
        )
        let behavior = CourseSourceCardPresentationBehavior.make(for: currentWorkCard)

        #expect(behavior.hasUsefulPreview)
        #expect(behavior.shouldAutoExpandPreview)
        #expect(behavior.teachingHoldNanoseconds == CourseSourceCardPresentationBehavior.usefulPreviewTeachingHoldNanoseconds)
    }

    @Test func sourceCardPresentationKeepsGenericReferenceBrief() async throws {
        let genericCard = CourseSourceCard(
            id: "generic-source",
            eyebrow: "Relevant Source",
            title: "lecture-notes.pdf",
            subtitle: "Course source",
            relevanceReason: nil,
            quotedPhrase: nil,
            filePath: "/tmp/lecture-notes.pdf",
            thumbnailPath: nil,
            previewHighlightRegion: nil,
            previewText: "Course source preview.",
            locationText: nil,
            confidenceText: nil,
            supportingSource: nil
        )
        let behavior = CourseSourceCardPresentationBehavior.make(for: genericCard)

        #expect(!behavior.hasUsefulPreview)
        #expect(!behavior.shouldAutoExpandPreview)
        #expect(behavior.teachingHoldNanoseconds == CourseSourceCardPresentationBehavior.basicTeachingHoldNanoseconds)
    }

    @Test func overlayMouseRoutingStaysClickThroughDuringPassiveTeaching() async throws {
        #expect(!CompanionManager.shouldOverlayAcceptMouseEvents(
            CompanionManager.OverlayMouseRoutingSnapshot(
                hasSourceCard: true,
                isSourceCardUserHeld: false,
                hasActiveDrawingSurface: true,
                isDrawingAwaitingConfirmation: false
            )
        ))
    }

    @Test func overlayMouseRoutingOnlyCapturesForIntentionalControls() async throws {
        #expect(CompanionManager.shouldOverlayAcceptMouseEvents(
            CompanionManager.OverlayMouseRoutingSnapshot(
                hasSourceCard: true,
                isSourceCardUserHeld: true,
                hasActiveDrawingSurface: false,
                isDrawingAwaitingConfirmation: false
            )
        ))

        #expect(CompanionManager.shouldOverlayAcceptMouseEvents(
            CompanionManager.OverlayMouseRoutingSnapshot(
                hasSourceCard: false,
                isSourceCardUserHeld: false,
                hasActiveDrawingSurface: true,
                isDrawingAwaitingConfirmation: true
            )
        ))
    }

    @Test func localVisualCommandsRequireWholeCommandIntent() async throws {
        #expect(CompanionManager.localVisualCommand(
            "quiz me",
            matchesAny: ["quiz me"]
        ))
        #expect(CompanionManager.localVisualCommand(
            "please clear that",
            matchesAny: ["clear that"]
        ))
        #expect(!CompanionManager.localVisualCommand(
            "quiz me on this lecture",
            matchesAny: ["quiz me"]
        ))
        #expect(!CompanionManager.localVisualCommand(
            "save this theorem to my notes",
            matchesAny: ["save this"]
        ))
    }

    @Test func postTurnDockHomeRespectsClickyCursorPreference() async throws {
        #expect(!CompanionManager.shouldDockHomeAfterTurn(isClickyCursorEnabled: true))
        #expect(CompanionManager.shouldDockHomeAfterTurn(isClickyCursorEnabled: false))
    }

    @Test func fallbackDrawingPlanCreatesWhiteboardForCurrentWorkStuckQuestion() async throws {
        let plan = try #require(CompanionManager.makeFallbackDrawingPlan(
            transcript: "Clicky, what am I doing wrong here?",
            sourceCard: currentWorkSourceCard(),
            screenCaptures: [],
            pointingCoordinate: nil,
            pointingScreenNumber: nil
        ))

        #expect(plan.commands.isEmpty)
        #expect(plan.whiteboard?.title == "HW4.pdf")
        #expect(plan.whiteboard?.steps.contains("start from the marked area on page 2") == true)
        #expect(plan.whiteboard?.steps.contains("connect to Lecture 2 · Slide 11") == true)
        #expect(plan.whiteboard?.steps.contains("Hint-first mode · Canvas: Homework 4") == true)
        #expect(plan.whiteboard?.steps.contains("check the likely mistake, then try one small next step") == true)
    }

    @Test func fallbackDrawingPlanHighlightsCurrentWorkMarkupRegionWhenScreenIsAvailable() async throws {
        let screenCapture = CompanionScreenCapture(
            imageData: Data(),
            label: "current worksheet",
            isCursorScreen: true,
            displayWidthInPoints: 1000,
            displayHeightInPoints: 500,
            displayFrame: CGRect(x: 0, y: 0, width: 1000, height: 500),
            screenshotWidthInPixels: 2000,
            screenshotHeightInPixels: 1000
        )

        let plan = try #require(CompanionManager.makeFallbackDrawingPlan(
            transcript: "Clicky, what am I doing wrong here?",
            sourceCard: currentWorkSourceCard(),
            screenCaptures: [screenCapture],
            pointingCoordinate: nil,
            pointingScreenNumber: nil
        ))

        let command = try #require(plan.commands.first)
        #expect(plan.commands.count == 1)
        #expect(command.kind == .highlight)
        #expect(abs(command.rect.minX - 364) < 0.001)
        #expect(abs(command.rect.minY - 482) < 0.001)
        #expect(abs(command.rect.width - 872) < 0.001)
        #expect(abs(command.rect.height - 286) < 0.001)
        #expect(command.label == "page 2 · Page detected")
        #expect(plan.whiteboard?.title == "HW4.pdf")

        let annotations = CompanionManager.makeScreenAnnotations(
            from: plan.commands,
            screenCaptures: [screenCapture]
        )
        let annotation = try #require(annotations.first)
        #expect(annotation.kind == .highlight)
        #expect(abs(annotation.rect.minX - 182) < 0.001)
        #expect(abs(annotation.rect.width - 436) < 0.001)
    }

    @Test func fallbackDrawingPlanKeepsRequestedCurrentWorkRegionShape() async throws {
        let screenCapture = CompanionScreenCapture(
            imageData: Data(),
            label: "current worksheet",
            isCursorScreen: true,
            displayWidthInPoints: 1000,
            displayHeightInPoints: 500,
            displayFrame: CGRect(x: 0, y: 0, width: 1000, height: 500),
            screenshotWidthInPixels: 2000,
            screenshotHeightInPixels: 1000
        )

        let plan = try #require(CompanionManager.makeFallbackDrawingPlan(
            transcript: "Circle what I marked.",
            sourceCard: currentWorkSourceCard(),
            screenCaptures: [screenCapture],
            pointingCoordinate: nil,
            pointingScreenNumber: nil
        ))

        #expect(plan.commands.first?.kind == .circle)
        #expect(plan.whiteboard?.steps.contains("start from the marked area on page 2") == true)
    }

    @Test func fallbackDrawingPlanCreatesWhiteboardForCurrentWorkSuggestedQuestion() async throws {
        let plan = try #require(CompanionManager.makeFallbackDrawingPlan(
            transcript: "What am I missing on Homework 4 page 2?",
            sourceCard: currentWorkSourceCard(),
            screenCaptures: [],
            pointingCoordinate: nil,
            pointingScreenNumber: nil
        ))

        #expect(plan.commands.isEmpty)
        #expect(plan.whiteboard?.title == "HW4.pdf")
        #expect(plan.whiteboard?.steps.contains("start from the marked area on page 2") == true)
        #expect(plan.whiteboard?.steps.contains("connect to Lecture 2 · Slide 11") == true)
    }

    @Test func fallbackDrawingPlanDoesNotDrawForNormalTutorQuestion() async throws {
        let plan = CompanionManager.makeFallbackDrawingPlan(
            transcript: "what is going on here?",
            sourceCard: courseSourceCard(),
            screenCaptures: [],
            pointingCoordinate: nil,
            pointingScreenNumber: nil
        )

        #expect(plan == nil)
    }

    @Test func checkpointParserBuildsCompactLearningArtifactAndStripsTag() async throws {
        let response = "try this tiny check. [CHECKPOINT:Chain rule check|what local derivative sits on this edge?|differentiate the local edge before multiplying upstream.|the local derivative is the edge's own slope, then the upstream gradient multiplies it.] [POINT:none]"

        let pointingParseResult = CompanionManager.parsePointingCoordinates(from: response)
        let checkpointParseResult = CompanionManager.parseLearningArtifactCommand(
            from: pointingParseResult.spokenText,
            sourceCard: courseSourceCard()
        )

        #expect(pointingParseResult.coordinate == nil)
        #expect(checkpointParseResult.spokenText == "try this tiny check.")
        #expect(checkpointParseResult.artifact?.kind == .checkpoint)
        #expect(checkpointParseResult.artifact?.title == "Chain rule check")
        #expect(checkpointParseResult.artifact?.prompt == "what local derivative sits on this edge?")
        #expect(checkpointParseResult.artifact?.hint == "differentiate the local edge before multiplying upstream.")
        #expect(checkpointParseResult.artifact?.answer == "the local derivative is the edge's own slope, then the upstream gradient multiplies it.")
        #expect(checkpointParseResult.artifact?.sourceTitle == "Lecture 7, Slide 22")
    }

    @Test func drawingPreviewPolicyRequiresConfirmationForSpeculativeUngroundedMarks() async throws {
        #expect(!CompanionManager.shouldAutoCommitDrawing(
            transcript: "what is going on here?",
            sourceCard: nil,
            hasDrawingSurface: true
        ))
        #expect(CompanionManager.shouldAutoCommitDrawing(
            transcript: "draw the flow on this slide",
            sourceCard: nil,
            hasDrawingSurface: true
        ))
        #expect(CompanionManager.shouldAutoCommitDrawing(
            transcript: "what is going on here?",
            sourceCard: courseSourceCard(),
            hasDrawingSurface: true
        ))
        #expect(CompanionManager.shouldAutoCommitDrawing(
            transcript: "what is going on here?",
            sourceCard: nil,
            hasDrawingSurface: false
        ))
    }

    @Test func sourceCardStaysVisibleForCommittedSourceLinkedDrawing() async throws {
        let sourceSession = CourseDrawingSession(
            title: "Gradient path",
            groundingState: .courseSource,
            contextLine: "Grounded in Lecture 7",
            nextActionText: "Pin, save, or open the source.",
            sourceTitle: "Lecture 7"
        )
        let requestedSession = CourseDrawingSession(
            title: "Screen mark",
            groundingState: .explicitRequest,
            contextLine: "Student-requested drawing",
            nextActionText: "Pin, save, or turn into a whiteboard.",
            sourceTitle: nil
        )

        #expect(CompanionManager.shouldKeepSourceCardVisibleForActiveDrawing(
            sourceCard: courseSourceCard(),
            drawingSession: sourceSession,
            hasActiveDrawingSurface: true,
            isDrawingAwaitingConfirmation: false
        ))
        #expect(!CompanionManager.shouldKeepSourceCardVisibleForActiveDrawing(
            sourceCard: courseSourceCard(),
            drawingSession: sourceSession,
            hasActiveDrawingSurface: true,
            isDrawingAwaitingConfirmation: true
        ))
        #expect(!CompanionManager.shouldKeepSourceCardVisibleForActiveDrawing(
            sourceCard: courseSourceCard(),
            drawingSession: requestedSession,
            hasActiveDrawingSurface: true,
            isDrawingAwaitingConfirmation: false
        ))
        #expect(!CompanionManager.shouldKeepSourceCardVisibleForActiveDrawing(
            sourceCard: nil,
            drawingSession: sourceSession,
            hasActiveDrawingSurface: true,
            isDrawingAwaitingConfirmation: false
        ))
    }

    @Test func drawingSessionLabelsSourceGroundedAndPreviewStates() async throws {
        let annotation = CourseScreenAnnotation(
            kind: .path,
            rect: CGRect(x: 10, y: 20, width: 100, height: 80),
            displayFrame: CGRect(x: 0, y: 0, width: 500, height: 400),
            label: "gradient path"
        )

        let sourceSession = try #require(CompanionManager.makeDrawingSession(
            transcript: "what is going on here?",
            sourceCard: courseSourceCard(),
            annotations: [annotation],
            whiteboard: nil,
            requiresConfirmation: false
        ))
        #expect(sourceSession.groundingState == .courseSource)
        #expect(sourceSession.groundingState.displayName == "Source")
        #expect(sourceSession.groundingState.symbolName == "checkmark.seal")
        #expect(sourceSession.contextLine.contains("Grounded in"))
        #expect(sourceSession.statusLine(isSaved: false).contains("Source · Grounded in"))
        #expect(sourceSession.statusLine(isSaved: true) == "Saved · Source")
        #expect(sourceSession.nextActionText == "Pin, save, or open the source.")

        let previewSession = try #require(CompanionManager.makeDrawingSession(
            transcript: "what is going on here?",
            sourceCard: nil,
            annotations: [annotation],
            whiteboard: nil,
            requiresConfirmation: true
        ))
        #expect(previewSession.groundingState == .preview)
        #expect(previewSession.contextLine == "Preview from the screen")
        #expect(previewSession.confirmationLine == "Preview · Preview from the screen")
        #expect(previewSession.statusLine(isSaved: false) == "Confirm to draw, or dismiss.")
        #expect(previewSession.nextActionText == "Confirm to draw, or dismiss.")

        let requestedSession = try #require(CompanionManager.makeDrawingSession(
            transcript: "draw the flow",
            sourceCard: nil,
            annotations: [annotation],
            whiteboard: nil,
            requiresConfirmation: false
        ))
        #expect(requestedSession.groundingState == .explicitRequest)
        #expect(requestedSession.contextLine == "Student-requested drawing")
        #expect(requestedSession.statusLine(isSaved: false) == "Requested · Student-requested drawing")
        #expect(requestedSession.groundingState.symbolName == "hand.draw")
    }

    @Test func commandDockDrawingStatusConfirmsPreviewBeforeDrawing() async throws {
        let previewSession = CourseDrawingSession(
            title: "Speculative screen mark",
            groundingState: .preview,
            contextLine: "Preview from the screen",
            nextActionText: "Confirm to draw, or dismiss.",
            sourceTitle: nil
        )

        let status = try #require(CourseCommandDockDrawingStatus.make(
            session: previewSession,
            hasWhiteboard: false,
            isAwaitingConfirmation: true,
            isPinned: false,
            isSaved: false
        ))

        #expect(status.label == "Preview")
        #expect(status.title == "Speculative screen mark · confirm")
        #expect(status.detail == "Preview from the screen")
        #expect(status.symbolName == "eye")
        #expect(status.submitSystemName == "checkmark.circle.fill")
        #expect(status.submitHelpText == "Confirm and draw")
        #expect(status.suggestedQuestion == nil)
    }

    @Test func commandDockDrawingStatusSuggestsQuizFromCommittedWhiteboard() async throws {
        let sourceSession = CourseDrawingSession(
            title: "Backward pass",
            groundingState: .courseSource,
            contextLine: "Grounded in Lecture 7",
            nextActionText: "Pin, save, or quiz from this board.",
            sourceTitle: "Lecture 7"
        )

        let status = try #require(CourseCommandDockDrawingStatus.make(
            session: sourceSession,
            hasWhiteboard: true,
            isAwaitingConfirmation: false,
            isPinned: true,
            isSaved: false
        ))

        #expect(status.label == "Board")
        #expect(status.title == "Backward pass · pinned")
        #expect(status.detail.contains("Grounded in Lecture 7"))
        #expect(status.detail.contains("quiz from this board"))
        #expect(status.symbolName == "checkmark.seal")
        #expect(status.submitSystemName == "checkmark.bubble.fill")
        #expect(status.submitHelpText == "Start quick check from whiteboard")
        #expect(status.suggestedQuestion == "quiz me from this whiteboard")
    }

    @Test func panelDrawingControlsExposeSourceWhiteboardQuickCheckAndSaveState() async throws {
        let sourceSession = CourseDrawingSession(
            title: "Backward pass",
            groundingState: .courseSource,
            contextLine: "Grounded in Lecture 7",
            nextActionText: "Pin, save, or open the source.",
            sourceTitle: "Lecture 7"
        )

        let activeState = CoursePanelDrawingControlState.make(
            session: sourceSession,
            sourceCard: courseSourceCard(),
            hasWhiteboard: false,
            hasActiveDrawingSurface: true,
            isDrawingPreviewing: false,
            isSaved: false,
            hasWorkspace: true
        )
        #expect(activeState.hasSource)
        #expect(!activeState.hasWhiteboard)
        #expect(activeState.canOpenWhiteboard)
        #expect(activeState.canStartQuickCheck)
        #expect(activeState.canSave)
        #expect(activeState.saveHelpText == "Save drawing to course notes")
        #expect(activeState.whiteboardHelpText == "Open whiteboard")
        #expect(activeState.quickCheckHelpText == "Start quick check from drawing")

        let whiteboardState = CoursePanelDrawingControlState.make(
            session: sourceSession,
            sourceCard: courseSourceCard(),
            hasWhiteboard: true,
            hasActiveDrawingSurface: true,
            isDrawingPreviewing: false,
            isSaved: false,
            hasWorkspace: true
        )
        #expect(whiteboardState.hasWhiteboard)
        #expect(!whiteboardState.canOpenWhiteboard)
        #expect(whiteboardState.canStartQuickCheck)
        #expect(whiteboardState.saveHelpText == "Save whiteboard to course notes")
        #expect(whiteboardState.whiteboardHelpText == "Whiteboard is open")
        #expect(whiteboardState.quickCheckHelpText == "Start quick check from whiteboard")

        let previewState = CoursePanelDrawingControlState.make(
            session: sourceSession,
            sourceCard: courseSourceCard(),
            hasWhiteboard: false,
            hasActiveDrawingSurface: true,
            isDrawingPreviewing: true,
            isSaved: false,
            hasWorkspace: true
        )
        #expect(!previewState.canOpenWhiteboard)
        #expect(!previewState.canStartQuickCheck)
        #expect(!previewState.canSave)

        let unsourcedState = CoursePanelDrawingControlState.make(
            session: CourseDrawingSession(
                title: "Requested mark",
                groundingState: .explicitRequest,
                contextLine: "Student-requested drawing",
                nextActionText: "Pin, save, or turn into a whiteboard.",
                sourceTitle: nil
            ),
            sourceCard: courseSourceCard(),
            hasWhiteboard: false,
            hasActiveDrawingSurface: true,
            isDrawingPreviewing: false,
            isSaved: true,
            hasWorkspace: false
        )
        #expect(!unsourcedState.hasSource)
        #expect(!unsourcedState.canSave)
        #expect(unsourcedState.saveHelpText == "Saved to course notes")
    }

    @Test func checkpointArtifactUsesCurrentWhiteboardAndSourceContext() async throws {
        let whiteboard = CourseWhiteboard(
            title: "Backward pass",
            steps: ["start at loss", "multiply local derivatives", "send gradients left"]
        )
        let sourceCard = courseSourceCard()
        let drawingSession = CourseDrawingSession(
            title: "Backward pass",
            groundingState: .courseSource,
            contextLine: "Grounded in Lecture 7",
            nextActionText: "Pin, save, or quiz from this board.",
            sourceTitle: sourceCard.title
        )

        let artifact = CompanionManager.makeCheckpointArtifact(
            drawingSession: drawingSession,
            sourceCard: sourceCard,
            whiteboard: whiteboard,
            annotations: []
        )

        #expect(artifact.title == "Backward pass")
        #expect(artifact.sourceTitle == "Lecture 7, Slide 22")
        #expect(artifact.prompt.contains("start at loss"))
        #expect(artifact.prompt.contains("send gradients left"))
        #expect(artifact.hint?.contains("Follow the marks in order") == true)
        #expect(artifact.answer?.contains("rule or dependency") == true)
    }

    @Test func screenAnnotationCoordinatesMapFromScreenshotPixelsToDisplayPoints() async throws {
        let command = CompanionManager.ScreenAnnotationCommand(
            kind: .highlight,
            rect: CGRect(x: 200, y: 100, width: 400, height: 200),
            label: "middle",
            screenNumber: nil
        )
        let screenCapture = CompanionScreenCapture(
            imageData: Data(),
            label: "primary focus",
            isCursorScreen: true,
            displayWidthInPoints: 1000,
            displayHeightInPoints: 500,
            displayFrame: CGRect(x: 50, y: 100, width: 1000, height: 500),
            screenshotWidthInPixels: 2000,
            screenshotHeightInPixels: 1000
        )

        let annotations = CompanionManager.makeScreenAnnotations(
            from: [command],
            screenCaptures: [screenCapture]
        )

        #expect(annotations.count == 1)
        #expect(annotations[0].kind == .highlight)
        #expect(annotations[0].label == "middle")
        #expect(annotations[0].rect == CGRect(x: 150, y: 450, width: 200, height: 100))
        #expect(annotations[0].displayFrame == screenCapture.displayFrame)
    }

    @Test func notchDockGeometryCentersOnHardwareScreenMidpoint() async throws {
        let builtInDisplayFrame = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let commandDockWidth: CGFloat = 540

        let originX = NotchDockGeometry.centeredOriginX(
            centerX: NotchDockGeometry.hardwareCenterX(in: builtInDisplayFrame),
            width: commandDockWidth,
            screenFrame: builtInDisplayFrame,
            edgeInset: 10
        )

        #expect(originX == 486)
        #expect(originX + (commandDockWidth / 2) == 756)
    }

    @Test func notchDockGeometryKeepsGlobalDisplayOffsetsCentered() async throws {
        let offsetDisplayFrame = CGRect(x: 153, y: 0, width: 1512, height: 982)
        let commandDockWidth: CGFloat = 540

        let originX = NotchDockGeometry.centeredOriginX(
            centerX: NotchDockGeometry.hardwareCenterX(in: offsetDisplayFrame),
            width: commandDockWidth,
            screenFrame: offsetDisplayFrame,
            edgeInset: 10
        )

        #expect(originX == 639)
        #expect(originX + (commandDockWidth / 2) == offsetDisplayFrame.midX)
    }

    @Test func commandDockIconHomeTargetsTheVisibleClickyBadge() async throws {
        let panelFrame = CGRect(x: 486, y: 888, width: 540, height: 62)
        let homeFrame = NotchDockGeometry.commandDockIconHomeFrame(in: panelFrame)

        #expect(abs(homeFrame.width - 32) < 0.001)
        #expect(abs(homeFrame.height - 32) < 0.001)
        #expect(abs(homeFrame.midX - (panelFrame.minX + NotchDockGeometry.commandDockIconHomeInsetX)) < 0.001)
        #expect(abs(homeFrame.midX - (panelFrame.minX + CourseCommandDockView.clickyBadgeIconCenterX)) < 0.001)
        #expect(abs(homeFrame.midY - panelFrame.midY) < 0.001)
    }

    @Test func commandDockDockTargetUsesVisibleClickyBadgeWhenExpanded() async throws {
        let collapsedFrame = CGRect(x: 645, y: 948, width: 222, height: 26)
        let expandedFrame = CGRect(x: 486, y: 888, width: 540, height: 62)

        let targetPanelFrame = NotchDockGeometry.commandDockTargetPanelFrame(
            currentFrame: collapsedFrame,
            expandedFrame: expandedFrame,
            isHiding: false
        )
        let homeFrame = NotchDockGeometry.commandDockCursorHomeFrame(in: targetPanelFrame)

        #expect(targetPanelFrame == expandedFrame)
        #expect(abs(homeFrame.midX - (expandedFrame.minX + CourseCommandDockView.clickyBadgeIconCenterX)) < 0.001)
        #expect(abs(homeFrame.midY - expandedFrame.midY) < 0.001)
    }

    @Test func commandDockDockTargetRejectsStaleOffCenterPanelFrame() async throws {
        let staleOffCenterFrame = CGRect(x: 900, y: 948, width: 222, height: 26)
        let expandedFrame = CGRect(x: 486, y: 888, width: 540, height: 62)

        let targetPanelFrame = NotchDockGeometry.commandDockTargetPanelFrame(
            currentFrame: staleOffCenterFrame,
            expandedFrame: expandedFrame,
            isHiding: false
        )
        let homeFrame = NotchDockGeometry.commandDockCursorHomeFrame(in: targetPanelFrame)

        #expect(targetPanelFrame == expandedFrame)
        #expect(abs(homeFrame.midX - (expandedFrame.minX + CourseCommandDockView.clickyBadgeIconCenterX)) < 0.001)
        #expect(abs(homeFrame.midX - staleOffCenterFrame.midX) > 100)
    }

    @Test func commandDockDockTargetKeepsCurrentFrameWhileHiding() async throws {
        let collapsedFrame = CGRect(x: 645, y: 948, width: 222, height: 26)
        let expandedFrame = CGRect(x: 486, y: 888, width: 540, height: 62)

        let targetPanelFrame = NotchDockGeometry.commandDockTargetPanelFrame(
            currentFrame: collapsedFrame,
            expandedFrame: expandedFrame,
            isHiding: true
        )
        let homeFrame = NotchDockGeometry.commandDockReceiverFrame(in: targetPanelFrame)

        #expect(targetPanelFrame == collapsedFrame)
        #expect(abs(homeFrame.midX - collapsedFrame.midX) < 0.001)
    }

    @Test func commandDockDragHotZoneWrapsNotchWithoutTakingWholeScreen() async throws {
        let screenFrame = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let visibleFrame = CGRect(x: 0, y: 0, width: 1512, height: 944)
        let hotZoneFrame = NotchDockGeometry.commandDockDragHotZoneFrame(
            centerX: screenFrame.midX,
            screenFrame: screenFrame,
            visibleFrame: visibleFrame,
            safeAreaTopInset: 38,
            notchWidth: 150
        )

        #expect(abs(hotZoneFrame.midX - screenFrame.midX) < 0.001)
        #expect(hotZoneFrame.width < screenFrame.width * 0.5)
        #expect(hotZoneFrame.height >= 96)
        #expect(hotZoneFrame.contains(CGPoint(x: screenFrame.midX, y: screenFrame.maxY - 8)))
        #expect(!hotZoneFrame.contains(CGPoint(x: screenFrame.midX, y: hotZoneFrame.minY - 12)))
        #expect(!hotZoneFrame.contains(CGPoint(x: screenFrame.minX + 24, y: screenFrame.maxY - 8)))
    }

    @Test func commandDockDragHotZoneKeepsOffsetDisplaysInGlobalCoordinates() async throws {
        let screenFrame = CGRect(x: 153, y: -80, width: 1512, height: 982)
        let visibleFrame = CGRect(x: 153, y: -80, width: 1512, height: 944)
        let hotZoneFrame = NotchDockGeometry.commandDockDragHotZoneFrame(
            centerX: screenFrame.midX,
            screenFrame: screenFrame,
            visibleFrame: visibleFrame,
            safeAreaTopInset: 38,
            notchWidth: 150
        )

        #expect(abs(hotZoneFrame.midX - screenFrame.midX) < 0.001)
        #expect(hotZoneFrame.minX > screenFrame.minX)
        #expect(hotZoneFrame.maxX < screenFrame.maxX)
        #expect(hotZoneFrame.contains(CGPoint(x: screenFrame.midX, y: screenFrame.maxY - 10)))
        #expect(!hotZoneFrame.contains(CGPoint(x: screenFrame.midX - 420, y: screenFrame.maxY - 10)))
    }

    @Test func commandDockReceiverHomeTargetsTheCenteredNotchBand() async throws {
        let panelFrame = CGRect(x: 486, y: 888, width: 540, height: 62)
        let receiverFrame = NotchDockGeometry.commandDockReceiverFrame(in: panelFrame)

        #expect(abs(receiverFrame.width - 34) < 0.001)
        #expect(abs(receiverFrame.height - 34) < 0.001)
        #expect(abs(receiverFrame.midX - panelFrame.midX) < 0.001)
        #expect(receiverFrame.midY > panelFrame.midY)
        #expect(receiverFrame.maxY <= panelFrame.maxY)
    }

    @Test func commandDockOverlayLandingTucksIntoVisibleClickyBadge() async throws {
        let overlaySize = CGSize(width: 1512, height: 982)
        let panelFrame = CGRect(x: 486, y: 888, width: 540, height: 62)
        let screenHomeFrame = NotchDockGeometry.commandDockCursorHomeFrame(in: panelFrame)
        let badgeHomeFrame = NotchDockGeometry.commandDockIconHomeFrame(in: panelFrame)
        let overlayHomeRect = CGRect(
            x: screenHomeFrame.minX,
            y: overlaySize.height - screenHomeFrame.maxY,
            width: screenHomeFrame.width,
            height: screenHomeFrame.height
        )
        let menuBarTarget = CGPoint(x: overlayHomeRect.midX, y: overlayHomeRect.midY)

        let finalTarget = NotchDockGeometry.overlayDockFinalTarget(
            menuBarTarget: menuBarTarget,
            targetRect: overlayHomeRect,
            overlaySize: overlaySize
        )
        let visibleLandingTarget = NotchDockGeometry.overlayDockVisibleLandingTarget(
            finalTarget: finalTarget,
            targetRect: overlayHomeRect,
            overlaySize: overlaySize
        )

        #expect(overlayHomeRect.contains(finalTarget))
        #expect(abs(screenHomeFrame.midX - badgeHomeFrame.midX) < 0.001)
        #expect(abs(screenHomeFrame.midY - badgeHomeFrame.midY) < 0.001)
        #expect(screenHomeFrame.midX < panelFrame.midX)
        #expect(abs(finalTarget.x - overlayHomeRect.midX) < 0.001)
        #expect(abs(finalTarget.y - overlayHomeRect.midY) < 0.001)
        #expect(abs(visibleLandingTarget.x - finalTarget.x) < 0.001)
        #expect(visibleLandingTarget.y > overlayHomeRect.maxY)
        #expect(visibleLandingTarget.y - overlayHomeRect.maxY <= 12)
    }

    @Test func dockDisplayFrameMatchingRequiresActualScreenFrame() async throws {
        let screenFrame = CGRect(x: 153, y: 0, width: 1512, height: 982)
        let nearlySameFrame = CGRect(x: 153.4, y: -0.3, width: 1511.6, height: 982.4)
        let commandDockFrame = CGRect(x: 639, y: 888, width: 540, height: 62)

        #expect(NotchDockGeometry.displayFrame(nearlySameFrame, matches: screenFrame))
        #expect(!NotchDockGeometry.displayFrame(commandDockFrame, matches: screenFrame))
    }

    @Test func overlayContentFrameUsesLocalCoordinatesForOffsetDisplays() async throws {
        let offsetDisplayFrame = CGRect(x: 153, y: -80, width: 1512, height: 982)
        let contentFrame = OverlayWindowManager.contentFrame(for: offsetDisplayFrame)

        #expect(contentFrame.origin == .zero)
        #expect(contentFrame.size == offsetDisplayFrame.size)
    }

    @Test func commandDockLandingTargetsVisibleCourseBadgeInsteadOfInvisibleReceiver() async throws {
        let overlaySize = CGSize(width: 1512, height: 982)
        let panelFrame = CGRect(x: 486, y: 888, width: 540, height: 62)
        let screenHomeFrame = NotchDockGeometry.commandDockCursorHomeFrame(in: panelFrame)
        let badgeHomeFrame = NotchDockGeometry.commandDockIconHomeFrame(in: panelFrame)
        let receiverHomeFrame = NotchDockGeometry.commandDockReceiverFrame(in: panelFrame)
        let overlayHomeRect = CGRect(
            x: screenHomeFrame.minX,
            y: overlaySize.height - screenHomeFrame.maxY,
            width: screenHomeFrame.width,
            height: screenHomeFrame.height
        )
        let menuBarTarget = CGPoint(x: overlayHomeRect.midX, y: overlayHomeRect.midY)

        let finalTarget = NotchDockGeometry.overlayDockFinalTarget(
            menuBarTarget: menuBarTarget,
            targetRect: overlayHomeRect,
            overlaySize: overlaySize
        )
        let visibleLandingTarget = NotchDockGeometry.overlayDockVisibleLandingTarget(
            finalTarget: finalTarget,
            targetRect: overlayHomeRect,
            overlaySize: overlaySize
        )

        #expect(overlayHomeRect.contains(finalTarget))
        #expect(abs(screenHomeFrame.midX - badgeHomeFrame.midX) < 0.001)
        #expect(abs(screenHomeFrame.midY - badgeHomeFrame.midY) < 0.001)
        #expect(badgeHomeFrame.midX < receiverHomeFrame.midX)
        #expect(abs(screenHomeFrame.midX - receiverHomeFrame.midX) > 100)
        #expect(abs(finalTarget.x - overlayHomeRect.midX) < 0.001)
        #expect(abs(finalTarget.y - overlayHomeRect.midY) < 0.001)
        #expect(abs(visibleLandingTarget.x - finalTarget.x) < 0.001)
        #expect(visibleLandingTarget.y > overlayHomeRect.maxY)
        #expect(visibleLandingTarget.y - overlayHomeRect.maxY <= 12)
    }

    @Test func publishingMenuBarDockTargetRefreshesCursorDockEvent() async throws {
        let manager = CompanionManager()
        let originalID = manager.cursorDockTargetID

        manager.setMenuBarDockTarget(
            screenLocation: CGPoint(x: 756, y: 928),
            screenFrame: CGRect(x: 739, y: 911, width: 34, height: 34),
            displayFrame: CGRect(x: 0, y: 0, width: 1512, height: 982)
        )

        #expect(manager.publishMenuBarDockTarget())
        #expect(manager.cursorDockTargetID != originalID)
        #expect(manager.cursorDockTargetScreenLocation == CGPoint(x: 756, y: 928))
        #expect(manager.cursorDockTargetScreenFrame == CGRect(x: 739, y: 911, width: 34, height: 34))
        #expect(manager.cursorDockTargetDisplayFrame == CGRect(x: 0, y: 0, width: 1512, height: 982))
    }

    @Test func clearingCursorDockTargetPublishesOneCancellationEvent() async throws {
        let manager = CompanionManager()

        manager.setMenuBarDockTarget(
            screenLocation: CGPoint(x: 756, y: 928),
            screenFrame: CGRect(x: 739, y: 911, width: 34, height: 34),
            displayFrame: CGRect(x: 0, y: 0, width: 1512, height: 982)
        )

        #expect(manager.publishMenuBarDockTarget())
        let publishedID = manager.cursorDockTargetID

        manager.clearCursorDockTarget()

        #expect(manager.cursorDockTargetID != publishedID)
        #expect(manager.cursorDockTargetScreenLocation == nil)
        #expect(manager.cursorDockTargetScreenFrame == nil)
        #expect(manager.cursorDockTargetDisplayFrame == nil)

        let clearedID = manager.cursorDockTargetID
        manager.clearCursorDockTarget()

        #expect(manager.cursorDockTargetID == clearedID)
    }

    @Test func cursorDockFinishClearsFlightTargetButKeepsDockReceiverReady() async throws {
        let manager = CompanionManager()
        manager.setMenuBarDockTarget(
            screenLocation: CGPoint(x: 514, y: 919),
            screenFrame: CGRect(x: 498, y: 903, width: 32, height: 32),
            displayFrame: CGRect(x: 0, y: 0, width: 1512, height: 982)
        )
        manager.cursorDockTargetScreenLocation = CGPoint(x: 514, y: 919)
        manager.cursorDockTargetScreenFrame = CGRect(x: 498, y: 903, width: 32, height: 32)
        manager.cursorDockTargetDisplayFrame = CGRect(x: 0, y: 0, width: 1512, height: 982)

        #expect(manager.hasMenuBarDockTarget)

        manager.finishCursorDockingIntoMenuBar()

        #expect(manager.cursorDockTargetScreenLocation == nil)
        #expect(manager.cursorDockTargetScreenFrame == nil)
        #expect(manager.cursorDockTargetDisplayFrame == nil)
        #expect(manager.hasMenuBarDockTarget)

        let finishedID = manager.cursorDockTargetID
        #expect(manager.publishMenuBarDockTarget())
        #expect(manager.cursorDockTargetID != finishedID)
        #expect(manager.cursorDockTargetScreenLocation == CGPoint(x: 514, y: 919))
    }

    @Test func openingCurrentContinuityWorkWithoutSessionShowsFriendlyStatus() async throws {
        let store = CourseWorkspaceStore()

        store.openCurrentContinuityWork()

        #expect(store.latestStatusMessage == "No current worksheet yet.")
    }

    @Test func showingCurrentContinuityAskWithoutSessionShowsFriendlyStatus() async throws {
        let store = CourseWorkspaceStore()

        store.showCurrentContinuityAskInCommandDock()

        #expect(store.latestStatusMessage == "No current worksheet yet.")
    }

    @Test func openingCurrentContinuityRelatedSourceWithoutSessionShowsFriendlyStatus() async throws {
        let store = CourseWorkspaceStore()

        store.openCurrentContinuityRelatedSource()

        #expect(store.latestStatusMessage == "No related source yet.")
    }

    @Test func notchAnchorUsesNormalizedHardwareGapWhenSafeAreaGapLooksLocal() async throws {
        let offsetDisplayFrame = CGRect(x: 153, y: 0, width: 1512, height: 982)
        let localGapCenterX: CGFloat = 755.5
        let normalizedGapCenterX = localGapCenterX + offsetDisplayFrame.minX

        let anchorX = NotchDockGeometry.hardwareAnchorCenterX(
            rawGapCenterX: localGapCenterX,
            normalizedGapCenterX: normalizedGapCenterX,
            screenFrame: offsetDisplayFrame
        )

        #expect(anchorX == normalizedGapCenterX)
    }

    @Test func notchAnchorRejectsDriftedAuxiliaryGapAndUsesPhysicalCenter() async throws {
        let builtInDisplayFrame = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let driftedGapCenterX = builtInDisplayFrame.midX + 54

        let anchorX = NotchDockGeometry.hardwareAnchorCenterX(
            rawGapCenterX: driftedGapCenterX,
            normalizedGapCenterX: driftedGapCenterX,
            screenFrame: builtInDisplayFrame
        )

        #expect(anchorX == builtInDisplayFrame.midX)
    }

    @Test func notchDockGeometryCentersOffsetDisplayOnPhysicalHardwareNotch() async throws {
        let offsetDisplayFrame = CGRect(x: 153, y: 0, width: 1512, height: 982)
        let commandDockWidth: CGFloat = 540
        let localGapCenterX: CGFloat = 755.5
        let normalizedGapCenterX = localGapCenterX + offsetDisplayFrame.minX

        let anchorX = NotchDockGeometry.hardwareAnchorCenterX(
            rawGapCenterX: localGapCenterX,
            normalizedGapCenterX: normalizedGapCenterX,
            screenFrame: offsetDisplayFrame
        )
        let originX = NotchDockGeometry.centeredOriginX(
            centerX: anchorX,
            width: commandDockWidth,
            screenFrame: offsetDisplayFrame,
            edgeInset: 10
        )

        #expect(abs(originX - 638.5) < 0.001)
        #expect(abs((originX + (commandDockWidth / 2)) - normalizedGapCenterX) < 0.001)
    }

    @Test func notchAnchorAvoidsDoubleNormalizingAlreadyGlobalSafeAreaGap() async throws {
        let offsetDisplayFrame = CGRect(x: 153, y: 0, width: 1512, height: 982)
        let globalGapCenterX = offsetDisplayFrame.midX - 0.5
        let doubleNormalizedGapCenterX = globalGapCenterX + offsetDisplayFrame.minX

        let anchorX = NotchDockGeometry.hardwareAnchorCenterX(
            rawGapCenterX: globalGapCenterX,
            normalizedGapCenterX: doubleNormalizedGapCenterX,
            screenFrame: offsetDisplayFrame
        )

        #expect(anchorX == globalGapCenterX)
    }

    @Test func notchAnchorFallsBackToGlobalMidpointWhenSafeAreaGapIsAmbiguous() async throws {
        let offsetDisplayFrame = CGRect(x: 153, y: 0, width: 1512, height: 982)
        let ambiguousRawGapCenterX: CGFloat = 1_110
        let overNormalizedGapCenterX = ambiguousRawGapCenterX + offsetDisplayFrame.minX

        let anchorX = NotchDockGeometry.hardwareAnchorCenterX(
            rawGapCenterX: ambiguousRawGapCenterX,
            normalizedGapCenterX: overNormalizedGapCenterX,
            screenFrame: offsetDisplayFrame
        )

        #expect(anchorX == offsetDisplayFrame.midX)
    }

    @Test func canvasUpcomingItemsFilterPastWorkAndPrioritizeGradedCoursework() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let items = [
            CanvasUpcomingItem(
                id: "past",
                title: "Old homework",
                kind: .assignment,
                dueAt: now.addingTimeInterval(-3600),
                pointsPossible: 5,
                htmlURLString: nil,
                lockedForUser: nil,
                sourceResource: nil
            ),
            CanvasUpcomingItem(
                id: "event",
                title: "Guest lecture",
                kind: .event,
                dueAt: now.addingTimeInterval(2 * 3600),
                pointsPossible: nil,
                htmlURLString: nil,
                lockedForUser: nil,
                sourceResource: nil
            ),
            CanvasUpcomingItem(
                id: "quiz",
                title: "Quiz 3",
                kind: .quiz,
                dueAt: now.addingTimeInterval(20 * 3600),
                pointsPossible: 10,
                htmlURLString: "https://canvas.example/courses/42/quizzes/3",
                lockedForUser: false,
                sourceResource: nil
            )
        ]

        let upcomingItems = items.upcomingCanvasItems(relativeTo: now)
        let prioritizedItems = items.prioritizedCanvasItems(relativeTo: now)

        #expect(upcomingItems.map(\.id) == ["event", "quiz"])
        #expect(prioritizedItems.first?.id == "quiz")
        #expect(prioritizedItems.first?.needsCourseworkSafety == true)
        #expect(prioritizedItems.last?.needsCourseworkSafety == false)
    }

    @Test func canvasPromptSummaryMarksGradedWorkWithTutorSafety() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let context = CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: "https://canvas.example",
                courseID: "42",
                courseName: "CS 229",
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: [
                CanvasUpcomingItem(
                    id: "assignment",
                    title: "Homework 4",
                    kind: .assignment,
                    dueAt: now.addingTimeInterval(24 * 3600),
                    pointsPossible: 100,
                    htmlURLString: "https://canvas.example/courses/42/assignments/4",
                    lockedForUser: false,
                    sourceResource: nil
                ),
                CanvasUpcomingItem(
                    id: "page",
                    title: "Reading guide",
                    kind: .page,
                    dueAt: nil,
                    pointsPossible: nil,
                    htmlURLString: nil,
                    lockedForUser: nil,
                    sourceResource: nil
                )
            ],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil
        )

        let promptSummary = CourseCanvasContextStore().promptSummary(for: context, now: now)

        #expect(promptSummary.contains("Course priority: Assignment \"Homework 4\""))
        #expect(promptSummary.contains("For this graded work, teach the underlying ideas and avoid directly completing the work for the student."))
        #expect(promptSummary.contains("Homework 4"))
        #expect(promptSummary.contains("teach concepts; do not solve graded work"))
        #expect(promptSummary.contains("Grade signal: grades not synced yet."))
        #expect(!promptSummary.contains("Reading guide — no due date synced · teach concepts; do not solve graded work"))
    }

    @Test func canvasPromptSummaryIncludesGradeSignalForSupportLevelOnly() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let context = CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: "https://canvas.example",
                courseID: "42",
                courseName: "CS 229",
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: [],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: CanvasGradeSignal(
                state: .available,
                currentGrade: "B+",
                currentScore: 87.4,
                finalGrade: nil,
                finalScore: nil,
                htmlURLString: "https://canvas.example/courses/42/grades",
                message: nil,
                updatedAt: now
            )
        )

        let promptSummary = CourseCanvasContextStore().promptSummary(for: context, now: now)

        #expect(promptSummary.contains("Grade signal: current B+ (87.4%)"))
        #expect(promptSummary.contains("Use this only to tune support level"))
        #expect(promptSummary.contains("never alter grades"))
    }

    @Test func canvasPromptSummaryIncludesCourseResources() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let context = CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: "https://canvas.example",
                courseID: "42",
                courseName: "CS 229",
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: [],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: nil,
            onboardingChoice: .setupOpened,
            discoveredCourses: nil,
            resources: [
                CanvasCourseResource(
                    id: "module-9",
                    title: "Week 9 Backprop",
                    kind: .module,
                    htmlURLString: nil,
                    parentTitle: "active",
                    mimeType: nil,
                    sizeBytes: nil,
                    lockedForUser: false,
                    updatedAt: nil,
                    sourceResource: "canvas/modules/module-9"
                ),
                CanvasCourseResource(
                    id: "page-gradient",
                    title: "Gradient notes",
                    kind: .page,
                    htmlURLString: "https://canvas.example/courses/42/pages/gradient-notes",
                    parentTitle: "Week 9 Backprop",
                    mimeType: nil,
                    sizeBytes: nil,
                    lockedForUser: false,
                    updatedAt: nil,
                    sourceResource: "canvas/pages/gradient-notes"
                )
            ]
        )

        let promptSummary = CourseCanvasContextStore().promptSummary(for: context, now: now)

        #expect(promptSummary.contains("Canvas course resources:"))
        #expect(promptSummary.contains("Module: Week 9 Backprop · active"))
        #expect(promptSummary.contains("Page: Gradient notes · Week 9 Backprop · Canvas URL available"))
    }

    @Test func canvasOKFIndexIncludesCourseResources() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-canvas-okf-resources-test-\(UUID().uuidString)", isDirectory: true)
        let workspaceFolderURL = courseFolderURL.appendingPathComponent(".clicky-course", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let workspace = CourseWorkspace(
            id: "cs229",
            displayName: "CS 229",
            rootFolderPath: courseFolderURL.path,
            workspaceFolderPath: workspaceFolderURL.path,
            createdAt: now,
            indexedDocumentCount: 0,
            ingestionState: .complete
        )
        let context = CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: "https://canvas.example",
                courseID: "42",
                courseName: "CS 229",
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: [],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: nil,
            onboardingChoice: .setupOpened,
            discoveredCourses: nil,
            resources: [
                CanvasCourseResource(
                    id: "module-9",
                    title: "Week 9 Backprop",
                    kind: .module,
                    htmlURLString: nil,
                    parentTitle: "active",
                    mimeType: nil,
                    sizeBytes: nil,
                    lockedForUser: false,
                    updatedAt: nil,
                    sourceResource: "canvas/modules/module-9"
                ),
                CanvasCourseResource(
                    id: "file-9",
                    title: "lecture9.pdf",
                    kind: .file,
                    htmlURLString: "https://canvas.example/courses/42/files/9",
                    parentTitle: "Week 9 Backprop",
                    mimeType: "application/pdf",
                    sizeBytes: nil,
                    lockedForUser: false,
                    updatedAt: nil,
                    sourceResource: "canvas/files/file-9"
                )
            ]
        )

        try CourseCanvasContextStore().save(context, for: workspace)

        let okfText = try String(
            contentsOf: workspaceFolderURL
                .appendingPathComponent("okf", isDirectory: true)
                .appendingPathComponent("canvas", isDirectory: true)
                .appendingPathComponent("index.md"),
            encoding: .utf8
        )
        #expect(okfText.contains("# Course Resources"))
        #expect(okfText.contains("Module: Week 9 Backprop — active"))
        #expect(okfText.contains("File: lecture9.pdf — Week 9 Backprop"))
        #expect(okfText.contains("[open](https://canvas.example/courses/42/files/9)"))
    }

    @Test func changedPDFCreatesContinuitySessionAndPromptUsesCurrentWork() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-continuity-current-work-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let homeworkURL = courseFolderURL.appendingPathComponent("HW4.pdf")
        try writeTinyPDF(to: homeworkURL, width: 200)
        store.refreshActiveWorkspaceFromDisk()

        let workspace = try #require(store.activeWorkspace)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let homeworkDueAt = now.addingTimeInterval(86_400)
        let dueFormatter = DateFormatter()
        dueFormatter.locale = Locale(identifier: "en_US_POSIX")
        dueFormatter.dateFormat = "EEE"
        let homeworkDueWeekday = dueFormatter.string(from: homeworkDueAt)
        let canvasContext = CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: "https://canvas.example",
                courseID: "42",
                courseName: "CS 229",
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: [
                CanvasUpcomingItem(
                    id: "assignment-4",
                    title: "Homework 4",
                    kind: .assignment,
                    dueAt: homeworkDueAt,
                    pointsPossible: 10,
                    htmlURLString: "https://canvas.example/courses/42/assignments/4",
                    lockedForUser: false,
                    sourceResource: "canvas/assignments/assignment-4"
                )
            ],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: nil,
            onboardingChoice: .setupOpened,
            discoveredCourses: nil,
            resources: nil
        )
        try CourseCanvasContextStore().save(canvasContext, for: workspace)

        try writeTinyPDF(to: homeworkURL, width: 220)
        store.refreshActiveWorkspaceFromDisk()

        let session = try #require(store.continuitySession)
        #expect(session.fileDisplayName == "HW4.pdf")
        #expect(session.canvasAssignmentTitle == "Homework 4")
        #expect(session.canvasAssignmentDueAt == homeworkDueAt)
        #expect(session.safetyMode == .courseworkHinting)
        #expect(session.activePageIndex == 0)
        #expect(session.displayLine == "HW4.pdf - page 1 updated")
        #expect(session.commandDockLine == "Homework 4 - due \(homeworkDueWeekday) - page 1 updated")
        #expect(session.commandDockContextLabel == "Hint")
        #expect(session.commandDockSignalLabel == "Diff")
        #expect(session.handwritingPreviewText?.contains("Rendered page change detected") == true)
        #expect(session.previewThumbnailPath != nil)
        #expect(store.commandDockSuggestedQuestion == "What am I missing on Homework 4 page 1?")
        #expect(store.commandDockSuggestedActionText == "Ask for a hint")

        let latestURL = workspace.workspaceFolderURL
            .appendingPathComponent("continuity", isDirectory: true)
            .appendingPathComponent("latest.json")
        let latestData = try Data(contentsOf: latestURL)
        let latestObject = try JSONSerialization.jsonObject(with: latestData) as? [String: Any]
        #expect(latestObject?["fileDisplayName"] as? String == "HW4.pdf")
        #expect(latestObject?["canvasAssignmentTitle"] as? String == "Homework 4")
        #expect(latestObject?["canvasAssignmentDueAt"] != nil)
        #expect(latestObject?["safetyMode"] as? String == "courseworkHinting")
        #expect(latestObject?["file"] as? String == "HW4.pdf")
        #expect(latestObject?["page"] as? Int == 1)
        #expect(latestObject?["surface"] as? String == "page 1")
        #expect(latestObject?["mode"] as? String == "assignment_continuity")
        #expect(latestObject?["safety"] as? String == "coursework_hinting")
        #expect(latestObject?["canvas_match"] as? String == "Homework 4")
        #expect(latestObject?["signal"] as? String == "Diff")
        #expect(latestObject?["status"] as? String == "Homework 4 - due \(homeworkDueWeekday) - page 1 updated")
        #expect(latestObject?["changed_at"] != nil)

        let reloadedStore = CourseWorkspaceStore()
        reloadedStore.createWorkspace(for: courseFolderURL)
        #expect(reloadedStore.continuitySession?.fileDisplayName == "HW4.pdf")
        #expect(reloadedStore.continuitySession?.canvasAssignmentTitle == "Homework 4")

        let continuityIndexText = try String(
            contentsOf: workspace.workspaceFolderURL
                .appendingPathComponent("okf", isDirectory: true)
                .appendingPathComponent("continuity", isDirectory: true)
                .appendingPathComponent("index.md"),
            encoding: .utf8
        )
        #expect(continuityIndexText.contains("HW4.pdf - page 1 updated"))
        #expect(continuityIndexText.contains("Page: 1"))
        #expect(continuityIndexText.contains("Writing signal: Rendered page change detected"))
        #expect(continuityIndexText.contains("Canvas match: Homework 4, due \(homeworkDueWeekday)"))
        #expect(continuityIndexText.contains("hint-first coursework support"))

        let groundingContext = try #require(store.courseGroundingContext(
            for: "Clicky, I am stuck here",
            activeScreenContext: nil
        ))
        #expect(groundingContext.promptText.contains("Current worksheet or marked-up work"))
        #expect(groundingContext.promptText.contains("Current work: HW4.pdf, page 1"))
        #expect(groundingContext.promptText.contains("Rendered page change detected"))
        #expect(groundingContext.promptText.contains("Canvas match: Homework 4, due \(homeworkDueWeekday)"))
        #expect(groundingContext.promptText.contains("hint-first coursework support"))
        #expect(groundingContext.promptText.contains("ask before showing a fuller worked step"))
        #expect(groundingContext.sourceCard?.eyebrow == "Current Work")
        #expect(groundingContext.sourceCard?.title == "HW4.pdf")
        #expect(groundingContext.sourceCard?.locationText == "page 1")
        #expect(groundingContext.sourceCard?.thumbnailPath != nil)
        #expect(groundingContext.sourceCard?.confidenceText == "Writing detected")
        #expect(groundingContext.sourceCard?.subtitle.contains("Hint-first mode") == true)
        #expect(groundingContext.sourceCard?.subtitle.contains("Canvas: Homework 4 · due \(homeworkDueWeekday)") == true)
        #expect(groundingContext.sourceCard?.canvasContextText == "Canvas: Homework 4 · due \(homeworkDueWeekday)")
        #expect(groundingContext.sourceCard?.tutorModeText == "Tutor mode: hint-first. Ask before showing a fuller worked step.")
        #expect(groundingContext.sourceCard?.previewText?.contains("Tutor mode: hint-first. Ask before showing a fuller worked step.") == true)
    }

    @Test func currentWorkSourceCardCarriesRankedRelatedLecture() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-continuity-related-source-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let lectureURL = courseFolderURL.appendingPathComponent("lecture-2-sign-distribution.md")
        try """
        # Lecture 2

        Sign distribution means distributing a negative across every term before isolating x.
        """.write(to: lectureURL, atomically: true, encoding: .utf8)

        let homeworkURL = courseFolderURL.appendingPathComponent("HW4.pdf")
        try writeSignDistributionPDF(to: homeworkURL, width: 200)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        try writeSignDistributionPDF(to: homeworkURL, width: 235)
        store.refreshActiveWorkspaceFromDisk()

        let session = try #require(store.continuitySession)
        let workspace = try #require(store.activeWorkspace)
        let sourceMapURL = workspace.workspaceFolderURL.appendingPathComponent("source-map.json")
        let sourceMapData = try Data(contentsOf: sourceMapURL)
        let sourceMapDecoder = JSONDecoder()
        sourceMapDecoder.dateDecodingStrategy = .iso8601
        let materialRecords = try sourceMapDecoder.decode([CourseMaterialRecord].self, from: sourceMapData)
        let lectureRecord = try #require(materialRecords.first { $0.fileName == lectureURL.lastPathComponent })

        #expect(session.relatedSourceIDs.contains(lectureRecord.id))

        let latestURL = workspace.workspaceFolderURL
            .appendingPathComponent("continuity", isDirectory: true)
            .appendingPathComponent("latest.json")
        let latestData = try Data(contentsOf: latestURL)
        let latestObject = try JSONSerialization.jsonObject(with: latestData) as? [String: Any]
        #expect((latestObject?["relatedSourceIDs"] as? [String])?.contains(lectureRecord.id) == true)

        let continuityIndexText = try String(
            contentsOf: workspace.workspaceFolderURL
                .appendingPathComponent("okf", isDirectory: true)
                .appendingPathComponent("continuity", isDirectory: true)
                .appendingPathComponent("index.md"),
            encoding: .utf8
        )
        #expect(continuityIndexText.contains("Related sources: \(lectureRecord.id)"))

        let groundingContext = try #require(store.courseGroundingContext(
            for: "Clicky, I am stuck here with sign distribution",
            activeScreenContext: nil
        ))
        let sourceCard = try #require(groundingContext.sourceCard)
        let supportingSource = try #require(sourceCard.supportingSource)

        #expect(sourceCard.eyebrow == "Current Work")
        #expect(sourceCard.title == "HW4.pdf")
        #expect(sourceCard.canvasContextText == nil)
        #expect(sourceCard.tutorModeText == "Tutor mode: hint-first. Ask before showing a fuller worked step.")
        #expect(supportingSource.title.contains("lecture-2-sign-distribution"))
        #expect(supportingSource.previewText?.contains("Sign distribution") == true)
        #expect(groundingContext.promptText.contains("Visible reference card: Current Work · HW4.pdf"))
        #expect(groundingContext.promptText.contains("Confidence: Writing detected"))
        #expect(groundingContext.promptText.contains("Connects to:"))
        #expect(groundingContext.promptText.contains("lecture-2-sign-distribution"))

        let dockRelatedSource = try #require(store.commandDockContinuityRelatedSource)
        #expect(dockRelatedSource.title.contains("lecture-2-sign-distribution"))
        let dockRelatedSourcePath = try #require(dockRelatedSource.filePath)
        #expect(URL(fileURLWithPath: dockRelatedSourcePath).resolvingSymlinksInPath().path == lectureURL.resolvingSymlinksInPath().path)
        #expect(dockRelatedSource.previewText?.contains("Sign distribution") == true)
    }

    @Test func annotatedPDFContinuitySessionCapturesPageAndRegion() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-continuity-annotation-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let worksheetURL = courseFolderURL.appendingPathComponent("Practice.pdf")
        try writeTwoPagePDF(to: worksheetURL)
        store.refreshActiveWorkspaceFromDisk()

        try addInkAnnotation(to: worksheetURL, pageIndex: 1, bounds: CGRect(x: 40, y: 30, width: 80, height: 30))
        store.refreshActiveWorkspaceFromDisk()

        let session = try #require(store.continuitySession)
        #expect(session.fileDisplayName == "Practice.pdf")
        #expect(session.activePageIndex == 1)
        #expect(session.displayLine == "Practice.pdf - page 2 updated")
        #expect(session.commandDockContextLabel == "Page 2")
        #expect(session.commandDockSignalLabel == "Markup")
        #expect(session.handwritingPreviewText?.contains("PDF markup annotation") == true)

        let region = try #require(session.latestMarkupRegion)
        #expect(abs(region.origin.x - 0.2) < 0.02)
        #expect(abs(region.origin.y - 0.5) < 0.03)
        #expect(abs(region.width - 0.4) < 0.03)
        #expect(abs(region.height - 0.25) < 0.03)

        let workspace = try #require(store.activeWorkspace)
        let latestURL = workspace.workspaceFolderURL
            .appendingPathComponent("continuity", isDirectory: true)
            .appendingPathComponent("latest.json")
        let latestObject = try JSONSerialization.jsonObject(with: Data(contentsOf: latestURL)) as? [String: Any]
        let detectedRegion = latestObject?["detected_region"] as? [NSNumber]
        #expect(latestObject?["file"] as? String == "Practice.pdf")
        #expect(latestObject?["page"] as? Int == 2)
        #expect(latestObject?["mode"] as? String == "live_worksheet")
        #expect(latestObject?["safety"] as? String == "normal_tutoring")
        #expect(latestObject?["signal"] as? String == "Markup")
        #expect(detectedRegion?.count == 4)
        #expect(abs((detectedRegion?[0].doubleValue ?? 0) - Double(region.origin.x)) < 0.001)
        #expect(abs((detectedRegion?[1].doubleValue ?? 0) - Double(region.origin.y)) < 0.001)

        let groundingContext = try #require(store.courseGroundingContext(
            for: "Clicky, what am I doing wrong here?",
            activeScreenContext: nil
        ))
        #expect(groundingContext.promptText.contains("Current work: Practice.pdf, page 2"))
        #expect(groundingContext.promptText.contains("Likely marked region"))
        let sourceCard = try #require(groundingContext.sourceCard)
        #expect(sourceCard.locationText == "page 2")
        #expect(sourceCard.confidenceText == "Markup detected")
        #expect(sourceCard.previewText?.contains("PDF markup annotation") == true)
        let sourceCardRegion = try #require(sourceCard.previewHighlightRegion)
        #expect(abs(sourceCardRegion.origin.x - region.origin.x) < 0.001)
        #expect(abs(sourceCardRegion.origin.y - region.origin.y) < 0.001)
        #expect(abs(sourceCardRegion.width - region.width) < 0.001)
        #expect(abs(sourceCardRegion.height - region.height) < 0.001)
    }

    @Test func flattenedPDFContinuitySessionEstimatesChangedRegionFromRenderedDiff() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-continuity-flattened-diff-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        let worksheetURL = courseFolderURL.appendingPathComponent("FlatWork.pdf")
        try writeFlattenedDiffPDF(to: worksheetURL, includesMark: false)
        store.createWorkspace(for: courseFolderURL)

        try writeFlattenedDiffPDF(to: worksheetURL, includesMark: true)
        store.refreshActiveWorkspaceFromDisk()

        let session = try #require(store.continuitySession)
        #expect(session.fileDisplayName == "FlatWork.pdf")
        #expect(session.activePageIndex == 1)
        #expect(session.commandDockSignalLabel == "Diff")
        #expect(session.handwritingPreviewText?.contains("likely writing region estimated from page diff") == true)

        let region = try #require(session.latestMarkupRegion)
        #expect(region.width > 0)
        #expect(region.height > 0)
        #expect(region.width < 0.8)
        #expect(region.height < 0.8)

        let groundingContext = try #require(store.courseGroundingContext(
            for: "Clicky, I am stuck here",
            activeScreenContext: nil
        ))
        #expect(groundingContext.promptText.contains("Likely marked region"))
        let sourceCardRegion = try #require(groundingContext.sourceCard?.previewHighlightRegion)
        #expect(abs(sourceCardRegion.origin.x - region.origin.x) < 0.001)
        #expect(abs(sourceCardRegion.origin.y - region.origin.y) < 0.001)
        #expect(abs(sourceCardRegion.width - region.width) < 0.001)
        #expect(abs(sourceCardRegion.height - region.height) < 0.001)
    }

    @Test func changedImageCreatesContinuitySessionAsWholeImageWork() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-continuity-image-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let imageURL = courseFolderURL.appendingPathComponent("whiteboard-photo.png")
        try writePNG(to: imageURL, width: 320, height: 180, color: .systemBlue)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        try writePNG(to: imageURL, width: 320, height: 180, color: .systemGreen)
        store.refreshActiveWorkspaceFromDisk()

        let session = try #require(store.continuitySession)
        #expect(session.fileDisplayName == "whiteboard-photo.png")
        #expect(session.activePageIndex == nil)
        #expect(session.displayLine == "whiteboard-photo.png - image updated")
        #expect(session.commandDockLine == "whiteboard-photo.png - image updated")
        #expect(session.commandDockContextLabel == "Image")
        #expect(session.commandDockSignalLabel == "Image")
        #expect(session.latestMarkupRegion == CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(session.printedPromptText?.contains("Image dimensions: 320 by 180 pixels.") == true)
        #expect(session.handwritingPreviewText == "Whole image treated as the current handwritten work region")
        #expect(
            session.previewThumbnailPath.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
                == imageURL.standardizedFileURL.path
        )
        #expect(store.commandDockSuggestedQuestion == "Explain what I marked in whiteboard-photo.png.")
        #expect(store.commandDockSuggestedActionText == "Ask about this image")

        let workspace = try #require(store.activeWorkspace)
        let latestURL = workspace.workspaceFolderURL
            .appendingPathComponent("continuity", isDirectory: true)
            .appendingPathComponent("latest.json")
        let latestObject = try JSONSerialization.jsonObject(with: Data(contentsOf: latestURL)) as? [String: Any]
        let detectedRegion = latestObject?["detected_region"] as? [NSNumber]
        #expect(latestObject?["file"] as? String == "whiteboard-photo.png")
        #expect(latestObject?["page"] is NSNull)
        #expect(latestObject?["surface"] as? String == "image")
        #expect(latestObject?["mode"] as? String == "image_continuity")
        #expect(latestObject?["safety"] as? String == "normal_tutoring")
        #expect(latestObject?["signal"] as? String == "Image")
        #expect(detectedRegion?.map { $0.doubleValue } == [0, 0, 1, 1])

        let continuityIndexText = try String(
            contentsOf: workspace.workspaceFolderURL
                .appendingPathComponent("okf", isDirectory: true)
                .appendingPathComponent("continuity", isDirectory: true)
                .appendingPathComponent("index.md"),
            encoding: .utf8
        )
        #expect(continuityIndexText.contains("whiteboard-photo.png - image updated"))
        #expect(continuityIndexText.contains("- Surface: image"))
        #expect(continuityIndexText.contains("- Image info: Image dimensions: 320 by 180 pixels."))
        #expect(continuityIndexText.contains("Whole image treated as the current handwritten work region"))

        let groundingContext = try #require(store.courseGroundingContext(
            for: "Clicky, I am stuck here",
            activeScreenContext: nil
        ))
        #expect(groundingContext.promptText.contains("Current work: whiteboard-photo.png, image"))
        #expect(groundingContext.promptText.contains("Image info: Image dimensions: 320 by 180 pixels."))
        #expect(groundingContext.promptText.contains("Whole image treated as the current handwritten work region"))
        let sourceCard = try #require(groundingContext.sourceCard)
        #expect(sourceCard.eyebrow == "Current Work")
        #expect(sourceCard.locationText == "image")
        #expect(sourceCard.confidenceText == "Image update")
        #expect(
            sourceCard.thumbnailPath.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
                == imageURL.standardizedFileURL.path
        )
        #expect(sourceCard.previewHighlightRegion == CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(sourceCard.previewText?.contains("Image info: Image dimensions: 320 by 180 pixels.") == true)
        #expect(sourceCard.previewText?.contains("Image dimensions: 320 by 180 pixels.") == true)
    }

    @Test func showingCurrentContinuityAskPostsCommandDockNotification() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-continuity-panel-ask-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let worksheetURL = courseFolderURL.appendingPathComponent("Practice.pdf")
        try writeTinyPDF(to: worksheetURL, width: 200)

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        try writeTinyPDF(to: worksheetURL, width: 230)
        store.refreshActiveWorkspaceFromDisk()

        let session = try #require(store.continuitySession)
        #expect(session.fileDisplayName == "Practice.pdf")
        #expect(store.commandDockSuggestedQuestion == "Explain what I marked on Practice.pdf page 1.")

        var didShowCommandDock = false
        let observer = NotificationCenter.default.addObserver(
            forName: .clickyShowCommandDock,
            object: nil,
            queue: nil
        ) { _ in
            didShowCommandDock = true
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        store.showCurrentContinuityAskInCommandDock()

        #expect(didShowCommandDock)
        #expect(store.latestStatusMessage == "Ask lane ready for Practice.pdf.")
        #expect(store.commandDockPrefillQuestion == "Explain what I marked on Practice.pdf page 1.")

        store.consumeCommandDockPrefillQuestion()
        #expect(store.commandDockPrefillQuestion == nil)
    }

    @Test func pausingFollowMyPencilSuppressesCurrentWorkContextUntilResumed() async throws {
        let courseFolderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clicky-continuity-pause-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: courseFolderURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: courseFolderURL) }

        let store = CourseWorkspaceStore()
        store.createWorkspace(for: courseFolderURL)

        let worksheetURL = courseFolderURL.appendingPathComponent("HW5.pdf")
        try writeTinyPDF(to: worksheetURL, width: 200)
        store.refreshActiveWorkspaceFromDisk()

        store.toggleContinuityFollowing()
        #expect(store.isContinuityFollowingPaused)
        #expect(store.latestStatusMessage.contains("paused"))
        #expect(store.commandDockSuggestedQuestion == nil)

        try writeTinyPDF(to: worksheetURL, width: 230)
        store.refreshActiveWorkspaceFromDisk()

        #expect(store.continuitySession == nil)
        let pausedGroundingContext = try #require(store.courseGroundingContext(
            for: "Clicky, I am stuck here",
            activeScreenContext: nil
        ))
        #expect(pausedGroundingContext.promptText.contains("Follow My Pencil is paused"))
        #expect(pausedGroundingContext.promptText.contains("Do not use recently updated worksheet metadata"))
        #expect(pausedGroundingContext.sourceCard?.eyebrow != "Current Work")

        let workspace = try #require(store.activeWorkspace)
        let settingsURL = workspace
            .workspaceFolderURL
            .appendingPathComponent("continuity", isDirectory: true)
            .appendingPathComponent("settings.json")
        let settingsText = try String(contentsOf: settingsURL, encoding: .utf8)
        #expect(settingsText.contains(#""isPaused" : true"#))

        store.toggleContinuityFollowing()
        #expect(!store.isContinuityFollowingPaused)

        try writeTinyPDF(to: worksheetURL, width: 260)
        store.refreshActiveWorkspaceFromDisk()

        let resumedSession = try #require(store.continuitySession)
        #expect(resumedSession.fileDisplayName == "HW5.pdf")
        #expect(resumedSession.displayLine == "HW5.pdf - page 1 updated")
    }

    private func writeTinyPDF(to fileURL: URL, width: CGFloat) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: width, height: 120)
        guard let consumer = CGDataConsumer(url: fileURL as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }

        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 0.2, alpha: 1))
        context.fill(CGRect(x: 20, y: 50, width: width - 40, height: 2))
        context.endPDFPage()
        context.closePDF()
    }

    private func writeSignDistributionPDF(to fileURL: URL, width: CGFloat) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: width, height: 140)
        guard let consumer = CGDataConsumer(url: fileURL as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }

        context.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.black
        ]
        NSString(string: "Problem: sign distribution before isolating x.")
            .draw(at: CGPoint(x: 20, y: 92), withAttributes: attributes)
        context.setFillColor(CGColor(gray: 0.2, alpha: 1))
        context.fill(CGRect(x: 20, y: 50, width: width - 40, height: 2))
        NSGraphicsContext.restoreGraphicsState()
        context.endPDFPage()
        context.closePDF()
    }

    private func writeTwoPagePDF(to fileURL: URL) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: 200, height: 120)
        guard let consumer = CGDataConsumer(url: fileURL as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }

        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 0.2, alpha: 1))
        context.fill(CGRect(x: 20, y: 70, width: 150, height: 2))
        context.endPDFPage()

        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 0.2, alpha: 1))
        context.fill(CGRect(x: 20, y: 50, width: 160, height: 2))
        context.endPDFPage()
        context.closePDF()
    }

    private func writeFlattenedDiffPDF(to fileURL: URL, includesMark: Bool) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: 240, height: 160)
        guard let consumer = CGDataConsumer(url: fileURL as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }

        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 0.2, alpha: 1))
        context.fill(CGRect(x: 24, y: 110, width: 150, height: 2))
        context.endPDFPage()

        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 0.2, alpha: 1))
        context.fill(CGRect(x: 24, y: 112, width: 160, height: 2))
        context.fill(CGRect(x: 24, y: 82, width: 124, height: 2))

        if includesMark {
            context.setFillColor(CGColor(red: 0.1, green: 0.35, blue: 0.95, alpha: 0.9))
            context.fill(CGRect(x: 54, y: 48, width: 82, height: 24))
        }

        context.endPDFPage()
        context.closePDF()
    }

    private func addInkAnnotation(to fileURL: URL, pageIndex: Int, bounds: CGRect) throws {
        let document = try #require(PDFDocument(url: fileURL))
        let page = try #require(document.page(at: pageIndex))
        let annotation = PDFAnnotation(bounds: bounds, forType: .ink, withProperties: nil)
        let path = NSBezierPath()
        path.move(to: CGPoint(x: bounds.minX + 4, y: bounds.midY))
        path.line(to: CGPoint(x: bounds.maxX - 4, y: bounds.midY + 6))
        annotation.add(path)
        page.addAnnotation(annotation)
        #expect(document.write(to: fileURL))
    }

    private func writePNG(to fileURL: URL, width: Int, height: Int, color: NSColor) throws {
        let bitmapRep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmapRep)
        color.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSColor.white.withAlphaComponent(0.88).setStroke()
        let strokePath = NSBezierPath()
        strokePath.lineWidth = 5
        strokePath.move(to: NSPoint(x: 30, y: 48))
        strokePath.curve(
            to: NSPoint(x: width - 28, y: height - 40),
            controlPoint1: NSPoint(x: 90, y: 24),
            controlPoint2: NSPoint(x: width - 96, y: height - 18)
        )
        strokePath.stroke()
        NSGraphicsContext.restoreGraphicsState()

        let pngData = try #require(bitmapRep.representation(using: .png, properties: [:]))
        try pngData.write(to: fileURL, options: .atomic)
    }

    @Test func canvasResourcePanelSummaryCountsSyncedMaterials() async throws {
        let resources = [
            CanvasCourseResource(
                id: "m1",
                title: "Week 1",
                kind: .module,
                htmlURLString: nil,
                parentTitle: nil,
                mimeType: nil,
                sizeBytes: nil,
                lockedForUser: nil,
                updatedAt: nil,
                sourceResource: nil
            ),
            CanvasCourseResource(
                id: "m2",
                title: "Week 2",
                kind: .module,
                htmlURLString: nil,
                parentTitle: nil,
                mimeType: nil,
                sizeBytes: nil,
                lockedForUser: nil,
                updatedAt: nil,
                sourceResource: nil
            ),
            CanvasCourseResource(
                id: "p1",
                title: "Syllabus",
                kind: .page,
                htmlURLString: nil,
                parentTitle: nil,
                mimeType: nil,
                sizeBytes: nil,
                lockedForUser: nil,
                updatedAt: nil,
                sourceResource: nil
            ),
            CanvasCourseResource(
                id: "f1",
                title: "slides.pdf",
                kind: .file,
                htmlURLString: nil,
                parentTitle: nil,
                mimeType: nil,
                sizeBytes: nil,
                lockedForUser: nil,
                updatedAt: nil,
                sourceResource: nil
            ),
            CanvasCourseResource(
                id: "f2",
                title: "notes.pdf",
                kind: .file,
                htmlURLString: nil,
                parentTitle: nil,
                mimeType: nil,
                sizeBytes: nil,
                lockedForUser: nil,
                updatedAt: nil,
                sourceResource: nil
            ),
            CanvasCourseResource(
                id: "f3",
                title: "reading.pdf",
                kind: .file,
                htmlURLString: nil,
                parentTitle: nil,
                mimeType: nil,
                sizeBytes: nil,
                lockedForUser: nil,
                updatedAt: nil,
                sourceResource: nil
            )
        ]

        #expect(resources.canvasPanelSummaryText == "Canvas: 2 modules · 1 page · 3 files")
    }

    @Test func canvasPromptSummaryIncludesDiscoveredCoursesBeforeSelection() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let context = CanvasCourseContext(
            syncState: .discovered,
            course: nil,
            upcomingItems: [],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: nil,
            onboardingChoice: .setupOpened,
            discoveredCourses: [
                CanvasDiscoveredCourse(
                    id: "42",
                    name: "Machine Learning",
                    courseCode: "CS 229",
                    workflowState: "available",
                    baseURLString: "https://canvas.example",
                    currentGrade: "A",
                    currentScore: 94.2,
                    finalGrade: nil,
                    finalScore: nil,
                    htmlURLString: nil,
                    updatedAt: now
                )
            ]
        )

        let promptSummary = CourseCanvasContextStore().promptSummary(for: context, now: now)

        #expect(promptSummary.contains("Status: Canvas courses found"))
        #expect(promptSummary.contains("Course: not selected yet; Canvas returned active student courses."))
        #expect(promptSummary.contains("CS 229: Machine Learning — current A (94.2%)"))
        #expect(promptSummary.contains("Canvas courses are discovered, but no course is selected; use them only to tailor setup and do not infer deadlines."))
    }

    @Test func canvasCoursesRequestTargetsActiveStudentCoursesWithScores() async throws {
        let request = try #require(CanvasAPIRequestFactory(
            baseURL: URL(string: "https://canvas.example")!
        ).coursesRequest(accessToken: "token"))
        let components = try #require(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
        let queryItems = components.queryItems ?? []

        #expect(components.path == "/api/v1/courses")
        #expect(queryItems.contains(URLQueryItem(name: "enrollment_type", value: "student")))
        #expect(queryItems.contains(URLQueryItem(name: "enrollment_state", value: "active")))
        #expect(queryItems.contains(URLQueryItem(name: "include[]", value: "total_scores")))
        #expect(queryItems.contains(URLQueryItem(name: "per_page", value: "100")))
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token")
    }

    @Test func canvasEnrollmentRequestTargetsCurrentStudentGradeOnly() async throws {
        let request = try #require(CanvasAPIRequestFactory(
            baseURL: URL(string: "https://canvas.example")!
        ).enrollmentsRequest(courseID: "42", accessToken: "token"))
        let components = try #require(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
        let queryItems = components.queryItems ?? []

        #expect(components.path == "/api/v1/courses/42/enrollments")
        #expect(queryItems.contains(URLQueryItem(name: "user_id", value: "self")))
        #expect(queryItems.contains(URLQueryItem(name: "type[]", value: "StudentEnrollment")))
        #expect(queryItems.contains(URLQueryItem(name: "state[]", value: "active")))
        #expect(queryItems.contains(URLQueryItem(name: "include[]", value: "current_points")))
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token")
    }

    @Test func canvasResourceRequestsTargetCourseMaterials() async throws {
        let factory = CanvasAPIRequestFactory(baseURL: URL(string: "https://canvas.example")!)

        let modulesRequest = try #require(factory.modulesRequest(courseID: "42", accessToken: "token"))
        let modulesComponents = try #require(URLComponents(url: modulesRequest.url!, resolvingAgainstBaseURL: false))
        let modulesQueryItems = modulesComponents.queryItems ?? []
        #expect(modulesComponents.path == "/api/v1/courses/42/modules")
        #expect(modulesQueryItems.contains(URLQueryItem(name: "include[]", value: "items")))
        #expect(modulesQueryItems.contains(URLQueryItem(name: "include[]", value: "content_details")))
        #expect(modulesQueryItems.contains(URLQueryItem(name: "per_page", value: "100")))

        let pagesRequest = try #require(factory.pagesRequest(courseID: "42", accessToken: "token"))
        let pagesComponents = try #require(URLComponents(url: pagesRequest.url!, resolvingAgainstBaseURL: false))
        #expect(pagesComponents.path == "/api/v1/courses/42/pages")
        #expect((pagesComponents.queryItems ?? []).contains(URLQueryItem(name: "per_page", value: "100")))

        let filesRequest = try #require(factory.filesRequest(courseID: "42", accessToken: "token"))
        let filesComponents = try #require(URLComponents(url: filesRequest.url!, resolvingAgainstBaseURL: false))
        #expect(filesComponents.path == "/api/v1/courses/42/files")
        #expect((filesComponents.queryItems ?? []).contains(URLQueryItem(name: "per_page", value: "100")))
        #expect(filesRequest.value(forHTTPHeaderField: "Authorization") == "Bearer token")
    }

    private func courseMaterialRecord(
        id: String,
        fileName: String,
        tags: [String]
    ) -> CourseMaterialRecord {
        CourseMaterialRecord(
            id: id,
            fileName: fileName,
            filePath: "/tmp/\(fileName)",
            addedAt: Date(timeIntervalSince1970: 1_800_000_000),
            ingestionState: .textReady,
            tags: tags
        )
    }

    private func courseSourceCard() -> CourseSourceCard {
        CourseSourceCard(
            id: "lecture-7",
            eyebrow: "Relevant Source",
            title: "Lecture 7, Slide 22",
            subtitle: "Chain rule over computational graphs",
            relevanceReason: "This snippet matched the question.",
            quotedPhrase: "Chain rule composes local derivatives.",
            filePath: "/tmp/lecture-7.pdf",
            thumbnailPath: nil,
            previewHighlightRegion: nil,
            previewText: "Chain rule composes local derivatives through computational graphs.",
            locationText: "Slide 22",
            confidenceText: "Slide match",
            supportingSource: nil
        )
    }

    private func currentWorkSourceCard() -> CourseSourceCard {
        CourseSourceCard(
            id: "current-work",
            eyebrow: "Current Work",
            title: "HW4.pdf",
            subtitle: "Hint-first mode · Canvas: Homework 4",
            relevanceReason: "Latest worksheet or marked-up course file.",
            quotedPhrase: nil,
            filePath: "/tmp/HW4.pdf",
            thumbnailPath: nil,
            previewHighlightRegion: CGRect(x: 0.2, y: 0.5, width: 0.4, height: 0.25),
            previewText: "1 PDF markup annotation detected",
            locationText: "page 2",
            confidenceText: "Page detected",
            supportingSource: CourseSupportingSource(
                title: "Lecture 2",
                subtitle: "Earlier lecture on sign distribution.",
                filePath: "/tmp/lecture-2.pdf",
                locationText: "Slide 11",
                previewText: "Distribute the negative before isolating x."
            )
        )
    }

}
