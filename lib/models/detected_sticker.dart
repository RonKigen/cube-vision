import 'package:equatable/equatable.dart';

/// Represents a detected sticker from camera scan
class DetectedSticker extends Equatable {
  final int row;
  final int col;
  final double hue;
  final double saturation;
  final double value;
  final int? colorIndex; // Index in CubeColor enum

  const DetectedSticker({
    required this.row,
    required this.col,
    required this.hue,
    required this.saturation,
    required this.value,
    this.colorIndex,
  });

  DetectedSticker copyWith({
    int? row,
    int? col,
    double? hue,
    double? saturation,
    double? value,
    int? colorIndex,
  }) {
    return DetectedSticker(
      row: row ?? this.row,
      col: col ?? this.col,
      hue: hue ?? this.hue,
      saturation: saturation ?? this.saturation,
      value: value ?? this.value,
      colorIndex: colorIndex ?? this.colorIndex,
    );
  }

  @override
  List<Object?> get props => [row, col, hue, saturation, value, colorIndex];
}

/// Represents a scanned face result
class ScannedFace extends Equatable {
  final List<DetectedSticker> stickers;
  final DateTime timestamp;
  final String? imagePath; // Path to the captured image

  const ScannedFace({
    required this.stickers,
    required this.timestamp,
    this.imagePath,
  });

  bool get isValid => stickers.length == 9;

  @override
  List<Object?> get props => [stickers, timestamp, imagePath];
}
