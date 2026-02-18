import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import '../models/cube_state.dart';
import '../models/detected_sticker.dart';
import 'cube_detector_channel.dart';

/// Service for scanning Rubik's cube faces using camera
class CubeScannerService {
  CameraController? _controller;
  CubeDetectorChannel? _detector;
  bool _isScanning = false;
  bool _detectorInitialized = false;

  /// Initialize camera and TFLite detector
  Future<void> initCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      throw Exception('No cameras available');
    }

    _controller = CameraController(
      cameras.first,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    await _controller!.initialize();

    // Initialize YOLO detector
    _detector = CubeDetectorChannel();
    _detectorInitialized = await _detector!.init();

    if (_detectorInitialized) {
      debugPrint(
        '[CubeScannerService] TFLite YOLO detector initialized successfully',
      );
    } else {
      debugPrint(
        '[CubeScannerService] WARNING: TFLite detector failed to initialize',
      );
    }
  }

  /// Dispose camera and detector resources
  Future<void> dispose() async {
    await _detector?.release();
    _detector = null;
    _detectorInitialized = false;

    await _controller?.dispose();
    _controller = null;
  }

  CameraController? get controller => _controller;
  bool get isInitialized => _controller?.value.isInitialized ?? false;
  bool get isDetectorReady => _detectorInitialized;
  bool get isScanning => _isScanning;

  /// Scan a single face of the cube
  Future<ScannedFace?> scanFace(CubeFace face) async {
    if (!isInitialized || _isScanning) {
      debugPrint(
        '[CubeScannerService] scanFace blocked: isInit=$isInitialized isScanning=$_isScanning',
      );
      return null;
    }

    try {
      _isScanning = true;
      debugPrint(
        '[CubeScannerService] 📸 Starting scan for face: ${face.name}',
      );
      debugPrint(
        '[CubeScannerService] YOLO detector ready: $_detectorInitialized',
      );

      // Capture image
      final image = await _controller!.takePicture();
      debugPrint('[CubeScannerService] ✅ Photo captured: ${image.path}');

      // Process image to detect stickers
      final stickers = await _processImage(image.path, face);
      debugPrint('[CubeScannerService] ✅ Detected ${stickers.length} stickers');

      return ScannedFace(
        stickers: stickers,
        timestamp: DateTime.now(),
        imagePath: image.path,
      );
    } catch (e) {
      debugPrint('[CubeScannerService] ❌ Error scanning face: $e');
      return null;
    } finally {
      _isScanning = false;
    }
  }

  /// Detect colors from an image file (for auto-detection)
  /// Returns list of 9 color codes (W/R/O/Y/G/B) or null if detection fails
  Future<List<String>?> detectColorsFromImage(String imagePath) async {
    if (!_detectorInitialized || _detector == null) {
      return null;
    }

    try {
      return await _detector!.detectColorsWithOpenCV(imagePath);
    } catch (e) {
      debugPrint('[CubeScannerService] Detection error: $e');
      return null;
    }
  }

  /// Process captured image to detect stickers using OpenCV
  Future<List<DetectedSticker>> _processImage(
    String imagePath,
    CubeFace face,
  ) async {
    try {
      // Use OpenCV full pipeline: YOLO + perspective correction + HSV color detection
      if (_detectorInitialized && _detector != null) {
        debugPrint(
          '[CubeScannerService] 🚀 Running OpenCV pipeline on $imagePath',
        );

        final colors = await _detector!.detectColorsWithOpenCV(imagePath);

        if (colors != null && colors.length == 9) {
          debugPrint(
            '[CubeScannerService] ✅ OpenCV detected colors: ${colors.join("")}',
          );

          // Convert color codes to DetectedSticker objects with HSV values
          final stickers = <DetectedSticker>[];
          for (int i = 0; i < 9; i++) {
            final row = i ~/ 3;
            final col = i % 3;
            final colorCode = colors[i];

            // Map color codes to approximate HSV values for compatibility
            final hsvData = _colorCodeToHSV(colorCode);

            final sticker = DetectedSticker(
              row: row,
              col: col,
              hue: hsvData.hue,
              saturation: hsvData.saturation,
              value: hsvData.value,
            );

            // Log center sticker for debugging
            if (row == 1 && col == 1) {
              debugPrint(
                '[CubeScannerService] 🎯 CENTER of ${face.name}: $colorCode '
                '(H=${hsvData.hue.toStringAsFixed(1)}° '
                'S=${(hsvData.saturation * 100).toStringAsFixed(1)}% '
                'V=${(hsvData.value * 100).toStringAsFixed(1)}%)',
              );
            }

            stickers.add(sticker);
          }

          return stickers;
        } else {
          debugPrint('[CubeScannerService] ⚠️ OpenCV returned invalid data');
        }
      }

      // Fallback: return error state
      debugPrint('[CubeScannerService] ❌ OpenCV detection failed');
      throw Exception('OpenCV color detection failed');
    } catch (e) {
      debugPrint('[CubeScannerService] Error processing image: $e');
      // Return placeholder data on error
      final stickers = <DetectedSticker>[];
      for (int row = 0; row < 3; row++) {
        for (int col = 0; col < 3; col++) {
          stickers.add(
            DetectedSticker(
              row: row,
              col: col,
              hue: 0,
              saturation: 0,
              value: 0,
            ),
          );
        }
      }
      return stickers;
    }
  }

  /// Map OpenCV color codes to approximate HSV values
  /// This maintains compatibility with existing color classification system
  ({double hue, double saturation, double value}) _colorCodeToHSV(
    String colorCode,
  ) {
    switch (colorCode) {
      case 'W': // White
        return (hue: 0.0, saturation: 0.0, value: 0.95);
      case 'R': // Red
        return (hue: 0.0, saturation: 0.8, value: 0.8);
      case 'O': // Orange
        return (hue: 20.0, saturation: 0.85, value: 0.85);
      case 'Y': // Yellow
        return (hue: 60.0, saturation: 0.8, value: 0.9);
      case 'G': // Green
        return (hue: 120.0, saturation: 0.7, value: 0.7);
      case 'B': // Blue
        return (hue: 210.0, saturation: 0.75, value: 0.7);
      default:
        return (hue: 0.0, saturation: 0.0, value: 0.0);
    }
  }

  /// Detect the cube grid region in the image
  Future<Rect> _detectCubeGrid(
    ByteData imageData,
    int width,
    int height,
  ) async {
    // Production grid detection using edge detection and contour analysis

    // Convert to grayscale for edge detection
    final grayPixels = <int>[];
    for (int i = 0; i < imageData.lengthInBytes; i += 4) {
      final r = imageData.getUint8(i);
      final g = imageData.getUint8(i + 1);
      final b = imageData.getUint8(i + 2);
      final gray = (0.299 * r + 0.587 * g + 0.114 * b).round();
      grayPixels.add(gray);
    }

    // Apply Sobel edge detection
    final edges = _applySobelEdgeDetection(grayPixels, width, height);

    // Find largest rectangular contour (cube face)
    final contours = _findRectangularContours(edges, width, height);

    if (contours.isNotEmpty) {
      // Return the largest detected rectangular region
      return contours.first;
    }

    // Fallback: use center region if no grid detected
    final centerSize = (width * 0.6).round();
    final left = (width - centerSize) / 2;
    final top = (height - centerSize) / 2;

    return Rect.fromLTWH(
      left,
      top,
      centerSize.toDouble(),
      centerSize.toDouble(),
    );
  }

  /// Get specific sticker region within the grid
  Rect _getStickerRegion(Rect gridRegion, int row, int col) {
    const margin = 0.1; // 10% margin between stickers
    final stickerWidth = gridRegion.width / 3;
    final stickerHeight = gridRegion.height / 3;

    final left =
        gridRegion.left + (col * stickerWidth) + (stickerWidth * margin);
    final top =
        gridRegion.top + (row * stickerHeight) + (stickerHeight * margin);
    final width = stickerWidth * (1 - 2 * margin);
    final height = stickerHeight * (1 - 2 * margin);

    return Rect.fromLTWH(left, top, width, height);
  }

  /// Analyze color in a specific region
  Future<({double hue, double saturation, double value})> _analyzeRegionColor(
    ByteData imageData,
    int imageWidth,
    int imageHeight,
    Rect region,
  ) async {
    final samples = <Color>[];

    // Sample colors from the region
    for (int y = region.top.round(); y < region.bottom.round(); y += 2) {
      for (int x = region.left.round(); x < region.right.round(); x += 2) {
        if (x >= 0 && x < imageWidth && y >= 0 && y < imageHeight) {
          final pixelIndex = (y * imageWidth + x) * 4;
          final r = imageData.getUint8(pixelIndex);
          final g = imageData.getUint8(pixelIndex + 1);
          final b = imageData.getUint8(pixelIndex + 2);
          samples.add(Color.fromARGB(255, r, g, b));
        }
      }
    }

    if (samples.isEmpty) {
      return (hue: 0.0, saturation: 0.0, value: 0.0);
    }

    // Calculate average HSV values
    double totalHue = 0, totalSaturation = 0, totalValue = 0;
    int validSamples = 0;

    for (final color in samples) {
      final hsv = HSVColor.fromColor(color);
      totalHue += hsv.hue;
      totalSaturation += hsv.saturation;
      totalValue += hsv.value;
      validSamples++;
    }

    return (
      hue: totalHue / validSamples,
      saturation: totalSaturation / validSamples,
      value: totalValue / validSamples,
    );
  }

  /// Apply Sobel edge detection
  List<int> _applySobelEdgeDetection(
    List<int> grayPixels,
    int width,
    int height,
  ) {
    final edges = List<int>.filled(grayPixels.length, 0);

    // Sobel kernels
    const sobelX = [-1, 0, 1, -2, 0, 2, -1, 0, 1];
    const sobelY = [-1, -2, -1, 0, 0, 0, 1, 2, 1];

    for (int y = 1; y < height - 1; y++) {
      for (int x = 1; x < width - 1; x++) {
        int gx = 0, gy = 0;

        // Apply Sobel kernels
        for (int ky = -1; ky <= 1; ky++) {
          for (int kx = -1; kx <= 1; kx++) {
            final pixelIndex = (y + ky) * width + (x + kx);
            final kernelIndex = (ky + 1) * 3 + (kx + 1);
            final pixelValue = grayPixels[pixelIndex];

            gx += pixelValue * sobelX[kernelIndex];
            gy += pixelValue * sobelY[kernelIndex];
          }
        }

        final magnitude = sqrt(gx * gx + gy * gy).round();
        edges[y * width + x] = magnitude.clamp(0, 255);
      }
    }

    return edges;
  }

  /// Find rectangular contours in edge image
  List<Rect> _findRectangularContours(List<int> edges, int width, int height) {
    // Simplified contour detection - find largest connected rectangular region
    final contours = <Rect>[];

    // Threshold for edge detection
    const threshold = 100;

    // Find potential rectangular regions using sliding window
    for (int y = height ~/ 4; y < 3 * height ~/ 4; y += 10) {
      for (int x = width ~/ 4; x < 3 * width ~/ 4; x += 10) {
        final regionSize = (width * 0.4).round();

        // Check if this region has good edge density (indicating a cube face)
        int edgeCount = 0;
        int totalPixels = 0;

        for (int dy = 0; dy < regionSize && y + dy < height; dy++) {
          for (int dx = 0; dx < regionSize && x + dx < width; dx++) {
            final pixelIndex = (y + dy) * width + (x + dx);
            if (edges[pixelIndex] > threshold) {
              edgeCount++;
            }
            totalPixels++;
          }
        }

        final edgeDensity = edgeCount / totalPixels;

        // If region has good edge density, consider it a cube face candidate
        if (edgeDensity > 0.1 && edgeDensity < 0.4) {
          contours.add(
            Rect.fromLTWH(
              x.toDouble(),
              y.toDouble(),
              regionSize.toDouble(),
              regionSize.toDouble(),
            ),
          );
        }
      }
    }

    // Sort by size (largest first)
    contours.sort((a, b) => (b.width * b.height).compareTo(a.width * a.height));

    return contours;
  }

  /// Stream camera preview frames for real-time detection
  Stream<ScannedFace> streamFaceDetection(CubeFace face) async* {
    if (!isInitialized) {
      return;
    }

    // Production implementation: real-time streaming detection
    final streamController = StreamController<ScannedFace>();

    try {
      // Control processing rate (process every 5th frame to avoid overload)
      int frameCounter = 0;
      bool isProcessing = false;

      await _controller!.startImageStream((CameraImage cameraImage) async {
        frameCounter++;

        // Skip frames if still processing or not the right interval
        if (isProcessing || frameCounter % 5 != 0) {
          return;
        }

        isProcessing = true;

        try {
          // Convert camera image to processable format
          final stickers = await _processCameraImage(cameraImage, face);

          if (stickers.isNotEmpty) {
            final scannedFace = ScannedFace(
              stickers: stickers,
              timestamp: DateTime.now(),
            );
            streamController.add(scannedFace);
          }
        } catch (e) {
          debugPrint('Error processing camera frame: $e');
        } finally {
          isProcessing = false;
        }

        // Add small delay to prevent overwhelming the processor
        await Future.delayed(const Duration(milliseconds: 100));
      });

      yield* streamController.stream;
    } catch (e) {
      debugPrint('Error in streaming detection: $e');
    } finally {
      await streamController.close();
    }
  }

  /// Process camera image for real-time detection
  Future<List<DetectedSticker>> _processCameraImage(
    CameraImage cameraImage,
    CubeFace face,
  ) async {
    try {
      // PRODUCTION: Use YOLO detector to find cube faces
      if (_detectorInitialized && _detector != null) {
        debugPrint(
          '[CubeScannerService] Running YOLO detection on frame ${cameraImage.width}x${cameraImage.height}',
        );
        final detections = await _detector!.detect(cameraImage);

        if (detections.isNotEmpty) {
          debugPrint(
            '[CubeScannerService] Found ${detections.length} cube face(s)',
          );
          // Use the highest confidence detection
          final bestDetection = detections.reduce(
            (a, b) => a.confidence > b.confidence ? a : b,
          );
          debugPrint(
            '[CubeScannerService] Best detection: conf=${bestDetection.confidence.toStringAsFixed(2)}, box=(${bestDetection.x.toStringAsFixed(2)}, ${bestDetection.y.toStringAsFixed(2)}, ${bestDetection.w.toStringAsFixed(2)}, ${bestDetection.h.toStringAsFixed(2)})',
          );

          // Convert detection to grid region
          final gridRegion = Rect.fromCenter(
            center: Offset(
              bestDetection.x * cameraImage.width,
              bestDetection.y * cameraImage.height,
            ),
            width: bestDetection.w * cameraImage.width,
            height: bestDetection.h * cameraImage.height,
          );

          // Extract colors from detected cube region
          return await _extractStickersFromRegion(cameraImage, gridRegion);
        } else {
          debugPrint('[CubeScannerService] No cube faces detected in frame');
        }
      }

      // Fallback: manual edge detection if YOLO fails
      debugPrint('[CubeScannerService] Using fallback manual detection');
      final rgbData = await _convertCameraImageToRGB(cameraImage);
      final byteData = ByteData.sublistView(Uint8List.fromList(rgbData));
      final gridRegion = await _detectCubeGrid(
        byteData,
        cameraImage.width,
        cameraImage.height,
      );

      // Extract sticker colors from the grid
      final stickers = <DetectedSticker>[];

      for (int row = 0; row < 3; row++) {
        for (int col = 0; col < 3; col++) {
          final stickerRegion = _getStickerRegion(gridRegion, row, col);

          // Quick color analysis for real-time processing
          final colorData = await _quickColorAnalysis(
            byteData,
            cameraImage.width,
            cameraImage.height,
            stickerRegion,
          );

          stickers.add(
            DetectedSticker(
              row: row,
              col: col,
              hue: colorData.hue,
              saturation: colorData.saturation,
              value: colorData.value,
            ),
          );
        }
      }

      return stickers;
    } catch (e) {
      debugPrint('Error processing camera image: $e');
      return [];
    }
  }

  /// Extract 3x3 sticker grid from detected cube region
  Future<List<DetectedSticker>> _extractStickersFromRegion(
    CameraImage cameraImage,
    Rect gridRegion,
  ) async {
    final rgbData = await _convertCameraImageToRGB(cameraImage);
    final byteData = ByteData.sublistView(Uint8List.fromList(rgbData));

    final stickers = <DetectedSticker>[];

    for (int row = 0; row < 3; row++) {
      for (int col = 0; col < 3; col++) {
        final stickerRegion = _getStickerRegion(gridRegion, row, col);

        final colorData = await _quickColorAnalysis(
          byteData,
          cameraImage.width,
          cameraImage.height,
          stickerRegion,
        );

        stickers.add(
          DetectedSticker(
            row: row,
            col: col,
            hue: colorData.hue,
            saturation: colorData.saturation,
            value: colorData.value,
          ),
        );
      }
    }

    return stickers;
  }

  /// Convert CameraImage to RGB data
  Future<List<int>> _convertCameraImageToRGB(CameraImage cameraImage) async {
    if (cameraImage.format.group == ImageFormatGroup.yuv420) {
      return _convertYUV420ToRGB(cameraImage);
    } else if (cameraImage.format.group == ImageFormatGroup.nv21) {
      return _convertNV21ToRGB(cameraImage);
    } else {
      throw UnsupportedError(
        'Camera format not supported: ${cameraImage.format.group}',
      );
    }
  }

  /// Convert YUV420 to RGB
  List<int> _convertYUV420ToRGB(CameraImage cameraImage) {
    final yPlane = cameraImage.planes[0];
    final uPlane = cameraImage.planes[1];
    final vPlane = cameraImage.planes[2];

    final rgbData = <int>[];

    for (int y = 0; y < cameraImage.height; y++) {
      for (int x = 0; x < cameraImage.width; x++) {
        final yIndex = y * yPlane.bytesPerRow + x;
        final uvIndex = (y ~/ 2) * uPlane.bytesPerRow + (x ~/ 2);

        if (yIndex < yPlane.bytes.length &&
            uvIndex < uPlane.bytes.length &&
            uvIndex < vPlane.bytes.length) {
          final yValue = yPlane.bytes[yIndex];
          final uValue = uPlane.bytes[uvIndex] - 128;
          final vValue = vPlane.bytes[uvIndex] - 128;

          // YUV to RGB conversion
          int r = (yValue + 1.402 * vValue).round().clamp(0, 255);
          int g = (yValue - 0.344 * uValue - 0.714 * vValue).round().clamp(
            0,
            255,
          );
          int b = (yValue + 1.772 * uValue).round().clamp(0, 255);

          rgbData.addAll([r, g, b, 255]); // RGBA format
        }
      }
    }

    return rgbData;
  }

  /// Convert NV21 to RGB
  List<int> _convertNV21ToRGB(CameraImage cameraImage) {
    final yPlane = cameraImage.planes[0];
    final uvPlane = cameraImage.planes[1];

    final rgbData = <int>[];

    for (int y = 0; y < cameraImage.height; y++) {
      for (int x = 0; x < cameraImage.width; x++) {
        final yIndex = y * cameraImage.width + x;
        final uvIndex = (y ~/ 2) * cameraImage.width + (x ~/ 2) * 2;

        if (yIndex < yPlane.bytes.length &&
            uvIndex + 1 < uvPlane.bytes.length) {
          final yValue = yPlane.bytes[yIndex];
          final vValue = uvPlane.bytes[uvIndex] - 128;
          final uValue = uvPlane.bytes[uvIndex + 1] - 128;

          // YUV to RGB conversion
          int r = (yValue + 1.402 * vValue).round().clamp(0, 255);
          int g = (yValue - 0.344 * uValue - 0.714 * vValue).round().clamp(
            0,
            255,
          );
          int b = (yValue + 1.772 * uValue).round().clamp(0, 255);

          rgbData.addAll([r, g, b, 255]); // RGBA format
        }
      }
    }

    return rgbData;
  }

  /// Quick color analysis optimized for real-time processing
  Future<({double hue, double saturation, double value})> _quickColorAnalysis(
    ByteData imageData,
    int imageWidth,
    int imageHeight,
    Rect region,
  ) async {
    // Sample fewer points for faster processing
    final samples = <Color>[];
    const sampleStep = 4; // Sample every 4th pixel

    for (
      int y = region.top.round();
      y < region.bottom.round();
      y += sampleStep
    ) {
      for (
        int x = region.left.round();
        x < region.right.round();
        x += sampleStep
      ) {
        if (x >= 0 && x < imageWidth && y >= 0 && y < imageHeight) {
          final pixelIndex = (y * imageWidth + x) * 4;
          if (pixelIndex + 2 < imageData.lengthInBytes) {
            final r = imageData.getUint8(pixelIndex);
            final g = imageData.getUint8(pixelIndex + 1);
            final b = imageData.getUint8(pixelIndex + 2);
            samples.add(Color.fromARGB(255, r, g, b));
          }
        }
      }
    }

    if (samples.isEmpty) {
      return (hue: 0.0, saturation: 0.0, value: 0.0);
    }

    // Calculate median HSV values for more stable detection
    final hues = <double>[];
    final saturations = <double>[];
    final values = <double>[];

    for (final color in samples) {
      final hsv = HSVColor.fromColor(color);
      hues.add(hsv.hue);
      saturations.add(hsv.saturation);
      values.add(hsv.value);
    }

    hues.sort();
    saturations.sort();
    values.sort();

    final medianIndex = samples.length ~/ 2;

    return (
      hue: hues[medianIndex],
      saturation: saturations[medianIndex],
      value: values[medianIndex],
    );
  }
}
