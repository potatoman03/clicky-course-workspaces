//
//  CompanionPanelPresentation.swift
//  leanring-buddy
//
//  Presentation modes for the custom menu bar panel.
//

import CoreGraphics

enum CompanionPanelPresentation: Equatable {
    case menuBar
    case notchOnboarding

    var width: CGFloat {
        switch self {
        case .menuBar:
            return 320
        case .notchOnboarding:
            return 480
        }
    }

    var fallbackHeight: CGFloat {
        switch self {
        case .menuBar:
            return 380
        case .notchOnboarding:
            return 176
        }
    }
}
