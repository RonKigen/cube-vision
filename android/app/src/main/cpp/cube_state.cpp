#include "kociemba_solver.h"
#include <algorithm>
#include <cctype>

namespace kociemba {

// Move names for debugging
const char* move_names[] = {
    "U", "U2", "U'", "R", "R2", "R'", "F", "F2", "F'",
    "D", "D2", "D'", "L", "L2", "L'", "B", "B2", "B'"
};

CubeState::CubeState() {
    // Initialize solved cube
    for (int i = 0; i < 8; i++) {
        corner_orient[i] = 0;
        corner_pos[i] = i;
    }
    for (int i = 0; i < 12; i++) {
        edge_orient[i] = 0;
        edge_pos[i] = i;
    }
}

CubeState::CubeState(const std::string& kociemba_string) {
    // Initialize solved state first
    CubeState();
    parse_kociemba_string(kociemba_string);
}

void CubeState::parse_kociemba_string(const std::string& s) {
    // Kociemba format: 54 characters representing stickers
    // Order: DLBURF (Down, Left, Back, Up, Right, Front)
    
    if (s.length() != 54) {
        return; // Invalid input
    }
    
    // Kociemba string format: DLBURF faces, 9 stickers each
    // Sticker indices for each face:
    // D: 0-8, L: 9-17, B: 18-26, U: 27-35, R: 36-44, F: 45-53
    
    // Determine center colors (fixed) from positions 4,13,22,31,40,49
    char center_D = s[4];   // Down center
    char center_L = s[13];  // Left center  
    char center_B = s[22];  // Back center
    char center_U = s[31];  // Up center
    char center_R = s[40];  // Right center
    char center_F = s[49];  // Front center
    
    // Corner sticker positions in DLBURF format
    // Each face has 9 positions arranged as:
    //   0 1 2
    //   3 4 5  
    //   6 7 8
    // Corner 0 (DLB): D[0], L[6], B[8]
    // Corner 1 (DRB): D[2], R[0], B[6] 
    // Corner 2 (DRF): D[8], R[2], F[0]
    // Corner 3 (DLF): D[6], L[8], F[2]
    // Corner 4 (ULF): U[6], L[0], F[8]
    // Corner 5 (URF): U[8], R[6], F[6]
    // Corner 6 (URB): U[2], R[8], B[0]
    // Corner 7 (ULB): U[0], L[2], B[2]
    
    char corner_stickers[8][3] = {
        {s[0], s[15], s[26]},   // Corner 0: DLB
        {s[2], s[36], s[24]},   // Corner 1: DRB  
        {s[8], s[38], s[45]},   // Corner 2: DRF
        {s[6], s[17], s[47]},   // Corner 3: DLF
        {s[33], s[9], s[53]},   // Corner 4: ULF
        {s[35], s[42], s[51]},  // Corner 5: URF
        {s[29], s[44], s[18]},  // Corner 6: URB
        {s[27], s[11], s[20]}   // Corner 7: ULB
    };
    
    // Edge sticker positions in DLBURF format  
    // Edge 0 (DL): D[3], L[7]
    // Edge 1 (DR): D[5], R[1]
    // Edge 2 (DB): D[1], B[7]
    // Edge 3 (DF): D[7], F[1]
    // Edge 4 (UL): U[3], L[1] 
    // Edge 5 (UR): U[5], R[7]
    // Edge 6 (UB): U[1], B[1]
    // Edge 7 (UF): U[7], F[7]
    // Edge 8 (LB): L[5], B[3]
    // Edge 9 (LF): L[3], F[5]
    // Edge 10 (RB): R[3], B[5]
    // Edge 11 (RF): R[5], F[3]
    
    char edge_stickers[12][2] = {
        {s[3], s[16]},   // Edge 0: DL
        {s[5], s[37]},   // Edge 1: DR
        {s[1], s[25]},   // Edge 2: DB  
        {s[7], s[46]},   // Edge 3: DF
        {s[30], s[10]},  // Edge 4: UL
        {s[32], s[43]},  // Edge 5: UR
        {s[28], s[19]},  // Edge 6: UB
        {s[34], s[52]},  // Edge 7: UF
        {s[14], s[21]},  // Edge 8: LB
        {s[12], s[50]},  // Edge 9: LF
        {s[39], s[23]},  // Edge 10: RB
        {s[41], s[48]}   // Edge 11: RF
    };
    
    char centers[6] = {center_D, center_L, center_B, center_U, center_R, center_F};
    
    // Analyze corners: determine position and orientation
    for (int i = 0; i < 8; i++) {
        // Find which corner this is by matching sticker colors
        bool found = false;
        for (int pos = 0; pos < 8 && !found; pos++) {
            for (int orient = 0; orient < 3 && !found; orient++) {
                // Check if stickers match expected corner in this orientation
                if (corner_matches(corner_stickers[i], pos, orient, centers)) {
                    corner_pos[i] = pos;
                    corner_orient[i] = orient;
                    found = true;
                }
            }
        }
    }
    
    // Analyze edges: determine position and orientation  
    for (int i = 0; i < 12; i++) {
        // Find which edge this is by matching sticker colors
        bool found = false;
        for (int pos = 0; pos < 12 && !found; pos++) {
            for (int orient = 0; orient < 2 && !found; orient++) {
                // Check if stickers match expected edge in this orientation
                if (edge_matches(edge_stickers[i], pos, orient, centers)) {
                    edge_pos[i] = pos;
                    edge_orient[i] = orient;
                    found = true;
                }
            }
        }
    }
}

void CubeState::apply_move(Move move) {
    // Move application logic
    // Each move rotates specific corners and edges
    
    switch (move) {
        case U1: apply_u_move(1); break;
        case U2: apply_u_move(2); break;
        case U3: apply_u_move(3); break;
        case R1: apply_r_move(1); break;
        case R2: apply_r_move(2); break;
        case R3: apply_r_move(3); break;
        case F1: apply_f_move(1); break;
        case F2: apply_f_move(2); break;
        case F3: apply_f_move(3); break;
        case D1: apply_d_move(1); break;
        case D2: apply_d_move(2); break;
        case D3: apply_d_move(3); break;
        case L1: apply_l_move(1); break;
        case L2: apply_l_move(2); break;
        case L3: apply_l_move(3); break;
        case B1: apply_b_move(1); break;
        case B2: apply_b_move(2); break;
        case B3: apply_b_move(3); break;
    }
}

// Helper methods for move application
void CubeState::apply_u_move(int count) {
    for (int i = 0; i < count; i++) {
        // Rotate U face corners clockwise
        uint8_t temp_pos = corner_pos[0];
        uint8_t temp_orient = corner_orient[0];
        
        corner_pos[0] = corner_pos[1];
        corner_orient[0] = corner_orient[1];
        corner_pos[1] = corner_pos[2];
        corner_orient[1] = corner_orient[2];
        corner_pos[2] = corner_pos[3];
        corner_orient[2] = corner_orient[3];
        corner_pos[3] = temp_pos;
        corner_orient[3] = temp_orient;
        
        // Rotate U face edges
        temp_pos = edge_pos[0];
        temp_orient = edge_orient[0];
        
        edge_pos[0] = edge_pos[1];
        edge_orient[0] = edge_orient[1];
        edge_pos[1] = edge_pos[2];
        edge_orient[1] = edge_orient[2];
        edge_pos[2] = edge_pos[3];
        edge_orient[2] = edge_orient[3];
        edge_pos[3] = temp_pos;
        edge_orient[3] = temp_orient;
    }
}

void CubeState::apply_r_move(int count) {
    for (int c = 0; c < count; c++) {
        // Rotate corners: 1->2->5->6->1
        uint8_t temp_pos = corner_pos[1];
        uint8_t temp_orient = corner_orient[1];
        
        corner_pos[1] = corner_pos[2];
        corner_orient[1] = (corner_orient[2] + 1) % 3;
        corner_pos[2] = corner_pos[5];
        corner_orient[2] = (corner_orient[5] + 2) % 3;
        corner_pos[5] = corner_pos[6];
        corner_orient[5] = (corner_orient[6] + 1) % 3;
        corner_pos[6] = temp_pos;
        corner_orient[6] = (temp_orient + 2) % 3;
        
        // Rotate edges: 1->11->5->10->1
        temp_pos = edge_pos[1];
        temp_orient = edge_orient[1];
        
        edge_pos[1] = edge_pos[11];
        edge_orient[1] = edge_orient[11];
        edge_pos[11] = edge_pos[5];
        edge_orient[11] = edge_orient[5];
        edge_pos[5] = edge_pos[10];
        edge_orient[5] = edge_orient[10];
        edge_pos[10] = temp_pos;
        edge_orient[10] = temp_orient;
    }
}

void CubeState::apply_f_move(int count) {
    for (int c = 0; c < count; c++) {
        // Rotate corners: 2->3->4->5->2
        uint8_t temp_pos = corner_pos[2];
        uint8_t temp_orient = corner_orient[2];
        
        corner_pos[2] = corner_pos[3];
        corner_orient[2] = (corner_orient[3] + 2) % 3;
        corner_pos[3] = corner_pos[4];
        corner_orient[3] = (corner_orient[4] + 1) % 3;
        corner_pos[4] = corner_pos[5];
        corner_orient[4] = (corner_orient[5] + 2) % 3;
        corner_pos[5] = temp_pos;
        corner_orient[5] = (temp_orient + 1) % 3;
        
        // Rotate edges: 3->9->7->11->3
        temp_pos = edge_pos[3];
        temp_orient = edge_orient[3];
        
        edge_pos[3] = edge_pos[9];
        edge_orient[3] = edge_orient[9] ^ 1;
        edge_pos[9] = edge_pos[7];
        edge_orient[9] = edge_orient[7] ^ 1;
        edge_pos[7] = edge_pos[11];
        edge_orient[7] = edge_orient[11] ^ 1;
        edge_pos[11] = temp_pos;
        edge_orient[11] = temp_orient ^ 1;
    }
}

void CubeState::apply_d_move(int count) {
    for (int c = 0; c < count; c++) {
        // Rotate corners: 0->3->2->1->0
        uint8_t temp_pos = corner_pos[0];
        uint8_t temp_orient = corner_orient[0];
        
        corner_pos[0] = corner_pos[3];
        corner_orient[0] = corner_orient[3];
        corner_pos[3] = corner_pos[2];
        corner_orient[3] = corner_orient[2];
        corner_pos[2] = corner_pos[1];
        corner_orient[2] = corner_orient[1];
        corner_pos[1] = temp_pos;
        corner_orient[1] = temp_orient;
        
        // Rotate edges: 0->3->1->2->0
        temp_pos = edge_pos[0];
        temp_orient = edge_orient[0];
        
        edge_pos[0] = edge_pos[3];
        edge_orient[0] = edge_orient[3];
        edge_pos[3] = edge_pos[1];
        edge_orient[3] = edge_orient[1];
        edge_pos[1] = edge_pos[2];
        edge_orient[1] = edge_orient[2];
        edge_pos[2] = temp_pos;
        edge_orient[2] = temp_orient;
    }
}

void CubeState::apply_l_move(int count) {
    for (int c = 0; c < count; c++) {
        // Rotate corners: 0->4->7->3->0
        uint8_t temp_pos = corner_pos[0];
        uint8_t temp_orient = corner_orient[0];
        
        corner_pos[0] = corner_pos[4];
        corner_orient[0] = (corner_orient[4] + 2) % 3;
        corner_pos[4] = corner_pos[7];
        corner_orient[4] = (corner_orient[7] + 1) % 3;
        corner_pos[7] = corner_pos[3];
        corner_orient[7] = (corner_orient[3] + 2) % 3;
        corner_pos[3] = temp_pos;
        corner_orient[3] = (temp_orient + 1) % 3;
        
        // Rotate edges: 0->8->4->9->0
        temp_pos = edge_pos[0];
        temp_orient = edge_orient[0];
        
        edge_pos[0] = edge_pos[8];
        edge_orient[0] = edge_orient[8];
        edge_pos[8] = edge_pos[4];
        edge_orient[8] = edge_orient[4];
        edge_pos[4] = edge_pos[9];
        edge_orient[4] = edge_orient[9];
        edge_pos[9] = temp_pos;
        edge_orient[9] = temp_orient;
    }
}

void CubeState::apply_b_move(int count) {
    for (int c = 0; c < count; c++) {
        // Rotate corners: 0->1->6->7->0
        uint8_t temp_pos = corner_pos[0];
        uint8_t temp_orient = corner_orient[0];
        
        corner_pos[0] = corner_pos[1];
        corner_orient[0] = (corner_orient[1] + 1) % 3;
        corner_pos[1] = corner_pos[6];
        corner_orient[1] = (corner_orient[6] + 2) % 3;
        corner_pos[6] = corner_pos[7];
        corner_orient[6] = (corner_orient[7] + 1) % 3;
        corner_pos[7] = temp_pos;
        corner_orient[7] = (temp_orient + 2) % 3;
        
        // Rotate edges: 2->10->6->8->2
        temp_pos = edge_pos[2];
        temp_orient = edge_orient[2];
        
        edge_pos[2] = edge_pos[10];
        edge_orient[2] = edge_orient[10] ^ 1;
        edge_pos[10] = edge_pos[6];
        edge_orient[10] = edge_orient[6] ^ 1;
        edge_pos[6] = edge_pos[8];
        edge_orient[6] = edge_orient[8] ^ 1;
        edge_pos[8] = temp_pos;
        edge_orient[8] = temp_orient ^ 1;
    }
}

Phase1Coord CubeState::get_phase1_coord() const {
    Phase1Coord coord;
    
    // Calculate twist coordinate (corner orientation)
    coord.twist = 0;
    for (int i = 0; i < 7; i++) {
        coord.twist = coord.twist * 3 + corner_orient[i];
    }
    
    // Calculate flip coordinate (edge orientation)
    coord.flip = 0;
    for (int i = 0; i < 11; i++) {
        coord.flip = coord.flip * 2 + edge_orient[i];
    }
    
    // Calculate slice coordinate (position of FR, FL, BR, BL edges)
    coord.slice = 0;
    int k = 3;
    for (int i = 11; i >= 0; i--) {
        if (edge_pos[i] >= 8) {  // Slice edge
            coord.slice += binomial(i, k--);
        }
    }
    
    return coord;
}

Phase2Coord CubeState::get_phase2_coord() const {
    Phase2Coord coord;
    
    // Calculate corner permutation coordinate
    coord.corner_perm = 0;
    // Implementation depends on factorial number system
    
    // Calculate UD edge permutation coordinate
    coord.edge_perm = 0;
    // Implementation depends on factorial number system
    
    // Calculate slice edge permutation coordinate
    coord.slice_perm = 0;
    // Implementation for 4! permutations
    
    return coord;
}

bool CubeState::is_phase2() const {
    // Check if all edges are oriented and slice edges are in slice
    for (int i = 0; i < 12; i++) {
        if (edge_orient[i] != 0) {
            return false;
        }
    }
    
    // Check if all corners are oriented
    for (int i = 0; i < 8; i++) {
        if (corner_orient[i] != 0) {
            return false;
        }
    }
    
    // Check if slice edges are in correct group
    for (int i = 8; i < 12; i++) {
        if (edge_pos[i] < 8) {
            return false;
        }
    }
    
    return true;
}

bool CubeState::is_solved() const {
    // Check if cube is in solved state
    for (int i = 0; i < 8; i++) {
        if (corner_pos[i] != i || corner_orient[i] != 0) {
            return false;
        }
    }
    
    for (int i = 0; i < 12; i++) {
        if (edge_pos[i] != i || edge_orient[i] != 0) {
            return false;
        }
    }
    
    return true;
}

bool CubeState::is_valid() const {
    // Validate cube state
    
    // Check corner parity
    int corner_parity = 0;
    for (int i = 0; i < 8; i++) {
        corner_parity += corner_orient[i];
    }
    if (corner_parity % 3 != 0) {
        return false;
    }
    
    // Check edge parity
    int edge_parity = 0;
    for (int i = 0; i < 12; i++) {
        edge_parity += edge_orient[i];
    }
    if (edge_parity % 2 != 0) {
        return false;
    }
    
    // Check permutation parity
    // Count inversions in corner permutation
    int corner_inversions = 0;
    for (int i = 0; i < 8; i++) {
        for (int j = i + 1; j < 8; j++) {
            if (corner_pos[i] > corner_pos[j]) {
                corner_inversions++;
            }
        }
    }
    
    // Count inversions in edge permutation
    int edge_inversions = 0;
    for (int i = 0; i < 12; i++) {
        for (int j = i + 1; j < 12; j++) {
            if (edge_pos[i] > edge_pos[j]) {
                edge_inversions++;
            }
        }
    }
    
    // Corner and edge permutation parities must be equal
    if ((corner_inversions % 2) != (edge_inversions % 2)) {
        return false;
    }
    
    // Check for duplicate positions
    bool corner_used[8] = {false};
    bool edge_used[12] = {false};
    
    for (int i = 0; i < 8; i++) {
        if (corner_pos[i] >= 8 || corner_used[corner_pos[i]]) {
            return false;
        }
        corner_used[corner_pos[i]] = true;
    }
    
    for (int i = 0; i < 12; i++) {
        if (edge_pos[i] >= 12 || edge_used[edge_pos[i]]) {
            return false;
        }
        edge_used[edge_pos[i]] = true;
    }
    
    return true;
}

// Helper function for binomial coefficients
int CubeState::binomial(int n, int k) const {
    if (k > n || k < 0) return 0;
    if (k == 0 || k == n) return 1;
    
    int result = 1;
    for (int i = 0; i < k; i++) {
        result = result * (n - i) / (i + 1);
    }
    return result;
}

// Helper function to check if corner stickers match expected corner in given orientation
bool CubeState::corner_matches(const char stickers[3], int corner_pos, int orientation, const char centers[6]) const {
    // Define which faces each corner touches in standard orientation
    // Corner positions: 0=DLB, 1=DRB, 2=DRF, 3=DLF, 4=ULF, 5=URF, 6=URB, 7=ULB
    // Faces: 0=D, 1=L, 2=B, 3=U, 4=R, 5=F
    
    int corner_faces[8][3] = {
        {0, 1, 2}, // Corner 0: D, L, B
        {0, 4, 2}, // Corner 1: D, R, B  
        {0, 4, 5}, // Corner 2: D, R, F
        {0, 1, 5}, // Corner 3: D, L, F
        {3, 1, 5}, // Corner 4: U, L, F
        {3, 4, 5}, // Corner 5: U, R, F
        {3, 4, 2}, // Corner 6: U, R, B
        {3, 1, 2}  // Corner 7: U, L, B
    };
    
    // Check if the three stickers match the expected corner with given orientation
    for (int i = 0; i < 3; i++) {
        int face_index = corner_faces[corner_pos][(i + orientation) % 3];
        if (stickers[i] != centers[face_index]) {
            return false;
        }
    }
    
    return true;
}

// Helper function to check if edge stickers match expected edge in given orientation  
bool CubeState::edge_matches(const char stickers[2], int edge_pos, int orientation, const char centers[6]) const {
    // Define which faces each edge touches
    // Edge positions: 0=DL, 1=DR, 2=DB, 3=DF, 4=UL, 5=UR, 6=UB, 7=UF, 8=LB, 9=LF, 10=RB, 11=RF
    // Faces: 0=D, 1=L, 2=B, 3=U, 4=R, 5=F
    
    int edge_faces[12][2] = {
        {0, 1}, // Edge 0: D, L
        {0, 4}, // Edge 1: D, R
        {0, 2}, // Edge 2: D, B  
        {0, 5}, // Edge 3: D, F
        {3, 1}, // Edge 4: U, L
        {3, 4}, // Edge 5: U, R
        {3, 2}, // Edge 6: U, B
        {3, 5}, // Edge 7: U, F
        {1, 2}, // Edge 8: L, B
        {1, 5}, // Edge 9: L, F
        {4, 2}, // Edge 10: R, B
        {4, 5}  // Edge 11: R, F
    };
    
    // Check if the two stickers match the expected edge with given orientation
    for (int i = 0; i < 2; i++) {
        int face_index = edge_faces[edge_pos][(i + orientation) % 2];
        if (stickers[i] != centers[face_index]) {
            return false;
        }
    }
    
    return true;
}

} // namespace kociemba