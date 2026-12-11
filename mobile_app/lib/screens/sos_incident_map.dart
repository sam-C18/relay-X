import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as paths;
import 'package:path_provider/path_provider.dart';

import '../foundation/contracts/sos_protocol.dart';
import '../widgets/app_theme.dart';

/// Geographic map of active SOS locations held by this gateway/feed.
class SosIncidentMap extends StatelessWidget {
  const SosIncidentMap({
    super.key,
    required this.messages,
    this.loadMapTiles = true,
  });

  final List<SosEnvelope> messages;
  final bool loadMapTiles;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    final locations = messages.map(_location).whereType<_Point>().toList();
    if (locations.isEmpty) return const SizedBox.shrink();
    final center = _Point(
      locations.map((point) => point.latitude).reduce((a, b) => a + b) /
          locations.length,
      locations.map((point) => point.longitude).reduce((a, b) => a + b) /
          locations.length,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      height: 250,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
        color: AppTheme.surfaceDark,
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (loadMapTiles)
              _TileLayer(center: center, size: constraints.biggest)
            else
              const Positioned.fill(child: ColoredBox(color: Colors.black12)),
            for (final point in locations)
              _Marker(point: point, center: center, size: constraints.biggest),
            Positioned(
              left: 10,
              top: 10,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceCard.withValues(alpha: .94),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: Text('ACTIVE SOS LOCATIONS',
                      style:
                          TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            Positioned(
              right: 4,
              bottom: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .9),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  child: Text('© OpenStreetMap contributors',
                      style: TextStyle(color: Colors.black, fontSize: 9)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static _Point? _location(SosEnvelope message) {
    final location = message.payload['location'];
    if (location is! Map<String, Object?> ||
        location['latitude'] is! num ||
        location['longitude'] is! num) {
      return null;
    }
    return _Point((location['latitude'] as num).toDouble(),
        (location['longitude'] as num).toDouble());
  }
}

class _TileLayer extends StatelessWidget {
  const _TileLayer({required this.center, required this.size});

  final _Point center;
  final Size size;
  static const _zoom = 13;
  static const _tileSize = 256.0;

  @override
  Widget build(BuildContext context) {
    final world = _worldPixel(center, _zoom);
    final left = size.width / 2 - world.dx;
    final top = size.height / 2 - world.dy;
    final minX = ((world.dx - size.width / 2) / _tileSize).floor();
    final maxX = ((world.dx + size.width / 2) / _tileSize).ceil() - 1;
    final minY = ((world.dy - size.height / 2) / _tileSize).floor();
    final maxY = ((world.dy + size.height / 2) / _tileSize).ceil() - 1;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        for (var x = minX; x <= maxX; x++)
          for (var y = minY; y <= maxY; y++)
            Positioned(
              left: left + x * _tileSize,
              top: top + y * _tileSize,
              width: _tileSize,
              height: _tileSize,
              child: _TileImage(
                zoom: _zoom,
                x: x,
                y: y,
              ),
            ),
      ],
    );
  }
}

class _TileImage extends StatelessWidget {
  const _TileImage({required this.zoom, required this.x, required this.y});

  final int zoom;
  final int x;
  final int y;

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _OsmTileCache.load(zoom, x, y),
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes == null) {
            return ColoredBox(color: AppTheme.surfaceDark);
          }
          return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
        },
      );
}

class _Marker extends StatelessWidget {
  const _Marker(
      {required this.point, required this.center, required this.size});

  final _Point point;
  final _Point center;
  final Size size;

  @override
  Widget build(BuildContext context) {
    const zoom = _TileLayer._zoom;
    final marker = _worldPixel(point, zoom);
    final origin = _worldPixel(center, zoom);
    final left = size.width / 2 + marker.dx - origin.dx - 15;
    final top = size.height / 2 + marker.dy - origin.dy - 30;
    if (left < -30 || top < -30 || left > size.width || top > size.height) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: left,
      top: top,
      child: const Icon(Icons.location_on, color: Colors.red, size: 30),
    );
  }
}

class _OsmTileCache {
  static const _tileBase = 'https://tile.openstreetmap.org';
  static const _minimumTtl = Duration(days: 7);
  static final Map<String, Future<Uint8List?>> _pending = {};

  static Future<Uint8List?> load(int z, int x, int y) {
    final key = '$z/$x/$y';
    return _pending.putIfAbsent(
        key,
        () => _load(z, x, y).whenComplete(() {
              _pending.remove(key);
            }));
  }

  static Future<Uint8List?> _load(int z, int x, int y) async {
    final count = 1 << z;
    if (y < 0 || y >= count) return null;
    final wrappedX = ((x % count) + count) % count;
    try {
      final support = await getApplicationSupportDirectory();
      final directory = Directory(paths.join(support.path, 'osm_tiles'));
      await directory.create(recursive: true);
      final base = paths.join(directory.path, '$z-$wrappedX-$y');
      final imageFile = File('$base.png');
      final metadataFile = File('$base.json');
      Map<String, dynamic> metadata = {};
      if (await metadataFile.exists()) {
        metadata = jsonDecode(await metadataFile.readAsString())
            as Map<String, dynamic>;
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      if (await imageFile.exists() &&
          (metadata['expiresAt'] as int? ?? 0) > now) {
        return imageFile.readAsBytes();
      }
      final headers = <String, String>{
        'User-Agent': 'RelayX/1.0 (+https://github.com/)',
        if (metadata['etag'] is String)
          'If-None-Match': metadata['etag'] as String,
        if (metadata['lastModified'] is String)
          'If-Modified-Since': metadata['lastModified'] as String,
      };
      final response = await http
          .get(Uri.parse('$_tileBase/$z/$wrappedX/$y.png'), headers: headers)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 304 && await imageFile.exists()) {
        await metadataFile.writeAsString(jsonEncode({
          ...metadata,
          'expiresAt': now + _ttl(response.headers).inMilliseconds,
        }));
        return imageFile.readAsBytes();
      }
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
      final bytes = Uint8List.fromList(response.bodyBytes);
      await imageFile.writeAsBytes(bytes, flush: true);
      await metadataFile.writeAsString(jsonEncode({
        'expiresAt': now + _ttl(response.headers).inMilliseconds,
        'etag': response.headers['etag'],
        'lastModified': response.headers['last-modified'],
      }));
      return bytes;
    } catch (_) {
      return null;
    }
  }

  static Duration _ttl(Map<String, String> headers) {
    final cacheControl = headers['cache-control'];
    final match = cacheControl == null
        ? null
        : RegExp(r'max-age=(\d+)').firstMatch(cacheControl);
    if (match == null) return _minimumTtl;
    return Duration(seconds: int.parse(match.group(1)!));
  }
}

Offset _worldPixel(_Point point, int zoom) {
  final scale = (1 << zoom) * 256.0;
  final latitude = point.latitude.clamp(-85.05112878, 85.05112878).toDouble() *
      math.pi /
      180;
  final x = (point.longitude + 180) / 360 * scale;
  final y =
      (1 - math.log(math.tan(latitude) + 1 / math.cos(latitude)) / math.pi) /
          2 *
          scale;
  return Offset(x, y);
}

class _Point {
  const _Point(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}
