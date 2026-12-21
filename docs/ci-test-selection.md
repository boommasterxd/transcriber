# CI Test Selection

## Scope and safety

The required `CI` workflow runs on pull requests to `main`. It compares the complete pull-request head with its merge base, rather than the latest commit or a truncated changed-files API response. Disabling rename detection exposes both endpoints as additions/deletions. A nonempty diff entirely under root `docs/` that excludes bundled policies skips application checks and still runs the final `CI` gate. Empty, unknown, incomplete, or unreadable changes require full checks.

The scope and final jobs use sparse working trees on `ubuntu-slim`. Git still compares complete trees with rename detection disabled so moves include both endpoints. Both jobs require the simulated merge's two parents to match the event's base and head in order before classifying a pull request. The final gate independently recomputes the plan and verifies all flags and the `base_sha`, `head_sha`, and actual checkout's `merge_sha` bindings before accepting the required job results. Manual runs bind all three to the dispatched checkout and select full checks. The gate also verifies the expected outcomes of bundle, Android unit, update selection, and Gitleaks steps. Failures, cancellations, missing outputs, altered or stale plans, and unexpected skips fail the gate. The required `CodeQL gate`, `gitleaks` workflow, PR-title validation, branch freshness, and squash-only merge protection apply independently.

Dependency vulnerability scanning remains mandatory on every non-documentation PR because advisory databases can change independently of lockfiles. The final gate rejects a plan that omits this check. The audit uses the [pinned OSV binary and input validation](code-quality.md#ci-jobs).

The local CI and cache lifecycle composite actions use the latest Node 26.x LTS patch from the pinned setup-node action. They require no npm install. Workflow checks exercise classification, the final gate, parallel restore fallback and cache lifecycle on this runtime. PR, scheduled and manual audits validate npm dependency groups and audit the locked production graph before OSV scanning.

Changes to the central CJS classifier and final gate, top-level Dart CI and quality helpers, and their regression tests require full checks. This includes test-plan generation, test execution, and parameter enforcement. The final-gate regressions reject failed, cancelled, or unexpectedly skipped work for these full plans. The isolated JVM failure fixture has an explicit workflow and JVM scope.

The PR title validator (`commit-style-check.yml`), PR closure signal and cache lifecycle workflow select workflow checks and the fresh dependency audit. Other workflow YAML and Dependabot configuration changes require full checks. Mixed changes take the union of required jobs. Unknown paths still require full verification.

A PR that modifies the existing `test/tool/ci/gitleaks-release.test.cjs` and otherwise touches only unbundled root `docs/` files uses the `gitleaks_updater_only` plan. Workflow lint runs Node lint and duplication checks plus that parser test on `ubuntu-slim`, and the dependency audit still runs. Adding, deleting, or renaming that test, or mixing its change with other code or configuration, selects full checks.

Broad workflow checks compare the Gitleaks workflow, runner script, pin, scan configuration, and fixture with the trusted PR base. If the inputs are byte-identical, the separate required `gitleaks` job runs the shared synthetic regression. Changed or unverified inputs and manual dispatches also run the [proposed Gitleaks integration test](../tool/ci/run_gitleaks_integration.sh) in a temporary directory with read-only repository permissions and a checkout without persisted credentials. This test verifies the checksum of the scanner pinned at the PR base or dispatch revision before running. The required secret scan uses the trusted base test and policy to scan the working tree and introduced history.

The separate CodeQL workflow builds the Linux and Windows runners on their respective platforms for C++ analysis. Each platform publishes under its own analysis category.

## Flutter dependency graph

The selector parses maintained Dart sources with the analyzer. It follows imports, exports, conditional directives, and library parts from the merge base, head, and simulated merge checkout. The combined graph finds direct and transitive test consumers, including those of deleted or renamed files. A changed test selects itself. A changed shared test helper selects its consumers.

The versioned plan records the comparison revisions, checkout, mode, reason, and selected test files. A `selected` plan contains at least one test. A verified `no-impact` plan skips test execution when the graph proves no critical test depends on the changed Dart sources. The selector uses `full` for deleted or renamed test suites, global inputs, an incomplete graph, unknown impact, a dirty checkout, or an unusable comparison. The runner requires the expected base, head, and checkout SHAs independently of the plan, recomputes the plan against the actual checkout, and rejects altered or stale plans. In CI the expected revisions come from the workflow event.

To inspect and execute the same selection locally, use a clean checkout and complete Git history with the pinned Flutter SDK:

```bash
flutter pub get --enforce-lockfile
test_plan_base_sha="$(git rev-parse origin/main)"
test_plan_head_sha="$(git rev-parse HEAD)"
dart run tool/ci/select_tests.dart \
  --base "$test_plan_base_sha" --head "$test_plan_head_sha" \
  --output .dart_tool/ci/test-plan.json
cat .dart_tool/ci/test-plan.json
dart run tool/ci/run_test_plan.dart .dart_tool/ci/test-plan.json \
  --base "$test_plan_base_sha" --head "$test_plan_head_sha" --checkout "$test_plan_head_sha"
```

## Flutter test execution

Run `dart run tool/ci/run_test_plan.dart` without a plan for full local discovery of `test/**/*_test.dart`. The runner invokes `flutter test --no-pub` once for the selected or discovered suites, including pure Dart tool tests. It rejects every skipped visible test and requires at least one successful visible test in every expected suite. Empty test inventories and missing, malformed, truncated, or unsuccessful execution reports fail. See [code quality](code-quality.md#local-commands) for setup and platform-specific checks.

## Dependencies outside imports

The conservative mappings intentionally include broader suites when a reliable narrower contract is unavailable:

| Input | Required treatment |
|---|---|
| Three provider-logo assets | Explicit runtime edges from `assets/images/providers/openai.png`, `openai_dark.png`, and `gemini.png` to `lib/ui/widgets/provider_logo.dart` select its transitive widget consumers. The asset bundle still builds. |
| Launcher previews | Each accent PNG under `assets/images/launcher/` maps to the icon selector in `lib/ui/widgets/buttons.dart` and its transitive consumers. The asset bundle still builds. |
| Bundled privacy policies | `docs/privacy-policy.md` and `docs/privacy-policy-en.md` are runtime assets of `lib/ui/widgets/privacy_policy_sheet.dart`. Changes select its transitive tests and the Flutter asset build. |
| Other Flutter assets and asset declarations | Full Flutter tests and asset-bundle build; unknown runtime paths cannot safely narrow the scope. |
| Dart fixtures under `test/desktop/` and `tool/desktop/` | Dart and desktop builds, including cold and second-launch audio handoff. |
| Known Linux or Windows native runner and editor-test paths | Dart checks, a Flutter asset bundle, native source length checks and both desktop package checks. Shared dependencies and unknown files retain the full fallback. |
| Desktop packaging scripts | Known shell scripts select workflow lint, Dart and desktop builds. Unclassified packaging paths take the full fallback. |
| Package dependencies, SDK selectors, global analysis/test configuration | Full affected language checks and tests. |
| Ordinary Dart production changes | Dart quality checks, affected tests, and asset-bundle verification. |
| Ordinary Dart test changes | Dart quality checks and affected tests. |
| Native Android channels and resources | Native unit tests and Flutter checks for cross-language contracts. Unknown native impact retains the complete native suite. |
| Android build manifests, Gradle configuration, edition and update code, and update regressions | Native unit tests, Flutter bundle verification, and update selection in both editions. |
| Pure Kotlin test changes | Tests corresponding to classes in the [JVM source manifest](../tool/ci/jvm/sources.txt) require only the independent JVM quality/test job and dependency audit. |
| Pure Kotlin production changes | Classes in the [JVM source manifest](../tool/ci/jvm/sources.txt) retain Android compilation and unit tests for transitive consumers. `ReleaseAssets.kt` also retains Dart checks for the update service. |
| Android instrumentation source changes | Native static checks and unit tests. |
| Dart entrypoints and device contracts | App, share and keyboard entrypoints, picker and recording bridges, share and keyboard UI trees, and shared dictation controls select native checks in addition to Dart checks and bundle verification. Maintain the [explicit mapping](../tool/ci/detect-change-scope.cjs) when adding or relocating these contracts. |
| Filesystem, HTTP, and platform contracts | Import consumers include mocked boundary tests; unknown fixtures or contract files require the full suite. |
| Shared test support and setup | Transitive test consumers; global setup requires full tests. |
| Cache cleanup, its PR closure signal, lifecycle action and fixtures | Known paths select workflow lint (including lifecycle tests and signing guards) and dependency audit. Shared cache setup, unknown files and global CI changes retain full checks. Mixed changes combine all applicable jobs and keep conservative Dart discovery. |
| CI/quality tooling | Central classification/acceptance helpers, top-level Dart CI/quality helpers and mirrored regressions require full checks; unknown tooling also requires full checks. Bounded native length and JVM failure fixtures retain explicit scopes. |
| CSS or unrecognized asset/contract formats | No CSS is currently used; unknown inputs require full checks. |

Android instrumentation and picker recovery run [locally](operations.md#validation). GitHub Actions does not boot an emulator or build test APKs. Verify system interactions on a device before release.

The [desktop workflow](../.github/workflows/desktop.yml) builds x86-64 packages on Ubuntu and Windows. Each extracted Linux package must start under a disposable X11 session, signal readiness after storage initialization, accept a second launch and exit normally when asked to close. Windows installs the per-user package in an empty hosted profile, compares every installed bundle file with its build output, checks Explorer integration, waits for app readiness, verifies a second launch and checks uninstallation. Both platforms check their exact asset names and SHA-256 files. These checks complement [local desktop testing](desktop.md#validation). Versioned builds and manual runs with artifact retention enabled upload the packages.

## Runner work and caches

Change classification, title validation, Gitleaks, Dependabot metadata and merge, version updaters, and release publication use `ubuntu-slim` with explicit five- or ten-minute timeouts. The narrow Gitleaks updater test plan also uses `ubuntu-slim` for workflow lint. Broader workflow lint, Dart and native checks, and the direct OSV scan use regular runners.

Final `CI` uses `ubuntu-slim` and runs the dependency-free local action with Node 26.x LTS. It recomputes the complete diff, verifies the plan independently and enforces the required job outcomes. When Dart checks are required, the test-plan step must succeed, including when it validates a no-impact plan.

Formatting, analysis, size and complexity checks, dead-code detection, duplication, critical tests, and applicable asset-bundle builds share a runner and one locked dependency resolution. Dart static checks keep their complete source scope. A production Dart change builds the bundle even when no critical test is affected. When native checks assemble the Flutter debug bundle, CI verifies its nonempty kernel and asset manifest on the native runner.

After metrics collection, the Dart runner checks thresholds, unused declarations and unused files concurrently. The two unused checks share the linter executable prepared by metrics collection. If collection fails, they run one at a time to avoid competing to create it. Tests, edition checks and bundle generation remain outside this group.

On the Android runner, Detekt reads maintained sources and verifies private copies of its tools while one Gradle invocation verifies dependencies and runs the unit suite. The fresh Android runner compiles Kotlin in the Gradle process without generating incremental compilation history. Gradle still resolves every locked ABI, compiles the Flutter debug bundle and executes all unit tests. Bundle verification follows both checks. Each group waits for all exit codes and fails if any check fails. Cancellation signals the remaining process groups.

PR CI never builds the application APKs, even for full plans. Packaging and merged manifest errors can first surface in the manual APK or release workflows. The synthetic signing fixture remains in workflow lint. When edition checks apply, the Dart runner exercises release asset selection once per edition. It reuses the Full result when the normal test plan already validated that suite. Both runs use synthetic release metadata.

Native tests, Detekt settings, and changes exclusively to manifest-listed Kotlin helpers (except the additional Dart scope for `ReleaseAssets.kt`), `EditorFieldPolicy.kt`, or `ImeNavigationBarAppearance.kt` use native checks. The JVM or Android job runs Detekt for Kotlin and the dependency-free Node gate for the 500-line Kotlin, Gradle, Java, and shell limit.

`tool/ci/jvm/sources.txt` is the single manifest for the independent Gradle source sets and Node classification. The JVM project references the actual Kotlin sources and tests; it copies no production code and needs neither Flutter nor an Android SDK. Its JDK, Kotlin plugin, JUnit version, dependency locks, and artifact checksums are pinned. Both Gradle builds validate their JUnit reports with the same execution guard: every configured test class must execute an unskipped test. Android discovers all maintained `src/test/kotlin/**/*Test.kt` files; the independent build uses its manifest. Missing reports, empty tasks, and entirely skipped classes fail.

The independent JVM job runs the standalone unit suite when the plan excludes Android checks. The Android unit suite includes the standalone subset. When both Android and workflow checks apply, the JVM job runs the offline Gradle regression fixtures in parallel with the Android job. Robolectric uses locked SDK fixtures offline.

JVM regression fixtures reuse one Gradle daemon per Node test process. Each session owns a temporary Gradle home and daemon registry and links the existing dependency and compiler caches and the wrapper. Individual cases use separate source and build directories. Teardown stops the session's daemons before deleting its temporary home, with a 60-second daemon idle timeout as a fallback.

### Shared dependency stores

CI, manual APK builds, releases and Java/Kotlin CodeQL analysis use the same restore-only dependency interfaces. `.github/actions/dependency-cache` owns the versioned cache keys and paths for the Flutter SDK, Pub packages, npm content store, Detekt downloads and Gradle dependencies/wrapper. Keys include runner OS/architecture, compatible runtime inputs and the applicable lock/configuration files, without branch, commit or PR identity. Compatible fallback prefixes retain runtime boundaries. Bump the cache schema when changing store layout or completeness requirements.

Gradle consumers validate the committed Wrapper JAR and share `~/.gradle/caches/modules-2` and `~/.gradle/wrapper`. Android and standalone JVM checks use the same identity containing both dependency roots. The Gradle Wrapper verifies the pinned distribution checksum. Cache contents exclude build outputs, transforms, compiler caches, test results, credentials and signing files. Flutter SDK and Pub stores are separate. The SDK includes Android artifacts prepared by `flutter precache --android`. Both Node quality and Dart duplication use the locked Node tools and shared npm content store. Overlapping setup-action and CodeQL dependency caches are disabled. CodeQL analysis database caches remain independent.

Android CI restores the Gradle and Flutter SDK archives while preparing the pinned NDK on the same runner. A minimal JavaScript launcher passes the runner cache environment to Node 26 from setup-node. The [restore action](../tool/ci/restore/restore.cjs) checks the pinned SHA-256 of the upstream `actions/cache/restore` entrypoint before restoring these disjoint stores. Update the revision and checksum together with the serial cache action. The existing NDK validation and installation fallback run alongside the other restores. Android setup fails if the pinned NDK cannot be prepared. All three paths finish before Pub and Gradle execute, with wrapper validation ahead of Gradle setup.

Detekt CLI and formatting JARs have a separate exact cache keyed by the verification script. Each invocation verifies private copies against the pinned SHA-256 values before use. Missing or corrupt files trigger bounded Maven Central downloads with retries for transient errors including HTTP 429. Only verified downloads enter the local store. Only the trusted warmup publishes it.

`.github/actions/setup-android-ndk` shares NDK 30.0.16248370 across Android CI, Java/Kotlin CodeQL, cache warmup, manual builds and releases. Gradle requires the NDK during configuration even for unit tests. The root Android build finalizes the NDK and Build Tools versions for the app and each library. This replaces Flutter 3.50.3’s NDK 28 default in `jni` and the explicit NDK 28 pin in `audio_decoder`. The standalone JVM build needs no NDK. Consumers skip the archive when the revision is installed. The trusted warmup still checks the shared cache. On SDK or plugin upgrades inspect every Android subproject's effective `android.ndkVersion` and verify the task graph with SDK downloads disabled. Keep the installer, cache key and paths aligned.

The `Dependency cache warmup` workflow is the sole shared-store producer. It accepts only `main`, uses read-only repository permissions and no signing, provider or registry secrets. It runs after dependency, runtime, cache-action, producer or lifecycle input changes on `main`. Editing only a consumer workflow (CI, CodeQL, manual APK or release) does not rebuild shared stores. Manual dispatch on `main` supplies the initial seed or restores an evicted seed. Install hooks are suppressed for the complete npm development graph. Pub retains lockfile enforcement. A Gradle init script resolves external compile, runtime, compiler, lint (including plugin `androidLintTool` configurations), and Robolectric artifacts under each project's lock. The root task depends on the subproject tasks. The workflow resolves project dependencies without building project outputs or executing tests. A failed population step prevents saving the shared stores. Scratch outputs are removed before archiving the SDK to bound disk use.

Gradle warmup and unsigned release builds retry once after a reported HTTP 429, waiting 90 to 150 seconds to stagger concurrent retries. Other failures propagate immediately. Signing and publication are never retried by this wrapper.

Consumers never save partial PR or release stores. A cache miss or cache-service error proceeds to the normal installation. Incomplete SDK restores are discarded and NDKs are revalidated. Lockfile-enforced installs, Gradle verification, tests, audits, and signature checks remain mandatory. Fork PRs can read default-branch caches, so stores must contain only public dependencies. Security-scanner jobs that inspect lockfiles without installing dependencies need no package-store restore.

If Git Bash lacks `unzip`, the shared Flutter setup uses the runner’s 7-Zip to extract the checksum-verified Windows SDK archive. Windows x64 SDK caching is opt-in. Set the repository variable `ENABLE_WINDOWS_FLUTTER_SDK_CACHE` to `true` only after confirming storage headroom for the Windows SDK alongside the active stores. The main warmup checks for an exact match before preparing and saving the pinned Windows SDK and release engine. Desktop CI and release builds restore only that exact Windows store and use the pinned installer on a miss or incomplete restore. Windows replacement receipts are eligible for deferred reconciliation on PR closure because the immediate cleanup verifies the Linux warmup job's time window. Measure cache transfer and installation against cold Windows runs before relying on the cache for faster builds.

The repository uses a seven-day inactivity limit to cover an active weekly pull-request cycle. After prolonged inactivity or eviction, the ordinary locked install handles cold execution. Dependency changes trigger the next warmup, and maintainers can seed the cache manually from `main`. The 10 GB ceiling budgets for one active Flutter SDK, Pub, npm, Gradle, Detekt and NDK store set, independent CodeQL snapshots, and overlap during replacement. Compatible fallback keys and verified replacement cleanup make room for rotation without extra paid capacity. See [GitHub's cache eviction policy](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching#usage-limits-and-eviction-policy).

Restore steps expose native exact/matched-key outcomes and write summaries distinguishing exact restores, compatible fallbacks, cold/error and unknown outcomes. For the optimization target, evaluate the first 30 days after a complete seed, counting each eligible unchanged-compatible-store PR installation as one opportunity. Target at least 95% confirmed successful restores: report exact and fallback counts separately, with cold, error and unknown outcomes retained in the denominator. Initial-seed and dependency-changing opportunities are separate. Compare restore/install durations with equivalent cold runs and include all warmup time, transfers and storage; a cache hit alone proves neither completeness nor time or monetary savings. This target is not a merge gate.

A verified Dependabot squash uses the repository token, which can suppress push and close events. A separate Actions-write job dispatches only `dependency-cache.yml` on `main` for dependency updates. The allowlisted title-checker update needs no warmup. Neither path reruns CI, Gitleaks or release builds.

The unprivileged `Pull request closed` workflow is the only completion signal for `Cache lifecycle`. Job-level concurrency coalesces pending signals without interrupting an active cleanup. Each run checks all PR refs in the inventory, including previously deferred closures. Other workflow completions and timers never schedule retries.

Before checkout, a queued reconciliation validates the live main SHA and defers superseded events to the next regular cleanup. API errors and malformed revisions fail the job. The action still checks the live head before planning and deletion. Both cleanup jobs check out the trusted event revision of `main` without persisted credentials and run the local cache action with Node 26.x LTS and package caching disabled. They install no project packages. After context and inventory validation, a non-producer run can return early only when no PR cache or potentially replaceable generation exists. Matching prefixes never authorize deletion.

Linux checks exact cache keys before preparing dependencies. A Gradle miss requires Java, the NDK, Flutter and locked pub packages. A pub miss requires Flutter. Exact hits skip independent preparation and saves. The warmup preserves all native identities for recovery. Confirmation retries the read-only inventory up to three times and reports the reason for each unconfirmed save.
A successful save step alone cannot prove a write. The warmup uses read-only Actions
access to confirm a unique nonempty main entry created since saves began for the exact
key. Only confirmed receipts schedule one separate cleanup job after a successful warmup.
That job checks the creation time against the completed warm job's GitHub timestamps.
Missing or ambiguous evidence defers cleanup.
It retires only older compatible main generations with a uniquely identified nonempty
replacement. The metadata-only `cache-lifecycle.yml` also removes closed-PR caches once
associated runs finish, and retires replaced CodeQL snapshots per configuration and tool version. Overlay keys identify the successful current-main run and exact attempt. TRAP keys identify the revision, extractor language and tool version. An eligible TRAP replacement also has a matching cache format and was created within the successful language-specific Analyze step of an allowlisted current-main run attempt. Current keys, open PRs, active consumers,
unknown families and unproven replacements remain protected. The project-owned policy
and portable GitHub plugin runtime in `tool/ci/cache-lifecycle` recheck main, cache versions,
PR state and active runs before deleting numeric cache IDs, cap each run at 100 deletions
and verify the remaining inventory. API failures preserve uncertain caches.
The cleanup summary reports active run IDs without updates for at least one hour for inspection. These runs continue to block applicable deletions.

Deferred main rotation can resume at the next PR closure using only a verified successful
main producer and its exact run attempt. An earlier main revision is accepted only
after a complete bounded ancestor comparison proves that all declared native key,
setup and install-hook inputs remain unchanged, including rename sources. Producer
input paths also trigger the warmup. Recovery queries each allowlisted producer workflow
directly for at most 20 successful main runs, preferring a run at the current main revision.
An earlier revision requires a comparison of at most 100 commits and fewer than 300 changed
files. Missing or expired proof preserves caches until another
authorized warmup establishes a replacement. Its tiny
`cache-lifecycle-receipts-<attempt>` artifact contains only `replacements.json`, retained
for seven days and bounded to 64 KiB/20 identities. PR artifacts are never used.
Cleanup installs no dependencies and repeats no quality pipeline. Existing required gates,
cache retention/storage limits and the measurable 95% restore target remain independent.
Native regression checks cover replacement proof, protected caches, PR/run races,
CodeQL attempts where applicable, bounded metadata and recovery after concurrent runs.

Graph snapshots read Git blobs in a single bounded `git cat-file --batch -z` process. The parser validates byte lengths, UTF-8, object type, complete framing, and resource limits. Each plan validation still reconstructs the complete graph; no previous graph or selection is trusted as a cache.

Signed APK builds and releases use their own [workflows and signing requirements](operations.md#release).

When evaluating a CI change, compare equivalent source scopes and cache states. The final job summarizes completed prerequisite jobs from the current GitHub run attempt. It reports job creation to start as the queue estimate and start to completion as runner execution. Missing or invalid timestamps are marked unavailable, and timing availability has no effect on the gate. Track overall workflow elapsed time separately from the sum of runner execution times and apply billing rules when estimating costs. Report local Git or test-runtime timings separately from hosted workflow timings.

Use the Windows job's step durations to compare SDK setup, locked resolution, release build,
installer creation and verification, the native editor test, the audio preview fixture build
and execution, and the asset check. CMake can schedule up to four concurrent build workers on
the standard Windows runner. The Flutter release and fixture builds execute sequentially
because they share generated files.
