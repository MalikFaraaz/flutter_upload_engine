/// A dependable, backend-agnostic foreground upload engine for Flutter
/// with persistent queueing, retries, bounded concurrency, and progress tracking.
library;

// Public API
export 'src/api/upload_manager.dart';
export 'src/api/upload_task.dart';

// Models
export 'src/models/failure_category.dart';
export 'src/models/persisted_task_record.dart';
export 'src/models/retry_policy.dart';
export 'src/models/upload_config.dart';
export 'src/models/upload_failure.dart';
export 'src/models/upload_method.dart';
export 'src/models/upload_priority.dart';
export 'src/models/upload_request.dart';
export 'src/models/upload_result.dart';
export 'src/models/upload_status.dart';
export 'src/models/upload_task_snapshot.dart';

// Ports & Extensibility Interfaces
export 'src/ports/cancellation_signal.dart';
export 'src/ports/clock.dart';
export 'src/ports/connectivity_monitor.dart';
export 'src/ports/upload_store.dart';
export 'src/ports/upload_transport.dart';

// Implementations
export 'src/storage/in_memory_upload_store.dart';
export 'src/storage/json_file_upload_store.dart';
export 'src/transport/fake_upload_transport.dart';
export 'src/transport/http_upload_transport.dart';

// Core State & Utilities
export 'src/core/state_machine.dart' show InvalidStateTransitionException;
export 'src/utils/uuid.dart' show UuidUtil;
