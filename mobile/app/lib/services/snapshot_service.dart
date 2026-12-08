import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yala_flood_app/config/app_config.dart';
import 'package:yala_flood_app/models/flood_snapshot.dart';
import 'package:yala_flood_app/services/disk_cache_stub.dart'
    if (dart.library.io) 'package:yala_flood_app/services/disk_cache_io.dart' as disk;
import 'package:yala_flood_app/services/sha256_util.dart';

/// Result of verifying raw SHA-256 and decoding snapshot JSON in a background isolate.
class _DecodedSnapshotResult {
  const _DecodedSnapshotResult({
    required this.rawText,
    required this.decoded,
    required this.rawSha256Matched,
  });

  final String rawText;
  final Map<String, dynamic>? decoded;
  final bool rawSha256Matched;
}

/// Top-level isolate worker (CDN v2): requires non-empty raw-byte SHA-256,
/// verifies it against `bytes`, and decodes UTF-8 JSON.
_DecodedSnapshotResult _verifyAndDecodeSnapshotBytes(
  ({Uint8List bytes, String expectedRawSha256}) args,
) {
  if (args.expectedRawSha256.isEmpty) {
    return const _DecodedSnapshotResult(
      rawText: '',
      decoded: null,
      rawSha256Matched: false,
    );
  }
  final actual = sha256Hex(args.bytes);
  if (actual != args.expectedRawSha256.toLowerCase()) {
    return const _DecodedSnapshotResult(
      rawText: '',
      decoded: null,
      rawSha256Matched: false,
    );
  }
  final text = utf8.decode(args.bytes);
  final decoded = jsonDecode(text);
  return _DecodedSnapshotResult(
    rawText: text,
    decoded: decoded is Map<String, dynamic> ? decoded : null,
    rawSha256Matched: true,
  );
}

/// Top-level isolate worker: verifies cached snapshot text against optional raw SHA-256
/// and always decodes JSON so anti-rollback can inspect `generated_at` even on hash mismatch.
_DecodedSnapshotResult _verifyAndDecodeCachedText(
  ({String rawText, String expectedRawSha256}) args,
) {
  var rawSha256Matched = true;
  if (args.expectedRawSha256.isNotEmpty) {
    final actual = sha256Hex(Uint8List.fromList(utf8.encode(args.rawText)));
    rawSha256Matched = actual == args.expectedRawSha256.toLowerCase();
  }
  final decoded = jsonDecode(args.rawText);
  return _DecodedSnapshotResult(
    rawText: args.rawText,
    decoded: decoded is Map<String, dynamic> ? decoded : null,
    rawSha256Matched: rawSha256Matched,
  );
}

/// Top-level isolate worker: decodes yala_amphoes.geojson ONCE and extracts both
/// the 8 amphoe boundaries and the Provincial Hall coordinate.
({List<AmphoeBoundary> boundaries, ProvinceOffice? provinceOffice})
    _parseAmphoesAndOfficeTopLevel(String rawJson) {
  return SnapshotService.parseAmphoesAndOffice(rawJson);
}

/// Phase 2+ Cloud Bridge (CDN-First + Disk Cache + Isolate Parsing):
/// - โหลด Snapshot รวม 5 ฐานข้อมูล (รวมสถานี 14 แห่ง + ศูนย์พักพิง OTA) จาก Supabase CDN พร้อมตรวจ manifest.json SHA-256 แบบ Fail-Closed
/// - เก็บแคชลงไฟล์ดิสก์แทน SharedPreferences/NSUserDefaults เพื่อลดแรมตอนเปิดแอป (รองรับ Web & fallback สำหรับ unit tests)
/// - Parse ไฟล์ GeoJSON/DEM ขนาดใหญ่บน Background Isolate (`compute`) ลดอาการกระตุกบน Main Thread
class SnapshotService {
  SnapshotService({
    http.Client? client,
    SharedPreferences? preferences,
    String? cdnBaseUrlOverride,
    Object? diskCacheFile,
    bool useDiskCache = true,
  })  : _client = client ?? http.Client(),
        // ignore: prefer_initializing_formals
        _preferences = preferences,
        // ignore: prefer_initializing_formals
        _cdnBaseUrlOverride = cdnBaseUrlOverride,
        // ignore: prefer_initializing_formals
        _diskCacheFile = diskCacheFile,
        // ignore: prefer_initializing_formals
        _useDiskCache = useDiskCache;

  static const String _defaultCacheFileName = 'yala_flood_snapshot_v2.json';

  final http.Client _client;
  final SharedPreferences? _preferences;
  final String? _cdnBaseUrlOverride;
  final Object? _diskCacheFile;
  final bool _useDiskCache;

  /// Runs heavy parsing/hashing on a background isolate in production (`compute`),
  /// while running directly under `FLUTTER_TEST` so fake-async `testWidgets` never deadlocks.
  static Future<R> _runCompute<Q, R>(ComputeCallback<Q, R> callback, Q message) {
    if (kIsWeb || disk.isFlutterTestEnv) {
      return Future<R>.value(callback(message));
    }
    return compute(callback, message);
  }

  bool get hasCdnConfigured {
    final latestUri = Uri.tryParse(_latestUrl);
    final manifestUri = Uri.tryParse(_manifestUrl);
    return latestUri != null &&
        manifestUri != null &&
        latestUri.scheme == 'https' &&
        manifestUri.scheme == 'https';
  }

  Future<String?> _readCachedRaw() async {
    if (_useDiskCache && !kIsWeb) {
      final fromDisk = await disk.readSnapshotFile(
        _diskCacheFile,
        _defaultCacheFileName,
      );
      if (fromDisk != null && fromDisk.isNotEmpty) return fromDisk;
    }
    return _preferences?.getString(AppConfig.cacheSnapshotKey);
  }

  Future<void> _writeCachedRaw(String snapText) async {
    var wroteDisk = false;
    if (_useDiskCache && !kIsWeb) {
      wroteDisk = await disk.writeSnapshotFile(
        _diskCacheFile,
        _defaultCacheFileName,
        snapText,
      );
      if (wroteDisk) {
        // Free legacy NSUserDefaults bloat once safely written to disk
        await _preferences?.remove(AppConfig.cacheSnapshotKey);
      }
    }
    if (!wroteDisk) {
      await _preferences?.setString(AppConfig.cacheSnapshotKey, snapText);
    }
  }

  String get _normalizedBaseUrl {
    final base = (_cdnBaseUrlOverride ?? AppConfig.snapshotCdnBaseUrl).trim();
    return base.replaceAll(RegExp(r'/+$'), '');
  }

  String get _latestUrl {
    final base = _normalizedBaseUrl;
    return base.isEmpty ? '' : '$base/latest.json';
  }

  String get _manifestUrl {
    final base = _normalizedBaseUrl;
    return base.isEmpty ? '' : '$base/manifest.json';
  }

  static final RegExp _safeSnapshotPathRe = RegExp(
    r'^history/snapshot-\d{8}-\d{6}-[a-f0-9]{8,64}\.json$',
  );

  /// ตรวจความสมบูรณ์ของ Snapshot แบบ Fail-Closed:
  /// - schema_version ต้องเป็นตัวเลขรุ่นที่รองรับ (2) เสมอ (ปฏิเสธเมื่อหายหรือผิดชนิด)
  /// - ต้องเป็น จ.ยะลา (province_code = 95) ครบทั้ง 8 อำเภอ
  /// - หากมีรายการสถานี พิกัดต้องเป็นตัวเลขและอยู่ในขอบเขต จ.ยะลา (lat 5.5–7.2, lon 100.5–101.9)
  /// - content_hash ต้องตรงกับ manifest.json
  static bool isValidYalaSnapshot(
    Map<String, dynamic> latest, {
    String? expectedManifestHash,
  }) {
    final schemaVersion = latest['schema_version'];
    if (schemaVersion is! num || schemaVersion.toInt() != 2) {
      return false;
    }
    final prov = latest['province'];
    if (prov is! Map || prov['code']?.toString() != AppConfig.provinceCode) {
      return false;
    }
    final amphoes = latest['amphoes'];
    if (amphoes is! List || amphoes.length != 8) {
      return false;
    }
    final stations = latest['stations'];
    if (stations is List) {
      for (final item in stations) {
        if (item is! Map) continue;
        final rawLat = item['lat'];
        final rawLon = item['lon'];
        if (rawLat != null) {
          if (rawLat is! num) return false;
          final lat = rawLat.toDouble();
          if (lat.isNaN || lat < 5.5 || lat > 7.2) return false;
        }
        if (rawLon != null) {
          if (rawLon is! num) return false;
          final lon = rawLon.toDouble();
          if (lon.isNaN || lon < 100.5 || lon > 101.9) return false;
        }
      }
    }
    final snapHash = latest['content_hash']?.toString() ?? '';
    if (expectedManifestHash != null &&
        (expectedManifestHash.isEmpty || snapHash != expectedManifestHash)) {
      return false;
    }
    return true;
  }

  /// โหลดเฉพาะ Snapshot ในเครื่อง (Disk Cache / Legacy Prefs / Bundled Asset) ทันทีโดยไม่รอเน็ต
  Future<FloodSnapshot?> loadCachedOrBundledSnapshot() async {
    final cachedRaw = await _readCachedRaw();
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedRaw);
        if (decoded is Map<String, dynamic> && isValidYalaSnapshot(decoded)) {
          return FloodSnapshot.fromJson(
            decoded,
            sourceLabel: 'Cached 5-Source Snapshot',
          );
        }
      } catch (_) {
        // fail-closed: ignore corrupted cache and fallback to bundled asset
      }
    }

    try {
      final raw = await rootBundle.loadString(AppConfig.bundledSnapshotAsset);
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && isValidYalaSnapshot(decoded)) {
        return FloodSnapshot.fromJson(
          decoded,
          sourceLabel: 'Bundled 5-Source Snapshot',
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// ดึงเฉพาะ Snapshot ล่าสุดจาก Supabase CDN แบบ Fail-Closed:
  /// 1) ดึง manifest.json ก่อนเพื่ออ่าน pointer ไฟล์ immutable (`snapshot_path`) + `snapshot_sha256`
  /// 2) ดึงไฟล์ snapshot ตาม pointer (fallback ไป `latest.json` เฉพาะเมื่อไม่มี pointer หรือ 404)
  /// 3) ตรวจ SHA-256 ของเนื้อหาดิบ (`bodyBytes`) + `content_hash` + `province_code=95` + แปลงโมเดล + กันย้อนเวลาแคช ก่อนเขียนแคช
  Future<FloodSnapshot?> fetchRemoteSnapshot() async {
    final base = _normalizedBaseUrl;
    final latestUrl = _latestUrl;
    final manifestUrl = _manifestUrl;
    if (base.isEmpty || latestUrl.isEmpty || manifestUrl.isEmpty) return null;
    final manifestUri = Uri.tryParse(manifestUrl);
    final latestUri = Uri.tryParse(latestUrl);
    if (manifestUri == null ||
        latestUri == null ||
        manifestUri.scheme != 'https' ||
        latestUri.scheme != 'https') {
      return null;
    }
    try {
      const headers = {'accept': 'application/json'};
      final manResp = await _client
          .get(manifestUri, headers: headers)
          .timeout(AppConfig.networkTimeout);
      if (manResp.statusCode != 200) return null;

      final manText = utf8.decode(manResp.bodyBytes);
      final manDecoded = jsonDecode(manText);
      if (manDecoded is! Map<String, dynamic>) return null;

      final manSchema = manDecoded['schema_version'];
      if (manSchema is! num || manSchema.toInt() != 2) {
        return null;
      }
      final expectedHash = manDecoded['content_hash']?.toString() ?? '';
      final expectedRawSha256 = manDecoded['snapshot_sha256']?.toString().trim() ?? '';
      // CDN v2 contract: raw-byte SHA-256 is mandatory (separate from offline bundled/cached fallback)
      if (expectedRawSha256.isEmpty) {
        return null;
      }

      // Short-circuit: if local valid cached snapshot already matches manifest hash
      // (and raw SHA-256 when provided), skip downloading ~329 KB snapshot JSON.
      // Offloaded to background isolate via `_runCompute` to keep UI thread jank-free.
      final cachedRaw = await _readCachedRaw();
      Map<String, dynamic>? validCachedDecoded;
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        try {
          final cachedResult = await _runCompute(
            _verifyAndDecodeCachedText,
            (
              rawText: cachedRaw,
              expectedRawSha256: expectedRawSha256,
            ),
          );
          final decoded = cachedResult.decoded;
          if (decoded != null && isValidYalaSnapshot(decoded)) {
            validCachedDecoded = decoded;
            if (expectedHash.isNotEmpty &&
                cachedResult.rawSha256Matched &&
                isValidYalaSnapshot(
                  decoded,
                  expectedManifestHash: expectedHash,
                )) {
              final cachedParsed = FloodSnapshot.fromJson(
                decoded,
                sourceLabel: 'Supabase CDN (5 Sources)',
              );
              if (cachedParsed.amphoes.length == 8 &&
                  cachedParsed.generatedAt != null) {
                return cachedParsed;
              }
            }
          }
        } catch (_) {
          // Ignore corrupted old cache and continue to remote download
        }
      }

      // Resolve immutable snapshot pointer from manifest.json when valid
      String? pointerPath = manDecoded['snapshot_path']?.toString().trim();
      if ((pointerPath == null || pointerPath.isEmpty) &&
          manDecoded['snapshot'] is String) {
        final snapName = (manDecoded['snapshot'] as String).trim();
        if (snapName.isNotEmpty) {
          pointerPath = 'history/$snapName';
        }
      }

      http.Response? snapResp;
      if (pointerPath != null && _safeSnapshotPathRe.hasMatch(pointerPath)) {
        final pointerUri = Uri.tryParse('$base/$pointerPath');
        if (pointerUri != null && pointerUri.scheme == 'https') {
          final resp = await _client
              .get(pointerUri, headers: headers)
              .timeout(AppConfig.networkTimeout);
          if (resp.statusCode == 200) {
            snapResp = resp;
          }
        }
      }
      snapResp ??= await _client
          .get(latestUri, headers: headers)
          .timeout(AppConfig.networkTimeout);
      if (snapResp.statusCode != 200) return null;

      // Offload raw-byte SHA-256 verification + UTF-8 decode + JSON parse to background isolate
      final decodedResult = await _runCompute(
        _verifyAndDecodeSnapshotBytes,
        (
          bytes: snapResp.bodyBytes,
          expectedRawSha256: expectedRawSha256,
        ),
      );
      if (!decodedResult.rawSha256Matched) return null;
      final snapDecoded = decodedResult.decoded;
      if (snapDecoded == null) return null;
      final snapText = decodedResult.rawText;

      if (!isValidYalaSnapshot(
        snapDecoded,
        expectedManifestHash: expectedHash,
      )) {
        return null;
      }

      // Deserialize into typed model & validate completeness BEFORE writing to cache
      final parsed = FloodSnapshot.fromJson(
        snapDecoded,
        sourceLabel: 'Supabase CDN (5 Sources)',
      );
      if (parsed.amphoes.length != 8 || parsed.generatedAt == null) return null;

      // Anti-rollback guard: never overwrite a strictly newer valid cached snapshot with an older one
      if (validCachedDecoded != null) {
        try {
          final cachedParsed = FloodSnapshot.fromJson(
            validCachedDecoded,
            sourceLabel: 'Cached 5-Source Snapshot',
          );
          if (cachedParsed.generatedAt != null &&
              parsed.generatedAt!.isBefore(cachedParsed.generatedAt!)) {
            return null;
          }
        } catch (_) {
          // Ignore corrupted old cache
        }
      }

      await _writeCachedRaw(snapText);
      return parsed;
    } catch (_) {
      // Fail-closed: do not overwrite valid cached/bundled snapshot with corrupt CDN payload
    }
    return null;
  }

  Future<FloodSnapshot?> loadSnapshot() async {
    // 1. พยายามดึงจาก Supabase CDN ก่อนแบบ Fail-Closed
    final remote = await fetchRemoteSnapshot();
    if (remote != null) return remote;

    // 2. Fallback ไปยัง Snapshot ที่แคชไว้ในเครื่องหรือ Bundled Asset (Offline Resilience)
    return loadCachedOrBundledSnapshot();
  }

  Future<void> clearSnapshotCache() async {
    if (_useDiskCache && !kIsWeb) {
      await disk.deleteSnapshotFile(_diskCacheFile, _defaultCacheFileName);
    }
    await _preferences?.remove(AppConfig.cacheSnapshotKey);
  }

  void close() {
    _client.close();
  }

  /// โหลดขอบเขต 8 อำเภอ + พิกัดศาลากลางจังหวัดยะลาจากการอ่าน yala_amphoes.geojson เพียงครั้งเดียว
  Future<({List<AmphoeBoundary> boundaries, ProvinceOffice? provinceOffice})>
      loadYalaAmphoesAndOffice() async {
    try {
      final raw = await rootBundle.loadString(AppConfig.bundledGeoJsonAsset);
      return await _runCompute(_parseAmphoesAndOfficeTopLevel, raw);
    } on Exception {
      return (boundaries: const <AmphoeBoundary>[], provinceOffice: null);
    }
  }

  /// โหลดขอบเขต GeoJSON จริงของทั้ง 8 อำเภอ จ.ยะลา (parse บน Background Isolate ลด Main-Thread jank)
  Future<List<AmphoeBoundary>> loadYalaBoundaries() async {
    try {
      final raw = await rootBundle.loadString(AppConfig.bundledGeoJsonAsset);
      return await _runCompute(parseGeoJsonBoundaries, raw);
    } on Exception {
      return const <AmphoeBoundary>[];
    }
  }

  /// โหลดพิกัดศาลากลางจังหวัดยะลาจาก yala_amphoes.geojson
  Future<ProvinceOffice?> loadProvinceOffice() async {
    try {
      final raw = await rootBundle.loadString(AppConfig.bundledGeoJsonAsset);
      return parseProvinceOffice(raw);
    } on Exception {
      return null;
    }
  }

  /// โหลดขอบเขต GeoJSON จริงของทั้ง 58 ตำบล จ.ยะลา พร้อมความสูงภูมิประเทศ (MSL)
  Future<List<SubdistrictBoundary>> loadYalaSubdistricts() async {
    try {
      final raw = await rootBundle.loadString(AppConfig.bundledSubdistrictsAsset);
      return await _runCompute(parseGeoJsonSubdistricts, raw);
    } on Exception {
      return const <SubdistrictBoundary>[];
    }
  }

  /// โหลดข้อมูล 449 หมู่บ้านจริง จ.ยะลา (DOPA + Open-Meteo Copernicus DEM MSL)
  Future<List<VillagePoint>> loadYalaVillages() async {
    try {
      final raw = await rootBundle.loadString(AppConfig.bundledVillagesAsset);
      return await _runCompute(parseVillagesJson, raw);
    } on Exception {
      return const <VillagePoint>[];
    }
  }

  /// โหลดแถบความสูงภูมิประเทศจริง Copernicus DEM สำหรับไล่ระดับสีบนแผนที่
  Future<List<ElevationBandZone>> loadElevationZones() async {
    try {
      final raw = await rootBundle.loadString(AppConfig.bundledElevationZonesAsset);
      return await _runCompute(parseElevationZones, raw);
    } on Exception {
      return const <ElevationBandZone>[];
    }
  }

  /// โหลดขอบเขตโซนหมู่บ้านแบบเว้าโค้งภายในขอบเขตตำบลจริง
  Future<List<VillageZoneBoundary>> loadVillageZones() async {
    try {
      final raw = await rootBundle.loadString(AppConfig.bundledVillageZonesAsset);
      return await _runCompute(parseVillageZones, raw);
    } on Exception {
      return const <VillageZoneBoundary>[];
    }
  }

  /// โหลดตาราง DEM ออฟไลน์สำหรับคำนวณ ม.รทก. ณ จุด GPS หรือหมุดผู้ใช้
  Future<DemElevationGrid?> loadDemGrid() async {
    try {
      final raw = await rootBundle.loadString(AppConfig.bundledDemGridAsset);
      return await _runCompute(parseDemGrid, raw);
    } on Exception {
      return null;
    }
  }

  static List<ElevationBandZone> parseElevationZones(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return const <ElevationBandZone>[];
    final features = decoded['features'];
    if (features is! List) return const <ElevationBandZone>[];

    final out = <ElevationBandZone>[];
    for (final f in features) {
      if (f is! Map) continue;
      final props = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
      final geom = (f['geometry'] as Map?)?.cast<String, dynamic>() ?? const {};
      final coords = geom['coordinates'];
      if (geom['type'] != 'Polygon' || coords is! List || coords.isEmpty) continue;
      final ring = _parseRing(coords.first);
      if (ring.length < 3) continue;
      final amphoeTh = props['amphoe_th']?.toString() ?? '';
      if (amphoeTh.isEmpty) continue;
      out.add(
        ElevationBandZone(
          amphoeTh: amphoeTh,
          band: props['band']?.toString() ?? '',
          elevMin: (props['elev_min'] as num?)?.toDouble() ?? 0.0,
          elevMax: (props['elev_max'] as num?)?.toDouble() ?? 0.0,
          elevMid: (props['elev_mid'] as num?)?.toDouble() ?? 0.0,
          ring: ring,
          exposureZone: (props['exposure_zone']?.toString() ?? 'C').toUpperCase(),
        ),
      );
    }
    return out;
  }

  static List<VillageZoneBoundary> parseVillageZones(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return const <VillageZoneBoundary>[];
    final features = decoded['features'];
    if (features is! List) return const <VillageZoneBoundary>[];

    final out = <VillageZoneBoundary>[];
    for (final f in features) {
      if (f is! Map) continue;
      final props = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
      final geom = (f['geometry'] as Map?)?.cast<String, dynamic>() ?? const {};
      final coords = geom['coordinates'];
      final gType = geom['type']?.toString() ?? '';
      final rings = <List<LatLng>>[];
      if (gType == 'Polygon' && coords is List && coords.isNotEmpty) {
        final r = _parseRing(coords.first);
        if (r.length >= 3) rings.add(r);
      } else if (gType == 'MultiPolygon' && coords is List) {
        for (final poly in coords) {
          if (poly is List && poly.isNotEmpty) {
            final r = _parseRing(poly.first);
            if (r.length >= 3) rings.add(r);
          }
        }
      }
      if (rings.isEmpty) continue;
      out.add(
        VillageZoneBoundary(
          code: props['code']?.toString() ?? '',
          moo: (props['moo'] as num?)?.toInt() ?? 0,
          nameTh: props['name_th']?.toString() ?? '',
          nameEn: props['name_en']?.toString() ?? '',
          amphoeTh: props['amphoe_th']?.toString() ?? '',
          tumbonTh: props['tumbon_th']?.toString() ?? '',
          rings: rings,
          elevationMsl: (props['elevation_msl'] as num?)?.toDouble(),
          exposureZone: (props['exposure_zone']?.toString() ?? 'A').toUpperCase(),
          relHeightM: (props['rel_height_m'] as num?)?.toDouble(),
        ),
      );
    }
    return out;
  }

  static DemElevationGrid? parseDemGrid(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return null;
    final latMin = (decoded['lat_min'] as num?)?.toDouble();
    final lonMin = (decoded['lon_min'] as num?)?.toDouble();
    final step = (decoded['step'] as num?)?.toDouble();
    final rows = (decoded['rows'] as num?)?.toInt();
    final cols = (decoded['cols'] as num?)?.toInt();
    final rawVals = decoded['values'];
    if (latMin == null ||
        lonMin == null ||
        step == null ||
        rows == null ||
        cols == null ||
        rawVals is! List) {
      return null;
    }
    final grid = <List<int?>>[];
    for (final row in rawVals) {
      if (row is! List) return null;
      grid.add(row.map((e) => (e as num?)?.round()).toList());
    }
    return DemElevationGrid(
      latMin: latMin,
      lonMin: lonMin,
      step: step,
      rows: rows,
      cols: cols,
      values: grid,
    );
  }

  /// ตรวจว่าจุด (lat, lng) อยู่ในรูปหลายเหลี่ยม (Ray Casting)
  static bool pointInRing(LatLng pt, List<LatLng> ring) {
    var inside = false;
    final n = ring.length;
    if (n < 3) return false;
    var j = n - 1;
    for (var i = 0; i < n; i++) {
      final xi = ring[i].longitude;
      final yi = ring[i].latitude;
      final xj = ring[j].longitude;
      final yj = ring[j].latitude;
      final intersect = ((yi > pt.latitude) != (yj > pt.latitude)) &&
          (pt.longitude < (xj - xi) * (pt.latitude - yi) / (yj - yi + 1e-15) + xi);
      if (intersect) inside = !inside;
      j = i;
    }
    return inside;
  }

  static bool pointInRings(LatLng pt, List<List<LatLng>> rings) {
    for (final ring in rings) {
      if (pointInRing(pt, ring)) return true;
    }
    return false;
  }

  static List<SubdistrictBoundary> parseGeoJsonSubdistricts(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return const <SubdistrictBoundary>[];
    final features = decoded['features'];
    if (features is! List) return const <SubdistrictBoundary>[];

    final out = <SubdistrictBoundary>[];
    for (final f in features) {
      if (f is! Map) continue;
      final props = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
      final geom = (f['geometry'] as Map?)?.cast<String, dynamic>() ?? const {};
      final amphoeTh = props['amphoe_th']?.toString() ?? '';
      final tumbonTh = props['tumbon_th']?.toString() ?? '';
      final tumbonEn = props['tumbon_en']?.toString() ?? '';
      final tumbonCode = props['tumbon_code']?.toString() ?? '';
      final type = geom['type']?.toString() ?? '';
      final coords = geom['coordinates'];
      final rings = <List<LatLng>>[];

      if (type == 'Polygon' && coords is List && coords.isNotEmpty) {
        final ring = _parseRing(coords.first);
        if (ring.isNotEmpty) rings.add(ring);
      } else if (type == 'MultiPolygon' && coords is List) {
        for (final poly in coords) {
          if (poly is List && poly.isNotEmpty) {
            final ring = _parseRing(poly.first);
            if (ring.isNotEmpty) rings.add(ring);
          }
        }
      }
      if (amphoeTh.isEmpty || tumbonTh.isEmpty || rings.isEmpty) continue;
      final lat = (props['lat'] as num?)?.toDouble();
      final lon = (props['lon'] as num?)?.toDouble();
      final centroid = (lat != null && lon != null)
          ? LatLng(lat, lon)
          : _computeCentroid(rings.first);
      out.add(
        SubdistrictBoundary(
          amphoeTh: amphoeTh,
          tumbonTh: tumbonTh,
          tumbonEn: tumbonEn,
          tumbonCode: tumbonCode,
          rings: rings,
          centroid: centroid,
          elevationMsl: (props['elevation_msl'] as num?)?.toDouble(),
          minElevationMsl: (props['min_elevation_msl'] as num?)?.toDouble(),
          maxElevationMsl: (props['max_elevation_msl'] as num?)?.toDouble(),
          villageCount: (props['village_count'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    return out;
  }

  static List<VillagePoint> parseVillagesJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return const <VillagePoint>[];
    final items = decoded['villages'];
    if (items is! List) return const <VillagePoint>[];
    return items
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => VillagePoint.fromJson(e.cast<String, dynamic>()))
        .where((v) => v.nameTh.isNotEmpty && v.amphoeTh.isNotEmpty)
        .toList();
  }

  static ({List<AmphoeBoundary> boundaries, ProvinceOffice? provinceOffice})
      parseAmphoesAndOffice(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      return (boundaries: const <AmphoeBoundary>[], provinceOffice: null);
    }
    return (
      boundaries: _parseBoundariesFromDecoded(decoded),
      provinceOffice: _parseProvinceOfficeFromDecoded(decoded),
    );
  }

  static List<AmphoeBoundary> parseGeoJsonBoundaries(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return const <AmphoeBoundary>[];
    return _parseBoundariesFromDecoded(decoded);
  }

  static List<AmphoeBoundary> _parseBoundariesFromDecoded(
    Map<String, dynamic> decoded,
  ) {
    final features = decoded['features'];
    if (features is! List) return const <AmphoeBoundary>[];

    final boundaries = <AmphoeBoundary>[];
    for (final f in features) {
      if (f is! Map) continue;
      final props = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
      final geom = (f['geometry'] as Map?)?.cast<String, dynamic>() ?? const {};
      final amphoeTh = props['amphoe_th']?.toString() ?? '';
      final amphoeEn = props['amphoe_en']?.toString() ?? '';
      final type = geom['type']?.toString() ?? '';
      final coords = geom['coordinates'];
      final rings = <List<LatLng>>[];

      if (type == 'Polygon' && coords is List && coords.isNotEmpty) {
        final ring = _parseRing(coords.first);
        if (ring.isNotEmpty) rings.add(ring);
      } else if (type == 'MultiPolygon' && coords is List) {
        for (final poly in coords) {
          if (poly is List && poly.isNotEmpty) {
            final ring = _parseRing(poly.first);
            if (ring.isNotEmpty) rings.add(ring);
          }
        }
      }
      if (amphoeTh.isEmpty || rings.isEmpty) continue;
      final centroid = _computeCentroid(rings.first);
      final officeLat = (props['office_lat'] as num?)?.toDouble();
      final officeLon = (props['office_lon'] as num?)?.toDouble();
      final officePoint = (officeLat != null && officeLon != null)
          ? LatLng(officeLat, officeLon)
          : null;
      final officeNameTh = props['office_name_th']?.toString();
      boundaries.add(
        AmphoeBoundary(
          amphoeTh: amphoeTh,
          amphoeEn: amphoeEn,
          rings: rings,
          centroid: centroid,
          officePoint: officePoint,
          officeNameTh: officeNameTh,
        ),
      );
    }
    return boundaries;
  }

  static ProvinceOffice? parseProvinceOffice(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return null;
    return _parseProvinceOfficeFromDecoded(decoded);
  }

  static ProvinceOffice? _parseProvinceOfficeFromDecoded(
    Map<String, dynamic> decoded,
  ) {
    final po = decoded['province_office'];
    if (po is! Map) return null;
    final lat = (po['lat'] as num?)?.toDouble();
    final lon = (po['lon'] as num?)?.toDouble();
    if (lat == null || lon == null) return null;
    return ProvinceOffice(
      nameTh: po['name_th']?.toString() ?? 'ศาลากลางจังหวัดยะลา',
      lat: lat,
      lon: lon,
    );
  }

  static List<LatLng> _parseRing(dynamic rawRing) {
    if (rawRing is! List) return const <LatLng>[];
    final out = <LatLng>[];
    for (final pt in rawRing) {
      if (pt is List && pt.length >= 2) {
        final lon = (pt[0] as num?)?.toDouble();
        final lat = (pt[1] as num?)?.toDouble();
        if (lat != null && lon != null) {
          out.add(LatLng(lat, lon));
        }
      }
    }
    return out;
  }

  static LatLng _computeCentroid(List<LatLng> pts) {
    var sumLat = 0.0;
    var sumLng = 0.0;
    for (final p in pts) {
      sumLat += p.latitude;
      sumLng += p.longitude;
    }
    return LatLng(sumLat / pts.length, sumLng / pts.length);
  }
}
