import 'package:flutter/material.dart';

/// Represents the 6 colors on a Rubik's cube
enum CubeColor {
  white,
  yellow,
  red,
  orange,
  blue,
  green;

  /// Get the Flutter Color representation
  Color get color {
    switch (this) {
      case CubeColor.white:
        return Colors.white;
      case CubeColor.yellow:
        return Colors.yellow[700]!;
      case CubeColor.red:
        return Colors.red[700]!;
      case CubeColor.orange:
        return Colors.orange[700]!;
      case CubeColor.blue:
        return Colors.blue[700]!;
      case CubeColor.green:
        return Colors.green[700]!;
    }
  }

  /// Get HSV color range for detection
  HSVRange get hsvRange {
    switch (this) {
      case CubeColor.white:
        return HSVRange(
          hMin: 0,
          hMax: 360,
          sMin: 0,
          sMax: 0.2,
          vMin: 0.8,
          vMax: 1.0,
        );
      case CubeColor.yellow:
        return HSVRange(
          hMin: 40,
          hMax: 65,
          sMin: 0.4,
          sMax: 1.0,
          vMin: 0.6,
          vMax: 1.0,
        );
      case CubeColor.orange:
        return HSVRange(
          hMin: 10,
          hMax: 25,
          sMin: 0.4,
          sMax: 1.0,
          vMin: 0.3,
          vMax: 1.0,
        );
      case CubeColor.red:
        return HSVRange(
          hMin: 345,
          hMax: 10,
          sMin: 0.5,
          sMax: 1.0,
          vMin: 0.2,
          vMax: 1.0,
        );
      case CubeColor.blue:
        return HSVRange(
          hMin: 200,
          hMax: 240,
          sMin: 0.5,
          sMax: 1.0,
          vMin: 0.2,
          vMax: 1.0,
        );
      case CubeColor.green:
        return HSVRange(
          hMin: 100,
          hMax: 140,
          sMin: 0.5,
          sMax: 1.0,
          vMin: 0.2,
          vMax: 1.0,
        );
    }
  }

  /// Get single character representation for Kociemba notation
  String get notation {
    switch (this) {
      case CubeColor.white:
        return 'W';
      case CubeColor.yellow:
        return 'Y';
      case CubeColor.red:
        return 'R';
      case CubeColor.orange:
        return 'O';
      case CubeColor.blue:
        return 'B';
      case CubeColor.green:
        return 'G';
    }
  }
}

/// HSV color range for detection
class HSVRange {
  final double hMin;
  final double hMax;
  final double sMin;
  final double sMax;
  final double vMin;
  final double vMax;

  HSVRange({
    required this.hMin,
    required this.hMax,
    required this.sMin,
    required this.sMax,
    required this.vMin,
    required this.vMax,
  });

  /// Check if HSV values fall within this range
  bool contains(double h, double s, double v) {
    // Handle red wrap-around (345-360 and 0-10)
    bool hInRange;
    if (hMax < hMin) {
      hInRange = h >= hMin || h <= hMax;
    } else {
      hInRange = h >= hMin && h <= hMax;
    }

    return hInRange && s >= sMin && s <= sMax && v >= vMin && v <= vMax;
  }
}
