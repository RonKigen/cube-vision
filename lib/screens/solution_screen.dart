import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/cube_state.dart';
import '../widgets/cube_renderer.dart';
import '../services/cube_solver_ffi.dart';

/// Screen showing 3D cube with step-by-step solution animation
class SolutionScreen extends StatefulWidget {
  final CubeState cubeState;

  const SolutionScreen({super.key, required this.cubeState});

  @override
  State<SolutionScreen> createState() => _SolutionScreenState();
}

class _SolutionScreenState extends State<SolutionScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  List<String> _solution = [];
  int _currentMoveIndex = 0;
  bool _isPlaying = false;
  bool _isSolving = false;
  CubeState? _currentState;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _currentState = widget.cubeState;

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _animationController.addListener(() => setState(() {}));
    _animationController.addStatusListener(_onAnimationStatus);

    _solveCube();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _solveCube() async {
    setState(() {
      _isSolving = true;
      _errorMessage = null;
    });

    try {
      final validationError = widget.cubeState.validate();
      if (validationError != null) {
        throw Exception(validationError);
      }

      final kociembaString = widget.cubeState.toKociembaString();

      // ── DEBUG: log the string so you can verify it isn't already solved ──
      debugPrint('[CubeSolver] Kociemba input: $kociembaString');

      final solution = await CubeSolverFFI.solveCube(kociembaString);

      debugPrint(
        '[CubeSolver] Solution (${solution.length} moves): ${solution.join(' ')}',
      );

      setState(() {
        _solution = solution;
        _isSolving = false;
        // Reset playback state whenever a new solution arrives
        _currentMoveIndex = 0;
        _currentState = widget.cubeState;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to solve cube: $e';
        _isSolving = false;
      });
    }
  }

  // ── Animation / playback ─────────────────────────────────────────────────

  void _onAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;

    // Apply the move that just finished animating
    _applyCurrentMove();

    if (_isPlaying) {
      if (_currentMoveIndex < _solution.length) {
        // Schedule the next move on the next frame to avoid setState-in-build
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _isPlaying) {
            _animationController.forward(from: 0.0);
          }
        });
      } else {
        // All moves done
        setState(() => _isPlaying = false);
      }
    }
  }

  void _applyCurrentMove() {
    if (_currentMoveIndex < _solution.length) {
      final move = _solution[_currentMoveIndex];
      setState(() {
        _currentState = _currentState!.applyMove(move);
        _currentMoveIndex++;
      });
    }
  }

  void _play() {
    if (_solution.isEmpty) return;

    // If already at end, restart from beginning
    if (_currentMoveIndex >= _solution.length) {
      _reset();
    }

    setState(() => _isPlaying = true);
    _animationController.forward(from: 0.0);
  }

  void _pause() {
    _animationController.stop();
    setState(() => _isPlaying = false);
  }

  void _reset() {
    _animationController.reset();
    setState(() {
      _isPlaying = false;
      _currentMoveIndex = 0;
      _currentState = widget.cubeState;
    });
  }

  void _stepForward() {
    if (_currentMoveIndex >= _solution.length || _isPlaying) return;
    _animationController.forward(from: 0.0);
  }

  void _stepBackward() {
    if (_currentMoveIndex <= 0 || _isPlaying) return;
    setState(() {
      _currentMoveIndex--;
      final lastMove = _solution[_currentMoveIndex];
      _currentState = _currentState!.applyMove(_getReverseMove(lastMove));
    });
  }

  String _getReverseMove(String move) {
    if (move.endsWith("'")) return move.substring(0, move.length - 1);
    if (move.endsWith("2")) return move; // double moves are self-inverse
    return "$move'";
  }

  void _copySolution() {
    if (_solution.isEmpty) return;
    Clipboard.setData(ClipboardData(text: _solution.join(' ')));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Solution copied to clipboard')),
    );
  }

  // ── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_isSolving) {
      return Scaffold(
        appBar: AppBar(title: const Text('Solving...')),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 24),
              Text('Computing optimal solution...'),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Error')),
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

    // ── FIX: handle the "already solved" case explicitly ──────────────────
    final bool alreadySolved = _solution.isEmpty;
    final bool atEnd = _currentMoveIndex >= _solution.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Solution'),
        actions: [
          if (!alreadySolved)
            IconButton(
              icon: const Icon(Icons.copy),
              onPressed: _copySolution,
              tooltip: 'Copy solution',
            ),
        ],
      ),
      body: Column(
        children: [
          // 3D Cube Visualization
          Expanded(
            flex: 3,
            child: _currentState != null
                ? CubeRenderer(
                    cubeState: _currentState!,
                    currentMove: _currentMoveIndex < _solution.length
                        ? _solution[_currentMoveIndex]
                        : null,
                    animationProgress: _animationController.value,
                    allowGestures: !_isPlaying,
                    enableVoice: true,
                    onMoveComplete: () {
                      // Handled in _onAnimationStatus
                    },
                  )
                : const Center(child: CircularProgressIndicator()),
          ),

          // Move Information
          Container(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // ── FIX: show meaningful message when cube is already solved ──
                if (alreadySolved)
                  Column(
                    children: [
                      const Icon(
                        Icons.check_circle,
                        color: Colors.green,
                        size: 36,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Cube is already solved!',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(color: Colors.green),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Check that you scanned the cube correctly.',
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                else if (atEnd)
                  Text(
                    'Solution Complete! (${_solution.length} moves)',
                    style: Theme.of(
                      context,
                    ).textTheme.headlineSmall?.copyWith(color: Colors.green),
                  )
                else
                  Text(
                    'Move ${_currentMoveIndex + 1} of ${_solution.length}: '
                    '${_solution[_currentMoveIndex]}',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),

                const SizedBox(height: 8),

                if (!alreadySolved)
                  SizedBox(
                    height: 48,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _solution.length,
                      itemBuilder: (context, index) {
                        final isActive = index == _currentMoveIndex;
                        final isPast = index < _currentMoveIndex;

                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isActive
                                ? Theme.of(context).primaryColor
                                : isPast
                                ? Colors.grey[300]
                                : Colors.grey[100],
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isActive
                                  ? Theme.of(context).primaryColor
                                  : Colors.grey[300]!,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              _solution[index],
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isActive ? Colors.white : Colors.black,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          // Playback Controls
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Reset
                IconButton(
                  icon: const Icon(Icons.replay),
                  iconSize: 32,
                  onPressed: !alreadySolved && _currentMoveIndex > 0
                      ? _reset
                      : null,
                  tooltip: 'Reset',
                ),

                const SizedBox(width: 16),

                // Step backward
                IconButton(
                  icon: const Icon(Icons.skip_previous),
                  iconSize: 32,
                  onPressed:
                      !alreadySolved && _currentMoveIndex > 0 && !_isPlaying
                      ? _stepBackward
                      : null,
                  tooltip: 'Previous move',
                ),

                const SizedBox(width: 16),

                // ── FIX: play button enabled as long as solution is non-empty ──
                // Also allow replaying from the end (atEnd resets automatically)
                IconButton(
                  icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                  iconSize: 48,
                  onPressed: alreadySolved
                      ? null
                      : (_isPlaying ? _pause : _play),
                  tooltip: _isPlaying ? 'Pause' : 'Play',
                ),

                const SizedBox(width: 16),

                // Step forward
                IconButton(
                  icon: const Icon(Icons.skip_next),
                  iconSize: 32,
                  onPressed: !alreadySolved && !atEnd && !_isPlaying
                      ? _stepForward
                      : null,
                  tooltip: 'Next move',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
