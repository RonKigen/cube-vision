import 'package:hive/hive.dart';
import 'detected_sticker.dart';
import 'cube_state.dart';

part 'cached_face_data.g.dart';

/// Hive model for storing sticker data
@HiveType(typeId: 0)
class CachedStickerData extends HiveObject {
  @HiveField(0)
  final int row;

  @HiveField(1)
  final int col;

  @HiveField(2)
  final double hue;

  @HiveField(3)
  final double saturation;

  @HiveField(4)
  final double value;

  @HiveField(5)
  final int? colorIndex;

  CachedStickerData({
    required this.row,
    required this.col,
    required this.hue,
    required this.saturation,
    required this.value,
    this.colorIndex,
  });

  /// Convert from DetectedSticker
  factory CachedStickerData.fromDetectedSticker(DetectedSticker sticker) {
    return CachedStickerData(
      row: sticker.row,
      col: sticker.col,
      hue: sticker.hue,
      saturation: sticker.saturation,
      value: sticker.value,
      colorIndex: sticker.colorIndex,
    );
  }

  /// Convert to DetectedSticker
  DetectedSticker toDetectedSticker() {
    return DetectedSticker(
      row: row,
      col: col,
      hue: hue,
      saturation: saturation,
      value: value,
      colorIndex: colorIndex,
    );
  }
}

/// Hive model for storing a scanned face with its image
@HiveType(typeId: 1)
class CachedFaceData extends HiveObject {
  @HiveField(0)
  final int faceIndex; // Store as int: 0=up, 1=right, 2=front, 3=down, 4=left, 5=back

  @HiveField(1)
  final String imagePath;

  @HiveField(2)
  final List<CachedStickerData> stickers;

  @HiveField(3)
  final DateTime timestamp;

  CachedFaceData({
    required this.faceIndex,
    required this.imagePath,
    required this.stickers,
    required this.timestamp,
  });

  /// Get CubeFace from index
  CubeFace get face => CubeFace.values[faceIndex];

  /// Convert from ScannedFace
  factory CachedFaceData.fromScannedFace({
    required CubeFace face,
    required String imagePath,
    required List<DetectedSticker> stickers,
    required DateTime timestamp,
  }) {
    return CachedFaceData(
      faceIndex: face.index,
      imagePath: imagePath,
      stickers: stickers
          .map((s) => CachedStickerData.fromDetectedSticker(s))
          .toList(),
      timestamp: timestamp,
    );
  }

  /// Convert to ScannedFace
  ScannedFace toScannedFace() {
    return ScannedFace(
      stickers: stickers.map((s) => s.toDetectedSticker()).toList(),
      timestamp: timestamp,
    );
  }
}
