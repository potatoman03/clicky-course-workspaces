//
//  CourseMemoryReader.swift
//  leanring-buddy
//
//  Reads the local course-memory bundle for grounded tutor prompts.
//

import Foundation

struct CourseMemoryReadContext {
    let learnerProfileText: String
    let sourceMemoryText: String
    let primarySourceSummary: String?
    let recalledStudentNoteSourceCard: CourseSourceCard?
}

struct CourseMemoryReader {
    private let maxLearnerProfileCharacters = 3_600
    private let maxConceptCharacters = 1_200
    private let maxStudentNoteCharacters = 900
    private let maxStudentNoteCount = 4
    private let maxTotalSourceCharacters = 5_600

    func readContext(
        workspace: CourseWorkspace,
        materialRecords: [CourseMaterialRecord],
        retrievalText: String
    ) -> CourseMemoryReadContext {
        let learnerProfileText = readLearnerProfile(workspace: workspace)
        let conceptSnippets = materialRecords.compactMap { conceptSnippet(for: $0, workspace: workspace) }
        let studentNoteSnippets = readStudentNoteSnippets(
            workspace: workspace,
            retrievalText: retrievalText
        )
        let sourceMemoryText = boundedSourceMemoryText(from: conceptSnippets + studentNoteSnippets)

        return CourseMemoryReadContext(
            learnerProfileText: learnerProfileText,
            sourceMemoryText: sourceMemoryText.isEmpty ? "- No course memory snippets are ready yet." : sourceMemoryText,
            primarySourceSummary: conceptSnippets.first?.sourceCardSummary,
            recalledStudentNoteSourceCard: studentNoteSnippets.first?.sourceCard
        )
    }

    func sourceCardSummary(
        for materialRecord: CourseMaterialRecord,
        workspace: CourseWorkspace
    ) -> String? {
        conceptSnippet(for: materialRecord, workspace: workspace)?.sourceCardSummary
    }

    private func readLearnerProfile(workspace: CourseWorkspace) -> String {
        let learnerURL = workspace.workspaceFolderURL.appendingPathComponent("learner.md")
        let legacyProfileURL = workspace.workspaceFolderURL.appendingPathComponent("learner-profile.md")
        let profileURL = FileManager.default.fileExists(atPath: learnerURL.path) ? learnerURL : legacyProfileURL
        guard let text = try? String(contentsOf: profileURL, encoding: .utf8) else {
            return "- Preferred style: unknown\n- Answer length: concise"
        }

        let bodyText = stripFrontmatter(from: text)
        let trimmedText = normalizedWhitespace(bodyText)
        guard !trimmedText.isEmpty else {
            return "- Preferred style: unknown\n- Answer length: concise"
        }

        return limited(trimmedText, maxCharacters: maxLearnerProfileCharacters)
    }

    private func readStudentNoteSnippets(
        workspace: CourseWorkspace,
        retrievalText: String
    ) -> [CourseMemoryConceptSnippet] {
        let notesURL = workspace.workspaceFolderURL
            .appendingPathComponent("okf", isDirectory: true)
            .appendingPathComponent("student-notes", isDirectory: true)
        guard let enumerator = FileManager.default.enumerator(
            at: notesURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let noteURLs = enumerator
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "md" && $0.lastPathComponent != "index.md" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
        let retrievalTokens = memorySearchTokens(in: retrievalText)
        let retrievalTextLowercased = retrievalText.lowercased()

        let rankedSnippets = noteURLs.enumerated().compactMap { recencyIndex, noteURL -> CourseMemoryRankedSnippet? in
            guard let noteText = try? String(contentsOf: noteURL, encoding: .utf8) else { return nil }

            let frontmatter = parseFrontmatter(from: noteText)
            let bodyText = stripFrontmatter(from: noteText)
            let normalizedBody = normalizedWhitespace(bodyText)
            guard !normalizedBody.isEmpty else { return nil }

            let title = frontmatter["title"] ?? noteURL.deletingPathExtension().lastPathComponent
            let description = frontmatter["description"] ?? "Saved Clicky drawing note."
            let noteKind = meaningfulFrontmatterValue(frontmatter["clicky_note_kind"]) ?? "visual note"
            let artifactTitle = meaningfulFrontmatterValue(frontmatter["clicky_artifact_title"])
            let checkpointPrompt = meaningfulFrontmatterValue(frontmatter["clicky_checkpoint_prompt"])
            let checkpointHint = meaningfulFrontmatterValue(frontmatter["clicky_checkpoint_hint"])
            let checkpointAnswer = meaningfulFrontmatterValue(frontmatter["clicky_checkpoint_answer"])
            let sourceTitle = meaningfulFrontmatterValue(frontmatter["clicky_source_title"])
            let sourceLocation = meaningfulFrontmatterValue(frontmatter["clicky_source_location"])
            let sourcePath = meaningfulFrontmatterValue(frontmatter["clicky_source_path"])
            let sourceRelevance = meaningfulFrontmatterValue(frontmatter["clicky_source_relevance"])
            let sourceQuote = meaningfulFrontmatterValue(frontmatter["clicky_source_quote"])
            let supportingSourceTitle = meaningfulFrontmatterValue(frontmatter["clicky_supporting_source_title"])
            let supportingSourceLocation = meaningfulFrontmatterValue(frontmatter["clicky_supporting_source_location"])
            let supportingSourcePreview = meaningfulFrontmatterValue(frontmatter["clicky_supporting_source_preview"])
            let markCount = meaningfulFrontmatterValue(frontmatter["clicky_mark_count"])
                .map { "\($0) marks" }
            let whiteboardSteps = meaningfulFrontmatterValue(frontmatter["clicky_whiteboard_steps"])
                .flatMap { Int($0) }
                .flatMap { $0 > 0 ? "\($0) whiteboard steps" : nil }
            let learnerProfile = meaningfulFrontmatterValue(frontmatter["clicky_learner_profile"])
            let sourceText = sourceTitle.map { sourceTitle -> String in
                if let sourceLocation {
                    return "\(sourceTitle), \(sourceLocation)"
                }
                return sourceTitle
            }
            let supportingSourceText = supportingSourceTitle.map { title -> String in
                if let supportingSourceLocation {
                    return "\(title), \(supportingSourceLocation)"
                }
                return title
            }
            let metadataBits = [
                "student-notes/\(noteURL.lastPathComponent)",
                noteKind,
                artifactTitle.map { "artifact: \($0)" },
                checkpointPrompt.map { "checkpoint: \($0)" },
                checkpointHint.map { "hint: \($0)" },
                checkpointAnswer.map { "answer: \($0)" },
                markCount,
                whiteboardSteps,
                sourceText.map { "source: \($0)" },
                sourceRelevance.map { "why source: \($0)" },
                sourceQuote.map { "matched: \($0)" },
                supportingSourceText.map { "connects to: \($0)" },
                supportingSourcePreview.map { "support preview: \($0)" },
                learnerProfile.map { "learner: \($0)" }
            ]
                .compactMap { $0 }
                .joined(separator: " · ")
            let snippet = CourseMemoryConceptSnippet(
                title: title,
                metadata: metadataBits,
                description: description,
                body: limited(normalizedBody, maxCharacters: maxStudentNoteCharacters),
                sourceCard: studentNoteSourceCard(
                    noteURL: noteURL,
                    title: title,
                    description: description,
                    noteKind: noteKind,
                    artifactTitle: artifactTitle,
                    checkpointPrompt: checkpointPrompt,
                    sourceTitle: sourceTitle,
                    sourceLocation: sourceLocation,
                    sourcePath: sourcePath,
                    sourceRelevance: sourceRelevance,
                    sourceQuote: sourceQuote,
                    supportingSourceTitle: supportingSourceTitle,
                    supportingSourceLocation: supportingSourceLocation,
                    supportingSourcePreview: supportingSourcePreview,
                    previewText: limited(normalizedBody, maxCharacters: maxStudentNoteCharacters)
                )
            )

            let matchedTokenCount = studentNoteMatchedTokenCount(
                snippet: snippet,
                retrievalTokens: retrievalTokens
            )

            return CourseMemoryRankedSnippet(
                snippet: snippet,
                score: studentNoteRelevanceScore(
                    snippet: snippet,
                    noteKind: noteKind,
                    matchedTokenCount: matchedTokenCount,
                    hasRetrievalTokens: !retrievalTokens.isEmpty,
                    retrievalTextLowercased: retrievalTextLowercased
                ),
                matchedTokenCount: matchedTokenCount,
                recencyIndex: recencyIndex
            )
        }

        let sortedSnippets = rankedSnippets.sorted { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.recencyIndex < rhs.recencyIndex
        }

        let selectedSnippets: [CourseMemoryRankedSnippet]
        if retrievalTokens.isEmpty {
            selectedSnippets = Array(sortedSnippets.prefix(maxStudentNoteCount))
        } else if sortedSnippets.contains(where: { $0.matchedTokenCount > 0 }) {
            selectedSnippets = Array(sortedSnippets.filter { $0.matchedTokenCount > 0 }.prefix(maxStudentNoteCount))
        } else {
            selectedSnippets = Array(sortedSnippets.filter { $0.score > 0 }.prefix(maxStudentNoteCount))
        }

        return selectedSnippets.map(\.snippet)
    }

    private func studentNoteSourceCard(
        noteURL: URL,
        title: String,
        description: String,
        noteKind: String,
        artifactTitle: String?,
        checkpointPrompt: String?,
        sourceTitle: String?,
        sourceLocation: String?,
        sourcePath: String?,
        sourceRelevance: String?,
        sourceQuote: String?,
        supportingSourceTitle: String?,
        supportingSourceLocation: String?,
        supportingSourcePreview: String?,
        previewText: String
    ) -> CourseSourceCard {
        let displayTitle = artifactTitle ?? title
        let isCheckpoint = noteKind == CourseLearningArtifactKind.checkpoint.rawValue
        let sourceDescription = sourceTitle.map { sourceTitle -> String in
            if let sourceLocation {
                return "Saved from \(sourceTitle), \(sourceLocation)"
            }
            return "Saved from \(sourceTitle)"
        }
        let subtitle = sourceDescription ?? description
        let relevanceReason = sourceRelevance.map {
            "This saved \(isCheckpoint ? "checkpoint" : "student note") matched the current question. Original source match: \($0)"
        } ?? "This saved \(isCheckpoint ? "checkpoint" : "student note") matched the current question."
        let supportingSource: CourseSupportingSource?
        if let sourceTitle {
            supportingSource = CourseSupportingSource(
                title: sourceTitle,
                subtitle: sourceRelevance ?? "Original course source for this saved student memory.",
                filePath: sourcePath,
                locationText: sourceLocation,
                previewText: sourceQuote ?? supportingSourcePreview
            )
        } else if let supportingSourceTitle {
            supportingSource = CourseSupportingSource(
                title: supportingSourceTitle,
                subtitle: "Related source saved with this student note.",
                filePath: nil,
                locationText: supportingSourceLocation,
                previewText: supportingSourcePreview
            )
        } else {
            supportingSource = nil
        }

        return CourseSourceCard(
            id: "student-note:\(noteURL.lastPathComponent)",
            eyebrow: isCheckpoint ? "Saved Checkpoint" : "Saved Note",
            title: displayTitle,
            subtitle: subtitle,
            relevanceReason: relevanceReason,
            quotedPhrase: checkpointPrompt ?? sourceQuote,
            filePath: noteURL.path,
            thumbnailPath: nil,
            previewHighlightRegion: nil,
            previewText: previewText,
            locationText: isCheckpoint ? "checkpoint" : "student note",
            confidenceText: "Memory",
            supportingSource: supportingSource
        )
    }

    private func conceptSnippet(
        for record: CourseMaterialRecord,
        workspace: CourseWorkspace
    ) -> CourseMemoryConceptSnippet? {
        guard let okfConceptPath = record.okfConceptPath else {
            return fallbackSnippet(for: record)
        }

        let conceptURL = workspace.workspaceFolderURL
            .appendingPathComponent("okf", isDirectory: true)
            .appendingPathComponent(okfConceptPath)
        guard let conceptText = try? String(contentsOf: conceptURL, encoding: .utf8) else {
            return fallbackSnippet(for: record)
        }

        let frontmatter = parseFrontmatter(from: conceptText)
        let bodyText = stripFrontmatter(from: conceptText)
        let normalizedBody = normalizedWhitespace(bodyText)
        let title = frontmatter["title"] ?? record.fileName
        let description = frontmatter["description"] ?? record.textPreview
        let tags = record.tags?.joined(separator: ", ") ?? frontmatter["tags"]
        let pageText = record.pageCount.map { "\($0) pages/slides" }
        let sourceKind = meaningfulFrontmatterValue(frontmatter["clicky_source_kind"])
        let ingestionState = meaningfulFrontmatterValue(frontmatter["clicky_ingestion_state"])
            .map { "state: \($0)" }
        let relativePath = meaningfulFrontmatterValue(frontmatter["clicky_relative_path"])
            ?? record.relativePath
        let contentHash = meaningfulFrontmatterValue(frontmatter["clicky_content_hash"])
            .map { "sha256: \(shortHash($0))" }
        let metadataBits = [
            relativePath,
            okfConceptPath,
            sourceKind,
            ingestionState,
            pageText,
            contentHash,
            tags.map { "tags: \($0)" }
        ]
            .compactMap { $0 }
            .joined(separator: " · ")

        return CourseMemoryConceptSnippet(
            title: title,
            metadata: metadataBits,
            description: description,
            body: limited(normalizedBody, maxCharacters: maxConceptCharacters),
            sourceCard: nil
        )
    }

    private func fallbackSnippet(for record: CourseMaterialRecord) -> CourseMemoryConceptSnippet? {
        let primarySourceSnippet = record.sourceSnippets?.first
        let preview = primarySourceSnippet?.text ?? record.textPreview
        guard let preview, !preview.isEmpty else { return nil }
        let tags = record.tags?.joined(separator: ", ")
        let metadataBits = [
            record.relativePath ?? record.fileName,
            primarySourceSnippet?.locationLabel,
            record.pageCount.map { "\($0) pages/slides" },
            tags.map { "tags: \($0)" }
        ]
            .compactMap { $0 }
            .joined(separator: " · ")

        return CourseMemoryConceptSnippet(
            title: record.fileName,
            metadata: metadataBits,
            description: nil,
            body: limited(preview, maxCharacters: maxConceptCharacters),
            sourceCard: nil
        )
    }

    private func boundedSourceMemoryText(from snippets: [CourseMemoryConceptSnippet]) -> String {
        var remainingCharacters = maxTotalSourceCharacters
        var renderedSnippets: [String] = []

        for (index, snippet) in snippets.enumerated() {
            let renderedSnippet = snippet.rendered(index: index + 1)
            guard remainingCharacters > 0 else { break }

            let boundedSnippet = limited(renderedSnippet, maxCharacters: remainingCharacters)
            renderedSnippets.append(boundedSnippet)
            remainingCharacters -= boundedSnippet.count
        }

        return renderedSnippets.joined(separator: "\n\n")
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

    private func stripFrontmatter(from text: String) -> String {
        guard text.hasPrefix("---") else { return text }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        var didFindClosingFence = false
        var bodyLines: [Substring] = []

        for line in lines.dropFirst() {
            if !didFindClosingFence {
                if line == "---" {
                    didFindClosingFence = true
                }
                continue
            }

            bodyLines.append(line)
        }

        let strippedText = bodyLines.joined(separator: "\n")
        return strippedText.isEmpty ? text : strippedText
    }

    private func normalizedWhitespace(_ text: String) -> String {
        text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func memorySearchTokens(in text: String) -> [String] {
        let stopwords: Set<String> = [
            "about", "again", "also", "clicky", "course", "from", "going", "here",
            "into", "just", "like", "this", "that", "there", "what", "when", "where",
            "which", "with", "would", "could", "should", "please", "tell", "show",
            "explain", "quiz", "rule"
        ]

        let tokens = text
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { token in
                (token.count >= 3 || Int(token) != nil) && !stopwords.contains(token)
            }

        return Array(Set(tokens))
    }

    private func studentNoteRelevanceScore(
        snippet: CourseMemoryConceptSnippet,
        noteKind: String,
        matchedTokenCount: Int,
        hasRetrievalTokens: Bool,
        retrievalTextLowercased: String
    ) -> Int {
        var score = matchedTokenCount

        if retrievalTextLowercased.contains("quiz")
            || retrievalTextLowercased.contains("checkpoint")
            || retrievalTextLowercased.contains("check me") {
            score += !hasRetrievalTokens && noteKind == CourseLearningArtifactKind.checkpoint.rawValue ? 3 : 0
        }

        if retrievalTextLowercased.contains("saved")
            || retrievalTextLowercased.contains("note")
            || retrievalTextLowercased.contains("earlier")
            || retrievalTextLowercased.contains("remember") {
            score += 2
        }

        return score
    }

    private func studentNoteMatchedTokenCount(
        snippet: CourseMemoryConceptSnippet,
        retrievalTokens: [String]
    ) -> Int {
        let searchableText = [
            snippet.title,
            snippet.metadata,
            snippet.description,
            snippet.body
        ]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()

        return retrievalTokens.reduce(0) { partialResult, token in
            partialResult + (searchableText.contains(token) ? 1 : 0)
        }
    }

    private func meaningfulFrontmatterValue(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedValue.isEmpty, trimmedValue != "null" else { return nil }
        return trimmedValue
    }

    private func shortHash(_ value: String) -> String {
        guard value.count > 12 else { return value }
        return String(value.prefix(12))
    }

    private func limited(_ text: String, maxCharacters: Int) -> String {
        guard text.count > maxCharacters else { return text }
        let endIndex = text.index(text.startIndex, offsetBy: maxCharacters)
        return String(text[..<endIndex]) + "..."
    }
}

private struct CourseMemoryConceptSnippet {
    let title: String
    let metadata: String
    let description: String?
    let body: String
    let sourceCard: CourseSourceCard?

    var sourceCardSummary: String {
        if let description, !description.isEmpty {
            return description
        }

        if !body.isEmpty {
            return body
        }

        return metadata
    }

    func rendered(index: Int) -> String {
        let descriptionLine = description.map { "\n   Description: \($0)" } ?? ""
        return """
        \(index). \(title)
           \(metadata)\(descriptionLine)
           Snippet: \(body)
        """
    }
}

private struct CourseMemoryRankedSnippet {
    let snippet: CourseMemoryConceptSnippet
    let score: Int
    let matchedTokenCount: Int
    let recencyIndex: Int
}
