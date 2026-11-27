# Upload Engine - Technical Requirements Document (TRD)

## 1. Architectural Principles
- Core orchestration must not know about Firebase, Supabase, S3, or a specific app backend.
- Keep transport, storage, connectivity, clock, and background execution behind interfaces so they can be replaced in tests.
- Never load a complete large file into memory by default; stream from disk in bounded chunks.
- Never persist raw access tokens, refresh tokens, cookies, or signed URLs. Resolve credentials just-in-time.
- Expose immutable snapshots and typed streams rather than requiring a state-management framework such as GetX, Riverpod, or Bloc.
- Keep UI widgets optional. The engine must work without Material widgets.

## 2. Queue & Concurrency Management
- Default global concurrency: 2; configurable via `UploadConfig`.
- Priority order: high before normal before low; FIFO by enqueue sequence within the same priority.
- Apply per-host concurrency limit (`perHostLimit`) so single destinations are not overwhelmed.
- Deduplication: never run the same task ID twice concurrently.

## 3. Retry Classification & Backoff
- Bounded exponential backoff with full jitter:
  `cap = min(maxDelay, initialDelay * backoffMultiplier^(attempt - 1))`
  `actualDelay = cap * (1 - jitterFactor) + cap * jitterFactor * random(0..1)`
- Respects `Retry-After` header when provided by server up to `maxDelay`.
- Differentiates transient failures (network, 429, 500, 502, 503, 504) from permanent client rejections (400, 403, 404, 422).

## 4. Local Storage Contract
- Atomic file persistence using `<taskId>.json.tmp` written and renamed to `<taskId>.json`.
- Schema versioning with migration hooks.
- Corrupted JSON files automatically quarantined to prevent crashing initialization.
- File integrity check: verifies source file exists and verifies size/modification time before resuming.
