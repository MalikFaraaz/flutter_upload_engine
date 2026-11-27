# Security Policy & Guidelines

Security and privacy are core architectural tenets of `upload_engine`.

## 1. Zero Credential Persistence

- The engine **never** writes authentication tokens, session cookies, API keys, Bearer headers, or signed URL secrets to local storage files, debug databases, or logs.
- Dynamic tokens are fetched just-in-time via the `credentialProvider` callback before byte transmission and exist only transiently in memory during HTTP request assembly.

## 2. Header and Query Redaction

- Internal diagnostic loggers and error formatters automatically redact sensitive header names (`Authorization`, `Cookie`, `Set-Cookie`, `X-Api-Key`, `Token`, `Proxy-Authorization`).

## 3. Cleartext Traffic Restriction

- By default, all upload requests must target `https://` URIs.
- Insecure `http://` schemes throw an `ArgumentError` unless explicitly opted into via `UploadConfig(allowClearTextHttp: true)` during local development and testing.

## 4. Metadata Guardrails

- User-attached metadata is bounded by `config.maxMetadataSize` (default 64 KB) to prevent disk and network exhaustion.

## 5. Storage Integrity & Quarantine

- Task state is persisted using atomic temporary file renames (`<taskId>.json.tmp` -> `<taskId>.json`).
- If corrupted or tampered JSON records are discovered during recovery, they are automatically quarantined to `<directory>/quarantine/` without crashing the application.
