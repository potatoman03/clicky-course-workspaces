# Clicky Course Workspaces

Clicky Course Workspaces is a product fork of [farzaa/clicky](https://github.com/farzaa/clicky): a native macOS learning companion that keeps Clicky's menu-bar, push-to-talk, screen-aware cursor magic, then adds student-specific course grounding.

The goal is simple: a student points Clicky at a real course folder, opens their slides/PDFs/notes/homework, and asks what is going on. Clicky answers from the course context, shows the source it used, and can point, highlight, or sketch a compact whiteboard when that helps.

## What Changed

This fork keeps the original Clicky shape:

- menu-bar-only macOS app
- global push-to-talk
- screen capture on demand
- cursor overlay and pointing loop
- Claude + ElevenLabs + transcription through a Cloudflare Worker

It adds the course workspace product layer:

- course folder onboarding from the notch
- drag-and-drop course setup and document ingestion
- local `.clicky-course/` memory beside the student's files
- OKF-ready course memory bundle and inspectable markdown index
- learner profile memory for style, pace, quiz preference, Canvas hints, and tutoring mode
- command dock that wraps the Mac safe-area/notch band
- source cards with course citations, snippets, previews, and related-source links
- screen annotation and compact whiteboard loops
- current-work continuity for edited PDFs/images/assignments
- Canvas-ready context stores and API request builders
- visible Dock/Show cursor control in the menu-bar panel
- debug logging and local build/run scripts for repeatable development

## Product Behavior

The intended student flow:

1. Launch Clicky Course.
2. Choose or drop a course folder.
3. Clicky creates `.clicky-course/` next to the course files.
4. Add slides, PDFs, notes, assignments, or readings by dropping them into the folder or onto Clicky.
5. Open course material and ask with push-to-talk.
6. Clicky answers from course memory first, using the visible screen as an anchor rather than the whole answer.
7. When useful, Clicky shows a source card, points at the relevant area, or draws a small whiteboard/explanation.

The UX should stay small and native. This is not meant to become a dashboard, LMS clone, or generic chat window.

## Running Locally

### Prerequisites

- macOS 14.2+
- Xcode 15+
- Node.js 18+
- Cloudflare account
- API keys for Anthropic, AssemblyAI, and ElevenLabs

### Build and Run the App

The easiest local path is the project script:

```sh
./script/build_and_run.sh --course-folder /Users/jon/Documents/Test
```

That builds the app, signs it for local development, installs it to:

```text
~/Applications/Clicky Course.app
```

and launches it with the selected course folder.

To point the app at a different Worker for your own API credits:

```sh
CLICKY_WORKER_BASE_URL="https://your-worker.workers.dev" ./script/build_and_run.sh --course-folder /path/to/course
```

The build script writes `ClickyWorkerBaseURL` into the built app before signing.

### Xcode

You can also open the project directly:

```sh
open leanring-buddy.xcodeproj
```

Use the `leanring-buddy` scheme. The name is inherited from upstream Clicky.

## Worker and API Keys

The app does not ship raw API keys. It talks to the Worker, and the Worker talks to Anthropic, AssemblyAI, and ElevenLabs.

Worker routes:

- `POST /chat` -> Anthropic Messages API
- `POST /tts` -> ElevenLabs text-to-speech
- `POST /transcribe-token` -> short-lived AssemblyAI streaming token

Set secrets with Wrangler:

```sh
cd worker
npm install
npx wrangler secret put ANTHROPIC_API_KEY
npx wrangler secret put ASSEMBLYAI_API_KEY
npx wrangler secret put ELEVENLABS_API_KEY
```

Set the non-secret ElevenLabs voice ID in `worker/wrangler.toml`:

```toml
[vars]
ELEVENLABS_VOICE_ID = "your-voice-id"
```

Deploy:

```sh
npx wrangler deploy
```

For local Worker development, create `worker/.dev.vars` with your own values. That file is ignored by git. A safe template lives at `worker/.dev.vars.example`.

## Demo Course

There is a tiny local demo course generator:

```sh
script/demo_course.sh play
```

It creates `demo/Clicky Demo Course`, seeds course materials, adds local Canvas-like context, runs Clicky, marks a homework PDF, and opens it.

Then ask:

```text
Clicky, what am I doing wrong here?
```

More demo commands are documented in [docs/DEMO_COURSE.md](docs/DEMO_COURSE.md).

## Project Map

Important app files:

- `leanring-buddy/CompanionManager.swift` - central voice, turn, overlay, source-card, drawing, and docking state
- `leanring-buddy/CompanionPanelView.swift` - menu-bar panel UI
- `leanring-buddy/MenuBarPanelManager.swift` - AppKit menu-bar panel and command dock window management
- `leanring-buddy/OverlayWindow.swift` - full-screen cursor/annotation/source overlay
- `leanring-buddy/CourseWorkspaceStore.swift` - course workspace state, ingestion, continuity, learner memory, and source matching
- `leanring-buddy/CourseMemoryReader.swift` - reads `.clicky-course/` memory back into grounding context
- `leanring-buddy/CourseOKFBundleWriter.swift` - writes OKF-ready markdown/index bundles
- `leanring-buddy/CourseNotchOnboardingView.swift` - notch-first course onboarding flow
- `leanring-buddy/CourseCommandDockView.swift` - compact command dock UI
- `leanring-buddy/CourseSourceCardView.swift` - source citation and preview UI
- `leanring-buddy/CourseScreenAnnotation.swift` - annotation and whiteboard data models
- `leanring-buddy/CourseCanvasContextStore.swift` and `CourseCanvasSyncService.swift` - Canvas-ready local context and API sync support

Worker files:

- `worker/src/index.ts` - Cloudflare Worker proxy
- `worker/wrangler.toml` - Worker config and non-secret vars
- `worker/.dev.vars.example` - local env template with placeholders only

Docs and scripts:

- `docs/CLICKY_COURSE_WORKSPACES_GOAL.md` - product direction and implementation stance
- `docs/DEMO_COURSE.md` - demo workflow
- `script/build_and_run.sh` - local build/install/run helper
- `script/demo_course.sh` - demo course orchestration
- `script/create_demo_course.swift` - demo material generator

## Development Notes

The fork currently tracks the product branch:

```sh
git checkout feature/course-workspaces
```

Useful checks:

```sh
xcodebuild test \
  -project leanring-buddy.xcodeproj \
  -scheme leanring-buddy \
  -configuration Debug \
  -derivedDataPath build/DerivedData \
  -destination 'platform=macOS,arch=arm64' \
  PRODUCT_BUNDLE_IDENTIFIER=com.jon.clicky.courseworkspaces \
  ENABLE_DEBUG_DYLIB=NO \
  CODE_SIGN_IDENTITY=- \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGNING_REQUIRED=YES
```

Local diagnostics are written to:

```text
~/Library/Logs/Clicky/permissions.log
```

Ignored local-only paths include:

- `worker/.dev.vars`
- `.codex/`
- `build/`
- `demo/`
- Xcode `xcuserdata`
- `worker/node_modules/`

## Source of Truth

This fork started from upstream Clicky and should preserve its best qualities: fast push-to-talk, low visible chrome, cursor presence, and playful screen-aware teaching.

The course-specific spec and build direction live in:

- [docs/CLICKY_COURSE_WORKSPACES_GOAL.md](docs/CLICKY_COURSE_WORKSPACES_GOAL.md)
- [docs/DEMO_COURSE.md](docs/DEMO_COURSE.md)
