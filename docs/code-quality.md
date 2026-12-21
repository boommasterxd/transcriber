# Code Quality

## Policy

All quality limits are strict. The repository has no legacy baseline or grandfathered violations. The duplication limit is zero for Dart and 5% for Node tooling. Existing violations intentionally fail CI until the code is corrected.

Review thresholds guide refactoring before CI limits are reached. CI limits are hard failures:

| Metric | Review threshold | CI limit | Implementation |
|---|---:|---:|---|
| Function length | over 50 lines | 100 lines | Dart Code Linter `lines-of-code` and Dart AST closure checks, plus Detekt `LongMethod` |
| File length | over 300 lines | 500 lines | `tool/quality/check_code_quality.dart`; equivalent `tool/ci/check-native-file-length.cjs` for native-only CI |
| Cyclomatic complexity | over 15 | 20 | Dart Code Linter `cyclomatic-complexity` and Dart AST checks, plus Detekt `CyclomaticComplexMethod` |
| Cognitive complexity | over 15 | 25 | Dart analyzer AST traversal; Detekt `CognitiveComplexMethod` |
| Parameters | over 4 | 6 | Complete analyzer AST parameter counts; Detekt `LongParameterList` |
| Nesting depth | over 3 | 4 | Dart Code Linter `maximum-nesting-level` and Dart AST closure checks, plus Detekt `NestedBlockDepth` |

Permanent tests protect the critical outcomes listed in [repository instructions](../AGENTS.md#testing-requirements). Verify changed app interactions directly, including relevant contrast, focus visibility, reduced motion, touch targets, overflow, scrolling, and keyboard behavior.

The desktop workflow applies the same six limits to maintained C++ and PowerShell sources, including test programs. Run `node tool/quality/node/check-cpp-quality.mjs` after the locked Node install and `pwsh -NoProfile -File tool/quality/check-powershell-quality.ps1`. The C++ check parses source with Tree-sitter. PowerShell uses its own parser. Run `node --test test/tool/quality/cpp_quality.test.cjs test/tool/quality/powershell_quality.test.cjs` to check enforcement.

GLib fixes the parameter lists for the signal callback of `g_dbus_connection_signal_subscribe` and the method and property callbacks of `GDBusInterfaceVTable`. The C++ gate recognizes these exact callback slots and signatures only. They retain every limit except the six-parameter maximum.

The [Windows focus callback](../windows/runner/editor.cpp) `Editor::Changed` must match [WinEventProc](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nc-winuser-wineventproc). Windows specifies all seven parameters and their calling convention. A parameter-count check cannot distinguish this required signature from an application-defined function. This exception applies only to that entry point. Keep the editor logic outside it.

The parameter gate walks every analyzer `FormalParameterList`, including constructors, factories, `copyWith`, functions, closures, callbacks, and function types. Analyzer AST checks also measure cyclomatic and cognitive complexity, including collection branches and switch expressions, and cover closure length and block depth. DCL size, cyclomatic complexity, and nesting measurements must be present exactly once and contain valid numeric values for each reported function. Malformed or incomplete reports fail.

`analysis_options.yaml` excludes generated build output and platform roots from Dart analysis. CI explicitly formats and analyzes maintained Dart code in `lib/`, `test/`, and `tool/`. Detekt inventories every maintained `.kt` and `.kts` file through Git, including unit tests, instrumented tests, and Gradle scripts. Required complexity rules include test paths. The native file-size check also covers Java fixtures and shell scripts. Generated and ignored build output is outside the maintained inventory. An unavailable or empty inventory fails.

Maintained Node sources and tests under `tool/` and `test/tool/` use Oxlint and Oxfmt. The shared lint command checks JavaScript and the cache lifecycle type declarations. The lint command explicitly excludes installed Node packages and generated JVM build output. Git ignore files and nested configurations cannot hide maintained sources. Correctness, performance, unused code, selected style rules and formatting block CI. The limits remain 500 lines per file, 100 lines per function including immediately invoked functions, cyclomatic complexity 20, cognitive complexity 25, six parameters and four nesting levels. The complexity plugin checks even short functions. Type-aware linting uses `oxlint-tsgolint` and does not replace compiler checks. Suspicious patterns require review unless an explicit error rule already blocks them.

The same command runs dependency-cruiser, which rejects unresolved imports, cycles, and imports from production tooling into tests. Its inventory includes JavaScript, TypeScript declarations, and type-only imports. The gate rejects an empty inventory or a dependency graph that omits an inventoried source file. Use `npm --prefix tool/quality/node run architecture` to run just this gate.

The Dart quality command checks the application dependency graph under `lib/`. Entrypoints compose application layers. UI and state can use lower layers, services may use shared core and data code, and core and persistence may use domain types. Models and catalogs form the domain layer, with access to the shared edition flag. The gate rejects dependencies in the reverse direction, cycles, and missing application targets. It follows imports, exports, conditional branches and the owning library's `part` declarations.

Nested configurations cannot override the central checks. The command rejects native lint and formatter suppression directives and ignores legacy lint directives. Node duplication uses at least 50 tokens and the general 5% limit; the existing Dart duplication limit remains zero.

The sole generated Dart source exception is `lib/data/database/app_database.g.dart`. The checked-in adapter lets builds run without generation and remains compiled through `app_database.dart`. Analyzer and Dart duplication exclusions name its exact path. The quality gate requires that file to be regular and to carry the generated header and the `app_database.dart` part declaration before omitting it from direct metrics. Maintained database declarations, queries, repositories, and migrations remain fully subject to the gates.

The pinned Flutter SDK requires `test_api` 0.7.14. The project resolves Analyzer 14.8.0 and Build Runner 2.17.2. Compiler-tool upgrades must preserve the repository-owned AST consumers, code generation, and quality checks without dependency overrides.

## Local Commands

Use the [pinned Flutter and Dart SDK](operations.md#local-flutter-sdk) and resolve the exact locked dependency graph:

```bash
bash tool/sdk/run.sh flutter pub get --enforce-lockfile
```

Check formatting and static analysis:

```bash
bash tool/sdk/run.sh dart format --output=none --set-exit-if-changed lib test tool
bash tool/sdk/run.sh flutter analyze --fatal-infos
```

Run the complete Dart suite, including app and CI-tool tests, from the installed checkout:

```bash
bash tool/sdk/run.sh dart run tool/ci/run_test_plan.dart
```

For targeted local runs, pass the affected test files to `bash tool/sdk/run.sh flutter test --no-pub`. See [CI test selection](ci-test-selection.md) to calculate the same plan as CI.

Collect size and complexity metrics, then enforce them alongside the Dart architecture rules:

```bash
quality_dir="$(mktemp -d)"
trap 'rm -rf -- "$quality_dir"' EXIT
bash tool/sdk/run.sh dart run dart_code_linter:metrics analyze lib test tool \
  --reporter=json \
  --json-path="$quality_dir/metrics.json" \
  --no-fatal-warnings >/dev/null
bash tool/sdk/run.sh dart run tool/quality/check_code_quality.dart \
  --metrics "$quality_dir/metrics.json"
```

Check unused declarations and files:

```bash
bash tool/sdk/run.sh dart run dart_code_linter:metrics check-unused-code \
  lib test tool --analyze-private-members
bash tool/sdk/run.sh dart run dart_code_linter:metrics check-unused-files lib test tool
```

Check Node tooling using its isolated, private npm package and generated lockfile:

```bash
npm ci --prefix tool/quality/node --ignore-scripts --no-audit --prefer-offline
npm --prefix tool/quality/node run check
npm --prefix tool/quality/node run audit -- --package-lock-only
```

The package requires Node.js 26.x. Oxlint, oxlint-tsgolint, oxlint-plugin-complexity, Oxfmt, jscpd and dependency-cruiser are MIT-licensed development tools. The isolated package uses Apache-2.0-licensed TypeScript to let dependency-cruiser inspect type-only imports. These tools run during development and CI. The check runs real CLI regressions for architecture, blocking metrics, formatting, unused code, suppression resistance, and duplication. OSV checks the production npm graph and excludes development-only packages. Dependabot maintains this package separately. CI restores the shared npm content store before every locked installation, including Dart duplication tooling. The independent audit remains blocking. See [shared dependency stores](ci-test-selection.md#shared-dependency-stores).

Check maintained Kotlin with the pinned, checksum-verified Detekt CLI and formatting plugin:

```bash
bash tool/quality/check_kotlin_quality.sh
node tool/ci/check-native-file-length.cjs
JAVA_HOME=/path/to/jdk25 android/gradlew -p android \
  :app:verifyAuditedAndroidDependencies :app:testDebugUnitTest \
  :app:compileDebugAndroidTestKotlin
```

Follow the [local device prerequisites and commands](operations.md#validation) for `:app:connectedDebugAndroidTest` and the separate document-picker recovery check. The test-report guard requires an executed, unskipped test from every maintained instrumentation class. Run both device checks locally. CI runs native unit tests without an emulator. Samsung and Pixel keyboard behavior remains part of the [device release procedure](operations.md#keyboard-dictation-verification).

Run the manifest-listed pure Kotlin tests without Flutter or an Android SDK:

```bash
JAVA_HOME=/path/to/jdk25 android/gradlew -p tool/ci/jvm test --no-daemon
```

The independent build uses the existing Gradle wrapper, JDK 25, Kotlin 2.5.0, and JUnit 4.13.2, with committed dependency locks and SHA-256 verification metadata. Its sources reference the maintained files under `android/app/src/`. Refresh these locks and verification metadata deliberately when updating dependencies, and review the changed artifact hashes. The regular Android command above still runs every JVM test; it needs no exclusion property. Both builds share a JUnit-report guard requiring actual execution in every configured test class, including Android's complete maintained unit-test inventory.

### Temporary security constraints

Android uses Guava 33.8.0-android in the application graph and 33.8.0-jre in the unit-test graph for GHSA-xxph-c9ww-hj94. Retain the constraints until the respective transitive graphs independently resolve fixed versions.

`android/app/gradle.lockfile` covers the release runtime, instrumented-test runtime, unit-test compile and runtime graphs, and both offline Robolectric SDKs. After an intentional dependency update, regenerate it with `android/gradlew -p android :app:verifyAuditedAndroidDependencies --write-locks`. Then run `:app:verifyAuditedAndroidDependencies` without `--write-locks` to verify strict resolution. Review the lockfile diff before integration.

### Native test dependencies

Android unit tests use Robolectric 4.18.1 and Mockito 5.25.0 at explicit platform boundaries. Gradle resolves and locks the API 35 and API 37 sandboxes separately for offline use. The sensitive clipboard test exercises both SDKs. Gradle, the Robolectric workers and the standalone Kotlin job use JDK 25. Application Java and Kotlin bytecode also target Java 25. The OSV workflow scans the Android graphs alongside Pub and the standalone JVM graph. Robolectric and Mockito are MIT-licensed. See the [Robolectric compatibility table](https://robolectric.org/compatibility_table/).

The Android test runtime declares `kotlin-stdlib-common` at the toolchain version to match its locked graph. After refreshing the locks, verify the ordinary test command with locked resolution.

### Dart duplication and bundle

Check Dart duplication with the same locked detector as the Node quality package.
Install the package with the Node tooling command above before running this check.
The Dart configuration preserves the 50-token minimum, zero duplication threshold,
and generated Drift adapter exclusion, and rejects an empty scan:

```bash
npm --prefix tool/quality/node run duplicates:dart
```

Build and verify the Flutter asset bundle:

```bash
bash tool/sdk/run.sh flutter build bundle --debug
test -s build/flutter_assets/kernel_blob.bin
test -s build/flutter_assets/AssetManifest.bin
```

## CI Jobs

Linux-hosted Flutter jobs, including manual APK validation and releases, use `.github/actions/setup-flutter` to read the exact version from `.fvmrc`. It calls the MIT-licensed `flutter-actions/setup-flutter` at commit `0e3ac53a5126c46be01612423cf26b5d59018adc`, which pins both cache dependencies to full SHAs and verifies downloaded SDK archives against the official Flutter release checksum. Shared restore-only SDK and lockfile-keyed package stores are managed by `.github/actions/dependency-cache`, with the trusted `main` warmup as their producer. The upstream action's automatic caches are disabled to avoid duplicate transfers. This replaces `subosito/flutter-action`, whose internally tagged cache dependency is incompatible with enforced SHA pinning.

The Windows desktop job uses the shared Flutter setup action. The optional [Windows SDK cache](ci-test-selection.md) has its own identity and a trusted producer. A cache miss uses the pinned installer. Desktop runners, headers and package scripts remain subject to the file-length gate.

`.github/workflows/ci.yml` starts only jobs required by the complete change scope:

- `Workflow lint` resolves locked Node quality tools and enforces Node static quality and duplication. The narrow Gitleaks updater test plan adds just the dedicated parser test. The regular workflow lint path runs CI and release helper regressions and checks workflows and shell scripts with pinned linters. Its APK signing fixture uses a synthetic signing key and the Android SDK tools. Downloaded linters must match their checksums.
- `Dart quality, tests and bundle` shares one Flutter installation and locked dependency resolution across formatting, analysis, critical tests, size and complexity, unused code and files, duplication, and applicable bundle builds. Independent checks still run after a failure, and the job fails.
- `JVM quality and tests` runs the manifest-listed pure Kotlin tests without Flutter or an Android SDK, plus Detekt and the native file-length gate, only when the plan excludes Android. CI-tool changes additionally exercise the JVM defect and skip fixtures.
- `Android quality and unit tests` checks file lengths, then runs Detekt alongside the single Gradle invocation for audited dependency resolution and native unit tests. The final gate requires the combined step to succeed whenever this job is selected.
- When the plan requires a build, [Desktop packages](../.github/workflows/desktop.yml) also runs Linux and Windows release builds, packaging, startup, second launch, shutdown and checksum checks. The final gate requires success from both jobs and both asset-verification steps. See [desktop validation](desktop.md#validation).
- Full plans and edition changes require successful update selection for both editions and Flutter bundle verification. Application APK builds and manifest verification run only in dedicated build and release workflows.
- Duplication still rejects every Dart clone of at least 50 tokens; static Dart checks retain their full source scope.
- Bundle verification runs for Dart production changes, assets, dependencies, packaging and global configuration, and unknown impact. When Gradle assembles the debug bundle, the native job verifies its kernel and asset manifest.

`.github/workflows/dependency-audit.yml` runs a pinned, checksum-verified OSV Scanner binary directly with read-only repository permissions. It scans `pubspec.lock`, `android/app/gradle.lockfile`, the independent JVM `gradle.lockfile` and its dependency verification metadata, and `tool/quality/node/package-lock.json`. The explicitly loaded [npm override](../tool/quality/node/osv-scanner.toml) excludes the npm `dev` group, including transitive dev-only packages, from vulnerability blocking. Shared production and development packages remain scanned. Pub and Gradle scanning include development and test dependencies.

The audit verifies that each input is a readable, nonempty file at its expected checkout path. Before invoking OSV, it validates the two Gradle lockfiles for well-formed module and configuration entries, at least one module, and exactly one empty-configuration marker. Invalid inputs and scanner failures block the job.

The npm preflight validates dependency groups and audits the locked production graph with `npm audit --omit=dev --audit-level=high --package-lock-only`. The [group validator](../tool/ci/check-osv-npm-scope.cjs) rejects malformed lockfiles and classifications that the pinned scanner cannot safely distinguish, including `devOptional`, ambiguous shared optional or bundled identities, and unreviewed Git or link packages. High and critical npm production findings and audit execution errors block CI. OSV fails on configuration or scanner errors and known vulnerabilities within its scope. The PR checks apply to every non-documentation change because advisory data changes independently of dependency versions. Weekly and manual scans apply the same dependency policy.

The reusable dependency audit runs the npm preflight and OSV scan in one blocking job. All callers run the same checks without a bypass input. See [CI test selection](ci-test-selection.md#runner-work-and-caches).

`.github/workflows/gitleaks.yml` scans the merge working tree and the full PR commit range with redaction, including secrets removed before the final tree. For a PR, it reads the version, checksum, detector policy, historical fingerprints, and regression suite from the exact base commit. The checksum-verified binary runs that suite before scanning. Inline suppression comments are disabled and the checked-out ignore file is treated as scan input. The default detectors cover every path without test or Firebase-file allowlists. A manual dispatch uses the selected revision's policy and scans the full fetched history. Changes to the required workflow itself remain subject to review because GitHub runs the PR's workflow definition.

The only historical exceptions are three commit/path/rule/line fingerprints in [`.gitleaksignore`](../.gitleaksignore), covering Google keys the project owner confirmed are no longer usable. Their rationale and limits are recorded in [security](security.md#historical-scanner-exceptions). Scanner regressions also prove that the same synthetic credential in a later commit remains blocked.

Lightweight classification, Gitleaks, metadata and publication jobs use `ubuntu-slim` with five- or ten-minute timeouts. The dedicated Gitleaks updater test-only plan also uses `ubuntu-slim` for workflow lint. Broader workflow lint, Dart and native quality/build jobs, and the direct OSV scan use regular runners. The [final verification job](ci-test-selection.md) always uses `ubuntu-slim`.

### Local Node Dependency Review

Before merging, run `npm --prefix tool/quality/node audit --include=dev` locally
for the complete Node tooling dependency review. Dev-only npm findings do not
automatically block merging, and development tools remain installed for quality
checks. The blocking npm production audit and the OSV npm scan exclude dev-only vulnerabilities. Pub and Gradle scans include development and test dependencies.

### Native GitHub Scanning

Repository secret scanning and push protection are enabled, independently of required Gitleaks. Fork workflow approval is configured as `all_external_contributors`.

`.github/workflows/codeql.yml` defines one advanced configuration for Actions, JavaScript/TypeScript, Kotlin and Linux and Windows C/C++, using the pinned Flutter SDK and JDK 25. A Slim job classifies the complete PR or push diff before scheduling the analysis matrix. Only a proven docs-only change skips the matrix. Bundled privacy policies, uncertain diffs and scheduled analyses retain the matrix. Kotlin compilation disables build-cache and up-to-date reuse so the extractor sees maintained sources. The required `CodeQL gate` waits for the matrix and checks a separate completion marker from each of the five analyses. Failed classification, cancellation, missing results and unexpected skips block merging. Scheduled runs always require all five analyses. This gate verifies execution independently of the code scanning alert status.

The Kotlin CodeQL job restores the shared Gradle dependency store through the same native
interface as CI and releases; overlapping CodeQL dependency caching is disabled. Fresh
traced compilation remains mandatory. Overlay and TRAP caches require verified replacements
from a successful current-main run attempt in the same cache family. See
[cache lifecycle](ci-test-selection.md#runner-work-and-caches) for metadata trust and recovery.

The Windows CodeQL release build runs up to four CMake build jobs and enables two parallel compiler processes for the runner target. Verify the total time and all five analyses on GitHub after changes. Linux builds request only missing system packages. The final CI job checks individual results for workflow and shell lint, Node quality, native file lengths, APK signing and the selected JVM tests.

GitHub-hosted analyses use CodeQL CLI 2.27.7. Its [version-specific language support table](https://github.com/github/codeql/blob/codeql-cli/v2.27.7/docs/codeql/reusables/supported-versions-compilers.rst) covers Kotlin 2.4.21. The pinned action resolves the hosted bundle automatically. When upgrading Kotlin or CodeQL, verify from the hosted run that the selected bundle extracts and analyzes the maintained Kotlin sources with the application toolchain.

APK-build workflows default to `contents: read`. Release compilation produces an unsigned artifact. Signing uses the established key in the protected `release-signing` environment and verifies the package and exact certificate. The separate protected publication job receives write permissions to publish verified assets and remove the intermediate artifacts. The preview uses its own package ID and the runner's debug key. See [release operations](operations.md#release).

## Protected Pull Requests

Automatic quality checks and secret scanning run on pull requests targeting `main`, using GitHub's simulated merge checkout. They do not run again on the resulting `main` push. The final `CI` check validates all planned job results and compares the plan's base, head and checkout SHAs with the current workflow event. Failed, cancelled, missing, stale or unexpectedly skipped work blocks the final check.

Only a nonempty, complete change set entirely below the root `docs/` directory and excluding the two bundled privacy policies takes the documentation short path. `tool/ci/detect-change-scope.cjs` compares the merge base with the PR head, includes both sides of renames, and defaults to full CI on uncertainty. Other recognized changes select relevant jobs, and Flutter tests use the analyzer dependency graph. Documentation-only changes intentionally skip all expensive jobs and still receive a real successful `CI` result. Root Markdown and other unknown inputs run full CI. Secret scanning and PR-title validation remain required. [CI test selection](ci-test-selection.md) documents mappings, local selection commands, and cache policy.

The active GitHub ruleset requires exactly `CI`, `CodeQL gate`, `gitleaks` and `Validate PR Title`, with an up-to-date branch. The owner retains the [repository admin bypass](decisions/repository-admin-bypass.md). Actions must be pinned to complete commit SHAs. Dependabot proposes weekly updates for the isolated npm tooling package, Pub, GitHub Actions, and the Gradle projects in `/android` and `/tool/ci/jvm`. Version updates run on Mondays at 02:00 Europe/Berlin. Ordered groups separate routine changes from tooling, known pre-1.0 minors and major upgrades. The two Gradle roots share JUnit updates by dependency name. A shared update requires review when it touches Android. Security updates keep their independent schedule.

When a Flutter or Gitleaks updater opens or updates a pull request with `GITHUB_TOKEN`, a maintainer with write access must review the changes and select **Approve workflows to run** for pending [workflow runs](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow). Check that all required jobs start after approval.

The Flutter and Gitleaks updaters recover an existing version branch if it has no pull request and its single manifest-only commit contains the exact expected update. They preserve existing pull requests, including closed ones. A conflicting branch fails explicitly and stays available for inspection.

### Dependabot merge policy

The [policy](../.github/dependabot-policy.json) and [guard](../tool/ci/dependabot/run.cjs) run from trusted main after successful PR CI or CodeQL completion. A CodeQL trigger must resolve a unique CI run for the same PR, head and base. Both checks must pass before merging. The scripts live under `tool/ci` so the existing Node quality gates check them. Both jobs verify the run, same-repository PR, current revisions and one verified GitHub-signed bot commit. They never run PR code, download PR artifacts or install project dependencies. Group names grant no permissions. The guard reads the fixed policy file and accepts the event on standard input. Only fixed job outputs go to standard output. Diagnostics go to standard error.

Policy exclusions are case-insensitive literals. Entries in `exclude` match exact names, except that a trailing slash matches a package scope. Optional `excludePrefixes` entries match literal prefixes. The Android namespace uses the exact name `com.android` and separate dot and colon prefixes so `com.androidx` stays distinct.

- Pub and Android Gradle changes always require human review. Their manifests and locks can change code shipped in the APK, including transitive dependencies. A verified Dependabot signature authenticates the update request, not the package contents. Check new package sources and the resolved dependency changes before merging.
- Library auto-merge is limited to the isolated npm tooling and standalone JVM tests. Only stable patch and minor updates with signed metadata and approved manifest or lockfile paths qualify. Before 1.0 only patches qualify. Kotlin (including the plugin named `jvm`), AGP, Gradle itself, Flutter SDK, platform constraints, verification metadata and excluded tools require review.
- Actions require a complete pin-only diff in listed workflows. Each exact action, including its subpath, must match the allowlist. Both SHAs must resolve to their upstream version tags and advance within the same major. Only the semantic title check in the read-only title workflow qualifies. Actions used in privileged jobs, signing, artifact handling or composite actions require human review. Review the upstream changes before accepting a new pin. A matching tag alone cannot establish that the code is safe.
- After a two-minute review window the write job repeats inspection, checks strict protection, the current CI run and required checks, and rejects discussion, review requests or an unclean merge state. Only the intentional Dependabot title skip is accepted. It requests an immediate squash bound to the exact head SHA and verifies the returned commit. Uncertain candidates remain open without a pending merge.

Keep the groups, policy, workflow names and effective required checks aligned. See [cache reconciliation](ci-test-selection.md#shared-dependency-stores) for the post-merge handoff.

### CI Helper Regressions

Run the dependency-free CI helper and cache-lifecycle regressions from the repository root with Node.js 26.x:

```bash
node --test test/tool/ci/*.test.cjs test/tool/ci/cache-lifecycle/*.test.cjs
```

Run the focused JVM execution, Gradle warmup, and Kotlin quality fixtures for changes to those controls:

```bash
JAVA_HOME=/path/to/jdk25 node --test \
  test/tool/ci/jvm-test-failure.integration.cjs \
  test/tool/ci/gradle-cache.integration.cjs \
  test/tool/ci/kotlin-quality.integration.cjs
```

Run the scanner regressions with the pinned binary after verifying its archive against `.gitleaks-version`:

```bash
GITLEAKS_EXECUTABLE=/path/to/checksum-verified/gitleaks \
  node --test test/tool/ci/gitleaks.integration.cjs
```

These tests create only isolated synthetic credentials and Git history, suppress scanner output, and remove their temporary fixtures. A missing scanner fails instead of silently skipping verification.

Applicable workflow changes run the Node helper regressions in the workflow-lint job. They cover complete change ranges, rename boundaries, incomplete history, job selection, failure handling in the final gate, and cache lifecycle policy. The scanner integration tests run in the Gitleaks workflow. The Dart suite includes selector and execution-report checks. Manual CI runs take the full path. Manual secret scans cover all available history.

## Fixing Failures

Fix the underlying code or tests. Do not add baselines, exclusions, suppressions, threshold increases, empty tests, or generated-looking wrappers that only move a violation. Refactor toward focused functions and files, test observable behavior, remove genuinely unused code, and extract shared behavior only when the duplication represents one stable responsibility.
