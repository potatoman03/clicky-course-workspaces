//
//  CourseWorkspaceStore.swift
//  leanring-buddy
//
//  Local course workspace state for Clicky Course Workspaces.
//

import AppKit
import Combine
import CoreServices
import CryptoKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

enum CourseWorkspaceIngestionState: String, Codable {
    case added
    case textReady
    case previewReady
    case linked
    case complete

    var displayText: String {
        switch self {
        case .added:
            return "Added"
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

    var progressRank: Int {
        switch self {
        case .added:
            return 0
        case .textReady:
            return 1
        case .previewReady:
            return 2
        case .linked:
            return 3
        case .complete:
            return 4
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)

        switch rawValue {
        case Self.added.rawValue:
            self = .added
        case Self.textReady.rawValue, "searchable":
            self = .textReady
        case Self.previewReady.rawValue:
            self = .previewReady
        case Self.linked.rawValue, "linking":
            self = .linked
        case Self.complete.rawValue, "ready":
            self = .complete
        default:
            self = .added
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

struct CourseWorkspace: Codable, Equatable, Identifiable {
    let id: String
    var displayName: String
    var rootFolderPath: String
    var workspaceFolderPath: String
    var createdAt: Date
    var indexedDocumentCount: Int
    var ingestionState: CourseWorkspaceIngestionState

    var rootFolderURL: URL {
        URL(fileURLWithPath: rootFolderPath, isDirectory: true)
    }

    var workspaceFolderURL: URL {
        URL(fileURLWithPath: workspaceFolderPath, isDirectory: true)
    }
}

struct CourseMaterialRecord: Codable, Equatable, Identifiable {
    let id: String
    var fileName: String
    var filePath: String
    var addedAt: Date
    var ingestionState: CourseWorkspaceIngestionState
    var textPreview: String?
    var sourceSnippets: [CourseSourceSnippet]? = nil
    var relativePath: String? = nil
    var okfConceptPath: String? = nil
    var fileSizeBytes: Int64? = nil
    var contentHash: String? = nil
    var lastModifiedAt: Date? = nil
    var pageCount: Int? = nil
    var tags: [String]? = nil
}

struct CourseSourceSnippet: Codable, Equatable, Identifiable {
    let id: String
    var locationLabel: String
    var pageNumber: Int?
    var text: String
}

struct CourseSourceCard: Equatable, Identifiable {
    let id: String
    let eyebrow: String
    let title: String
    let subtitle: String
    let relevanceReason: String?
    let quotedPhrase: String?
    let filePath: String?
    let thumbnailPath: String?
    let previewHighlightRegion: CGRect?
    let previewText: String?
    let locationText: String?
    let confidenceText: String?
    var canvasContextText: String? = nil
    var tutorModeText: String? = nil
    var supportingSource: CourseSupportingSource?

    var isCurrentWorkCard: Bool {
        eyebrow.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "current work"
    }
}

struct CourseSourceCardPresentationBehavior: Equatable {
    static let usefulPreviewTeachingHoldNanoseconds: UInt64 = 14_000_000_000
    static let basicTeachingHoldNanoseconds: UInt64 = 5_000_000_000

    let hasUsefulPreview: Bool
    let shouldAutoExpandPreview: Bool
    let teachingHoldNanoseconds: UInt64

    static func make(for sourceCard: CourseSourceCard?) -> CourseSourceCardPresentationBehavior {
        guard let sourceCard else {
            return CourseSourceCardPresentationBehavior(
                hasUsefulPreview: false,
                shouldAutoExpandPreview: false,
                teachingHoldNanoseconds: 0
            )
        }

        let hasUsefulPreview = sourceCard.isCurrentWorkCard
            || sourceCard.thumbnailPath != nil
            || sourceCard.previewHighlightRegion != nil
            || hasMeaningfulText(sourceCard.previewText)
            || hasMeaningfulText(sourceCard.quotedPhrase)
            || hasMeaningfulText(sourceCard.relevanceReason)
            || sourceCard.supportingSource != nil

        return CourseSourceCardPresentationBehavior(
            hasUsefulPreview: hasUsefulPreview,
            shouldAutoExpandPreview: hasUsefulPreview,
            teachingHoldNanoseconds: hasUsefulPreview
                ? usefulPreviewTeachingHoldNanoseconds
                : basicTeachingHoldNanoseconds
        )
    }

    private static func hasMeaningfulText(_ text: String?) -> Bool {
        guard let text else { return false }
        let normalizedText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedText.isEmpty else { return false }

        let lowercasedText = normalizedText.lowercased()
        return lowercasedText != "course source preview."
            && lowercasedText != "open the source to view the original file."
    }
}

enum CourseworkSafetyMode: String, Codable, Equatable {
    case normal
    case courseworkHinting

    var promptText: String {
        switch self {
        case .normal:
            return "normal tutoring"
        case .courseworkHinting:
            return "hint-first coursework support; coach concepts, check reasoning, ask before a fuller worked step, and do not write a submission-ready answer"
        }
    }

    var sourceCardTutorModeText: String {
        switch self {
        case .normal:
            return "Tutor mode: use normal course help."
        case .courseworkHinting:
            return "Tutor mode: hint-first. Ask before showing a fuller worked step."
        }
    }
}

struct ContinuityWorksheetSession: Codable, Equatable, Identifiable {
    let id: String
    let courseID: String
    let sourceFileURL: URL
    let fileDisplayName: String
    let canvasAssignmentID: String?
    let canvasAssignmentTitle: String?
    let canvasAssignmentDueAt: Date?
    let activePageIndex: Int?
    let latestMarkupRegion: CGRect?
    let printedPromptText: String?
    let handwritingPreviewText: String?
    let mathOCRText: String?
    let changedAt: Date
    let relatedSourceIDs: [String]
    let learnerMode: String
    let safetyMode: CourseworkSafetyMode
    let previewThumbnailPath: String?

    var isImageWork: Bool {
        ["jpg", "jpeg", "png", "heic"].contains(sourceFileURL.pathExtension.lowercased())
    }

    var workSurfaceText: String {
        if let activePageIndex {
            return "page \(activePageIndex + 1)"
        }

        if isImageWork {
            return "image"
        }

        return "page not detected yet"
    }

    var okfSurfaceLine: String {
        if let activePageIndex {
            return "- Page: \(activePageIndex + 1)"
        }

        if isImageWork {
            return "- Surface: image"
        }

        return "- Page: not detected yet"
    }

    var displayLine: String {
        let surfaceSuffix = activePageIndex.map { " - page \($0 + 1)" }
            ?? (isImageWork ? " - image" : "")
        return "\(fileDisplayName)\(surfaceSuffix) updated"
    }

    var canvasDueText: String? {
        canvasAssignmentDueAt.map { "due \(Self.shortWeekdayString(from: $0))" }
    }

    var commandDockLine: String {
        guard let canvasAssignmentTitle else {
            return displayLine
        }

        let dueText = canvasDueText.map { " - \($0)" } ?? ""
        let surfaceSuffix = activePageIndex.map { " - page \($0 + 1)" }
            ?? (isImageWork ? " - image" : "")
        return "\(canvasAssignmentTitle)\(dueText)\(surfaceSuffix) updated"
    }

    var commandDockContextLabel: String {
        if safetyMode == .courseworkHinting {
            return "Hint"
        }

        if isImageWork {
            return "Image"
        }

        if let activePageIndex {
            return "Page \(activePageIndex + 1)"
        }

        return "Current"
    }

    var commandDockSignalLabel: String {
        if isImageWork {
            return "Image"
        }

        let writingSignal = handwritingPreviewText?.lowercased() ?? ""
        if writingSignal.contains("pdf markup annotation") {
            return "Markup"
        }

        if writingSignal.contains("page diff") || writingSignal.contains("flattened") {
            return "Diff"
        }

        if latestMarkupRegion != nil {
            return "Region"
        }

        if activePageIndex != nil {
            return "Page"
        }

        return "Update"
    }

    var suggestedQuestion: String {
        if isImageWork {
            return "Explain what I marked in \(Self.compactWorkName(fileDisplayName))."
        }

        let referenceText = studentFacingWorkReference
        switch safetyMode {
        case .courseworkHinting:
            return "What am I missing on \(referenceText)?"
        case .normal:
            return "Explain what I marked on \(referenceText)."
        }
    }

    var suggestedVisualQuestion: String {
        let referenceText = studentFacingWorkReference

        if isImageWork {
            return "Show me visually what I marked in \(Self.compactWorkName(fileDisplayName))."
        }

        switch safetyMode {
        case .courseworkHinting:
            return "Show me visually: what am I missing on my current work, \(referenceText)? Give a hint, not the final answer."
        case .normal:
            return "Show me visually what I marked on my current work, \(referenceText)."
        }
    }

    var suggestedDockActionText: String {
        if safetyMode == .courseworkHinting {
            return "Ask for a hint"
        }

        if isImageWork {
            return "Ask about this image"
        }

        if let activePageIndex {
            return "Ask about page \(activePageIndex + 1)"
        }

        return "Ask about current work"
    }

    private var studentFacingWorkReference: String {
        let baseName = Self.compactWorkName(canvasAssignmentTitle ?? fileDisplayName)
        if let activePageIndex {
            return "\(baseName) page \(activePageIndex + 1)"
        }

        return baseName
    }

    var promptSummaryText: String {
        let canvasText = canvasAssignmentTitle.map { title in
            if let canvasDueText {
                return "Canvas match: \(title), \(canvasDueText)."
            }
            return "Canvas match: \(title)."
        } ?? "No Canvas assignment match yet."
        let regionText = latestMarkupRegion.map {
            "Likely marked region: \(Self.formattedRegion($0))."
        } ?? "Marked region not detected yet."
        let promptText = printedPromptText.map {
            "\(isImageWork ? "Image info" : "Visible page text"): \(Self.limitedInlineText($0, maxCharacters: 260))."
        } ?? (isImageWork ? "Image text/OCR not extracted yet." : "Printed prompt text not extracted yet.")
        let handwritingText = handwritingPreviewText.map {
            "Writing signal: \($0)."
        } ?? "Handwriting/OCR is not available yet."
        return """
        - Current work: \(fileDisplayName), \(workSurfaceText), latest file update detected.
        - \(regionText)
        - \(promptText)
        - \(handwritingText)
        - \(canvasText)
        - Learner mode: \(learnerMode)
        - Safety: \(safetyMode.promptText).
        - Treat this as the student's current work surface, but do not assume handwriting or markup details until they are visible or extracted.
        """
    }

    private static func formattedRegion(_ rect: CGRect) -> String {
        let x = Int((rect.origin.x * 100).rounded())
        let y = Int((rect.origin.y * 100).rounded())
        let width = Int((rect.width * 100).rounded())
        let height = Int((rect.height * 100).rounded())
        return "x \(x)%, y \(y)%, width \(width)%, height \(height)%"
    }

    private static func shortWeekdayString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    private static func limitedInlineText(_ text: String, maxCharacters: Int) -> String {
        let normalizedText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedText.count > maxCharacters else { return normalizedText }

        let endIndex = normalizedText.index(normalizedText.startIndex, offsetBy: maxCharacters)
        return String(normalizedText[..<endIndex]) + "..."
    }

    private static func compactWorkName(_ text: String) -> String {
        let normalizedText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedText.count > 42 else { return normalizedText }

        let endIndex = normalizedText.index(normalizedText.startIndex, offsetBy: 42)
        return String(normalizedText[..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
    }
}

struct CourseSupportingSource: Equatable {
    let title: String
    let subtitle: String
    let filePath: String?
    let locationText: String?
    let previewText: String?
}

struct CourseGroundingContext {
    let promptText: String
    let sourceCard: CourseSourceCard?
}

struct CoursePendingDropDecision: Equatable, Identifiable {
    let id: UUID
    let title: String
    let message: String
    let primaryTitle: String
    let secondaryTitle: String?
}

extension CourseWorkspaceIngestionState {
    static func derived(
        textPreview: String?,
        sourceSnippets: [CourseSourceSnippet]?,
        pageCount: Int?,
        okfConceptPath: String?,
        tags: [String]?
    ) -> CourseWorkspaceIngestionState {
        if tags?.contains("unsupported") == true {
            return .added
        }

        if okfConceptPath != nil {
            return .complete
        }

        if sourceSnippets?.isEmpty == false || pageCount != nil {
            return .previewReady
        }

        if textPreview?.isEmpty == false {
            return .textReady
        }

        return .added
    }

    static func aggregate(for materialRecords: [CourseMaterialRecord]) -> CourseWorkspaceIngestionState {
        guard !materialRecords.isEmpty else { return .complete }

        let searchableRecords = materialRecords.filter { $0.tags?.contains("unsupported") != true }
        let recordsToScore = searchableRecords.isEmpty ? materialRecords : searchableRecords
        return recordsToScore
            .map(\.ingestionState)
            .min { leftState, rightState in
                leftState.progressRank < rightState.progressRank
            } ?? .added
    }
}

private enum CourseMaterialImportAction: Equatable {
    case added
    case updated
}

private enum CourseMaterialDestinationResolution {
    case importable(URL, CourseMaterialImportAction)
    case alreadyExists(CourseMaterialRecord)
}

private struct DroppedCourseItem {
    let url: URL
    let isDirectory: Bool
}

private struct CourseSourceCardCandidate {
    let sourceCard: CourseSourceCard
    let score: Int
    let addedAt: Date
}

private struct ContinuityCanvasMatch {
    let item: CanvasUpcomingItem
    let score: Int
}

private struct ContinuityWorkInspection {
    let activePageIndex: Int?
    let latestMarkupRegion: CGRect?
    let printedPromptText: String?
    let handwritingPreviewText: String?
    let mathOCRText: String?
    let previewThumbnailPath: String?

    static let empty = ContinuityWorkInspection(
        activePageIndex: nil,
        latestMarkupRegion: nil,
        printedPromptText: nil,
        handwritingPreviewText: nil,
        mathOCRText: nil,
        previewThumbnailPath: nil
    )
}

private struct ContinuityPDFBaseline: Codable, Equatable {
    let fileID: String
    let fileDisplayName: String
    let pageCount: Int
    let pageHashes: [String]
    let pageSignatures: [ContinuityPDFPageSignature]?
    let updatedAt: Date
}

private struct ContinuityPDFPageSignature: Codable, Equatable {
    let pageIndex: Int
    let gridColumns: Int
    let gridRows: Int
    let cellBrightness: [UInt8]
}

private struct ContinuityPDFChangeSignal {
    let pageIndex: Int
    let normalizedRegion: CGRect?
}

private struct ContinuityFollowSettings: Codable, Equatable {
    var isPaused: Bool

    static let active = ContinuityFollowSettings(isPaused: false)
}

private struct ContinuityPDFAnnotationSignal {
    let pageIndex: Int
    let normalizedRegion: CGRect
    let annotationCount: Int
}

private struct CourseLearningIntent {
    let title: String
    let promptGuidance: String
}

private enum CourseMemoryActionError: Error {
    case archiveFailed(Int32)
}

private enum CoursePendingDropDecisionKind {
    case initialDrop(droppedItems: [DroppedCourseItem], suggestedCourseFolderURL: URL?)
    case activeFolder(folderURL: URL, importableFiles: [URL])
}

private let courseSearchStopWords: Set<String> = [
    "about", "again", "also", "and", "are", "ask", "can", "clicky", "could",
    "course", "current", "document", "does", "earlier", "file", "for", "from",
    "going", "here", "how", "into", "lecture", "lectures", "like", "mean",
    "means", "more", "page", "please", "preview", "previous", "screen", "show",
    "slide", "slides", "source", "tell", "that", "the", "then", "there", "this",
    "was", "what", "when", "where", "which", "why", "with", "would"
]

@MainActor
final class CourseWorkspaceStore: ObservableObject {
    @Published private(set) var activeWorkspace: CourseWorkspace?
    @Published private(set) var latestStatusMessage: String = "Add a course folder to start."
    @Published private(set) var latestMaterialName: String?
    @Published private(set) var recentMaterialRecords: [CourseMaterialRecord] = []
    @Published private(set) var isImporting: Bool = false
    @Published private(set) var canvasContext: CanvasCourseContext = .empty
    @Published private(set) var isCanvasSyncing = false
    @Published private(set) var learnerProfileSummary: String = "concise answers"
    @Published private(set) var learnerPlanStatusText: String = "Plan: source-grounded tutor"
    @Published private(set) var hasConfirmedCourseName = false
    @Published private(set) var hasLearnerOnboardingProfile = false
    @Published private(set) var hasReviewedCanvasOnboarding = false
    @Published private(set) var pendingDropDecision: CoursePendingDropDecision?
    @Published private(set) var continuitySession: ContinuityWorksheetSession?
    @Published private(set) var continuityRelatedSource: CourseSupportingSource?
    @Published private(set) var isContinuityFollowingPaused = false
    @Published private(set) var commandDockPrefillQuestion: String?

    var commandDockStatusLine: String? {
        if latestStatusMessage.hasPrefix("Learner profile updated:") {
            return "Learner memory updated"
        }

        if latestStatusMessage.hasPrefix("Learner profile saved:") {
            return "Learner memory saved"
        }

        return nil
    }

    var commandDockLearnerHandoffLine: String? {
        guard latestStatusMessage.hasPrefix("Learner profile updated:")
            || latestStatusMessage.hasPrefix("Learner profile saved:") else {
            return nil
        }

        let learnerMode = learnerOnboardingHandoffSummary
            .components(separatedBy: " · ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "course tutor"
        return "Learns: \(learnerMode)"
    }

    var commandDockLearnerPlanLine: String? {
        guard hasLearnerOnboardingProfile
            || canvasContext.course != nil
            || canvasContext.discoveredCourses?.isEmpty == false
        else {
            return nil
        }

        return learnerPlanStatusText
    }

    var commandDockSuggestedQuestion: String? {
        guard !isContinuityFollowingPaused,
              let continuitySession else {
            return nil
        }

        return continuitySession.suggestedQuestion
    }

    var commandDockSuggestedActionText: String? {
        guard !isContinuityFollowingPaused,
              let continuitySession else {
            return nil
        }

        return continuitySession.suggestedDockActionText
    }

    var commandDockContinuityRelatedSource: CourseSupportingSource? {
        guard !isContinuityFollowingPaused,
              continuitySession != nil else {
            return nil
        }
        return continuityRelatedSource ?? currentContinuityRelatedSource()
    }

    var learnerOnboardingHandoffSummary: String {
        let summaryParts = learnerProfileSummary
            .components(separatedBy: " · ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !summaryParts.isEmpty else { return "course tutor" }
        return summaryParts.prefix(4).joined(separator: " · ")
    }

    var activeCourseMemoryFolderURL: URL? {
        activeWorkspace.map(courseMemoryFolderURL)
    }

    var activeCourseMemoryIndexURL: URL? {
        activeWorkspace.map(courseMemoryIndexURL)
    }

    var activeCourseWikiURL: URL? {
        activeWorkspace.map(courseWikiIndexURL)
    }

    private let fileManager = FileManager.default
    private let okfBundleWriter = CourseOKFBundleWriter()
    private let courseMemoryReader = CourseMemoryReader()
    private let learnerProfileStore = CourseLearnerProfileStore()
    private let canvasContextStore = CourseCanvasContextStore()
    private let canvasSyncService = CourseCanvasSyncService()
    private let canvasTokenStore = CourseCanvasTokenStore()
    private let userDefaultsWorkspaceKey = "clickyCourseWorkspace.activeWorkspace"
    private let userDefaultsCourseNameConfirmedPrefix = "clickyCourseWorkspace.nameConfirmed."
    private var courseFolderWatcher: CourseFolderWatcher?
    private var pendingDropDecisionKind: CoursePendingDropDecisionKind?
    private let supportedCourseFileExtensions: Set<String> = [
        "csv",
        "doc",
        "docx",
        "html",
        "htm",
        "ipynb",
        "key",
        "md",
        "pdf",
        "ppt",
        "pptx",
        "rtf",
        "txt",
        "jpg",
        "jpeg",
        "png",
        "heic"
    ]

    private var supportedCourseContentTypes: [UTType] {
        supportedCourseFileExtensions
            .sorted()
            .compactMap { UTType(filenameExtension: $0) }
    }

    func loadPersistedWorkspaceIfAvailable() {
        guard activeWorkspace == nil else { return }
        guard let data = UserDefaults.standard.data(forKey: userDefaultsWorkspaceKey) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var workspace = try? decoder.decode(CourseWorkspace.self, from: data) else { return }
        guard fileManager.fileExists(atPath: workspace.rootFolderPath) else { return }

        activeWorkspace = workspace
        hasConfirmedCourseName = loadCourseNameConfirmation(for: workspace)
        isContinuityFollowingPaused = loadContinuityFollowSettings(for: workspace).isPaused
        continuitySession = loadLatestContinuitySession(for: workspace)
        continuityRelatedSource = nil
        latestStatusMessage = isContinuityFollowingPaused
            ? "Ready for \(workspace.displayName). Follow My Pencil is paused."
            : "Ready for \(workspace.displayName). Watching this folder."
        refreshActiveWorkspaceFromDisk(showNewDocumentFeedback: false)
        migrateLegacyCourseMemoryIfNeeded(workspace: &workspace)
        refreshCanvasContext(for: workspace)
        refreshLearnerCanvasContext(for: workspace, context: canvasContext)
        refreshLearnerProfileSummary(for: workspace)
        startWatchingActiveCourseFolder()
    }

    func chooseCourseFolder() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Choose a course folder"
        openPanel.message = "Pick the folder that holds this course's notes, slides, PDFs, and assignments."
        openPanel.prompt = "Use Course"
        openPanel.canChooseFiles = false
        openPanel.canChooseDirectories = true
        openPanel.allowsMultipleSelection = false
        openPanel.resolvesAliases = true

        guard openPanel.runModal() == .OK, let folderURL = openPanel.url else {
            return
        }

        createWorkspace(for: folderURL)
    }

    func chooseCourseMaterialFiles() {
        guard activeWorkspace != nil else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let openPanel = NSOpenPanel()
        openPanel.title = "Add course materials"
        openPanel.message = "Pick slides, PDFs, notes, readings, or assignments for this course."
        openPanel.prompt = "Add"
        openPanel.canChooseFiles = true
        openPanel.canChooseDirectories = true
        openPanel.allowsMultipleSelection = true
        openPanel.resolvesAliases = true
        openPanel.allowedContentTypes = [.folder] + supportedCourseContentTypes

        guard openPanel.runModal() == .OK else {
            return
        }

        let selectedItems = droppedCourseItems(from: openPanel.urls)
        guard !selectedItems.isEmpty else {
            latestStatusMessage = "I could not read those course materials."
            return
        }

        importDroppedItemsIntoActiveWorkspace(selectedItems)
    }

    func handleDroppedItemProviders(_ itemProviders: [NSItemProvider]) -> Bool {
        let fileURLProviders = itemProviders.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !fileURLProviders.isEmpty else { return false }

        isImporting = true
        let dispatchGroup = DispatchGroup()
        let droppedURLQueue = DispatchQueue(label: "Clicky.CourseWorkspaceStore.droppedURLs")
        var droppedURLs: [URL] = []

        for itemProvider in fileURLProviders {
            dispatchGroup.enter()
            itemProvider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { dispatchGroup.leave() }
                let droppedURL: URL?
                if let url = item as? URL {
                    droppedURL = url
                } else if let data = item as? Data {
                    droppedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    droppedURL = nil
                }

                guard let droppedURL else { return }
                droppedURLQueue.sync {
                    droppedURLs.append(droppedURL)
                }
            }
        }

        dispatchGroup.notify(queue: .main) { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleDroppedURLs(droppedURLs)
            }
        }

        return true
    }

    func handleDroppedURL(_ droppedURL: URL) {
        handleDroppedURLs([droppedURL])
    }

    func acceptPendingDropPrimaryAction() {
        guard let pendingDropDecisionKind else { return }
        clearPendingDropDecision()

        switch pendingDropDecisionKind {
        case let .initialDrop(droppedItems, _):
            chooseCourseFolder()
            if activeWorkspace != nil {
                importDroppedItemsIntoActiveWorkspace(droppedItems)
            }
        case let .activeFolder(folderURL, importableFiles):
            if importableFiles.isEmpty {
                createWorkspace(for: folderURL)
            } else {
                importCourseMaterials(importableFiles, folderName: folderURL.lastPathComponent)
            }
        }
    }

    func acceptPendingDropSecondaryAction() {
        guard let pendingDropDecisionKind else { return }
        clearPendingDropDecision()

        switch pendingDropDecisionKind {
        case let .initialDrop(droppedItems, suggestedCourseFolderURL):
            guard let suggestedCourseFolderURL else {
                latestStatusMessage = "Drop cancelled."
                return
            }

            createWorkspace(for: suggestedCourseFolderURL)
            importUnsupportedDroppedFilesIfNeeded(droppedItems)
        case let .activeFolder(folderURL, importableFiles):
            guard !importableFiles.isEmpty else {
                latestStatusMessage = "Drop cancelled."
                return
            }

            createWorkspace(for: folderURL)
        }
    }

    func cancelPendingDropDecision() {
        clearPendingDropDecision()
        latestStatusMessage = "Drop cancelled."
    }

    private func handleDroppedURLs(_ droppedURLs: [URL]) {
        defer { isImporting = false }

        let droppedItems = droppedCourseItems(from: droppedURLs)
        guard !droppedItems.isEmpty else {
            latestStatusMessage = "I could not read that drop yet."
            return
        }

        if activeWorkspace == nil {
            handleInitialDroppedItems(droppedItems)
            return
        }

        importDroppedItemsIntoActiveWorkspace(droppedItems)
    }

    private func clearPendingDropDecision() {
        pendingDropDecision = nil
        pendingDropDecisionKind = nil
    }

    private func droppedCourseItems(from droppedURLs: [URL]) -> [DroppedCourseItem] {
        droppedURLs.compactMap { droppedURL in
            var isDirectory: ObjCBool = false
            let standardizedURL = droppedURL.standardizedFileURL
            guard fileManager.fileExists(atPath: standardizedURL.path, isDirectory: &isDirectory) else {
                return nil
            }

            return DroppedCourseItem(url: standardizedURL, isDirectory: isDirectory.boolValue)
        }
    }

    private func handleInitialDroppedItems(_ droppedItems: [DroppedCourseItem]) {
        if droppedItems.count == 1,
           let droppedItem = droppedItems.first,
           droppedItem.isDirectory {
            clearPendingDropDecision()
            createWorkspace(for: droppedItem.url)
            return
        }

        let suggestedCourseFolderURL = suggestedCourseFolderURL(for: droppedItems)
        pendingDropDecisionKind = .initialDrop(
            droppedItems: droppedItems,
            suggestedCourseFolderURL: suggestedCourseFolderURL
        )
        pendingDropDecision = CoursePendingDropDecision(
            id: UUID(),
            title: initialDropMessageText(for: droppedItems),
            message: initialDropInformativeText(
                droppedItems: droppedItems,
                suggestedCourseFolderURL: suggestedCourseFolderURL
            ),
            primaryTitle: "Choose Folder",
            secondaryTitle: suggestedCourseFolderURL.map { "Use \($0.lastPathComponent)" }
        )
        latestStatusMessage = "Choose where this course memory should live."
    }

    private func importDroppedItemsIntoActiveWorkspace(_ droppedItems: [DroppedCourseItem]) {
        clearPendingDropDecision()

        let files = droppedItems
            .filter { !$0.isDirectory }
            .map(\.url)
        let folders = droppedItems
            .filter(\.isDirectory)
            .map(\.url)

        if files.isEmpty,
           folders.count == 1,
           let folderURL = folders.first {
            handleDroppedFolderForActiveWorkspace(folderURL)
            return
        }

        let folderMaterialURLs = folders.flatMap(courseMaterialFileURLs)
        let importURLs = files + folderMaterialURLs
        guard !importURLs.isEmpty else {
            latestStatusMessage = "No readable course files found in that drop."
            return
        }

        if importURLs.count == 1,
           let importURL = importURLs.first {
            addCourseMaterial(from: importURL)
            return
        }

        importCourseMaterials(importURLs, folderName: droppedBatchName(files: files, folders: folders))
    }

    private func importUnsupportedDroppedFilesIfNeeded(_ droppedItems: [DroppedCourseItem]) {
        let unsupportedFiles = droppedItems
            .filter { !$0.isDirectory && !isSupportedCourseMaterial($0.url) }
            .map(\.url)
        guard !unsupportedFiles.isEmpty else { return }

        if unsupportedFiles.count == 1,
           let unsupportedFile = unsupportedFiles.first {
            addCourseMaterial(from: unsupportedFile)
        } else {
            importCourseMaterials(unsupportedFiles, folderName: "saved references")
        }
    }

    private func suggestedCourseFolderURL(for droppedItems: [DroppedCourseItem]) -> URL? {
        let candidateFolders = droppedItems.map { droppedItem in
            droppedItem.isDirectory
                ? droppedItem.url
                : droppedItem.url.deletingLastPathComponent()
        }
        guard let firstFolder = candidateFolders.first else { return nil }
        let firstPath = firstFolder.standardizedFileURL.path

        guard candidateFolders.allSatisfy({ $0.standardizedFileURL.path == firstPath }) else {
            return nil
        }

        return firstFolder
    }

    private func initialDropMessageText(for droppedItems: [DroppedCourseItem]) -> String {
        if droppedItems.count == 1,
           let droppedItem = droppedItems.first {
            return droppedItem.isDirectory
                ? "Use this folder as a course?"
                : "Start a course for this file?"
        }

        return "Start a course for these files?"
    }

    private func initialDropInformativeText(
        droppedItems: [DroppedCourseItem],
        suggestedCourseFolderURL: URL?
    ) -> String {
        let itemText = droppedItems.count == 1 ? "this item" : "\(droppedItems.count) items"
        guard let suggestedCourseFolderURL else {
            return "Clicky needs a course folder before importing \(itemText). Choose the folder that should hold this course's memory."
        }

        return "Clicky needs a course folder before importing \(itemText). Choose the course folder, or use \(suggestedCourseFolderURL.lastPathComponent) if that is where this course lives."
    }

    private func droppedBatchName(files: [URL], folders: [URL]) -> String {
        if files.isEmpty, folders.count == 1 {
            return folders[0].lastPathComponent
        }
        if folders.isEmpty {
            return files.count == 1 ? files[0].lastPathComponent : "dropped files"
        }
        if folders.count == 1, files.count <= 1 {
            return folders[0].lastPathComponent
        }

        return "dropped items"
    }

    private func handleDroppedFolderForActiveWorkspace(_ folderURL: URL) {
        guard let workspace = activeWorkspace else {
            clearPendingDropDecision()
            createWorkspace(for: folderURL)
            return
        }

        let standardizedFolderURL = folderURL.standardizedFileURL
        if standardizedFolderURL.path == workspace.rootFolderURL.standardizedFileURL.path {
            latestStatusMessage = "Already using \(workspace.displayName)."
            return
        }

        let importableFiles = courseMaterialFileURLs(in: standardizedFolderURL)
        pendingDropDecisionKind = .activeFolder(
            folderURL: standardizedFolderURL,
            importableFiles: importableFiles
        )
        pendingDropDecision = CoursePendingDropDecision(
            id: UUID(),
            title: "Add this folder to \(workspace.displayName)?",
            message: folderDropInformativeText(
                folderURL: standardizedFolderURL,
                importableFileCount: importableFiles.count
            ),
            primaryTitle: importableFiles.isEmpty ? "Use as Course" : "Add Files",
            secondaryTitle: importableFiles.isEmpty ? nil : "Use as Course"
        )
        latestStatusMessage = importableFiles.isEmpty
            ? "Use this folder as a new course or cancel the drop."
            : "Choose whether to add these files or switch courses."
    }

    private func folderDropInformativeText(
        folderURL: URL,
        importableFileCount: Int
    ) -> String {
        guard importableFileCount > 0 else {
            return "\(folderURL.lastPathComponent) does not contain readable course files yet. You can still use it as a new course folder."
        }

        let fileText = importableFileCount == 1 ? "1 readable file" : "\(importableFileCount) readable files"
        return "Import \(fileText) from \(folderURL.lastPathComponent), or switch Clicky to use that folder as a separate course."
    }

    private func importCourseMaterials(_ materialFileURLs: [URL], folderName: String) {
        guard let startingWorkspace = activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let recordsBeforeImport = loadMaterialRecords(for: startingWorkspace)
        let pathsBeforeImport = Set(recordsBeforeImport.map(\.filePath))
        let hashesBeforeImportByPath = Dictionary(uniqueKeysWithValues: recordsBeforeImport.compactMap { recordBeforeImport in
            recordBeforeImport.contentHash.map { (recordBeforeImport.filePath, $0) }
        })

        for materialFileURL in materialFileURLs {
            addCourseMaterial(from: materialFileURL)
        }

        let recordsAfterImport = activeWorkspace.map { loadMaterialRecords(for: $0) } ?? []
        let addedRecords = recordsAfterImport.filter { !pathsBeforeImport.contains($0.filePath) }
        let updatedRecords = recordsAfterImport.filter { recordAfterImport in
            guard let beforeHash = hashesBeforeImportByPath[recordAfterImport.filePath],
                  let afterHash = recordAfterImport.contentHash else {
                return false
            }

            return beforeHash != afterHash
        }

        latestMaterialName = materialFileURLs.count == 1
            ? materialFileURLs[0].lastPathComponent
            : "\(materialFileURLs.count) files from \(folderName)"

        if addedRecords.isEmpty && updatedRecords.isEmpty {
            latestStatusMessage = "Already had the files from \(folderName)."
        } else {
            latestStatusMessage = Self.batchImportStatusMessage(
                addedRecords: addedRecords,
                updatedRecords: updatedRecords,
                folderName: folderName
            )
        }
    }

    static func batchImportStatusMessage(
        addedRecords: [CourseMaterialRecord],
        updatedRecords: [CourseMaterialRecord],
        folderName: String
    ) -> String {
        let changedRecords = addedRecords + updatedRecords
        let referenceCount = changedRecords.filter(isSavedReference).count
        let searchableCount = changedRecords.count - referenceCount
        let actionText = addedRecords.isEmpty ? "Updated" : "Added"

        guard searchableCount > 0 else {
            let referenceText = referenceCount == 1 ? "1 reference" : "\(referenceCount) references"
            let pronounText = referenceCount == 1 ? "it" : "them"
            return "Saved \(referenceText) from \(folderName). I cannot search inside \(pronounText) yet."
        }

        let fileText = changedRecords.count == 1 ? "1 file" : "\(changedRecords.count) files"
        guard referenceCount > 0 else {
            return "\(actionText) \(fileText) from \(folderName). Searchable now; still linking concepts."
        }

        let searchableText = searchableCount == 1 ? "1 searchable now" : "\(searchableCount) searchable now"
        let referenceText = referenceCount == 1 ? "1 saved as a reference" : "\(referenceCount) saved as references"
        return "\(actionText) \(fileText) from \(folderName). \(searchableText); \(referenceText)."
    }

    private static func isSavedReference(_ materialRecord: CourseMaterialRecord) -> Bool {
        materialRecord.tags?.contains("unsupported") == true
    }

    private func courseMaterialFileURLs(in folderURL: URL) -> [URL] {
        guard let fileEnumerator = fileManager.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var materialFileURLs: [URL] = []
        for case let fileURL as URL in fileEnumerator {
            if fileURL.lastPathComponent == ".clicky-course" {
                fileEnumerator.skipDescendants()
                continue
            }

            guard isSupportedCourseMaterial(fileURL) else { continue }
            materialFileURLs.append(fileURL)
        }

        return materialFileURLs.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
    }

    func createWorkspace(for rootFolderURL: URL) {
        clearPendingDropDecision()
        isImporting = true
        defer { isImporting = false }

        do {
            let standardizedRootFolderURL = rootFolderURL.standardizedFileURL
            let workspaceFolderURL = standardizedRootFolderURL.appendingPathComponent(".clicky-course", isDirectory: true)

            try createWorkspaceDirectoryStructure(at: workspaceFolderURL)

            var workspace = CourseWorkspace(
                id: stableWorkspaceIdentifier(for: standardizedRootFolderURL),
                displayName: inferredCourseName(from: standardizedRootFolderURL),
                rootFolderPath: standardizedRootFolderURL.path,
                workspaceFolderPath: workspaceFolderURL.path,
                createdAt: Date(),
                indexedDocumentCount: countSupportedCourseFiles(in: standardizedRootFolderURL),
                ingestionState: .complete
            )

            try writeInitialWorkspaceFiles(for: workspace)
            canvasContext = try canvasContextStore.ensureContextFiles(for: workspace)
            hasConfirmedCourseName = false
            isContinuityFollowingPaused = loadContinuityFollowSettings(for: workspace).isPaused
            continuitySession = loadLatestContinuitySession(for: workspace)
            continuityRelatedSource = nil
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: workspace, context: canvasContext)
            try seedSourceMapForExistingMaterialsIfNeeded(workspace: workspace)
            let materialRecords = try refreshCourseMemoryBundle(
                for: workspace,
                event: "Initialized course memory for \(workspace.displayName)."
            )
            try updateContinuityBaselines(for: materialRecords, workspace: workspace)

            workspace.indexedDocumentCount = materialRecords.count
            try writeWorkspaceManifest(for: workspace)
            activeWorkspace = workspace
            updateRecentMaterialRecords(materialRecords)
            refreshLearnerProfileSummary(for: workspace)
            latestMaterialName = nil
            latestStatusMessage = isContinuityFollowingPaused
                ? "Ready. Follow My Pencil is paused."
                : "Ready. Watching this folder for new course files."
            persist(workspace)
            startWatchingActiveCourseFolder()
        } catch {
            latestStatusMessage = "I could not set up that course folder."
            print("CourseWorkspaceStore setup error: \(error)")
        }
    }

    func revealCanvasSetup() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            canvasContext = try canvasContextStore.ensureContextFiles(for: activeWorkspace)
            canvasContext = try canvasContextStore.markOnboardingChoice(.setupOpened, for: activeWorkspace)
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            refreshLearnerProfileSummary(for: activeWorkspace)
            NSWorkspace.shared.activateFileViewerSelecting([
                canvasContextStore.canvasFolderURL(for: activeWorkspace)
            ])
            latestStatusMessage = "Canvas setup is ready beside this course."
        } catch {
            latestStatusMessage = "I could not open Canvas setup."
            print("CourseWorkspaceStore Canvas setup error: \(error)")
        }
    }

    func skipCanvasOnboarding() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            canvasContext = try canvasContextStore.markOnboardingChoice(.later, for: activeWorkspace)
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            refreshLearnerProfileSummary(for: activeWorkspace)
            latestStatusMessage = "Canvas skipped for now. You can connect it later."
        } catch {
            latestStatusMessage = "I could not save the Canvas choice."
            print("CourseWorkspaceStore Canvas onboarding error: \(error)")
        }
    }

    func discoverCanvasCourses(
        canvasURLText: String,
        accessTokenText: String
    ) async {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let baseURL: URL
        do {
            baseURL = try parseCanvasDiscoveryBaseURL(canvasURLText: canvasURLText)
        } catch {
            latestStatusMessage = "Paste your Canvas URL first."
            return
        }

        do {
            let trimmedAccessToken = accessTokenText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedAccessToken.isEmpty {
                try canvasTokenStore.saveAccessToken(trimmedAccessToken, workspaceID: activeWorkspace.id)
            }

            guard let accessToken = try canvasTokenStore.accessToken(workspaceID: activeWorkspace.id),
                  !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                canvasContext = try canvasContextStore.markOnboardingChoice(.setupOpened, for: activeWorkspace)
                refreshCanvasOnboardingState()
                refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
                refreshLearnerProfileSummary(for: activeWorkspace)
                latestStatusMessage = "Add a Canvas token to find your courses."
                return
            }

            isCanvasSyncing = true
            latestStatusMessage = "Looking up active Canvas courses..."
            let discoveredCourses = try await canvasSyncService.discoverCourses(
                baseURL: baseURL,
                accessToken: accessToken
            )
            canvasContext = try canvasContextStore.saveDiscoveredCourses(
                baseURL: baseURL,
                courses: discoveredCourses,
                for: activeWorkspace
            )
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            refreshLearnerProfileSummary(for: activeWorkspace)
            latestStatusMessage = discoveredCourses.isEmpty
                ? "No active Canvas courses were returned."
                : "Found \(discoveredCourses.count) Canvas course\(discoveredCourses.count == 1 ? "" : "s"). Pick the one for this folder."
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "Canvas course lookup failed."
            canvasContext = (try? canvasContextStore.saveErrorContext(
                message: message,
                for: activeWorkspace
            )) ?? canvasContext
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            refreshLearnerProfileSummary(for: activeWorkspace)
            latestStatusMessage = "Canvas course lookup needs attention."
            print("CourseWorkspaceStore Canvas discovery error: \(error)")
        }

        isCanvasSyncing = false
    }

    func selectDiscoveredCanvasCourse(_ discoveredCourse: CanvasDiscoveredCourse) {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            canvasContext = try canvasContextStore.saveSelectedDiscoveredCourse(
                discoveredCourse,
                for: activeWorkspace
            )
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            refreshLearnerProfileSummary(for: activeWorkspace)
            latestStatusMessage = "Canvas course selected: \(discoveredCourse.displayName)."
        } catch {
            latestStatusMessage = "I could not select that Canvas course."
            print("CourseWorkspaceStore Canvas course selection error: \(error)")
        }
    }

    func openLearnerProfile() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            let profileURL = try learnerProfileStore.ensureProfileExists(workspace: activeWorkspace)
            refreshLearnerProfileSummary(for: activeWorkspace)
            if !NSWorkspace.shared.open(profileURL) {
                NSWorkspace.shared.activateFileViewerSelecting([profileURL])
            }
            latestStatusMessage = "Opened learner profile."
        } catch {
            latestStatusMessage = "I could not open the learner profile."
            print("CourseWorkspaceStore learner profile open error: \(error)")
        }
    }

    func openCurrentContinuityWork() {
        guard let continuitySession else {
            latestStatusMessage = "No current worksheet yet."
            return
        }

        let fileURL = continuitySession.sourceFileURL
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            latestStatusMessage = "I could not find \(continuitySession.fileDisplayName)."
            return
        }

        if NSWorkspace.shared.open(fileURL) {
            latestStatusMessage = "Opened \(continuitySession.fileDisplayName)."
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            latestStatusMessage = "Revealed \(continuitySession.fileDisplayName)."
        }
    }

    func showCurrentContinuityAskInCommandDock() {
        guard let continuitySession,
              let suggestedQuestion = commandDockSuggestedQuestion else {
            latestStatusMessage = "No current worksheet yet."
            return
        }

        commandDockPrefillQuestion = suggestedQuestion
        latestStatusMessage = "Ask lane ready for \(continuitySession.fileDisplayName)."
        NotificationCenter.default.post(name: .clickyShowCommandDock, object: nil)
    }

    func consumeCommandDockPrefillQuestion() {
        commandDockPrefillQuestion = nil
    }

    func openCurrentContinuityRelatedSource() {
        guard let relatedSource = commandDockContinuityRelatedSource else {
            latestStatusMessage = "No related source yet."
            return
        }

        guard let filePath = relatedSource.filePath else {
            latestStatusMessage = "That related source is not openable yet."
            return
        }

        let fileURL = URL(fileURLWithPath: filePath)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            latestStatusMessage = "I could not find \(relatedSource.title)."
            return
        }

        if NSWorkspace.shared.open(fileURL) {
            latestStatusMessage = "Opened \(relatedSource.title)."
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            latestStatusMessage = "Revealed \(relatedSource.title)."
        }
    }

    func openCourseMaterial(_ materialRecord: CourseMaterialRecord) {
        let fileURL = URL(fileURLWithPath: materialRecord.filePath)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            latestStatusMessage = "I could not find \(materialRecord.fileName)."
            return
        }

        if NSWorkspace.shared.open(fileURL) {
            latestStatusMessage = "Opened \(materialRecord.fileName)."
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            latestStatusMessage = "Revealed \(materialRecord.fileName)."
        }
    }

    func recommendedLearnerOnboardingSelection() -> CourseLearnerOnboardingSelection {
        CourseLearnerOnboardingSelection.recommended(for: canvasContext)
    }

    func currentLearnerOnboardingSelection() -> CourseLearnerOnboardingSelection {
        let fallbackSelection = recommendedLearnerOnboardingSelection()
        guard let activeWorkspace else {
            return fallbackSelection
        }

        return learnerProfileStore.onboardingSelection(
            workspace: activeWorkspace,
            fallback: fallbackSelection
        )
    }

    func applyLearnerOnboardingSelection(_ selection: CourseLearnerOnboardingSelection) {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            let summary = try learnerProfileStore.applyOnboardingSelection(
                selection,
                workspace: activeWorkspace,
                canvasContext: canvasContext
            )
            refreshLearnerProfileSummary(for: activeWorkspace)
            _ = try refreshCourseMemoryBundle(
                for: activeWorkspace,
                event: "Updated learner profile for \(activeWorkspace.displayName)."
            )
            latestStatusMessage = "Learner profile saved: \(summary)."
        } catch {
            latestStatusMessage = "I could not save the learner profile."
            print("CourseWorkspaceStore learner onboarding error: \(error)")
        }
    }

    func openActiveCourseFolder() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        if NSWorkspace.shared.open(activeWorkspace.rootFolderURL) {
            latestStatusMessage = "Opened course folder."
        } else {
            latestStatusMessage = "I could not open the course folder."
        }
    }

    func openCourseMemoryFolder() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let courseMemoryURL = courseMemoryFolderURL(for: activeWorkspace)
        guard fileManager.fileExists(atPath: courseMemoryURL.path) else {
            latestStatusMessage = "Course memory is still being created."
            return
        }

        let courseMemoryIndexURL = courseMemoryIndexURL(for: activeWorkspace)
        let openURL = fileManager.fileExists(atPath: courseMemoryIndexURL.path)
            ? courseMemoryIndexURL
            : courseMemoryURL

        if NSWorkspace.shared.open(openURL) {
            latestStatusMessage = openURL == courseMemoryIndexURL
                ? "Opened course memory index."
                : "Opened course memory."
        } else {
            latestStatusMessage = "I could not open course memory."
        }
    }

    func openCourseWiki() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            let courseWikiURL = courseWikiIndexURL(for: activeWorkspace)
            if !fileManager.fileExists(atPath: courseWikiURL.path) {
                _ = try refreshCourseMemoryBundle(for: activeWorkspace, event: nil)
            }

            guard fileManager.fileExists(atPath: courseWikiURL.path) else {
                latestStatusMessage = "Course wiki is still being created."
                return
            }

            if NSWorkspace.shared.open(courseWikiURL) {
                latestStatusMessage = "Opened course wiki."
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([courseWikiURL])
                latestStatusMessage = "Revealed course wiki."
            }
        } catch {
            latestStatusMessage = "I could not open course wiki."
            print("CourseWorkspaceStore course wiki open error: \(error)")
        }
    }

    private func courseMemoryFolderURL(for workspace: CourseWorkspace) -> URL {
        workspace.workspaceFolderURL.appendingPathComponent("okf", isDirectory: true)
    }

    private func courseMemoryIndexURL(for workspace: CourseWorkspace) -> URL {
        courseMemoryFolderURL(for: workspace).appendingPathComponent("index.md")
    }

    private func courseWikiIndexURL(for workspace: CourseWorkspace) -> URL {
        courseMemoryFolderURL(for: workspace)
            .appendingPathComponent("wiki", isDirectory: true)
            .appendingPathComponent("index.md")
    }

    func refreshCourseMemoryNow() {
        guard activeWorkspace != nil else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        refreshActiveWorkspaceFromDisk(showNewDocumentFeedback: false)
        if activeWorkspace != nil && latestStatusMessage != "I could not refresh the course folder." {
            latestStatusMessage = isContinuityFollowingPaused
                ? "Ready. Follow My Pencil is paused."
                : "Ready. Watching this folder for new course files."
        }
    }

    func toggleContinuityFollowing() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            let updatedSettings = ContinuityFollowSettings(isPaused: !isContinuityFollowingPaused)
            try writeContinuityFollowSettings(updatedSettings, workspace: activeWorkspace)
            isContinuityFollowingPaused = updatedSettings.isPaused

            if updatedSettings.isPaused {
                continuitySession = nil
                continuityRelatedSource = nil
                latestStatusMessage = "Follow My Pencil paused. Clicky will stop treating worksheet updates as current work."
            } else {
                continuitySession = loadLatestContinuitySession(for: activeWorkspace)
                continuityRelatedSource = nil
                latestStatusMessage = "Follow My Pencil resumed."
                refreshActiveWorkspaceFromDisk(showNewDocumentFeedback: false)
            }
        } catch {
            latestStatusMessage = "I could not update Follow My Pencil."
            print("CourseWorkspaceStore continuity follow settings error: \(error)")
        }
    }

    func renameActiveCourse() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let nameField = NSTextField(string: activeWorkspace.displayName)
        nameField.placeholderString = "Course name"
        nameField.frame = NSRect(x: 0, y: 0, width: 260, height: 24)

        let alert = NSAlert()
        alert.messageText = "Rename this course"
        alert.informativeText = "This changes Clicky's course label and local course memory. Your original files stay where they are."
        alert.accessoryView = nameField
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")

        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let newDisplayName = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        confirmCourseName(newDisplayName)
    }

    func confirmCourseName(_ proposedDisplayName: String) {
        guard var activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let newDisplayName = proposedDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newDisplayName.isEmpty else {
            latestStatusMessage = "Course name cannot be empty."
            return
        }

        let didRename = newDisplayName != activeWorkspace.displayName
        do {
            if didRename {
                activeWorkspace.displayName = newDisplayName
                try writeWorkspaceManifest(for: activeWorkspace)
                let materialRecords = try refreshCourseMemoryBundle(
                    for: activeWorkspace,
                    event: "Renamed course to \(newDisplayName)."
                )
                activeWorkspace.indexedDocumentCount = materialRecords.count
                activeWorkspace.ingestionState = .complete
                try writeWorkspaceManifest(for: activeWorkspace)
                updateRecentMaterialRecords(materialRecords)
                refreshLearnerProfileSummary(for: activeWorkspace)
            }

            setCourseNameConfirmation(true, for: activeWorkspace)
            persist(activeWorkspace)
            self.activeWorkspace = activeWorkspace
            hasConfirmedCourseName = true
            latestStatusMessage = didRename
                ? "Renamed course to \(newDisplayName)."
                : "Course name saved: \(newDisplayName)."
        } catch {
            latestStatusMessage = "I could not rename this course."
            print("CourseWorkspaceStore rename error: \(error)")
        }
    }

    func showCourseMemoryActions() {
        guard activeWorkspace != nil else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let alert = NSAlert()
        alert.messageText = "Course memory"
        alert.informativeText = "Export a copy of Clicky's course memory, or reset the generated memory without changing your original course files."
        alert.addButton(withTitle: "Export")
        alert.addButton(withTitle: "Reset...")
        alert.addButton(withTitle: "Cancel")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            exportCourseMemoryArchive()
        case .alertSecondButtonReturn:
            confirmAndResetCourseMemory()
        default:
            break
        }
    }

    func exportCourseMemoryArchive() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let courseMemoryURL = activeWorkspace.workspaceFolderURL
        guard fileManager.fileExists(atPath: courseMemoryURL.path) else {
            latestStatusMessage = "Course memory is still being created."
            return
        }

        let savePanel = NSSavePanel()
        savePanel.title = "Export Course Memory"
        savePanel.message = "Save a portable copy of Clicky's generated course memory."
        savePanel.prompt = "Export"
        savePanel.canCreateDirectories = true
        savePanel.allowedContentTypes = [.zip]
        savePanel.nameFieldStringValue = courseMemoryArchiveFileName(for: activeWorkspace)

        guard savePanel.runModal() == .OK, let destinationURL = savePanel.url else {
            return
        }

        do {
            try refreshCourseMemoryBundle(for: activeWorkspace, event: "Exported course memory archive.")
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }

            try archiveCourseMemory(at: courseMemoryURL, to: destinationURL)
            latestStatusMessage = "Exported course memory."
            NSWorkspace.shared.activateFileViewerSelecting([destinationURL])
        } catch {
            latestStatusMessage = "I could not export course memory."
            print("CourseWorkspaceStore course memory export error: \(error)")
        }
    }

    private func confirmAndResetCourseMemory() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Reset course memory?"
        alert.informativeText = "Clicky will remove its generated memory for \(activeWorkspace.displayName), disconnect Canvas for this course, and rebuild from the files in your course folder. Your original course files will not be changed."
        alert.addButton(withTitle: "Reset Memory")
        alert.addButton(withTitle: "Cancel")

        guard alert.runModal() == .alertFirstButtonReturn else {
            return
        }

        resetCourseMemory()
    }

    private func resetCourseMemory() {
        guard var activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            courseFolderWatcher?.stop()
            courseFolderWatcher = nil

            if fileManager.fileExists(atPath: activeWorkspace.workspaceFolderURL.path) {
                try fileManager.removeItem(at: activeWorkspace.workspaceFolderURL)
            }

            try? canvasTokenStore.deleteAccessToken(workspaceID: activeWorkspace.id)
            try createWorkspaceDirectoryStructure(at: activeWorkspace.workspaceFolderURL)
            try writeInitialWorkspaceFiles(for: activeWorkspace)
            canvasContext = try canvasContextStore.ensureContextFiles(for: activeWorkspace)
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            try seedSourceMapForExistingMaterialsIfNeeded(workspace: activeWorkspace)
            let materialRecords = try refreshCourseMemoryBundle(
                for: activeWorkspace,
                event: "Reset and rebuilt course memory."
            )

            activeWorkspace.indexedDocumentCount = materialRecords.count
            activeWorkspace.ingestionState = .complete
            try writeWorkspaceManifest(for: activeWorkspace)
            persist(activeWorkspace)
            self.activeWorkspace = activeWorkspace
            latestMaterialName = nil
            updateRecentMaterialRecords(materialRecords)
            startWatchingActiveCourseFolder()
            latestStatusMessage = "Course memory reset and rebuilt."
        } catch {
            latestStatusMessage = "I could not reset course memory."
            print("CourseWorkspaceStore course memory reset error: \(error)")
            startWatchingActiveCourseFolder()
        }
    }

    func connectCanvasCourse(
        canvasURLText: String,
        courseIDText: String,
        courseNameText: String,
        accessTokenText: String
    ) async {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        let connectionDetails: CanvasConnectionDetails
        do {
            connectionDetails = try parseCanvasConnectionDetails(
                canvasURLText: canvasURLText,
                courseIDText: courseIDText,
                courseNameText: courseNameText,
                workspace: activeWorkspace
            )
        } catch {
            latestStatusMessage = "Paste a Canvas course URL first."
            return
        }

        do {
            let trimmedAccessToken = accessTokenText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedAccessToken.isEmpty {
                try canvasTokenStore.saveAccessToken(trimmedAccessToken, workspaceID: activeWorkspace.id)
            }

            guard let accessToken = try canvasTokenStore.accessToken(workspaceID: activeWorkspace.id),
                  !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                canvasContext = try canvasContextStore.saveLocalConnection(
                    baseURL: connectionDetails.baseURL,
                    courseID: connectionDetails.courseID,
                    courseName: connectionDetails.courseName,
                    syncState: .needsAuthorization,
                    for: activeWorkspace
                )
                refreshCanvasOnboardingState()
                refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
                refreshLearnerProfileSummary(for: activeWorkspace)
                latestStatusMessage = "Canvas course saved. Add a token to sync dates."
                return
            }

            isCanvasSyncing = true
            canvasContext = try canvasContextStore.saveSyncingContext(
                baseURL: connectionDetails.baseURL,
                courseID: connectionDetails.courseID,
                courseName: connectionDetails.courseName,
                for: activeWorkspace
            )
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            refreshLearnerProfileSummary(for: activeWorkspace)

            let syncedContext = try await canvasSyncService.syncCourse(
                baseURL: connectionDetails.baseURL,
                courseID: connectionDetails.courseID,
                courseNameFallback: connectionDetails.courseName,
                accessToken: accessToken
            )
            canvasContext = syncedContext
            try canvasContextStore.save(syncedContext, for: activeWorkspace)
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: syncedContext)
            refreshLearnerProfileSummary(for: activeWorkspace)
            let itemCount = syncedContext.upcomingItems.count
            latestStatusMessage = itemCount == 1
                ? "Canvas synced 1 upcoming item."
                : "Canvas synced \(itemCount) upcoming items."
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "Canvas sync failed."
            canvasContext = (try? canvasContextStore.saveErrorContext(
                message: message,
                for: activeWorkspace
            )) ?? canvasContext
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            refreshLearnerProfileSummary(for: activeWorkspace)
            latestStatusMessage = "Canvas needs attention."
            print("CourseWorkspaceStore Canvas sync error: \(error)")
        }

        isCanvasSyncing = false
    }

    func disconnectCanvasCourse() {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return
        }

        do {
            try canvasTokenStore.deleteAccessToken(workspaceID: activeWorkspace.id)
            canvasContext = try canvasContextStore.disconnect(for: activeWorkspace)
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: activeWorkspace, context: canvasContext)
            refreshLearnerProfileSummary(for: activeWorkspace)
            latestStatusMessage = "Canvas disconnected for this course."
        } catch {
            latestStatusMessage = "I could not disconnect Canvas."
            print("CourseWorkspaceStore Canvas disconnect error: \(error)")
        }
    }

    func saveDrawingNote(
        annotations: [CourseScreenAnnotation],
        whiteboard: CourseWhiteboard?,
        sourceCard: CourseSourceCard?,
        drawingSession: CourseDrawingSession? = nil
    ) -> URL? {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return nil
        }
        guard !annotations.isEmpty || whiteboard != nil else {
            latestStatusMessage = "There is no visual note to save yet."
            return nil
        }

        do {
            let noteURL = try writeDrawingNote(
                annotations: annotations,
                whiteboard: whiteboard,
                sourceCard: sourceCard,
                drawingSession: drawingSession,
                workspace: activeWorkspace
            )
            try refreshCourseMemoryBundle(
                for: activeWorkspace,
                event: "Saved visual note \(noteURL.lastPathComponent)."
            )
            latestStatusMessage = "Saved visual note to course notes."
            return noteURL
        } catch {
            latestStatusMessage = "I could not save that visual note."
            print("CourseWorkspaceStore drawing note error: \(error)")
            return nil
        }
    }

    func saveLearningArtifactNote(
        artifact: CourseLearningArtifact,
        sourceCard: CourseSourceCard?
    ) -> URL? {
        guard let activeWorkspace else {
            latestStatusMessage = "Choose a course folder first."
            return nil
        }

        do {
            let noteURL = try writeLearningArtifactNote(
                artifact: artifact,
                sourceCard: sourceCard,
                workspace: activeWorkspace
            )
            try refreshCourseMemoryBundle(
                for: activeWorkspace,
                event: "Saved quick check \(noteURL.lastPathComponent)."
            )
            latestStatusMessage = "Saved quick check to course notes."
            return noteURL
        } catch {
            latestStatusMessage = "I could not save that quick check."
            print("CourseWorkspaceStore learning artifact note error: \(error)")
            return nil
        }
    }

    func addCourseMaterial(from sourceURL: URL) {
        guard var workspace = activeWorkspace else {
            latestStatusMessage = "Add a course folder first."
            return
        }

        do {
            let existingRecords = loadMaterialRecords(for: workspace)
            let destinationResolution = try resolveCourseMaterialDestination(
                sourceURL,
                workspace: workspace,
                existingRecords: existingRecords
            )

            switch destinationResolution {
            case let .alreadyExists(existingRecord):
                latestMaterialName = existingRecord.fileName
                latestStatusMessage = "Already in \(workspace.displayName)."
                updateRecentMaterialRecords(existingRecords)
                return
            case let .importable(destinationURL, importAction):
                let isSupportedMaterial = isSupportedCourseMaterial(destinationURL)
                let extractedText = isSupportedMaterial
                    ? extractCourseMaterialText(from: destinationURL)
                    : CourseMaterialTextExtraction(textPreview: nil, sourceSnippets: nil)
                let existingRecord = existingRecords.first { $0.filePath == destinationURL.path }
                let materialTags = isSupportedMaterial
                    ? existingRecord?.tags
                    : ["course", "source", "reference", "unsupported"]
                let materialRecord = CourseMaterialRecord(
                    id: existingRecord?.id ?? stableWorkspaceIdentifier(for: destinationURL),
                    fileName: destinationURL.lastPathComponent,
                    filePath: destinationURL.path,
                    addedAt: existingRecord?.addedAt ?? Date(),
                    ingestionState: CourseWorkspaceIngestionState.derived(
                        textPreview: extractedText.textPreview,
                        sourceSnippets: extractedText.sourceSnippets,
                        pageCount: existingRecord?.pageCount,
                        okfConceptPath: existingRecord?.okfConceptPath,
                        tags: materialTags
                    ),
                    textPreview: extractedText.textPreview,
                    sourceSnippets: extractedText.sourceSnippets,
                    tags: materialTags
                )

                try appendMaterialRecord(materialRecord, workspace: workspace)
                let eventVerb = importAction == .updated ? "Updated" : (isSupportedMaterial ? "Added" : "Saved reference for")
                let materialRecords = try refreshCourseMemoryBundle(
                    for: workspace,
                    event: "\(eventVerb) \(destinationURL.lastPathComponent)."
                )
                try updateContinuityBaselines(
                    for: materialRecords.filter { $0.filePath == destinationURL.path },
                    workspace: workspace
                )

                workspace.indexedDocumentCount = materialRecords.count
                workspace.ingestionState = CourseWorkspaceIngestionState.aggregate(for: materialRecords)
                try writeWorkspaceManifest(for: workspace)
                persist(workspace)
                activeWorkspace = workspace
                updateRecentMaterialRecords(materialRecords)
                latestMaterialName = destinationURL.lastPathComponent
                latestStatusMessage = importStatusMessage(
                    action: importAction,
                    isSupportedMaterial: isSupportedMaterial
                )
                startWatchingActiveCourseFolder()
            }
        } catch {
            latestStatusMessage = "I could not add that document."
            print("CourseWorkspaceStore material import error: \(error)")
        }
    }

    func refreshActiveWorkspaceFromDisk(showNewDocumentFeedback: Bool = true) {
        guard var workspace = activeWorkspace else { return }

        do {
            let existingRecords = loadMaterialRecords(for: workspace)
            let discoveredRecords = discoverCourseMaterialRecords(in: workspace.rootFolderURL)
            let existingRecordsByPath = Dictionary(uniqueKeysWithValues: existingRecords.map { ($0.filePath, $0) })
            let discoveredRecordsByPath = Dictionary(uniqueKeysWithValues: discoveredRecords.map { ($0.filePath, $0) })
            let newRecords = discoveredRecords.filter { existingRecordsByPath[$0.filePath] == nil }
            let updatedRecords = discoveredRecords.filter { discoveredRecord in
                guard let existingRecord = existingRecordsByPath[discoveredRecord.filePath],
                      let existingHash = existingRecord.contentHash,
                      let currentHash = sha256HexDigest(for: URL(fileURLWithPath: discoveredRecord.filePath)) else {
                    return false
                }

                return existingHash != currentHash
            }
            let updatedRecordPaths = Set(updatedRecords.map(\.filePath))

            let mergedRecords = discoveredRecords.map { discoveredRecord in
                guard var existingRecord = existingRecordsByPath[discoveredRecord.filePath] else {
                    var newRecord = materialRecordWithCurrentFileMetadata(
                        discoveredRecord,
                        rootFolderURL: workspace.rootFolderURL
                    )
                    newRecord.addedAt = Date()
                    newRecord.ingestionState = CourseWorkspaceIngestionState.derived(
                        textPreview: newRecord.textPreview,
                        sourceSnippets: newRecord.sourceSnippets,
                        pageCount: newRecord.pageCount,
                        okfConceptPath: newRecord.okfConceptPath,
                        tags: newRecord.tags
                    )
                    return newRecord
                }

                if updatedRecordPaths.contains(discoveredRecord.filePath) {
                    let refreshedRecord = materialRecordWithCurrentFileMetadata(
                        discoveredRecord,
                        rootFolderURL: workspace.rootFolderURL
                    )
                    existingRecord.fileName = refreshedRecord.fileName
                    existingRecord.textPreview = refreshedRecord.textPreview
                    existingRecord.sourceSnippets = refreshedRecord.sourceSnippets
                    existingRecord.relativePath = refreshedRecord.relativePath ?? existingRecord.relativePath
                    existingRecord.fileSizeBytes = refreshedRecord.fileSizeBytes
                    existingRecord.contentHash = refreshedRecord.contentHash
                    existingRecord.lastModifiedAt = refreshedRecord.lastModifiedAt
                    existingRecord.pageCount = refreshedRecord.pageCount
                    existingRecord.tags = refreshedRecord.tags ?? existingRecord.tags
                    existingRecord.ingestionState = CourseWorkspaceIngestionState.derived(
                        textPreview: existingRecord.textPreview,
                        sourceSnippets: existingRecord.sourceSnippets,
                        pageCount: existingRecord.pageCount,
                        okfConceptPath: existingRecord.okfConceptPath,
                        tags: existingRecord.tags
                    )
                    return existingRecord
                }

                if existingRecord.textPreview == nil {
                    existingRecord.textPreview = discoveredRecord.textPreview
                }
                if existingRecord.sourceSnippets?.isEmpty != false {
                    existingRecord.sourceSnippets = discoveredRecord.sourceSnippets
                }
                return existingRecord
            }
            let savedReferenceRecords = existingRecords.filter { existingRecord in
                guard discoveredRecordsByPath[existingRecord.filePath] == nil else { return false }
                guard fileManager.fileExists(atPath: existingRecord.filePath) else { return false }
                return existingRecord.tags?.contains("unsupported") == true
                    || !isSupportedCourseMaterial(URL(fileURLWithPath: existingRecord.filePath))
            }
            let mergedRecordsWithReferences = mergedRecords + savedReferenceRecords

            let refreshEvent: String? = newRecords.isEmpty
                ? (updatedRecords.isEmpty
                    ? nil
                    : "Updated \(updatedRecords.count == 1 ? updatedRecords[0].fileName : "\(updatedRecords.count) sources") from the course folder.")
                : "Added \(newRecords.count == 1 ? newRecords[0].fileName : "\(newRecords.count) new sources") from the course folder."
            let enrichedRecords = try writeCourseMemoryBundle(
                for: workspace,
                materialRecords: mergedRecordsWithReferences,
                event: refreshEvent
            )
            if enrichedRecords != existingRecords || discoveredRecordsByPath.count != existingRecordsByPath.count {
                try writeMaterialRecords(enrichedRecords, workspace: workspace)
            }

            workspace.indexedDocumentCount = enrichedRecords.count
            workspace.ingestionState = CourseWorkspaceIngestionState.aggregate(for: enrichedRecords)
            try writeWorkspaceManifest(for: workspace)
            refreshCanvasContext(for: workspace)
            isContinuityFollowingPaused = loadContinuityFollowSettings(for: workspace).isPaused
            if isContinuityFollowingPaused {
                continuitySession = nil
                continuityRelatedSource = nil
            } else if let updatedContinuitySession = makeContinuitySession(
                from: updatedRecords,
                workspace: workspace,
                canvasContext: canvasContext
            ) {
                try writeContinuitySession(updatedContinuitySession, workspace: workspace)
                continuitySession = updatedContinuitySession
                continuityRelatedSource = nil
            } else {
                continuitySession = loadLatestContinuitySession(for: workspace)
                continuityRelatedSource = nil
            }
            try updateContinuityBaselines(for: newRecords + updatedRecords, workspace: workspace)
            persist(workspace)
            activeWorkspace = workspace
            updateRecentMaterialRecords(enrichedRecords)
            refreshLearnerProfileSummary(for: workspace)

            guard showNewDocumentFeedback else { return }

            if !newRecords.isEmpty {
                latestMaterialName = newRecords.count == 1
                    ? newRecords[0].fileName
                    : "\(newRecords.count) new documents"
                latestStatusMessage = "Added \(latestMaterialName ?? "new source"). Searchable now; still linking concepts."
            } else if !updatedRecords.isEmpty {
                latestMaterialName = updatedRecords.count == 1
                    ? updatedRecords[0].fileName
                    : "\(updatedRecords.count) updated documents"
                latestStatusMessage = "Updated \(latestMaterialName ?? "source"). Searchable now; still linking concepts."
            }
            if !newRecords.isEmpty || !updatedRecords.isEmpty {
                NotificationCenter.default.post(name: .clickyShowTransientCommandDock, object: nil)
            }
        } catch {
            latestStatusMessage = "I could not refresh the course folder."
            print("CourseWorkspaceStore folder refresh error: \(error)")
        }
    }

    func courseGroundingContext(
        for transcript: String,
        activeScreenContext: CourseActiveScreenContext?
    ) -> CourseGroundingContext? {
        guard let workspace = activeWorkspace else { return nil }

        let learnerProfileUpdateSummary = updateLearnerProfileIfNeeded(
            from: transcript,
            workspace: workspace
        )

        let retrievalText = [
            transcript,
            activeScreenContext?.searchText
        ]
            .compactMap { $0 }
            .joined(separator: " ")
        let materialRecords = loadMaterialRecords(for: workspace)
        let rankedMaterialRecords = rankedMaterialRecords(
            for: retrievalText,
            activeScreenContext: activeScreenContext,
            records: materialRecords
        )
        let selectedMaterialRecords = Array(rankedMaterialRecords.prefix(6))
        let retrievalTokens = courseSearchTokens(in: retrievalText)
        let loadedCanvasContext = loadCanvasContextForPrompt(workspace: workspace)
        let courseMemoryContext = courseMemoryReader.readContext(
            workspace: workspace,
            materialRecords: selectedMaterialRecords,
            retrievalText: retrievalText
        )
        isContinuityFollowingPaused = loadContinuityFollowSettings(for: workspace).isPaused
        let latestContinuitySession = isContinuityFollowingPaused ? nil : loadLatestContinuitySession(for: workspace)
        continuitySession = latestContinuitySession
        continuityRelatedSource = nil
        let continuityCard: CourseSourceCard?
        let shouldPreferContinuity: Bool
        if let latestContinuitySession {
            continuityCard = continuitySourceCard(for: latestContinuitySession)
            shouldPreferContinuity = shouldPreferContinuitySession(
                latestContinuitySession,
                transcript: transcript,
                activeScreenContext: activeScreenContext
            )
        } else {
            continuityCard = nil
            shouldPreferContinuity = false
        }
        let activeMatchedMaterialRecord = selectedMaterialRecords.first { materialRecord in
            activeDocumentMatchScore(materialRecord, activeScreenContext: activeScreenContext) > 0
        }
        let currentMaterialRecord = activeMatchedMaterialRecord ?? selectedMaterialRecords.first
        let learningIntent = courseLearningIntent(
            for: transcript,
            currentMaterialRecord: activeMatchedMaterialRecord,
            selectedMaterialRecords: selectedMaterialRecords
        )
        let sourceCardCandidates = sourceCardCandidatesIfRelevant(
            workspace: workspace,
            materialRecords: selectedMaterialRecords,
            transcriptTokens: retrievalTokens,
            activeScreenContext: activeScreenContext
        )
        let primarySourceCardID = sourceCardCandidates.first?.sourceCard.id
        let primaryMaterialRecord = selectedMaterialRecords.first { materialRecord in
            materialRecord.id == primarySourceCardID
        } ?? currentMaterialRecord
        let supportingSource = supportingSource(
            from: sourceCardCandidates,
            excludingPrimaryID: primarySourceCardID
        ) ?? supportingCourseConnectionSource(
            primaryMaterialRecord: primaryMaterialRecord,
            materialRecords: materialRecords,
            transcriptTokens: retrievalTokens,
            learningIntent: learningIntent
        )
        let selectedCourseSourceCard = sourceCardCandidates.first.map { primaryCandidate in
            var sourceCard = primaryCandidate.sourceCard
            sourceCard.supportingSource = supportingSource ?? recalledStudentNoteSupportingSource(
                for: courseMemoryContext.recalledStudentNoteSourceCard
            )
            return sourceCard
        }
        let continuityCardWithMemory = continuityCard.map { card in
            var sourceCard = card
            let nonSelfSupportingSource = supportingSource.flatMap { source -> CourseSupportingSource? in
                guard source.filePath != card.filePath else { return nil }
                return source
            }
            let rankedCourseSource = selectedCourseSourceCard.flatMap { candidate -> CourseSupportingSource? in
                guard candidate.id != card.id,
                      candidate.filePath != card.filePath else {
                    return nil
                }
                return CourseSupportingSource(
                    title: candidate.title,
                    subtitle: candidate.subtitle,
                    filePath: candidate.filePath,
                    locationText: candidate.locationText,
                    previewText: candidate.previewText
                )
            } ?? selectedMaterialRecords.first { materialRecord in
                materialRecord.filePath != card.filePath
                    && materialRecord.tags?.contains("unsupported") != true
            }.map { materialRecord in
                CourseSupportingSource(
                    title: materialRecord.fileName,
                    subtitle: "Related course source",
                    filePath: materialRecord.filePath,
                    locationText: materialRecord.sourceSnippets?.first?.locationLabel,
                    previewText: materialRecord.sourceSnippets?.first?.text ?? materialRecord.textPreview
                )
            }
            sourceCard.supportingSource = nonSelfSupportingSource
                ?? rankedCourseSource
                ?? recalledStudentNoteSupportingSource(
                for: courseMemoryContext.recalledStudentNoteSourceCard
            )
            return sourceCard
        }
        if let continuityCardWithMemory {
            continuityRelatedSource = continuityCardWithMemory.supportingSource
        } else if latestContinuitySession == nil {
            continuityRelatedSource = nil
        }
        let selectedSourceCard: CourseSourceCard?
        if shouldPreferContinuity {
            selectedSourceCard = continuityCardWithMemory
                ?? selectedCourseSourceCard
                ?? courseMemoryContext.recalledStudentNoteSourceCard
        } else {
            selectedSourceCard = selectedCourseSourceCard
                ?? continuityCardWithMemory
                ?? courseMemoryContext.recalledStudentNoteSourceCard
        }
        let currentCourseSourceLine = currentCourseSourceLine(
            for: currentMaterialRecord,
            activeScreenContext: activeScreenContext
        )
        let currentSourceConfidenceLine = currentSourceConfidenceLine(
            matchedMaterialRecord: activeMatchedMaterialRecord,
            fallbackMaterialRecord: currentMaterialRecord,
            transcript: transcript,
            activeScreenContext: activeScreenContext
        )
        let supportingCourseSourceLine = supportingCourseSourceLine(supportingSource)
        let continuityPromptLine: String
        if isContinuityFollowingPaused {
            continuityPromptLine = "- Follow My Pencil is paused. Do not use recently updated worksheet metadata or claim Clicky is reading the student's current handwritten work."
        } else {
            continuityPromptLine = latestContinuitySession?.promptSummaryText
                ?? "- No recently updated worksheet or marked-up course file is active."
        }
        let referenceCardLine = referenceCardPromptLine(selectedSourceCard)
        let upcomingPriorityLine = canvasContextStore.priorityPromptLine(for: loadedCanvasContext)

        let sourceLines: String
        if selectedMaterialRecords.isEmpty {
            sourceLines = "- No individual source files are indexed yet."
        } else {
            sourceLines = selectedMaterialRecords.enumerated().map { index, materialRecord in
                let activePageHint = activePageHint(
                    for: materialRecord,
                    activeScreenContext: activeScreenContext
                )
                let sourceSnippet = bestSourceSnippet(
                    for: materialRecord,
                    transcriptTokens: retrievalTokens,
                    activePageHint: activePageHint
                )
                let currentScreenText = activeDocumentMatchScore(
                    materialRecord,
                    activeScreenContext: activeScreenContext
                ) > 0 ? " · current screen" : ""
                let previewText: String
                if let sourceSnippet {
                    previewText = "\n   Preview (\(sourceSnippet.locationLabel)): \(sourceSnippet.text)"
                } else {
                    previewText = materialRecord.textPreview.map { "\n   Preview: \($0)" } ?? ""
                }
                let conceptPathText = materialRecord.okfConceptPath.map { "\n   Course memory: \($0)" } ?? ""
                let pageCountText = materialRecord.pageCount.map { "\n   Pages/slides: \($0)" } ?? ""
                let sensitiveText = materialRecord.tags?.contains(where: { ["assignment", "exam", "quiz"].contains($0) }) == true
                    ? "\n   Sensitive coursework: explain concepts, do not complete the work for the student."
                    : ""
                return "\(index + 1). \(materialRecord.fileName) (\(materialRecord.ingestionState.displayText)\(currentScreenText))\(conceptPathText)\(pageCountText)\(sensitiveText)\(previewText)"
            }
            .joined(separator: "\n")
        }

        let promptText = """
        \(transcript)

        Course workspace context:
        - Course: \(workspace.displayName)
        - Source folder: \(workspace.rootFolderURL.lastPathComponent)
        - Indexed sources: \(workspace.indexedDocumentCount)

        Visible screen hints:
        \(activeScreenContext?.promptSummary ?? "- Active app/window: unavailable")

        Current course source:
        \(currentCourseSourceLine)
        \(currentSourceConfidenceLine)

        Current worksheet or marked-up work:
        \(continuityPromptLine)

        Supporting course connection:
        \(supportingCourseSourceLine)

        Learning intent:
        - Mode: \(learningIntent.title)
        - Guidance: \(learningIntent.promptGuidance)
        \(upcomingPriorityLine)

        Reference card state:
        \(referenceCardLine)

        Learner profile for this course:
        \(courseMemoryContext.learnerProfileText)
        \(learnerProfileUpdatePromptLine(learnerProfileUpdateSummary))

        \(canvasContextStore.promptSummary(for: loadedCanvasContext))

        Candidate course sources:
        \(sourceLines)

        Course memory snippets:
        \(courseMemoryContext.sourceMemoryText)

        Tutor behavior for this course:
        - Prefer the course workspace and cited course sources over generic knowledge.
        - Use the visible screen to identify the current topic, document, page, or region; do not treat a description of the screen as the answer.
        - For "how/why/how does this work" questions, explain the mechanism, cause/effect, intuition, or process first, then tie it back to one visible or source-grounded detail.
        - Follow the learning intent above; keep the first answer fast and directly useful.
        - If a candidate course source or visible reference card is relevant, mention it naturally in the answer.
        - A reference card is shown only when Clicky found a plausible matching source; align the spoken explanation with that card when it is actually helpful, and do not force a citation if the source does not explain the current question.
        - If a likely current course source is present, start there for vague questions like "what is going on here"; if it seems uncertain, ask a short clarification.
        - If current worksheet or marked-up work is present, treat it as the student's current work surface for "stuck here" questions. Use uncertainty language until handwriting, page, or markup details are visible or extracted.
        - If a supporting course connection is present, use it to connect the current material back to an earlier lecture, reading, note, or prerequisite concept when that genuinely helps.
        - If Canvas has an upcoming exam, quiz, or assignment and it is relevant, briefly say why this material matters for that upcoming work.
        - For current work marked as hint-first coursework support, coach concepts, check reasoning, and give one small nudge before any worked step; ask before showing a fuller worked step, and do not write a submission-ready answer.
        - Use active app/window hints to identify the current document, but verify against the screenshot or source list before treating them as exact citations.
        - Before answering, silently execute the Current Opus Execution Plan from learner.md: choose the focus, sequence, source strategy, and checkpoint cadence, then answer naturally without exposing planning jargon.
        - Adapt answer length, visual style, quizzing, and analogies to the learner profile above.
        - If the learner profile just changed, follow it immediately in this answer and acknowledge it in one short phrase only if that feels natural.
        - Do not quote or invent slide/page text unless it is visible in the screenshot or present in the prompt.
        - If only a filename is available, say what concept it likely points to without pretending it proves a citation.
        - If the best source is tagged assignment, exam, or quiz, teach the underlying idea and avoid directly solving graded work.
        """

        return CourseGroundingContext(promptText: promptText, sourceCard: selectedSourceCard)
    }

    private func learnerProfileUpdatePromptLine(_ updateSummary: String?) -> String {
        guard let updateSummary else { return "" }
        return "- Just learned from this request: \(updateSummary)"
    }

    private func createWorkspaceDirectoryStructure(at workspaceFolderURL: URL) throws {
        let directories = [
            workspaceFolderURL,
            workspaceFolderURL.appendingPathComponent("okf", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/lectures", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/sources", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/concepts", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/assignments", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/readings", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/exams", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/student-notes", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/canvas", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/continuity", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("okf/wiki", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("continuity", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("continuity/thumbnails", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("continuity/diffs", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("canvas", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("thumbnails", isDirectory: true),
            workspaceFolderURL.appendingPathComponent("cache", isDirectory: true)
        ]

        for directoryURL in directories {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }
    }

    private func writeInitialWorkspaceFiles(for workspace: CourseWorkspace) throws {
        try writeWorkspaceManifest(for: workspace)
        _ = try learnerProfileStore.ensureProfileExists(workspace: workspace)

        try writeTextIfMissing(
            "[]",
            to: workspace.workspaceFolderURL.appendingPathComponent("source-map.json")
        )
    }

    private func writeWorkspaceManifest(for workspace: CourseWorkspace) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let manifestData = try encoder.encode(workspace)
        try manifestData.write(to: workspace.workspaceFolderURL.appendingPathComponent("manifest.json"), options: .atomic)
    }

    private func courseMemoryArchiveFileName(for workspace: CourseWorkspace) -> String {
        let safeCourseName = workspace.displayName
            .lowercased()
            .unicodeScalars
            .map { unicodeScalar -> Character in
                CharacterSet.alphanumerics.contains(unicodeScalar) ? Character(unicodeScalar) : "-"
            }
            .reduce(into: "") { partialResult, character in
                partialResult.append(character)
            }
            .split(separator: "-")
            .joined(separator: "-")
        let baseName = safeCourseName.isEmpty ? "course" : safeCourseName
        return "\(baseName)-clicky-memory.zip"
    }

    private func archiveCourseMemory(at sourceURL: URL, to destinationURL: URL) throws {
        let archiveProcess = Process()
        archiveProcess.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        archiveProcess.arguments = [
            "-c",
            "-k",
            "--sequesterRsrc",
            "--keepParent",
            sourceURL.path,
            destinationURL.path
        ]

        try archiveProcess.run()
        archiveProcess.waitUntilExit()

        guard archiveProcess.terminationStatus == 0 else {
            throw CourseMemoryActionError.archiveFailed(archiveProcess.terminationStatus)
        }
    }

    private func seedSourceMapForExistingMaterialsIfNeeded(workspace: CourseWorkspace) throws {
        let sourceMapURL = workspace.workspaceFolderURL.appendingPathComponent("source-map.json")

        if let existingData = try? Data(contentsOf: sourceMapURL),
           let existingRecords = try? JSONDecoder().decode([CourseMaterialRecord].self, from: existingData),
           !existingRecords.isEmpty {
            return
        }

        let materialRecords = discoverCourseMaterialRecords(in: workspace.rootFolderURL)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(materialRecords)
        try data.write(to: sourceMapURL, options: .atomic)
    }

    @discardableResult
    private func refreshCourseMemoryBundle(
        for workspace: CourseWorkspace,
        event: String?
    ) throws -> [CourseMaterialRecord] {
        let materialRecords = loadMaterialRecords(for: workspace)
        let enrichedRecords = try writeCourseMemoryBundle(
            for: workspace,
            materialRecords: materialRecords,
            event: event
        )
        try writeMaterialRecords(enrichedRecords, workspace: workspace)
        return enrichedRecords
    }

    @discardableResult
    private func writeCourseMemoryBundle(
        for workspace: CourseWorkspace,
        materialRecords: [CourseMaterialRecord],
        event: String?
    ) throws -> [CourseMaterialRecord] {
        let enrichedRecords = try okfBundleWriter.writeBundle(
            for: workspace,
            materialRecords: materialRecords,
            event: event
        )
        return enrichedRecords
    }

    private func writeDrawingNote(
        annotations: [CourseScreenAnnotation],
        whiteboard: CourseWhiteboard?,
        sourceCard: CourseSourceCard?,
        drawingSession: CourseDrawingSession?,
        workspace: CourseWorkspace
    ) throws -> URL {
        let notesFolderURL = workspace.workspaceFolderURL
            .appendingPathComponent("okf", isDirectory: true)
            .appendingPathComponent("student-notes", isDirectory: true)
        try fileManager.createDirectory(at: notesFolderURL, withIntermediateDirectories: true)

        let now = Date()
        let noteKind = whiteboard == nil ? "drawing" : "whiteboard"
        let noteTitle = "Clicky Visual Note \(displayTimestamp(for: now))"
        let fileName = "clicky-\(noteKind)-\(fileSafeTimestamp(for: now)).md"
        let noteURL = notesFolderURL.appendingPathComponent(fileName)
        let noteTags = visualNoteTags(noteKind: noteKind, sourceCard: sourceCard)
        let learnerProfileText = learnerProfileStore.summaryText(workspace: workspace)
        let noteDescription = visualNoteDescription(
            noteKind: noteKind,
            annotations: annotations,
            whiteboard: whiteboard,
            sourceCard: sourceCard,
            drawingSession: drawingSession
        )
        let drawingContextLine = drawingSession?.contextLine ?? "Current screen"
        let drawingNextActionLine = drawingSession?.nextActionText ?? "Ask Clicky to explain, pin, or quiz from this note."
        let drawingStatusLine = drawingSession?.statusLine(isSaved: true) ?? "Saved drawing"
        let sourceLines: String
        if let sourceCard {
            let sourceLocationLine = noteDetailLine("Source location", sourceCard.locationText)
            let sourceRelevanceLine = noteDetailLine("Why this source", sourceCard.relevanceReason)
            let sourceQuoteLine = noteDetailLine("Matched phrase", sourceCard.quotedPhrase)
            let sourcePreviewLine = sourceCard.previewText.map {
                "- Source preview: \(limitedPromptLine($0, maxCharacters: 420))\n"
            } ?? ""
            let sourcePathLine = "- Source path: \(markdownFileLink(label: "Open source", filePath: sourceCard.filePath))"
            let supportingLines = supportingSourceMarkdownLines(sourceCard.supportingSource)
            sourceLines = """
            - Source title: \(sourceCard.title)
            - Source context: \(sourceCard.subtitle)
            \(sourceLocationLine)\
            \(sourceRelevanceLine)\
            \(sourceQuoteLine)\
            \(sourcePreviewLine)\
            \(sourcePathLine)
            \(supportingLines)
            """
        } else {
            sourceLines = "- Source: current screen"
        }

        let annotationLines: String
        if annotations.isEmpty {
            annotationLines = "No screen marks were saved for this note."
        } else {
            annotationLines = annotations.enumerated().map { index, annotation in
                let label = annotation.label.map { " - \($0)" } ?? ""
                return "\(index + 1). \(annotation.kind.displayName)\(label) at \(formattedRect(annotation.rect))"
            }
            .joined(separator: "\n")
        }

        let whiteboardLines: String
        if let whiteboard {
            let stepLines = whiteboard.steps.enumerated().map { index, step in
                "\(index + 1). \(step)"
            }
            .joined(separator: "\n")

            whiteboardLines = """

            # Whiteboard

            ## \(whiteboard.title)

            \(stepLines.isEmpty ? "No whiteboard steps were saved for this note." : stepLines)
            """
        } else {
            whiteboardLines = ""
        }

        let text = """
        ---
        type: \(yamlString("Student Note"))
        title: \(yamlString(noteTitle))
        description: \(yamlString(noteDescription))
        tags: \(yamlList(noteTags))
        timestamp: \(yamlString(ISO8601DateFormatter().string(from: now)))
        clicky_note_kind: \(yamlString(noteKind))
        clicky_mark_count: \(annotations.count)
        clicky_whiteboard_title: \(yamlOptionalString(whiteboard?.title))
        clicky_whiteboard_steps: \(whiteboard?.steps.count ?? 0)
        clicky_source_title: \(yamlOptionalString(sourceCard?.title))
        clicky_source_location: \(yamlOptionalString(sourceCard?.locationText))
        clicky_source_path: \(yamlOptionalString(sourceCard?.filePath))
        clicky_source_relevance: \(yamlOptionalString(sourceCard?.relevanceReason))
        clicky_source_quote: \(yamlOptionalString(sourceCard?.quotedPhrase))
        clicky_drawing_grounding: \(yamlOptionalString(drawingSession?.groundingState.rawValue))
        clicky_drawing_status: \(yamlOptionalString(drawingStatusLine))
        clicky_drawing_context: \(yamlOptionalString(drawingSession?.contextLine))
        clicky_drawing_next_action: \(yamlOptionalString(drawingSession?.nextActionText))
        clicky_supporting_source_title: \(yamlOptionalString(sourceCard?.supportingSource?.title))
        clicky_supporting_source_location: \(yamlOptionalString(sourceCard?.supportingSource?.locationText))
        clicky_supporting_source_path: \(yamlOptionalString(sourceCard?.supportingSource?.filePath))
        clicky_supporting_source_preview: \(yamlOptionalString(sourceCard?.supportingSource?.previewText.map { limitedPromptLine($0, maxCharacters: 240) }))
        clicky_learner_profile: \(yamlString(learnerProfileText))
        ---

        # Clicky Visual Note

        Saved from an on-screen Clicky explanation.

        # Source

        \(sourceLines)

        # Visual Summary

        \(noteDescription)

        - Drawing context: \(drawingContextLine)
        - Drawing status: \(drawingStatusLine)
        - Next action: \(drawingNextActionLine)

        # Learner Profile Context

        \(learnerProfileText)

        \(whiteboardLines)

        # Marks

        \(annotationLines)

        # Follow-up

        Ask Clicky to reopen the related source, explain this visually again, or quiz from this note.
        """

        try text.write(to: noteURL, atomically: true, encoding: .utf8)
        try updateStudentNotesIndex(workspace: workspace)
        return noteURL
    }

    private func writeLearningArtifactNote(
        artifact: CourseLearningArtifact,
        sourceCard: CourseSourceCard?,
        workspace: CourseWorkspace
    ) throws -> URL {
        let notesFolderURL = workspace.workspaceFolderURL
            .appendingPathComponent("okf", isDirectory: true)
            .appendingPathComponent("student-notes", isDirectory: true)
        try fileManager.createDirectory(at: notesFolderURL, withIntermediateDirectories: true)

        let now = Date()
        let noteKind = artifact.kind.rawValue
        let noteTitle = "Clicky \(artifact.kind.displayName): \(artifact.title) \(displayTimestamp(for: now))"
        let fileName = "clicky-\(noteKind)-\(fileSafeTimestamp(for: now)).md"
        let noteURL = notesFolderURL.appendingPathComponent(fileName)
        let learnerProfileText = learnerProfileStore.summaryText(workspace: workspace)
        let sourceTitle = sourceCard?.title ?? artifact.sourceTitle
        let noteDescription = learningArtifactDescription(artifact: artifact, sourceTitle: sourceTitle)
        let sourceLines: String
        if let sourceCard {
            let sourceLocationLine = noteDetailLine("Source location", sourceCard.locationText)
            let sourceRelevanceLine = noteDetailLine("Why this source", sourceCard.relevanceReason)
            let sourceQuoteLine = noteDetailLine("Matched phrase", sourceCard.quotedPhrase)
            let sourcePreviewLine = sourceCard.previewText.map {
                "- Source preview: \(limitedPromptLine($0, maxCharacters: 420))\n"
            } ?? ""
            let sourcePathLine = "- Source path: \(markdownFileLink(label: "Open source", filePath: sourceCard.filePath))"
            let supportingLines = supportingSourceMarkdownLines(sourceCard.supportingSource)
            sourceLines = """
            - Source title: \(sourceCard.title)
            - Source context: \(sourceCard.subtitle)
            \(sourceLocationLine)\
            \(sourceRelevanceLine)\
            \(sourceQuoteLine)\
            \(sourcePreviewLine)\
            \(sourcePathLine)
            \(supportingLines)
            """
        } else if let sourceTitle, !sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sourceLines = "- Source title: \(sourceTitle)"
        } else {
            sourceLines = "- Source: current screen"
        }

        let hintSection = artifact.hint.map {
            """

            # Hint

            \($0)
            """
        } ?? ""
        let answerSection = artifact.answer.map {
            """

            # Answer

            \($0)
            """
        } ?? ""

        let text = """
        ---
        type: \(yamlString("Student Note"))
        title: \(yamlString(noteTitle))
        description: \(yamlString(noteDescription))
        tags: \(yamlList(learningArtifactNoteTags(artifact: artifact, sourceCard: sourceCard)))
        timestamp: \(yamlString(ISO8601DateFormatter().string(from: now)))
        clicky_note_kind: \(yamlString(noteKind))
        clicky_artifact_kind: \(yamlString(artifact.kind.rawValue))
        clicky_artifact_title: \(yamlString(artifact.title))
        clicky_checkpoint_prompt: \(yamlString(artifact.prompt))
        clicky_checkpoint_hint: \(yamlOptionalString(artifact.hint))
        clicky_checkpoint_answer: \(yamlOptionalString(artifact.answer))
        clicky_source_title: \(yamlOptionalString(sourceTitle))
        clicky_source_location: \(yamlOptionalString(sourceCard?.locationText))
        clicky_source_path: \(yamlOptionalString(sourceCard?.filePath))
        clicky_source_relevance: \(yamlOptionalString(sourceCard?.relevanceReason))
        clicky_source_quote: \(yamlOptionalString(sourceCard?.quotedPhrase))
        clicky_supporting_source_title: \(yamlOptionalString(sourceCard?.supportingSource?.title))
        clicky_supporting_source_location: \(yamlOptionalString(sourceCard?.supportingSource?.locationText))
        clicky_supporting_source_path: \(yamlOptionalString(sourceCard?.supportingSource?.filePath))
        clicky_supporting_source_preview: \(yamlOptionalString(sourceCard?.supportingSource?.previewText.map { limitedPromptLine($0, maxCharacters: 240) }))
        clicky_learner_profile: \(yamlString(learnerProfileText))
        ---

        # \(artifact.kind.displayName)

        Saved from a Clicky tutor checkpoint.

        # Source

        \(sourceLines)

        # Prompt

        \(artifact.prompt)
        \(hintSection)
        \(answerSection)

        # Learner Profile Context

        \(learnerProfileText)

        # Follow-up

        Ask Clicky to quiz from this checkpoint again, reopen the related source, or turn it into a tiny whiteboard.
        """

        try text.write(to: noteURL, atomically: true, encoding: .utf8)
        try updateStudentNotesIndex(workspace: workspace)
        return noteURL
    }

    private func updateStudentNotesIndex(workspace: CourseWorkspace) throws {
        let notesFolderURL = workspace.workspaceFolderURL
            .appendingPathComponent("okf", isDirectory: true)
            .appendingPathComponent("student-notes", isDirectory: true)
        guard let enumerator = fileManager.enumerator(
            at: notesFolderURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let noteFiles = enumerator
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "md" && $0.lastPathComponent != "index.md" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }

        let noteLines = noteFiles.map { fileURL in
            let noteText = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
            let frontmatter = parseSimpleFrontmatter(from: noteText)
            let title = frontmatter["title"] ?? fileURL.deletingPathExtension().lastPathComponent
            let kind = frontmatter["clicky_note_kind"] ?? "visual note"
            let description = frontmatter["description"]
            let sourceTitle = frontmatter["clicky_source_title"]
            let sourceLocation = frontmatter["clicky_source_location"]
            let supportingTitle = frontmatter["clicky_supporting_source_title"]
            let markCount = frontmatter["clicky_mark_count"]
            let whiteboardTitle = frontmatter["clicky_whiteboard_title"]
            let whiteboardSteps = frontmatter["clicky_whiteboard_steps"]
            let learnerProfile = frontmatter["clicky_learner_profile"]
            let markText = markCount.map { ", \($0) marks" } ?? ""
            let whiteboardText = whiteboardSteps
                .flatMap { Int($0) }
                .flatMap { $0 > 0 ? ", \($0) whiteboard steps" : nil } ?? ""
            let sourceText = visualNoteIndexSourceText(title: sourceTitle, location: sourceLocation)
            let detailLines = [
                "Source: \(sourceText)",
                description.map { "Why saved: \($0)" },
                whiteboardTitle.map { "Whiteboard: \($0)" },
                supportingTitle.map { "Connects to: \($0)" },
                learnerProfile.map { "Learner: \($0)" }
            ]
                .compactMap { $0 }
                .map { "  \($0)" }
                .joined(separator: "\n")
            return """
            * [\(title)](\(fileURL.lastPathComponent)) - \(kind)\(markText)\(whiteboardText)
            \(detailLines)
            """
        }
        .joined(separator: "\n")
        let text = """
        # Student Notes

        Saved Clicky visual explanations. Clicky reads this folder as course memory when future questions touch the same source, concept, or learner preference.

        \(noteLines.isEmpty ? "No saved Clicky notes yet." : noteLines)
        """
        try text.write(to: notesFolderURL.appendingPathComponent("index.md"), atomically: true, encoding: .utf8)
    }

    private func noteDetailLine(_ label: String, _ value: String?) -> String {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        return "- \(label): \(value)\n"
    }

    private func supportingSourceMarkdownLines(_ supportingSource: CourseSupportingSource?) -> String {
        guard let supportingSource else {
            return "- Connects to: no supporting source saved"
        }

        let supportingLocationText = supportingSource.locationText.map { ", \($0)" } ?? ""
        let supportingPreviewLine = supportingSource.previewText.map {
            "\n- Supporting preview: \(limitedPromptLine($0, maxCharacters: 300))"
        } ?? ""
        let supportingPathLine = "\n- Supporting path: \(markdownFileLink(label: "Open supporting source", filePath: supportingSource.filePath))"
        return """
        - Connects to: \(supportingSource.title)\(supportingLocationText)
        - Connection context: \(supportingSource.subtitle)\(supportingPreviewLine)\(supportingPathLine)
        """
    }

    private func markdownFileLink(label: String, filePath: String?) -> String {
        guard let filePath, !filePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "unknown"
        }

        return "[\(label)](\(URL(fileURLWithPath: filePath).absoluteString))"
    }

    private func visualNoteIndexSourceText(title: String?, location: String?) -> String {
        guard let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "current screen"
        }

        if let location, !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(title), \(location)"
        }

        return title
    }

    private func formattedRect(_ rect: CGRect) -> String {
        "x:\(Int(rect.minX)), y:\(Int(rect.minY)), w:\(Int(rect.width)), h:\(Int(rect.height))"
    }

    private func visualNoteTags(noteKind: String, sourceCard: CourseSourceCard?) -> [String] {
        var tags = ["student-note", "clicky", "visual-note", noteKind]
        if sourceCard != nil {
            tags.append("source-linked")
        }
        return tags
    }

    private func learningArtifactNoteTags(
        artifact: CourseLearningArtifact,
        sourceCard: CourseSourceCard?
    ) -> [String] {
        var tags = ["student-note", "clicky", "learning-artifact", artifact.kind.rawValue]
        if sourceCard != nil || artifact.sourceTitle != nil {
            tags.append("source-linked")
        }
        return tags
    }

    private func visualNoteDescription(
        noteKind: String,
        annotations: [CourseScreenAnnotation],
        whiteboard: CourseWhiteboard?,
        sourceCard: CourseSourceCard?,
        drawingSession: CourseDrawingSession?
    ) -> String {
        let markCount = annotations.count
        let markText = markCount == 1 ? "1 screen mark" : "\(markCount) screen marks"
        let whiteboardText = whiteboard.map { " and a \($0.steps.count)-step whiteboard" } ?? ""
        let sourceText: String
        if let sourceCard {
            sourceText = " grounded in \(sourceCard.title)"
        } else if let drawingSession {
            switch drawingSession.groundingState {
            case .courseSource:
                sourceText = drawingSession.sourceTitle.map { " grounded in \($0)" } ?? " with course-source context"
            case .explicitRequest:
                sourceText = " from a student-requested visual"
            case .preview:
                sourceText = " from a screen preview"
            }
        } else {
            sourceText = " grounded in the current screen"
        }
        return "Saved \(noteKind) with \(markText)\(whiteboardText)\(sourceText)."
    }

    private func learningArtifactDescription(
        artifact: CourseLearningArtifact,
        sourceTitle: String?
    ) -> String {
        let sourceText: String
        if let sourceTitle, !sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sourceText = " grounded in \(sourceTitle)"
        } else {
            sourceText = " from the current explanation"
        }

        return "Saved \(artifact.kind.displayName.lowercased())\(sourceText): \(limitedPromptLine(artifact.prompt, maxCharacters: 120))"
    }

    private func parseSimpleFrontmatter(from text: String) -> [String: String] {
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
            let value = rawValue.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            guard !value.isEmpty, value != "null" else { continue }
            values[key] = value
        }
        return values
    }

    private func yamlString(_ value: String) -> String {
        let escapedValue = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escapedValue)\""
    }

    private func yamlOptionalString(_ value: String?) -> String {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "null" }
        return yamlString(value)
    }

    private func yamlList(_ values: [String]) -> String {
        "[\(values.map(yamlString).joined(separator: ", "))]"
    }

    private func fileSafeTimestamp(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }

    private func displayTimestamp(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    private func refreshCanvasContext(for workspace: CourseWorkspace) {
        do {
            canvasContext = try canvasContextStore.ensureContextFiles(for: workspace)
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: workspace, context: canvasContext)
        } catch {
            canvasContext = .empty
            refreshCanvasOnboardingState()
            print("CourseWorkspaceStore Canvas context refresh error: \(error)")
        }
    }

    private func loadCanvasContextForPrompt(workspace: CourseWorkspace) -> CanvasCourseContext {
        do {
            let context = try canvasContextStore.loadOrCreateContext(for: workspace)
            canvasContext = context
            refreshCanvasOnboardingState()
            refreshLearnerCanvasContext(for: workspace, context: context)
            refreshLearnerProfileSummary(for: workspace)
            return context
        } catch {
            print("CourseWorkspaceStore Canvas prompt context error: \(error)")
            return canvasContext
        }
    }

    @discardableResult
    private func updateLearnerProfileIfNeeded(from transcript: String, workspace: CourseWorkspace) -> String? {
        do {
            guard let updateSummary = try learnerProfileStore.updateProfileIfNeeded(
                from: transcript,
                workspace: workspace
            ) else {
                return nil
            }

            refreshLearnerProfileSummary(for: workspace)
            _ = try refreshCourseMemoryBundle(
                for: workspace,
                event: "Updated learner profile from a student preference."
            )
            latestStatusMessage = "Learner profile updated: \(updateSummary)."
            return updateSummary
        } catch {
            print("CourseWorkspaceStore learner profile update error: \(error)")
            return nil
        }
    }

    private func refreshLearnerProfileSummary(for workspace: CourseWorkspace) {
        learnerProfileSummary = learnerProfileStore.summaryText(workspace: workspace)
        learnerPlanStatusText = learnerProfileStore.planStatusText(workspace: workspace)
        hasLearnerOnboardingProfile = learnerProfileStore.hasCompletedOnboarding(workspace: workspace)
    }

    private func refreshLearnerCanvasContext(for workspace: CourseWorkspace, context: CanvasCourseContext) {
        do {
            try learnerProfileStore.refreshCanvasContext(workspace: workspace, canvasContext: context)
        } catch {
            print("CourseWorkspaceStore learner Canvas refresh error: \(error)")
        }
    }

    private func refreshCanvasOnboardingState() {
        hasReviewedCanvasOnboarding = canvasContext.onboardingChoice != nil
            || canvasContext.course != nil
            || canvasContext.syncState != .disconnected
    }

    private func parseCanvasConnectionDetails(
        canvasURLText: String,
        courseIDText: String,
        courseNameText: String,
        workspace: CourseWorkspace
    ) throws -> CanvasConnectionDetails {
        let trimmedURLText = canvasURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCourseIDText = courseIDText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCourseNameText = courseNameText.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedURLText.isEmpty,
           let existingCourse = canvasContext.course,
           let existingBaseURL = existingCourse.baseURL {
            return CanvasConnectionDetails(
                baseURL: existingBaseURL,
                courseID: trimmedCourseIDText.isEmpty ? existingCourse.courseID : trimmedCourseIDText,
                courseName: trimmedCourseNameText.isEmpty ? existingCourse.courseName : trimmedCourseNameText
            )
        }

        let normalizedURLText = trimmedURLText.contains("://") ? trimmedURLText : "https://\(trimmedURLText)"
        guard let inputURL = URL(string: normalizedURLText),
              let baseURL = canvasBaseURL(from: inputURL) else {
            throw CanvasConnectionParseError.invalidURL
        }

        let courseID = trimmedCourseIDText.isEmpty
            ? canvasCourseID(from: inputURL)
            : trimmedCourseIDText
        guard let courseID, !courseID.isEmpty else {
            throw CanvasConnectionParseError.missingCourseID
        }

        return CanvasConnectionDetails(
            baseURL: baseURL,
            courseID: courseID,
            courseName: trimmedCourseNameText.isEmpty ? workspace.displayName : trimmedCourseNameText
        )
    }

    private func parseCanvasDiscoveryBaseURL(canvasURLText: String) throws -> URL {
        let trimmedURLText = canvasURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedURLText.isEmpty,
           let existingCourse = canvasContext.course,
           let existingBaseURL = existingCourse.baseURL {
            return existingBaseURL
        }

        if trimmedURLText.isEmpty,
           let discoveredCourse = canvasContext.discoveredCourses?.first,
           let discoveredBaseURL = URL(string: discoveredCourse.baseURLString) {
            return discoveredBaseURL
        }

        let normalizedURLText = trimmedURLText.contains("://") ? trimmedURLText : "https://\(trimmedURLText)"
        guard let inputURL = URL(string: normalizedURLText),
              let baseURL = canvasBaseURL(from: inputURL) else {
            throw CanvasConnectionParseError.invalidURL
        }

        return baseURL
    }

    private func canvasBaseURL(from inputURL: URL) -> URL? {
        guard let scheme = inputURL.scheme, let host = inputURL.host else { return nil }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = inputURL.port
        return components.url
    }

    private func canvasCourseID(from inputURL: URL) -> String? {
        let pathComponents = inputURL.pathComponents.filter { $0 != "/" }
        guard let coursesIndex = pathComponents.firstIndex(of: "courses") else {
            return nil
        }

        let courseIDIndex = pathComponents.index(after: coursesIndex)
        guard courseIDIndex < pathComponents.endIndex else { return nil }
        return pathComponents[courseIDIndex]
    }

    private func migrateLegacyCourseMemoryIfNeeded(workspace: inout CourseWorkspace) {
        guard shouldMigrateLegacyCourseMemory(for: workspace) else { return }

        do {
            let materialRecords = try refreshCourseMemoryBundle(
                for: workspace,
                event: "Updated local course memory format."
            )
            workspace.indexedDocumentCount = materialRecords.count
            workspace.ingestionState = .complete
            try writeWorkspaceManifest(for: workspace)
            activeWorkspace = workspace
            updateRecentMaterialRecords(materialRecords)
            persist(workspace)
            latestStatusMessage = "Ready. Watching this folder for new course files."
        } catch {
            print("CourseWorkspaceStore course memory migration error: \(error)")
        }
    }

    private func shouldMigrateLegacyCourseMemory(for workspace: CourseWorkspace) -> Bool {
        let okfIndexURL = workspace.workspaceFolderURL.appendingPathComponent("okf/index.md")
        guard let indexText = try? String(contentsOf: okfIndexURL, encoding: .utf8) else {
            return true
        }

        if indexText.contains("okf_version: \"0.1\"") {
            return false
        }

        if indexText.contains("This is the local course memory for Clicky.") {
            return true
        }

        return !indexText.contains("# Course Memory")
    }

    private func appendMaterialRecord(_ materialRecord: CourseMaterialRecord, workspace: CourseWorkspace) throws {
        var records = loadMaterialRecords(for: workspace)
        var recordsByPath = Dictionary(uniqueKeysWithValues: records.map { ($0.filePath, $0) })
        recordsByPath[materialRecord.filePath] = materialRecord
        records = recordsByPath.values.sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        try writeMaterialRecords(records, workspace: workspace)
    }

    private func writeMaterialRecords(_ materialRecords: [CourseMaterialRecord], workspace: CourseWorkspace) throws {
        let sourceMapURL = workspace.workspaceFolderURL.appendingPathComponent("source-map.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let sortedRecords = materialRecords.sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        let data = try encoder.encode(sortedRecords)
        try data.write(to: sourceMapURL, options: .atomic)
    }

    private func makeContinuitySession(
        from updatedRecords: [CourseMaterialRecord],
        workspace: CourseWorkspace,
        canvasContext: CanvasCourseContext
    ) -> ContinuityWorksheetSession? {
        guard let currentWorkRecord = updatedRecords
            .filter({ isContinuityWorkCandidate($0) })
            .sorted(by: continuityRecordSort)
            .first else {
            return nil
        }

        let sourceFileURL = URL(fileURLWithPath: currentWorkRecord.filePath)
        let canvasMatch = matchingCanvasItem(for: sourceFileURL, context: canvasContext)
        let safetyMode = continuitySafetyMode(for: sourceFileURL, canvasMatch: canvasMatch)
        let inspection = inspectContinuityWork(currentWorkRecord, workspace: workspace)
        let relatedSourceIDs = relatedContinuitySourceIDs(
            currentWorkRecord: currentWorkRecord,
            inspection: inspection,
            canvasMatch: canvasMatch,
            workspace: workspace
        )
        return ContinuityWorksheetSession(
            id: stableWorkspaceIdentifier(for: sourceFileURL),
            courseID: workspace.id,
            sourceFileURL: sourceFileURL,
            fileDisplayName: currentWorkRecord.fileName,
            canvasAssignmentID: canvasMatch?.id,
            canvasAssignmentTitle: canvasMatch?.title,
            canvasAssignmentDueAt: canvasMatch?.dueAt,
            activePageIndex: inspection.activePageIndex,
            latestMarkupRegion: inspection.latestMarkupRegion,
            printedPromptText: inspection.printedPromptText,
            handwritingPreviewText: inspection.handwritingPreviewText,
            mathOCRText: inspection.mathOCRText,
            changedAt: Date(),
            relatedSourceIDs: relatedSourceIDs,
            learnerMode: learnerProfileStore.summaryText(workspace: workspace),
            safetyMode: safetyMode,
            previewThumbnailPath: inspection.previewThumbnailPath
        )
    }

    private func relatedContinuitySourceIDs(
        currentWorkRecord: CourseMaterialRecord,
        inspection: ContinuityWorkInspection,
        canvasMatch: CanvasUpcomingItem?,
        workspace: CourseWorkspace
    ) -> [String] {
        let currentWorkPath = URL(fileURLWithPath: currentWorkRecord.filePath).standardizedFileURL.path
        let searchText = [
            currentWorkRecord.fileName,
            currentWorkRecord.textPreview,
            currentWorkRecord.sourceSnippets?.map(\.text).joined(separator: " "),
            inspection.printedPromptText,
            inspection.handwritingPreviewText,
            inspection.mathOCRText,
            canvasMatch?.title
        ]
            .compactMap { $0 }
            .joined(separator: " ")
        let searchTokens = courseSearchTokens(in: searchText)
        guard !searchTokens.isEmpty else { return [] }

        let candidateRecords = loadMaterialRecords(for: workspace).filter { materialRecord in
            URL(fileURLWithPath: materialRecord.filePath).standardizedFileURL.path != currentWorkPath
                && materialRecord.tags?.contains("unsupported") != true
        }

        let scoredRecords = candidateRecords.compactMap { materialRecord -> (record: CourseMaterialRecord, score: Int)? in
            var score = scoreMaterialRecord(materialRecord, transcriptTokens: searchTokens)
            if isLectureLikeSource(materialRecord), score > 0 {
                score += 3
            }
            guard score > 0 else { return nil }
            return (materialRecord, score)
        }

        return scoredRecords
            .sorted { left, right in
                if left.score == right.score {
                    return left.record.fileName.localizedStandardCompare(right.record.fileName) == .orderedAscending
                }
                return left.score > right.score
            }
            .prefix(3)
            .map(\.record.id)
    }

    private func inspectContinuityWork(
        _ materialRecord: CourseMaterialRecord,
        workspace: CourseWorkspace
    ) -> ContinuityWorkInspection {
        let fileURL = URL(fileURLWithPath: materialRecord.filePath)
        switch fileURL.pathExtension.lowercased() {
        case "pdf":
            return inspectContinuityPDF(fileURL: fileURL, workspace: workspace)
        case "jpg", "jpeg", "png", "heic":
            return inspectContinuityImage(fileURL: fileURL)
        default:
            return .empty
        }
    }

    private func inspectContinuityPDF(
        fileURL: URL,
        workspace: CourseWorkspace
    ) -> ContinuityWorkInspection {
        guard let pdfDocument = PDFDocument(url: fileURL), pdfDocument.pageCount > 0 else {
            return .empty
        }

        let changedPageSignal = changedPDFPageSignal(fileURL: fileURL, pdfDocument: pdfDocument, workspace: workspace)
        let changedPageIndex = changedPageSignal?.pageIndex
        let annotationSignals = continuityPDFAnnotationSignals(in: pdfDocument)
        let annotationSignal = changedPageIndex.flatMap { pageIndex in
            annotationSignals.first { $0.pageIndex == pageIndex }
        } ?? annotationSignals.first
        let activePageIndex = changedPageIndex
            ?? annotationSignal?.pageIndex
            ?? (pdfDocument.pageCount == 1 ? 0 : nil)
        let printedPromptText = activePageIndex.flatMap { pageIndex in
            pdfDocument.page(at: pageIndex)?.string
        }.flatMap { normalizedPreviewText($0, characterLimit: 640) }
        let handwritingPreviewText: String? = {
            if let annotationSignal {
                let markText = annotationSignal.annotationCount == 1 ? "1 PDF markup annotation" : "\(annotationSignal.annotationCount) PDF markup annotations"
                return "\(markText) detected"
            }
            if let changedPageSignal {
                if changedPageSignal.normalizedRegion != nil {
                    return "Rendered page change detected; likely writing region estimated from page diff"
                }
                return "Rendered page change detected; writing may be flattened into the PDF"
            }
            return nil
        }()
        let previewThumbnailPath = activePageIndex.flatMap { pageIndex in
            continuityPDFThumbnailPath(
                fileURL: fileURL,
                pageIndex: pageIndex,
                workspace: workspace
            )
        }

        return ContinuityWorkInspection(
            activePageIndex: activePageIndex,
            latestMarkupRegion: annotationSignal?.normalizedRegion ?? changedPageSignal?.normalizedRegion,
            printedPromptText: printedPromptText,
            handwritingPreviewText: handwritingPreviewText,
            mathOCRText: nil,
            previewThumbnailPath: previewThumbnailPath
        )
    }

    private func inspectContinuityImage(fileURL: URL) -> ContinuityWorkInspection {
        let dimensionsText: String? = {
            guard let imageSource = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
                  let pixelWidth = properties[kCGImagePropertyPixelWidth] as? CGFloat,
                  let pixelHeight = properties[kCGImagePropertyPixelHeight] as? CGFloat,
                  pixelWidth > 0,
                  pixelHeight > 0 else {
                return nil
            }

            return "Image dimensions: \(Int(pixelWidth)) by \(Int(pixelHeight)) pixels."
        }()

        return ContinuityWorkInspection(
            activePageIndex: nil,
            latestMarkupRegion: CGRect(x: 0, y: 0, width: 1, height: 1),
            printedPromptText: dimensionsText,
            handwritingPreviewText: "Whole image treated as the current handwritten work region",
            mathOCRText: nil,
            previewThumbnailPath: fileURL.path
        )
    }

    private func continuityPDFAnnotationSignals(in pdfDocument: PDFDocument) -> [ContinuityPDFAnnotationSignal] {
        (0..<pdfDocument.pageCount).compactMap { pageIndex -> ContinuityPDFAnnotationSignal? in
            guard let page = pdfDocument.page(at: pageIndex) else { return nil }
            let pageBounds = page.bounds(for: .cropBox)
            guard pageBounds.width > 0, pageBounds.height > 0 else { return nil }

            let markupAnnotations = page.annotations.filter(isLikelyContinuityMarkupAnnotation)
            guard !markupAnnotations.isEmpty else { return nil }

            let unionBounds = markupAnnotations
                .map(\.bounds)
                .reduce(CGRect.null) { partialResult, annotationBounds in
                    partialResult.union(annotationBounds)
                }
                .intersection(pageBounds)
            guard !unionBounds.isNull, !unionBounds.isEmpty else { return nil }

            return ContinuityPDFAnnotationSignal(
                pageIndex: pageIndex,
                normalizedRegion: normalizedPDFRegion(unionBounds, pageBounds: pageBounds),
                annotationCount: markupAnnotations.count
            )
        }
        .sorted { leftSignal, rightSignal in
            if leftSignal.pageIndex != rightSignal.pageIndex {
                return leftSignal.pageIndex > rightSignal.pageIndex
            }

            return leftSignal.annotationCount > rightSignal.annotationCount
        }
    }

    private func isLikelyContinuityMarkupAnnotation(_ annotation: PDFAnnotation) -> Bool {
        guard annotation.bounds.width >= 2, annotation.bounds.height >= 2 else { return false }

        let annotationType = annotation.type?.lowercased() ?? ""
        if ["link", "widget", "popup"].contains(where: { annotationType.contains($0) }) {
            return false
        }

        return [
            "ink",
            "highlight",
            "free",
            "text",
            "line",
            "square",
            "circle",
            "underline",
            "strike",
            "stamp"
        ].contains { annotationType.contains($0) }
    }

    private func normalizedPDFRegion(_ annotationBounds: CGRect, pageBounds: CGRect) -> CGRect {
        let x = (annotationBounds.minX - pageBounds.minX) / pageBounds.width
        let y = (pageBounds.maxY - annotationBounds.maxY) / pageBounds.height
        let width = annotationBounds.width / pageBounds.width
        let height = annotationBounds.height / pageBounds.height
        return CGRect(
            x: min(max(x, 0), 1),
            y: min(max(y, 0), 1),
            width: min(max(width, 0), 1),
            height: min(max(height, 0), 1)
        )
    }

    private func changedPDFPageSignal(
        fileURL: URL,
        pdfDocument: PDFDocument,
        workspace: CourseWorkspace
    ) -> ContinuityPDFChangeSignal? {
        guard let baseline = loadContinuityPDFBaseline(fileURL: fileURL, workspace: workspace) else {
            return nil
        }

        let currentPageHashes = renderPDFPageHashes(pdfDocument: pdfDocument)
        guard !currentPageHashes.isEmpty else { return nil }

        let changedPageIndex: Int?
        let comparableCount = min(baseline.pageHashes.count, currentPageHashes.count)
        if let pageIndex = (0..<comparableCount).first(where: { baseline.pageHashes[$0] != currentPageHashes[$0] }) {
            changedPageIndex = pageIndex
        } else if baseline.pageHashes.count != currentPageHashes.count {
            changedPageIndex = min(comparableCount, currentPageHashes.count - 1)
        } else {
            changedPageIndex = nil
        }

        guard let changedPageIndex else { return nil }

        let currentSignature = renderPDFPageSignatures(pdfDocument: pdfDocument)
            .first { $0.pageIndex == changedPageIndex }
        let baselineSignature = baseline.pageSignatures?
            .first { $0.pageIndex == changedPageIndex }
        let changedRegion = baselineSignature.flatMap { baselineSignature in
            currentSignature.flatMap {
                normalizedChangedRegion(from: baselineSignature, to: $0)
            }
        }

        return ContinuityPDFChangeSignal(
            pageIndex: changedPageIndex,
            normalizedRegion: changedRegion
        )
    }

    private func isContinuityWorkCandidate(_ materialRecord: CourseMaterialRecord) -> Bool {
        let fileExtension = URL(fileURLWithPath: materialRecord.filePath).pathExtension.lowercased()
        return ["pdf", "jpg", "jpeg", "png", "heic"].contains(fileExtension)
    }

    private func continuityRecordSort(_ leftRecord: CourseMaterialRecord, _ rightRecord: CourseMaterialRecord) -> Bool {
        let leftURL = URL(fileURLWithPath: leftRecord.filePath)
        let rightURL = URL(fileURLWithPath: rightRecord.filePath)
        let leftDate = (try? leftURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            ?? leftRecord.addedAt
        let rightDate = (try? rightURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            ?? rightRecord.addedAt
        if leftDate != rightDate {
            return leftDate > rightDate
        }

        return leftRecord.fileName.localizedStandardCompare(rightRecord.fileName) == .orderedAscending
    }

    private func continuitySafetyMode(
        for fileURL: URL,
        canvasMatch: CanvasUpcomingItem?
    ) -> CourseworkSafetyMode {
        if canvasMatch?.needsCourseworkSafety == true {
            return .courseworkHinting
        }

        let lowercasedName = fileURL.deletingPathExtension().lastPathComponent.lowercased()
        if ["assignment", "homework", "hw", "problem", "pset", "quiz", "exam", "midterm", "final"].contains(where: { lowercasedName.contains($0) }) {
            return .courseworkHinting
        }

        return .normal
    }

    private func matchingCanvasItem(
        for fileURL: URL,
        context: CanvasCourseContext
    ) -> CanvasUpcomingItem? {
        context.upcomingItems
            .prioritizedCanvasItems()
            .filter(\.needsCourseworkSafety)
            .map { item in
                ContinuityCanvasMatch(
                    item: item,
                    score: continuityCanvasMatchScore(fileURL: fileURL, item: item)
                )
            }
            .filter { $0.score >= 3 }
            .sorted { left, right in
                if left.score != right.score {
                    return left.score > right.score
                }

                return left.item.title.localizedStandardCompare(right.item.title) == .orderedAscending
            }
            .first?
            .item
    }

    private func continuityCanvasMatchScore(fileURL: URL, item: CanvasUpcomingItem) -> Int {
        let fileStem = fileURL.deletingPathExtension().lastPathComponent
        let fileKeys = documentIdentityKeys(from: fileStem)
        let itemKeys = documentIdentityKeys(from: item.title)
        var score = fileKeys.intersection(itemKeys).isEmpty ? 0 : 6

        let fileTokens = courseSearchTokens(in: fileStem)
        let itemTokens = courseSearchTokens(in: item.title)
        score += fileTokens.intersection(itemTokens).count * 2

        let fileNumbers = numberTokens(in: fileStem)
        let itemNumbers = numberTokens(in: item.title)
        if !fileNumbers.isDisjoint(with: itemNumbers) {
            score += 4
        }

        let lowercasedFileStem = fileStem.lowercased()
        let lowercasedItemTitle = item.title.lowercased()
        if lowercasedFileStem.contains("hw"), lowercasedItemTitle.contains("homework") {
            score += 2
        }
        if lowercasedFileStem.contains("pset"), lowercasedItemTitle.contains("problem") {
            score += 2
        }

        return score
    }

    private func numberTokens(in text: String) -> Set<String> {
        Set(text.split { !$0.isNumber }.map(String.init))
    }

    private func iso8601String(from date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private func updateContinuityBaselines(
        for materialRecords: [CourseMaterialRecord],
        workspace: CourseWorkspace
    ) throws {
        let continuityRecords = materialRecords.filter(isContinuityWorkCandidate)
        guard !continuityRecords.isEmpty else { return }

        try createContinuityDirectoryStructure(for: workspace)
        for materialRecord in continuityRecords {
            let fileURL = URL(fileURLWithPath: materialRecord.filePath)
            guard fileURL.pathExtension.lowercased() == "pdf" else { continue }
            try writeContinuityPDFBaseline(fileURL: fileURL, workspace: workspace)
        }
    }

    private func writeContinuityPDFBaseline(fileURL: URL, workspace: CourseWorkspace) throws {
        guard let pdfDocument = PDFDocument(url: fileURL), pdfDocument.pageCount > 0 else { return }

        let baseline = ContinuityPDFBaseline(
            fileID: stableWorkspaceIdentifier(for: fileURL),
            fileDisplayName: fileURL.lastPathComponent,
            pageCount: pdfDocument.pageCount,
            pageHashes: renderPDFPageHashes(pdfDocument: pdfDocument),
            pageSignatures: renderPDFPageSignatures(pdfDocument: pdfDocument),
            updatedAt: Date()
        )
        guard !baseline.pageHashes.isEmpty else { return }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(baseline)
        try data.write(to: continuityPDFBaselineURL(fileURL: fileURL, workspace: workspace), options: .atomic)
    }

    private func loadContinuityPDFBaseline(
        fileURL: URL,
        workspace: CourseWorkspace
    ) -> ContinuityPDFBaseline? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: continuityPDFBaselineURL(fileURL: fileURL, workspace: workspace)) else {
            return nil
        }

        return try? decoder.decode(ContinuityPDFBaseline.self, from: data)
    }

    private func loadContinuityFollowSettings(for workspace: CourseWorkspace) -> ContinuityFollowSettings {
        let decoder = JSONDecoder()
        guard let data = try? Data(contentsOf: continuityFollowSettingsURL(for: workspace)),
              let settings = try? decoder.decode(ContinuityFollowSettings.self, from: data) else {
            return .active
        }

        return settings
    }

    private func writeContinuityFollowSettings(
        _ settings: ContinuityFollowSettings,
        workspace: CourseWorkspace
    ) throws {
        try createContinuityDirectoryStructure(for: workspace)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings)
        try data.write(to: continuityFollowSettingsURL(for: workspace), options: .atomic)
    }

    private func continuityPDFBaselineURL(fileURL: URL, workspace: CourseWorkspace) -> URL {
        let fileID = stableWorkspaceIdentifier(for: fileURL)
        return continuityFolderURL(for: workspace)
            .appendingPathComponent("diffs", isDirectory: true)
            .appendingPathComponent("\(fileID)-page-baseline.json")
    }

    private func continuityFollowSettingsURL(for workspace: CourseWorkspace) -> URL {
        continuityFolderURL(for: workspace).appendingPathComponent("settings.json")
    }

    private func loadLatestContinuitySession(for workspace: CourseWorkspace) -> ContinuityWorksheetSession? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: latestContinuitySessionURL(for: workspace)) else {
            return nil
        }

        return try? decoder.decode(ContinuityWorksheetSession.self, from: data)
    }

    private func writeContinuitySession(
        _ session: ContinuityWorksheetSession,
        workspace: CourseWorkspace
    ) throws {
        try createContinuityDirectoryStructure(for: workspace)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let latestData = try continuityLatestData(for: session, encoder: encoder)
        try latestData.write(to: latestContinuitySessionURL(for: workspace), options: .atomic)

        var sessions = loadContinuitySessions(for: workspace)
        sessions.removeAll { $0.id == session.id && $0.changedAt == session.changedAt }
        sessions.insert(session, at: 0)
        sessions = Array(sessions.prefix(25))
        let sessionsData = try encoder.encode(sessions)
        try sessionsData.write(to: continuityFolderURL(for: workspace).appendingPathComponent("sessions.json"), options: .atomic)

        try writeContinuityOKFIndex(for: session, workspace: workspace)
    }

    private func continuityLatestData(
        for session: ContinuityWorksheetSession,
        encoder: JSONEncoder
    ) throws -> Data {
        let sessionData = try encoder.encode(session)
        guard var latestObject = try JSONSerialization.jsonObject(with: sessionData) as? [String: Any] else {
            return sessionData
        }

        latestObject["file"] = session.fileDisplayName
        latestObject["page"] = session.activePageIndex.map { $0 + 1 } ?? NSNull()
        latestObject["surface"] = session.workSurfaceText
        latestObject["changed_at"] = iso8601String(from: session.changedAt)
        latestObject["detected_region"] = session.latestMarkupRegion.map { region in
            [
                region.origin.x,
                region.origin.y,
                region.width,
                region.height
            ]
        } ?? NSNull()
        latestObject["mode"] = continuityModeLabel(for: session)
        latestObject["safety"] = continuitySafetyLabel(for: session.safetyMode)
        latestObject["canvas_match"] = session.canvasAssignmentTitle ?? NSNull()
        latestObject["learner_mode"] = session.learnerMode
        latestObject["signal"] = session.commandDockSignalLabel
        latestObject["status"] = session.commandDockLine

        guard JSONSerialization.isValidJSONObject(latestObject) else {
            return sessionData
        }

        return try JSONSerialization.data(
            withJSONObject: latestObject,
            options: [.prettyPrinted, .sortedKeys]
        )
    }

    private func continuityModeLabel(for session: ContinuityWorksheetSession) -> String {
        if session.safetyMode == .courseworkHinting {
            return "assignment_continuity"
        }

        if session.isImageWork {
            return "image_continuity"
        }

        return "live_worksheet"
    }

    private func continuitySafetyLabel(for safetyMode: CourseworkSafetyMode) -> String {
        switch safetyMode {
        case .normal:
            return "normal_tutoring"
        case .courseworkHinting:
            return "coursework_hinting"
        }
    }

    private func loadContinuitySessions(for workspace: CourseWorkspace) -> [ContinuityWorksheetSession] {
        let sessionsURL = continuityFolderURL(for: workspace).appendingPathComponent("sessions.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: sessionsURL),
              let sessions = try? decoder.decode([ContinuityWorksheetSession].self, from: data) else {
            return []
        }

        return sessions
    }

    private func createContinuityDirectoryStructure(for workspace: CourseWorkspace) throws {
        let directories = [
            continuityFolderURL(for: workspace),
            continuityFolderURL(for: workspace).appendingPathComponent("thumbnails", isDirectory: true),
            continuityFolderURL(for: workspace).appendingPathComponent("diffs", isDirectory: true),
            workspace.workspaceFolderURL
                .appendingPathComponent("okf", isDirectory: true)
                .appendingPathComponent("continuity", isDirectory: true)
        ]

        for directoryURL in directories {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }
    }

    private func continuityFolderURL(for workspace: CourseWorkspace) -> URL {
        workspace.workspaceFolderURL.appendingPathComponent("continuity", isDirectory: true)
    }

    private func latestContinuitySessionURL(for workspace: CourseWorkspace) -> URL {
        continuityFolderURL(for: workspace).appendingPathComponent("latest.json")
    }

    private func writeContinuityOKFIndex(
        for session: ContinuityWorksheetSession,
        workspace: CourseWorkspace
    ) throws {
        let okfURL = workspace.workspaceFolderURL
            .appendingPathComponent("okf", isDirectory: true)
            .appendingPathComponent("continuity", isDirectory: true)
            .appendingPathComponent("index.md")
        let canvasLine = session.canvasAssignmentTitle.map { title in
            if let canvasDueText = session.canvasDueText {
                return "- Canvas match: \(title), \(canvasDueText)"
            }
            return "- Canvas match: \(title)"
        } ?? "- Canvas match: not found yet"
        let regionLine = session.latestMarkupRegion.map { region in
            "- Detected region: x \(Int((region.origin.x * 100).rounded()))%, y \(Int((region.origin.y * 100).rounded()))%, width \(Int((region.width * 100).rounded()))%, height \(Int((region.height * 100).rounded()))%"
        } ?? "- Detected region: not detected yet"
        let thumbnailLine = session.previewThumbnailPath.map { "- Preview thumbnail: \($0)" } ?? "- Preview thumbnail: not available yet"
        let promptLine = session.printedPromptText.map {
            session.isImageWork
                ? "- Image info: \(limitedPromptLine($0, maxCharacters: 320))"
                : "- Page text preview: \(limitedPromptLine($0, maxCharacters: 320))"
        } ?? (session.isImageWork ? "- Image text/OCR: not extracted yet" : "- Page text preview: not extracted yet")
        let writingLine = session.handwritingPreviewText.map { "- Writing signal: \($0)" } ?? "- Writing signal: not available yet"
        let relatedSourceLine = session.relatedSourceIDs.isEmpty
            ? "- Related sources: not linked yet"
            : "- Related sources: \(session.relatedSourceIDs.joined(separator: ", "))"
        let text = """
        ---
        okf_version: "0.1"
        type: "Current Work"
        title: "\(workspace.displayName) Current Work"
        description: "Latest worksheet or marked-up course file Clicky noticed."
        resource: "\(session.sourceFileURL.absoluteString)"
        tags: [course, clicky, current-work]
        timestamp: "\(iso8601String(from: session.changedAt))"
        clicky_continuity_session_id: "\(session.id)"
        clicky_safety_mode: "\(session.safetyMode.rawValue)"
        ---

        # Current Work

        \(session.displayLine)

        - File: [\(session.fileDisplayName)](\(session.sourceFileURL.absoluteString))
        \(session.okfSurfaceLine)
        \(regionLine)
        \(thumbnailLine)
        \(promptLine)
        \(writingLine)
        \(canvasLine)
        \(relatedSourceLine)
        - Tutor mode: \(session.safetyMode.promptText)
        - Learner mode: \(session.learnerMode)

        Clicky should use this as the student's current work surface when they ask about what they are stuck on, while staying honest about what has and has not been extracted from the page.
        """

        try writeTextIfChanged(text, to: okfURL)
    }

    private func updateRecentMaterialRecords(_ materialRecords: [CourseMaterialRecord]) {
        recentMaterialRecords = Array(
            materialRecords
                .sorted { leftRecord, rightRecord in
                    if leftRecord.addedAt == rightRecord.addedAt {
                        return leftRecord.fileName.localizedStandardCompare(rightRecord.fileName) == .orderedAscending
                    }

                    return leftRecord.addedAt > rightRecord.addedAt
                }
                .prefix(4)
        )
    }

    private func startWatchingActiveCourseFolder() {
        courseFolderWatcher?.stop()
        courseFolderWatcher = nil

        guard let activeWorkspace else { return }

        let watcher = CourseFolderWatcher(folderURL: activeWorkspace.rootFolderURL) { [weak self] in
            Task { @MainActor in
                self?.refreshActiveWorkspaceFromDisk()
            }
        }
        watcher.start()
        courseFolderWatcher = watcher
    }

    private func resolveCourseMaterialDestination(
        _ sourceURL: URL,
        workspace: CourseWorkspace,
        existingRecords: [CourseMaterialRecord]
    ) throws -> CourseMaterialDestinationResolution {
        let standardizedSourceURL = sourceURL.standardizedFileURL
        let sourceHash = sha256HexDigest(for: standardizedSourceURL)
        let existingRecordsByPath = Dictionary(uniqueKeysWithValues: existingRecords.map { ($0.filePath, $0) })

        if let sourceHash,
           let duplicateRecord = existingRecord(
            matchingContentHash: sourceHash,
            existingRecords: existingRecords,
            excludingPath: standardizedSourceURL.path
           ) {
            return .alreadyExists(duplicateRecord)
        }

        let rootFolderURL = workspace.rootFolderURL.standardizedFileURL
        let rootFolderPathWithSlash = rootFolderURL.path + "/"
        if standardizedSourceURL.path.hasPrefix(rootFolderPathWithSlash) {
            if let existingRecord = existingRecordsByPath[standardizedSourceURL.path] {
                guard let sourceHash else {
                    return .alreadyExists(existingRecord)
                }

                if existingRecord.contentHash == sourceHash {
                    return .alreadyExists(existingRecord)
                }

                return .importable(standardizedSourceURL, .updated)
            }

            return .importable(standardizedSourceURL, .added)
        }

        let destinationURL = rootFolderURL.appendingPathComponent(standardizedSourceURL.lastPathComponent)
        if fileManager.fileExists(atPath: destinationURL.path) {
            let destinationHash = sha256HexDigest(for: destinationURL)
            if let sourceHash,
               destinationHash == sourceHash {
                if let existingRecord = existingRecordsByPath[destinationURL.path] {
                    return .alreadyExists(existingRecord)
                }

                return .importable(destinationURL, .added)
            }

            try replaceCourseMaterial(at: destinationURL, withCopyOf: standardizedSourceURL, workspace: workspace)
            return .importable(destinationURL, .updated)
        }

        try fileManager.copyItem(at: standardizedSourceURL, to: destinationURL)
        return .importable(destinationURL, .added)
    }

    private func replaceCourseMaterial(
        at destinationURL: URL,
        withCopyOf sourceURL: URL,
        workspace: CourseWorkspace
    ) throws {
        let temporaryURL = workspace.rootFolderURL
            .appendingPathComponent(".clicky-import-\(UUID().uuidString)-\(sourceURL.lastPathComponent)")
        do {
            try fileManager.copyItem(at: sourceURL, to: temporaryURL)
            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: temporaryURL)
        } catch {
            try? fileManager.removeItem(at: temporaryURL)
            throw error
        }
    }

    private func existingRecord(
        matchingContentHash contentHash: String,
        existingRecords: [CourseMaterialRecord],
        excludingPath excludedPath: String
    ) -> CourseMaterialRecord? {
        existingRecords.first { existingRecord in
            guard existingRecord.filePath != excludedPath else { return false }
            if existingRecord.contentHash == contentHash {
                return true
            }

            return sha256HexDigest(for: URL(fileURLWithPath: existingRecord.filePath)) == contentHash
        }
    }

    private func importStatusMessage(
        action: CourseMaterialImportAction,
        isSupportedMaterial: Bool
    ) -> String {
        guard isSupportedMaterial else {
            return "Saved the reference. I cannot search inside it yet."
        }

        switch action {
        case .added:
            return "Added. Searchable now; still linking concepts."
        case .updated:
            return "Updated. Searchable now; still linking concepts."
        }
    }

    private func copyIntoCourseFolderIfNeeded(_ sourceURL: URL, workspace: CourseWorkspace) throws -> URL {
        let standardizedSourceURL = sourceURL.standardizedFileURL
        let rootFolderPathWithSlash = workspace.rootFolderURL.standardizedFileURL.path + "/"

        if standardizedSourceURL.path.hasPrefix(rootFolderPathWithSlash) {
            return standardizedSourceURL
        }

        let destinationURL = availableDestinationURL(
            for: standardizedSourceURL.lastPathComponent,
            in: workspace.rootFolderURL
        )

        try fileManager.copyItem(at: standardizedSourceURL, to: destinationURL)
        return destinationURL
    }

    private func availableDestinationURL(for fileName: String, in folderURL: URL) -> URL {
        let originalDestinationURL = folderURL.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: originalDestinationURL.path) else {
            return originalDestinationURL
        }

        let fileExtension = originalDestinationURL.pathExtension
        let baseName = originalDestinationURL.deletingPathExtension().lastPathComponent

        for copyNumber in 2...100 {
            let candidateFileName: String
            if fileExtension.isEmpty {
                candidateFileName = "\(baseName) \(copyNumber)"
            } else {
                candidateFileName = "\(baseName) \(copyNumber).\(fileExtension)"
            }

            let candidateURL = folderURL.appendingPathComponent(candidateFileName)
            if !fileManager.fileExists(atPath: candidateURL.path) {
                return candidateURL
            }
        }

        return folderURL.appendingPathComponent(UUID().uuidString + "-" + fileName)
    }

    private func sha256HexDigest(for fileURL: URL) -> String? {
        guard let fileHandle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? fileHandle.close() }

        var hasher = SHA256()
        while true {
            let data = fileHandle.readData(ofLength: 1024 * 1024)
            if data.isEmpty { break }
            hasher.update(data: data)
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func sha256HexDigest(for data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func writeTextIfMissing(_ text: String, to fileURL: URL) throws {
        guard !fileManager.fileExists(atPath: fileURL.path) else { return }
        try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    private func writeTextIfChanged(_ text: String, to fileURL: URL) throws {
        try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let existingText = try? String(contentsOf: fileURL, encoding: .utf8),
           existingText == text {
            return
        }

        try text.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    private func persist(_ workspace: CourseWorkspace) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(workspace) else { return }
        UserDefaults.standard.set(data, forKey: userDefaultsWorkspaceKey)
    }

    private func courseNameConfirmationKey(for workspace: CourseWorkspace) -> String {
        "\(userDefaultsCourseNameConfirmedPrefix)\(workspace.id)"
    }

    private func loadCourseNameConfirmation(for workspace: CourseWorkspace) -> Bool {
        UserDefaults.standard.bool(forKey: courseNameConfirmationKey(for: workspace))
    }

    private func setCourseNameConfirmation(_ isConfirmed: Bool, for workspace: CourseWorkspace) {
        UserDefaults.standard.set(isConfirmed, forKey: courseNameConfirmationKey(for: workspace))
    }

    private func loadMaterialRecords(for workspace: CourseWorkspace) -> [CourseMaterialRecord] {
        if let persistedRecords = loadPersistedMaterialRecords(for: workspace) {
            return persistedRecords
        }

        return discoverCourseMaterialRecords(in: workspace.rootFolderURL)
    }

    private func loadPersistedMaterialRecords(for workspace: CourseWorkspace) -> [CourseMaterialRecord]? {
        let sourceMapURL = workspace.workspaceFolderURL.appendingPathComponent("source-map.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: sourceMapURL),
           let records = try? decoder.decode([CourseMaterialRecord].self, from: data) {
            return records
        }

        return nil
    }

    private func discoverCourseMaterialRecords(in folderURL: URL) -> [CourseMaterialRecord] {
        guard let fileEnumerator = fileManager.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var materialRecords: [CourseMaterialRecord] = []
        for case let fileURL as URL in fileEnumerator {
            if fileURL.lastPathComponent == ".clicky-course" {
                fileEnumerator.skipDescendants()
                continue
            }

            guard isSupportedCourseMaterial(fileURL) else { continue }
            let extractedText = extractCourseMaterialText(from: fileURL)
            let materialRecord = CourseMaterialRecord(
                id: stableWorkspaceIdentifier(for: fileURL),
                fileName: fileURL.lastPathComponent,
                filePath: fileURL.path,
                addedAt: Date(timeIntervalSince1970: 0),
                ingestionState: CourseWorkspaceIngestionState.derived(
                    textPreview: extractedText.textPreview,
                    sourceSnippets: extractedText.sourceSnippets,
                    pageCount: nil,
                    okfConceptPath: nil,
                    tags: nil
                ),
                textPreview: extractedText.textPreview,
                sourceSnippets: extractedText.sourceSnippets
            )
            materialRecords.append(
                materialRecordWithCurrentFileMetadata(
                    materialRecord,
                    rootFolderURL: folderURL
                )
            )
        }

        return materialRecords.sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
    }

    private func materialRecordWithCurrentFileMetadata(
        _ materialRecord: CourseMaterialRecord,
        rootFolderURL: URL
    ) -> CourseMaterialRecord {
        var refreshedRecord = materialRecord
        let fileURL = URL(fileURLWithPath: materialRecord.filePath)
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])

        refreshedRecord.relativePath = relativeCourseMaterialPath(for: fileURL, rootFolderURL: rootFolderURL)
        refreshedRecord.fileSizeBytes = resourceValues?.fileSize.map(Int64.init)
        refreshedRecord.contentHash = sha256HexDigest(for: fileURL)
        refreshedRecord.lastModifiedAt = resourceValues?.contentModificationDate
        refreshedRecord.pageCount = courseMaterialPageCount(for: fileURL)
        refreshedRecord.ingestionState = CourseWorkspaceIngestionState.derived(
            textPreview: refreshedRecord.textPreview,
            sourceSnippets: refreshedRecord.sourceSnippets,
            pageCount: refreshedRecord.pageCount,
            okfConceptPath: refreshedRecord.okfConceptPath,
            tags: refreshedRecord.tags
        )

        return refreshedRecord
    }

    private func relativeCourseMaterialPath(for fileURL: URL, rootFolderURL: URL) -> String {
        let rootPath = rootFolderURL.standardizedFileURL.path + "/"
        let filePath = fileURL.standardizedFileURL.path
        guard filePath.hasPrefix(rootPath) else { return fileURL.lastPathComponent }
        return String(filePath.dropFirst(rootPath.count))
    }

    private func courseMaterialPageCount(for fileURL: URL) -> Int? {
        guard fileURL.pathExtension.lowercased() == "pdf" else { return nil }
        return PDFDocument(url: fileURL)?.pageCount
    }

    private func rankedMaterialRecords(
        for transcript: String,
        activeScreenContext: CourseActiveScreenContext?,
        records: [CourseMaterialRecord]
    ) -> [CourseMaterialRecord] {
        let transcriptTokens = courseSearchTokens(in: transcript)

        guard !transcriptTokens.isEmpty || activeScreenContext != nil else {
            return records.sorted { $0.addedAt > $1.addedAt }
        }

        return records.sorted { leftRecord, rightRecord in
            let leftScore = scoreMaterialRecord(leftRecord, transcriptTokens: transcriptTokens)
                + activeDocumentMatchScore(leftRecord, activeScreenContext: activeScreenContext)
            let rightScore = scoreMaterialRecord(rightRecord, transcriptTokens: transcriptTokens)
                + activeDocumentMatchScore(rightRecord, activeScreenContext: activeScreenContext)

            if leftScore == rightScore {
                return leftRecord.addedAt > rightRecord.addedAt
            }

            return leftScore > rightScore
        }
    }

    private func courseSearchTokens(in text: String) -> Set<String> {
        Set(
            text
                .lowercased()
                .split { !$0.isLetter && !$0.isNumber }
                .map(String.init)
                .filter { $0.count > 2 && !courseSearchStopWords.contains($0) }
        )
    }

    private func scoreMaterialRecord(
        _ materialRecord: CourseMaterialRecord,
        transcriptTokens: Set<String>
    ) -> Int {
        let fileName = materialRecord.fileName.lowercased()
        let filePath = materialRecord.filePath.lowercased()
        let relativePath = materialRecord.relativePath?.lowercased() ?? ""
        let conceptPath = materialRecord.okfConceptPath?.lowercased() ?? ""
        let textPreview = materialRecord.textPreview?.lowercased() ?? ""
        let sourceSnippetText = materialRecord.sourceSnippets?
            .map { "\($0.locationLabel) \($0.text)" }
            .joined(separator: " ")
            .lowercased() ?? ""
        let tags = materialRecord.tags?.joined(separator: " ").lowercased() ?? ""

        return transcriptTokens.reduce(0) { score, token in
            var updatedScore = score
            if fileName.contains(token) {
                updatedScore += 3
            }
            if filePath.contains(token) {
                updatedScore += 1
            }
            if relativePath.contains(token) {
                updatedScore += 2
            }
            if conceptPath.contains(token) {
                updatedScore += 2
            }
            if tags.contains(token) {
                updatedScore += 2
            }
            if textPreview.contains(token) {
                updatedScore += 2
            }
            if sourceSnippetText.contains(token) {
                updatedScore += 3
            }
            return updatedScore
        }
    }

    private func activeDocumentMatchScore(
        _ materialRecord: CourseMaterialRecord,
        activeScreenContext: CourseActiveScreenContext?
    ) -> Int {
        guard let activeScreenContext else { return 0 }

        let recordKeys = documentIdentityKeys(from: materialRecord.fileName)
            .union(documentIdentityKeys(from: materialRecord.relativePath ?? ""))
        let hintTexts = ([activeScreenContext.windowTitle] + activeScreenContext.documentHints)
            .compactMap { $0 }

        guard !recordKeys.isEmpty, !hintTexts.isEmpty else { return 0 }

        var bestScore = 0
        for hintText in hintTexts {
            let hintKeys = documentIdentityKeys(from: hintText)
            for recordKey in recordKeys where recordKey.count >= 5 {
                for hintKey in hintKeys where hintKey.count >= 5 {
                    if recordKey == hintKey {
                        bestScore = max(bestScore, 90)
                    } else if recordKey.count >= 8,
                              hintKey.count >= 8,
                              (recordKey.contains(hintKey) || hintKey.contains(recordKey)) {
                        bestScore = max(bestScore, 55)
                    }
                }
            }
        }

        return bestScore
    }

    private func activePageHint(
        for materialRecord: CourseMaterialRecord,
        activeScreenContext: CourseActiveScreenContext?
    ) -> Int? {
        guard activeDocumentMatchScore(materialRecord, activeScreenContext: activeScreenContext) > 0 else {
            return nil
        }

        return activeScreenContext?.pageHint
    }

    private func currentCourseSourceLine(
        for materialRecord: CourseMaterialRecord?,
        activeScreenContext: CourseActiveScreenContext?
    ) -> String {
        guard let materialRecord,
              activeDocumentMatchScore(materialRecord, activeScreenContext: activeScreenContext) > 0 else {
            return "- No exact course file matched the active window yet."
        }

        let pageText = activeScreenContext?.pageHint.map { ", page/slide \($0)" } ?? ""
        return "- Likely current source: \(materialRecord.fileName)\(pageText)"
    }

    private func currentSourceConfidenceLine(
        matchedMaterialRecord: CourseMaterialRecord?,
        fallbackMaterialRecord: CourseMaterialRecord?,
        transcript: String,
        activeScreenContext: CourseActiveScreenContext?
    ) -> String {
        if let matchedMaterialRecord {
            let pageText = activeScreenContext?.pageHint.map { ", page/slide \($0)" } ?? ""
            return "- Current-source confidence: active window matched \(matchedMaterialRecord.fileName)\(pageText)."
        }

        let vagueScreenQuestion = isVagueCurrentScreenQuestion(transcript)
        let screenHintText = activeScreenContext.flatMap { context -> String? in
            let hint = [
                context.applicationName,
                context.windowTitle,
                context.documentHints.first
            ]
                .compactMap { $0 }
                .first { !$0.isEmpty }
            return hint.map { " Screen hint: \(limitedPromptLine($0, maxCharacters: 120))." }
        } ?? ""

        if vagueScreenQuestion {
            if let fallbackMaterialRecord {
                return "- Current-source confidence: clarification needed. The student asked about \"this/here,\" but no active course file matched.\(screenHintText) Ask one short question to anchor the lecture/page, and use \(fallbackMaterialRecord.fileName) only as a tentative candidate if it helps."
            }

            return "- Current-source confidence: clarification needed. The student asked about \"this/here,\" but no active course file matched and no course sources are indexed yet.\(screenHintText) Ask them to open or drop the course material."
        }

        if let fallbackMaterialRecord {
            return "- Current-source confidence: no exact active-window match. Use \(fallbackMaterialRecord.fileName) as background context only, not as the current page."
        }

        return "- Current-source confidence: no indexed course source yet."
    }

    private func courseLearningIntent(
        for transcript: String,
        currentMaterialRecord: CourseMaterialRecord?,
        selectedMaterialRecords: [CourseMaterialRecord]
    ) -> CourseLearningIntent {
        let normalizedTranscript = transcript.lowercased()
        let hasVisibleCourseSource = currentMaterialRecord != nil
        let hasLectureLikeSource = selectedMaterialRecords.prefix(3).contains { isLectureLikeSource($0) }
        let vagueScreenQuestion = isVagueCurrentScreenQuestion(transcript)

        if containsAnyLearningPhrase(
            ["quiz me", "test me", "practice problem", "practice questions", "ask me questions", "check my understanding"],
            in: normalizedTranscript
        ) {
            return CourseLearningIntent(
                title: "practice check",
                promptGuidance: "Ask one compact course-grounded question or give one worked micro-example, then explain the key idea after the student answers or if the prompt asks for an answer."
            )
        }

        if containsAnyLearningPhrase(
            ["exam", "midterm", "final", "study guide", "study for", "prepare for", "due", "assignment", "homework"],
            in: normalizedTranscript
        ) {
            return CourseLearningIntent(
                title: "exam or coursework prep",
                promptGuidance: "Prioritize what the student needs soon, teach the underlying concepts, and avoid directly completing graded work."
            )
        }

        if containsAnyLearningPhrase(
            ["draw", "whiteboard", "highlight", "diagram", "visual", "show me visually", "map this", "flow"],
            in: normalizedTranscript
        ) {
            return CourseLearningIntent(
                title: "visual explanation",
                promptGuidance: "Use one small highlight, drawing, or whiteboard tag if it would make the concept easier to see; keep the spoken answer short."
            )
        }

        if containsAnyLearningPhrase(
            ["connect", "why does this matter", "why is this important", "earlier lecture", "previous lecture", "build on", "related to", "prerequisite"],
            in: normalizedTranscript
        ) {
            return CourseLearningIntent(
                title: "connect concepts",
                promptGuidance: "Explain the current idea through one useful link to an earlier lecture, reading, saved note, or prerequisite source when the prompt provides evidence."
            )
        }

        if isMechanismExplanationQuestion(normalizedTranscript) {
            return CourseLearningIntent(
                title: "mechanism explanation",
                promptGuidance: "Use the visible slide/page/document only to identify the topic, then teach the mechanism: name the concept, explain what causes what, and connect one visible/source detail back to that explanation. Do not merely summarize what is on screen."
            )
        }

        if hasVisibleCourseSource || vagueScreenQuestion || containsAnyLearningPhrase(
            ["this slide", "this page", "what am i looking at", "walk me through"],
            in: normalizedTranscript
        ) {
            let guidance = hasVisibleCourseSource
                ? "Treat the visible slide/page/document as the anchor: name the concept, explain the main move, then mention one course connection only if it helps."
                : "No exact active course source matched the screen yet. Ask one short clarification to anchor the lecture, page, or file before explaining; if a candidate source looks useful, name it as tentative rather than current."
            return CourseLearningIntent(
                title: "live lecture copilot",
                promptGuidance: guidance
            )
        }

        if hasLectureLikeSource {
            return CourseLearningIntent(
                title: "course tutor",
                promptGuidance: "Use the most relevant lecture, reading, or note as course background, but do not call it the current screen unless the active-window hints match it."
            )
        }

        return CourseLearningIntent(
            title: "course tutor",
            promptGuidance: "Answer from the course workspace first, then use general knowledge only to fill gaps without inventing citations."
        )
    }

    private func isMechanismExplanationQuestion(_ normalizedTranscript: String) -> Bool {
        containsAnyLearningPhrase(
            [
                "how does this work",
                "how does it work",
                "how does that work",
                "how this works",
                "how it works",
                "how that works",
                "why does this happen",
                "why does that happen",
                "why is this happening",
                "what is this doing",
                "what does this do",
                "what's the intuition",
                "what is the intuition",
                "explain the intuition",
                "explain how this works",
                "explain how it works",
                "explain how that works"
            ],
            in: normalizedTranscript
        )
    }

    private func referenceCardPromptLine(_ sourceCard: CourseSourceCard?) -> String {
        guard let sourceCard else {
            return "- No reference card is visible; do not say a source card is being shown."
        }

        let locationText = sourceCard.locationText.map { ", \($0)" } ?? ""
        let sourceKindText = sourceCard.eyebrow.trimmingCharacters(in: .whitespacesAndNewlines)
        let confidenceText = sourceCard.confidenceText.map { "\n   Confidence: \($0)" } ?? ""
        let reasonText = sourceCard.relevanceReason.map { "\n   Why shown: \($0)" } ?? ""
        let quoteText = sourceCard.quotedPhrase.map { "\n   Matched phrase: \($0)" } ?? ""
        let previewText = sourceCard.previewText.map { "\n   Preview: \(limitedPromptLine($0, maxCharacters: 360))" } ?? ""
        let supportingText: String
        if let supportingSource = sourceCard.supportingSource {
            let supportingLocation = supportingSource.locationText.map { ", \($0)" } ?? ""
            supportingText = "\n   Connects to: \(supportingSource.title)\(supportingLocation)"
        } else {
            supportingText = ""
        }

        return "- Visible reference card: \(sourceKindText) · \(sourceCard.title)\(locationText)\n   Context: \(sourceCard.subtitle)\(confidenceText)\(reasonText)\(quoteText)\(supportingText)\(previewText)"
    }

    private func shouldPreferContinuitySession(
        _ session: ContinuityWorksheetSession,
        transcript: String,
        activeScreenContext: CourseActiveScreenContext?
    ) -> Bool {
        let normalizedTranscript = transcript.lowercased()
        if containsAnyLearningPhrase(
            ["stuck", "my work", "worksheet", "homework", "assignment", "problem", "what am i doing wrong", "check this", "here"],
            in: normalizedTranscript
        ) {
            return true
        }

        let screenText = [
            activeScreenContext?.windowTitle,
            activeScreenContext?.documentHints.joined(separator: " ")
        ]
            .compactMap { $0 }
            .joined(separator: " ")
        let screenKeys = documentIdentityKeys(from: screenText)
        let fileKeys = documentIdentityKeys(from: session.fileDisplayName)
        return !screenKeys.isDisjoint(with: fileKeys)
    }

    private func continuitySourceCard(for session: ContinuityWorksheetSession) -> CourseSourceCard {
        let canvasText = session.canvasAssignmentTitle.map { title in
            if let canvasDueText = session.canvasDueText {
                return "Canvas: \(title) · \(canvasDueText)"
            }
            return "Canvas: \(title)"
        }
        let safetyText = session.safetyMode == .courseworkHinting
            ? "Hint-first mode"
            : "Latest work"
        let subtitle = [safetyText, canvasText]
            .compactMap { $0 }
            .joined(separator: " · ")
        let locationText = session.activePageIndex.map { "page \($0 + 1)" }
            ?? (session.isImageWork ? "image" : nil)
        let regionText = session.latestMarkupRegion.map { region in
            "Likely marked region: x \(Int((region.origin.x * 100).rounded()))%, y \(Int((region.origin.y * 100).rounded()))%, width \(Int((region.width * 100).rounded()))%, height \(Int((region.height * 100).rounded()))%."
        }
        let previewParts = [
            session.handwritingPreviewText ?? "Latest file update detected.",
            regionText,
            session.printedPromptText.map {
                "\(session.isImageWork ? "Image info" : "Page text"): \(limitedPromptLine($0, maxCharacters: 220))"
            },
            session.safetyMode.sourceCardTutorModeText,
            "Use this as the student's current work surface, while staying honest about extraction confidence."
        ].compactMap { $0 }
        let previewText = previewParts.joined(separator: "\n")

        return CourseSourceCard(
            id: session.id,
            eyebrow: "Current Work",
            title: session.fileDisplayName,
            subtitle: subtitle,
            relevanceReason: session.canvasAssignmentTitle.map { "Looks related to \($0)." } ?? "Latest worksheet or marked-up course file.",
            quotedPhrase: nil,
            filePath: session.sourceFileURL.path,
            thumbnailPath: session.previewThumbnailPath,
            previewHighlightRegion: session.latestMarkupRegion,
            previewText: previewText,
            locationText: locationText,
            confidenceText: continuityConfidenceText(for: session),
            canvasContextText: canvasText,
            tutorModeText: session.safetyMode.sourceCardTutorModeText,
            supportingSource: nil
        )
    }

    private func continuityConfidenceText(for session: ContinuityWorksheetSession) -> String {
        if session.isImageWork {
            return "Image update"
        }

        if session.handwritingPreviewText?.localizedCaseInsensitiveContains("PDF markup annotation") == true {
            return "Markup detected"
        }

        if session.handwritingPreviewText != nil {
            return "Writing detected"
        }

        if session.latestMarkupRegion != nil {
            return "Changed region"
        }

        if session.activePageIndex != nil {
            return "Page detected"
        }

        return "Latest update"
    }

    private func currentContinuityRelatedSource() -> CourseSupportingSource? {
        guard let workspace = activeWorkspace,
              let continuitySession else {
            return nil
        }

        return resolvedContinuityRelatedSource(
            for: continuitySession,
            workspace: workspace,
            materialRecords: loadMaterialRecords(for: workspace),
            transcriptTokens: continuitySearchTokens(for: continuitySession),
            activeScreenContext: nil
        )
    }

    private func resolvedContinuityRelatedSource(
        for session: ContinuityWorksheetSession,
        workspace: CourseWorkspace,
        materialRecords: [CourseMaterialRecord],
        transcriptTokens: Set<String>,
        activeScreenContext: CourseActiveScreenContext?
    ) -> CourseSupportingSource? {
        let currentWorkPath = session.sourceFileURL.standardizedFileURL.path
        let candidateRecords = materialRecords.filter { materialRecord in
            materialRecord.tags?.contains("unsupported") != true
                && URL(fileURLWithPath: materialRecord.filePath).standardizedFileURL.path != currentWorkPath
        }

        let sourceCardCandidates = sourceCardCandidatesIfRelevant(
            workspace: workspace,
            materialRecords: candidateRecords,
            transcriptTokens: transcriptTokens,
            activeScreenContext: activeScreenContext
        )

        if let persistedRelatedRecord = session.relatedSourceIDs.compactMap({ relatedID in
            candidateRecords.first { $0.id == relatedID }
        }).first {
            return CourseSupportingSource(
                title: persistedRelatedRecord.fileName,
                subtitle: "Related course source",
                filePath: persistedRelatedRecord.filePath,
                locationText: persistedRelatedRecord.sourceSnippets?.first?.locationLabel,
                previewText: persistedRelatedRecord.sourceSnippets?.first?.text ?? persistedRelatedRecord.textPreview
            )
        }

        if let source = supportingSource(from: sourceCardCandidates, excludingPrimaryID: nil),
           source.filePath.map({ URL(fileURLWithPath: $0).standardizedFileURL.path != currentWorkPath }) ?? true {
            return source
        }

        guard let fallbackRecord = candidateRecords
            .sorted(by: { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending })
            .first else {
            return nil
        }

        return CourseSupportingSource(
            title: fallbackRecord.fileName,
            subtitle: "Related course source",
            filePath: fallbackRecord.filePath,
            locationText: fallbackRecord.sourceSnippets?.first?.locationLabel,
            previewText: fallbackRecord.sourceSnippets?.first?.text ?? fallbackRecord.textPreview
        )
    }

    private func continuitySearchTokens(for session: ContinuityWorksheetSession) -> Set<String> {
        courseSearchTokens(in: [
            session.fileDisplayName,
            session.canvasAssignmentTitle,
            session.printedPromptText,
            session.handwritingPreviewText,
            session.mathOCRText
        ]
            .compactMap { $0 }
            .joined(separator: " "))
    }

    private func isLectureLikeSource(_ materialRecord: CourseMaterialRecord) -> Bool {
        let text = "\(materialRecord.fileName) \(materialRecord.relativePath ?? "") \((materialRecord.tags ?? []).joined(separator: " "))"
            .lowercased()
        return containsAnyLearningPhrase(
            ["lecture", "slides", "slide", "reading", "chapter", "week", "class", "session", "note"],
            in: text
        )
    }

    private func isVagueCurrentScreenQuestion(_ text: String) -> Bool {
        containsAnyLearningPhrase(
            [
                "what is going on",
                "what's going on",
                "explain this",
                "explain what i am seeing",
                "what am i looking at",
                "what is this",
                "this slide",
                "this page",
                "walk me through this",
                "why does this matter"
            ],
            in: text.lowercased()
        )
    }

    private func containsAnyLearningPhrase(_ phrases: [String], in text: String) -> Bool {
        phrases.contains { text.contains($0) }
    }

    private func limitedPromptLine(_ text: String, maxCharacters: Int) -> String {
        let normalizedText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedText.count > maxCharacters else { return normalizedText }
        let endIndex = normalizedText.index(normalizedText.startIndex, offsetBy: maxCharacters)
        return String(normalizedText[..<endIndex]) + "..."
    }

    private func documentIdentityKeys(from text: String) -> Set<String> {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return [] }

        var candidates = Set<String>()
        let lastPathComponent = URL(fileURLWithPath: trimmedText).lastPathComponent
        let stem = URL(fileURLWithPath: lastPathComponent)
            .deletingPathExtension()
            .lastPathComponent

        candidates.insert(trimmedText)
        candidates.insert(lastPathComponent)
        candidates.insert(stem)

        for separator in [" - ", " -- ", " | ", ": "] {
            trimmedText
                .components(separatedBy: separator)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { $0.count >= 5 }
                .forEach { fragment in
                    candidates.insert(fragment)
                    candidates.insert(URL(fileURLWithPath: fragment).deletingPathExtension().lastPathComponent)
                }
        }

        return Set(
            candidates
                .map(normalizedDocumentIdentityKey)
                .filter { $0.count >= 5 }
        )
    }

    private func normalizedDocumentIdentityKey(_ text: String) -> String {
        let lowercasedText = text.lowercased()
        var normalizedText = ""
        var digitBuffer = ""

        func flushDigitBuffer() {
            guard !digitBuffer.isEmpty else { return }
            if let number = Int(digitBuffer) {
                normalizedText += String(number)
            } else {
                normalizedText += digitBuffer
            }
            digitBuffer = ""
        }

        for unicodeScalar in lowercasedText.unicodeScalars {
            if CharacterSet.decimalDigits.contains(unicodeScalar) {
                digitBuffer.unicodeScalars.append(unicodeScalar)
                continue
            }

            flushDigitBuffer()

            if CharacterSet.letters.contains(unicodeScalar) {
                normalizedText.unicodeScalars.append(unicodeScalar)
            }
        }

        flushDigitBuffer()
        return normalizedText
    }

    private func bestSourceSnippet(
        for materialRecord: CourseMaterialRecord,
        transcriptTokens: Set<String>,
        activePageHint: Int? = nil
    ) -> CourseSourceSnippet? {
        guard let sourceSnippets = materialRecord.sourceSnippets,
              !sourceSnippets.isEmpty else {
            return nil
        }

        if let activePageHint,
           let activePageSnippet = sourceSnippets.first(where: { $0.pageNumber == activePageHint }) {
            return activePageSnippet
        }

        guard !transcriptTokens.isEmpty else { return nil }

        let rankedSnippets = sourceSnippets.sorted { leftSnippet, rightSnippet in
            let leftScore = scoreSourceSnippet(leftSnippet, transcriptTokens: transcriptTokens)
            let rightScore = scoreSourceSnippet(rightSnippet, transcriptTokens: transcriptTokens)

            if leftScore == rightScore {
                return (leftSnippet.pageNumber ?? 0) < (rightSnippet.pageNumber ?? 0)
            }

            return leftScore > rightScore
        }

        guard let bestSnippet = rankedSnippets.first else { return nil }
        let bestScore = scoreSourceSnippet(bestSnippet, transcriptTokens: transcriptTokens)
        return bestScore > 0 ? bestSnippet : nil
    }

    private func scoreSourceSnippet(
        _ sourceSnippet: CourseSourceSnippet,
        transcriptTokens: Set<String>
    ) -> Int {
        let searchableText = "\(sourceSnippet.locationLabel) \(sourceSnippet.text)".lowercased()
        return transcriptTokens.reduce(0) { score, token in
            searchableText.contains(token) ? score + 1 : score
        }
    }

    private func sourceCardCandidatesIfRelevant(
        workspace: CourseWorkspace,
        materialRecords: [CourseMaterialRecord],
        transcriptTokens: Set<String>,
        activeScreenContext: CourseActiveScreenContext?
    ) -> [CourseSourceCardCandidate] {
        let candidates = materialRecords.compactMap { materialRecord in
            makeSourceCardCandidateIfRelevant(
                workspace: workspace,
                materialRecord: materialRecord,
                transcriptTokens: transcriptTokens,
                activeScreenContext: activeScreenContext
            )
        }

        return candidates.sorted { leftCandidate, rightCandidate in
            if leftCandidate.score == rightCandidate.score {
                return leftCandidate.addedAt > rightCandidate.addedAt
            }

            return leftCandidate.score > rightCandidate.score
        }
    }

    private func supportingSource(
        from candidates: [CourseSourceCardCandidate],
        excludingPrimaryID primaryID: String?
    ) -> CourseSupportingSource? {
        guard let supportingCandidate = candidates.first(where: { candidate in
            candidate.sourceCard.id != primaryID
                && candidate.sourceCard.eyebrow != "Saved Reference"
        }) else {
            return nil
        }

        let sourceCard = supportingCandidate.sourceCard
        return CourseSupportingSource(
            title: sourceCard.title,
            subtitle: sourceCard.subtitle,
            filePath: sourceCard.filePath,
            locationText: sourceCard.locationText,
            previewText: sourceCard.previewText
        )
    }

    private func recalledStudentNoteSupportingSource(for recalledStudentNoteCard: CourseSourceCard?) -> CourseSupportingSource? {
        guard let recalledStudentNoteCard else { return nil }

        return CourseSupportingSource(
            title: recalledStudentNoteCard.title,
            subtitle: recalledStudentNoteCard.subtitle,
            filePath: recalledStudentNoteCard.filePath,
            locationText: recalledStudentNoteCard.locationText,
            previewText: recalledStudentNoteCard.previewText
        )
    }

    private func supportingCourseConnectionSource(
        primaryMaterialRecord: CourseMaterialRecord?,
        materialRecords: [CourseMaterialRecord],
        transcriptTokens: Set<String>,
        learningIntent: CourseLearningIntent
    ) -> CourseSupportingSource? {
        guard learningIntent.title == "connect concepts",
              let primaryMaterialRecord else {
            return nil
        }

        let primaryLectureNumber = lectureNumber(from: primaryMaterialRecord)
        let primaryTokens = courseConnectionTokens(for: primaryMaterialRecord)
        let promptTokens = transcriptTokens.filter { $0.count >= 4 }
        let rankedConnections = materialRecords.compactMap { candidateRecord -> (
            record: CourseMaterialRecord,
            sourceSnippet: CourseSourceSnippet?,
            score: Int,
            matchedTokens: Set<String>
        )? in
            guard candidateRecord.id != primaryMaterialRecord.id,
                  candidateRecord.tags?.contains("unsupported") != true else {
                return nil
            }

            let candidateTokens = courseConnectionTokens(for: candidateRecord)
            let sharedTokens = primaryTokens.intersection(candidateTokens)
            let promptedTokens = Set(promptTokens).intersection(candidateTokens)
            let candidateLectureNumber = lectureNumber(from: candidateRecord)
            let isEarlierLecture = primaryLectureNumber.flatMap { primaryNumber in
                candidateLectureNumber.map { $0 < primaryNumber }
            } ?? false
            let hasSearchablePreview = candidateRecord.sourceSnippets?.isEmpty == false
                || candidateRecord.textPreview?.isEmpty == false
            var score = 0

            score += sharedTokens.count * 8
            score += promptedTokens.count * 10
            if isEarlierLecture, let primaryLectureNumber, let candidateLectureNumber {
                let lectureDistance = min(max(primaryLectureNumber - candidateLectureNumber, 1), 12)
                score += 26
                score += max(0, 13 - lectureDistance)
            }
            if isLectureLikeSource(candidateRecord) {
                score += 5
            }
            if hasSearchablePreview {
                score += 4
            }

            let matchedTokens = sharedTokens.union(promptedTokens)
            let hasStrongConnection = score >= 18 && (!matchedTokens.isEmpty || isEarlierLecture)
            guard hasStrongConnection else { return nil }

            let sourceSnippet = bestSourceSnippet(
                for: candidateRecord,
                transcriptTokens: matchedTokens.union(promptTokens)
            ) ?? candidateRecord.sourceSnippets?.first

            return (
                record: candidateRecord,
                sourceSnippet: sourceSnippet,
                score: score,
                matchedTokens: matchedTokens
            )
        }
            .sorted { leftConnection, rightConnection in
                if leftConnection.score == rightConnection.score {
                    let leftLectureNumber = lectureNumber(from: leftConnection.record) ?? Int.min
                    let rightLectureNumber = lectureNumber(from: rightConnection.record) ?? Int.min
                    if leftLectureNumber == rightLectureNumber {
                        return leftConnection.record.addedAt > rightConnection.record.addedAt
                    }
                    return leftLectureNumber > rightLectureNumber
                }

                return leftConnection.score > rightConnection.score
            }

        guard let bestConnection = rankedConnections.first else { return nil }

        return CourseSupportingSource(
            title: sourceCardTitle(
                materialRecord: bestConnection.record,
                sourceSnippet: bestConnection.sourceSnippet
            ),
            subtitle: supportingCourseConnectionSubtitle(
                primaryMaterialRecord: primaryMaterialRecord,
                supportingRecord: bestConnection.record,
                matchedTokens: bestConnection.matchedTokens
            ),
            filePath: bestConnection.record.filePath,
            locationText: bestConnection.sourceSnippet?.locationLabel,
            previewText: bestConnection.sourceSnippet?.text ?? bestConnection.record.textPreview
        )
    }

    private func supportingCourseSourceLine(_ supportingSource: CourseSupportingSource?) -> String {
        guard let supportingSource else {
            return "- No separate supporting course source found yet."
        }

        let locationText = supportingSource.locationText.map { ", \($0)" } ?? ""
        let previewText = supportingSource.previewText.map { "\n   Preview: \($0)" } ?? ""
        return "- Possible supporting source: \(supportingSource.title)\(locationText)\n   Why it may help: \(supportingSource.subtitle)\(previewText)"
    }

    private func supportingCourseConnectionSubtitle(
        primaryMaterialRecord: CourseMaterialRecord,
        supportingRecord: CourseMaterialRecord,
        matchedTokens: Set<String>
    ) -> String {
        let primaryLectureNumber = lectureNumber(from: primaryMaterialRecord)
        let supportingLectureNumber = lectureNumber(from: supportingRecord)
        let matchedConceptText = matchedTokens
            .sorted()
            .prefix(3)
            .joined(separator: ", ")

        if let primaryLectureNumber,
           let supportingLectureNumber,
           supportingLectureNumber < primaryLectureNumber,
           !matchedConceptText.isEmpty {
            return "Earlier lecture with overlapping course terms: \(matchedConceptText)."
        }

        if let primaryLectureNumber,
           let supportingLectureNumber,
           supportingLectureNumber < primaryLectureNumber {
            return "Earlier lecture that may help explain Lecture \(primaryLectureNumber)."
        }

        if !matchedConceptText.isEmpty {
            return "Related course source with overlapping terms: \(matchedConceptText)."
        }

        return "Related course source that may help connect this idea."
    }

    private func courseConnectionTokens(for materialRecord: CourseMaterialRecord) -> Set<String> {
        let sourceSnippetText = materialRecord.sourceSnippets?
            .prefix(8)
            .map { "\($0.locationLabel) \($0.text)" }
            .joined(separator: " ") ?? ""
        let searchText = [
            materialRecord.fileName,
            materialRecord.relativePath,
            materialRecord.okfConceptPath,
            materialRecord.textPreview,
            sourceSnippetText,
            materialRecord.tags?.joined(separator: " ")
        ]
            .compactMap { $0 }
            .joined(separator: " ")

        return courseConnectionTokens(in: searchText)
    }

    private func courseConnectionTokens(in text: String) -> Set<String> {
        Set(
            text
                .lowercased()
                .split { !$0.isLetter && !$0.isNumber }
                .map(String.init)
                .filter { token in
                    token.count >= 4
                        && !courseSearchStopWords.contains(token)
                        && token != "preview"
                        && token != "ready"
                        && token != "searchable"
                }
        )
    }

    private func lectureNumber(from materialRecord: CourseMaterialRecord) -> Int? {
        let searchText = [
            materialRecord.fileName,
            materialRecord.relativePath,
            materialRecord.okfConceptPath,
            materialRecord.tags?.joined(separator: " ")
        ]
            .compactMap { $0 }
            .joined(separator: " ")

        let patterns = [
            #"(?i)\b(?:lecture|lec|week|session|class|chapter)[\s._-]*(\d{1,3})\b"#,
            #"(?i)\b[wl](\d{1,3})\b"#
        ]

        for pattern in patterns {
            if let lectureNumber = firstCapturedInteger(in: searchText, pattern: pattern) {
                return lectureNumber
            }
        }

        return nil
    }

    private func firstCapturedInteger(in text: String, pattern: String) -> Int? {
        guard let regularExpression = try? NSRegularExpression(pattern: pattern) else {
            return nil
        }

        let searchRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regularExpression.firstMatch(in: text, range: searchRange),
              match.numberOfRanges > 1,
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }

        return Int(text[captureRange])
    }

    private func makeSourceCardCandidateIfRelevant(
        workspace: CourseWorkspace,
        materialRecord: CourseMaterialRecord,
        transcriptTokens: Set<String>,
        activeScreenContext: CourseActiveScreenContext?
    ) -> CourseSourceCardCandidate? {
        let isUnsupportedReference = materialRecord.tags?.contains("unsupported") == true

        let relevanceScore = scoreMaterialRecord(materialRecord, transcriptTokens: transcriptTokens)
        let activeDocumentScore = activeDocumentMatchScore(
            materialRecord,
            activeScreenContext: activeScreenContext
        )
        let activePageHint = activePageHint(
            for: materialRecord,
            activeScreenContext: activeScreenContext
        )
        let sourceSnippet = bestSourceSnippet(
            for: materialRecord,
            transcriptTokens: transcriptTokens,
            activePageHint: activePageHint
        )
        let snippetScore = sourceSnippet.map {
            scoreSourceSnippet($0, transcriptTokens: transcriptTokens)
        } ?? 0

        let isActivePageMatch = activePageHint != nil && sourceSnippet?.pageNumber == activePageHint
        let strongFileMatch = relevanceScore >= 4
        let canShowReadableSource = sourceSnippet != nil || snippetScore > 0 || activeDocumentScore > 0 || strongFileMatch
        let canShowSavedReference = isUnsupportedReference && (activeDocumentScore > 0 || strongFileMatch)
        guard canShowSavedReference || (!isUnsupportedReference && canShowReadableSource) else { return nil }

        let candidateScore = sourceCardCandidateScore(
            relevanceScore: relevanceScore,
            activeDocumentScore: activeDocumentScore,
            snippetScore: snippetScore,
            isActivePageMatch: isActivePageMatch,
            isUnsupportedReference: isUnsupportedReference
        )

        let isVisibleCourseSource = activeDocumentScore > 0
        let confidenceText: String
        if isUnsupportedReference {
            confidenceText = activeDocumentScore > 0 ? "Open reference" : "Saved reference"
        } else if let activePageHint,
                  isActivePageMatch {
            confidenceText = "Visible page \(activePageHint)"
        } else if isVisibleCourseSource, let activePageHint {
            confidenceText = "Visible page \(activePageHint)"
        } else if isVisibleCourseSource {
            confidenceText = "Visible file"
        } else if snippetScore > 0, let sourceSnippet {
            confidenceText = "\(sourceSnippet.locationLabel) match"
        } else if materialRecord.relativePath != nil {
            confidenceText = "Course file match"
        } else {
            confidenceText = "Source match"
        }

        let recordMemorySummary = courseMemoryReader.sourceCardSummary(
            for: materialRecord,
            workspace: workspace
        )

        let sourceCard = CourseSourceCard(
            id: materialRecord.id,
            eyebrow: sourceCardEyebrow(
                isUnsupportedReference: isUnsupportedReference,
                isVisibleCourseSource: isVisibleCourseSource
            ),
            title: sourceCardTitle(
                materialRecord: materialRecord,
                sourceSnippet: sourceSnippet
            ),
            subtitle: sourceCardSubtitle(
                workspace: workspace,
                materialRecord: materialRecord,
                memorySummary: recordMemorySummary,
                sourceSnippet: sourceSnippet,
                activePageHint: activePageHint
            ),
            relevanceReason: sourceCardRelevanceReason(
                materialRecord: materialRecord,
                sourceSnippet: sourceSnippet,
                activePageHint: activePageHint,
                activeDocumentScore: activeDocumentScore,
                isUnsupportedReference: isUnsupportedReference
            ),
            quotedPhrase: sourceCardQuotedPhrase(
                materialRecord: materialRecord,
                sourceSnippet: sourceSnippet,
                transcriptTokens: transcriptTokens,
                isUnsupportedReference: isUnsupportedReference
            ),
            filePath: materialRecord.filePath,
            thumbnailPath: sourceCardThumbnailPath(
                workspace: workspace,
                materialRecord: materialRecord,
                sourceSnippet: sourceSnippet,
                activePageHint: activePageHint
            ),
            previewHighlightRegion: nil,
            previewText: sourceCardPreviewText(
                materialRecord: materialRecord,
                sourceSnippet: sourceSnippet,
                memorySummary: recordMemorySummary,
                isUnsupportedReference: isUnsupportedReference
            ),
            locationText: sourceSnippet?.locationLabel ?? activePageHint.map { "Page/slide \($0)" },
            confidenceText: confidenceText,
            supportingSource: nil
        )

        return CourseSourceCardCandidate(
            sourceCard: sourceCard,
            score: candidateScore,
            addedAt: materialRecord.addedAt
        )
    }

    private func sourceCardCandidateScore(
        relevanceScore: Int,
        activeDocumentScore: Int,
        snippetScore: Int,
        isActivePageMatch: Bool,
        isUnsupportedReference: Bool
    ) -> Int {
        var score = min(relevanceScore, 30)
        score += activeDocumentScore
        score += snippetScore * 12

        if isActivePageMatch {
            score += 80
        }
        if isUnsupportedReference {
            score -= 18
        }

        return score
    }

    private func sourceCardEyebrow(isUnsupportedReference: Bool, isVisibleCourseSource: Bool) -> String {
        if isUnsupportedReference {
            return "Saved Reference"
        }

        if isVisibleCourseSource {
            return "Visible Source"
        }

        return "Relevant Source"
    }

    private func sourceCardTitle(
        materialRecord: CourseMaterialRecord,
        sourceSnippet: CourseSourceSnippet?
    ) -> String {
        let sourceName = URL(fileURLWithPath: materialRecord.fileName)
            .deletingPathExtension()
            .lastPathComponent
        guard let sourceSnippet else { return materialRecord.fileName }
        return "\(sourceName), \(sourceSnippet.locationLabel)"
    }

    private func sourceCardSubtitle(
        workspace: CourseWorkspace,
        materialRecord: CourseMaterialRecord,
        memorySummary: String?,
        sourceSnippet: CourseSourceSnippet?,
        activePageHint: Int?
    ) -> String {
        if let sourceSnippet {
            return limitedSourceCardText(firstSentenceForSourceCard(in: sourceSnippet.text))
        }

        if materialRecord.tags?.contains("unsupported") == true {
            return "Saved with this course. Open it to view the original file."
        }

        if let activePageHint {
            return "Visible page/slide \(activePageHint) in \(workspace.displayName)"
        }

        if let memorySummary, !memorySummary.isEmpty {
            return limitedSourceCardText(memorySummary)
        }

        if let pageCount = materialRecord.pageCount {
            return "\(workspace.displayName) · \(pageCount) pages"
        }

        return materialRecord.okfConceptPath == nil ? workspace.displayName : "\(workspace.displayName) · Course memory"
    }

    private func sourceCardRelevanceReason(
        materialRecord: CourseMaterialRecord,
        sourceSnippet: CourseSourceSnippet?,
        activePageHint: Int?,
        activeDocumentScore: Int,
        isUnsupportedReference: Bool
    ) -> String? {
        if isUnsupportedReference {
            return activeDocumentScore > 0
                ? "This saved reference appears to be the file currently open on your screen."
                : "This file is saved beside the course, but Clicky cannot search inside this format yet."
        }

        if let sourceSnippet, let activePageHint, sourceSnippet.pageNumber == activePageHint {
            return "This matches the visible page or slide and includes searchable course text."
        }

        if sourceSnippet != nil {
            return "This snippet matched the question and gives Clicky a grounded passage to explain from."
        }

        if activeDocumentScore > 0 {
            return "The open app or document title points to this course file."
        }

        if materialRecord.okfConceptPath != nil {
            return "This source has course-memory notes Clicky can use for the explanation."
        }

        return nil
    }

    private func sourceCardQuotedPhrase(
        materialRecord: CourseMaterialRecord,
        sourceSnippet: CourseSourceSnippet?,
        transcriptTokens: Set<String>,
        isUnsupportedReference: Bool
    ) -> String? {
        guard !isUnsupportedReference else { return nil }

        let candidateText = sourceSnippet?.text ?? materialRecord.textPreview
        guard let candidateText else { return nil }

        let normalizedText = candidateText
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedText.count >= 18 else { return nil }

        let sentenceSeparators = CharacterSet(charactersIn: ".!?")
        let candidateSentences = normalizedText
            .components(separatedBy: sentenceSeparators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 18 }

        let matchedSentence = candidateSentences.first { sentence in
            let lowercasedSentence = sentence.lowercased()
            return transcriptTokens.contains { token in
                token.count >= 4 && lowercasedSentence.contains(token)
            }
        }

        return limitedSourceCardQuote(matchedSentence ?? candidateSentences.first ?? normalizedText)
    }

    private func limitedSourceCardQuote(_ text: String) -> String {
        let normalizedText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedText.count > 120 else { return normalizedText }

        let endIndex = normalizedText.index(normalizedText.startIndex, offsetBy: 120)
        return String(normalizedText[..<endIndex]) + "..."
    }

    private func sourceCardPreviewText(
        materialRecord: CourseMaterialRecord,
        sourceSnippet: CourseSourceSnippet?,
        memorySummary: String?,
        isUnsupportedReference: Bool
    ) -> String? {
        if isUnsupportedReference {
            return "Clicky saved this file beside the course, but cannot search inside this format yet. Open the source to view it directly."
        }

        return sourceSnippet?.text ?? materialRecord.textPreview ?? memorySummary
    }

    private func sourceCardThumbnailPath(
        workspace: CourseWorkspace,
        materialRecord: CourseMaterialRecord,
        sourceSnippet: CourseSourceSnippet?,
        activePageHint: Int?
    ) -> String? {
        guard URL(fileURLWithPath: materialRecord.filePath).pathExtension.lowercased() == "pdf" else {
            return nil
        }
        guard let pageNumber = sourceCardThumbnailPageNumber(
            materialRecord: materialRecord,
            sourceSnippet: sourceSnippet,
            activePageHint: activePageHint
        ) else {
            return nil
        }

        let thumbnailsFolderURL = workspace.workspaceFolderURL
            .appendingPathComponent("thumbnails", isDirectory: true)
        let thumbnailURL = thumbnailsFolderURL
            .appendingPathComponent(sourceCardThumbnailFileName(materialRecordID: materialRecord.id, pageNumber: pageNumber))

        if fileManager.fileExists(atPath: thumbnailURL.path) {
            return thumbnailURL.path
        }

        do {
            try fileManager.createDirectory(at: thumbnailsFolderURL, withIntermediateDirectories: true)
            guard let pngData = renderPDFThumbnailData(
                fileURL: URL(fileURLWithPath: materialRecord.filePath),
                pageNumber: pageNumber
            ) else {
                return nil
            }
            try pngData.write(to: thumbnailURL, options: .atomic)
            return thumbnailURL.path
        } catch {
            print("CourseWorkspaceStore thumbnail render error: \(error)")
            return nil
        }
    }

    private func continuityPDFThumbnailPath(
        fileURL: URL,
        pageIndex: Int,
        workspace: CourseWorkspace
    ) -> String? {
        let pageNumber = pageIndex + 1
        let thumbnailURL = continuityFolderURL(for: workspace)
            .appendingPathComponent("thumbnails", isDirectory: true)
            .appendingPathComponent(continuityThumbnailFileName(fileURL: fileURL, pageNumber: pageNumber))

        if fileManager.fileExists(atPath: thumbnailURL.path) {
            return thumbnailURL.path
        }

        do {
            try fileManager.createDirectory(at: thumbnailURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard let pngData = renderPDFThumbnailData(fileURL: fileURL, pageNumber: pageNumber) else {
                return nil
            }
            try pngData.write(to: thumbnailURL, options: .atomic)
            return thumbnailURL.path
        } catch {
            print("CourseWorkspaceStore continuity thumbnail render error: \(error)")
            return nil
        }
    }

    private func continuityThumbnailFileName(fileURL: URL, pageNumber: Int) -> String {
        let hashInput = "\(stableWorkspaceIdentifier(for: fileURL))-continuity-page-\(pageNumber)"
        let hashData = SHA256.hash(data: Data(hashInput.utf8))
        let hashPrefix = hashData.prefix(16).map { String(format: "%02x", $0) }.joined()
        return "continuity-\(hashPrefix)-page-\(pageNumber).png"
    }

    private func sourceCardThumbnailPageNumber(
        materialRecord: CourseMaterialRecord,
        sourceSnippet: CourseSourceSnippet?,
        activePageHint: Int?
    ) -> Int? {
        let candidatePageNumber = sourceSnippet?.pageNumber ?? activePageHint ?? 1
        guard candidatePageNumber > 0 else { return nil }
        if let pageCount = materialRecord.pageCount {
            return min(candidatePageNumber, pageCount)
        }
        return candidatePageNumber
    }

    private func sourceCardThumbnailFileName(materialRecordID: String, pageNumber: Int) -> String {
        let hashInput = "\(materialRecordID)-page-\(pageNumber)"
        let hashData = SHA256.hash(data: Data(hashInput.utf8))
        let hashPrefix = hashData.prefix(16).map { String(format: "%02x", $0) }.joined()
        return "source-card-\(hashPrefix)-page-\(pageNumber).png"
    }

    private func renderPDFThumbnailData(fileURL: URL, pageNumber: Int) -> Data? {
        guard let pdfDocument = PDFDocument(url: fileURL) else { return nil }
        let pageIndex = pageNumber - 1
        guard pageIndex >= 0,
              pageIndex < pdfDocument.pageCount,
              let page = pdfDocument.page(at: pageIndex) else {
            return nil
        }

        let thumbnailImage = page.thumbnail(of: CGSize(width: 420, height: 260), for: .cropBox)
        return pngData(from: thumbnailImage)
    }

    private func renderPDFPageHashes(pdfDocument: PDFDocument) -> [String] {
        let pageLimit = min(pdfDocument.pageCount, 80)
        guard pageLimit > 0 else { return [] }

        return (0..<pageLimit).compactMap { pageIndex in
            guard let page = pdfDocument.page(at: pageIndex) else { return nil }
            let thumbnailImage = page.thumbnail(of: CGSize(width: 120, height: 160), for: .cropBox)
            guard let pngData = pngData(from: thumbnailImage) else { return nil }
            return sha256HexDigest(for: pngData)
        }
    }

    private func renderPDFPageSignatures(pdfDocument: PDFDocument) -> [ContinuityPDFPageSignature] {
        let pageLimit = min(pdfDocument.pageCount, 80)
        guard pageLimit > 0 else { return [] }

        let gridColumns = 24
        let gridRows = 32
        return (0..<pageLimit).compactMap { pageIndex in
            guard let page = pdfDocument.page(at: pageIndex) else { return nil }
            let thumbnailImage = page.thumbnail(of: CGSize(width: 120, height: 160), for: .cropBox)
            guard let brightness = pageBrightnessGrid(
                from: thumbnailImage,
                columns: gridColumns,
                rows: gridRows
            ) else {
                return nil
            }

            return ContinuityPDFPageSignature(
                pageIndex: pageIndex,
                gridColumns: gridColumns,
                gridRows: gridRows,
                cellBrightness: brightness
            )
        }
    }

    private func pageBrightnessGrid(
        from image: NSImage,
        columns: Int,
        rows: Int
    ) -> [UInt8]? {
        guard columns > 0,
              rows > 0,
              let tiffData = image.tiffRepresentation,
              let bitmapImageRep = NSBitmapImageRep(data: tiffData) else {
            return nil
        }

        let pixelWidth = bitmapImageRep.pixelsWide
        let pixelHeight = bitmapImageRep.pixelsHigh
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }

        var cells: [UInt8] = []
        cells.reserveCapacity(columns * rows)

        for row in 0..<rows {
            let yStart = max(0, (row * pixelHeight) / rows)
            let yEnd = min(pixelHeight, max(yStart + 1, ((row + 1) * pixelHeight) / rows))

            for column in 0..<columns {
                let xStart = max(0, (column * pixelWidth) / columns)
                let xEnd = min(pixelWidth, max(xStart + 1, ((column + 1) * pixelWidth) / columns))
                var totalBrightness: CGFloat = 0
                var sampleCount: CGFloat = 0

                for y in yStart..<yEnd {
                    for x in xStart..<xEnd {
                        guard let color = bitmapImageRep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else {
                            continue
                        }

                        totalBrightness += (color.redComponent * 0.299)
                            + (color.greenComponent * 0.587)
                            + (color.blueComponent * 0.114)
                        sampleCount += 1
                    }
                }

                guard sampleCount > 0 else {
                    cells.append(255)
                    continue
                }

                let brightness = Int((totalBrightness / sampleCount * 255).rounded())
                cells.append(UInt8(min(max(brightness, 0), 255)))
            }
        }

        return cells.count == columns * rows ? cells : nil
    }

    private func normalizedChangedRegion(
        from baseline: ContinuityPDFPageSignature,
        to current: ContinuityPDFPageSignature
    ) -> CGRect? {
        guard baseline.gridColumns == current.gridColumns,
              baseline.gridRows == current.gridRows,
              baseline.cellBrightness.count == current.cellBrightness.count,
              !baseline.cellBrightness.isEmpty else {
            return nil
        }

        let threshold = 22
        var minColumn = baseline.gridColumns
        var maxColumn = -1
        var minRow = baseline.gridRows
        var maxRow = -1

        for index in baseline.cellBrightness.indices {
            let delta = abs(Int(baseline.cellBrightness[index]) - Int(current.cellBrightness[index]))
            guard delta >= threshold else { continue }

            let column = index % baseline.gridColumns
            let row = index / baseline.gridColumns
            minColumn = min(minColumn, column)
            maxColumn = max(maxColumn, column)
            minRow = min(minRow, row)
            maxRow = max(maxRow, row)
        }

        guard maxColumn >= minColumn, maxRow >= minRow else { return nil }

        let paddedMinColumn = max(0, minColumn - 1)
        let paddedMaxColumn = min(baseline.gridColumns - 1, maxColumn + 1)
        let paddedMinRow = max(0, minRow - 1)
        let paddedMaxRow = min(baseline.gridRows - 1, maxRow + 1)

        return CGRect(
            x: CGFloat(paddedMinColumn) / CGFloat(baseline.gridColumns),
            y: CGFloat(paddedMinRow) / CGFloat(baseline.gridRows),
            width: CGFloat(paddedMaxColumn - paddedMinColumn + 1) / CGFloat(baseline.gridColumns),
            height: CGFloat(paddedMaxRow - paddedMinRow + 1) / CGFloat(baseline.gridRows)
        )
    }

    private func pngData(from image: NSImage) -> Data? {
        guard let tiffData = image.tiffRepresentation,
              let bitmapImageRep = NSBitmapImageRep(data: tiffData) else {
            return nil
        }

        return bitmapImageRep.representation(using: .png, properties: [:])
    }

    private func firstSentenceForSourceCard(in text: String) -> String {
        let normalizedText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedText.isEmpty else { return "Course source preview." }

        if let sentenceEnd = normalizedText.firstIndex(where: { ".!?".contains($0) }) {
            return String(normalizedText[...sentenceEnd])
        }

        return normalizedText
    }

    private func limitedSourceCardText(_ text: String) -> String {
        let normalizedText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedText.count > 70 else { return normalizedText }

        let endIndex = normalizedText.index(normalizedText.startIndex, offsetBy: 70)
        return String(normalizedText[..<endIndex]) + "..."
    }

    private func inferredCourseName(from folderURL: URL) -> String {
        let folderName = folderURL.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        return folderName.isEmpty ? "Course" : folderName
    }

    private func stableWorkspaceIdentifier(for url: URL) -> String {
        let allowedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return url.path
            .lowercased()
            .unicodeScalars
            .map { allowedCharacters.contains($0) ? Character($0) : "-" }
            .reduce(into: "") { $0.append($1) }
    }

    private func isSupportedCourseMaterial(_ fileURL: URL) -> Bool {
        supportedCourseFileExtensions.contains(fileURL.pathExtension.lowercased())
    }

    private func extractCourseMaterialText(from fileURL: URL) -> CourseMaterialTextExtraction {
        switch fileURL.pathExtension.lowercased() {
        case "pdf":
            return extractPDFText(from: fileURL)
        case "csv", "html", "htm", "md", "rtf", "txt":
            return extractPlainText(from: fileURL)
        default:
            return CourseMaterialTextExtraction(textPreview: nil, sourceSnippets: nil)
        }
    }

    private func extractPDFText(from fileURL: URL) -> CourseMaterialTextExtraction {
        guard let pdfDocument = PDFDocument(url: fileURL) else {
            return CourseMaterialTextExtraction(textPreview: nil, sourceSnippets: nil)
        }

        let pageLimit = min(pdfDocument.pageCount, 3)
        guard pageLimit > 0 else {
            return CourseMaterialTextExtraction(textPreview: nil, sourceSnippets: nil)
        }

        let pageText = (0..<pageLimit)
            .compactMap { pdfDocument.page(at: $0)?.string }
            .joined(separator: " ")
        let snippetLimit = min(pdfDocument.pageCount, 60)
        let sourceSnippets = (0..<snippetLimit).compactMap { pageIndex -> CourseSourceSnippet? in
            guard let rawPageText = pdfDocument.page(at: pageIndex)?.string,
                  let normalizedPageText = normalizedPreviewText(rawPageText, characterLimit: 420) else {
                return nil
            }

            let pageNumber = pageIndex + 1
            return CourseSourceSnippet(
                id: "\(stableWorkspaceIdentifier(for: fileURL))-page-\(pageNumber)",
                locationLabel: sourceLocationLabel(for: fileURL, pageNumber: pageNumber),
                pageNumber: pageNumber,
                text: normalizedPageText
            )
        }

        return CourseMaterialTextExtraction(
            textPreview: normalizedPreviewText(pageText),
            sourceSnippets: sourceSnippets.isEmpty ? nil : sourceSnippets
        )
    }

    private func extractPlainText(from fileURL: URL) -> CourseMaterialTextExtraction {
        guard let fileContents = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return CourseMaterialTextExtraction(textPreview: nil, sourceSnippets: nil)
        }

        let textPreview = normalizedPreviewText(fileContents)
        let sourceSnippets = textPreview.map {
            [
                CourseSourceSnippet(
                    id: "\(stableWorkspaceIdentifier(for: fileURL))-preview",
                    locationLabel: "Preview",
                    pageNumber: nil,
                    text: $0
                )
            ]
        }

        return CourseMaterialTextExtraction(
            textPreview: textPreview,
            sourceSnippets: sourceSnippets
        )
    }

    private func normalizedPreviewText(_ text: String, characterLimit: Int = 900) -> String? {
        let collapsedWhitespaceText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !collapsedWhitespaceText.isEmpty else { return nil }

        if collapsedWhitespaceText.count <= characterLimit {
            return collapsedWhitespaceText
        }

        let previewEndIndex = collapsedWhitespaceText.index(
            collapsedWhitespaceText.startIndex,
            offsetBy: characterLimit
        )
        return String(collapsedWhitespaceText[..<previewEndIndex]) + "..."
    }

    private func sourceLocationLabel(for fileURL: URL, pageNumber: Int) -> String {
        let sourceName = fileURL.deletingPathExtension().lastPathComponent.lowercased()
        if sourceName.contains("slide") || sourceName.contains("lecture") || sourceName.contains("lec") {
            return "Slide \(pageNumber)"
        }

        return "Page \(pageNumber)"
    }

    private func countSupportedCourseFiles(in folderURL: URL) -> Int {
        guard let fileEnumerator = fileManager.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        var fileCount = 0
        for case let fileURL as URL in fileEnumerator {
            if fileURL.lastPathComponent == ".clicky-course" {
                fileEnumerator.skipDescendants()
                continue
            }

            guard isSupportedCourseMaterial(fileURL) else { continue }
            fileCount += 1
        }

        return fileCount
    }
}

private struct CourseMaterialTextExtraction {
    let textPreview: String?
    let sourceSnippets: [CourseSourceSnippet]?
}

private struct CanvasConnectionDetails {
    let baseURL: URL
    let courseID: String
    let courseName: String
}

private enum CanvasConnectionParseError: Error {
    case invalidURL
    case missingCourseID
}

struct CourseFolderWatchEventFilter {
    static func shouldRefresh(changedPaths: [String], rootFolderPath: String) -> Bool {
        guard !changedPaths.isEmpty else { return true }

        let workspaceFolderPath = URL(fileURLWithPath: rootFolderPath, isDirectory: true)
            .appendingPathComponent(".clicky-course", isDirectory: true)
            .standardizedFileURL
            .path

        return changedPaths.contains { changedPath in
            !isPath(changedPath, insideOrEqualTo: workspaceFolderPath)
        }
    }

    private static func isPath(_ path: String, insideOrEqualTo parentPath: String) -> Bool {
        let standardizedPath = URL(fileURLWithPath: path).standardizedFileURL.path
        let standardizedParentPath = URL(fileURLWithPath: parentPath, isDirectory: true).standardizedFileURL.path
        return standardizedPath == standardizedParentPath
            || standardizedPath.hasPrefix(standardizedParentPath + "/")
    }
}

private final class CourseFolderWatcher {
    private let folderURL: URL
    private let onChange: () -> Void
    private var eventStream: FSEventStreamRef?
    private var pendingRefreshWorkItem: DispatchWorkItem?
    private var hasStarted = false

    init(folderURL: URL, onChange: @escaping () -> Void) {
        self.folderURL = folderURL
        self.onChange = onChange
    }

    deinit {
        stop()
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        let retainedSelf = Unmanaged.passRetained(self)
        var context = FSEventStreamContext(
            version: 0,
            info: UnsafeMutableRawPointer(retainedSelf.toOpaque()),
            retain: nil,
            release: { info in
                guard let info else { return }
                Unmanaged<CourseFolderWatcher>.fromOpaque(info).release()
            },
            copyDescription: nil
        )

        let callback: FSEventStreamCallback = { _, clientInfo, _, eventPaths, _, _ in
            guard let clientInfo else { return }
            let watcher = Unmanaged<CourseFolderWatcher>.fromOpaque(clientInfo).takeUnretainedValue()
            let changedPaths = CourseFolderWatcher.changedPaths(from: eventPaths)
            guard CourseFolderWatchEventFilter.shouldRefresh(
                changedPaths: changedPaths,
                rootFolderPath: watcher.folderURL.path
            ) else {
                return
            }

            watcher.scheduleRefresh()
        }

        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes)
        let pathsToWatch = [folderURL.path] as CFArray

        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            pathsToWatch,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.5,
            flags
        ) else {
            retainedSelf.release()
            return
        }

        eventStream = stream
        FSEventStreamSetDispatchQueue(stream, DispatchQueue.main)
        if !FSEventStreamStart(stream) {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            eventStream = nil
        }
    }

    func stop() {
        pendingRefreshWorkItem?.cancel()
        pendingRefreshWorkItem = nil

        guard let eventStream else { return }
        FSEventStreamStop(eventStream)
        FSEventStreamInvalidate(eventStream)
        FSEventStreamRelease(eventStream)
        self.eventStream = nil
        hasStarted = false
    }

    private func scheduleRefresh() {
        pendingRefreshWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            self?.onChange()
        }
        pendingRefreshWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: workItem)
    }

    private static func changedPaths(from eventPaths: UnsafeMutableRawPointer) -> [String] {
        let pathsArray = unsafeBitCast(eventPaths, to: NSArray.self)
        return pathsArray.compactMap { $0 as? String }
    }
}
