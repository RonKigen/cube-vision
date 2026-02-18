import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';

/// Flutter bridge to native TFLite YOLO cube detector.
///
/// Architecture:
///   Flutter Camera → MethodChannel("cube_detector") → Kotlin → JNI → C++ TFLite
///
/// Usage:
///   final detector = CubeDetectorChannel();
///   await detector.init();
///   cameraController.startImageStream((image) async {
///     final boxes = await detector.detect(image);
///     // Draw bounding boxes on overlay
///   });
///   detector.release();
class CubeDetectorChannel {
  static const _channel = MethodChannel('cube_detector');
  bool _initialized = false;

  bool get isInitialized => _initialized;

  /// Initialize the TFLite model (call once on startup).
  /// Copies model from assets → internal storage, loads into TFLite C API.
  Future<bool> init() async {
    if (_initialized) return true;

    try {
      final result = await _channel.invokeMethod<bool>('init');
      _initialized = result ?? false;
      return _initialized;
    } on PlatformException catch (e) {
      print('CubeDetector init failed: ${e.message}');
      return false;
    }
  }

  /// Run YOLO detection on a camera frame.
  /// Returns list of bounding boxes with confidence scores.
  ///
  /// Each detection: { x, y, w, h, confidence }
  /// All values normalized 0.0-1.0 relative to frame size.
  Future<List<CubeDetection>> detect(CameraImage image) async {
    if (!_initialized) return [];

    try {
      // Extract YUV planes from camera image
      final yPlane = image.planes[0];
      final uPlane = image.planes[1];
      final vPlane = image.planes[2];

      final result = await _channel.invokeMethod<List<dynamic>>('detect', {
        'yPlane': Uint8List.fromList(yPlane.bytes),
        'uPlane': Uint8List.fromList(uPlane.bytes),
        'vPlane': Uint8List.fromList(vPlane.bytes),
        'width': image.width,
        'height': image.height,
        'yRowStride': yPlane.bytesPerRow,
        'uvRowStride': uPlane.bytesPerRow,
        'uvPixelStride': uPlane.bytesPerPixel ?? 1,
      });

      if (result == null) return [];

      return result.map((det) {
        final map = Map<String, dynamic>.from(det as Map);
        return CubeDetection(
          x: (map['x'] as num).toDouble(),
          y: (map['y'] as num).toDouble(),
          w: (map['w'] as num).toDouble(),
          h: (map['h'] as num).toDouble(),
          confidence: (map['confidence'] as num).toDouble(),
        );
      }).toList();
    } on PlatformException catch (e) {
      print('CubeDetector detect error: ${e.message}');
      return [];
    }
  }

  /// Run YOLO detection on a captured JPEG image file.
  /// Returns list of bounding boxes with confidence scores.
  ///
  /// This method is optimized for photo capture workflow (JPEG files)
  /// while [detect] is for real-time camera frames (YUV format).
  ///
  /// Each detection: { x, y, w, h, confidence }
  /// All values normalized 0.0-1.0 relative to image size.
  Future<List<CubeDetection>> detectFromFile(String filePath) async {
    if (!_initialized) return [];

    try {
      final result = await _channel.invokeMethod<List<dynamic>>(
        'detectFromFile',
        {'filePath': filePath},
      );

      if (result == null) return [];

      return result.map((det) {
        final map = Map<String, dynamic>.from(det as Map);
        return CubeDetection(
          x: (map['x'] as num).toDouble(),
          y: (map['y'] as num).toDouble(),
          w: (map['w'] as num).toDouble(),
          h: (map['h'] as num).toDouble(),
          confidence: (map['confidence'] as num).toDouble(),
        );
      }).toList();
    } on PlatformException catch (e) {
      print('CubeDetector detectFromFile error: ${e.message}');
      return [];
    }
  }

  /// Detect 9 sticker colors using full OpenCV pipeline.
  ///
  /// Pipeline:
  /// 1. YOLO detects cube face bounding box
  /// 2. OpenCV crops to detected region
  /// 3. Apply perspective correction
  /// 4. Split into 3x3 grid
  /// 5. Detect color for each cell using HSV thresholds
  ///
  /// Returns List<String> of 9 color codes:
  /// - "W" = White
  /// - "R" = Red
  /// - "O" = Orange
  /// - "Y" = Yellow
  /// - "G" = Green
  /// - "B" = Blue
  ///
  /// Colors are returned in row-major order:
  /// [0][1][2]
  /// [3][4][5]
  /// [6][7][8]
  Future<List<String>?> detectColorsWithOpenCV(String imagePath) async {
    if (!_initialized) {
      print('CubeDetector not initialized');
      return null;
    }

    try {
      final result = await _channel.invokeMethod<List<dynamic>>(
        'detectColorsWithOpenCV',
        {'imagePath': imagePath},
      );

      if (result == null) {
        print('OpenCV detection returned null');
        return null;
      }

      return result.map((color) => color.toString()).toList();
    } on PlatformException catch (e) {
      print('OpenCV detection error: ${e.message}');
      return null;
    }
  }

  /// Release TFLite resources.
  Future<void> release() async {
    if (!_initialized) return;
    try {
      await _channel.invokeMethod('release');
      _initialized = false;
    } on PlatformException catch (e) {
      print('CubeDetector release error: ${e.message}');
    }
  }
}

/// A single YOLO detection result.
class CubeDetection {
  /// Center X (normalized 0.0-1.0)
  final double x;

  /// Center Y (normalized 0.0-1.0)
  final double y;

  /// Width (normalized 0.0-1.0)
  final double w;

  /// Height (normalized 0.0-1.0)
  final double h;

  /// Detection confidence (0.0-1.0)
  final double confidence;

  const CubeDetection({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.confidence,
  });

  /// Convert to pixel coordinates given frame dimensions
  ({double left, double top, double width, double height}) toPixels(
    double frameWidth,
    double frameHeight,
  ) {
    return (
      left: (x - w / 2) * frameWidth,
      top: (y - h / 2) * frameHeight,
      width: w * frameWidth,
      height: h * frameHeight,
    );
  }

  @override
  String toString() =>
      'CubeDetection(x=$x, y=$y, w=$w, h=$h, conf=${confidence.toStringAsFixed(2)})';
}
