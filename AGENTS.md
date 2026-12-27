# Repository Instructions

## Project Scope

Transcriber is a Flutter application for Android, Linux and Windows. It records, imports or receives shared audio and turns it into transcript notes with optional summaries. Transcription and summarization independently use OpenAI or Google Gemini with personal API keys.

The application toolchain is defined by `.fvmrc`, `pubspec.yaml`, Android Gradle and the desktop CMake projects. Do not introduce another application platform, state-management system, persistence layer, or provider abstraction unless a current requirement justifies it.

## Version policy

Use the latest patch of the newest officially released and supported LTS line whenever the tool offers LTS. Otherwise use the newest stable release. Exclude alpha, beta, RC, preview and other prerelease builds. Verify official release channels and compatibility before updating. Apply this policy to dependencies, development tools, SDKs, runners, actions and scanners. Preserve checksums and immutable pins. Refresh locks through the owning package manager and prefer upstream dependency updates over overrides. Allow exceptions only for concrete technical constraints. Record the affected version, desired target, blocker and condition for removal in [configuration](docs/configuration.md). Recheck each exception on every upgrade.

Node.js is only for repository tooling. Keep `.nvmrc`, `engines.node`, CI selectors and documentation aligned with the latest LTS line (currently 26.x). `check-latest: true` tracks patches within the selected major only.

Run local CI, cache lifecycle and dependency restore logic on the same latest Node.js LTS as repository tooling. Set up that runtime before calling local actions. Only the restore launcher uses GitHub's built-in JavaScript action runtime to receive cache credentials. Remove the launcher when the runner supports the selected LTS directly. Keep APK Java and Kotlin bytecode targets aligned with the supported JDK LTS.

## Platform parity

Keep Android, Linux and Windows on the same release version and maintain equivalent user outcomes in every feature change and bug fix. Check shared Flutter code, native handlers, plugins and packaging on all three platforms. Compare Windows and Linux directly, including X11 and Wayland where relevant. Update affected implementations together.

Use platform-appropriate controls. Android offers the keyboard and, in the full edition, the dictation pill. Desktop uses global shortcuts and the pill. Preserve platform safeguards. Document unavoidable differences and available alternatives in the relevant guide. Verify each affected flow as described under Testing Requirements and report remaining gaps and untested platforms separately.

### Dictation and pill parity

Treat the Android keyboard, Android dictation pill and Linux and Windows pills as clients of one Dart dictation flow. Apply each fix and performance optimization to every applicable path, from audio capture through draft revisions, pause, resume, stop, discard, recovery and insertion. Reuse applicable optimizations for recordings, imports and shared audio. Preserve the focus, consent and insertion safeguards under Testing Requirements.

For the same model and correction setting, use the same recognition policy across live and file paths. Gemini Transcribe uses SMART for Auto and AI editing, and VERBATIM for Off. Keep this decision in `CleanupMode.useSmartRecognition`. Never silently downgrade SMART. Respect the user's speed selection for each model and task.

For every dictation pill change, check the Android Flutter UI, shared desktop code in `desktop/` and both native runners. Update affected variants together. Share preview logic, design values and motion parameters where possible. Keep layout, icons, waveform response, text growth, transitions and control states consistent while respecting touch, mouse, keyboard and reduced motion.

Verify parity with the same synthetic speech and settings on affected platforms. Compare draft revisions and final text, verify cancellation and single insertion, and measure time to first visible text and from stop to insertion for latency changes. Compare pill motion at the same state transitions. Report platform differences and unverified paths explicitly.

## Architecture

- `lib/core/` contains cross-cutting localization, theme, presentation helpers, and utilities.
- `lib/data/models/` contains application data structures. Models must not depend on UI or state code.
- `lib/data/catalog/` owns supported cloud providers and model defaults.
- `lib/data/database/` owns Drift tables, migrations, and generated database adapters.
- `lib/data/repositories/` owns persisted settings and notes.
- `lib/services/` owns platform, storage, audio, remote-provider, and processing integrations.
- `lib/state/` exposes application state and dependency wiring through Riverpod.
- `lib/ui/` renders state and delegates work to controllers and services.
- `android/` contains the native Android entry points and build configuration.
- `linux/runner/` and `windows/runner/` own desktop launch, keyboard shortcuts, the overlay and editor access. Keep the dictation session and provider logic in Dart.

Dependency direction is `UI -> state -> services/repositories -> models and external integrations`. Keep provider-specific behavior behind `TranscriptionProviderClient`, `SummaryProviderClient`, and `ModelCatalogClient`, transcription behind `TranscriptionService`, and summarization behind `SummarizationService`. Preserve the dedicated share entry point and explicit audio-ownership boundary.

For UI changes, reuse or extend the shared theme and design values in [`lib/core/theme/`](lib/core/theme/) and the shared components in [`lib/ui/widgets/`](lib/ui/widgets/).

See [`docs/architecture.md`](docs/architecture.md) for entry points, data flows, and integration boundaries.

## Naming and Layout

- Use English, ASCII-compatible technical names and `snake_case.dart` file names.
- Use `UpperCamelCase` for types, `lowerCamelCase` for members, and leading underscores for library-private Dart declarations.
- Keep user-visible German and English copy in the `lib/core/l10n/app_strings_*.dart` catalogs and expose it through `AppStrings`.
- Place tests in the source-parallel `test/` tree and name test files `*_test.dart`.
- Keep scripts under a focused `tool/<domain>/` directory.
- Keep technical Markdown under `docs/` with English `kebab-case` names.

## Quality Boundaries

| Metric | Review threshold | CI limit |
|---|---:|---:|
| Function length | over 50 lines | at most 100 lines |
| File length | over 300 lines | at most 500 lines |
| Cyclomatic complexity | over 15 | at most 20 |
| Cognitive complexity | over 15 | at most 25 |
| Parameters per function | over 4 | at most 6 |
| Nesting depth | over 3 | at most 4 |

These limits are strict. Do not add baselines, grandfathered violations, broad exclusions, disabled rules, raised thresholds, or empty assertions. Fix violations at their source. A narrow exception requires an evidenced tool limitation or generated source, the smallest possible scope, and durable justification in `docs/code-quality.md`.

## Required Quality Tooling

Run the checks documented in [`docs/code-quality.md`](docs/code-quality.md). Pull-request CI selects the applicable gates below from the complete merge-base-to-PR-head diff, including deletions, both rename endpoints, transitive consumers, changed tests, and explicit runtime contracts:

- locked dependency resolution;
- Dart formatting and `flutter analyze --fatal-infos`;
- function size, file size, cyclomatic complexity, cognitive complexity, parameter count, and nesting depth;
- Detekt metrics, formatting, and unused-private-code checks for maintained Kotlin;
- type-aware Oxlint correctness, performance, unused-code and size/complexity limits plus Oxfmt formatting for maintained Node tooling, with locked development dependencies and jscpd at 50 tokens and at most 5% duplication;
- unused Dart declarations and files as the Dart equivalent of `knip`;
- critical tests selected from the change plan, including applicable JVM and Android unit tests. Run device instrumentation and picker recovery locally, outside CI;
- `jscpd` for Dart with `minTokens: 50` and zero accepted duplication;
- workflow syntax and embedded shell checks with pinned `actionlint`;
- OSV dependency vulnerability scanning, including the locked Android release and test runtime graphs;
- a Flutter asset-bundle build and nonempty kernel and asset manifest checks;
- Linux and Windows release builds, startup, second launch and clean exit from each extracted Linux package and the installed Windows build, Windows uninstallation, and the exact checksummed asset set when the build gate applies;
- the existing gitleaks workflow for secret scanning.

Apply the mappings and conservative fallbacks in [`docs/ci-test-selection.md`](docs/ci-test-selection.md). Global CI, dependency, framework, security, or test-setup changes and empty, unknown, or unreliable impact require full checks. Pure changes under root `docs/` may skip application checks while receiving a real successful final `CI` check. Every other PR retains a fresh dependency audit; `CodeQL gate`, gitleaks and PR-title validation remain required. Require successful completion of all five CodeQL analyses unless the classifier proves a documentation-only change. Keep inexpensive Dart gates repository-wide when Dart checks apply, and preserve every selected gate's thresholds. The final `CI` check must validate the complete plan and reject failed, cancelled, missing, or unexpectedly skipped work.

The approved npm audit exception limits the blocking check to production dependencies. Every non-documentation PR runs `npm audit --omit=dev --audit-level=high --package-lock-only` and excludes npm dev-only findings from the separate OSV scan. High and critical npm production findings and audit execution errors remain blocking. Before merging, review the complete Node tooling graph locally with `npm --prefix tool/quality/node audit --include=dev`. Dev-only findings do not automatically block merging. Pub and Gradle retain their thresholds and include test and development dependencies. See [code quality](docs/code-quality.md).

Commit `pubspec.lock` and update it only through Flutter or Dart package-manager commands. GitHub Actions and downloaded security tools must remain version-pinned. Do not weaken release signing or checksum verification.

## Testing Requirements

Keep permanent tests focused on critical outcomes. Add or update deterministic tests when a change affects one of these outcomes:

- Audio capture respects permissions and byte limits. The system picker can recover an interrupted import. Choosing, opening or sharing audio starts processing automatically. Only a recovered picker result requires confirmation of all applicable recipients before processing.
- Transcription and optional summarization use the configured providers. A summary failure preserves the transcript. Credentials stay in secure storage and out of errors.
- Note writes, retries, deletions, and legacy migrations preserve data integrity. File cleanup respects ownership and preserves external originals.
- Dictation inserts at the caret or replaces one selection with the final text, preserving everything outside it. Reject sensitive fields. Discard must leave selected text intact. On Android, withhold drafts from selections and discard on focus loss. Desktop dictation continues across focus changes. Keep revisions in the pill, bind a verified destination at stop and insert once. An unconfirmed draft or a changed or missing destination requires explicit confirmation in a safe field. Never retry an uncertain insertion. Never log editor text or read surrounding content.
- CI fails on stale plans, unsupported skips, or failed required jobs. Scanner and APK checks protect credentials, signing identity, and release assets.

Use isolated fixtures and mock external integrations at their boundaries. Keep device tests for outcomes that require Android, including external share intents, document-picker recovery after process death, and input-method behavior. Avoid fixed sleeps, order-dependent state, real provider requests, and production credentials.

After locked dependency resolution, run only the smallest set of local tests required for the changed behavior and affected callers. Skip behavioral tests when no behavior is affected. Prefer named tests or individual files and reuse current results. Run a whole group or suite only when strictly necessary, for example when a mandatory runner requires the group or impact cannot be reliably narrowed. State the reason before expanding. Keep output to outcomes and relevant failures. Required CI gates remain unchanged. The [CI selection guide](docs/ci-test-selection.md) explains affected selection and full fallback. See [code quality](docs/code-quality.md#local-commands) for Kotlin, device, Node, and release checks.

During implementation and on the final revision, exercise each changed app flow with `flutter run` on the affected Android device or emulator, or `flutter run -d linux` and `flutter run -d windows` on their respective hosts. Use isolated synthetic data and check affected layouts, input modes, accessibility, motion, recovery, and performance. Follow the [local validation guide](docs/operations.md#validation) and [desktop checks](docs/desktop.md#validation) and report results and gaps in chat.

## Security and Privacy

- Treat shared URIs, filenames, audio files, model output, provider responses, and stored JSON as untrusted input.
- Never place API keys, signing material, or personal transcript data in source, logs, tests, documentation, or error output.
- Keep long-lived credentials in `FlutterSecureStorage`. Document and minimize any transient handoff to background processing.
- Make provider processing boundaries visible to users. Cloud ASR sends audio; cloud summarization sends transcript text.
- Validate URI, path, response shape, and resource-size assumptions at the responsible boundary.
- Preserve least privilege in Android permissions, exported components, GitHub Actions permissions, and release environments.
- Use established cryptography and platform signing. Do not implement custom cryptography.

See [`docs/security.md`](docs/security.md) for trust boundaries and current residual risks.

## Performance and Resources

- Keep recording and UI work off expensive synchronous paths.
- Stream large provider uploads where supported and keep network calls bounded.
- Bound uploads, response bodies, request timeouts, retries, file sizes, memory use, and retained audio.
- Avoid repeated model initialization, unnecessary rebuilds, duplicate storage reads, and unbounded collections.
- Preserve arm64-only Android builds and x86-64 desktop packages unless supported platforms change.

## Documentation Rules

- Keep README concise and link to durable detail under `docs/`.
- Update documentation with behavior, architecture, configuration, security, CI, or operations changes.
- Record durable non-obvious decisions as ADRs under `docs/decisions/` only when a real decision needs preservation.
- Keep this Documentation Index complete, sorted, and free of stale links whenever Markdown below `docs/` changes.

## Documentation Index

| Document | Purpose |
|---|---|
| [`docs/README.md`](docs/README.md) | Lists all guides and architecture decisions. |
| [`docs/architecture.md`](docs/architecture.md) | Describes application layers, entry points, processing flows, and integration boundaries. |
| [`docs/cache-lifecycle.md`](docs/cache-lifecycle.md) | Defines audio ownership, managed directories, cleanup, TTL, and quota behavior. |
| [`docs/ci-test-selection.md`](docs/ci-test-selection.md) | Explains impacted-test selection, conservative fallbacks, runner reuse, and dependency-cache policy. |
| [`docs/code-quality.md`](docs/code-quality.md) | Defines strict quality gates, local verification commands, and CI behavior. |
| [`docs/configuration.md`](docs/configuration.md) | Documents supported toolchains, runtime settings, external services, and secret handling. |
| [`docs/decisions/accessibility-limitations.md`](docs/decisions/accessibility-limitations.md) | Records accepted limitations of dictation controls, sidebar resizing, waveforms, focus borders and button contrast. |
| [`docs/decisions/bounded-native-recording.md`](docs/decisions/bounded-native-recording.md) | Explains native WAV byte limits, capture ownership, and lifecycle synchronization. |
| [`docs/decisions/cloud-byok-and-drift.md`](docs/decisions/cloud-byok-and-drift.md) | Records the cloud-only BYOK and Drift persistence decision. |
| [`docs/decisions/repository-admin-bypass.md`](docs/decisions/repository-admin-bypass.md) | Records the owner's accepted admin bypass and its effect on required checks. |
| [`docs/desktop.md`](docs/desktop.md) | Explains desktop installation, dictation, packaging and platform verification. |
| [`docs/operations.md`](docs/operations.md) | Provides local development, validation, build, and release operating procedures. |
| [`docs/privacy-policy-en.md`](docs/privacy-policy-en.md) | Contains the English privacy policy for Transcriber. |
| [`docs/privacy-policy.md`](docs/privacy-policy.md) | Contains the German privacy policy for Transcriber. |
| [`docs/provider-setup.md`](docs/provider-setup.md) | Explains how to create and safely configure OpenAI and Gemini API keys. |
| [`docs/security.md`](docs/security.md) | Describes protected assets, trust boundaries, controls, assumptions, and residual risks. |
| [`docs/using-transcriber.md`](docs/using-transcriber.md) | Explains recording, file imports, sharing, dictation and reading notes. |
