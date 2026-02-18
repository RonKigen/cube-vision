import 'dart:io';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import '../models/cached_face_data.dart';
import '../models/detected_sticker.dart';
import '../models/cube_state.dart';

/// Service for caching scanned cube face data
class ScanCacheService {
  static const String _boxName = 'scan_cache';
  static const String _imagesDir = 'cached_faces';
  Box<CachedFaceData>? _box;
  String? _imagesCacheDir;

  /// Initialize Hive and open the cache box
  Future<void> init() async {
    // Initialize Hive
    await Hive.initFlutter();

    // Register adapters
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(CachedStickerDataAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(CachedFaceDataAdapter());
    }

    // Open the box
    _box = await Hive.openBox<CachedFaceData>(_boxName);

    // Create images cache directory
    final appDir = await getApplicationDocumentsDirectory();
    _imagesCacheDir = '${appDir.path}/$_imagesDir';
    final dir = Directory(_imagesCacheDir!);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
  }

  /// Save face data to cache
  Future<void> saveFaceData({
    required CubeFace face,
    required String originalImagePath,
    required List<DetectedSticker> stickers,
  }) async {
    if (_box == null) throw Exception('ScanCacheService not initialized');

    // Copy image to cache directory
    final timestamp = DateTime.now();
    final cachedImagePath =
        '$_imagesCacheDir/${face.name}_${timestamp.millisecondsSinceEpoch}.jpg';
    final originalFile = File(originalImagePath);
    if (await originalFile.exists()) {
      await originalFile.copy(cachedImagePath);
    }

    // Create cached face data
    final cachedData = CachedFaceData.fromScannedFace(
      face: face,
      imagePath: cachedImagePath,
      stickers: stickers,
      timestamp: timestamp,
    );

    // Save to Hive
    await _box!.put(face.name, cachedData);
  }

  /// Load all cached faces
  Future<Map<CubeFace, CachedFaceData>> loadAllFaces() async {
    if (_box == null) throw Exception('ScanCacheService not initialized');

    final result = <CubeFace, CachedFaceData>{};

    for (final face in CubeFace.values) {
      final cached = _box!.get(face.name);
      if (cached != null) {
        // Verify image file exists
        final file = File(cached.imagePath);
        if (await file.exists()) {
          result[face] = cached;
        } else {
          // Image missing, remove from cache
          await _box!.delete(face.name);
        }
      }
    }

    return result;
  }

  /// Get cached data for a specific face
  CachedFaceData? getFaceData(CubeFace face) {
    if (_box == null) return null;
    return _box!.get(face.name);
  }

  /// Check if a face is cached
  bool isFaceCached(CubeFace face) {
    if (_box == null) return false;
    return _box!.containsKey(face.name);
  }

  /// Get thumbnail image path for a face
  String? getThumbnailPath(CubeFace face) {
    final cached = getFaceData(face);
    return cached?.imagePath;
  }

  /// Clear all cached data
  Future<void> clearCache() async {
    if (_box == null) throw Exception('ScanCacheService not initialized');

    // Delete all cached images
    final dir = Directory(_imagesCacheDir!);
    if (await dir.exists()) {
      await for (final entity in dir.list()) {
        if (entity is File) {
          await entity.delete();
        }
      }
    }

    // Clear Hive box
    await _box!.clear();
  }

  /// Get the number of cached faces
  int getCachedCount() {
    if (_box == null) return 0;
    return _box!.length;
  }

  /// Dispose resources
  Future<void> dispose() async {
    await _box?.close();
  }
}
