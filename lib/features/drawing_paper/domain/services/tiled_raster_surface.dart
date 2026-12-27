import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'raster_canvas_engine.dart';

/// Immutable key identifying a 64x64 tile in [TiledRasterSurface].
@immutable
class RasterTileKey {
  final int tx;
  final int ty;

  const RasterTileKey(this.tx, this.ty);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RasterTileKey && other.tx == tx && other.ty == ty);

  @override
  int get hashCode => Object.hash(tx, ty);
}

/// Sparse 64x64 dirty-tile RGBA8 raster surface modeled after Krita/MyPaint's
/// tile engines. Unpainted tiles consume zero memory, and edits record only
/// mutated tile keys for fast partial re-compositing and compact undo diffs.
class TiledRasterSurface {
  static const int tileSize = 64;
  static const int _bytesPerPixel = 4;
  static const int _tileByteLength = tileSize * tileSize * _bytesPerPixel;

  final int width;
  final int height;
  final Map<RasterTileKey, Uint8List> _tiles = {};
  final Set<RasterTileKey> _dirtyTiles = {};

  TiledRasterSurface({required this.width, required this.height}) {
    if (width <= 0 || height <= 0) {
      throw ArgumentError('TiledRasterSurface dimensions must be positive.');
    }
  }

  /// Number of currently allocated 64x64 tiles.
  int get allocatedTileCount => _tiles.length;

  /// Approximate pixel memory currently in use (bytes).
  int get allocatedBytes => _tiles.length * _tileByteLength;

  /// Tile keys modified since the last [consumeDirtyTiles] call.
  Set<RasterTileKey> get dirtyTiles => Set.unmodifiable(_dirtyTiles);

  bool contains(int x, int y) => x >= 0 && x < width && y >= 0 && y < height;

  Color colorAt(int x, int y) {
    if (!contains(x, y)) return Colors.transparent;
    final key = RasterTileKey(x ~/ tileSize, y ~/ tileSize);
    final tile = _tiles[key];
    if (tile == null) return Colors.transparent;
    final lx = x % tileSize;
    final ly = y % tileSize;
    final offset = (ly * tileSize + lx) * _bytesPerPixel;
    return Color.fromARGB(
      tile[offset + 3],
      tile[offset],
      tile[offset + 1],
      tile[offset + 2],
    );
  }

  void setColor(int x, int y, Color color) {
    if (!contains(x, y)) return;
    final key = RasterTileKey(x ~/ tileSize, y ~/ tileSize);
    final existing = _tiles[key];
    final argb = color.toARGB32();
    final a = (argb >> 24) & 0xFF;
    if (existing == null && a == 0) return; // keep sparse!

    final tile = existing ?? (_tiles[key] = Uint8List(_tileByteLength));
    final lx = x % tileSize;
    final ly = y % tileSize;
    final offset = (ly * tileSize + lx) * _bytesPerPixel;
    tile[offset] = (argb >> 16) & 0xFF;
    tile[offset + 1] = (argb >> 8) & 0xFF;
    tile[offset + 2] = argb & 0xFF;
    tile[offset + 3] = a;
    _dirtyTiles.add(key);
  }

  /// Blends straight RGBA pixels into the tile buffer (Porter-Duff src-over).
  void blendColor(int x, int y, Color color, {double opacity = 1.0}) {
    if (!contains(x, y) || opacity <= 0) return;
    final srcA = (color.a * opacity).clamp(0.0, 1.0);
    if (srcA <= 0.001) return;

    final key = RasterTileKey(x ~/ tileSize, y ~/ tileSize);
    final tile = _tiles[key] ?? (_tiles[key] = Uint8List(_tileByteLength));
    final lx = x % tileSize;
    final ly = y % tileSize;
    final offset = (ly * tileSize + lx) * _bytesPerPixel;

    final dstA = tile[offset + 3] / 255.0;
    final outA = srcA + dstA * (1.0 - srcA);
    if (outA <= 0.0001) {
      tile[offset] = 0;
      tile[offset + 1] = 0;
      tile[offset + 2] = 0;
      tile[offset + 3] = 0;
      _dirtyTiles.add(key);
      return;
    }

    final sr = color.r * 255.0;
    final sg = color.g * 255.0;
    final sb = color.b * 255.0;
    tile[offset] = ((sr * srcA + tile[offset] * dstA * (1.0 - srcA)) / outA)
        .round()
        .clamp(0, 255);
    tile[offset +
        1] = ((sg * srcA + tile[offset + 1] * dstA * (1.0 - srcA)) / outA)
        .round()
        .clamp(0, 255);
    tile[offset +
        2] = ((sb * srcA + tile[offset + 2] * dstA * (1.0 - srcA)) / outA)
        .round()
        .clamp(0, 255);
    tile[offset + 3] = (outA * 255.0).round().clamp(0, 255);
    _dirtyTiles.add(key);
  }

  /// Copies a dense [RasterSurface] into sparse tiles (skipping empty tiles).
  factory TiledRasterSurface.fromRasterSurface(RasterSurface surface) {
    final tiled = TiledRasterSurface(
      width: surface.width,
      height: surface.height,
    );
    final tilesX = (surface.width + tileSize - 1) ~/ tileSize;
    final tilesY = (surface.height + tileSize - 1) ~/ tileSize;
    final src = surface.pixels;
    final w = surface.width;
    final h = surface.height;

    for (int ty = 0; ty < tilesY; ty++) {
      final y0 = ty * tileSize;
      final yEnd = math.min(y0 + tileSize, h);
      for (int tx = 0; tx < tilesX; tx++) {
        final x0 = tx * tileSize;
        final xEnd = math.min(x0 + tileSize, w);
        var hasContent = false;
        for (int y = y0; y < yEnd && !hasContent; y++) {
          final rowStart = (y * w + x0) * _bytesPerPixel;
          for (int x = x0; x < xEnd; x++) {
            final idx = rowStart + (x - x0) * _bytesPerPixel;
            if (src[idx + 3] != 0) {
              hasContent = true;
              break;
            }
          }
        }
        if (!hasContent) continue;
        final tile = Uint8List(_tileByteLength);
        for (int y = y0; y < yEnd; y++) {
          final ly = y - y0;
          final srcRow = (y * w + x0) * _bytesPerPixel;
          final dstRow = ly * tileSize * _bytesPerPixel;
          final copyBytes = (xEnd - x0) * _bytesPerPixel;
          tile.setRange(dstRow, dstRow + copyBytes, src, srcRow);
        }
        tiled._tiles[RasterTileKey(tx, ty)] = tile;
      }
    }
    return tiled;
  }

  /// Flushes all allocated tiles into a dense [RasterSurface].
  RasterSurface flatten({Color? background}) {
    final out = background == null
        ? RasterSurface(width: width, height: height)
        : RasterSurface.solid(width, height, background);
    for (final entry in _tiles.entries) {
      _compositeTileOnto(entry.key, entry.value, out);
    }
    return out;
  }

  /// Composites only the dirty tile rectangles onto [target] and returns the
  /// pixel bounding rect that changed (or null if nothing was dirty).
  Rect? flushDirtyTo(RasterSurface target) {
    if (_dirtyTiles.isEmpty) return null;
    double l = double.infinity;
    double t = double.infinity;
    double r = -double.infinity;
    double b = -double.infinity;

    for (final key in _dirtyTiles) {
      final tile = _tiles[key];
      final x0 = key.tx * tileSize;
      final y0 = key.ty * tileSize;
      final x1 = math.min(x0 + tileSize, width);
      final y1 = math.min(y0 + tileSize, height);
      l = math.min(l, x0.toDouble());
      t = math.min(t, y0.toDouble());
      r = math.max(r, x1.toDouble());
      b = math.max(b, y1.toDouble());
      if (tile != null) {
        _compositeTileOnto(key, tile, target);
      }
    }
    _dirtyTiles.clear();
    return Rect.fromLTRB(l, t, r, b);
  }

  /// Captures a compact copy of the tiles intersecting [keys] for fast undo.
  Map<RasterTileKey, Uint8List?> snapshotTiles(Iterable<RasterTileKey> keys) {
    final snap = <RasterTileKey, Uint8List?>{};
    for (final key in keys) {
      final existing = _tiles[key];
      snap[key] = existing == null ? null : Uint8List.fromList(existing);
    }
    return snap;
  }

  /// Restores tiles from a snapshot created by [snapshotTiles].
  void restoreTiles(Map<RasterTileKey, Uint8List?> snapshot) {
    for (final entry in snapshot.entries) {
      if (entry.value == null) {
        _tiles.remove(entry.key);
      } else {
        _tiles[entry.key] = Uint8List.fromList(entry.value!);
      }
      _dirtyTiles.add(entry.key);
    }
  }

  /// Clears and releases all empty tiles to reclaim memory.
  int pruneEmptyTiles() {
    final emptyKeys = <RasterTileKey>[];
    for (final entry in _tiles.entries) {
      var anyAlpha = false;
      final tile = entry.value;
      for (int i = 3; i < tile.length; i += 4) {
        if (tile[i] != 0) {
          anyAlpha = true;
          break;
        }
      }
      if (!anyAlpha) emptyKeys.add(entry.key);
    }
    for (final key in emptyKeys) {
      _tiles.remove(key);
    }
    return emptyKeys.length;
  }

  Set<RasterTileKey> consumeDirtyTiles() {
    final out = Set<RasterTileKey>.of(_dirtyTiles);
    _dirtyTiles.clear();
    return out;
  }

  void _compositeTileOnto(
    RasterTileKey key,
    Uint8List tile,
    RasterSurface target,
  ) {
    final x0 = key.tx * tileSize;
    final y0 = key.ty * tileSize;
    final xEnd = math.min(x0 + tileSize, math.min(width, target.width));
    final yEnd = math.min(y0 + tileSize, math.min(height, target.height));
    for (int y = y0; y < yEnd; y++) {
      final ly = y - y0;
      final tileRow = ly * tileSize * _bytesPerPixel;
      for (int x = x0; x < xEnd; x++) {
        final idx = tileRow + (x - x0) * _bytesPerPixel;
        final a = tile[idx + 3];
        if (a == 0) continue;
        target.blendColor(
          x,
          y,
          Color.fromARGB(a, tile[idx], tile[idx + 1], tile[idx + 2]),
        );
      }
    }
  }
}
