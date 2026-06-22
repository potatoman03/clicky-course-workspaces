//
//  CourseCanvasContextStore.swift
//  leanring-buddy
//
//  Token-free Canvas course context scaffolding for Clicky Course Workspaces.
//

import Foundation

enum CanvasSyncState: String, Codable {
    case disconnected
    case needsAuthorization
    case discovered
    case connected
    case syncing
    case error

    var displayText: String {
        switch self {
        case .disconnected:
            return "Canvas ready to connect"
        case .needsAuthorization:
            return "Canvas needs sign-in"
        case .discovered:
            return "Canvas courses found"
        case .connected:
            return "Canvas connected"
        case .syncing:
            return "Canvas syncing"
        case .error:
            return "Canvas needs attention"
        }
    }
}

enum CanvasOnboardingChoice: String, Codable {
    case setupOpened
    case later
}

enum CanvasCourseItemKind: String, Codable {
    case assignment
    case quiz
    case exam
    case file
    case page
    case module
    case event
}

extension CanvasCourseItemKind {
    var displayName: String {
        switch self {
        case .assignment:
            return "Assignment"
        case .quiz:
            return "Quiz"
        case .exam:
            return "Exam"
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

    var tutorFocusText: String {
        switch self {
        case .exam:
            return "assessment prep"
        case .quiz:
            return "quiz prep"
        case .assignment:
            return "deadline context"
        case .event:
            return "course schedule context"
        case .file, .page, .module:
            return "course reference context"
        }
    }

    var needsCourseworkSafety: Bool {
        switch self {
        case .assignment, .quiz, .exam:
            return true
        case .file, .page, .module, .event:
            return false
        }
    }

    fileprivate var priorityWeight: Int {
        switch self {
        case .exam:
            return 24
        case .quiz:
            return 18
        case .assignment:
            return 10
        case .event:
            return 8
        case .module:
            return 5
        case .file, .page:
            return 2
        }
    }
}

struct CanvasCourseLink: Codable, Equatable {
    var baseURLString: String
    var courseID: String
    var courseName: String
    var connectedAt: Date
    var lastSyncedAt: Date?

    var baseURL: URL? {
        URL(string: baseURLString)
    }
}

struct CanvasUpcomingItem: Codable, Equatable, Identifiable {
    let id: String
    var title: String
    var kind: CanvasCourseItemKind
    var dueAt: Date?
    var pointsPossible: Double?
    var htmlURLString: String?
    var lockedForUser: Bool?
    var sourceResource: String?
}

enum CanvasGradeSignalState: String, Codable {
    case notSynced
    case available
    case unavailable
}

struct CanvasGradeSignal: Codable, Equatable {
    var state: CanvasGradeSignalState
    var currentGrade: String?
    var currentScore: Double?
    var finalGrade: String?
    var finalScore: Double?
    var htmlURLString: String?
    var message: String?
    var updatedAt: Date

    static func unavailable(message: String, updatedAt: Date = Date()) -> CanvasGradeSignal {
        CanvasGradeSignal(
            state: .unavailable,
            currentGrade: nil,
            currentScore: nil,
            finalGrade: nil,
            finalScore: nil,
            htmlURLString: nil,
            message: message,
            updatedAt: updatedAt
        )
    }

    var learnerProfileText: String {
        switch state {
        case .notSynced:
            return "grades not synced yet"
        case .unavailable:
            return message ?? "grades unavailable from Canvas"
        case .available:
            let currentText = gradeAndScoreText(grade: currentGrade, score: currentScore)
            let finalText = gradeAndScoreText(grade: finalGrade, score: finalScore)
            if let currentText, let finalText, currentText != finalText {
                return "current \(currentText); final \(finalText)"
            }
            if let currentText {
                return "current \(currentText)"
            }
            if let finalText {
                return "final \(finalText)"
            }
            return "grade synced without visible score"
        }
    }

    var promptSummaryText: String {
        switch state {
        case .notSynced:
            return "- Grade signal: grades not synced yet."
        case .unavailable:
            return "- Grade signal: \(message ?? "Canvas did not return permissioned grade data.")."
        case .available:
            let linkText = htmlURLString == nil ? "" : " Canvas grade URL available."
            return "- Grade signal: \(learnerProfileText). Use this only to tune support level; never alter grades or claim unsynced rubric details.\(linkText)"
        }
    }

    var compactDisplayText: String? {
        switch state {
        case .notSynced:
            return nil
        case .unavailable:
            return message
        case .available:
            return learnerProfileText
        }
    }

    private func gradeAndScoreText(grade: String?, score: Double?) -> String? {
        switch (grade?.trimmingCharacters(in: .whitespacesAndNewlines), score) {
        case let (grade?, score?):
            guard !grade.isEmpty else { return formattedScore(score) }
            return "\(grade) (\(formattedScore(score)))"
        case let (grade?, nil):
            return grade.isEmpty ? nil : grade
        case let (nil, score?):
            return formattedScore(score)
        case (nil, nil):
            return nil
        }
    }

    private func formattedScore(_ score: Double) -> String {
        let rounded = (score * 10).rounded() / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))%"
        }
        return "\(rounded)%"
    }
}

struct CanvasDiscoveredCourse: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    var courseCode: String?
    var workflowState: String?
    var baseURLString: String
    var currentGrade: String?
    var currentScore: Double?
    var finalGrade: String?
    var finalScore: Double?
    var htmlURLString: String?
    var updatedAt: Date

    var displayName: String {
        if let courseCode,
           !courseCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           courseCode != name {
            return "\(courseCode): \(name)"
        }

        return name
    }

    var courseURLString: String {
        "\(baseURLString.trimmingCharacters(in: CharacterSet(charactersIn: "/")))/courses/\(id)"
    }

    var gradeSummaryText: String {
        let currentText = gradeAndScoreText(grade: currentGrade, score: currentScore)
        let finalText = gradeAndScoreText(grade: finalGrade, score: finalScore)
        if let currentText, let finalText, currentText != finalText {
            return "current \(currentText); final \(finalText)"
        }
        if let currentText {
            return "current \(currentText)"
        }
        if let finalText {
            return "final \(finalText)"
        }
        return "grades not visible"
    }

    var compactPromptText: String {
        "\(displayName) — \(gradeSummaryText)"
    }

    private func gradeAndScoreText(grade: String?, score: Double?) -> String? {
        let trimmedGrade = grade?.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (trimmedGrade, score) {
        case let (grade?, score?):
            guard !grade.isEmpty else { return formattedScore(score) }
            return "\(grade) (\(formattedScore(score)))"
        case let (grade?, nil):
            return grade.isEmpty ? nil : grade
        case let (nil, score?):
            return formattedScore(score)
        case (nil, nil):
            return nil
        }
    }

    private func formattedScore(_ score: Double) -> String {
        let rounded = (score * 10).rounded() / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))%"
        }
        return "\(rounded)%"
    }
}

enum CanvasCourseResourceKind: String, Codable {
    case module
    case page
    case file
}

extension CanvasCourseResourceKind {
    var displayName: String {
        switch self {
        case .module:
            return "Module"
        case .page:
            return "Page"
        case .file:
            return "File"
        }
    }
}

struct CanvasCourseResource: Codable, Equatable, Identifiable {
    let id: String
    var title: String
    var kind: CanvasCourseResourceKind
    var htmlURLString: String?
    var parentTitle: String?
    var mimeType: String?
    var sizeBytes: Int64?
    var lockedForUser: Bool?
    var updatedAt: Date?
    var sourceResource: String?

    var compactPromptText: String {
        let parentText = parentTitle.map { " · \($0)" } ?? ""
        let lockText = lockedForUser == true ? " · locked" : ""
        return "\(kind.displayName): \(title)\(parentText)\(lockText)"
    }

    var panelSubtitle: String {
        let parentText = parentTitle ?? kind.displayName
        if let sizeBytes {
            return "\(parentText) · \(formattedSize(sizeBytes))"
        }
        if let mimeType,
           !mimeType.isEmpty {
            return "\(parentText) · \(mimeType)"
        }
        return parentText
    }

    private func formattedSize(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

extension Array where Element == CanvasCourseResource {
    var canvasPanelSummaryText: String? {
        let summaryParts: [String] = [
            countSummary(for: .module, singular: "module", plural: "modules"),
            countSummary(for: .page, singular: "page", plural: "pages"),
            countSummary(for: .file, singular: "file", plural: "files")
        ].compactMap { $0 }

        guard !summaryParts.isEmpty else { return nil }
        return "Canvas: \(summaryParts.joined(separator: " · "))"
    }

    private func countSummary(
        for kind: CanvasCourseResourceKind,
        singular: String,
        plural: String
    ) -> String? {
        let count = filter { $0.kind == kind }.count
        guard count > 0 else { return nil }
        return "\(count) \(count == 1 ? singular : plural)"
    }
}

extension CanvasUpcomingItem {
    var needsCourseworkSafety: Bool {
        kind.needsCourseworkSafety
    }

    fileprivate func canvasPriorityScore(relativeTo now: Date) -> Int {
        let dueWeight: Int
        if let dueAt {
            let hoursUntilDue = dueAt.timeIntervalSince(now) / 3600
            if hoursUntilDue <= 24 {
                dueWeight = 90
            } else if hoursUntilDue <= 72 {
                dueWeight = 80
            } else if hoursUntilDue <= 24 * 7 {
                dueWeight = 68
            } else if hoursUntilDue <= 24 * 14 {
                dueWeight = 56
            } else {
                dueWeight = 24
            }
        } else {
            dueWeight = 8
        }

        let lockedPenalty = lockedForUser == true ? -12 : 0
        return dueWeight + kind.priorityWeight + lockedPenalty
    }
}

struct CanvasAPIEndpointPlan: Codable, Equatable {
    var coursesPath = "/api/v1/courses"
    var assignmentsPathTemplate = "/api/v1/courses/{course_id}/assignments"
    var enrollmentsPathTemplate: String? = "/api/v1/courses/{course_id}/enrollments"
    var filesPathTemplate = "/api/v1/courses/{course_id}/files"
    var modulesPathTemplate = "/api/v1/courses/{course_id}/modules"
    var pagesPathTemplate = "/api/v1/courses/{course_id}/pages"
}

struct CanvasCourseContext: Codable, Equatable {
    var syncState: CanvasSyncState
    var course: CanvasCourseLink?
    var upcomingItems: [CanvasUpcomingItem]
    var endpointPlan: CanvasAPIEndpointPlan
    var updatedAt: Date
    var lastErrorMessage: String?
    var gradeSignal: CanvasGradeSignal? = nil
    var onboardingChoice: CanvasOnboardingChoice? = nil
    var discoveredCourses: [CanvasDiscoveredCourse]? = nil
    var resources: [CanvasCourseResource]? = nil

    static var empty: CanvasCourseContext {
        CanvasCourseContext(
            syncState: .disconnected,
            course: nil,
            upcomingItems: [],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: Date(),
            lastErrorMessage: nil,
            gradeSignal: nil,
            onboardingChoice: nil,
            discoveredCourses: nil,
            resources: nil
        )
    }
}

extension Array where Element == CanvasUpcomingItem {
    func upcomingCanvasItems(relativeTo now: Date = Date()) -> [CanvasUpcomingItem] {
        filter { item in
            item.dueAt.map { $0 >= now } ?? true
        }
        .sorted { leftItem, rightItem in
            switch (leftItem.dueAt, rightItem.dueAt) {
            case let (leftDate?, rightDate?):
                return leftDate < rightDate
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return leftItem.title.localizedStandardCompare(rightItem.title) == .orderedAscending
            }
        }
    }

    func prioritizedCanvasItems(relativeTo now: Date = Date()) -> [CanvasUpcomingItem] {
        upcomingCanvasItems(relativeTo: now)
            .sorted { leftItem, rightItem in
                let leftScore = leftItem.canvasPriorityScore(relativeTo: now)
                let rightScore = rightItem.canvasPriorityScore(relativeTo: now)
                if leftScore != rightScore {
                    return leftScore > rightScore
                }

                switch (leftItem.dueAt, rightItem.dueAt) {
                case let (leftDate?, rightDate?):
                    return leftDate < rightDate
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    return leftItem.title.localizedStandardCompare(rightItem.title) == .orderedAscending
                }
            }
    }
}

struct CourseCanvasContextStore {
    private let fileManager = FileManager.default

    func ensureContextFiles(for workspace: CourseWorkspace) throws -> CanvasCourseContext {
        try fileManager.createDirectory(
            at: canvasFolderURL(for: workspace),
            withIntermediateDirectories: true
        )

        let context = try loadOrCreateContext(for: workspace)
        try writeReadmeIfMissing(for: workspace)
        try writeCanvasOKFIndex(for: workspace, context: context)
        return context
    }

    func loadOrCreateContext(for workspace: CourseWorkspace) throws -> CanvasCourseContext {
        let contextURL = canvasContextURL(for: workspace)
        if let data = try? Data(contentsOf: contextURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let context = try? decoder.decode(CanvasCourseContext.self, from: data) {
                return context
            }
        }

        let context = CanvasCourseContext.empty
        try save(context, for: workspace)
        return context
    }

    func save(_ context: CanvasCourseContext, for workspace: CourseWorkspace) throws {
        try fileManager.createDirectory(
            at: canvasFolderURL(for: workspace),
            withIntermediateDirectories: true
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(context)
        try data.write(to: canvasContextURL(for: workspace), options: .atomic)
        try writeCanvasOKFIndex(for: workspace, context: context)
    }

    func saveLocalConnection(
        baseURL: URL,
        courseID: String,
        courseName: String,
        syncState: CanvasSyncState,
        for workspace: CourseWorkspace
    ) throws -> CanvasCourseContext {
        let now = Date()
        let context = CanvasCourseContext(
            syncState: syncState,
            course: CanvasCourseLink(
                baseURLString: normalizedBaseURLString(from: baseURL),
                courseID: courseID,
                courseName: courseName.isEmpty ? workspace.displayName : courseName,
                connectedAt: now,
                lastSyncedAt: nil
            ),
            upcomingItems: [],
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: syncState == .needsAuthorization ? "Add a Canvas access token to sync assignments." : nil,
            gradeSignal: nil,
            onboardingChoice: .setupOpened
        )
        try save(context, for: workspace)
        return context
    }

    func saveSyncingContext(
        baseURL: URL,
        courseID: String,
        courseName: String,
        for workspace: CourseWorkspace
    ) throws -> CanvasCourseContext {
        let now = Date()
        var context = try loadOrCreateContext(for: workspace)
        context.syncState = .syncing
        context.onboardingChoice = .setupOpened
        context.course = CanvasCourseLink(
            baseURLString: normalizedBaseURLString(from: baseURL),
            courseID: courseID,
            courseName: courseName.isEmpty ? workspace.displayName : courseName,
            connectedAt: context.course?.connectedAt ?? now,
            lastSyncedAt: context.course?.lastSyncedAt
        )
        context.updatedAt = now
        context.lastErrorMessage = nil
        try save(context, for: workspace)
        return context
    }

    func saveDiscoveredCourses(
        baseURL: URL,
        courses: [CanvasDiscoveredCourse],
        for workspace: CourseWorkspace
    ) throws -> CanvasCourseContext {
        let now = Date()
        var context = try loadOrCreateContext(for: workspace)
        context.syncState = .discovered
        context.onboardingChoice = .setupOpened
        context.discoveredCourses = courses
        context.updatedAt = now
        context.lastErrorMessage = courses.isEmpty
            ? "Canvas did not return active student courses for this account."
            : nil
        if context.course == nil {
            context.upcomingItems = []
            context.gradeSignal = nil
        }
        try save(context, for: workspace)
        return context
    }

    func saveSelectedDiscoveredCourse(
        _ discoveredCourse: CanvasDiscoveredCourse,
        for workspace: CourseWorkspace
    ) throws -> CanvasCourseContext {
        let now = Date()
        var context = try loadOrCreateContext(for: workspace)
        let baseURL = URL(string: discoveredCourse.baseURLString) ?? workspace.rootFolderURL
        context.syncState = .connected
        context.onboardingChoice = .setupOpened
        context.course = CanvasCourseLink(
            baseURLString: normalizedBaseURLString(from: baseURL),
            courseID: discoveredCourse.id,
            courseName: discoveredCourse.displayName,
            connectedAt: context.course?.connectedAt ?? now,
            lastSyncedAt: context.course?.lastSyncedAt
        )
        context.upcomingItems = []
        context.resources = nil
        context.gradeSignal = discoveredCourse.gradeSignal(updatedAt: now)
        context.updatedAt = now
        context.lastErrorMessage = nil

        if context.discoveredCourses?.contains(where: { $0.id == discoveredCourse.id }) != true {
            context.discoveredCourses = [discoveredCourse]
        }

        try save(context, for: workspace)
        return context
    }

    func saveErrorContext(
        message: String,
        for workspace: CourseWorkspace
    ) throws -> CanvasCourseContext {
        var context = try loadOrCreateContext(for: workspace)
        context.syncState = .error
        context.updatedAt = Date()
        context.lastErrorMessage = message
        try save(context, for: workspace)
        return context
    }

    func disconnect(for workspace: CourseWorkspace) throws -> CanvasCourseContext {
        var context = CanvasCourseContext.empty
        context.updatedAt = Date()
        context.onboardingChoice = .setupOpened
        try save(context, for: workspace)
        return context
    }

    func markOnboardingChoice(
        _ choice: CanvasOnboardingChoice,
        for workspace: CourseWorkspace
    ) throws -> CanvasCourseContext {
        try fileManager.createDirectory(
            at: canvasFolderURL(for: workspace),
            withIntermediateDirectories: true
        )

        var context = try loadOrCreateContext(for: workspace)
        context.onboardingChoice = choice
        context.updatedAt = Date()
        try save(context, for: workspace)
        try writeReadmeIfMissing(for: workspace)
        return context
    }

    func promptSummary(for context: CanvasCourseContext, now: Date = Date()) -> String {
        let courseLine: String
        if let course = context.course {
            courseLine = "- Course: \(course.courseName) (\(course.baseURLString), id \(course.courseID))"
        } else if hasDiscoveredCourses(context) {
            courseLine = "- Course: not selected yet; Canvas returned active student courses."
        } else {
            courseLine = "- Course: not connected yet"
        }
        let discoveredCourseLines = discoveredCoursesPromptLines(for: context)

        let priorityLine = priorityPromptLine(for: context, now: now)
        let resourceLines = resourcesPromptLines(for: context)
        let upcomingLines: String
        let upcomingItems = context.upcomingItems
            .prioritizedCanvasItems(relativeTo: now)
            .prefix(5)

        if upcomingItems.isEmpty {
            upcomingLines = "- No upcoming Canvas due dates are synced yet."
        } else {
            upcomingLines = upcomingItems.enumerated().map { index, item in
                let dueText = promptDueText(for: item, relativeTo: now)
                let pointsText = item.pointsPossible.map { " · \($0) pts" } ?? ""
                let lockText = item.lockedForUser == true ? " · locked for student" : ""
                let urlText = item.htmlURLString == nil ? "" : " · Canvas URL available"
                let safetyText = canvasCourseworkSafetyText(for: item)
                return "- \(index + 1). \(item.kind.displayName): \(item.title) — \(dueText)\(pointsText)\(lockText)\(urlText)\(safetyText)"
            }
            .joined(separator: "\n")
        }

        return """
        Canvas context:
        - Status: \(context.syncState.displayText)
        \(courseLine)
        \(discoveredCourseLines)
        \(priorityLine)
        \(gradePromptLine(for: context))
        Canvas course resources:
        \(resourceLines)
        Upcoming Canvas work:
        \(upcomingLines)
        """
    }

    func priorityPromptLine(for context: CanvasCourseContext, now: Date = Date()) -> String {
        guard let priorityItem = context.upcomingItems.prioritizedCanvasItems(relativeTo: now).first else {
            if context.course == nil {
                if context.discoveredCourses?.isEmpty == false {
                    return "- Course priority: Canvas courses are discovered, but no course is selected; use them only to tailor setup and do not infer deadlines."
                }

                return "- Course priority: Canvas is not connected; do not infer exams or deadlines."
            }

            return "- Course priority: no synced Canvas exam, quiz, or assignment to prioritize."
        }

        let dueText = promptDueText(for: priorityItem, relativeTo: now)
        let safetyText = priorityItem.needsCourseworkSafety
            ? " For this graded work, teach the underlying ideas and avoid directly completing the work for the student."
            : ""
        return "- Course priority: \(priorityItem.kind.displayName) \"\(priorityItem.title)\" is due \(dueText); treat it as \(priorityItem.kind.tutorFocusText) only when relevant to the student's current material.\(safetyText)"
    }

    func canvasFolderURL(for workspace: CourseWorkspace) -> URL {
        workspace.workspaceFolderURL.appendingPathComponent("canvas", isDirectory: true)
    }

    private func canvasContextURL(for workspace: CourseWorkspace) -> URL {
        canvasFolderURL(for: workspace).appendingPathComponent("context.json")
    }

    private func writeReadmeIfMissing(for workspace: CourseWorkspace) throws {
        let readmeURL = canvasFolderURL(for: workspace).appendingPathComponent("README.md")
        guard !fileManager.fileExists(atPath: readmeURL.path) else { return }

        let text = """
        # Canvas Sync

        This folder is reserved for this course's Canvas connection metadata.

        Clicky does not store Canvas access tokens in this course folder. Access tokens live in Keychain, while this folder keeps portable course context such as Canvas course id, synced due dates, assignment metadata, file references, and sync receipts.

        Planned Canvas REST resources:

        - `/api/v1/courses`
        - `/api/v1/courses/{course_id}/assignments`
        - `/api/v1/courses/{course_id}/files`
        - `/api/v1/courses/{course_id}/modules`
        - `/api/v1/courses/{course_id}/pages`
        """

        try text.write(to: readmeURL, atomically: true, encoding: .utf8)
    }

    private func writeCanvasOKFIndex(
        for workspace: CourseWorkspace,
        context: CanvasCourseContext
    ) throws {
        let canvasOKFURL = workspace.workspaceFolderURL
            .appendingPathComponent("okf", isDirectory: true)
            .appendingPathComponent("canvas", isDirectory: true)
            .appendingPathComponent("index.md")

        try fileManager.createDirectory(
            at: canvasOKFURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let upcomingText: String
        let priorityText = priorityPromptLine(for: context)
            .replacingOccurrences(of: "- Course priority: ", with: "")
        let upcomingItems = context.upcomingItems.prioritizedCanvasItems()
        if upcomingItems.isEmpty {
            upcomingText = "No Canvas due dates have been synced yet."
        } else {
            upcomingText = upcomingItems
                .map { item in
                    let dueText = item.dueAt.map { ISO8601DateFormatter().string(from: $0) } ?? "no due date"
                    let urlText = item.htmlURLString.map { " ([open](\($0)))" } ?? ""
                    let safetyText = item.needsCourseworkSafety ? " — teach concepts; do not solve graded work" : ""
                    return "* \(item.title) — \(item.kind.rawValue), due \(dueText)\(urlText)\(safetyText)"
                }
                .joined(separator: "\n")
        }

        let courseTitle = context.course?.courseName ?? workspace.displayName
        let discoveredText = canvasDiscoveredCoursesMarkdown(for: context)
        let resourcesText = canvasResourcesMarkdown(for: context)
        let text = """
        ---
        type: Canvas Context
        title: "\(courseTitle) Canvas"
        description: "Canvas course context and upcoming work for Clicky."
        tags: [canvas, course, assignments]
        timestamp: "\(ISO8601DateFormatter().string(from: context.updatedAt))"
        ---

        # Canvas Context

        Status: \(context.syncState.displayText)

        # Discovered Courses

        \(discoveredText)

        # Course Resources

        \(resourcesText)

        # Current Priority

        \(priorityText)

        # Upcoming Work

        \(upcomingText)

        # Grade Signal

        \(gradePromptLine(for: context).replacingOccurrences(of: "- Grade signal: ", with: ""))

        # API Plan

        - Courses: `\(context.endpointPlan.coursesPath)`
        - Assignments: `\(context.endpointPlan.assignmentsPathTemplate)`
        - Enrollments: `\(context.endpointPlan.enrollmentsPathTemplate ?? "/api/v1/courses/{course_id}/enrollments")`
        - Files: `\(context.endpointPlan.filesPathTemplate)`
        - Modules: `\(context.endpointPlan.modulesPathTemplate)`
        - Pages: `\(context.endpointPlan.pagesPathTemplate)`
        """

        if let existingText = try? String(contentsOf: canvasOKFURL, encoding: .utf8),
           existingText == text {
            return
        }

        try text.write(to: canvasOKFURL, atomically: true, encoding: .utf8)
    }

    private func normalizedBaseURLString(from baseURL: URL) -> String {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.path = ""
        components?.query = nil
        components?.fragment = nil
        return components?.url?.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? baseURL.absoluteString
    }

    private func promptDueText(for item: CanvasUpcomingItem, relativeTo now: Date) -> String {
        guard let dueAt = item.dueAt else {
            return "no due date synced"
        }

        let absoluteFormatter = DateFormatter()
        absoluteFormatter.dateStyle = .medium
        absoluteFormatter.timeStyle = .short

        let relativeFormatter = RelativeDateTimeFormatter()
        relativeFormatter.unitsStyle = .full

        return "\(absoluteFormatter.string(from: dueAt)) (\(relativeFormatter.localizedString(for: dueAt, relativeTo: now)))"
    }

    private func canvasCourseworkSafetyText(for item: CanvasUpcomingItem) -> String {
        item.needsCourseworkSafety
            ? " · teach concepts; do not solve graded work"
            : ""
    }

    private func gradePromptLine(for context: CanvasCourseContext) -> String {
        context.gradeSignal?.promptSummaryText ?? "- Grade signal: grades not synced yet."
    }

    private func hasDiscoveredCourses(_ context: CanvasCourseContext) -> Bool {
        context.discoveredCourses?.isEmpty == false
    }

    private func discoveredCoursesPromptLines(for context: CanvasCourseContext) -> String {
        guard let discoveredCourses = context.discoveredCourses,
              !discoveredCourses.isEmpty else {
            return "- Discovered courses: none synced yet."
        }

        let courseLines = discoveredCourses
            .prefix(5)
            .map { "- \($0.compactPromptText)" }
            .joined(separator: "\n")
        let remainingCount = discoveredCourses.count - min(discoveredCourses.count, 5)
        let remainingLine = remainingCount > 0 ? "\n- \(remainingCount) more active Canvas course\(remainingCount == 1 ? "" : "s") hidden from prompt." : ""
        return """
        Discovered Canvas courses:
        \(courseLines)\(remainingLine)
        """
    }

    private func canvasDiscoveredCoursesMarkdown(for context: CanvasCourseContext) -> String {
        guard let discoveredCourses = context.discoveredCourses,
              !discoveredCourses.isEmpty else {
            return "No Canvas course list has been synced yet."
        }

        return discoveredCourses
            .map { course in
                let stateText = course.workflowState.map { " — \($0)" } ?? ""
                let linkText = " ([open](\(course.courseURLString)))"
                return "* \(course.displayName)\(stateText) — \(course.gradeSummaryText)\(linkText)"
            }
            .joined(separator: "\n")
    }

    private func resourcesPromptLines(for context: CanvasCourseContext) -> String {
        guard let resources = context.resources,
              !resources.isEmpty else {
            return "- No Canvas module, page, or file metadata is synced yet."
        }

        return resources
            .prefix(7)
            .map { "- \($0.compactPromptText)\($0.htmlURLString == nil ? "" : " · Canvas URL available")" }
            .joined(separator: "\n")
    }

    private func canvasResourcesMarkdown(for context: CanvasCourseContext) -> String {
        guard let resources = context.resources,
              !resources.isEmpty else {
            return "No Canvas module, page, or file metadata has been synced yet."
        }

        return resources
            .map { resource in
                let parentText = resource.parentTitle.map { " — \($0)" } ?? ""
                let linkText = resource.htmlURLString.map { " ([open](\($0)))" } ?? ""
                let sizeText = resource.sizeBytes == nil ? "" : " — \(resource.panelSubtitle)"
                return "* \(resource.kind.displayName): \(resource.title)\(parentText)\(sizeText)\(linkText)"
            }
            .joined(separator: "\n")
    }
}

private extension CanvasDiscoveredCourse {
    func gradeSignal(updatedAt: Date) -> CanvasGradeSignal? {
        let hasVisibleGrade = currentGrade?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            || currentScore != nil
            || finalGrade?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            || finalScore != nil
        guard hasVisibleGrade else { return nil }

        return CanvasGradeSignal(
            state: .available,
            currentGrade: currentGrade,
            currentScore: currentScore,
            finalGrade: finalGrade,
            finalScore: finalScore,
            htmlURLString: htmlURLString,
            message: nil,
            updatedAt: updatedAt
        )
    }
}

struct CanvasAPIRequestFactory {
    let baseURL: URL

    func courseRequest(courseID: String, accessToken: String) -> URLRequest? {
        request(path: "/api/v1/courses/\(courseID)", accessToken: accessToken)
    }

    func coursesRequest(accessToken: String) -> URLRequest? {
        guard let url = URL(string: "/api/v1/courses", relativeTo: baseURL)?.absoluteURL,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "enrollment_type", value: "student"),
            URLQueryItem(name: "enrollment_state", value: "active"),
            URLQueryItem(name: "include[]", value: "total_scores"),
            URLQueryItem(name: "per_page", value: "100")
        ]
        guard let coursesURL = components.url else { return nil }
        return request(url: coursesURL, accessToken: accessToken)
    }

    func assignmentsRequest(courseID: String, accessToken: String) -> URLRequest? {
        request(path: "/api/v1/courses/\(courseID)/assignments?per_page=100&order_by=due_at", accessToken: accessToken)
    }

    func enrollmentsRequest(courseID: String, accessToken: String) -> URLRequest? {
        guard let url = URL(string: "/api/v1/courses/\(courseID)/enrollments", relativeTo: baseURL)?.absoluteURL,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "user_id", value: "self"),
            URLQueryItem(name: "type[]", value: "StudentEnrollment"),
            URLQueryItem(name: "state[]", value: "active"),
            URLQueryItem(name: "include[]", value: "current_points")
        ]
        guard let enrollmentsURL = components.url else { return nil }
        return request(url: enrollmentsURL, accessToken: accessToken)
    }

    func filesRequest(courseID: String, accessToken: String) -> URLRequest? {
        request(
            path: "/api/v1/courses/\(courseID)/files",
            accessToken: accessToken,
            queryItems: [
                URLQueryItem(name: "per_page", value: "100")
            ]
        )
    }

    func modulesRequest(courseID: String, accessToken: String) -> URLRequest? {
        request(
            path: "/api/v1/courses/\(courseID)/modules",
            accessToken: accessToken,
            queryItems: [
                URLQueryItem(name: "include[]", value: "items"),
                URLQueryItem(name: "include[]", value: "content_details"),
                URLQueryItem(name: "per_page", value: "100")
            ]
        )
    }

    func pagesRequest(courseID: String, accessToken: String) -> URLRequest? {
        request(
            path: "/api/v1/courses/\(courseID)/pages",
            accessToken: accessToken,
            queryItems: [
                URLQueryItem(name: "per_page", value: "100")
            ]
        )
    }

    private func request(path: String, accessToken: String) -> URLRequest? {
        guard let url = URL(string: path, relativeTo: baseURL)?.absoluteURL else { return nil }
        return request(url: url, accessToken: accessToken)
    }

    private func request(
        path: String,
        accessToken: String,
        queryItems: [URLQueryItem]
    ) -> URLRequest? {
        guard let url = URL(string: path, relativeTo: baseURL)?.absoluteURL,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.queryItems = queryItems
        guard let requestURL = components.url else { return nil }
        return request(url: requestURL, accessToken: accessToken)
    }

    private func request(url: URL, accessToken: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json+canvas-string-ids", forHTTPHeaderField: "Accept")
        return request
    }
}
