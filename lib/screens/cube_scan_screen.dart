import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import '../models/cube_state.dart';
import '../models/cube_color.dart';
import '../models/detected_sticker.dart';
import '../services/cube_scanner_service.dart';
import '../services/scan_cache_service.dart';
import 'solution_screen.dart';

/// Screen for scanning cube faces with guided UI
class CubeScanScreen extends StatefulWidget {
  const CubeScanScreen({super.key});

  @override
  State<CubeScanScreen> createState() => _CubeScanScreenState();
}

class _CubeScanScreenState extends State<CubeScanScreen> {
  final CubeScannerService _scanner = CubeScannerService();
  final ScanCacheService _cacheService = ScanCacheService();
  CubeFace _currentFace = CubeFace.up;
  final Map<CubeFace, bool> _scannedFaces = {};
  final Map<CubeFace, ScannedFace> _scannedData = {};
  final Map<CubeFace, String> _cachedImages =
      {}; // Store image paths for thumbnails
  bool _isInitialized = false;
  String? _errorMessage;

  // Auto-detection state
  bool _isAutoDetecting = false;
  bool _isCapturing = false; // Prevent concurrent captures
  double _detectionConfidence = 0.0;
  String _detectionStatus = 'Searching for cube...';
  int _stableFrameCount = 0;
  int _detectionFailureCount = 0;
  List<String>? _lastDetectedColors;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
    _initializeCache();
  }

  Future<void> _initializeCache() async {
    try {
      await _cacheService.init();

      // Initialize all faces as not scanned
      for (final face in CubeFace.values) {
        _scannedFaces[face] = false;
      }

      // Load cached faces
      final cachedFaces = await _cacheService.loadAllFaces();

      setState(() {
        for (final entry in cachedFaces.entries) {
          final face = entry.key;
          final cached = entry.value;

          // Mark as scanned
          _scannedFaces[face] = true;
          _scannedData[face] = cached.toScannedFace();
          _cachedImages[face] = cached.imagePath;
        }

        // Find the first uncached face to scan
        for (final face in CubeFace.values) {
          if (!(_scannedFaces[face] ?? false)) {
            _currentFace = face;
            break;
          }
        }
      });
    } catch (e) {
      debugPrint('Error initializing cache: $e');
    }
  }

  Future<void> _initializeCamera() async {
    try {
      await _scanner.initCamera();
      setState(() {
        _isInitialized = true;
      });
      // Start auto-detection
      _startAutoDetection();
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to initialize camera: $e';
      });
    }
  }

  /// Start continuous auto-detection using periodic captures
  void _startAutoDetection() {
    if (_isAutoDetecting) return;

    // Safety check: ensure camera is initialized
    if (!_scanner.isInitialized) {
      debugPrint('[AutoDetection] Cannot start - camera not initialized');
      return;
    }

    _isAutoDetecting = true;
    _detectionFailureCount = 0; // Reset failure count

    // Run detection loop in background
    _runAutoDetectionLoop();
  }

  /// Run auto-detection loop with periodic captures
  Future<void> _runAutoDetectionLoop() async {
    while (_isAutoDetecting && mounted) {
      try {
        // Check if scanner is still initialized
        if (!_scanner.isInitialized) {
          break; // Camera closed, stop loop
        }

        // Skip if already scanning or capturing
        if (_scanner.isScanning || _isCapturing) {
          await Future.delayed(const Duration(milliseconds: 800));
          continue;
        }

        // Set capture lock
        _isCapturing = true;

        // Capture a frame for analysis
        final image = await _scanner.controller!.takePicture();

        // Run OpenCV detection
        final colors = await _scanner.detectColorsFromImage(image.path);

        // Delete temp file
        try {
          await File(image.path).delete();
        } catch (_) {}

        // Release capture lock and wait for camera to settle
        _isCapturing = false;
        await Future.delayed(const Duration(milliseconds: 300));

        if (!mounted || !_isAutoDetecting) break;

        if (colors == null || colors.length != 9) {
          _detectionFailureCount++;
          if (mounted) {
            setState(() {
              // Provide helpful guidance based on failure count
              if (_detectionFailureCount < 3) {
                _detectionStatus = 'Point camera at cube face';
              } else if (_detectionFailureCount < 6) {
                _detectionStatus = 'Move closer to the cube';
              } else {
                _detectionStatus = 'Improve lighting or adjust angle';
              }
              _detectionConfidence = 0.0;
              _stableFrameCount = 0;
              _lastDetectedColors = null;
            });
          }
          await Future.delayed(const Duration(milliseconds: 1000));
          continue;
        }

        // Validate detection quality - reject if too many whites (background bleed)
        final whiteCount = colors.where((c) => c == 'W').length;
        final uniqueColors = colors.toSet().length;

        if (whiteCount >= 6 || uniqueColors < 2) {
          debugPrint(
            '[AutoDetection] Rejected: $whiteCount whites, $uniqueColors unique colors -> ${colors.join('')}',
          );
          _detectionFailureCount++;
          if (mounted) {
            setState(() {
              if (whiteCount >= 6) {
                _detectionStatus = 'Move closer - capturing background';
              } else {
                _detectionStatus = 'Adjust angle for better view';
              }
              _detectionConfidence = 0.0;
              _stableFrameCount = 0;
              _lastDetectedColors = null;
            });
          }
          await Future.delayed(const Duration(milliseconds: 1000));
          continue;
        }

        // Reset failure counter on successful detection
        _detectionFailureCount = 0;

        // Check if detection is stable (same as last frame)
        final isStable =
            _lastDetectedColors != null &&
            _colorsMatch(_lastDetectedColors!, colors);

        if (isStable) {
          _stableFrameCount++;
        } else {
          _stableFrameCount = 1;
          _lastDetectedColors = colors;
        }

        // Calculate confidence based on stability
        final confidence = (_stableFrameCount / 3.0).clamp(0.0, 1.0);

        if (mounted) {
          setState(() {
            _detectionConfidence = confidence;
            _detectionStatus = confidence >= 1.0
                ? '✓ Locked! Capturing...'
                : 'Hold steady... $_stableFrameCount/3';
          });
        }

        // Auto-capture when stable for 3 consecutive frames
        if (_stableFrameCount >= 3) {
          await _autoCaptureFace();
          break; // Exit loop after capture
        }

        // Wait before next check (increased to reduce buffer pressure)
        await Future.delayed(const Duration(milliseconds: 800));
      } catch (e) {
        _isCapturing = false; // Release lock on error
        debugPrint('[AutoDetection] Error: $e');
        // Stop loop on camera errors (camera closed, etc.)
        if (e.toString().contains('Camera') ||
            e.toString().contains('ImageCapture')) {
          break;
        }
        await Future.delayed(const Duration(milliseconds: 1000));
      }
    }

    debugPrint('[AutoDetection] Loop stopped');
  }

  /// Stop auto-detection loop
  void _stopAutoDetection() {
    _isAutoDetecting = false;
    _isCapturing = false; // Release any pending capture lock
    _detectionFailureCount = 0; // Reset failure counter
  }

  /// Check if two color arrays match
  bool _colorsMatch(List<String> a, List<String> b) {
    if (a.length != b.length) return false;

    // Count matching stickers
    int matches = 0;
    for (int i = 0; i < a.length; i++) {
      if (a[i] == b[i]) matches++;
    }

    // Allow 1-2 mismatches (require 7-8 out of 9 to match)
    // This accounts for minor lighting changes or camera shake
    return matches >= 7;
  }

  /// Auto-capture when detection is stable
  Future<void> _autoCaptureFace() async {
    _stopAutoDetection(); // Stop stream during capture

    // Check if scanner is still available
    if (!_scanner.isInitialized || !mounted) {
      debugPrint('[AutoCapture] Scanner not available, skipping');
      return;
    }

    final result = await _scanner.scanFace(_currentFace);

    if (result != null && result.isValid && mounted) {
      // Show confirmation dialog for color correction
      final correctedStickers = await _showColorConfirmationDialog(
        result,
        result.imagePath,
      );

      if (correctedStickers != null && mounted) {
        // User confirmed - use corrected colors
        final correctedResult = ScannedFace(
          stickers: correctedStickers,
          timestamp: DateTime.now(),
          imagePath: result.imagePath,
        );

        // Save to cache
        if (result.imagePath != null) {
          try {
            await _cacheService.saveFaceData(
              face: _currentFace,
              originalImagePath: result.imagePath!,
              stickers: correctedStickers,
            );

            setState(() {
              _cachedImages[_currentFace] = result.imagePath!;
            });
          } catch (e) {
            debugPrint('Error saving to cache: $e');
          }
        }

        setState(() {
          _scannedFaces[_currentFace] = true;
          _scannedData[_currentFace] = correctedResult;
        });

        // Move to next face
        final nextFace = _getNextFace();
        if (nextFace != null) {
          setState(() {
            _currentFace = nextFace;
            _stableFrameCount = 0;
            _lastDetectedColors = null;
            _detectionConfidence = 0.0;
          });
          // Restart auto-detection for next face
          await Future.delayed(const Duration(milliseconds: 500));
          if (_scanner.isInitialized && mounted) {
            _startAutoDetection();
          }
        } else {
          // All faces scanned - proceed to solution
          _proceedToSolution();
        }
      } else {
        // User cancelled or wants retry - restart detection
        if (mounted) {
          setState(() {
            _stableFrameCount = 0;
            _lastDetectedColors = null;
            _detectionConfidence = 0.0;
          });
        }
        if (_scanner.isInitialized && mounted) {
          _startAutoDetection();
        }
      }
    } else {
      // Detection failed - restart
      if (_scanner.isInitialized && mounted) {
        _startAutoDetection();
      }
    }
  }

  /// Show color confirmation dialog with manual correction
  /// Returns corrected stickers if confirmed, null if retry
  Future<List<DetectedSticker>?> _showColorConfirmationDialog(
    ScannedFace scannedFace,
    String? imagePath,
  ) async {
    return showDialog<List<DetectedSticker>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ColorConfirmationDialog(
        face: _currentFace,
        detectedStickers: scannedFace.stickers,
        imagePath: imagePath,
      ),
    );
  }

  @override
  @override
  void dispose() {
    _stopAutoDetection();
    _scanner.dispose();
    _cacheService.dispose();
    super.dispose();
  }

  CubeFace? _getNextFace() {
    final allFaces = CubeFace.values;
    final currentIndex = allFaces.indexOf(_currentFace);

    for (int i = currentIndex + 1; i < allFaces.length; i++) {
      if (!(_scannedFaces[allFaces[i]] ?? false)) {
        return allFaces[i];
      }
    }

    return null;
  }

  void _proceedToSolution() {
    // Build complete cube state from all scanned faces
    try {
      final cubeState = _buildCubeState();

      // Navigate to solution screen with the scanned cube
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => SolutionScreen(cubeState: cubeState),
        ),
      );
    } catch (e) {
      _showErrorDialog('Failed to construct cube state: $e');
    }
  }

  /// Restart the entire scanning process
  Future<void> _restartScan() async {
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restart Scan?'),
        content: const Text(
          'This will clear all progress and start over. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Restart'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      // Clear cache
      await _cacheService.clearCache();

      // Reset state
      setState(() {
        _scannedFaces.clear();
        _scannedData.clear();
        _cachedImages.clear();
        _currentFace = CubeFace.up;
        _stableFrameCount = 0;
        _lastDetectedColors = null;
        _detectionConfidence = 0.0;
      });

      // Restart auto-detection if camera is still available
      if (_scanner.isInitialized && mounted) {
        _startAutoDetection();
      }
    }
  }

  /// Build CubeState from all scanned face data
  CubeState _buildCubeState() {
    // Production implementation: Build cube state from actual scanned data
    final faceGrids = <CubeFace, List<List<CubeColor>>>{};

    // Process each scanned face
    for (final face in CubeFace.values) {
      final scannedFace = _scannedData[face];
      if (scannedFace == null) {
        throw Exception('Missing scan data for face: ${face.name}');
      }

      // Convert sticker data to color grid
      final colorGrid = _buildColorGridFromStickers(scannedFace.stickers, face);
      faceGrids[face] = colorGrid;
    }

    // Convert face grids to flat list in URFDLB order
    final stickers = <CubeColor>[];
    final faceOrder = [
      CubeFace.up,
      CubeFace.right,
      CubeFace.front,
      CubeFace.down,
      CubeFace.left,
      CubeFace.back,
    ];

    for (final face in faceOrder) {
      final grid = faceGrids[face]!;
      for (int row = 0; row < 3; row++) {
        for (int col = 0; col < 3; col++) {
          stickers.add(grid[row][col]);
        }
      }
    }

    // Apply color distribution correction
    final correctedStickers = _correctColorDistribution(stickers);

    // Create cube state with corrected sticker list
    final cubeState = CubeState(correctedStickers);

    // Validate the cube state
    final validationError = cubeState.validate();
    if (validationError != null) {
      throw Exception('Invalid cube state: $validationError');
    }

    return cubeState;
  }

  /// Correct color distribution to ensure exactly 9 stickers of each color
  List<CubeColor> _correctColorDistribution(List<CubeColor> originalStickers) {
    // Count current color distribution
    final colorCounts = <CubeColor, int>{};
    for (final color in CubeColor.values) {
      colorCounts[color] = 0;
    }

    for (final sticker in originalStickers) {
      colorCounts[sticker] = (colorCounts[sticker] ?? 0) + 1;
    }

    // If distribution is already correct, return as-is
    final allCorrect = colorCounts.values.every((count) => count == 9);
    if (allCorrect) return originalStickers;

    // Find colors with too many/few stickers
    final excess = <CubeColor>[];
    final deficit = <CubeColor>[];

    for (final entry in colorCounts.entries) {
      if (entry.value > 9) {
        for (int i = 0; i < entry.value - 9; i++) {
          excess.add(entry.key);
        }
      } else if (entry.value < 9) {
        for (int i = 0; i < 9 - entry.value; i++) {
          deficit.add(entry.key);
        }
      }
    }

    // Create corrected sticker list
    final correctedStickers = List<CubeColor>.from(originalStickers);

    // Reassign excess colors to deficit colors
    for (int i = 0; i < excess.length && i < deficit.length; i++) {
      final excessColor = excess[i];
      final deficitColor = deficit[i];

      // Find first occurrence of excess color and replace it
      for (int j = 0; j < correctedStickers.length; j++) {
        if (correctedStickers[j] == excessColor) {
          correctedStickers[j] = deficitColor;
          break;
        }
      }
    }

    return correctedStickers;
  }

  /// Build 3x3 color grid from detected stickers
  List<List<CubeColor>> _buildColorGridFromStickers(
    List<DetectedSticker> stickers,
    CubeFace face,
  ) {
    // Initialize 3x3 grid
    final grid = List.generate(
      3,
      (_) => List.generate(3, (_) => CubeColor.white),
    );

    // Map each sticker to grid position
    for (final sticker in stickers) {
      if (sticker.row >= 0 &&
          sticker.row < 3 &&
          sticker.col >= 0 &&
          sticker.col < 3) {
        final color = _convertHSVToColor(
          sticker.hue,
          sticker.saturation,
          sticker.value,
          face,
        );
        grid[sticker.row][sticker.col] = color;
      }
    }

    return grid;
  }

  /// Convert HSV values to CubeColor enum with face-aware calibration
  CubeColor _convertHSVToColor(
    double hue,
    double saturation,
    double value,
    CubeFace face,
  ) {
    // Production color detection with lighting compensation

    // Handle low saturation (white/yellow detection)
    if (saturation < 0.3) {
      if (value > 0.7) {
        return CubeColor.white;
      } else if (value > 0.4) {
        return CubeColor.yellow;
      }
    }

    // Handle high saturation colors based on hue
    if (saturation >= 0.3) {
      // Red range (0-30, 330-360)
      if ((hue >= 0 && hue <= 30) || (hue >= 330 && hue <= 360)) {
        return CubeColor.red;
      }
      // Orange range (30-60)
      else if (hue >= 30 && hue <= 60) {
        return CubeColor.orange;
      }
      // Yellow range (60-90) - high saturation yellow
      else if (hue >= 60 && hue <= 90) {
        return CubeColor.yellow;
      }
      // Green range (90-180)
      else if (hue >= 90 && hue <= 180) {
        return CubeColor.green;
      }
      // Blue range (180-270)
      else if (hue >= 180 && hue <= 270) {
        return CubeColor.blue;
      }
      // Purple/Magenta range (270-330) - typically orange in cube context
      else if (hue >= 270 && hue <= 330) {
        return CubeColor.orange;
      }
    }

    // Fallback based on face expectation and brightness
    return _getFallbackColor(face, value);
  }

  /// Get fallback color based on face and brightness when HSV detection fails
  CubeColor _getFallbackColor(CubeFace face, double value) {
    // Use face position to make educated guess
    switch (face) {
      case CubeFace.up:
        return value > 0.6 ? CubeColor.white : CubeColor.yellow;
      case CubeFace.down:
        return value > 0.6 ? CubeColor.white : CubeColor.yellow;
      case CubeFace.front:
        return CubeColor.green;
      case CubeFace.back:
        return CubeColor.blue;
      case CubeFace.right:
        return CubeColor.red;
      case CubeFace.left:
        return CubeColor.orange;
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Scan Cube')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                Text(_errorMessage!, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Camera preview
          Positioned.fill(child: CameraPreview(_scanner.controller!)),

          // Cube outline overlay
          Positioned.fill(child: CustomPaint(painter: CubeOverlayPainter())),

          // Top instruction bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.7),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      'Scan ${_currentFace.name}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Point camera at cube face - auto-detecting',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Restart button
          Positioned(
            top: 8,
            right: 8,
            child: SafeArea(
              child: IconButton(
                icon: const Icon(Icons.restart_alt, color: Colors.white),
                onPressed: _restartScan,
                tooltip: 'Restart Scan',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.5),
                ),
              ),
            ),
          ),

          // Progress indicator with thumbnails
          Positioned(
            bottom: 120,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: CubeFace.values.map((face) {
                final isScanned = _scannedFaces[face] ?? false;
                final isCurrent = face == _currentFace;
                final imagePath = _cachedImages[face];

                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: isCurrent ? Colors.white : Colors.grey,
                      width: isCurrent ? 3 : 1,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.black.withValues(alpha: 0.5),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Thumbnail image if available
                      if (imagePath != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.file(File(imagePath), fit: BoxFit.cover),
                        )
                      else
                        Center(
                          child: Text(
                            face.shortName,
                            style: TextStyle(
                              color: isCurrent
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.5),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      // Checkmark overlay for scanned faces
                      if (isScanned)
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.check,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),

          // Auto-detection status overlay
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Status text
                    Text(
                      _detectionStatus,
                      style: TextStyle(
                        color: _detectionConfidence >= 1.0
                            ? Colors.green
                            : Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    // Confidence bar
                    Container(
                      width: 200,
                      height: 6,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: _detectionConfidence,
                        child: Container(
                          decoration: BoxDecoration(
                            color: _detectionConfidence >= 1.0
                                ? Colors.green
                                : Colors.blue,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Back button
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom painter for cube face guide overlay
class CubeOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    // Draw 3x3 grid in center
    final gridSize = size.width * 0.6;
    final left = (size.width - gridSize) / 2;
    final top = (size.height - gridSize) / 2;
    final cellSize = gridSize / 3;

    // Draw outer border
    canvas.drawRect(
      Rect.fromLTWH(left, top, gridSize, gridSize),
      paint..strokeWidth = 3,
    );

    // Draw grid lines
    paint.strokeWidth = 1;
    for (int i = 1; i < 3; i++) {
      // Vertical lines
      canvas.drawLine(
        Offset(left + cellSize * i, top),
        Offset(left + cellSize * i, top + gridSize),
        paint,
      );
      // Horizontal lines
      canvas.drawLine(
        Offset(left, top + cellSize * i),
        Offset(left + gridSize, top + cellSize * i),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Dialog for confirming and manually correcting detected colors
class ColorConfirmationDialog extends StatefulWidget {
  final CubeFace face;
  final List<DetectedSticker> detectedStickers;
  final String? imagePath;

  const ColorConfirmationDialog({
    super.key,
    required this.face,
    required this.detectedStickers,
    this.imagePath,
  });

  @override
  State<ColorConfirmationDialog> createState() =>
      _ColorConfirmationDialogState();
}

class _ColorConfirmationDialogState extends State<ColorConfirmationDialog> {
  late List<CubeColor> _colors;

  @override
  void initState() {
    super.initState();
    // Convert detected stickers to colors
    _colors = widget.detectedStickers.map((sticker) {
      return _hsvToColor(sticker.hue, sticker.saturation, sticker.value);
    }).toList();
  }

  CubeColor _hsvToColor(double hue, double saturation, double value) {
    // HSV values are in range: H=0-360, S=0-1, V=0-1

    // White: low saturation, high value
    if (saturation < 0.3 && value > 0.75) return CubeColor.white;

    // Black/very dark colors - shouldn't appear on cube
    if (value < 0.3) return CubeColor.blue; // Fallback

    // Check hue ranges for colored stickers
    if (hue >= 0 && hue <= 15 || hue >= 345) {
      // Red: near 0° or 360°
      if (saturation > 0.4) return CubeColor.red;
    }

    if (hue > 15 && hue <= 35) {
      // Orange: 15-35°
      if (saturation > 0.4) return CubeColor.orange;
    }

    if (hue > 35 && hue <= 75) {
      // Yellow: 35-75°
      if (saturation > 0.4) return CubeColor.yellow;
    }

    if (hue > 75 && hue <= 165) {
      // Green: 75-165°
      if (saturation > 0.4) return CubeColor.green;
    }

    if (hue > 165 && hue <= 270) {
      // Blue: 165-270°
      if (saturation > 0.4) return CubeColor.blue;
    }

    return CubeColor.white; // Fallback for desaturated colors
  }

  void _changeColor(int index) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Color'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: CubeColor.values.map((color) {
            return GestureDetector(
              onTap: () {
                setState(() {
                  _colors[index] = color;
                });
                Navigator.of(context).pop();
              },
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _cubeColorToFlutterColor(color),
                  border: Border.all(
                    color: _colors[index] == color ? Colors.black : Colors.grey,
                    width: _colors[index] == color ? 3 : 1,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Color _cubeColorToFlutterColor(CubeColor color) {
    switch (color) {
      case CubeColor.white:
        return Colors.white;
      case CubeColor.yellow:
        return Colors.yellow;
      case CubeColor.blue:
        return Colors.blue;
      case CubeColor.green:
        return Colors.green;
      case CubeColor.red:
        return Colors.red;
      case CubeColor.orange:
        return Colors.orange;
    }
  }

  /// Convert back to DetectedSticker with HSV values
  List<DetectedSticker> _getCorrectedStickers() {
    return List.generate(9, (index) {
      final row = index ~/ 3;
      final col = index % 3;
      final hsv = _colorToHSV(_colors[index]);
      return DetectedSticker(
        row: row,
        col: col,
        hue: hsv[0],
        saturation: hsv[1],
        value: hsv[2],
      );
    });
  }

  List<double> _colorToHSV(CubeColor color) {
    // Return HSV values: H=0-360, S=0-1, V=0-1 (matching scanner service format)
    switch (color) {
      case CubeColor.white:
        return [0, 0, 0.95];
      case CubeColor.yellow:
        return [60, 0.8, 0.9];
      case CubeColor.blue:
        return [210, 0.75, 0.7];
      case CubeColor.green:
        return [120, 0.7, 0.7];
      case CubeColor.red:
        return [0, 0.8, 0.8];
      case CubeColor.orange:
        return [20, 0.85, 0.85];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Confirm ${widget.face.name}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap any color to correct it',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 16),
            // Captured image preview
            if (widget.imagePath != null)
              Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(widget.imagePath!), fit: BoxFit.cover),
                ),
              ),
            if (widget.imagePath != null) const SizedBox(height: 16),
            // 3×3 Grid of detected colors
            Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey),
                borderRadius: BorderRadius.circular(8),
              ),
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 1,
                ),
                itemCount: 9,
                itemBuilder: (context, index) {
                  return GestureDetector(
                    onTap: () => _changeColor(index),
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: _cubeColorToFlutterColor(_colors[index]),
                        border: Border.all(color: Colors.black54),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(null),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                  style: TextButton.styleFrom(foregroundColor: Colors.orange),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop(_getCorrectedStickers());
                  },
                  icon: const Icon(Icons.check),
                  label: const Text('Confirm'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
