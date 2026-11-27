/// Scheduling priority for an upload task.
///
/// Within each priority level, tasks are dispatched in FIFO order based on their
/// enqueue timestamp. Higher priority tasks are always dispatched before lower
/// priority tasks.
enum UploadPriority implements Comparable<UploadPriority> {
  /// Low priority task.
  low(0),

  /// Normal/default priority task.
  normal(1),

  /// High priority task (e.g. user-initiated foreground upload).
  high(2);

  final int value;

  const UploadPriority(this.value);

  @override
  int compareTo(UploadPriority other) => value.compareTo(other.value);
}
