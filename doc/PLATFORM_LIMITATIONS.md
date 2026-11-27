# Platform Capabilities & Limitations

`upload_engine` is designed with honesty and clarity regarding OS-level execution constraints.

## Current Support Matrix (v0.1 MVP)

| Capability | Android | iOS | Desktop (Win/macOS/Linux) | Web |
| --- | --- | --- | --- | --- |
| Foreground HTTP Streaming | ✅ Yes | ✅ Yes | ✅ Yes | ❌ Later Phase |
| Local Queue Persistence | ✅ Yes | ✅ Yes | ✅ Yes | ❌ Later Phase |
| Throttled Progress / ETA | ✅ Yes | ✅ Yes | ✅ Yes | ❌ Later Phase |
| Concurrency Control & FIFO | ✅ Yes | ✅ Yes | ✅ Yes | ❌ Later Phase |
| Process Restart Recovery | ✅ Yes | ✅ Yes | ✅ Yes | ❌ Later Phase |
| OS Background URLSession | Planned (v0.4) | Planned (v0.4) | N/A | N/A |
| Android WorkManager Service | Planned (v0.3) | N/A | N/A | N/A |

## Honest Realities

1. **Foreground Process Lifetime (v0.1):**
   In version 0.1, uploads execute while the host app process remains active. If the operating system force-kills the app process, active transfers pause and are safely recovered to `queued` state upon subsequent app launch.
2. **Resumability vs Multipart:**
   Standard HTTP multipart transfers cannot resume mid-stream without explicit server-side chunked protocol support (such as TUS or S3 multipart API). `upload_engine` does not pretend a dropped multipart connection can resume from the middle: it restarts the transfer cleanly.
3. **Web Platform:**
   Web is excluded from MVP because browser lifecycle, stream backpressure, CORS, and storage APIs fundamentally differ from mobile environments.
