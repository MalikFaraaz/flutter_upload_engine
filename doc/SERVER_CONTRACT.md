# Server Contract & Adapter Expectations

This document outlines the expectations between `upload_engine` and remote backend services or adapters.

## 1. Idempotency & Task Identification

- Every enqueue operation produces a persistent, unique RFC 4122 v4 `taskId`.
- The engine transmits this identifier via the standard HTTP header:
  ```http
  Idempotency-Key: <taskId>
  ```
- **Backend Recommendation:** 
  The server should record incoming `Idempotency-Key` headers. If a network interruption occurs *after* the server has written the file but *before* the client receives the HTTP response, the client will retry using the same `Idempotency-Key`. The server should recognize duplicate keys and return the original success response without creating duplicate stored files.

## 2. Supported Upload Methods

### 2.1 Standard Multipart (`UploadMethod.multipart`)
- Content-Type: `multipart/form-data; boundary=<boundary>`
- Metadata key-value pairs are transmitted as form fields.
- The file payload is streamed as a multipart file part with its `filename` and `Content-Type`.
- **Note:** Standard multipart uploads are **not** chunk-resumable. A dropped connection restarts transmission from byte 0 unless a specialized resumable protocol adapter is used.

### 2.2 Raw Binary (`UploadMethod.binaryPut` / `UploadMethod.binaryPost`)
- Content-Type: Matching request MIME type or `application/octet-stream`.
- File bytes are streamed directly in the request body.
- Content-Length indicates total byte size.

## 3. Response Status Codes & Retry Semantics

| HTTP Status | Interpretation | Engine Action |
| --- | --- | --- |
| `200 OK` / `201 Created` / `204 No Content` | Success | Mark task as `succeeded`; clean up staged files. |
| `408 Request Timeout` | Transient network stall | Bounded retry with exponential backoff & jitter. |
| `429 Too Many Requests` | Server rate limit | Bounded retry; strictly respects `Retry-After` header. |
| `500, 502, 503, 504` | Transient server error | Bounded retry with exponential backoff & jitter. |
| `401 Unauthorized` | Expired credential | Executes dynamic `credentialProvider` refresh hook once, then retries. |
| `400, 403, 404, 422` | Permanent client error | Non-retryable terminal failure (`failed`). |

## 4. `Retry-After` Header Formatting

The server may include a `Retry-After` header with HTTP 429 or 503 responses in either format:
1. **Delta-seconds:** `Retry-After: 120` (delay in seconds)
2. **HTTP-Date:** `Retry-After: Wed, 21 Oct 2026 07:28:00 GMT`
`upload_engine` parses both formats and respects the duration up to the configured `maxDelay`.
