import 'package:equatable/equatable.dart';
import 'cube_color.dart';

/// Represents the complete state of a Rubik's cube
/// 54 stickers total (6 faces × 9 stickers each)
class CubeState extends Equatable {
  /// Sticker arrangement:
  /// 0-8: Up (U), 9-17: Right (R), 18-26: Front (F)
  /// 27-35: Down (D), 36-44: Left (L), 45-53: Back (B)
  final List<CubeColor> stickers;

  const CubeState(this.stickers);

  /// Create a solved cube state
  factory CubeState.solved() {
    return CubeState([
      // Up face (White) - 0-8
      ...List.filled(9, CubeColor.white),
      // Right face (Red) - 9-17
      ...List.filled(9, CubeColor.red),
      // Front face (Green) - 18-26
      ...List.filled(9, CubeColor.green),
      // Down face (Yellow) - 27-35
      ...List.filled(9, CubeColor.yellow),
      // Left face (Orange) - 36-44
      ...List.filled(9, CubeColor.orange),
      // Back face (Blue) - 45-53
      ...List.filled(9, CubeColor.blue),
    ]);
  }

  /// Create from scanned face data
  factory CubeState.fromFaces({
    required List<CubeColor> up,
    required List<CubeColor> right,
    required List<CubeColor> front,
    required List<CubeColor> down,
    required List<CubeColor> left,
    required List<CubeColor> back,
  }) {
    return CubeState([...up, ...right, ...front, ...down, ...left, ...back]);
  }

  /// Validate cube state
  /// Returns null if valid, error message if invalid
  String? validate() {
    // Check total stickers
    if (stickers.length != 54) {
      return 'Invalid sticker count: ${stickers.length} (expected 54)';
    }

    // Check color counts (must be exactly 9 of each)
    final colorCounts = <CubeColor, int>{};
    for (final color in CubeColor.values) {
      colorCounts[color] = 0;
    }

    for (final sticker in stickers) {
      colorCounts[sticker] = (colorCounts[sticker] ?? 0) + 1;
    }

    for (final entry in colorCounts.entries) {
      if (entry.value != 9) {
        return 'Invalid color count: ${entry.key.name} has ${entry.value} stickers (expected 9)';
      }
    }

    // Check center stickers are unique (centers define face identity)
    final centerIndices = [4, 13, 22, 31, 40, 49];
    final centerColors = centerIndices.map((i) => stickers[i]).toSet();
    if (centerColors.length != 6) {
      return 'Center stickers must have unique colors';
    }

    return null; // Valid
  }

  /// Convert to Kociemba notation string (for C++ solver)
  ///
  /// The native C++ solver expects stickers in **DLBURF** face order
  /// (Down, Left, Back, Up, Right, Front), 9 stickers per face.
  ///
  /// Our internal [stickers] list is stored as U(0-8) R(9-17) F(18-26)
  /// D(27-35) L(36-44) B(45-53), so we must reorder before emitting.
  String toKociembaString() {
    // Map each color to the face letter it belongs to in the solved state.
    const centers = {
      CubeColor.white: 'U', // Up face
      CubeColor.red: 'R', // Right face
      CubeColor.green: 'F', // Front face
      CubeColor.yellow: 'D', // Down face
      CubeColor.orange: 'L', // Left face
      CubeColor.blue: 'B', // Back face
    };

    // Emit faces in the order D-L-B-U-R-F that the C++ parser expects.
    // Internal index ranges:
    //   U = 0-8,  R = 9-17, F = 18-26
    //   D = 27-35, L = 36-44, B = 45-53
    const faceRanges = [
      (27, 36), // D
      (36, 45), // L
      (45, 54), // B
      (0, 9), // U
      (9, 18), // R
      (18, 27), // F
    ];

    final buffer = StringBuffer();
    for (final (start, end) in faceRanges) {
      for (int i = start; i < end; i++) {
        buffer.write(centers[stickers[i]] ?? 'U');
      }
    }
    return buffer.toString();
  }

  /// Apply a move to the cube state
  CubeState applyMove(String move) {
    final newStickers = List<CubeColor>.from(stickers);

    // Parse move (e.g., "R", "U'", "F2")
    final face = move[0];
    final modifier = move.length > 1 ? move[1] : '';

    // Apply rotation based on face and modifier
    // This is a simplified version - full implementation would handle all moves
    switch (face) {
      case 'R':
        _rotateRight(newStickers, modifier == "'");
        break;
      case 'L':
        _rotateLeft(newStickers, modifier == "'");
        break;
      case 'U':
        _rotateUp(newStickers, modifier == "'");
        break;
      case 'D':
        _rotateDown(newStickers, modifier == "'");
        break;
      case 'F':
        _rotateFront(newStickers, modifier == "'");
        break;
      case 'B':
        _rotateBack(newStickers, modifier == "'");
        break;
    }

    // Handle double moves (F2, R2, etc.)
    if (modifier == '2') {
      return CubeState(newStickers).applyMove(face);
    }

    return CubeState(newStickers);
  }

  // Helper methods for rotations (production)
  void _rotateRight(List<CubeColor> s, bool prime) {
    // R face = indices 9-17
    // Rotate R face itself
    final face = [s[9], s[10], s[11], s[12], s[13], s[14], s[15], s[16], s[17]];
    if (prime) {
      // Counter-clockwise: 0->2, 1->5, 2->8, 3->1, 5->7, 6->0, 7->3, 8->6
      s[9] = face[6];
      s[10] = face[3];
      s[11] = face[0];
      s[12] = face[7];
      s[13] = face[4];
      s[14] = face[1];
      s[15] = face[8];
      s[16] = face[5];
      s[17] = face[2];
    } else {
      // Clockwise: 0->6, 1->3, 2->0, 3->7, 5->1, 6->8, 7->5, 8->2
      s[9] = face[2];
      s[10] = face[5];
      s[11] = face[8];
      s[12] = face[1];
      s[13] = face[4];
      s[14] = face[7];
      s[15] = face[0];
      s[16] = face[3];
      s[17] = face[6];
    }

    // Cycle edges: U[2,5,8] <-> F[2,5,8] <-> D[2,5,8] <-> B[6,3,0] (reversed)
    final temp = [s[2], s[5], s[8]];
    if (prime) {
      s[2] = s[20];
      s[5] = s[23];
      s[8] = s[26]; // F -> U
      s[20] = s[29];
      s[23] = s[32];
      s[26] = s[35]; // D -> F
      s[29] = s[51];
      s[32] = s[48];
      s[35] = s[45]; // B -> D (reversed)
      s[51] = temp[0];
      s[48] = temp[1];
      s[45] = temp[2]; // U -> B (reversed)
    } else {
      s[2] = s[45];
      s[5] = s[48];
      s[8] = s[51]; // B -> U (reversed)
      s[45] = s[35];
      s[48] = s[32];
      s[51] = s[29]; // D -> B (reversed)
      s[35] = s[26];
      s[32] = s[23];
      s[29] = s[20]; // F -> D
      s[26] = temp[0];
      s[23] = temp[1];
      s[20] = temp[2]; // U -> F
    }
  }

  void _rotateLeft(List<CubeColor> s, bool prime) {
    // L face = indices 36-44
    final face = [
      s[36],
      s[37],
      s[38],
      s[39],
      s[40],
      s[41],
      s[42],
      s[43],
      s[44],
    ];
    if (prime) {
      s[36] = face[6];
      s[37] = face[3];
      s[38] = face[0];
      s[39] = face[7];
      s[40] = face[4];
      s[41] = face[1];
      s[42] = face[8];
      s[43] = face[5];
      s[44] = face[2];
    } else {
      s[36] = face[2];
      s[37] = face[5];
      s[38] = face[8];
      s[39] = face[1];
      s[40] = face[4];
      s[41] = face[7];
      s[42] = face[0];
      s[43] = face[3];
      s[44] = face[6];
    }

    // Cycle edges: U[0,3,6] <-> B[8,5,2] (reversed) <-> D[0,3,6] <-> F[0,3,6]
    final temp = [s[0], s[3], s[6]];
    if (prime) {
      s[0] = s[47];
      s[3] = s[50];
      s[6] = s[53]; // B -> U (reversed)
      s[47] = s[33];
      s[50] = s[30];
      s[53] = s[27]; // D -> B (reversed)
      s[33] = s[24];
      s[30] = s[21];
      s[27] = s[18]; // F -> D
      s[24] = temp[0];
      s[21] = temp[1];
      s[18] = temp[2]; // U -> F
    } else {
      s[0] = s[18];
      s[3] = s[21];
      s[6] = s[24]; // F -> U
      s[18] = s[27];
      s[21] = s[30];
      s[24] = s[33]; // D -> F
      s[27] = s[53];
      s[30] = s[50];
      s[33] = s[47]; // B -> D (reversed)
      s[53] = temp[0];
      s[50] = temp[1];
      s[47] = temp[2]; // U -> B (reversed)
    }
  }

  void _rotateUp(List<CubeColor> s, bool prime) {
    // U face = indices 0-8
    final face = [s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8]];
    if (prime) {
      s[0] = face[6];
      s[1] = face[3];
      s[2] = face[0];
      s[3] = face[7];
      s[4] = face[4];
      s[5] = face[1];
      s[6] = face[8];
      s[7] = face[5];
      s[8] = face[2];
    } else {
      s[0] = face[2];
      s[1] = face[5];
      s[2] = face[8];
      s[3] = face[1];
      s[4] = face[4];
      s[5] = face[7];
      s[6] = face[0];
      s[7] = face[3];
      s[8] = face[6];
    }

    // Cycle top row: F[0,1,2] <-> L[0,1,2] <-> B[0,1,2] <-> R[0,1,2]
    final temp = [s[18], s[19], s[20]];
    if (prime) {
      s[18] = s[9];
      s[19] = s[10];
      s[20] = s[11]; // R -> F
      s[9] = s[45];
      s[10] = s[46];
      s[11] = s[47]; // B -> R
      s[45] = s[36];
      s[46] = s[37];
      s[47] = s[38]; // L -> B
      s[36] = temp[0];
      s[37] = temp[1];
      s[38] = temp[2]; // F -> L
    } else {
      s[18] = s[36];
      s[19] = s[37];
      s[20] = s[38]; // L -> F
      s[36] = s[45];
      s[37] = s[46];
      s[38] = s[47]; // B -> L
      s[45] = s[9];
      s[46] = s[10];
      s[47] = s[11]; // R -> B
      s[9] = temp[0];
      s[10] = temp[1];
      s[11] = temp[2]; // F -> R
    }
  }

  void _rotateDown(List<CubeColor> s, bool prime) {
    // D face = indices 27-35
    final face = [
      s[27],
      s[28],
      s[29],
      s[30],
      s[31],
      s[32],
      s[33],
      s[34],
      s[35],
    ];
    if (prime) {
      s[27] = face[6];
      s[28] = face[3];
      s[29] = face[0];
      s[30] = face[7];
      s[31] = face[4];
      s[32] = face[1];
      s[33] = face[8];
      s[34] = face[5];
      s[35] = face[2];
    } else {
      s[27] = face[2];
      s[28] = face[5];
      s[29] = face[8];
      s[30] = face[1];
      s[31] = face[4];
      s[32] = face[7];
      s[33] = face[0];
      s[34] = face[3];
      s[35] = face[6];
    }

    // Cycle bottom row: F[6,7,8] <-> R[6,7,8] <-> B[6,7,8] <-> L[6,7,8]
    final temp = [s[24], s[25], s[26]];
    if (prime) {
      s[24] = s[42];
      s[25] = s[43];
      s[26] = s[44]; // L -> F
      s[42] = s[51];
      s[43] = s[52];
      s[44] = s[53]; // B -> L
      s[51] = s[15];
      s[52] = s[16];
      s[53] = s[17]; // R -> B
      s[15] = temp[0];
      s[16] = temp[1];
      s[17] = temp[2]; // F -> R
    } else {
      s[24] = s[15];
      s[25] = s[16];
      s[26] = s[17]; // R -> F
      s[15] = s[51];
      s[16] = s[52];
      s[17] = s[53]; // B -> R
      s[51] = s[42];
      s[52] = s[43];
      s[53] = s[44]; // L -> B
      s[42] = temp[0];
      s[43] = temp[1];
      s[44] = temp[2]; // F -> L
    }
  }

  void _rotateFront(List<CubeColor> s, bool prime) {
    // F face = indices 18-26
    final face = [
      s[18],
      s[19],
      s[20],
      s[21],
      s[22],
      s[23],
      s[24],
      s[25],
      s[26],
    ];
    if (prime) {
      s[18] = face[6];
      s[19] = face[3];
      s[20] = face[0];
      s[21] = face[7];
      s[22] = face[4];
      s[23] = face[1];
      s[24] = face[8];
      s[25] = face[5];
      s[26] = face[2];
    } else {
      s[18] = face[2];
      s[19] = face[5];
      s[20] = face[8];
      s[21] = face[1];
      s[22] = face[4];
      s[23] = face[7];
      s[24] = face[0];
      s[25] = face[3];
      s[26] = face[6];
    }

    // Cycle: U[6,7,8] <-> R[0,3,6] <-> D[2,1,0] (reversed) <-> L[8,5,2] (reversed)
    final temp = [s[6], s[7], s[8]];
    if (prime) {
      s[6] = s[36];
      s[7] = s[39];
      s[8] = s[42]; // L -> U (reversed)
      s[36] = s[29];
      s[39] = s[28];
      s[42] = s[27]; // D -> L (reversed)
      s[29] = s[15];
      s[28] = s[12];
      s[27] = s[9]; // R -> D (reversed)
      s[15] = temp[0];
      s[12] = temp[1];
      s[9] = temp[2]; // U -> R
    } else {
      s[6] = s[9];
      s[7] = s[12];
      s[8] = s[15]; // R -> U
      s[9] = s[27];
      s[12] = s[28];
      s[15] = s[29]; // D -> R (reversed)
      s[27] = s[42];
      s[28] = s[39];
      s[29] = s[36]; // L -> D (reversed)
      s[42] = temp[0];
      s[39] = temp[1];
      s[36] = temp[2]; // U -> L (reversed)
    }
  }

  void _rotateBack(List<CubeColor> s, bool prime) {
    // B face = indices 45-53
    final face = [
      s[45],
      s[46],
      s[47],
      s[48],
      s[49],
      s[50],
      s[51],
      s[52],
      s[53],
    ];
    if (prime) {
      s[45] = face[6];
      s[46] = face[3];
      s[47] = face[0];
      s[48] = face[7];
      s[49] = face[4];
      s[50] = face[1];
      s[51] = face[8];
      s[52] = face[5];
      s[53] = face[2];
    } else {
      s[45] = face[2];
      s[46] = face[5];
      s[47] = face[8];
      s[48] = face[1];
      s[49] = face[4];
      s[50] = face[7];
      s[51] = face[0];
      s[52] = face[3];
      s[53] = face[6];
    }

    // Cycle: U[2,1,0] (reversed) <-> L[0,3,6] <-> D[6,7,8] <-> R[8,5,2] (reversed)
    final temp = [s[2], s[1], s[0]];
    if (prime) {
      s[2] = s[11];
      s[1] = s[14];
      s[0] = s[17]; // R -> U (reversed)
      s[11] = s[33];
      s[14] = s[34];
      s[17] = s[35]; // D -> R
      s[33] = s[44];
      s[34] = s[41];
      s[35] = s[38]; // L -> D (reversed)
      s[44] = temp[0];
      s[41] = temp[1];
      s[38] = temp[2]; // U -> L
    } else {
      s[2] = s[38];
      s[1] = s[41];
      s[0] = s[44]; // L -> U
      s[38] = s[35];
      s[41] = s[34];
      s[44] = s[33]; // D -> L (reversed)
      s[35] = s[17];
      s[34] = s[14];
      s[33] = s[11]; // R -> D
      s[17] = temp[0];
      s[14] = temp[1];
      s[11] = temp[2]; // U -> R (reversed)
    }
  }

  /// Get face colors
  List<CubeColor> getFace(CubeFace face) {
    switch (face) {
      case CubeFace.up:
        return stickers.sublist(0, 9);
      case CubeFace.right:
        return stickers.sublist(9, 18);
      case CubeFace.front:
        return stickers.sublist(18, 27);
      case CubeFace.down:
        return stickers.sublist(27, 36);
      case CubeFace.left:
        return stickers.sublist(36, 45);
      case CubeFace.back:
        return stickers.sublist(45, 54);
    }
  }

  @override
  List<Object?> get props => [stickers];
}

/// Enum for cube faces
enum CubeFace {
  up,
  right,
  front,
  down,
  left,
  back;

  String get name {
    switch (this) {
      case CubeFace.up:
        return 'Up (White)';
      case CubeFace.right:
        return 'Right (Red)';
      case CubeFace.front:
        return 'Front (Green)';
      case CubeFace.down:
        return 'Down (Yellow)';
      case CubeFace.left:
        return 'Left (Orange)';
      case CubeFace.back:
        return 'Back (Blue)';
    }
  }

  String get shortName {
    switch (this) {
      case CubeFace.up:
        return 'U';
      case CubeFace.right:
        return 'R';
      case CubeFace.front:
        return 'F';
      case CubeFace.down:
        return 'D';
      case CubeFace.left:
        return 'L';
      case CubeFace.back:
        return 'B';
    }
  }
}
