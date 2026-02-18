import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'screens/cube_scan_screen.dart';
import 'screens/solution_screen.dart';
import 'models/cube_state.dart';
import 'models/cube_color.dart';

void main() {
  runApp(const CubeVisionApp());
}

class CubeVisionApp extends StatelessWidget {
  const CubeVisionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CubeVision',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      darkTheme: ThemeData.dark(useMaterial3: true),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _requestPermissions(BuildContext context) async {
    final cameraStatus = await Permission.camera.request();

    if (!cameraStatus.isGranted) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Camera permission is required to scan the cube'),
          ),
        );
      }
      return;
    }
  }

  Future<void> _startScanning(BuildContext context) async {
    await _requestPermissions(context);

    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const CubeScanScreen()),
      );
    }
  }

  void _viewDemo(BuildContext context) {
    // Show demo with a scrambled cube
    final demoState = _createScrambledState();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SolutionScreen(cubeState: demoState),
      ),
    );
  }

  /// Create a scrambled cube state for demo purposes
  CubeState _createScrambledState() {
    // Create a realistic scrambled cube configuration with exactly 9 stickers per color
    // This represents a valid scrambled cube state
    final scrambledStickers = <CubeColor>[
      // Up face (0-8) - White center but mixed positions
      CubeColor.white, CubeColor.red, CubeColor.blue,
      CubeColor.orange, CubeColor.white, CubeColor.green,
      CubeColor.yellow, CubeColor.white, CubeColor.white,

      // Right face (9-17) - Red center but mixed positions
      CubeColor.green, CubeColor.yellow, CubeColor.white,
      CubeColor.blue, CubeColor.red, CubeColor.red,
      CubeColor.red, CubeColor.white, CubeColor.orange,

      // Front face (18-26) - Green center but mixed positions
      CubeColor.red, CubeColor.blue, CubeColor.orange,
      CubeColor.yellow, CubeColor.green, CubeColor.red,
      CubeColor.green, CubeColor.white, CubeColor.yellow,

      // Down face (27-35) - Yellow center but mixed positions
      CubeColor.orange, CubeColor.green, CubeColor.yellow,
      CubeColor.white, CubeColor.yellow, CubeColor.blue,
      CubeColor.yellow, CubeColor.red, CubeColor.yellow,

      // Left face (36-44) - Orange center but mixed positions
      CubeColor.blue, CubeColor.white, CubeColor.green,
      CubeColor.red, CubeColor.orange, CubeColor.yellow,
      CubeColor.orange, CubeColor.orange, CubeColor.blue,

      // Back face (45-53) - Blue center but mixed positions
      CubeColor.green, CubeColor.orange, CubeColor.blue,
      CubeColor.green, CubeColor.blue, CubeColor.red,
      CubeColor.blue, CubeColor.green, CubeColor.orange,
    ];

    return CubeState(scrambledStickers);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Theme.of(context).colorScheme.primaryContainer,
              Theme.of(context).colorScheme.secondaryContainer,
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Logo/Icon
                Icon(
                  Icons.view_in_ar,
                  size: 120,
                  color: Theme.of(context).colorScheme.primary,
                ),

                const SizedBox(height: 24),

                // Title
                Text(
                  'CubeVision',
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 12),

                // Subtitle
                Text(
                  'Rubik\'s Cube Solver with 3D Visualization',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 48),

                // Scan Button
                ElevatedButton.icon(
                  onPressed: () => _startScanning(context),
                  icon: const Icon(Icons.camera_alt, size: 28),
                  label: const Text('Scan Cube'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Demo Button
                OutlinedButton.icon(
                  onPressed: () => _viewDemo(context),
                  icon: const Icon(Icons.play_circle_outline, size: 28),
                  label: const Text('View Demo'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

                const SizedBox(height: 48),

                // Features
                _buildFeatureRow(
                  context,
                  Icons.camera_enhance,
                  'ML-Powered Detection',
                ),
                const SizedBox(height: 12),
                _buildFeatureRow(context, Icons.speed, 'Optimal Solutions'),
                const SizedBox(height: 12),
                _buildFeatureRow(context, Icons.threesixty, '3D Visualization'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureRow(BuildContext context, IconData icon, String text) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.secondary, size: 20),
        const SizedBox(width: 8),
        Text(
          text,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
