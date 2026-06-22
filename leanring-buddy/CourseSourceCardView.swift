//
//  CourseSourceCardView.swift
//  leanring-buddy
//
//  Tiny source card used near the cursor when Clicky grounds an answer in a course workspace.
//

import AppKit
import SwiftUI

struct CourseSourceCardView: View {
    static let compactWidth: CGFloat = 264
    static let expandedWidth: CGFloat = 376

    let sourceCard: CourseSourceCard
    let isPinned: Bool
    let isPreviewExpanded: Bool
    let onTogglePin: () -> Void
    let onTogglePreview: () -> Void
    let onVisualHelp: () -> Void
    let onOpen: () -> Void
    let onOpenSupportingSource: () -> Void
    let onAskCurrentWork: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: sourceCardIconName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(DS.Colors.accentText)
                    .frame(width: 16, height: 16)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(sourceCard.eyebrow.uppercased())
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(DS.Colors.textTertiary)
                            .lineLimit(1)

                        if let confidenceText = sourceCard.confidenceText {
                            Text(confidenceText)
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(DS.Colors.accentText)
                                .lineLimit(1)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule()
                                        .fill(DS.Colors.accentText.opacity(0.10))
                                )
                        }
                    }

                    Text(sourceCard.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DS.Colors.textPrimary)
                        .lineLimit(1)

                    Text(sourceCard.subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(DS.Colors.textSecondary)
                        .lineLimit(isPreviewExpanded ? 3 : 1)

                    sourceMetadataStrip
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if !isPreviewExpanded {
                        onTogglePreview()
                    }
                }
                .help(isPreviewExpanded ? "Source preview is open" : "Preview source")

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    sourceCardButton(
                        systemName: isPinned ? "pin.slash.fill" : "pin.fill",
                        helpText: isPinned ? "Let source fade" : "Pin source",
                        isActive: isPinned,
                        action: onTogglePin
                    )

                    sourceCardButton(
                        systemName: isPreviewExpanded ? "text.magnifyingglass" : "text.viewfinder",
                        helpText: isPreviewExpanded ? "Hide source preview" : "Preview source",
                        isActive: isPreviewExpanded,
                        action: onTogglePreview
                    )

                    sourceCardButton(
                        systemName: "scribble.variable",
                        helpText: sourceCard.isCurrentWorkCard ? "Draw hint for current work" : "Make this visual",
                        action: onVisualHelp
                    )

                    if sourceCard.isCurrentWorkCard {
                        sourceCardButton(
                            systemName: "text.bubble.fill",
                            helpText: "Ask about current work",
                            action: onAskCurrentWork
                        )
                    }

                    if sourceCard.filePath != nil {
                        sourceCardButton(
                            systemName: "arrow.up.forward.app",
                            helpText: openHelpText,
                            action: onOpen
                        )
                    }

                    sourceCardButton(
                        systemName: "xmark",
                        helpText: "Dismiss source",
                        isDestructive: true,
                        action: onDismiss
                    )
                }
            }

            if let supportingSource = sourceCard.supportingSource {
                supportingSourceRow(supportingSource)
            }

            if isPreviewExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                        .background(DS.Colors.borderSubtle)

                    if let relevanceReason = sourceCard.relevanceReason {
                        sourceRelevanceView(relevanceReason)
                    }

                    if let quotedPhrase = sourceCard.quotedPhrase {
                        sourceQuoteView(quotedPhrase)
                    }

                    if sourceCard.isCurrentWorkCard {
                        currentWorkContextRows
                    }

                    if let thumbnailImage {
                        sourceThumbnailView(thumbnailImage)
                    }

                    sourcePreviewTextView

                    sourceFooterRow
                }
                .padding(.top, 2)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: isPreviewExpanded ? Self.expandedWidth : Self.compactWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(DS.Colors.surface1.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(DS.Colors.accentText.opacity(0.35), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 12, x: 0, y: 6)
        .animation(.easeInOut(duration: 0.16), value: isPreviewExpanded)
    }

    private func supportingSourceRow(_ supportingSource: CourseSupportingSource) -> some View {
        Button(action: onOpenSupportingSource) {
            HStack(spacing: 7) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(DS.Colors.accentText.opacity(0.9))
                    .frame(width: 14, height: 14)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Connects to")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary)
                        .lineLimit(1)

                    Text(supportingSourceTitle(supportingSource))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(DS.Colors.textSecondary)
                        .lineLimit(1)

                    if isPreviewExpanded {
                        Text(supportingSource.subtitle)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(DS.Colors.textTertiary)
                            .lineLimit(2)

                        if let supportingPreviewText = supportingPreviewText(supportingSource) {
                            Text(supportingPreviewText)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundColor(DS.Colors.textSecondary)
                                .lineSpacing(1)
                                .lineLimit(3)
                        }
                    }
                }

                Spacer(minLength: 0)

                if supportingSource.filePath != nil {
                    Image(systemName: "arrow.up.forward")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(DS.Colors.borderSubtle.opacity(0.8), lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .disabled(supportingSource.filePath == nil)
        .help(supportingSource.filePath == nil ? "Supporting source" : "Open supporting source")
    }

    private func sourceRelevanceView(_ relevanceReason: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "scope")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(DS.Colors.accentText)
                .frame(width: 14, height: 14)

            VStack(alignment: .leading, spacing: 2) {
                Text("Why this source")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)

                Text(relevanceReason)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(DS.Colors.accentText.opacity(0.075))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(DS.Colors.accentText.opacity(0.18), lineWidth: 0.7)
        )
    }

    @ViewBuilder
    private var sourceMetadataStrip: some View {
        if sourceCard.locationText != nil || compactQuotedPhrase != nil {
            HStack(spacing: 5) {
                if let locationText = sourceCard.locationText {
                    sourceMetadataPill(
                        systemName: "number",
                        text: locationText,
                        maxWidth: isPreviewExpanded ? 132 : 92
                    )
                }

                if let compactQuotedPhrase {
                    sourceMetadataPill(
                        systemName: "quote.opening",
                        text: compactQuotedPhrase,
                        maxWidth: isPreviewExpanded ? 190 : 116
                    )
                }
            }
            .padding(.top, 1)
        }
    }

    private func sourceMetadataPill(systemName: String, text: String, maxWidth: CGFloat) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemName)
                .font(.system(size: 7, weight: .bold))
                .foregroundColor(DS.Colors.textTertiary.opacity(0.9))
                .frame(width: 8)

            Text(text)
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(DS.Colors.textTertiary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .frame(maxWidth: maxWidth, alignment: .leading)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(DS.Colors.borderSubtle.opacity(0.58), lineWidth: 0.6)
        )
    }

    private func sourceQuoteView(_ quotedPhrase: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "quote.opening")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(DS.Colors.textTertiary)
                .frame(width: 14, height: 14)

            VStack(alignment: .leading, spacing: 2) {
                Text(sourceQuoteLabel)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)

                Text(quotedPhrase)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(DS.Colors.borderSubtle.opacity(0.82), lineWidth: 0.7)
        )
    }

    @ViewBuilder
    private var currentWorkContextRows: some View {
        if sourceCard.canvasContextText != nil || sourceCard.tutorModeText != nil {
            VStack(alignment: .leading, spacing: 5) {
                if let canvasContextText = sourceCard.canvasContextText {
                    currentWorkContextRow(
                        systemName: "calendar.badge.clock",
                        label: "Canvas",
                        text: canvasContextText
                    )
                }

                if let tutorModeText = sourceCard.tutorModeText {
                    currentWorkContextRow(
                        systemName: "graduationcap",
                        label: "Tutor mode",
                        text: tutorModeText
                    )
                }
            }
        }
    }

    private func currentWorkContextRow(
        systemName: String,
        label: String,
        text: String
    ) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(DS.Colors.accentText)
                .frame(width: 14, height: 14)

            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)

                Text(text)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(DS.Colors.borderSubtle.opacity(0.78), lineWidth: 0.7)
        )
    }

    private func sourceThumbnailView(_ image: NSImage) -> some View {
        ZStack(alignment: .bottomLeading) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 152)
                .frame(height: 152)
                .frame(maxWidth: .infinity)
                .background(Color.white.opacity(0.96))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                )

            if let previewHighlightRegion = sourceCard.previewHighlightRegion {
                thumbnailHighlightOverlay(
                    previewHighlightRegion,
                    imageSize: image.size
                )
            }

            if let locationText = sourceCard.locationText {
                Text(locationText)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.56))
                    )
                    .padding(6)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .onTapGesture(perform: onOpen)
        .help("Open source")
    }

    private func thumbnailHighlightOverlay(
        _ normalizedRegion: CGRect,
        imageSize: CGSize
    ) -> some View {
        GeometryReader { proxy in
            let imageRect = thumbnailImageContentRect(
                imageSize: imageSize,
                containerSize: proxy.size
            )
            let highlightRect = thumbnailHighlightRect(
                normalizedRegion,
                imageRect: imageRect
            )

            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(DS.Colors.warningText.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(DS.Colors.warningText.opacity(0.88), lineWidth: 1.4)
                )
                .shadow(color: DS.Colors.warningText.opacity(0.34), radius: 5, x: 0, y: 0)
                .frame(width: highlightRect.width, height: highlightRect.height)
                .position(x: highlightRect.midX, y: highlightRect.midY)
        }
        .allowsHitTesting(false)
    }

    private func thumbnailImageContentRect(
        imageSize: CGSize,
        containerSize: CGSize
    ) -> CGRect {
        guard imageSize.width > 0,
              imageSize.height > 0,
              containerSize.width > 0,
              containerSize.height > 0 else {
            return CGRect(origin: .zero, size: containerSize)
        }

        let scale = min(
            containerSize.width / imageSize.width,
            containerSize.height / imageSize.height
        )
        let fittedSize = CGSize(
            width: imageSize.width * scale,
            height: imageSize.height * scale
        )

        return CGRect(
            x: (containerSize.width - fittedSize.width) / 2,
            y: (containerSize.height - fittedSize.height) / 2,
            width: fittedSize.width,
            height: fittedSize.height
        )
    }

    private func thumbnailHighlightRect(
        _ normalizedRegion: CGRect,
        imageRect: CGRect
    ) -> CGRect {
        let clampedX = min(max(normalizedRegion.origin.x, 0), 1)
        let clampedY = min(max(normalizedRegion.origin.y, 0), 1)
        let clampedWidth = min(max(normalizedRegion.width, 0), 1 - clampedX)
        let clampedHeight = min(max(normalizedRegion.height, 0), 1 - clampedY)
        let minimumSide: CGFloat = 12

        let rawRect = CGRect(
            x: imageRect.minX + (imageRect.width * clampedX),
            y: imageRect.minY + (imageRect.height * clampedY),
            width: imageRect.width * clampedWidth,
            height: imageRect.height * clampedHeight
        )

        return rawRect.insetBy(
            dx: min(0, (rawRect.width - minimumSide) / 2),
            dy: min(0, (rawRect.height - minimumSide) / 2)
        )
    }

    private var sourcePreviewTextView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text(previewTitle)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if sourceCard.filePath != nil {
                    Image(systemName: "arrow.up.forward")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundColor(DS.Colors.textTertiary.opacity(0.75))
                }
            }

            ScrollView {
                Text(previewText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DS.Colors.textSecondary)
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: thumbnailImage == nil ? 132 : 92)
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.black.opacity(0.12))
        )
    }

    private var sourceFooterRow: some View {
        HStack(spacing: 8) {
            if let sourceFooterText {
                Text(sourceFooterText)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(DS.Colors.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 0)

            if sourceCard.isCurrentWorkCard {
                Button(action: onAskCurrentWork) {
                    HStack(spacing: 4) {
                        Image(systemName: "text.bubble.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text("Ask")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundColor(DS.Colors.accentText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Ask about current work")
            }

            if sourceCard.filePath != nil {
                Button(action: onOpen) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 8, weight: .bold))
                        Text("Open")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundColor(DS.Colors.accentText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help(openHelpText)
            }
        }
        .frame(height: 22)
    }

    private func sourceCardButton(
        systemName: String,
        helpText: String,
        isActive: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(sourceCardButtonForeground(isActive: isActive, isDestructive: isDestructive))
                .frame(width: 20, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isActive ? DS.Colors.accent : Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(helpText)
    }

    private func sourceCardButtonForeground(isActive: Bool, isDestructive: Bool) -> Color {
        if isActive {
            return DS.Colors.textOnAccent
        }
        if isDestructive {
            return DS.Colors.warningText
        }
        return DS.Colors.textSecondary
    }

    private var previewText: String {
        let text = sourceCard.previewText ?? sourceCard.subtitle
        return formattedPreviewText(
            text,
            maxCharacters: 520,
            fallback: "Open the source to view the original file."
        )
    }

    private var previewTitle: String {
        if isSavedMemoryCard {
            return sourceCard.locationText.map { "Saved memory · \($0)" } ?? "Saved memory"
        }

        if let locationText = sourceCard.locationText {
            return "Preview · \(locationText)"
        }

        return "Preview"
    }

    private var compactQuotedPhrase: String? {
        guard let quotedPhrase = sourceCard.quotedPhrase else { return nil }
        let normalizedText = quotedPhrase
            .split { $0.isWhitespace || $0.isNewline }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedText.isEmpty else { return nil }
        guard normalizedText.count > 54 else { return normalizedText }

        let endIndex = normalizedText.index(normalizedText.startIndex, offsetBy: 54)
        return String(normalizedText[..<endIndex]) + "..."
    }

    private var thumbnailImage: NSImage? {
        guard let thumbnailPath = sourceCard.thumbnailPath else { return nil }
        return NSImage(contentsOfFile: thumbnailPath)
    }

    private func supportingSourceTitle(_ supportingSource: CourseSupportingSource) -> String {
        if let locationText = supportingSource.locationText {
            return "\(supportingSource.title) · \(locationText)"
        }

        return supportingSource.title
    }

    private func supportingPreviewText(_ supportingSource: CourseSupportingSource) -> String? {
        guard let previewText = supportingSource.previewText else { return nil }
        let formattedText = formattedPreviewText(
            previewText,
            maxCharacters: 180,
            fallback: ""
        )
        return formattedText.isEmpty ? nil : formattedText
    }

    private func formattedPreviewText(
        _ text: String,
        maxCharacters: Int,
        fallback: String
    ) -> String {
        let previewLines = text
            .components(separatedBy: .newlines)
            .map { line in
                line
                    .split { $0.isWhitespace }
                    .joined(separator: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
        let normalizedText = previewLines
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedText.isEmpty else { return fallback }
        guard normalizedText.count > maxCharacters else { return normalizedText }

        let endIndex = normalizedText.index(normalizedText.startIndex, offsetBy: maxCharacters)
        return String(normalizedText[..<endIndex])
            .trimmingCharacters(in: .whitespacesAndNewlines) + "..."
    }

    private var sourceFooterText: String? {
        let fileName = sourceCard.filePath.map { URL(fileURLWithPath: $0).lastPathComponent }

        switch (sourceCard.locationText, fileName) {
        case let (locationText?, fileName?):
            return "\(locationText) · \(fileName)"
        case let (locationText?, nil):
            return locationText
        case let (nil, fileName?):
            return fileName
        case (nil, nil):
            return nil
        }
    }

    private var isSavedMemoryCard: Bool {
        let eyebrow = sourceCard.eyebrow.lowercased()
        return eyebrow.contains("saved")
            && (eyebrow.contains("note") || eyebrow.contains("checkpoint"))
    }

    private var sourceCardIconName: String {
        isSavedMemoryCard ? "brain.head.profile" : "doc.text.magnifyingglass"
    }

    private var openHelpText: String {
        isSavedMemoryCard ? "Open saved note" : "Open source"
    }

    private var sourceQuoteLabel: String {
        isSavedMemoryCard ? "Saved prompt" : "Matched text"
    }
}
