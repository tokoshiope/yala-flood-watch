import 'dart:io';
import 'dart:typed_data';

/// Native IO implementation (iOS / macOS / Android) for atomic disk caching of snapshots and map tiles.
bool get isFlutterTestEnv => Platform.environment.containsKey('FLUTTER_TEST');

/// Resolve a persistent, OS-safe cache directory for the offline flood snapshot.
/// On iOS/macOS, `$HOME/Library/Caches` persists across normal launches (unlike `tmp/`,
/// which iOS purges aggressively) and is automatically excluded from iCloud backup.
Directory _resolvePersistentSnapshotDir() {
  final sep = Platform.pathSeparator;
  final home = Platform.environment['HOME'];
  if ((Platform.isIOS || Platform.isMacOS) && home != null && home.isNotEmpty) {
    return Directory('$home${sep}Library${sep}Caches${sep}yala_flood_cache');
  }
  final xdg = Platform.environment['XDG_CACHE_HOME'];
  if (xdg != null && xdg.isNotEmpty) {
    return Directory('$xdg${sep}yala_flood_cache');
  }
  if (home != null && home.isNotEmpty) {
    return Directory('$home$sep.cache${sep}yala_flood_cache');
  }
  return Directory.systemTemp;
}

File? _resolveSnapshotFile(Object? customFile, String defaultFilename) {
  if (customFile is File) return customFile;
  if (isFlutterTestEnv) return null;
  final dir = _resolvePersistentSnapshotDir();
  return File('${dir.path}${Platform.pathSeparator}$defaultFilename');
}

File? _resolveLegacyTempSnapshotFile(Object? customFile, String defaultFilename) {
  if (customFile is File || isFlutterTestEnv) return null;
  return File('${Directory.systemTemp.path}${Platform.pathSeparator}$defaultFilename');
}

Future<String?> readSnapshotFile(Object? customFile, String defaultFilename) async {
  final file = _resolveSnapshotFile(customFile, defaultFilename);
  if (file == null) return null;
  try {
    if (await file.exists()) {
      final txt = await file.readAsString();
      if (txt.isNotEmpty) return txt;
    }
  } catch (_) {}
  // Fallback to legacy tmp/ snapshot once during upgrade migration
  final legacy = _resolveLegacyTempSnapshotFile(customFile, defaultFilename);
  if (legacy != null && legacy.path != file.path) {
    try {
      if (await legacy.exists()) {
        final txt = await legacy.readAsString();
        if (txt.isNotEmpty) return txt;
      }
    } catch (_) {}
  }
  return null;
}

Future<bool> writeSnapshotFile(
  Object? customFile,
  String defaultFilename,
  String content,
) async {
  final file = _resolveSnapshotFile(customFile, defaultFilename);
  if (file == null) return false;
  try {
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(content, flush: true);
    await tmp.rename(file.path);
    // Clean up legacy tmp/ copy after successful write to persistent cache
    final legacy = _resolveLegacyTempSnapshotFile(customFile, defaultFilename);
    if (legacy != null && legacy.path != file.path) {
      try {
        if (await legacy.exists()) await legacy.delete();
      } catch (_) {}
    }
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> deleteSnapshotFile(Object? customFile, String defaultFilename) async {
  final file = _resolveSnapshotFile(customFile, defaultFilename);
  if (file != null) {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
  final legacy = _resolveLegacyTempSnapshotFile(customFile, defaultFilename);
  if (legacy != null && legacy.path != file?.path) {
    try {
      if (await legacy.exists()) await legacy.delete();
    } catch (_) {}
  }
}

Directory _tileDir(String subdir) => Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}$subdir',
    );

File _tileFile(String subdir, String filename) => File(
      '${_tileDir(subdir).path}${Platform.pathSeparator}$filename',
    );

Future<Uint8List?> readTileFile(
  String subdir,
  String filename, {
  bool allowInTest = false,
}) async {
  if (isFlutterTestEnv && !allowInTest) return null;
  try {
    final file = _tileFile(subdir, filename);
    if (await file.exists()) {
      return await file.readAsBytes();
    }
  } catch (_) {}
  return null;
}

Future<void> deleteTileFile(
  String subdir,
  String filename, {
  bool allowInTest = false,
}) async {
  if (isFlutterTestEnv && !allowInTest) return;
  try {
    final file = _tileFile(subdir, filename);
    if (await file.exists()) await file.delete();
  } catch (_) {}
}

Future<bool> writeTileFile(
  String subdir,
  String filename,
  Uint8List data, {
  bool allowInTest = false,
}) async {
  if (isFlutterTestEnv && !allowInTest) return false;
  File? tmp;
  try {
    final dir = _tileDir(subdir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = _tileFile(subdir, filename);
    tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(data, flush: true);
    await tmp.rename(file.path);
    return true;
  } catch (_) {
    try {
      if (tmp != null && await tmp.exists()) {
        await tmp.delete();
      }
    } catch (_) {}
    return false;
  }
}

Future<void> evictTileCacheOverflow(
  String subdir,
  int maxFiles, {
  bool allowInTest = false,
}) async {
  if (isFlutterTestEnv && !allowInTest) return;
  try {
    final dir = _tileDir(subdir);
    if (!await dir.exists()) return;
    final files = <({File file, DateTime modified})>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && !entity.path.endsWith('.tmp')) {
        try {
          final stat = await entity.stat();
          files.add((file: entity, modified: stat.modified));
        } catch (_) {}
      }
    }
    if (files.length <= maxFiles) return;
    files.sort((a, b) => a.modified.compareTo(b.modified));
    final removeCount = files.length - maxFiles + 40;
    for (var i = 0; i < removeCount && i < files.length; i++) {
      try {
        await files[i].file.delete();
      } catch (_) {}
    }
  } catch (_) {}
}

Future<void> clearTileCacheDir(String subdir) async {
  try {
    final dir = _tileDir(subdir);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {}
}
