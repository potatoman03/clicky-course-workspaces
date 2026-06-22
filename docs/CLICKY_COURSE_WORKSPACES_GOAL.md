# Clicky Course Workspaces Goal Prompt

## Canonical Spec Reference

Use the product spec as the source of truth for product direction:

`/Users/jon/Documents/Codex/2026-06-17/farzaa-clicky-https-github-com-farzaa/outputs/clicky-course-workspaces-spec.md`

When building this fork, keep the implementation aligned with the spec sections:

- Core Principles
- Menu-Bar Panel
- Course Shelf
- Command Dock
- New Document Ingestion Loop
- Source Card
- Drawing and Whiteboard Loop
- Course Workspace
- Build Plan
- UX Guardrails

## Product Prompt

You are building Clicky Course Workspaces, a native macOS learning companion for students.

Preserve Clicky's original magic: a small menu-bar companion, push-to-talk, screen awareness, voice, cursor pointing, and almost no visible chrome. Do not turn the product into a dashboard, LMS, generic chat app, or study portal.

The student should be able to:

1. Add a course folder.
2. Drop new course documents into the folder or onto Clicky.
3. Open a lecture, slide, PDF, assignment, notebook, or reading.
4. Ask "Clicky, what is going on here?"
5. Receive a short explanation grounded in their course materials.
6. See small source cards that cite the relevant lecture, slide, page, or note.
7. Ask Clicky to draw, highlight, or whiteboard the concept when useful.

The product should hide technical machinery. Students should see friendly concepts like "course memory," "sources," "ready," and "linking," not implementation terms like RAG, vector database, embeddings, OKF generation, or agent orchestration.

## Implementation Stance

Build this as a careful fork, not a rewrite.

Keep:

- menu-bar-only app shape
- compact panel
- global push-to-talk loop
- screenshot and overlay pipeline
- existing worker proxy boundary
- current screen pointing mechanic

Add:

- course workspace model
- course folder onboarding
- document ingestion states
- local `.clicky-course/` workspace
- OKF-ready folders and manifest
- learner profile file
- source-card UI surface
- drawing/whiteboard command model
- Canvas-ready architecture

Start small. The first useful product slice is local course folder setup and document ingestion, not Canvas, full agentic OKF enrichment, or a large whiteboard.
