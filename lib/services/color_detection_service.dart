import 'dart:math';
import 'package:image/image.dart' as img;
import '../models/cube_color.dart';
import '../models/detected_sticker.dart';

/// Service for detecting and classifying cube colors from images
class ColorDetectionService {
  /// Detect stickers from an image
  Future<List<DetectedSticker>> detectStickers(String imagePath) async {
    // Load image
    final bytes = await img.decodeImageFile(imagePath);
    if (bytes == null) {
      throw Exception('Failed to load image');
    }

    // Detect 3x3 grid
    final stickers = _extractGrid(bytes);

    // Classify colors
    final classified = _classifyColors(stickers);

    return classified;
  }

  /// Extract 3x3 grid from image
  List<DetectedSticker> _extractGrid(img.Image image) {
    final stickers = <DetectedSticker>[];

    // Assume cube occupies center 60% of image
    final gridSize = min(image.width, image.height) * 0.6;
    final startX = (image.width - gridSize) ~/ 2;
    final startY = (image.height - gridSize) ~/ 2;
    final cellSize = gridSize ~/ 3;

    for (int row = 0; row < 3; row++) {
      for (int col = 0; col < 3; col++) {
        // Extract center of each cell
        final centerX = (startX + col * cellSize + cellSize / 2).toInt();
        final centerY = (startY + row * cellSize + cellSize / 2).toInt();

        // Sample colors in a small region around center
        final hsv = _getAverageColorHSV(image, centerX, centerY, cellSize ~/ 4);

        stickers.add(
          DetectedSticker(
            row: row,
            col: col,
            hue: hsv.hue,
            saturation: hsv.saturation,
            value: hsv.value,
          ),
        );
      }
    }

    return stickers;
  }

  /// Get average HSV color in a region
  HSVColor _getAverageColorHSV(
    img.Image image,
    int centerX,
    int centerY,
    int radius,
  ) {
    double totalH = 0, totalS = 0, totalV = 0;
    int count = 0;

    for (int dy = -radius; dy <= radius; dy++) {
      for (int dx = -radius; dx <= radius; dx++) {
        final x = centerX + dx;
        final y = centerY + dy;

        if (x >= 0 && x < image.width && y >= 0 && y < image.height) {
          final pixel = image.getPixel(x, y);
          final r = pixel.r / 255.0;
          final g = pixel.g / 255.0;
          final b = pixel.b / 255.0;

          final hsv = _rgbToHSV(r, g, b);
          totalH += hsv.hue;
          totalS += hsv.saturation;
          totalV += hsv.value;
          count++;
        }
      }
    }

    return HSVColor(
      hue: totalH / count,
      saturation: totalS / count,
      value: totalV / count,
    );
  }

  /// Convert RGB to HSV
  HSVColor _rgbToHSV(double r, double g, double b) {
    final max = [r, g, b].reduce((a, b) => a > b ? a : b);
    final min = [r, g, b].reduce((a, b) => a < b ? a : b);
    final delta = max - min;

    double h = 0;
    if (delta != 0) {
      if (max == r) {
        h = 60 * (((g - b) / delta) % 6);
      } else if (max == g) {
        h = 60 * (((b - r) / delta) + 2);
      } else {
        h = 60 * (((r - g) / delta) + 4);
      }
    }
    if (h < 0) h += 360;

    final s = max == 0 ? 0.0 : delta / max;
    final v = max;

    return HSVColor(hue: h, saturation: s, value: v);
  }

  /// Classify colors for all detected stickers
  List<DetectedSticker> _classifyColors(List<DetectedSticker> stickers) {
    // Use center sticker (index 4) for lighting normalization
    final centerSticker = stickers[4];

    // Calculate lighting adjustment based on center sticker value
    final lightingFactor = _calculateLightingAdjustment(centerSticker);

    // Apply spatial consistency check for better accuracy
    final spatialAdjustments = _calculateSpatialAdjustments(stickers);

    return stickers.asMap().entries.map((entry) {
      final index = entry.key;
      final sticker = entry.value;

      // Apply lighting normalization
      final adjustedH = sticker.hue;
      final adjustedS = (sticker.saturation * lightingFactor.saturation).clamp(
        0.0,
        1.0,
      );
      final adjustedV = (sticker.value * lightingFactor.value).clamp(0.0, 1.0);

      // Get base color classification
      final colorIndex = _classifyColor(adjustedH, adjustedS, adjustedV);

      // Apply spatial consistency adjustment if available
      final finalColorIndex = spatialAdjustments[index] ?? colorIndex;

      return sticker.copyWith(colorIndex: finalColorIndex);
    }).toList();
  }

  /// Calculate lighting adjustment factors based on center sticker
  ({double saturation, double value}) _calculateLightingAdjustment(
    DetectedSticker centerSticker,
  ) {
    // Ideal center sticker should have moderate saturation and value
    const double idealSaturation = 0.7;
    const double idealValue = 0.6;

    // Calculate adjustment factors
    final saturationFactor = centerSticker.saturation > 0
        ? idealSaturation / centerSticker.saturation
        : 1.0;
    final valueFactor = centerSticker.value > 0
        ? idealValue / centerSticker.value
        : 1.0;

    // Limit adjustment range to prevent overcorrection
    final clampedSaturationFactor = saturationFactor.clamp(0.5, 2.0);
    final clampedValueFactor = valueFactor.clamp(0.5, 2.0);

    return (saturation: clampedSaturationFactor, value: clampedValueFactor);
  }

  /// Calculate spatial consistency adjustments using neighboring stickers
  Map<int, int> _calculateSpatialAdjustments(List<DetectedSticker> stickers) {
    final adjustments = <int, int>{};

    // Get initial classifications
    final initialColors = stickers
        .map((s) => _classifyColor(s.hue, s.saturation, s.value))
        .toList();

    // Check each sticker against its neighbors for consistency
    for (int i = 0; i < 9; i++) {
      final row = i ~/ 3;
      final col = i % 3;
      final currentColor = initialColors[i];

      // Get neighboring stickers
      final neighbors = <int>[];
      for (int dr = -1; dr <= 1; dr++) {
        for (int dc = -1; dc <= 1; dc++) {
          if (dr == 0 && dc == 0) continue; // Skip self
          final nr = row + dr;
          final nc = col + dc;
          if (nr >= 0 && nr < 3 && nc >= 0 && nc < 3) {
            neighbors.add(nr * 3 + nc);
          }
        }
      }

      // Count color frequencies among neighbors
      final colorCounts = <int, int>{};
      for (final neighborIndex in neighbors) {
        final neighborColor = initialColors[neighborIndex];
        colorCounts[neighborColor] = (colorCounts[neighborColor] ?? 0) + 1;
      }

      // If current color is isolated and there's a dominant neighbor color,
      // consider adjustment
      if (colorCounts.isNotEmpty) {
        final dominantColor = colorCounts.entries
            .reduce((a, b) => a.value > b.value ? a : b)
            .key;
        final dominantCount = colorCounts[dominantColor] ?? 0;

        // If more than half neighbors agree and current sticker is close to dominant color
        if (dominantCount >= neighbors.length / 2 &&
            dominantColor != currentColor) {
          final currentSticker = stickers[i];
          final dominantColorRange = CubeColor.values[dominantColor].hsvRange;

          // Check if current sticker could plausibly be the dominant color
          final distanceToDominant = _calculateColorDistance(
            currentSticker.hue,
            currentSticker.saturation,
            currentSticker.value,
            dominantColorRange,
          );

          final currentColorRange = CubeColor.values[currentColor].hsvRange;
          final distanceToCurrent = _calculateColorDistance(
            currentSticker.hue,
            currentSticker.saturation,
            currentSticker.value,
            currentColorRange,
          );

          // If distance to dominant color is not much worse, use spatial consistency
          if (distanceToDominant < distanceToCurrent * 1.3) {
            adjustments[i] = dominantColor;
          }
        }
      }
    }

    return adjustments;
  }

  /// Classify a single color using HSV values
  int _classifyColor(double h, double s, double v) {
    double minDistance = double.infinity;
    int bestMatch = 0;

    for (int i = 0; i < CubeColor.values.length; i++) {
      final color = CubeColor.values[i];
      final range = color.hsvRange;

      // Calculate weighted distance
      final distance = _calculateColorDistance(h, s, v, range);

      if (distance < minDistance) {
        minDistance = distance;
        bestMatch = i;
      }
    }

    return bestMatch;
  }

  /// Calculate distance between detected color and target range
  double _calculateColorDistance(double h, double s, double v, HSVRange range) {
    // Hue distance (circular)
    double hDist;
    final hMid = (range.hMin + range.hMax) / 2;
    final hDiff = (h - hMid).abs();
    hDist = min(hDiff, 360 - hDiff);

    // Saturation distance
    final sMid = (range.sMin + range.sMax) / 2;
    final sDist = (s - sMid).abs();

    // Value distance
    final vMid = (range.vMin + range.vMax) / 2;
    final vDist = (v - vMid).abs();

    // Weighted distance (hue is most important)
    return hDist * 2.0 + sDist * 1.0 + vDist * 0.5;
  }

  /// Validate detected colors (should have 9 stickers of valid colors)
  bool validateDetection(List<DetectedSticker> stickers) {
    if (stickers.length != 9) return false;

    // Check that all stickers have been classified
    for (final sticker in stickers) {
      if (sticker.colorIndex == null) return false;
    }

    return true;
  }

  /// Get confidence score for detection (0.0 to 1.0)
  double getConfidenceScore(List<DetectedSticker> stickers) {
    if (stickers.length != 9) return 0.0;

    // Calculate how well stickers match their assigned colors
    double totalConfidence = 0;

    for (final sticker in stickers) {
      if (sticker.colorIndex == null) continue;

      final color = CubeColor.values[sticker.colorIndex!];
      final range = color.hsvRange;

      // Check if within range (higher confidence if closer to center)
      if (range.contains(sticker.hue, sticker.saturation, sticker.value)) {
        totalConfidence += 1.0;
      } else {
        // Partial credit based on distance
        final distance = _calculateColorDistance(
          sticker.hue,
          sticker.saturation,
          sticker.value,
          range,
        );
        totalConfidence += max(0, 1.0 - distance / 100.0);
      }
    }

    return totalConfidence / 9.0;
  }
}

/// Production HSV color representation with comprehensive functionality
class HSVColor {
  final double hue; // 0-360
  final double saturation; // 0-1
  final double value; // 0-1

  const HSVColor({
    required this.hue,
    required this.saturation,
    required this.value,
  }) : assert(hue >= 0 && hue <= 360, 'Hue must be between 0 and 360'),
       assert(
         saturation >= 0 && saturation <= 1,
         'Saturation must be between 0 and 1',
       ),
       assert(value >= 0 && value <= 1, 'Value must be between 0 and 1');

  /// Create HSV color from RGB values (0-255)
  factory HSVColor.fromRGB(int r, int g, int b) {
    final rNorm = r / 255.0;
    final gNorm = g / 255.0;
    final bNorm = b / 255.0;

    final max = [rNorm, gNorm, bNorm].reduce((a, b) => a > b ? a : b);
    final min = [rNorm, gNorm, bNorm].reduce((a, b) => a < b ? a : b);
    final delta = max - min;

    double h = 0;
    if (delta != 0) {
      if (max == rNorm) {
        h = 60 * (((gNorm - bNorm) / delta) % 6);
      } else if (max == gNorm) {
        h = 60 * (((bNorm - rNorm) / delta) + 2);
      } else {
        h = 60 * (((rNorm - gNorm) / delta) + 4);
      }
    }
    if (h < 0) h += 360;

    final s = max == 0 ? 0.0 : delta / max;
    final v = max;

    return HSVColor(hue: h, saturation: s, value: v);
  }

  /// Create HSV color from hex string (e.g., "#FF0000" or "FF0000")
  factory HSVColor.fromHex(String hex) {
    hex = hex.replaceAll('#', '');
    if (hex.length != 6) {
      throw ArgumentError('Invalid hex color format. Expected 6 characters.');
    }

    final r = int.parse(hex.substring(0, 2), radix: 16);
    final g = int.parse(hex.substring(2, 4), radix: 16);
    final b = int.parse(hex.substring(4, 6), radix: 16);

    return HSVColor.fromRGB(r, g, b);
  }

  /// Convert to RGB values (0-255)
  ({int r, int g, int b}) toRGB() {
    final c = value * saturation;
    final x = c * (1 - ((hue / 60) % 2 - 1).abs());
    final m = value - c;

    double rPrime = 0, gPrime = 0, bPrime = 0;

    if (hue >= 0 && hue < 60) {
      rPrime = c;
      gPrime = x;
      bPrime = 0;
    } else if (hue >= 60 && hue < 120) {
      rPrime = x;
      gPrime = c;
      bPrime = 0;
    } else if (hue >= 120 && hue < 180) {
      rPrime = 0;
      gPrime = c;
      bPrime = x;
    } else if (hue >= 180 && hue < 240) {
      rPrime = 0;
      gPrime = x;
      bPrime = c;
    } else if (hue >= 240 && hue < 300) {
      rPrime = x;
      gPrime = 0;
      bPrime = c;
    } else if (hue >= 300 && hue < 360) {
      rPrime = c;
      gPrime = 0;
      bPrime = x;
    }

    final r = ((rPrime + m) * 255).round().clamp(0, 255);
    final g = ((gPrime + m) * 255).round().clamp(0, 255);
    final b = ((bPrime + m) * 255).round().clamp(0, 255);

    return (r: r, g: g, b: b);
  }

  /// Convert to hex string
  String toHex() {
    final rgb = toRGB();
    return '#${rgb.r.toRadixString(16).padLeft(2, '0')}'
        '${rgb.g.toRadixString(16).padLeft(2, '0')}'
        '${rgb.b.toRadixString(16).padLeft(2, '0')}';
  }

  /// Calculate color distance to another HSV color
  double distanceTo(HSVColor other) {
    // Hue distance (circular)
    final hDiff = (hue - other.hue).abs();
    final hDistance = min(hDiff, 360 - hDiff);

    // Saturation and value distances (linear)
    final sDistance = (saturation - other.saturation).abs();
    final vDistance = (value - other.value).abs();

    // Weighted distance (hue is most perceptually important)
    return sqrt(
      pow(hDistance / 180, 2) * 4 + pow(sDistance, 2) * 2 + pow(vDistance, 2),
    );
  }

  /// Check if this color is within a specified tolerance of another color
  bool isNear(
    HSVColor other, {
    double hueTolerance = 15.0,
    double saturationTolerance = 0.2,
    double valueTolerance = 0.2,
  }) {
    final hDiff = (hue - other.hue).abs();
    final hDistance = min(hDiff, 360 - hDiff);

    return hDistance <= hueTolerance &&
        (saturation - other.saturation).abs() <= saturationTolerance &&
        (value - other.value).abs() <= valueTolerance;
  }

  /// Adjust brightness by scaling the value component
  HSVColor adjustBrightness(double factor) {
    return HSVColor(
      hue: hue,
      saturation: saturation,
      value: (value * factor).clamp(0.0, 1.0),
    );
  }

  /// Adjust saturation by scaling the saturation component
  HSVColor adjustSaturation(double factor) {
    return HSVColor(
      hue: hue,
      saturation: (saturation * factor).clamp(0.0, 1.0),
      value: value,
    );
  }

  /// Shift hue by specified degrees
  HSVColor shiftHue(double degrees) {
    return HSVColor(
      hue: (hue + degrees) % 360,
      saturation: saturation,
      value: value,
    );
  }

  /// Get complementary color (180 degrees opposite on color wheel)
  HSVColor get complementary {
    return shiftHue(180);
  }

  /// Check if color is considered grayscale (low saturation)
  bool get isGrayscale => saturation < 0.1;

  /// Check if color is considered bright
  bool get isBright => value > 0.7;

  /// Check if color is considered dark
  bool get isDark => value < 0.3;

  /// Create a copy with optional parameter overrides
  HSVColor copyWith({double? hue, double? saturation, double? value}) {
    return HSVColor(
      hue: hue ?? this.hue,
      saturation: saturation ?? this.saturation,
      value: value ?? this.value,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HSVColor &&
        (hue - other.hue).abs() < 0.001 &&
        (saturation - other.saturation).abs() < 0.001 &&
        (value - other.value).abs() < 0.001;
  }

  @override
  int get hashCode => Object.hash(
    (hue * 1000).round(),
    (saturation * 1000).round(),
    (value * 1000).round(),
  );

  @override
  String toString() {
    return 'HSVColor(hue: ${hue.toStringAsFixed(1)}, '
        'saturation: ${saturation.toStringAsFixed(3)}, '
        'value: ${value.toStringAsFixed(3)})';
  }

  /// Convert to a human-readable description
  String get description {
    final brightness = value > 0.7
        ? 'bright'
        : value < 0.3
        ? 'dark'
        : 'medium';
    final saturationLevel = saturation > 0.7
        ? 'vivid'
        : saturation > 0.3
        ? 'moderate'
        : 'muted';

    if (isGrayscale) {
      return '$brightness gray';
    }

    String colorName;
    if (hue >= 0 && hue < 30)
      colorName = 'red';
    else if (hue < 60)
      colorName = 'orange';
    else if (hue < 120)
      colorName = 'yellow';
    else if (hue < 180)
      colorName = 'green';
    else if (hue < 240)
      colorName = 'cyan';
    else if (hue < 300)
      colorName = 'blue';
    else if (hue < 330)
      colorName = 'purple';
    else
      colorName = 'red';

    return '$brightness $saturationLevel $colorName';
  }
}
