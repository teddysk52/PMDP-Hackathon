import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

// ═══════════════════════════════════════════════════════════════
//  Caching Tile Provider – offline map tiles for Plzeň
//
//  Downloads tiles to disk on first load. When offline, serves
//  from cache. Falls back to transparent pixel (dark background
//  shows through).
// ═══════════════════════════════════════════════════════════════

class CachingTileProvider extends TileProvider {
  static String? _cachePath;
  static bool _initialized = false;

  @override
  bool get supportsCancelLoading => true;

  /// Initialize cache directory. Call once at app startup.
  static Future<void> initialize() async {
    if (_initialized) return;
    final dir = await getApplicationCacheDirectory();
    _cachePath = '${dir.path}/map_tiles';
    await Directory(_cachePath!).create(recursive: true);
    _initialized = true;
  }

  static String? get cachePath => _cachePath;
  static bool get isInitialized => _initialized;

  /// Get number of cached tiles.
  static Future<int> getCachedTileCount() async {
    if (_cachePath == null) return 0;
    final dir = Directory(_cachePath!);
    if (!await dir.exists()) return 0;
    int count = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File && entity.path.endsWith('.png')) count++;
    }
    return count;
  }

  /// Human-readable cache size.
  static Future<String> getCacheSizeText() async {
    if (_cachePath == null) return '0 B';
    final dir = Directory(_cachePath!);
    if (!await dir.exists()) return '0 B';
    int bytes = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) bytes += await entity.length();
    }
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  ImageProvider getImageWithCancelLoadingSupport(
    TileCoordinates coordinates,
    TileLayer options,
    Future<void> cancelLoading,
  ) {
    final url = getTileUrl(coordinates, options);
    if (_cachePath == null) {
      return NetworkImage(url);
    }
    final path =
        '$_cachePath/${coordinates.z}/${coordinates.x}/${coordinates.y}.png';
    return _CachedTileImageProvider(url: url, filePath: path);
  }

  // ── Pre-cache Plzeň ──────────────────────────────────────

  /// Pre-cache the Plzeň area at zoom 12–15 (standard tiles).
  /// Returns number of tiles processed.
  static Future<int> preCachePlzen({
    void Function(int downloaded, int total)? onProgress,
  }) {
    // Plzeň approximate bounds
    return preCacheArea(
      minLat: 49.710,
      maxLat: 49.790,
      minLng: 13.320,
      maxLng: 13.440,
      minZoom: 12,
      maxZoom: 15,
      onProgress: onProgress,
    );
  }

  /// Pre-cache a custom area.
  static Future<int> preCacheArea({
    required double minLat,
    required double maxLat,
    required double minLng,
    required double maxLng,
    int minZoom = 12,
    int maxZoom = 15,
    void Function(int downloaded, int total)? onProgress,
  }) async {
    if (!_initialized) await initialize();

    const urlBase =
        'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png';
    const subs = ['a', 'b', 'c', 'd'];

    // Compute all needed tile coordinates
    final tiles = <_TileCoord>[];
    for (int z = minZoom; z <= maxZoom; z++) {
      final x0 = _lngToTileX(minLng, z);
      final x1 = _lngToTileX(maxLng, z);
      final y0 = _latToTileY(maxLat, z); // higher lat → lower tile Y
      final y1 = _latToTileY(minLat, z);
      for (int x = x0; x <= x1; x++) {
        for (int y = y0; y <= y1; y++) {
          tiles.add(_TileCoord(x, y, z));
        }
      }
    }

    final total = tiles.length;
    int done = 0;
    final client = http.Client();

    try {
      // Download in parallel batches of 8
      for (int i = 0; i < tiles.length; i += 8) {
        final batch = tiles.skip(i).take(8).toList();
        await Future.wait(batch.map((t) async {
          final file = File('$_cachePath/${t.z}/${t.x}/${t.y}.png');
          if (await file.exists()) {
            done++;
            onProgress?.call(done, total);
            return;
          }

          final sub = subs[(t.x + t.y) % subs.length];
          final url = urlBase
              .replaceAll('{s}', sub)
              .replaceAll('{z}', '${t.z}')
              .replaceAll('{x}', '${t.x}')
              .replaceAll('{y}', '${t.y}');

          try {
            final resp = await client
                .get(Uri.parse(url))
                .timeout(const Duration(seconds: 10));
            if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
              await file.parent.create(recursive: true);
              await file.writeAsBytes(resp.bodyBytes);
            }
          } catch (_) {}

          done++;
          onProgress?.call(done, total);
        }));
      }
    } finally {
      client.close();
    }
    return done;
  }

  // ── Mercator tile math ────────────────────────────────────

  static int _lngToTileX(double lng, int z) {
    return ((lng + 180.0) / 360.0 * (1 << z)).floor();
  }

  static int _latToTileY(double lat, int z) {
    final r = lat * math.pi / 180.0;
    return ((1.0 -
                (math.log(math.tan(r) + 1.0 / math.cos(r)) / math.pi)) /
            2.0 *
            (1 << z))
        .floor();
  }
}

class _TileCoord {
  final int x, y, z;
  const _TileCoord(this.x, this.y, this.z);
}

// ═══════════════════════════════════════════════════════════════
//  Custom ImageProvider: check disk → download → transparent fallback
// ═══════════════════════════════════════════════════════════════

class _CachedTileImageProvider
    extends ImageProvider<_CachedTileImageProvider> {
  final String url;
  final String filePath;

  const _CachedTileImageProvider({
    required this.url,
    required this.filePath,
  });

  @override
  Future<_CachedTileImageProvider> obtainKey(
          ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _CachedTileImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(decode),
      scale: 1.0,
    );
  }

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    final file = File(filePath);

    // 1. Try disk cache
    if (file.existsSync()) {
      try {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
        }
      } catch (_) {}
    }

    // 2. Try network
    try {
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        // Save to cache
        try {
          await file.parent.create(recursive: true);
          await file.writeAsBytes(response.bodyBytes);
        } catch (_) {}
        return decode(
            await ui.ImmutableBuffer.fromUint8List(response.bodyBytes));
      }
    } catch (_) {}

    // 3. Both failed → transparent 1×1 PNG (dark map background shows through)
    return decode(await ui.ImmutableBuffer.fromUint8List(_kTransparentPng));
  }

  /// Well-known 1×1 transparent PNG from base64.
  static final Uint8List _kTransparentPng = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQV'
      'QI12NgAAIABQABNjN9GQAAAABJRU5ErkJggg==');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _CachedTileImageProvider && url == other.url;

  @override
  int get hashCode => url.hashCode;
}
