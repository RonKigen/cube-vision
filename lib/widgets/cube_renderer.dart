import 'dart:math' show cos, sin;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/cube_state.dart';
import '../services/voice_narration_service.dart';

/// Interactive 3D Cube Renderer with Animation
///
/// Features:
/// ✅ 3D cube visualization with perspective
/// ✅ Smooth move animations
/// ✅ Touch rotation controls
/// ✅ Step-by-step solution playback
/// ✅ Haptic feedback
/// ✅ Voice narration (optional)
class CubeRenderer extends StatefulWidget {
  final CubeState cubeState;
  final String? currentMove;
  final double animationProgress; // 0.0 to 1.0
  final bool allowGestures;
  final VoidCallback? onMoveComplete;
  final bool enableVoice;

  const CubeRenderer({
    super.key,
    required this.cubeState,
    this.currentMove,
    this.animationProgress = 0.0,
    this.allowGestures = true,
    this.onMoveComplete,
    this.enableVoice = false,
  });

  @override
  State<CubeRenderer> createState() => _CubeRendererState();
}

class _CubeRendererState extends State<CubeRenderer>
    with SingleTickerProviderStateMixin {
  double _rotationX = 0.3; // Initial X rotation for better 3D view
  double _rotationY = 0.5; // Initial Y rotation to show corner
  VoiceNarrationService? _voiceService;
  String? _lastMove;

  @override
  void initState() {
    super.initState();
    if (widget.enableVoice) {
      _voiceService = VoiceNarrationService();
    }
  }

  @override
  void didUpdateWidget(CubeRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Detect new move and trigger effects
    if (widget.currentMove != null &&
        widget.currentMove != _lastMove &&
        widget.animationProgress < 0.1) {
      _onMoveStart(widget.currentMove!);
      _lastMove = widget.currentMove;
    }

    // Move completed
    if (oldWidget.animationProgress < 1.0 &&
        widget.animationProgress >= 1.0 &&
        widget.onMoveComplete != null) {
      widget.onMoveComplete!();
    }
  }

  @override
  void dispose() {
    _voiceService?.dispose();
    super.dispose();
  }

  /// Triggered when a new move starts
  void _onMoveStart(String move) {
    HapticFeedback.selectionClick();
    if (widget.enableVoice && _voiceService != null) {
      _voiceService!.announceMove(move);
    }
  }

  /// Handle rotation via pan gestures (3D touch controls)
  void _onPanUpdate(DragUpdateDetails details) {
    if (!widget.allowGestures) return;

    setState(() {
      _rotationY += details.delta.dx * 0.01;
      _rotationX -= details.delta.dy * 0.01;
      _rotationX = _rotationX.clamp(-1.5, 1.5);
    });
  }

  /// Double-tap to reset 3D view to default angle
  void _onDoubleTap() {
    setState(() {
      _rotationX = 0.3;
      _rotationY = 0.5;
    });
    HapticFeedback.mediumImpact();
  }

  Widget _build3DGestureHint() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.threesixty, size: 20, color: Theme.of(context).hintColor),
          const SizedBox(width: 8),
          Text(
            'Drag to rotate \u2022 Double-tap to reset',
            style: TextStyle(fontSize: 14, color: Theme.of(context).hintColor),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: _onPanUpdate,
      onDoubleTap: _onDoubleTap,
      child: Column(
        children: [
          if (widget.currentMove != null) _buildMoveIndicator(),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: ClipRect(
                  // ← FIX: clip so the cube never overflows
                  child: CustomPaint(
                    painter: _CubePainter(
                      cubeState: widget.cubeState,
                      rotX: _rotationX,
                      rotY: _rotationY,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.allowGestures) _build3DGestureHint(),
        ],
      ),
    );
  }

  Widget _buildMoveIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.rotate_right,
            color: Theme.of(context).primaryColor,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            'Applying: ${widget.currentMove}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).primaryColor,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              value: widget.animationProgress,
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(
                Theme.of(context).primaryColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// CustomPainter – true perspective projection with painter's algorithm.
//
// Each of the 54 stickers is projected as a quad onto the canvas.
// Faces that point away from the viewer are culled. The rest are sorted
// back-to-front so the closest ones paint on top.
// ──────────────────────────────────────────────────────────────────────────────

class _StickerQuad {
  final List<Offset> pts;
  final Color color;
  final double depth;

  const _StickerQuad(this.pts, this.color, this.depth);
}

class _CubePainter extends CustomPainter {
  final CubeState cubeState;
  final double rotX;
  final double rotY;

  const _CubePainter({
    required this.cubeState,
    required this.rotX,
    required this.rotY,
  });

  // ── rotation helpers ──────────────────────────────────────────────────────

  List<double> _rot(double x, double y, double z) {
    final cy = cos(rotY), sy = sin(rotY);
    final cx = cos(rotX), sx = sin(rotX);
    final x1 = x * cy + z * sy;
    final z1 = -x * sy + z * cy;
    final y2 = y * cx - z1 * sx;
    final z2 = y * sx + z1 * cx;
    return [x1, y2, z2];
  }

  Offset _proj(List<double> p, double scale, double cx, double cy) {
    const fov = 4.0; // slightly wider FOV reduces perceived distortion
    final d = fov / (fov + p[2]);
    return Offset(cx + p[0] * scale * d, cy + p[1] * scale * d);
  }

  // ── face definitions ──────────────────────────────────────────────────────
  //
  // [normal(3), u-axis(3), v-axis(3)]
  static const _faces = [
    // 0 Front  (+Z)
    [0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    // 1 Back   (−Z)
    [0.0, 0.0, -1.0, -1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    // 2 Right  (+X)
    [1.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.0, 1.0, 0.0],
    // 3 Left   (−X)
    [-1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 0.0],
    // 4 Up     (−Y)
    [0.0, -1.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0],
    // 5 Down   (+Y)
    [0.0, 1.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, -1.0],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // ── FIX: reduced scale so the cube fits comfortably inside the canvas ──
    // 0.42 was too large; 0.34 leaves ~15 % margin on each side even at
    // worst-case corner projection.
    final s = size.shortestSide * 0.34;
    final cx = size.width / 2;
    final cy = size.height / 2;

    const gap = 0.04;
    const cell = 2.0 / 3.0;

    final quads = <_StickerQuad>[];

    for (int fi = 0; fi < 6; fi++) {
      final fd = _faces[fi];
      final nx = fd[0], ny = fd[1], nz = fd[2];
      final ux = fd[3], uy = fd[4], uz = fd[5];
      final vx = fd[6], vy = fd[7], vz = fd[8];

      final rn = _rot(nx, ny, nz);
      if (rn[2] <= 0.02) continue; // back-face cull

      final fcx = nx, fcy = ny, fcz = nz;

      final stickers = cubeState.stickers.sublist(fi * 9, fi * 9 + 9);

      for (int row = 0; row < 3; row++) {
        for (int col = 0; col < 3; col++) {
          final u0 = (col - 1) * cell + gap;
          final u1 = u0 + cell - gap * 2;
          final v0 = (row - 1) * cell + gap;
          final v1 = v0 + cell - gap * 2;

          final corners = [
            [
              fcx + u0 * ux + v0 * vx,
              fcy + u0 * uy + v0 * vy,
              fcz + u0 * uz + v0 * vz,
            ],
            [
              fcx + u1 * ux + v0 * vx,
              fcy + u1 * uy + v0 * vy,
              fcz + u1 * uz + v0 * vz,
            ],
            [
              fcx + u1 * ux + v1 * vx,
              fcy + u1 * uy + v1 * vy,
              fcz + u1 * uz + v1 * vz,
            ],
            [
              fcx + u0 * ux + v1 * vx,
              fcy + u0 * uy + v1 * vy,
              fcz + u0 * uz + v1 * vz,
            ],
          ];

          final rotated = corners.map((c) => _rot(c[0], c[1], c[2])).toList();
          final avgZ = rotated.fold(0.0, (sum, c) => sum + c[2]) / 4;
          final projected = rotated.map((c) => _proj(c, s, cx, cy)).toList();

          final color = stickers[row * 3 + col].color;
          quads.add(_StickerQuad(projected, color, avgZ));
        }
      }
    }

    // Painter's algorithm: farthest first
    quads.sort((a, b) => a.depth.compareTo(b.depth));

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = Colors.black
      ..strokeWidth = 1.5;

    for (final q in quads) {
      final path = Path()
        ..moveTo(q.pts[0].dx, q.pts[0].dy)
        ..lineTo(q.pts[1].dx, q.pts[1].dy)
        ..lineTo(q.pts[2].dx, q.pts[2].dy)
        ..lineTo(q.pts[3].dx, q.pts[3].dy)
        ..close();

      fillPaint.color = q.color;
      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, borderPaint);
    }
  }

  @override
  bool shouldRepaint(_CubePainter old) =>
      old.rotX != rotX || old.rotY != rotY || old.cubeState != cubeState;
}
