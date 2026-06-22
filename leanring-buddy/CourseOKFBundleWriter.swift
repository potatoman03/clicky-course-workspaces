//
//  CourseOKFBundleWriter.swift
//  leanring-buddy
//
//  Writes the local course-memory bundle that agents and humans can inspect.
//

import CryptoKit
import Foundation
import PDFKit

struct CourseOKFBundleWriter {
    private let fileManager = FileManager.default
    private let managedDirectories = ["lectures", "readings", "assignments", "exams", "sources"]

    func writeBundle(
        for workspace: CourseWorkspace,
        materialRecords: [CourseMaterialRecord],
        event: String?
    ) throws -> [CourseMaterialRecord] {
        let okfRootURL = workspace.workspaceFolderURL.appendingPathComponent("okf", isDirectory: true)
        try createDirectoryStructure(at: okfRootURL)

        let enrichedRecords = materialRecords
            .map { enrich($0, workspace: workspace) }
            .sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }

        for record in enrichedRecords {
            try writeConceptDocument(for: record, workspace: workspace, okfRootURL: okfRootURL)
        }

        try removeStaleConceptDocuments(okfRootURL: okfRootURL, currentRecords: enrichedRecords)
        try writeRootIndex(for: workspace, records: enrichedRecords, okfRootURL: okfRootURL)
        try writeGroupIndexes(records: enrichedRecords, okfRootURL: okfRootURL)
        try writeBundleAbout(for: workspace, records: enrichedRecords, okfRootURL: okfRootURL)
        try writeEmptyContinuityIndexIfNeeded(for: workspace, okfRootURL: okfRootURL)
        try writeCourseWiki(for: workspace, records: enrichedRecords, okfRootURL: okfRootURL)
        try writeBundleManifest(for: workspace, records: enrichedRecords, okfRootURL: okfRootURL)

        if let event {
            try appendLogEntry(event, workspace: workspace, okfRootURL: okfRootURL)
        } else {
            try writeEmptyLogIfNeeded(workspace: workspace, okfRootURL: okfRootURL)
        }

        return enrichedRecords
    }

    private func createDirectoryStructure(at okfRootURL: URL) throws {
        try fileManager.createDirectory(at: okfRootURL, withIntermediateDirectories: true)

        for directoryName in managedDirectories + ["concepts", "student-notes", "canvas", "continuity", "wiki"] {
            try fileManager.createDirectory(
                at: okfRootURL.appendingPathComponent(directoryName, isDirectory: true),
                withIntermediateDirectories: true
            )
        }
    }

    private func enrich(_ record: CourseMaterialRecord, workspace: CourseWorkspace) -> CourseMaterialRecord {
        var enrichedRecord = record
        let fileURL = URL(fileURLWithPath: record.filePath)
        let classification = classify(fileURL)
        let conceptPath = conceptPath(for: fileURL, classification: classification)
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])

        enrichedRecord.relativePath = relativePath(for: fileURL, rootURL: workspace.rootFolderURL)
        enrichedRecord.okfConceptPath = conceptPath
        enrichedRecord.fileSizeBytes = resourceValues?.fileSize.map(Int64.init)
        enrichedRecord.contentHash = sha256HexDigest(for: fileURL)
        enrichedRecord.lastModifiedAt = resourceValues?.contentModificationDate
        enrichedRecord.pageCount = pageCount(for: fileURL)
        enrichedRecord.tags = Array(
            Set((record.tags ?? []) + classification.tags + [fileURL.pathExtension.lowercased()])
        )
        .filter { !$0.isEmpty }
        .sorted()
        enrichedRecord.ingestionState = CourseWorkspaceIngestionState.derived(
            textPreview: enrichedRecord.textPreview,
            sourceSnippets: enrichedRecord.sourceSnippets,
            pageCount: enrichedRecord.pageCount,
            okfConceptPath: enrichedRecord.okfConceptPath,
            tags: enrichedRecord.tags
        )

        return enrichedRecord
    }

    private func writeConceptDocument(
        for record: CourseMaterialRecord,
        workspace: CourseWorkspace,
        okfRootURL: URL
    ) throws {
        guard let conceptPath = record.okfConceptPath else { return }

        let fileURL = URL(fileURLWithPath: record.filePath)
        let conceptURL = okfRootURL.appendingPathComponent(conceptPath)
        let classification = classify(fileURL)
        let description = preferredDescription(for: record)
            ?? "\(record.fileName) in \(workspace.displayName)."
        let timestamp = record.lastModifiedAt ?? record.addedAt
        let preview = record.textPreview.map(markdownBlockquote) ?? "No text preview is available yet."
        let sourceSnippetsSection = sourceSnippetsMarkdown(for: record.sourceSnippets)
        let relativePath = record.relativePath ?? record.fileName
        let lastModifiedValue = record.lastModifiedAt.map { iso8601String(from: $0) }
        let pageLine = record.pageCount.map { "- Pages/slides: \($0)\n" } ?? ""
        let sizeLine = record.fileSizeBytes.map { "- Size: \($0) bytes\n" } ?? ""
        let hashLine = record.contentHash.map { "- SHA-256: `\($0)`\n" } ?? ""
        let sensitiveGuidance = classification.isSensitiveCoursework
            ? "\n# Coursework Guidance\n\nUse this source to teach the relevant ideas and rubric expectations. Do not directly complete graded work for the student.\n"
            : ""

        let text = """
        ---
        type: \(yamlString(classification.typeName))
        title: \(yamlString(record.fileName))
        description: \(yamlString(description))
        resource: \(yamlString(fileURL.absoluteString))
        okf_version: "0.1"
        tags: \(yamlList(record.tags ?? classification.tags))
        timestamp: \(yamlString(iso8601String(from: timestamp)))
        clicky_source_id: \(yamlString(record.id))
        clicky_relative_path: \(yamlString(relativePath))
        clicky_source_kind: \(yamlString(classification.typeName))
        clicky_ingestion_state: \(yamlString(record.ingestionState.rawValue))
        clicky_page_count: \(yamlOptionalInt(record.pageCount))
        clicky_content_hash: \(yamlOptionalString(record.contentHash))
        clicky_last_modified: \(yamlOptionalString(lastModifiedValue))
        ---

        # Source

        - Course: \(workspace.displayName)
        - Source kind: \(classification.typeName)
        - Original file: [\(record.fileName)](\(fileURL.absoluteString))
        - Relative path: `\(relativePath)`
        - Status: \(record.ingestionState.displayText)
        \(pageLine)\(sizeLine)\(hashLine)
        # Preview

        \(preview)

        # Source Snippets

        \(sourceSnippetsSection)

        # Course Use

        Clicky should use this concept as grounding context when the visible screen, student question, or related course files point to `\(record.fileName)`.
        \(sensitiveGuidance)
        # Citations

        [1] [Original course file](\(fileURL.absoluteString))
        """

        try writeTextIfChanged(text, to: conceptURL)
    }

    private func writeRootIndex(
        for workspace: CourseWorkspace,
        records: [CourseMaterialRecord],
        okfRootURL: URL
    ) throws {
        let groupLines = managedDirectories.map { directoryName in
            let count = records.filter { $0.okfConceptPath?.hasPrefix(directoryName + "/") == true }.count
            return "* [\(displayName(for: directoryName))](\(directoryName)/) - \(count) source\(count == 1 ? "" : "s")"
        }
        .joined(separator: "\n")
        let courseContextLines = """
        * [Course Wiki](wiki/) - learner mode, source map, and demo-ready tutor prompts
        * [Canvas](canvas/) - synced course dates and assignment context
        * [Current Work](continuity/) - latest worksheet or marked-up file Clicky noticed
        * [Student Notes](student-notes/) - saved Clicky drawings and study notes
        """

        let sourceLines = records.prefix(18).map { record in
            let conceptPath = record.okfConceptPath ?? "sources/\(record.fileName)"
            let description = preferredDescription(for: record) ?? record.relativePath ?? record.fileName
            return "* [\(record.fileName)](\(conceptPath)) - \(description)"
        }
        .joined(separator: "\n")

        let text = """
        ---
        okf_version: "0.1"
        type: \(yamlString("Course Bundle"))
        title: \(yamlString(workspace.displayName))
        description: \(yamlString("Local course memory generated by Clicky."))
        resource: \(yamlString(workspace.rootFolderURL.absoluteString))
        tags: \(yamlList(["course", "clicky", "student"]))
        timestamp: \(yamlString(iso8601String(from: Date())))
        clicky_workspace_id: \(yamlString(workspace.id))
        ---

        # Course Memory

        This is an OKF v0.1-style markdown bundle for \(workspace.displayName). It is generated beside the student's files so it can be read by Clicky, inspected by the student, and extended by future Canvas or tutor agents.

        # Source Groups

        \(groupLines)

        # Course Context

        \(courseContextLines)

        # Bundle Files

        * [About](about.md) - what this course-memory bundle contains and how agents should read it
        * [Manifest](manifest.json) - portable bundle metadata and source counts
        * [Log](log.md) - chronological course-memory updates

        # Active Sources

        \(sourceLines.isEmpty ? "No sources have been added yet." : sourceLines)
        """

        try writeTextIfChanged(text, to: okfRootURL.appendingPathComponent("index.md"))
    }

    private func writeBundleAbout(
        for workspace: CourseWorkspace,
        records: [CourseMaterialRecord],
        okfRootURL: URL
    ) throws {
        let sourceCountLine = "\(records.count) source\(records.count == 1 ? "" : "s")"
        let groupLines = managedDirectories.map { directoryName in
            let count = records.filter { $0.okfConceptPath?.hasPrefix(directoryName + "/") == true }.count
            return "- [\(displayName(for: directoryName))](\(directoryName)/index.md): \(count)"
        }
        .joined(separator: "\n")
        let topSourceLinks = records.prefix(6).map { record in
            let conceptPath = record.okfConceptPath ?? "sources/index.md"
            return "- [\(markdownInline(record.fileName))](\(conceptPath))"
        }
        .joined(separator: "\n")

        let text = """
        ---
        okf_version: "0.1"
        type: \(yamlString("Course Workspace Bundle"))
        title: \(yamlString("\(workspace.displayName) OKF Bundle"))
        description: \(yamlString("Portable Clicky course memory for this student-owned folder."))
        resource: \(yamlString("index.md"))
        tags: \(yamlList(["course", "clicky", "okf", "student"]))
        timestamp: \(yamlString(iso8601String(from: Date())))
        clicky_workspace_id: \(yamlString(workspace.id))
        clicky_source_count: \(records.count)
        ---

        # About This Course Memory

        This bundle is Clicky's local course memory for \(workspace.displayName). It keeps course context as markdown files with YAML frontmatter so students can inspect it in any editor and agents can consume it without a proprietary service.

        ## Shape

        - Concept files live at stable paths, and the path is the concept identity.
        - Every markdown entrypoint includes YAML frontmatter with at least `type`.
        - Links between markdown files describe source groups, Canvas context, current work, saved notes, and the learner-facing course wiki.
        - `index.md` files give progressive disclosure, while `log.md` records course-memory updates.

        ## Entry Points

        - [Course memory](index.md)
        - [Course wiki](wiki/index.md)
        - [Canvas context](canvas/index.md)
        - [Current work](continuity/index.md)
        - [Student notes](student-notes/index.md)
        - [Update log](log.md)
        - [Manifest](manifest.json)

        ## Source Groups

        \(groupLines)

        ## Current Sources

        \(sourceCountLine) indexed.

        \(topSourceLinks.isEmpty ? "No sources have been added yet." : topSourceLinks)

        ## Student Ownership

        This folder lives beside the student's course files. Deleting or moving the course folder moves the generated course memory with it.
        """

        try writeTextIfChanged(text, to: okfRootURL.appendingPathComponent("about.md"))
    }

    private func writeGroupIndexes(records: [CourseMaterialRecord], okfRootURL: URL) throws {
        for directoryName in managedDirectories {
            let groupRecords = records.filter { $0.okfConceptPath?.hasPrefix(directoryName + "/") == true }
            let lines = groupRecords.map { record in
                let fileName = URL(fileURLWithPath: record.okfConceptPath ?? record.fileName).lastPathComponent
                let description = preferredDescription(for: record) ?? record.relativePath ?? record.fileName
                return "* [\(record.fileName)](\(fileName)) - \(description)"
            }
            .joined(separator: "\n")
            let title = displayName(for: directoryName)
            let text = """
            ---
            okf_version: "0.1"
            type: \(yamlString("Course Source Group"))
            title: \(yamlString(title))
            description: \(yamlString("\(title) generated from this course workspace."))
            resource: \(yamlString(directoryName + "/"))
            tags: \(yamlList(["course", "clicky", "index", directoryName]))
            timestamp: \(yamlString(iso8601String(from: Date())))
            ---

            # \(title)

            \(lines.isEmpty ? "No sources in this group yet." : lines)
            """

            try writeTextIfChanged(text, to: okfRootURL.appendingPathComponent("\(directoryName)/index.md"))
        }
    }

    private func writeEmptyContinuityIndexIfNeeded(for workspace: CourseWorkspace, okfRootURL: URL) throws {
        let continuityURL = okfRootURL
            .appendingPathComponent("continuity", isDirectory: true)
            .appendingPathComponent("index.md")
        guard !fileManager.fileExists(atPath: continuityURL.path) else { return }

        let text = """
        ---
        okf_version: "0.1"
        type: \(yamlString("Current Work"))
        title: \(yamlString("\(workspace.displayName) Current Work"))
        description: \(yamlString("Latest worksheet or marked-up course file Clicky noticed."))
        resource: \(yamlString("continuity/"))
        tags: \(yamlList(["course", "clicky", "current-work"]))
        timestamp: \(yamlString(iso8601String(from: Date())))
        ---

        # Current Work

        Clicky has not noticed a recently updated worksheet or marked-up course file yet.
        """

        try writeTextIfChanged(text, to: continuityURL)
    }

    private func writeBundleManifest(
        for workspace: CourseWorkspace,
        records: [CourseMaterialRecord],
        okfRootURL: URL
    ) throws {
        let manifest = CourseOKFBundleManifest(
            okfVersion: "0.1",
            bundleType: "course-workspace",
            courseID: workspace.id,
            courseTitle: workspace.displayName,
            rootResource: workspace.rootFolderURL.absoluteString,
            generatedAt: iso8601String(from: Date()),
            sourceCount: records.count,
            studentNoteCount: studentNoteCount(okfRootURL: okfRootURL),
            groupCounts: Dictionary(uniqueKeysWithValues: managedDirectories.map { directoryName in
                (
                    directoryName,
                    records.filter { $0.okfConceptPath?.hasPrefix(directoryName + "/") == true }.count
                )
            }),
            entrypoints: [
                "index.md",
                "about.md",
                "wiki/index.md",
                "log.md",
                "canvas/index.md",
                "continuity/index.md",
                "student-notes/index.md"
            ] + managedDirectories.map { "\($0)/index.md" },
            sources: records.map { sourceManifestEntry(for: $0) }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)
        let manifestURL = okfRootURL.appendingPathComponent("manifest.json")
        if let existingData = try? Data(contentsOf: manifestURL),
           existingData == data {
            return
        }

        try data.write(to: manifestURL, options: .atomic)
    }

    private func writeCourseWiki(
        for workspace: CourseWorkspace,
        records: [CourseMaterialRecord],
        okfRootURL: URL
    ) throws {
        let learnerProfile = learnerProfileValues(for: workspace)
        let learnerMode = learnerProfile["learner_mode"] ?? "Course tutor"
        let learnerSummary = learnerProfile["learner_mode_summary"] ?? "source-grounded, concise support"
        let tutorContract = learnerProfile["live_tutor_contract"] ?? "answer from visible screen content and local course sources"
        let opusFocus = learnerProfile["opus_execution_focus"] ?? "Answer from the course source and visible screen"
        let sourceStrategy = learnerProfile["opus_execution_source_strategy"] ?? "use local course folder sources first"
        let checkpoint = learnerProfile["opus_execution_checkpoint"] ?? "offer a quick checkpoint when useful"
        let canvasCourse = learnerProfile["canvas_course_name"] ?? "not connected"
        let canvasPriority = learnerProfile["canvas_priority"] ?? "Canvas is not connected"
        let canvasGradeSignal = learnerProfile["canvas_grade_signal"] ?? "grades not synced yet"
        let canvasResourceSignal = learnerProfile["canvas_resource_signal"] ?? "materials not connected"
        let sourceCountLine = "\(records.count) source\(records.count == 1 ? "" : "s") indexed"
        let sourceSections = managedDirectories
            .map { courseWikiSourceSection(directoryName: $0, records: records) }
            .joined(separator: "\n\n")
        let topSources = records.prefix(8).map { record in
            let conceptPath = record.okfConceptPath.map { "../\($0)" } ?? "../sources/"
            let description = preferredDescription(for: record) ?? record.relativePath ?? record.fileName
            let status = record.ingestionState.displayText
            return "- [\(markdownInline(record.fileName))](\(conceptPath)) - \(markdownInline(description)) (\(status))"
        }
        .joined(separator: "\n")

        let text = """
        ---
        okf_version: "0.1"
        type: \(yamlString("Course Wiki"))
        title: \(yamlString("\(workspace.displayName) Course Wiki"))
        description: \(yamlString("Student-facing Clicky course map and tutor handoff."))
        resource: \(yamlString("wiki/index.md"))
        tags: \(yamlList(["course", "clicky", "wiki", "learner"]))
        timestamp: \(yamlString(iso8601String(from: Date())))
        clicky_workspace_id: \(yamlString(workspace.id))
        clicky_source_count: \(records.count)
        ---

        # Course Wiki

        This is Clicky's local course wiki for \(workspace.displayName). It is generated inside the course workspace so the student can inspect what Clicky knows without seeing retrieval or agent machinery.

        ## Tutor Handoff

        - Learner mode: \(learnerMode)
        - Learner summary: \(learnerSummary)
        - Live tutor contract: \(tutorContract)
        - Opus focus: \(opusFocus)
        - Source strategy: \(sourceStrategy)
        - Checkpoint cadence: \(checkpoint)

        ## Canvas And Course Signals

        - Canvas course: \(canvasCourse)
        - Course priority: \(canvasPriority)
        - Grade signal: \(canvasGradeSignal)
        - Resource map: \(canvasResourceSignal)

        ## Ask Clicky

        - "What is going on here?"
        - "Connect this to the earlier lecture."
        - "Quiz me on this slide."
        - "Draw the flow."
        - "What should I focus on for the next exam?"

        ## Source Map

        \(sourceCountLine). Clicky should prefer these course sources over generic model knowledge.

        \(sourceSections)

        ## Top Sources

        \(topSources.isEmpty ? "No course sources have been added yet." : topSources)

        ## Related Bundle Files

        - [Course memory index](../index.md)
        - [About this bundle](../about.md)
        - [Current work](../continuity/index.md)
        - [Student notes](../student-notes/index.md)
        - [Bundle manifest](../manifest.json)
        """

        try writeTextIfChanged(
            text,
            to: okfRootURL
                .appendingPathComponent("wiki", isDirectory: true)
                .appendingPathComponent("index.md")
        )
    }

    private func courseWikiSourceSection(directoryName: String, records: [CourseMaterialRecord]) -> String {
        let groupRecords = records.filter { $0.okfConceptPath?.hasPrefix(directoryName + "/") == true }
        let lines = groupRecords.prefix(8).map { record in
            let conceptPath = record.okfConceptPath.map { "../\($0)" } ?? "../\(directoryName)/"
            let description = preferredDescription(for: record) ?? record.relativePath ?? record.fileName
            let pageText = record.pageCount.map { " · \($0) page\($0 == 1 ? "" : "s")" } ?? ""
            return "- [\(markdownInline(record.fileName))](\(conceptPath)) - \(markdownInline(description))\(pageText)"
        }
        .joined(separator: "\n")
        let title = displayName(for: directoryName)

        return """
        ### \(title)

        \(lines.isEmpty ? "No \(title.lowercased()) added yet." : lines)
        """
    }

    private func learnerProfileValues(for workspace: CourseWorkspace) -> [String: String] {
        let learnerURL = workspace.workspaceFolderURL.appendingPathComponent("learner.md")
        guard let text = try? String(contentsOf: learnerURL, encoding: .utf8) else {
            return [:]
        }

        return frontmatterValues(from: text)
    }

    private func frontmatterValues(from text: String) -> [String: String] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.first == "---" else { return [:] }

        var values: [String: String] = [:]
        for line in lines.dropFirst() {
            guard line != "---" else { break }
            guard let separatorIndex = line.firstIndex(of: ":") else { continue }

            let key = line[..<separatorIndex]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let valueStartIndex = line.index(after: separatorIndex)
            let value = line[valueStartIndex...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !value.isEmpty, value != "null" else { continue }

            values[key] = unquotedYAMLScalar(value)
        }

        return values
    }

    private func unquotedYAMLScalar(_ value: String) -> String {
        var text = value
        if text.hasPrefix("\""), text.hasSuffix("\""), text.count >= 2 {
            text.removeFirst()
            text.removeLast()
        }

        return text
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private func studentNoteCount(okfRootURL: URL) -> Int {
        let notesURL = okfRootURL.appendingPathComponent("student-notes", isDirectory: true)
        guard let enumerator = fileManager.enumerator(
            at: notesURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        return enumerator
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension.lowercased() == "md" && $0.lastPathComponent != "index.md" }
            .count
    }

    private func writeEmptyLogIfNeeded(workspace: CourseWorkspace, okfRootURL: URL) throws {
        let logURL = okfRootURL.appendingPathComponent("log.md")
        guard !fileManager.fileExists(atPath: logURL.path) else { return }

        try writeTextIfChanged(
            logHeader(workspace: workspace)
                + "\nNo course changes have been recorded yet.\n",
            to: logURL
        )
    }

    private func sourceManifestEntry(for record: CourseMaterialRecord) -> CourseOKFSourceManifestEntry {
        let fileURL = URL(fileURLWithPath: record.filePath)
        let classification = classify(fileURL)

        return CourseOKFSourceManifestEntry(
            id: record.id,
            title: record.fileName,
            sourceType: classification.typeName,
            relativePath: record.relativePath ?? record.fileName,
            resource: fileURL.absoluteString,
            okfPath: record.okfConceptPath,
            ingestionState: record.ingestionState.rawValue,
            displayState: record.ingestionState.displayText,
            pageCount: record.pageCount,
            fileSizeBytes: record.fileSizeBytes,
            contentHash: record.contentHash,
            lastModifiedAt: record.lastModifiedAt.map { iso8601String(from: $0) },
            tags: record.tags ?? classification.tags,
            snippetCount: record.sourceSnippets?.count ?? 0
        )
    }

    private func appendLogEntry(_ event: String, workspace: CourseWorkspace, okfRootURL: URL) throws {
        let logURL = okfRootURL.appendingPathComponent("log.md")
        let dayString = iso8601DayString(from: Date())
        let heading = "## \(dayString)"
        let entry = "* **Update**: \(event)"
        let defaultHeader = logHeader(workspace: workspace)
        var existingText = (try? String(contentsOf: logURL, encoding: .utf8)) ?? defaultHeader

        if existingText.contains(entry) {
            return
        }

        if existingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || existingText.trimmingCharacters(in: .whitespacesAndNewlines) == "# Course Memory Log\n\nNo course changes have been recorded yet." {
            existingText = defaultHeader
        }

        if let headingRange = existingText.range(of: heading + "\n") {
            existingText.insert(contentsOf: "\(entry)\n", at: headingRange.upperBound)
        } else if let headerRange = existingText.range(of: defaultHeader) {
            existingText.insert(contentsOf: "\(heading)\n\(entry)\n\n", at: headerRange.upperBound)
        } else {
            existingText = "\(defaultHeader)\(heading)\n\(entry)\n\n\(existingText)"
        }

        try writeTextIfChanged(existingText, to: logURL)
    }

    private func logHeader(workspace: CourseWorkspace) -> String {
        """
        ---
        okf_version: "0.1"
        type: \(yamlString("Course Memory Log"))
        title: \(yamlString("\(workspace.displayName) Updates"))
        description: \(yamlString("Chronological updates to this Clicky course memory bundle."))
        resource: \(yamlString("log.md"))
        tags: \(yamlList(["course", "clicky", "log"]))
        timestamp: \(yamlString(iso8601String(from: workspace.createdAt)))
        ---

        # Course Memory Log

        """
    }

    private func removeStaleConceptDocuments(okfRootURL: URL, currentRecords: [CourseMaterialRecord]) throws {
        let currentConceptPaths = Set(currentRecords.compactMap(\.okfConceptPath))

        for directoryName in managedDirectories {
            let directoryURL = okfRootURL.appendingPathComponent(directoryName, isDirectory: true)
            guard let enumerator = fileManager.enumerator(
                at: directoryURL,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for case let fileURL as URL in enumerator {
                guard fileURL.pathExtension == "md", fileURL.lastPathComponent != "index.md" else { continue }
                let relativePath = "\(directoryName)/\(fileURL.lastPathComponent)"
                if !currentConceptPaths.contains(relativePath) {
                    try fileManager.removeItem(at: fileURL)
                }
            }
        }
    }

    private func classify(_ fileURL: URL) -> CourseMaterialClassification {
        let name = fileURL.deletingPathExtension().lastPathComponent.lowercased()

        if containsAny(["exam", "midterm", "final", "quiz"], in: name) {
            return CourseMaterialClassification(
                directoryName: "exams",
                typeName: "Course Exam",
                tags: ["course", "exam", "quiz", "assessment"],
                isSensitiveCoursework: true
            )
        }

        if containsAny(["assignment", "homework", "hw", "problem-set", "pset", "project", "lab"], in: name) {
            return CourseMaterialClassification(
                directoryName: "assignments",
                typeName: "Course Assignment",
                tags: ["course", "assignment", "assessment"],
                isSensitiveCoursework: true
            )
        }

        if containsAny(["lecture", "lec", "slide", "slides", "week", "class", "session"], in: name) {
            return CourseMaterialClassification(
                directoryName: "lectures",
                typeName: "Course Lecture",
                tags: ["course", "lecture", "slides"],
                isSensitiveCoursework: false
            )
        }

        if containsAny(["reading", "paper", "chapter", "article", "textbook", "book"], in: name) {
            return CourseMaterialClassification(
                directoryName: "readings",
                typeName: "Course Reading",
                tags: ["course", "reading"],
                isSensitiveCoursework: false
            )
        }

        return CourseMaterialClassification(
            directoryName: "sources",
            typeName: "Course Source",
            tags: ["course", "source"],
            isSensitiveCoursework: false
        )
    }

    private func containsAny(_ candidates: [String], in text: String) -> Bool {
        candidates.contains { text.contains($0) }
    }

    private func conceptPath(
        for fileURL: URL,
        classification: CourseMaterialClassification
    ) -> String {
        let baseSlug = slug(for: fileURL.deletingPathExtension().lastPathComponent)
        let suffix = stableShortIdentifier(for: fileURL.path)
        return "\(classification.directoryName)/\(baseSlug)-\(suffix).md"
    }

    private func slug(for text: String) -> String {
        let allowed = CharacterSet.alphanumerics
        let scalars = text.lowercased().unicodeScalars.map { scalar in
            allowed.contains(scalar) ? Character(scalar) : "-"
        }
        let collapsed = String(scalars)
            .split(separator: "-")
            .joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return collapsed.isEmpty ? "source" : collapsed
    }

    private func stableShortIdentifier(for text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    private func relativePath(for fileURL: URL, rootURL: URL) -> String {
        let rootPath = rootURL.standardizedFileURL.path + "/"
        let filePath = fileURL.standardizedFileURL.path
        guard filePath.hasPrefix(rootPath) else { return fileURL.lastPathComponent }
        return String(filePath.dropFirst(rootPath.count))
    }

    private func pageCount(for fileURL: URL) -> Int? {
        guard fileURL.pathExtension.lowercased() == "pdf" else { return nil }
        return PDFDocument(url: fileURL)?.pageCount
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

    private func preferredDescription(for record: CourseMaterialRecord) -> String? {
        if let firstSnippet = record.sourceSnippets?.first {
            return "\(firstSnippet.locationLabel): \(firstSentence(in: firstSnippet.text))"
        }

        return record.textPreview.flatMap { firstSentence(in: $0) }
    }

    private func sourceSnippetsMarkdown(for sourceSnippets: [CourseSourceSnippet]?) -> String {
        guard let sourceSnippets, !sourceSnippets.isEmpty else {
            return "No page-level snippets are available yet."
        }

        return sourceSnippets.prefix(8).map { sourceSnippet in
            "- **\(sourceSnippet.locationLabel)**: \(firstSentence(in: sourceSnippet.text))"
        }
        .joined(separator: "\n")
    }

    private func firstSentence(in text: String) -> String {
        let trimmedText = text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return "Course source." }

        if let sentenceEnd = trimmedText.firstIndex(where: { ".!?".contains($0) }) {
            return String(trimmedText[...sentenceEnd])
        }

        if trimmedText.count <= 160 {
            return trimmedText
        }

        let endIndex = trimmedText.index(trimmedText.startIndex, offsetBy: 160)
        return String(trimmedText[..<endIndex]) + "..."
    }

    private func markdownBlockquote(_ text: String) -> String {
        text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { "> \($0)" }
            .joined(separator: "\n")
    }

    private func markdownInline(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
            .replacingOccurrences(of: "\n", with: " ")
    }

    private func writeTextIfChanged(_ text: String, to fileURL: URL) throws {
        try fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        if let existingText = try? String(contentsOf: fileURL, encoding: .utf8),
           existingText == text {
            return
        }

        try text.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    private func yamlString(_ value: String) -> String {
        let escapedValue = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
        return "\"\(escapedValue)\""
    }

    private func yamlOptionalString(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return "null" }
        return yamlString(value)
    }

    private func yamlOptionalInt(_ value: Int?) -> String {
        value.map(String.init) ?? "null"
    }

    private func yamlList(_ values: [String]) -> String {
        let uniqueValues = Array(Set(values.filter { !$0.isEmpty })).sorted()
        return "[\(uniqueValues.joined(separator: ", "))]"
    }

    private func iso8601String(from date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private func iso8601DayString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func displayName(for directoryName: String) -> String {
        switch directoryName {
        case "lectures":
            return "Lectures"
        case "readings":
            return "Readings"
        case "assignments":
            return "Assignments"
        case "exams":
            return "Exams"
        default:
            return "Sources"
        }
    }
}

private struct CourseMaterialClassification {
    let directoryName: String
    let typeName: String
    let tags: [String]
    let isSensitiveCoursework: Bool
}

private struct CourseOKFBundleManifest: Encodable {
    let okfVersion: String
    let bundleType: String
    let courseID: String
    let courseTitle: String
    let rootResource: String
    let generatedAt: String
    let sourceCount: Int
    let studentNoteCount: Int
    let groupCounts: [String: Int]
    let entrypoints: [String]
    let sources: [CourseOKFSourceManifestEntry]

    enum CodingKeys: String, CodingKey {
        case okfVersion = "okf_version"
        case bundleType = "bundle_type"
        case courseID = "course_id"
        case courseTitle = "course_title"
        case rootResource = "root_resource"
        case generatedAt = "generated_at"
        case sourceCount = "source_count"
        case studentNoteCount = "student_note_count"
        case groupCounts = "group_counts"
        case entrypoints
        case sources
    }
}

private struct CourseOKFSourceManifestEntry: Encodable {
    let id: String
    let title: String
    let sourceType: String
    let relativePath: String
    let resource: String
    let okfPath: String?
    let ingestionState: String
    let displayState: String
    let pageCount: Int?
    let fileSizeBytes: Int64?
    let contentHash: String?
    let lastModifiedAt: String?
    let tags: [String]
    let snippetCount: Int

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case sourceType = "source_type"
        case relativePath = "relative_path"
        case resource
        case okfPath = "okf_path"
        case ingestionState = "ingestion_state"
        case displayState = "display_state"
        case pageCount = "page_count"
        case fileSizeBytes = "file_size_bytes"
        case contentHash = "content_hash"
        case lastModifiedAt = "last_modified_at"
        case tags
        case snippetCount = "snippet_count"
    }
}
