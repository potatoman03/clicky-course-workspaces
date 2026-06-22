#!/usr/bin/env swift

import AppKit
import CoreGraphics
import Foundation
import PDFKit

enum DemoCourseError: LocalizedError {
    case missingPDF(URL)
    case missingImage(URL)
    case cannotCreatePDF(URL)
    case cannotCreateImage(URL)
    case cannotLoadPDF(URL)
    case missingPDFPage(Int)
    case missingDemoCourse(URL)
    case cannotLaunchClicky(Int32)
    case unknownCommand(String)

    var errorDescription: String? {
        switch self {
        case .missingPDF(let url):
            return "HW4.pdf does not exist at \(url.path). Run `script/demo_course.sh reset` first."
        case .missingImage(let url):
            return "Whiteboard Photo.png does not exist at \(url.path). Run `script/demo_course.sh reset` first."
        case .cannotCreatePDF(let url):
            return "Could not create PDF at \(url.path)."
        case .cannotCreateImage(let url):
            return "Could not create image at \(url.path)."
        case .cannotLoadPDF(let url):
            return "Could not load PDF at \(url.path)."
        case .missingPDFPage(let page):
            return "Could not find PDF page \(page)."
        case .missingDemoCourse(let url):
            return "Demo course does not exist at \(url.path). Run `script/demo_course.sh reset` first."
        case .cannotLaunchClicky(let status):
            return "Could not launch Clicky for the demo course. build_and_run.sh exited with status \(status)."
        case .unknownCommand(let command):
            return "Unknown command `\(command)`. Use play, ready, reset, canvas, mark, photo, adddoc, handoff, open, or path."
        }
    }
}

let fileManager = FileManager.default
let repoRootPath = ProcessInfo.processInfo.environment["CLICKY_REPO_ROOT"]
    ?? fileManager.currentDirectoryPath
let repoRoot = URL(fileURLWithPath: repoRootPath, isDirectory: true)
let defaultCourseURL = repoRoot
    .appendingPathComponent("demo", isDirectory: true)
    .appendingPathComponent("Clicky Demo Course", isDirectory: true)
let demoAddedDocumentName = "Lecture 10 - Practice Check.md"

func resolvedCourseURL(from argument: String?) -> URL {
    guard let argument, !argument.isEmpty else { return defaultCourseURL }
    let expandedPath = (argument as NSString).expandingTildeInPath
    if expandedPath.hasPrefix("/") {
        return URL(fileURLWithPath: expandedPath, isDirectory: true)
    }
    return repoRoot.appendingPathComponent(expandedPath, isDirectory: true)
}

func writeText(_ text: String, to url: URL) throws {
    try fileManager.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try text.write(to: url, atomically: true, encoding: .utf8)
}

func drawText(_ text: String, at point: CGPoint, size: CGFloat = 14, weight: NSFont.Weight = .regular) {
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: NSColor.black
    ]
    NSString(string: text).draw(at: point, withAttributes: attributes)
}

func drawPageTitle(_ title: String, subtitle: String? = nil) {
    drawText(title, at: CGPoint(x: 54, y: 720), size: 22, weight: .bold)
    if let subtitle {
        drawText(subtitle, at: CGPoint(x: 54, y: 694), size: 12, weight: .medium)
    }
}

func createPDF(at url: URL, pageDrawers: [(CGContext) -> Void]) throws {
    var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let consumer = CGDataConsumer(url: url as CFURL),
          let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
        throw DemoCourseError.cannotCreatePDF(url)
    }

    for drawPage in pageDrawers {
        context.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        drawPage(context)
        NSGraphicsContext.restoreGraphicsState()
        context.endPDFPage()
    }

    context.closePDF()
}

func writeDemoLectures(to courseURL: URL) throws {
    try writeText(
        """
        # Lecture 2 - Sign Distribution

        Sign distribution means distributing a negative sign or scalar across every term before isolating a variable.

        Key move:
        -2(x - 3) = -2x + 6

        Common mistake:
        Students often distribute the negative to x but forget that -2 times -3 becomes +6.

        This lecture connects directly to HW4 problem 3b.
        """,
        to: courseURL.appendingPathComponent("Lecture 2 - Sign Distribution.md")
    )

    try writeText(
        """
        # Lecture 7 - Chain Rule Over Graphs

        Chain rule composes local derivatives through a computational graph.

        Steps:
        1. Start at the loss.
        2. Multiply by each local derivative.
        3. Send gradients backward to the earlier node.

        Ask Clicky to map this on a whiteboard to test visual explanations.
        """,
        to: courseURL.appendingPathComponent("Lecture 7 - Chain Rule.md")
    )

    try writeText(
        """
        # Clicky Demo Course

        Use this folder to test Clicky Course Workspaces.

        Suggested flow:
        1. Choose this folder in Clicky.
        2. Ask: "Clicky, what is going on here?"
        3. Run `script/demo_course.sh mark`.
        4. Ask: "Clicky, what am I doing wrong here?"

        Optional course-aware demo:
        - Run `script/demo_course.sh canvas` before `mark` to seed a local Canvas assignment match.

        The markup command simulates a synced iPad/Apple Pencil edit to HW4.pdf.
        The photo command simulates a changed whiteboard or handwritten image.
        The adddoc command simulates dropping a new note into the live course folder.
        """,
        to: courseURL.appendingPathComponent("README - Demo Course.md")
    )
}

func writeHomeworkPDF(to courseURL: URL) throws {
    let pdfURL = courseURL.appendingPathComponent("HW4.pdf")
    try createPDF(at: pdfURL, pageDrawers: [
        { _ in
            drawPageTitle("HW4 - Algebra Review", subtitle: "Page 1")
            drawText("This worksheet is intentionally tiny so Clicky can demo current-work grounding.", at: CGPoint(x: 54, y: 650), size: 12)
            drawText("Problem 1. Expand 3(x + 2).", at: CGPoint(x: 54, y: 604), size: 14, weight: .semibold)
            drawText("Problem 2. Expand -4(y - 5).", at: CGPoint(x: 54, y: 568), size: 14, weight: .semibold)
            drawText("Problem 3. Use sign distribution before isolating the variable.", at: CGPoint(x: 54, y: 532), size: 14, weight: .semibold)
        },
        { _ in
            drawPageTitle("HW4 - Problem 3b", subtitle: "Page 2")
            drawText("Solve for x:", at: CGPoint(x: 54, y: 650), size: 15, weight: .semibold)
            drawText("-2(x - 3) = 10", at: CGPoint(x: 54, y: 612), size: 22, weight: .bold)
            drawText("Student draft:", at: CGPoint(x: 54, y: 550), size: 13, weight: .semibold)
            drawText("-2x - 6 = 10", at: CGPoint(x: 76, y: 514), size: 18)
            drawText("-2x = 16", at: CGPoint(x: 76, y: 482), size: 18)
            drawText("x = -8", at: CGPoint(x: 76, y: 450), size: 18)
            drawText("Hint target: check the sign when distributing -2 across (x - 3).", at: CGPoint(x: 54, y: 380), size: 12)
        }
    ])
}

func writeWhiteboardPhoto(to courseURL: URL, marked: Bool) throws {
    let imageURL = courseURL.appendingPathComponent("Whiteboard Photo.png")
    let width = 960
    let height = 540

    guard let bitmapRep = NSBitmapImageRep(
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
    ) else {
        throw DemoCourseError.cannotCreateImage(imageURL)
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmapRep)

    NSColor(calibratedRed: 0.97, green: 0.98, blue: 0.94, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()

    NSColor(calibratedWhite: 0.86, alpha: 1).setStroke()
    let gridPath = NSBezierPath()
    gridPath.lineWidth = 1
    stride(from: 0, through: width, by: 48).forEach { x in
        gridPath.move(to: NSPoint(x: x, y: 0))
        gridPath.line(to: NSPoint(x: x, y: height))
    }
    stride(from: 0, through: height, by: 48).forEach { y in
        gridPath.move(to: NSPoint(x: 0, y: y))
        gridPath.line(to: NSPoint(x: width, y: y))
    }
    gridPath.stroke()

    func drawImageText(
        _ text: String,
        at point: CGPoint,
        size: CGFloat,
        weight: NSFont.Weight = .regular,
        color: NSColor = .black
    ) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color
        ]
        NSString(string: text).draw(at: point, withAttributes: attributes)
    }

    drawImageText("HW4 scratch work", at: CGPoint(x: 60, y: 460), size: 32, weight: .bold)
    drawImageText("Check the sign when distributing -2 across (x - 3)", at: CGPoint(x: 60, y: 418), size: 20, weight: .medium)
    drawImageText("-2(x - 3) = 10", at: CGPoint(x: 88, y: 338), size: 34, weight: .semibold)
    drawImageText("-2x - 6 = 10", at: CGPoint(x: 88, y: 278), size: 34)
    drawImageText("-2x = 16", at: CGPoint(x: 88, y: 224), size: 34)
    drawImageText("x = -8", at: CGPoint(x: 88, y: 170), size: 34)

    if marked {
        NSColor.systemBlue.withAlphaComponent(0.90).setStroke()
        let markerPath = NSBezierPath()
        markerPath.lineWidth = 10
        markerPath.move(to: NSPoint(x: 70, y: 318))
        markerPath.curve(
            to: NSPoint(x: 410, y: 230),
            controlPoint1: NSPoint(x: 174, y: 348),
            controlPoint2: NSPoint(x: 290, y: 214)
        )
        markerPath.stroke()

        NSColor.systemBlue.withAlphaComponent(0.16).setFill()
        NSBezierPath(
            roundedRect: NSRect(x: 58, y: 208, width: 385, height: 160),
            xRadius: 22,
            yRadius: 22
        ).fill()
        drawImageText("why +6?", at: CGPoint(x: 468, y: 256), size: 30, weight: .bold, color: .systemBlue)
    }

    NSGraphicsContext.restoreGraphicsState()

    guard let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
        throw DemoCourseError.cannotCreateImage(imageURL)
    }
    try pngData.write(to: imageURL, options: .atomic)
}

func resetDemoCourse(at courseURL: URL) throws {
    try fileManager.createDirectory(at: courseURL, withIntermediateDirectories: true)
    try writeDemoLectures(to: courseURL)
    try writeHomeworkPDF(to: courseURL)
    try writeWhiteboardPhoto(to: courseURL, marked: false)

    let addedDocumentURL = courseURL.appendingPathComponent(demoAddedDocumentName)
    if fileManager.fileExists(atPath: addedDocumentURL.path) {
        try fileManager.removeItem(at: addedDocumentURL)
    }

    let generatedMemoryURL = courseURL.appendingPathComponent(".clicky-course", isDirectory: true)
    if fileManager.fileExists(atPath: generatedMemoryURL.path) {
        try fileManager.removeItem(at: generatedMemoryURL)
    }

    print("Created demo course:")
    print(courseURL.path)
    print("")
    print("Open it in Finder with `script/demo_course.sh open`, then choose this folder in Clicky.")
    print("Shortcut: `script/demo_course.sh ready` also seeds local Canvas and opens Finder.")
    print("Next: choose this folder in Clicky, then run `script/demo_course.sh mark` after it is ready.")
    print("Optional course-aware flow: run `script/demo_course.sh canvas` before `mark`.")
    print("Optional image flow: run `script/demo_course.sh photo` after it is ready.")
    print("Optional add-document flow: run `script/demo_course.sh adddoc` while Clicky is running.")
}

func addDemoDocument(at courseURL: URL) throws {
    guard fileManager.fileExists(atPath: courseURL.path) else {
        throw DemoCourseError.missingDemoCourse(courseURL)
    }

    let docURL = courseURL.appendingPathComponent(demoAddedDocumentName)
    try writeText(
        """
        # Lecture 10 - Practice Check

        This is a newly added course note for testing Clicky's live document ingestion loop.

        It connects sign distribution from Lecture 2 to a quick practice habit:
        name the algebra rule first, then check the sign before isolating the variable.

        Try asking Clicky: "how does this new practice note connect to HW4?"
        """,
        to: docURL
    )

    print("Added demo document:")
    print(docURL.path)
    print("")
    print("If Clicky is running with this course, wait a moment, then run `script/demo_course.sh handoff`.")
}

func prepareDemoCourse(at courseURL: URL) throws {
    try resetDemoCourse(at: courseURL)
    try writeDemoCanvasContext(at: courseURL)
    try openDemoCourse(courseURL)

    print("")
    print("Demo course is ready for Clicky:")
    print(courseURL.path)
    print("")
    print("1. Choose this folder in Clicky.")
    print("2. Wait for Clicky to say the course is ready.")
    print("3. Run `script/demo_course.sh mark`.")
    print("4. Ask: \"Clicky, what am I doing wrong here?\"")
}

func playDemoCourse(at courseURL: URL) throws {
    try resetDemoCourse(at: courseURL)
    try writeDemoCanvasContext(at: courseURL)
    try launchClicky(with: courseURL)

    print("")
    print("Waiting a few seconds so Clicky can create course memory and PDF baselines...")
    Thread.sleep(forTimeInterval: 6)

    try markHomework(at: courseURL)
    NSWorkspace.shared.open(courseURL.appendingPathComponent("HW4.pdf"))

    print("")
    print("Demo is staged:")
    print("1. Click the Clicky command dock/menu bar item if it is not visible.")
    print("2. Ask: \"Clicky, what am I doing wrong here?\"")
    print("Expected: Current Work source card, hint-first mode, related Lecture 2, and a small region highlight/whiteboard.")
}

func launchClicky(with courseURL: URL) throws {
    let buildAndRunURL = repoRoot
        .appendingPathComponent("script", isDirectory: true)
        .appendingPathComponent("build_and_run.sh")
    let process = Process()
    process.executableURL = buildAndRunURL
    process.arguments = ["--course-folder", courseURL.path]

    try process.run()
    process.waitUntilExit()

    guard process.terminationStatus == 0 else {
        throw DemoCourseError.cannotLaunchClicky(process.terminationStatus)
    }
}

func writeDemoCanvasContext(at courseURL: URL) throws {
    guard fileManager.fileExists(atPath: courseURL.path) else {
        throw DemoCourseError.missingDemoCourse(courseURL)
    }

    let now = Date()
    let dueAt = now.addingTimeInterval(2 * 24 * 60 * 60)
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    let nowText = formatter.string(from: now)
    let dueText = formatter.string(from: dueAt)

    let workspaceURL = courseURL.appendingPathComponent(".clicky-course", isDirectory: true)
    let canvasURL = workspaceURL.appendingPathComponent("canvas", isDirectory: true)
    let okfCanvasURL = workspaceURL
        .appendingPathComponent("okf", isDirectory: true)
        .appendingPathComponent("canvas", isDirectory: true)
    try fileManager.createDirectory(at: canvasURL, withIntermediateDirectories: true)
    try fileManager.createDirectory(at: okfCanvasURL, withIntermediateDirectories: true)

    let contextText = """
    {
      "course" : {
        "baseURLString" : "https://canvas.demo.local",
        "connectedAt" : "\(nowText)",
        "courseID" : "demo-cs101",
        "courseName" : "Clicky Demo Course",
        "lastSyncedAt" : "\(nowText)"
      },
      "discoveredCourses" : null,
      "endpointPlan" : {
        "assignmentsPathTemplate" : "/api/v1/courses/{course_id}/assignments",
        "coursesPath" : "/api/v1/courses",
        "enrollmentsPathTemplate" : "/api/v1/courses/{course_id}/enrollments",
        "filesPathTemplate" : "/api/v1/courses/{course_id}/files",
        "modulesPathTemplate" : "/api/v1/courses/{course_id}/modules",
        "pagesPathTemplate" : "/api/v1/courses/{course_id}/pages"
      },
      "gradeSignal" : {
        "currentGrade" : "B+",
        "currentScore" : 87.0,
        "finalGrade" : null,
        "finalScore" : null,
        "htmlURLString" : "https://canvas.demo.local/courses/demo-cs101/grades",
        "message" : null,
        "state" : "available",
        "updatedAt" : "\(nowText)"
      },
      "lastErrorMessage" : null,
      "onboardingChoice" : "setupOpened",
      "resources" : [
        {
          "htmlURLString" : null,
          "id" : "lecture-2",
          "kind" : "page",
          "lockedForUser" : false,
          "mimeType" : null,
          "parentTitle" : "Week 2",
          "sizeBytes" : null,
          "sourceResource" : "canvas/pages/lecture-2",
          "title" : "Lecture 2 - Sign Distribution",
          "updatedAt" : "\(nowText)"
        },
        {
          "htmlURLString" : null,
          "id" : "hw4-file",
          "kind" : "file",
          "lockedForUser" : false,
          "mimeType" : "application/pdf",
          "parentTitle" : "Homework",
          "sizeBytes" : null,
          "sourceResource" : "canvas/files/hw4",
          "title" : "HW4.pdf",
          "updatedAt" : "\(nowText)"
        }
      ],
      "syncState" : "connected",
      "updatedAt" : "\(nowText)",
      "upcomingItems" : [
        {
          "dueAt" : "\(dueText)",
          "htmlURLString" : "https://canvas.demo.local/courses/demo-cs101/assignments/hw4",
          "id" : "demo-hw4",
          "kind" : "assignment",
          "lockedForUser" : false,
          "pointsPossible" : 10,
          "sourceResource" : "canvas/assignments/demo-hw4",
          "title" : "Homework 4"
        }
      ]
    }
    """
    try contextText.write(to: canvasURL.appendingPathComponent("context.json"), atomically: true, encoding: .utf8)
    try writeDemoLearnerProfile(at: courseURL, updatedAt: nowText)

    let readmeText = """
    # Canvas Sync

    This demo context simulates a Canvas course locally. It does not contain access tokens.

    - Course: Clicky Demo Course
    - Upcoming: Homework 4
    - Grade signal: B+ (87%)
    """
    try readmeText.write(to: canvasURL.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)

    let indexText = """
    ---
    type: Canvas Context
    title: "Clicky Demo Course Canvas"
    source: "local demo"
    okf_version: "0.1"
    ---

    # Canvas Context

    Canvas connected for demo use.

    - Course: Clicky Demo Course
    - Priority: Homework 4 due soon.
    - Grade signal: B+ (87%). Use this only to tune support level.
    - Safety: Homework 4 is graded coursework, so Clicky should give hints and concept coaching rather than a submission-ready answer.
    - Related material: Lecture 2 - Sign Distribution.
    """
    try indexText.write(to: okfCanvasURL.appendingPathComponent("index.md"), atomically: true, encoding: .utf8)

    print("Seeded demo Canvas context:")
    print(canvasURL.appendingPathComponent("context.json").path)
    print("")
    print("Next: run `script/demo_course.sh mark`, then ask Clicky what you are missing on HW4.")
}

func writeDemoLearnerProfile(at courseURL: URL, updatedAt: String) throws {
    let workspaceURL = courseURL.appendingPathComponent(".clicky-course", isDirectory: true)
    try fileManager.createDirectory(at: workspaceURL, withIntermediateDirectories: true)

    let workspaceID = stableWorkspaceIdentifier(for: courseURL.standardizedFileURL)
    let text = """
    ---
    type: Learner Profile
    course_id: "\(workspaceID)"
    onboarding_completed: true
    setup_source: "demo_seed"
    planning_model: "claude-opus"
    preferred_style: "visual and diagram-first"
    answer_length: "step-by-step"
    quiz_frequency: "frequent"
    analogy_preference: "use analogies"
    study_focus: "coursework support"
    support_preference: "mistake-checking"
    onboarding_path: "notch quick setup with Canvas signals"
    onboarding_cue: "diagrams, guided steps, coursework, mistakes; next assignment: Homework 4, guided grade support"
    canvas_course_name: "Clicky Demo Course"
    canvas_priority: "Assignment: Homework 4 (in 2 days)"
    canvas_grade_signal: "current B+ (87%)"
    canvas_course_load_signal: "1 synced graded item"
    canvas_resource_signal: "Canvas: 1 page · 1 file; anchors: HW4.pdf"
    learner_mode: "Mistake-check coach"
    learner_mode_summary: "visual and diagram-first, guided steps, frequent checkpoints, mistake-checking, focused on coursework support"
    learner_mode_reason: "onboarding: visual and diagram-first; pace: step-by-step; focus: coursework support; support: mistake-checking; Canvas: Assignment: Homework 4 (in 2 days); grades: current B+ (87%)"
    live_tutor_contract: "walk in small steps; draw or highlight when the screen has a useful target; call out likely mistakes; end with one checkpoint; connect relevant material to the next Canvas priority"
    opus_support_level: "guided support: explain the main move, then test one weak spot"
    opus_teaching_move: "anchor on the visible slide, use a small diagram or screen mark when it clarifies"
    opus_visual_policy: "prefer one small highlight, path, or whiteboard when the screen has a useful target"
    opus_checkpoint_cadence: "offer one quick checkpoint after explanations, especially before exams or quizzes"
    opus_canvas_policy: "prioritize Assignment: Homework 4 (in 2 days) when relevant, but teach concepts instead of completing graded work"
    opus_course_map_policy: "use the Canvas module/page/file map to route vague screen questions to the nearest lecture, reading, or file before answering"
    opus_next_action: "connect the current material to the next Canvas priority, then give one practice check"
    opus_execution_focus: "Connect the visible material to Homework 4 without solving graded work"
    opus_execution_sequence: "start from the visible screen or best course source -> walk through the concept in guided steps -> add one highlight or whiteboard sketch when it clarifies -> call out likely mistakes before revealing the next step -> tie the concept to the Canvas priority only when relevant"
    opus_execution_source_strategy: "route vague questions through the Canvas module/page/file map, then cite the matching local or Canvas source"
    opus_execution_checkpoint: "end with one concept check tied to the upcoming graded item"
    last_preference_signal: "style: visual and diagram-first, pace: step-by-step, check-ins: frequent, support: mistake-checking"
    last_updated: "\(updatedAt)"
    ---

    # Learner

    - Course: Clicky Demo Course
    - Onboarding: complete
    - Planning model: Claude Opus
    - Preferred style: visual and diagram-first
    - Answer length: step-by-step
    - Quiz frequency: frequent
    - Analogies: use analogies
    - Study focus: coursework support
    - Support: mistake-checking
    - Onboarding cue: diagrams, guided steps, coursework, mistakes; next assignment: Homework 4, guided grade support

    ## Learner Mode

    - Mode: Mistake-check coach
    - Summary: visual and diagram-first, guided steps, frequent checkpoints, mistake-checking, focused on coursework support
    - Live tutor contract: walk in small steps; draw or highlight when the screen has a useful target; call out likely mistakes; end with one checkpoint; connect relevant material to the next Canvas priority

    ## Current Opus Execution Plan

    - Focus: Connect the visible material to Homework 4 without solving graded work
    - Sequence: start from the visible screen or best course source -> walk through the concept in guided steps -> add one highlight or whiteboard sketch when it clarifies -> call out likely mistakes before revealing the next step -> tie the concept to the Canvas priority only when relevant
    - Source strategy: route vague questions through the Canvas module/page/file map, then cite the matching local or Canvas source
    - Checkpoint: end with one concept check tied to the upcoming graded item

    ## How Clicky Will Teach

    - Start from: Connect the visible material to Homework 4 without solving graded work
    - Teaching flow: start from the visible screen or best course source -> walk through the concept in guided steps -> add one highlight or whiteboard sketch when it clarifies -> call out likely mistakes before revealing the next step -> tie the concept to the Canvas priority only when relevant
    - Sources: route vague questions through the Canvas module/page/file map, then cite the matching local or Canvas source
    - Visuals and checks: prefer one small highlight, path, or whiteboard when the screen has a useful target; end with one concept check tied to the upcoming graded item
    - Canvas and safety: prioritize Assignment: Homework 4 (in 2 days) when relevant, but teach concepts instead of completing graded work; for assignments, quizzes, and exams, coach the underlying ideas and do not produce a full submission-ready answer
    - Retune anytime: say "make it more visual", "go step by step", "quiz me", or "no analogies".
    """

    try text.write(to: workspaceURL.appendingPathComponent("learner.md"), atomically: true, encoding: .utf8)
    try text.write(to: workspaceURL.appendingPathComponent("learner-profile.md"), atomically: true, encoding: .utf8)
}

func stableWorkspaceIdentifier(for url: URL) -> String {
    let allowedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
    return url.path
        .lowercased()
        .unicodeScalars
        .map { allowedCharacters.contains($0) ? Character($0) : "-" }
        .reduce(into: "") { $0.append($1) }
}

func markHomework(at courseURL: URL) throws {
    let pdfURL = courseURL.appendingPathComponent("HW4.pdf")
    guard fileManager.fileExists(atPath: pdfURL.path) else {
        throw DemoCourseError.missingPDF(pdfURL)
    }
    guard let document = PDFDocument(url: pdfURL) else {
        throw DemoCourseError.cannotLoadPDF(pdfURL)
    }
    guard let page = document.page(at: 1) else {
        throw DemoCourseError.missingPDFPage(2)
    }

    let existingDemoMarks = page.annotations.filter { annotation in
        annotation.contents == "Clicky demo Pencil mark"
    }
    existingDemoMarks.forEach(page.removeAnnotation)

    let markBounds = CGRect(x: 64, y: 426, width: 210, height: 114)
    let annotation = PDFAnnotation(bounds: markBounds, forType: .ink, withProperties: nil)
    annotation.contents = "Clicky demo Pencil mark"
    annotation.color = NSColor.systemBlue.withAlphaComponent(0.88)
    let path = NSBezierPath()
    path.move(to: CGPoint(x: markBounds.minX + 8, y: markBounds.maxY - 20))
    path.curve(
        to: CGPoint(x: markBounds.maxX - 8, y: markBounds.minY + 24),
        controlPoint1: CGPoint(x: markBounds.minX + 70, y: markBounds.maxY - 8),
        controlPoint2: CGPoint(x: markBounds.maxX - 72, y: markBounds.minY + 8)
    )
    annotation.add(path)
    page.addAnnotation(annotation)

    guard document.write(to: pdfURL) else {
        throw DemoCourseError.cannotCreatePDF(pdfURL)
    }

    print("Marked HW4.pdf page 2:")
    print(pdfURL.path)
    print("")
    print("Next: ask Clicky, \"what am I doing wrong here?\"")
}

func markWhiteboardPhoto(at courseURL: URL) throws {
    let imageURL = courseURL.appendingPathComponent("Whiteboard Photo.png")
    guard fileManager.fileExists(atPath: imageURL.path) else {
        throw DemoCourseError.missingImage(imageURL)
    }

    try writeWhiteboardPhoto(to: courseURL, marked: true)

    print("Updated Whiteboard Photo.png:")
    print(imageURL.path)
    print("")
    print("Next: ask Clicky, \"explain what I marked in this image.\"")
}

func readJSONDictionary(at url: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: url),
          let object = try? JSONSerialization.jsonObject(with: data),
          let dictionary = object as? [String: Any] else {
        return nil
    }
    return dictionary
}

func readJSONArray(at url: URL) -> [[String: Any]]? {
    guard let data = try? Data(contentsOf: url),
          let object = try? JSONSerialization.jsonObject(with: data),
          let array = object as? [[String: Any]] else {
        return nil
    }
    return array
}

func frontMatterValue(_ key: String, in text: String) -> String? {
    let prefix = "\(key):"
    for line in text.components(separatedBy: .newlines) {
        guard line.hasPrefix(prefix) else { continue }
        let rawValue = line
            .dropFirst(prefix.count)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if rawValue.hasPrefix("\""), rawValue.hasSuffix("\""), rawValue.count >= 2 {
            return String(rawValue.dropFirst().dropLast())
        }
        return rawValue.isEmpty ? nil : rawValue
    }
    return nil
}

func relativeDueText(from isoText: String?) -> String? {
    guard let isoText else { return nil }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    guard let date = formatter.date(from: isoText) else { return nil }
    let relativeFormatter = RelativeDateTimeFormatter()
    relativeFormatter.unitsStyle = .full
    return relativeFormatter.localizedString(for: date, relativeTo: Date())
}

func courseRelativePath(_ path: String, courseURL: URL) -> String {
    let coursePath = courseURL.standardizedFileURL.path
    guard path.hasPrefix(coursePath) else { return path }
    let startIndex = path.index(path.startIndex, offsetBy: coursePath.count)
    let relative = String(path[startIndex...]).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    return relative.isEmpty ? courseURL.lastPathComponent : relative
}

func pageLabel(from latest: [String: Any]) -> String? {
    guard let pageIndex = latest["activePageIndex"] as? Int else { return nil }
    return "page \(pageIndex + 1)"
}

func currentWorkPhrase(from latest: [String: Any]) -> String {
    let fileDisplayName = latest["fileDisplayName"] as? String ?? "the current work"
    if let pageLabel = pageLabel(from: latest) {
        return "\(fileDisplayName) \(pageLabel)"
    }
    return fileDisplayName
}

func suggestedAsk(from latest: [String: Any]) -> String {
    let fileDisplayName = latest["fileDisplayName"] as? String ?? "this work"
    let phrase = currentWorkPhrase(from: latest)
    if fileDisplayName.lowercased().hasSuffix(".png")
        || fileDisplayName.lowercased().hasSuffix(".jpg")
        || fileDisplayName.lowercased().hasSuffix(".jpeg") {
        return "Clicky, explain what I marked in \(fileDisplayName)."
    }

    if latest["safetyMode"] as? String == "courseworkHinting" {
        return "Clicky, what am I missing on \(phrase)?"
    }

    return "Clicky, explain what I marked on \(phrase)."
}

func suggestedVisualAsk(from latest: [String: Any]) -> String {
    let phrase = currentWorkPhrase(from: latest)
    if latest["safetyMode"] as? String == "courseworkHinting" {
        return "Show me visually: what am I missing on my current work, \(phrase)? Give a hint, not the final answer."
    }
    return "Show me visually what changed on \(phrase)."
}

func printDemoHandoff(at courseURL: URL) throws {
    guard fileManager.fileExists(atPath: courseURL.path) else {
        throw DemoCourseError.missingDemoCourse(courseURL)
    }

    let workspaceURL = courseURL.appendingPathComponent(".clicky-course", isDirectory: true)
    let manifestURL = workspaceURL.appendingPathComponent("manifest.json")
    let latestURL = workspaceURL
        .appendingPathComponent("continuity", isDirectory: true)
        .appendingPathComponent("latest.json")
    let learnerURL = workspaceURL.appendingPathComponent("learner.md")
    let canvasURL = workspaceURL
        .appendingPathComponent("canvas", isDirectory: true)
        .appendingPathComponent("context.json")
    let sourceMapURL = workspaceURL.appendingPathComponent("source-map.json")

    let manifest = readJSONDictionary(at: manifestURL)
    let latest = readJSONDictionary(at: latestURL)
    let canvas = readJSONDictionary(at: canvasURL)
    let sourceMap = readJSONArray(at: sourceMapURL) ?? []
    let learnerText = (try? String(contentsOf: learnerURL, encoding: .utf8)) ?? ""
    let learnerProfilePath = fileManager.fileExists(atPath: learnerURL.path)
        ? courseRelativePath(learnerURL.path, courseURL: courseURL)
        : nil
    let addedDemoDocumentURL = courseURL.appendingPathComponent(demoAddedDocumentName)
    let addedDemoDocumentExists = fileManager.fileExists(atPath: addedDemoDocumentURL.path)
    let addedDemoDocumentIndexed = sourceMap.contains { source in
        (source["fileName"] as? String) == demoAddedDocumentName
            || (source["relativePath"] as? String) == demoAddedDocumentName
    }

    let indexedCount = manifest?["indexedDocumentCount"] as? Int
    let ingestionState = manifest?["ingestionState"] as? String
    let learnerMode = frontMatterValue("learner_mode", in: learnerText) ?? "not seeded yet"
    let learnerStyle = frontMatterValue("preferred_style", in: learnerText)
    let supportPreference = frontMatterValue("support_preference", in: learnerText)
    let courseName = (canvas?["course"] as? [String: Any])?["courseName"] as? String
        ?? manifest?["displayName"] as? String
        ?? courseURL.lastPathComponent
    let upcomingItem = (canvas?["upcomingItems"] as? [[String: Any]])?.first
    let canvasTitle = upcomingItem?["title"] as? String
    let canvasDue = relativeDueText(from: upcomingItem?["dueAt"] as? String)
    let gradeSignal = canvas?["gradeSignal"] as? [String: Any]
    let gradeText = gradeSignal?["currentGrade"] as? String
    let scoreText = (gradeSignal?["currentScore"] as? Double).map { "\(Int($0))%" }
    let resources = canvas?["resources"] as? [[String: Any]]
    let canvasRelatedLecture = resources?
        .compactMap { $0["title"] as? String }
        .first { $0.localizedCaseInsensitiveContains("Lecture 2") }
    let persistedRelatedSourceIDs = latest?["relatedSourceIDs"] as? [String] ?? []
    let persistedRelatedSourceNames = persistedRelatedSourceIDs.compactMap { relatedID in
        sourceMap.first { ($0["id"] as? String) == relatedID }?["fileName"] as? String
    }
    let relatedLecture = persistedRelatedSourceNames.first
        ?? canvasRelatedLecture
    let latestFile = latest?["fileDisplayName"] as? String
    let latestPreview = latest?["handwritingPreviewText"] as? String
    let latestSafety = latest?["safetyMode"] as? String
    let latestFriendlyMode = latest?["mode"] as? String
    let latestFriendlySafety = latest?["safety"] as? String
    let latestFriendlyCanvasMatch = latest?["canvas_match"] as? String
    let sourceFilePath: String? = {
        guard let sourceFileURLString = latest?["sourceFileURL"] as? String,
              let url = URL(string: sourceFileURLString) else {
            return nil
        }
        return courseRelativePath(url.path, courseURL: courseURL)
    }()

    print("Clicky demo handoff")
    print("===================")
    print("Course: \(courseName)")
    print("Folder: \(courseURL.path)")

    if let ingestionState, let indexedCount {
        print("Workspace: \(ingestionState), \(indexedCount) indexed documents")
    } else {
        print("Workspace: not generated yet - choose this folder in Clicky, then wait for course memory.")
    }
    if addedDemoDocumentExists {
        print("Added document: \(demoAddedDocumentName) - \(addedDemoDocumentIndexed ? "indexed" : "waiting for Clicky")")
    }

    var learnerLine = learnerMode
    if let learnerStyle { learnerLine += " - \(learnerStyle)" }
    if let supportPreference { learnerLine += " - \(supportPreference)" }
    print("Learner: \(learnerLine)")
    if let learnerProfilePath {
        print("Learner file: \(learnerProfilePath)")
    }

    if let canvasTitle {
        var canvasLine = canvasTitle
        if let canvasDue { canvasLine += " due \(canvasDue)" }
        if let gradeText {
            canvasLine += " - current \(gradeText)"
            if let scoreText { canvasLine += " (\(scoreText))" }
        }
        print("Canvas: \(canvasLine)")
    } else {
        print("Canvas: not seeded - run `script/demo_course.sh canvas` for the course-aware demo.")
    }

    print("")
    print("Current work")
    if let latest, let latestFile {
        var workLine = latestFile
        if let page = pageLabel(from: latest) { workLine += " - \(page)" }
        if let latestSafety { workLine += " - \(latestSafety)" }
        print("- \(workLine)")
        if let latestPreview { print("- Markup: \(latestPreview)") }
        if let latestFriendlyMode, let latestFriendlySafety {
            var metadataLine = "\(latestFriendlyMode) - \(latestFriendlySafety)"
            if let latestFriendlyCanvasMatch { metadataLine += " - \(latestFriendlyCanvasMatch)" }
            print("- Continuity metadata: \(metadataLine)")
        }
        if let sourceFilePath { print("- Source file: \(sourceFilePath)") }
        if let relatedLecture { print("- Related course source: \(relatedLecture)") }
        if persistedRelatedSourceNames.count > 1 {
            print("- Other linked sources: \(persistedRelatedSourceNames.dropFirst().joined(separator: ", "))")
        }
    } else {
        print("- No current work yet.")
        print("- Run `script/demo_course.sh mark` after Clicky has created the initial PDF baseline.")
    }

    print("")
    print("Ask next")
    if let latest {
        print("- Text: \(suggestedAsk(from: latest))")
        print("- Visual: \(suggestedVisualAsk(from: latest))")
    } else {
        print("- Text: Clicky, what is going on here?")
        print("- Then run `script/demo_course.sh mark` and ask what you are missing.")
    }
    if addedDemoDocumentIndexed {
        print("- New note: Clicky, how does Lecture 10 - Practice Check connect to HW4?")
    }
    print("- Learner retune: Clicky, make it visual, go step by step, quiz me, and when I am on homework check my work for mistakes with no analogies.")

    print("")
    print("Expected UI")
    if latest != nil {
        print("- Command dock: Hint + current work context + markup signal")
        print("- Course badge: opens learner.md from the command dock")
        print("- Learner loop: preference asks update learner.md and briefly show Learner memory updated")
        print("- Course memory: .clicky-course/okf/about.md explains the inspectable OKF bundle")
        print("- Continuity memory: latest.json has friendly file/page/mode/safety/canvas fields")
        print("- Ingestion loop: new files added to the course folder appear in course memory")
        if addedDemoDocumentIndexed {
            print("- New note grounding: asking about Lecture 10 can show it as the visible source card")
        }
        print("- Source card: Current Work thumbnail/preview, with Canvas Homework 4 when seeded")
        print("- Drawing loop: immediate marked-region highlight, then a compact whiteboard if useful")
        print("- Safety: hint-first coaching for graded work, not a submission-ready answer")
    } else {
        print("- Onboarding or command dock should point at this course folder")
        print("- OKF/wiki files should appear under `.clicky-course` after ingestion")
    }
}

func printPath(_ courseURL: URL) {
    print(courseURL.path)
}

func openDemoCourse(_ courseURL: URL) throws {
    guard fileManager.fileExists(atPath: courseURL.path) else {
        throw DemoCourseError.missingDemoCourse(courseURL)
    }
    NSWorkspace.shared.activateFileViewerSelecting([courseURL])
    print("Opened demo course in Finder:")
    print(courseURL.path)
}

func run() throws {
    let arguments = Array(CommandLine.arguments.dropFirst())
    let command = arguments.first ?? "reset"
    let courseURL = resolvedCourseURL(from: arguments.dropFirst().first)

    switch command {
    case "play", "demo":
        try playDemoCourse(at: courseURL)
    case "ready", "prepare", "setup":
        try prepareDemoCourse(at: courseURL)
    case "reset":
        try resetDemoCourse(at: courseURL)
    case "canvas":
        try writeDemoCanvasContext(at: courseURL)
    case "mark":
        try markHomework(at: courseURL)
    case "photo", "image":
        try markWhiteboardPhoto(at: courseURL)
    case "adddoc", "add-document", "add-note":
        try addDemoDocument(at: courseURL)
    case "handoff", "status", "next":
        try printDemoHandoff(at: courseURL)
    case "open":
        try openDemoCourse(courseURL)
    case "path":
        printPath(courseURL)
    case "help", "--help", "-h":
        print("""
        Usage:
          script/demo_course.sh ready [course-folder]
          script/demo_course.sh play [course-folder]
          script/demo_course.sh reset [course-folder]
          script/demo_course.sh canvas [course-folder]
          script/demo_course.sh mark [course-folder]
          script/demo_course.sh photo [course-folder]
          script/demo_course.sh adddoc [course-folder]
          script/demo_course.sh handoff [course-folder]
          script/demo_course.sh open [course-folder]
          script/demo_course.sh path [course-folder]

        Default folder:
          \(defaultCourseURL.path)

        Fast demo:
          `ready` resets the demo folder, seeds local Canvas context, and opens it in Finder.
          `play` also builds/runs Clicky with the demo course, waits briefly, marks HW4, and opens the PDF.
          `adddoc` adds a new lecture note to prove live course-folder ingestion.
          `handoff` reads the generated course memory and prints the next live demo ask.
        """)
    default:
        throw DemoCourseError.unknownCommand(command)
    }
}

do {
    try run()
} catch {
    let message = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
    fputs("demo_course: \(message)\n", stderr)
    exit(1)
}
