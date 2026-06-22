//
//  CourseScreenAnnotation.swift
//  leanring-buddy
//
//  Lightweight screen annotation model for course-grounded drawing.
//

import CoreGraphics
import Foundation

enum CourseScreenAnnotationKind: String, Equatable {
    case draw
    case highlight
    case arrow
    case underline
    case circle
    case label
    case path
    case equation
    case stepStack = "stack"

    var displayName: String {
        switch self {
        case .draw:
            return "Callout"
        case .highlight:
            return "Highlight"
        case .arrow:
            return "Arrow"
        case .underline:
            return "Underline"
        case .circle:
            return "Circle"
        case .label:
            return "Label"
        case .path:
            return "Dependency path"
        case .equation:
            return "Equation note"
        case .stepStack:
            return "Step stack"
        }
    }
}

struct CourseScreenAnnotation: Equatable, Identifiable {
    let id: UUID
    let kind: CourseScreenAnnotationKind
    let rect: CGRect
    let displayFrame: CGRect
    let label: String?

    init(
        id: UUID = UUID(),
        kind: CourseScreenAnnotationKind,
        rect: CGRect,
        displayFrame: CGRect,
        label: String?
    ) {
        self.id = id
        self.kind = kind
        self.rect = rect
        self.displayFrame = displayFrame
        self.label = label
    }
}

struct CourseWhiteboard: Equatable, Identifiable {
    let id: UUID
    let title: String
    let steps: [String]

    init(
        id: UUID = UUID(),
        title: String,
        steps: [String]
    ) {
        self.id = id
        self.title = title
        self.steps = steps
    }
}

enum CourseLearningArtifactKind: String, Equatable {
    case checkpoint

    var displayName: String {
        switch self {
        case .checkpoint:
            return "Quick Check"
        }
    }

    var symbolName: String {
        switch self {
        case .checkpoint:
            return "checkmark.bubble"
        }
    }
}

struct CourseLearningArtifact: Equatable, Identifiable {
    let id: UUID
    let kind: CourseLearningArtifactKind
    let title: String
    let prompt: String
    let hint: String?
    let answer: String?
    let sourceTitle: String?
    let createdAt: Date

    init(
        id: UUID = UUID(),
        kind: CourseLearningArtifactKind = .checkpoint,
        title: String,
        prompt: String,
        hint: String?,
        answer: String?,
        sourceTitle: String?,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.prompt = prompt
        self.hint = hint
        self.answer = answer
        self.sourceTitle = sourceTitle
        self.createdAt = createdAt
    }
}

enum CourseDrawingGroundingState: String, Equatable {
    case courseSource
    case explicitRequest
    case preview

    var displayName: String {
        switch self {
        case .courseSource:
            return "Source"
        case .explicitRequest:
            return "Requested"
        case .preview:
            return "Preview"
        }
    }

    var symbolName: String {
        switch self {
        case .courseSource:
            return "checkmark.seal"
        case .explicitRequest:
            return "hand.draw"
        case .preview:
            return "eye"
        }
    }
}

struct CourseDrawingSession: Equatable, Identifiable {
    let id: UUID
    let title: String
    let groundingState: CourseDrawingGroundingState
    let contextLine: String
    let nextActionText: String
    let sourceTitle: String?
    let createdAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        groundingState: CourseDrawingGroundingState,
        contextLine: String,
        nextActionText: String,
        sourceTitle: String?,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.groundingState = groundingState
        self.contextLine = contextLine
        self.nextActionText = nextActionText
        self.sourceTitle = sourceTitle
        self.createdAt = createdAt
    }

    var confirmationLine: String {
        let contextText = contextLine.isEmpty ? nextActionText : contextLine
        return "\(groundingState.displayName) · \(contextText)"
    }

    func statusLine(isSaved: Bool) -> String {
        if isSaved {
            return "Saved · \(groundingState.displayName)"
        }

        if groundingState == .preview {
            return nextActionText
        }

        guard !contextLine.isEmpty else {
            return groundingState.displayName
        }

        return "\(groundingState.displayName) · \(contextLine)"
    }
}

struct CourseCommandDockDrawingStatus: Equatable {
    let label: String
    let title: String
    let detail: String
    let symbolName: String
    let submitSystemName: String
    let submitHelpText: String
    let suggestedQuestion: String?

    static func make(
        session: CourseDrawingSession?,
        hasWhiteboard: Bool,
        isAwaitingConfirmation: Bool,
        isPinned: Bool,
        isSaved: Bool
    ) -> CourseCommandDockDrawingStatus? {
        guard let session else { return nil }

        let compactTitle = compact(session.title, maxLength: 34)
        if isAwaitingConfirmation {
            return CourseCommandDockDrawingStatus(
                label: "Preview",
                title: "\(compactTitle) · confirm",
                detail: compact(session.contextLine.isEmpty ? session.nextActionText : session.contextLine, maxLength: 58),
                symbolName: "eye",
                submitSystemName: "checkmark.circle.fill",
                submitHelpText: "Confirm and draw",
                suggestedQuestion: nil
            )
        }

        let label = hasWhiteboard ? "Board" : "Drawing"
        let stateText: String
        if isSaved {
            stateText = "saved"
        } else if isPinned {
            stateText = "pinned"
        } else {
            stateText = session.groundingState == .courseSource ? "source-linked" : "active"
        }

        return CourseCommandDockDrawingStatus(
            label: label,
            title: "\(compactTitle) · \(stateText)",
            detail: detailLine(for: session),
            symbolName: session.groundingState.symbolName,
            submitSystemName: "checkmark.bubble.fill",
            submitHelpText: hasWhiteboard ? "Start quick check from whiteboard" : "Start quick check from drawing",
            suggestedQuestion: hasWhiteboard ? "quiz me from this whiteboard" : "quiz me from this drawing"
        )
    }

    private static func compact(_ text: String, maxLength: Int) -> String {
        let normalizedText = text
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ")
            .joined(separator: " ")

        guard normalizedText.count > maxLength else { return normalizedText }
        let endIndex = normalizedText.index(normalizedText.startIndex, offsetBy: maxLength - 1)
        return String(normalizedText[..<endIndex]) + "..."
    }

    private static func detailLine(for session: CourseDrawingSession) -> String {
        let contextText = session.contextLine.isEmpty ? session.groundingState.displayName : session.contextLine
        let nextText = session.nextActionText
        let joined = [contextText, nextText]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: " · ")
        return compact(joined, maxLength: 64)
    }
}

struct CoursePanelDrawingControlState: Equatable {
    let hasSource: Bool
    let hasWhiteboard: Bool
    let canOpenWhiteboard: Bool
    let canStartQuickCheck: Bool
    let canSave: Bool
    let saveHelpText: String
    let whiteboardHelpText: String
    let quickCheckHelpText: String

    static func make(
        session: CourseDrawingSession?,
        sourceCard: CourseSourceCard?,
        hasWhiteboard: Bool,
        hasActiveDrawingSurface: Bool,
        isDrawingPreviewing: Bool,
        isSaved: Bool,
        hasWorkspace: Bool
    ) -> CoursePanelDrawingControlState {
        let hasCommittedDrawing = hasActiveDrawingSurface && !isDrawingPreviewing
        let sourceIsOpenable = session?.groundingState == .courseSource && sourceCard?.filePath != nil
        let canOpenWhiteboard = hasCommittedDrawing && !hasWhiteboard
        let canStartQuickCheck = hasCommittedDrawing
        let canSave = hasCommittedDrawing && hasWorkspace && !isSaved

        let saveHelpText: String
        if isSaved {
            saveHelpText = "Saved to course notes"
        } else if !hasWorkspace {
            saveHelpText = "Choose a course folder before saving"
        } else {
            saveHelpText = hasWhiteboard ? "Save whiteboard to course notes" : "Save drawing to course notes"
        }

        return CoursePanelDrawingControlState(
            hasSource: sourceIsOpenable,
            hasWhiteboard: hasWhiteboard,
            canOpenWhiteboard: canOpenWhiteboard,
            canStartQuickCheck: canStartQuickCheck,
            canSave: canSave,
            saveHelpText: saveHelpText,
            whiteboardHelpText: hasWhiteboard ? "Whiteboard is open" : "Open whiteboard",
            quickCheckHelpText: hasWhiteboard ? "Start quick check from whiteboard" : "Start quick check from drawing"
        )
    }
}
