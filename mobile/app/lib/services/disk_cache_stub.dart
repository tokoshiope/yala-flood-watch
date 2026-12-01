import 'dart:typed_data';

/// Web stub for disk cache operations (Safari/Web uses browser HTTP cache + SharedPreferences/localStorage).
bool get isFlutterTestEnv => false;

Future<String?> readSnapshotFile(Object? customFile, String defaultFilename) async => null;

Future<bool> writeSnapshotFile(Object? customFile, String defaultFilename, String content) async => false;

Future<void> deleteSnapshotFile(Object? customFile, String defaultFilename) async {}

Future<Uint8List?> readTileFile(
  String subdir,
  String filename, {
  bool allowInTest = false,
}) async =>
    null;

Future<void> deleteTileFile(
  String subdir,
  String filename, {
  bool allowInTest = false,
}) async {}

Future<bool> writeTileFile(
  String subdir,
  String filename,
  Uint8List data, {
  bool allowInTest = false,
}) async =>
    false;

Future<void> evictTileCacheOverflow(
  String subdir,
  int maxFiles, {
  bool allowInTest = false,
}) async {}

Future<void> clearTileCacheDir(String subdir) async {}
