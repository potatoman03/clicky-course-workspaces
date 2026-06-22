//
//  CourseActiveScreenContext.swift
//  leanring-buddy
//
//  Lightweight frontmost app/window hints for course-grounded retrieval.
//

import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

struct CourseActiveScreenContext: Equatable {
    let applicationName: String?
    let bundleIdentifier: String?
    let windowTitle: String?
    let documentHints: [String]
    let pageHint: Int?

    var searchText: String {
        let pageText = pageHint.map { "page \($0) slide \($0)" }
        return ([applicationName, windowTitle, pageText] + documentHints)
            .compactMap { $0 }
            .joined(separator: " ")
    }

    var promptSummary: String {
        guard applicationName != nil || windowTitle != nil || !documentHints.isEmpty else {
            return "- Active app/window: unavailable"
        }

        let appLine = applicationName.map { "- Active app: \($0)" } ?? nil
        let titleLine = windowTitle.map { "- Active window/document: \($0)" } ?? nil
        let pageLine = pageHint.map { "- Visible page/slide hint: \($0)" } ?? nil
        let hintLine = documentHints.isEmpty ? nil : "- Document hints: \(documentHints.joined(separator: ", "))"

        return [appLine, titleLine, pageLine, hintLine]
            .compactMap { $0 }
            .joined(separator: "\n")
    }
}

enum CourseActiveScreenContextReader {
    static func currentContext() -> CourseActiveScreenContext {
        let frontmostApplication = NSWorkspace.shared.frontmostApplication
        let ownProcessIdentifier = NSRunningApplication.current.processIdentifier

        if let frontmostApplication,
           frontmostApplication.processIdentifier != ownProcessIdentifier {
            return context(
                for: frontmostApplication.processIdentifier,
                applicationName: frontmostApplication.localizedName,
                bundleIdentifier: frontmostApplication.bundleIdentifier
            )
        }

        if let fallbackWindowInfo = firstNonClickyWindowInfo(ownProcessIdentifier: ownProcessIdentifier) {
            let processIdentifier = fallbackWindowInfo.processIdentifier
            let runningApplication = NSRunningApplication(processIdentifier: processIdentifier)
            return CourseActiveScreenContext(
                applicationName: runningApplication?.localizedName ?? fallbackWindowInfo.ownerName,
                bundleIdentifier: runningApplication?.bundleIdentifier,
                windowTitle: fallbackWindowInfo.title,
                documentHints: documentHints(from: fallbackWindowInfo.title),
                pageHint: pageHint(from: fallbackWindowInfo.title)
            )
        }

        return CourseActiveScreenContext(
            applicationName: frontmostApplication?.localizedName,
            bundleIdentifier: frontmostApplication?.bundleIdentifier,
            windowTitle: nil,
            documentHints: [],
            pageHint: nil
        )
    }

    private static func context(
        for processIdentifier: pid_t,
        applicationName: String?,
        bundleIdentifier: String?
    ) -> CourseActiveScreenContext {
        let windowTitle = frontmostWindowTitle(for: processIdentifier)
        let accessibilityTexts = accessibilityContextTexts(for: processIdentifier)
        let documentHints = mergedDocumentHints(
            documentHints(from: windowTitle),
            accessibilityDocumentHints(from: accessibilityTexts)
        )
        return CourseActiveScreenContext(
            applicationName: applicationName,
            bundleIdentifier: bundleIdentifier,
            windowTitle: windowTitle,
            documentHints: documentHints,
            pageHint: pageHint(from: ([windowTitle] + accessibilityTexts).compactMap { $0 })
        )
    }

    private static func frontmostWindowTitle(for processIdentifier: pid_t) -> String? {
        firstWindowInfo(matching: processIdentifier)?.title
    }

    private static func firstWindowInfo(matching processIdentifier: pid_t) -> CourseWindowInfo? {
        windowInfos().first { windowInfo in
            windowInfo.processIdentifier == processIdentifier
                && windowInfo.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        }
    }

    private static func firstNonClickyWindowInfo(ownProcessIdentifier: pid_t) -> CourseWindowInfo? {
        windowInfos().first { windowInfo in
            windowInfo.processIdentifier != ownProcessIdentifier
                && windowInfo.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        }
    }

    private static func windowInfos() -> [CourseWindowInfo] {
        guard let rawWindowInfos = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        return rawWindowInfos.compactMap { rawWindowInfo in
            guard let processIdentifier = rawWindowInfo[kCGWindowOwnerPID as String] as? pid_t else {
                return nil
            }

            let layer = rawWindowInfo[kCGWindowLayer as String] as? Int ?? 0
            guard layer == 0 else { return nil }

            guard let boundsDictionary = rawWindowInfo[kCGWindowBounds as String] as? [String: Any],
                  let width = boundsDictionary["Width"] as? CGFloat,
                  let height = boundsDictionary["Height"] as? CGFloat,
                  width >= 80,
                  height >= 80 else {
                return nil
            }

            return CourseWindowInfo(
                processIdentifier: processIdentifier,
                ownerName: rawWindowInfo[kCGWindowOwnerName as String] as? String,
                title: rawWindowInfo[kCGWindowName as String] as? String
            )
        }
    }

    private static func documentHints(from windowTitle: String?) -> [String] {
        guard let windowTitle else { return [] }

        let trimmedTitle = windowTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return [] }

        var hints = Set<String>()
        hints.insert(trimmedTitle)

        let titleWithoutExtension = URL(fileURLWithPath: trimmedTitle)
            .deletingPathExtension()
            .lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !titleWithoutExtension.isEmpty, titleWithoutExtension != trimmedTitle {
            hints.insert(titleWithoutExtension)
        }

        for separator in [" - ", " -- ", " | ", ": "] {
            let fragments = trimmedTitle
                .components(separatedBy: separator)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { $0.count > 2 }
            hints.formUnion(fragments)
        }

        return Array(hints)
            .sorted { leftHint, rightHint in
                if leftHint.count == rightHint.count {
                    return leftHint.localizedStandardCompare(rightHint) == .orderedAscending
                }

                return leftHint.count > rightHint.count
            }
            .prefix(5)
            .map { $0 }
    }

    private static func accessibilityDocumentHints(from texts: [String]) -> [String] {
        let hintTexts = texts
            .map(normalizedSingleLine)
            .filter(looksLikeDocumentHint)

        guard !hintTexts.isEmpty else { return [] }

        var hints = Set<String>()
        for hintText in hintTexts {
            hints.insert(hintText)

            if let url = URL(string: hintText),
               url.isFileURL {
                let fileName = url.lastPathComponent
                if !fileName.isEmpty {
                    hints.insert(fileName)
                    hints.insert(URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent)
                }
            }

            let lastPathComponent = URL(fileURLWithPath: hintText).lastPathComponent
            if lastPathComponent != hintText {
                hints.insert(lastPathComponent)
                hints.insert(URL(fileURLWithPath: lastPathComponent).deletingPathExtension().lastPathComponent)
            }
        }

        return Array(hints)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { leftHint, rightHint in
                if leftHint.count == rightHint.count {
                    return leftHint.localizedStandardCompare(rightHint) == .orderedAscending
                }

                return leftHint.count > rightHint.count
            }
            .prefix(4)
            .map { $0 }
    }

    private static func mergedDocumentHints(_ primaryHints: [String], _ secondaryHints: [String]) -> [String] {
        var mergedHints: [String] = []
        for hint in primaryHints + secondaryHints {
            guard !mergedHints.contains(hint) else { continue }
            mergedHints.append(hint)
        }
        return Array(mergedHints.prefix(6))
    }

    nonisolated private static func looksLikeDocumentHint(_ text: String) -> Bool {
        guard text.count >= 4, text.count <= 180 else { return false }

        let lowercasedText = text.lowercased()
        if lowercasedText.contains("://") || lowercasedText.hasPrefix("/") {
            return true
        }

        if lowercasedText.range(of: #"\.(pdf|pptx?|key|docx?|md|txt|rtf|html?|csv)\b"#, options: .regularExpression) != nil {
            return true
        }

        let courseDocumentTerms = [
            "assignment", "chapter", "homework", "lecture", "notes",
            "paper", "problem set", "reading", "slides", "week"
        ]
        return courseDocumentTerms.contains { lowercasedText.contains($0) }
    }

    private static func pageHint(from windowTitle: String?) -> Int? {
        pageHint(from: [windowTitle].compactMap { $0 })
    }

    private static func pageHint(from texts: [String]) -> Int? {
        let patterns = [
            #"(?i)\b(?:page|p\.?|slide)\s*(\d{1,4})\s*(?:of|/)\s*\d{1,4}\b"#,
            #"(?i)\b(?:page|p\.?|slide)\s*(\d{1,4})\b"#,
            #"(?i)\b(\d{1,4})\s*(?:of|/)\s+\d{1,4}\b"#,
            #"(?i)\b(?:page|slide)\s+(\d{1,4})\s+(?:selected|thumbnail)\b"#
        ]

        for rawText in texts {
            let text = normalizedSingleLine(rawText)
            guard !text.isEmpty else { continue }

            for pattern in patterns {
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                let range = NSRange(text.startIndex..<text.endIndex, in: text)
                guard let match = regex.firstMatch(in: text, range: range),
                      match.numberOfRanges > 1,
                      let pageRange = Range(match.range(at: 1), in: text),
                      let pageNumber = Int(text[pageRange]),
                      pageNumber > 0 else {
                    continue
                }

                return pageNumber
            }
        }

        return nil
    }

    private static func accessibilityContextTexts(for processIdentifier: pid_t) -> [String] {
        guard AXIsProcessTrusted() else { return [] }

        let applicationElement = AXUIElementCreateApplication(processIdentifier)
        var rootElements = accessibilityRootElements(for: applicationElement)
        guard !rootElements.isEmpty else { return [] }

        rootElements = Array(rootElements.prefix(3))
        var remainingNodeCount = 90
        var texts: [String] = []
        for rootElement in rootElements {
            collectAccessibilityTexts(
                from: rootElement,
                depth: 0,
                remainingNodeCount: &remainingNodeCount,
                texts: &texts
            )
        }

        return texts
    }

    private static func accessibilityRootElements(for applicationElement: AXUIElement) -> [AXUIElement] {
        var elements: [AXUIElement] = []

        if let focusedWindow = accessibilityElementAttribute(
            "AXFocusedWindow" as CFString,
            from: applicationElement
        ) {
            elements.append(focusedWindow)
        }

        if let focusedElement = accessibilityElementAttribute(
            "AXFocusedUIElement" as CFString,
            from: applicationElement
        ) {
            elements.append(focusedElement)
        }

        if elements.isEmpty {
            elements.append(contentsOf: accessibilityElementArrayAttribute(
                kAXWindowsAttribute as CFString,
                from: applicationElement
            ))
        }

        return elements
    }

    private static func collectAccessibilityTexts(
        from element: AXUIElement,
        depth: Int,
        remainingNodeCount: inout Int,
        texts: inout [String]
    ) {
        guard remainingNodeCount > 0, depth <= 5 else { return }
        remainingNodeCount -= 1

        for attribute in accessibilityTextAttributes {
            if let text = accessibilityTextAttribute(attribute, from: element) {
                appendAccessibilityText(text, to: &texts)
            }
        }

        guard depth < 5 else { return }

        for attribute in accessibilityChildAttributes {
            let children = accessibilityElementArrayAttribute(attribute, from: element)
            for child in children.prefix(24) {
                collectAccessibilityTexts(
                    from: child,
                    depth: depth + 1,
                    remainingNodeCount: &remainingNodeCount,
                    texts: &texts
                )
            }
        }
    }

    private static let accessibilityTextAttributes: [CFString] = [
        kAXTitleAttribute as CFString,
        kAXValueAttribute as CFString,
        kAXDescriptionAttribute as CFString,
        kAXHelpAttribute as CFString,
        "AXDocument" as CFString,
        "AXFilename" as CFString,
        "AXURL" as CFString
    ]

    private static let accessibilityChildAttributes: [CFString] = [
        kAXChildrenAttribute as CFString,
        "AXVisibleChildren" as CFString,
        "AXSelectedChildren" as CFString,
        "AXContents" as CFString
    ]

    private static func accessibilityTextAttribute(
        _ attribute: CFString,
        from element: AXUIElement
    ) -> String? {
        guard let value = copiedAccessibilityAttribute(attribute, from: element) else { return nil }

        if let stringValue = value as? String {
            return stringValue
        }
        if let attributedString = value as? NSAttributedString {
            return attributedString.string
        }
        if let urlValue = value as? URL {
            return urlValue.absoluteString
        }
        if let numberValue = value as? NSNumber {
            return numberValue.stringValue
        }
        return nil
    }

    private static func accessibilityElementAttribute(
        _ attribute: CFString,
        from element: AXUIElement
    ) -> AXUIElement? {
        guard let value = copiedAccessibilityAttribute(attribute, from: element),
              CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }

        return (value as! AXUIElement)
    }

    private static func accessibilityElementArrayAttribute(
        _ attribute: CFString,
        from element: AXUIElement
    ) -> [AXUIElement] {
        guard let value = copiedAccessibilityAttribute(attribute, from: element) else { return [] }

        if CFGetTypeID(value) == AXUIElementGetTypeID() {
            return [value as! AXUIElement]
        }

        return value as? [AXUIElement] ?? []
    }

    private static func copiedAccessibilityAttribute(
        _ attribute: CFString,
        from element: AXUIElement
    ) -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success else { return nil }
        return value
    }

    private static func appendAccessibilityText(_ text: String, to texts: inout [String]) {
        let normalizedText = normalizedSingleLine(text)
        guard normalizedText.count >= 2, normalizedText.count <= 180 else { return }
        guard !texts.contains(normalizedText) else { return }
        texts.append(normalizedText)
    }

    nonisolated private static func normalizedSingleLine(_ text: String) -> String {
        text
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct CourseWindowInfo {
    let processIdentifier: pid_t
    let ownerName: String?
    let title: String?
}
