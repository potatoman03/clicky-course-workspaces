# Clicky Demo Course

Use this helper to create a tiny local course folder for testing the Course Workspaces MVP.

Fast path:

```sh
script/demo_course.sh play
```

This resets the demo folder, seeds local Canvas context, builds/runs Clicky with that course folder, waits briefly for course memory, marks `HW4.pdf`, and opens the PDF. Then ask:

```text
Clicky, what am I doing wrong here?
```

For a live checklist sourced from the generated course memory:

```sh
script/demo_course.sh handoff
```

To test the learner-memory loop, ask:

```text
Clicky, make it visual, go step by step, quiz me, and when I am on homework check my work for mistakes with no analogies.
```

Expected: the command dock briefly says `Learner memory updated`, and clicking the `Clicky` course badge opens `.clicky-course/learner.md` with a `Mistake-check coach` plan.

To test the add-new-document loop while Clicky is running:

```sh
script/demo_course.sh adddoc
script/demo_course.sh handoff
```

Expected: `handoff` prints `Lecture 10 - Practice Check.md - indexed` once Clicky has picked up the new note from the course folder.

Expected fast-path demo:

- the command dock shows `Homework 4`, `Hint`, page/update context, and a compact markup/diff signal
- clicking the `Clicky` course badge in the command dock opens `.clicky-course/learner.md`
- learner preference asks update the Opus plan in `.clicky-course/learner.md`
- `.clicky-course/okf/about.md` explains the inspectable course-memory bundle
- a new note dropped into the course folder appears in course memory
- the source card shows `Current Work`, page 2, `Canvas: Homework 4`, and a related Lecture 2 source
- the answer stays in hint-first mode
- the fallback visual loop highlights the detected marked region and can show a compact whiteboard that checks the likely mistake
- `.clicky-course/continuity/latest.json` includes friendly `file`, `page`, `mode`, `safety`, and `canvas_match` fields for demo inspection

Manual path:

```sh
script/demo_course.sh reset
```

Then reveal the folder and choose it in Clicky:

```sh
script/demo_course.sh open
```

For the course-aware demo, seed a local Canvas context after the folder exists:

```sh
script/demo_course.sh canvas
```

This does not use real Canvas credentials. It writes a local demo assignment, due date, grade signal, and related lecture metadata into `.clicky-course/canvas/`.

After Clicky says the course is ready, simulate an iPad/Pencil update:

```sh
script/demo_course.sh mark
```

Then confirm the exact next ask and expected UI:

```sh
script/demo_course.sh handoff
```

Then ask:

```text
Clicky, what am I doing wrong here?
```

Expected demo:

- the command dock shows `HW4.pdf` as latest current work with the markup/diff signal
- the command dock course badge opens the inspectable learner profile
- the source card shows `Current Work`, page 2, a highlighted marked region, and `Canvas: Homework 4` when the demo Canvas context is seeded
- the answer stays in hint-first mode
- the fallback whiteboard connects the marked area to Lecture 2 and ends with a likely-mistake check

To test image or whiteboard-photo continuity, reset or reuse the same demo course, wait for Clicky to be ready, then run:

```sh
script/demo_course.sh photo
```

Then ask:

```text
Clicky, explain what I marked in this image.
```

Expected image demo:

- the command dock shows `Whiteboard Photo.png` as latest image work
- the source card shows `Current Work`, `image`, and an image thumbnail
- Clicky treats the whole image as the current handwritten work region
- the quick ask uses image-specific language instead of a generic stuck prompt

To test live document ingestion, reset or reuse the same demo course, wait for Clicky to be ready, then run:

```sh
script/demo_course.sh adddoc
script/demo_course.sh handoff
```

Then ask:

```text
Clicky, how does this new practice note connect to HW4?
```

Expected add-document demo:

- `handoff` shows `Lecture 10 - Practice Check.md - indexed`
- Clicky can cite the new practice note alongside Lecture 2 and HW4
- the command dock stays usable without reopening the course setup flow

The default folder is:

```text
demo/Clicky Demo Course
```
