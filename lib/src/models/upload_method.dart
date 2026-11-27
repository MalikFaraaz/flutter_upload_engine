/// The HTTP transport method used for an upload.
enum UploadMethod {
  /// Standard multipart/form-data upload.
  multipart,

  /// Raw binary body sent via HTTP PUT.
  binaryPut,

  /// Raw binary body sent via HTTP POST.
  binaryPost,
}
