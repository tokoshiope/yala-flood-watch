import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

import 'package:yala_flood_app/config/app_config.dart';
import 'package:yala_flood_app/services/disk_cache_stub.dart'
    if (dart.library.io) 'package:yala_flood_app/services/disk_cache_io.dart' as disk;

/// 1x1 transparent PNG used ONLY inside Flutter widget tests when no mock HTTP
/// server is mounted. Never returned in production so Flutter's ImageCache never
/// permanently caches a blank tile on transient network errors (LL-019).
final Uint8List _kTransparentTilePng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Exception thrown when a map tile cannot be loaded from disk or any remote URL.
/// Throwing allows `flutter_map`'s `evictErrorTileStrategy` to evict the failed
/// entry from Flutter's `ImageCache` and retry when connectivity recovers.
class TileLoadException implements Exception {
  const TileLoadException(
    this.message, {
    this.attemptedUrls = const <String>[],
  });

  final String message;
  final List<String> attemptedUrls;

  @override
  String toString() =>
      'TileLoadException: $message (${attemptedUrls.join(", ")})';
}

/// Verifies PNG, JPEG, or WebP magic bytes so captive-portal HTML 200 responses are never cached/decoded.
bool isValidTileImageBytes(Uint8List data) {
  if (data.length < 16) return false;
  // PNG: 89 50 4E 47
  if (data[0] == 0x89 && data[1] == 0x50 && data[2] == 0x4E && data[3] == 0x47) {
    return true;
  }
  // JPEG: FF D8 FF
  if (data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF) {
    return true;
  }
  // WebP: RIFF....WEBP
  if (data[0] == 0x52 &&
      data[1] == 0x49 &&
      data[2] == 0x46 &&
      data[3] == 0x46 &&
      data[8] == 0x57 &&
      data[9] == 0x45 &&
      data[10] == 0x42 &&
      data[11] == 0x50) {
    return true;
  }
  return false;
}

/// Cross-platform Disk-caching TileProvider for OpenStreetMap tiles (iOS/macOS/Android disk cache + Web HTTPS).
/// - Uses `yala_map_tiles_v2` and automatically purges legacy `yala_map_tiles_v1` (which could contain
///   CARTO "API KEY REQUIRED" watermark PNGs from earlier builds — LL-020)
/// - Always sends compliant `User-Agent` header (`YalaFloodAlert/1.0 (net.yala.floodapp)`)
/// - Optional fallback URL template support
/// - Validates image magic bytes + atomic write (.tmp -> rename with flush: true)
/// - Throws [TileLoadException] on total failure so `flutter_map` evicts failed tiles from RAM `ImageCache`
/// - Async throttled eviction (every 25 writes; zero synchronous listSync() on main thread)
class CachingTileProvider extends TileProvider {
  static const String defaultCacheSubdir = 'yala_map_tiles_v2';
  static const String legacyCacheSubdir = 'yala_map_tiles_v1';
  static bool _legacyCachePurgeTriggered = false;

  CachingTileProvider({
    this.cacheSubdir = defaultCacheSubdir,
    this.maxCachedTiles = 500,
    this.fallbackUrlTemplate,
    this.userAgent = AppConfig.tileUserAgent,
    this.allowTestTransparentFallback = true,
    this.enableDiskCacheInTest = false,
    this.defaultRateLimitBackoff = const Duration(seconds: 60),
    this.maxRateLimitBackoff = const Duration(seconds: 300),
    DateTime Function()? clock,
    http.Client? client,
    Map<String, String>? headers,
  })  : _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now,
        super(
          headers: <String, String>{
            'User-Agent': userAgent,
            ...?headers,
          },
        ) {
    if (!kIsWeb &&
        !disk.isFlutterTestEnv &&
        cacheSubdir == defaultCacheSubdir &&
        !_legacyCachePurgeTriggered) {
      _legacyCachePurgeTriggered = true;
      unawaited(disk.clearTileCacheDir(legacyCacheSubdir));
    }
  }

  final String cacheSubdir;
  final int maxCachedTiles;
  final String? fallbackUrlTemplate;
  final String userAgent;
  final Duration defaultRateLimitBackoff;
  final Duration maxRateLimitBackoff;

  /// Only applies when `FLUTTER_TEST` is set in environment (widget tests).
  /// In production (`!isFlutterTestEnv`), failed tiles ALWAYS throw [TileLoadException].
  @visibleForTesting
  final bool allowTestTransparentFallback;

  @visibleForTesting
  final bool enableDiskCacheInTest;

  final http.Client _client;
  final DateTime Function() _clock;
  int _writesSinceEvict = 0;
  bool _evicting = false;
  DateTime? _rateLimitedUntil;

  /// True while polite HTTP 429/503 backoff is active (prevents hammering OSM servers).
  bool get isRateLimited =>
      _rateLimitedUntil != null && _clock().isBefore(_rateLimitedUntil!);

  DateTime? get rateLimitedUntil => _rateLimitedUntil;

  @visibleForTesting
  void resetRateLimitBackoff() {
    _rateLimitedUntil = null;
  }

  void _recordRateLimit(http.Response resp) {
    var backoff = defaultRateLimitBackoff;
    final retryAfterRaw = resp.headers['retry-after']?.trim();
    if (retryAfterRaw != null && retryAfterRaw.isNotEmpty) {
      final seconds = int.tryParse(retryAfterRaw);
      if (seconds != null && seconds > 0) {
        final clamped = seconds.clamp(10, maxRateLimitBackoff.inSeconds);
        backoff = Duration(seconds: clamped);
      }
    }
    final until = _clock().add(backoff);
    if (_rateLimitedUntil == null || until.isAfter(_rateLimitedUntil!)) {
      _rateLimitedUntil = until;
    }
  }

  String? _buildFallbackUrl(TileCoordinates coordinates, TileLayer options) {
    final tpl = fallbackUrlTemplate;
    if (tpl == null || tpl.isEmpty) return null;
    var url = tpl
        .replaceAll('{z}', coordinates.z.toString())
        .replaceAll('{x}', coordinates.x.toString())
        .replaceAll('{y}', coordinates.y.toString());
    if (url.contains('{s}') && options.subdomains.isNotEmpty) {
      final sub = options.subdomains[
          (coordinates.x + coordinates.y).abs() % options.subdomains.length];
      url = url.replaceAll('{s}', sub);
    }
    return url;
  }

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final primaryUrl = getTileUrl(coordinates, options);
    final candidateUrls = <String>[primaryUrl];
    final fallbackUrl = _buildFallbackUrl(coordinates, options);
    if (fallbackUrl != null && fallbackUrl != primaryUrl) {
      candidateUrls.add(fallbackUrl);
    }
    final cacheKey = 'osm_${coordinates.z}_${coordinates.x}_${coordinates.y}.png';
    final effectiveHeaders = <String, String>{
      'User-Agent': userAgent,
      ...headers,
    };
    return _DiskCachedTileImage(
      urls: candidateUrls,
      cacheSubdir: cacheSubdir,
      cacheFilename: cacheKey,
      client: _client,
      headers: effectiveHeaders,
      onTileWritten: _maybeEvictAsync,
      isRateLimited: () => isRateLimited,
      onRateLimited: _recordRateLimit,
      allowTestTransparentFallback: allowTestTransparentFallback,
      enableDiskCacheInTest: enableDiskCacheInTest,
    );
  }

  void _maybeEvictAsync() {
    _writesSinceEvict++;
    if (_writesSinceEvict < 25 || _evicting || kIsWeb) return;
    _writesSinceEvict = 0;
    _evicting = true;
    unawaited(
      disk
          .evictTileCacheOverflow(
            cacheSubdir,
            maxCachedTiles,
            allowInTest: enableDiskCacheInTest,
          )
          .whenComplete(() {
        _evicting = false;
      }),
    );
  }

  /// Clear cached map tiles on disk (called by Settings → Clear Cache / PDPA wipe).
  /// Also removes legacy `yala_map_tiles_v1` directory when clearing default cache.
  static Future<void> clearDiskCache({
    String cacheSubdir = defaultCacheSubdir,
  }) async {
    if (kIsWeb) return;
    await disk.clearTileCacheDir(cacheSubdir);
    if (cacheSubdir == defaultCacheSubdir) {
      await disk.clearTileCacheDir(legacyCacheSubdir);
    }
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}

class _DiskCachedTileImage extends ImageProvider<_DiskCachedTileImage> {
  const _DiskCachedTileImage({
    required this.urls,
    required this.cacheSubdir,
    required this.cacheFilename,
    required this.client,
    required this.headers,
    required this.onTileWritten,
    required this.isRateLimited,
    required this.onRateLimited,
    required this.allowTestTransparentFallback,
    required this.enableDiskCacheInTest,
  });

  final List<String> urls;
  final String cacheSubdir;
  final String cacheFilename;
  final http.Client client;
  final Map<String, String> headers;
  final VoidCallback onTileWritten;
  final bool Function() isRateLimited;
  final void Function(http.Response response) onRateLimited;
  final bool allowTestTransparentFallback;
  final bool enableDiskCacheInTest;

  String get primaryUrl => urls.first;

  @override
  Future<_DiskCachedTileImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_DiskCachedTileImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _DiskCachedTileImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(decode),
      scale: 1.0,
      debugLabel: primaryUrl,
    );
  }

  Future<ui.Codec> _decodeTestFallback(ImageDecoderCallback decode) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(_kTransparentTilePng);
    return decode(buffer);
  }

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    // 1. Try local disk cache first on native platforms (instant offline rendering)
    if (!kIsWeb) {
      final cached = await disk.readTileFile(
        cacheSubdir,
        cacheFilename,
        allowInTest: enableDiskCacheInTest,
      );
      if (cached != null) {
        if (isValidTileImageBytes(cached)) {
          try {
            final buffer = await ui.ImmutableBuffer.fromUint8List(cached);
            return await decode(buffer);
          } catch (_) {
            await disk.deleteTileFile(
              cacheSubdir,
              cacheFilename,
              allowInTest: enableDiskCacheInTest,
            );
          }
        } else {
          await disk.deleteTileFile(
            cacheSubdir,
            cacheFilename,
            allowInTest: enableDiskCacheInTest,
          );
        }
      }
    }

    // 2. Fetch over HTTPS from primary URL, then optional fallback URL(s)
    // Skip network calls while polite HTTP 429/503 backoff window is active.
    if (!isRateLimited()) {
      for (final candidateUrl in urls) {
        final uri = Uri.tryParse(candidateUrl);
        if (uri == null || uri.scheme != 'https') continue;
        try {
          final resp = await client
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 8));
          if (resp.statusCode == 429 || resp.statusCode == 503) {
            onRateLimited(resp);
            break;
          }
          if (resp.statusCode == 200 && isValidTileImageBytes(resp.bodyBytes)) {
            final bytes = resp.bodyBytes;
            final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
            final codec = await decode(buffer);
            if (!kIsWeb) {
              if (enableDiskCacheInTest) {
                final ok = await disk.writeTileFile(
                  cacheSubdir,
                  cacheFilename,
                  bytes,
                  allowInTest: true,
                );
                if (ok) onTileWritten();
              } else {
                unawaited(
                  disk.writeTileFile(cacheSubdir, cacheFilename, bytes).then((ok) {
                    if (ok) onTileWritten();
                  }),
                );
              }
            }
            return codec;
          }
        } catch (_) {
          // Non-200 / invalid bytes / timeout / decode error -> try next URL
        }
      }
    }

    // 3. All URLs failed: in widget tests with default provider, return 1x1 transparent PNG
    // so Flutter test HTTP 400 stubs do not fail unrelated screen layout tests.
    // In production (and in explicit unit tests), ALWAYS throw so ImageCache evicts the error.
    if (disk.isFlutterTestEnv && allowTestTransparentFallback) {
      return _decodeTestFallback(decode);
    }
    throw TileLoadException(
      'Failed to load map tile from all sources',
      attemptedUrls: urls,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is _DiskCachedTileImage &&
          other.primaryUrl == primaryUrl &&
          other.cacheFilename == cacheFilename);

  @override
  int get hashCode => Object.hash(primaryUrl, cacheFilename);
}
