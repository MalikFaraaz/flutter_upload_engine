## 0.0.1

- Initial core MVP release of Upload Engine for Flutter.
- Foreground HTTP queue with priority and FIFO ordering.
- Atomic local file storage (`JsonFileUploadStore`) and in-memory store.
- Streaming HTTP multipart and raw binary PUT/POST transport.
- Bounded exponential backoff with full jitter and `Retry-After` header parsing.
- Dynamic credential resolution callback executed just-in-time.
- Automatic quarantine of corrupt persistence records.
- Optional UI widgets: `UploadProgressBar`, `UploadTaskTile`, `UploadQueueSummary`.
- Local reference mock server and complete Flutter example application.
