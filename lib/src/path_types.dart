/// File categories accepted by `getExternalStorageDirectories`.
enum StorageDirectory {
  /// Music tracks and albums.
  music,

  /// Downloaded podcast episodes.
  podcasts,

  /// Audio files used as phone ringtones.
  ringtones,

  /// Sounds used by alarms.
  alarms,

  /// Sounds used by notifications.
  notifications,

  /// Pictures and other still images.
  pictures,

  /// Movies and other video files.
  movies,

  /// Files saved as downloads.
  downloads,

  /// Camera photos and videos, commonly stored under DCIM.
  dcim,

  /// Documents such as text files and PDFs.
  documents,
}

/// Thrown when a supported directory query requires a path and receives none.
class MissingPlatformDirectoryException implements Exception {
  /// Creates an exception with a [message] and optional platform [details].
  const MissingPlatformDirectoryException(this.message, {this.details});

  /// Describes the directory that could not be located.
  final String message;

  /// Further information about the failure, if available.
  final Object? details;

  /// Describes the failure and includes [details] when present.
  @override
  String toString() {
    final description = 'MissingPlatformDirectoryException($message)';
    return details == null ? description : '$description: $details';
  }
}
