# Interview Doctor for Mac

A native SwiftUI workspace for macOS 14+, independent of the Next.js web UI.
Both clients use the existing FastAPI backend. The Mac app supports all four
interview modes, PDF resume upload with embedding consent, configurable AI
providers, native microphone recording and audio playback, transcripts,
evaluation reports, plain-text exports, and immediate session deletion.

The Mac voice experience is turn-based: record an answer, stop, then send.
Answers are limited to five minutes. The web app retains its existing streaming
and turn-based experiences. Neither frontend needs to run for the other to work.

## Start the backend

Configure `backend/.env` as usual and add a separate long private passphrase:

```dotenv
DESKTOP_ACCESS_PASSPHRASE=your-long-private-desktop-passphrase
```

Keep `BACKEND_API_TOKEN` and provider credentials on the server. Never paste
`BACKEND_API_TOKEN` into the Mac app. Restart the backend after configuration.
For local infrastructure and API development, from the repository root:

```bash
docker compose up -d postgres redis
cd backend
uv run uvicorn app.main:app --reload
```

Alternatively, `docker compose up --build backend` starts the API and its
infrastructure without the web frontend.

## Build and open

Install Apple's Command Line Tools (`xcode-select --install`) or Xcode, with
Swift 6.0 or newer. From the repository root:

```bash
./macos/build-app.sh
open "macos/build/Interview Doctor.app"
```

Connect to `http://localhost:8000` and enter the desktop passphrase. Hosted
backends must use HTTPS. The URL is the backend root, without `/api/v1`.
Run the packaged `.app`, rather than `swift run`, so macOS can associate the
microphone privacy prompt and sandbox permissions with the app bundle.

The script builds for the current machine's architecture, creates a `.app`,
and signs it locally with an ad-hoc identity. It uses workspace-local caches
and disables SwiftPM's manifest sandbox for this dependency-free package to
support restricted development environments. The resulting app itself **is
sandboxed**, with network, microphone, and user-selected file permissions.

For an optimized local build:

```bash
./macos/build-app.sh release
```

For distribution, use an Apple Developer signing identity via
`CODE_SIGN_IDENTITY`, then notarize/staple the app with your own Apple Developer
credentials. This repository does not create a notarized public installer.
For Intel distribution, build on Intel or configure an appropriate universal
build using Xcode. No third-party Swift dependencies are required.

## Mac controls

- `⌘N`: new interview setup; finish the active interview before starting another.
- `⌘R`: refresh the current interview when no answer is pending.
- `⇧⌘M`: start recording an answer.
- `⌘Return`: send a completed recording.
- `⌘,`: connection, expiry, and privacy settings.
- Toolbar: finish and evaluate, export, or delete a completed interview.

The app respects the system appearance and uses native sidebar navigation,
settings, file dialogs, keyboard shortcuts, selectable transcripts, and native
audio APIs. It does not load the website or embed a browser.

## Modules

```text
Sources/InterviewDoctor/
  App/                   app lifecycle, workspace, observable action state
  Models/                backend contracts and editable interview draft
  Services/              URLSession API, Keychain, AVFoundation, export
  Features/Connection/   native sign-in and settings
  Features/Sidebar/      navigation and recent interview references
  Features/Setup/        modes, configuration, PDF picker, providers
  Features/Interview/    transcript, recording, playback, interview actions
  Features/Reports/      scores, evidence, strengths, next steps
```

Swift 6 strict concurrency is enabled. UI state is explicitly main-actor isolated
because the baseline Swift 6.0 toolchain predates default actor isolation.
`@Observable` models are owned with private `@State`; injected models use
`@Bindable` only where bindings are needed. Views are split at feature and
frequently changing state boundaries. APIs are compatible with macOS 14;
newer-only visual effects are not required.

## Authentication and data

`POST /api/v1/desktop/auth` exchanges the desktop passphrase for an eight-hour
bearer token. Desktop sign-in has a shared budget of ten attempts per minute.
Existing HTTP API routes accept this bearer token in addition to the unchanged
web server key. Desktop tokens are purpose-separated from web socket tickets.
Rotating either backend secret or desktop passphrase revokes existing desktop
tokens. Sign out removes the local Keychain entry; a previously copied token
remains valid until expiry or secret rotation.

This preserves the existing **private, single-installation access model**. The
desktop passphrase grants access to that installation's sessions, just like the
private web passphrase. It is not multi-user account authentication or per-user
session isolation. Public multi-user distribution needs that backend capability.

The passphrase is not persisted. The access token is stored in the login Keychain;
backend URLs and expiring session references are stored in UserDefaults. Local
references are filtered to the current backend and expire after one hour.
Transcripts and reports are fetched from the backend, not cached to disk by the
app. An explicit export creates a user-owned copy outside the expiry policy.

Recordings use temporary AAC files, removed when recording stops or is discarded;
pending answers remain in memory until sent or discarded. Force-quitting during
a recording can leave a temporary file for macOS's temporary-directory cleanup.
Resume PDFs are sent only after explicit embedding consent. Session deletion
also removes its linked resume vectors; otherwise backend expiry remains one
hour for sessions and 24 hours for resume data.

History contains sessions created in this Mac app. The current backend has no
session-list endpoint, so web sessions are not automatically discovered.

## Verification

```bash
# Run from the repository root; local cache paths also work in restricted shells.
CLANG_MODULE_CACHE_PATH="$PWD/macos/.build/ModuleCache" \
SWIFTPM_MODULECACHE_OVERRIDE="$PWD/macos/.build/ModuleCache" \
swift test --package-path macos --cache-path "$PWD/macos/.build/cache" --disable-sandbox

cd backend
.venv/bin/python -m unittest discover -s tests -v
.venv/bin/ruff check app/desktop_auth.py app/routers/desktop.py app/security.py app/routers/api.py tests/test_desktop_auth.py
```

Manual live-backend checks: sign in, upload a consented PDF, start each interview
mode, allow microphone access, record/stop/send, hear and replay the response,
finish for feedback, export, delete, and verify the web login still works.
Real provider configuration and microphone permission are needed for the voice
checks; contract tests do not call paid providers.
