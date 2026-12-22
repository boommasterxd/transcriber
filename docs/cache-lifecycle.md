# Audio Cache Lifecycle

## Ownership

Every processing input has one ownership value:

| Ownership | Meaning | Deletion policy |
|---|---|---|
| `external` | Original file outside managed storage | Never delete |
| `temporary` | App-owned import, share, or recording working copy | Explicit discard or successful save makes the copy eligible for removal. The engine lease protects working copies kept for retry. Unleased files are eligible for expiration and quota eviction. |
| `retained` | App-owned audio attached to a saved note | The note deletion flow queues the audio for removal when undo closes |

## Directories

- Android document-picker and share copies and desktop file imports use cache directory `shared`.
- temporary path imports and legacy working copies: cache `audio/import`
- recordings: cache `audio/recording`
- Staged retention copies use `audio/retention-staging` in Android cache or desktop application support. The desktop location keeps promotion on the same filesystem as retained audio.
- retained note audio: application support `audio/retained`

Paths are created through `StoragePaths`. Ownership checks resolve filesystem aliases before comparing a file with its managed root. This accepts Android aliases such as `/data/data` and `/data/user/0` for the same app-private cache without broadening the allowed directories. Cleanup refuses paths outside the directory implied by ownership.

## Limits

- maximum input for file selection and sharing: 100 MiB
- temporary TTL: 24 hours
- combined picker, share, path import and recording quota: 512 MiB
- quota eviction: least recently modified first

Android reserves space before writing a picker copy, share copy, or recording. The process-wide quota counts managed files and outstanding write reservations across engines. A recording reserves its full capture budget. An import with a declared length reserves that amount. An import of unknown length receives up to the available budget and must fit within its reservation. To make room, the quota evicts eligible unleased files, oldest modification first. A write fails if it cannot reserve the required space.

On Android, engine-scoped leases protect in-progress writes and finished working copies, including those kept for processing retry or preview. Before Dart accepts a temporary file, the native cache checks that it belongs to that engine and its write has completed. Explicit discard releases the lease after removal. Failed discards can be retried on a later cache scan. Finished leases abandoned or left behind by a closed engine become eligible for cleanup. Expiration is checked during cleanup or reservation according to file modification time.

On Linux and Windows, the app's shared cache manager serializes reservations and temporary cache cleanup. Before creating a file, an import reserves the validated source length and a recording reserves its full capture limit including the WAV header. A growing source cannot exceed the reserved length. Each scan counts pending reservations once, even if a partial file already exists. Active files are protected from eviction. If eviction cannot free enough space, the write fails before the destination is created. Completing or abandoning a write releases its reservation.

Empty files, unsupported extensions, traversal outside managed roots, and symlink entries are rejected or ignored. Retention staging is outside the shared reservation budget. Staged copies have a per-file limit and are eligible for expiration after 24 hours. Retained note audio is stored outside the temporary cache.

## Lifecycle

The Dart cache scan reads file metadata in a worker isolate without following directory links. The worker waits for the owning engine to consume each batch of 256 entries before continuing. Small scans return their entries directly. The worker never deletes files. The engine rechecks active paths and removes eligible files sequentially.

Desktop quota enforcement keeps at most 256 eviction candidates at a time, ordered by modification time and then path. If more space is needed, the next scan starts selecting candidates after the last attempted entry, including failed deletions. Expiration-only cleanup skips quota eviction.

Desktop imports and retained-audio staging copy files in a Dart worker isolate. Each copy reuses a single 256 KiB block. The worker reads at most one byte past the permitted size to detect a growing source, never writes excess bytes and closes both handles. For desktop imports, the worker checks the header of the completed private copy against the file extension. For retention, the same worker renames the completed partial file into staging. The repository still controls promotion to retained storage.

The desktop picker and file-open handoff both stream local files into a newly created UUID-named working copy. Reject unsupported paths and links, limit bytes while reading, then inspect the copied container header before processing. A sanitized original basename can be displayed but never selects the destination. The cache keeps active copies out of pruning. File export saves a separate text document outside this lifecycle.

Recordings use the recording cache. The Android document picker and share flow stream each file to the shared import cache before processing. Dart validates and registers the existing copy. An unsaved share result keeps its input in temporary storage and can play it when audio retention is enabled. Audio retention is enabled by default. The processing run uses its settings snapshot to decide whether to promote a copy to retained storage. After a successful save, the app discards the temporary input.

The Android picker and the share activity use the same bounded background worker, with at most one waiting import. A private bound service in the `:audio_import` process performs foreign-provider metadata, MIME-type, open, read and close operations. It sends bytes through a reliable pipe; the main process retains cache writes, quotas and ownership. Path handoff waits asynchronously with a 60-second deadline after file selection or share import start. Before handoff, cancellation unbinds the service, which terminates its process independently of provider cooperation, and discards partial files. Worker release waits for service death before starting another import. Pipe errors reject incomplete audio. After handoff, Dart owns the working copy and discards it on cancellation.

Cancellation and abandoned share previews discard their app-owned working copy. A processing failure can keep the copy for retry while the lease remains active. On startup, both flows attempt expiration of eligible files, and the normal app also reclaims eligible files above the quota. Later reservations enforce the budget in both flows.

A one-time repair recognizes legacy recordings only in the private support directory under `audio/rec_<13-digit timestamp>.wav`. It checks the recording source and rejects symbolic links. External originals remain outside the deletion queue.

On Android, the legacy share repair checks shared notes with external ownership against the private `cache/shared` directory and the historical timestamp-prefixed filename. It rejects symlinks. Promotion updates ownership and schedules cleanup of the old copy transactionally. A failed transfer keeps the original reference available for retry.

Deleting a note records its retained-audio path as a pending deletion in the same database transaction. For undoable deletions, that transaction also captures the current note and its children. Undo restores that snapshot and clears the candidate. Recovery skips paths protected by an active undo or retry. Once the undo notice closes, the 20-note limit evicts the oldest entry, or the user dismisses a failed restore, the app checks for another note reference and attempts ownership-checked deletion. Normal app startup and foreground return each retry at most 128 queued candidates in insertion order. When reservations remain, a single delayed pass runs after the two-minute reservation window. Unsuccessful attempts move to the end of the queue so they cannot indefinitely block later candidates. The share entry point skips this recovery, and cleanup never sweeps unrelated retained files, which may belong to an unsaved share preview.

Retained audio is prepared as a bounded temporary copy. The repository reserves its destination for two minutes in the durable deletion queue before a guarded rename promotes the file to retained storage. Recovery skips active reservations when listing and claiming candidates. A failed commit releases the reservation. After a crash, the deadline makes the candidate eligible again. A successful note transaction claims that destination and the app discards the source working copy. If persistence fails, the result and source remain available for retry without another provider request. Startup can reclaim an unreferenced promoted file from the queue and expire abandoned stages and partial files. Share dismissal drains processing before closing its database, and repeated commit requests share one operation.
