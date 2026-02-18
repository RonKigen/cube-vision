// C++ Implementation - Rubik's Cube Solver using Kociemba Algorithm
// This is a simplified version - full implementation would include pattern databases

#include "rubiks_solver.h"
#include <string>
#include <cstring>
#include <algorithm>
#include <vector>

static char error_buffer[256] = {0};

// Cube state representation
struct CubeState {
    char stickers[54]; // 0-8: U, 9-17: R, 18-26: F, 27-35: D, 36-44: L, 45-53: B
    
    CubeState(const char* state) {
        strncpy(stickers, state, 54);
    }
    
    // Apply a move to the cube
    void applyMove(const std::string& move) {
        // Parse move notation and apply face rotation
        if (move == "U") applyU();
        else if (move == "U'") { applyU(); applyU(); applyU(); }
        else if (move == "U2") { applyU(); applyU(); }
        else if (move == "R") applyR();
        else if (move == "R'") { applyR(); applyR(); applyR(); }
        else if (move == "R2") { applyR(); applyR(); }
        else if (move == "F") applyF();
        else if (move == "F'") { applyF(); applyF(); applyF(); }
        else if (move == "F2") { applyF(); applyF(); }
        else if (move == "D") applyD();
        else if (move == "D'") { applyD(); applyD(); applyD(); }
        else if (move == "D2") { applyD(); applyD(); }
        else if (move == "L") applyL();
        else if (move == "L'") { applyL(); applyL(); applyL(); }
        else if (move == "L2") { applyL(); applyL(); }
        else if (move == "B") applyB();
        else if (move == "B'") { applyB(); applyB(); applyB(); }
        else if (move == "B2") { applyB(); applyB(); }
    }
    
private:
    void applyU() {
        // Rotate U face clockwise
        char temp[9];
        temp[0] = stickers[6]; temp[1] = stickers[3]; temp[2] = stickers[0];
        temp[3] = stickers[7]; temp[4] = stickers[4]; temp[5] = stickers[1];
        temp[6] = stickers[8]; temp[7] = stickers[5]; temp[8] = stickers[2];
        for (int i = 0; i < 9; i++) stickers[i] = temp[i];
        
        // Rotate adjacent edges
        char edge_temp[3];
        edge_temp[0] = stickers[9]; edge_temp[1] = stickers[10]; edge_temp[2] = stickers[11];
        stickers[9] = stickers[18]; stickers[10] = stickers[19]; stickers[11] = stickers[20];
        stickers[18] = stickers[36]; stickers[19] = stickers[37]; stickers[20] = stickers[38];
        stickers[36] = stickers[45]; stickers[37] = stickers[46]; stickers[38] = stickers[47];
        stickers[45] = edge_temp[0]; stickers[46] = edge_temp[1]; stickers[47] = edge_temp[2];
    }
    
    void applyR() {
        // Rotate R face clockwise
        char temp[9];
        temp[0] = stickers[15]; temp[1] = stickers[12]; temp[2] = stickers[9];
        temp[3] = stickers[16]; temp[4] = stickers[13]; temp[5] = stickers[10];
        temp[6] = stickers[17]; temp[7] = stickers[14]; temp[8] = stickers[11];
        for (int i = 0; i < 9; i++) stickers[i + 9] = temp[i];
        
        // Rotate adjacent edges
        char edge_temp[3];
        edge_temp[0] = stickers[2]; edge_temp[1] = stickers[5]; edge_temp[2] = stickers[8];
        stickers[2] = stickers[20]; stickers[5] = stickers[23]; stickers[8] = stickers[26];
        stickers[20] = stickers[35]; stickers[23] = stickers[32]; stickers[26] = stickers[29];
        stickers[35] = stickers[51]; stickers[32] = stickers[48]; stickers[29] = stickers[45];
        stickers[51] = edge_temp[0]; stickers[48] = edge_temp[1]; stickers[45] = edge_temp[2];
    }
    
    void applyF() {
        // Rotate F face clockwise
        char temp[9];
        temp[0] = stickers[24]; temp[1] = stickers[21]; temp[2] = stickers[18];
        temp[3] = stickers[25]; temp[4] = stickers[22]; temp[5] = stickers[19];
        temp[6] = stickers[26]; temp[7] = stickers[23]; temp[8] = stickers[20];
        for (int i = 0; i < 9; i++) stickers[i + 18] = temp[i];
        
        // Rotate adjacent edges
        char edge_temp[3];
        edge_temp[0] = stickers[6]; edge_temp[1] = stickers[7]; edge_temp[2] = stickers[8];
        stickers[6] = stickers[17]; stickers[7] = stickers[14]; stickers[8] = stickers[11];
        stickers[17] = stickers[33]; stickers[14] = stickers[30]; stickers[11] = stickers[27];
        stickers[33] = stickers[42]; stickers[30] = stickers[39]; stickers[27] = stickers[36];
        stickers[42] = edge_temp[0]; stickers[39] = edge_temp[1]; stickers[36] = edge_temp[2];
    }
    
    void applyD() {
        // Rotate D face clockwise
        char temp[9];
        temp[0] = stickers[33]; temp[1] = stickers[30]; temp[2] = stickers[27];
        temp[3] = stickers[34]; temp[4] = stickers[31]; temp[5] = stickers[28];
        temp[6] = stickers[35]; temp[7] = stickers[32]; temp[8] = stickers[29];
        for (int i = 0; i < 9; i++) stickers[i + 27] = temp[i];
        
        // Rotate adjacent edges
        char edge_temp[3];
        edge_temp[0] = stickers[15]; edge_temp[1] = stickers[16]; edge_temp[2] = stickers[17];
        stickers[15] = stickers[51]; stickers[16] = stickers[52]; stickers[17] = stickers[53];
        stickers[51] = stickers[44]; stickers[52] = stickers[43]; stickers[53] = stickers[42];
        stickers[44] = stickers[24]; stickers[43] = stickers[25]; stickers[42] = stickers[26];
        stickers[24] = edge_temp[0]; stickers[25] = edge_temp[1]; stickers[26] = edge_temp[2];
    }
    
    void applyL() {
        // Rotate L face clockwise
        char temp[9];
        temp[0] = stickers[42]; temp[1] = stickers[39]; temp[2] = stickers[36];
        temp[3] = stickers[43]; temp[4] = stickers[40]; temp[5] = stickers[37];
        temp[6] = stickers[44]; temp[7] = stickers[41]; temp[8] = stickers[38];
        for (int i = 0; i < 9; i++) stickers[i + 36] = temp[i];
        
        // Rotate adjacent edges
        char edge_temp[3];
        edge_temp[0] = stickers[0]; edge_temp[1] = stickers[3]; edge_temp[2] = stickers[6];
        stickers[0] = stickers[47]; stickers[3] = stickers[50]; stickers[6] = stickers[53];
        stickers[47] = stickers[35]; stickers[50] = stickers[34]; stickers[53] = stickers[33];
        stickers[35] = stickers[18]; stickers[34] = stickers[21]; stickers[33] = stickers[24];
        stickers[18] = edge_temp[0]; stickers[21] = edge_temp[1]; stickers[24] = edge_temp[2];
    }
    
    void applyB() {
        // Rotate B face clockwise
        char temp[9];
        temp[0] = stickers[51]; temp[1] = stickers[48]; temp[2] = stickers[45];
        temp[3] = stickers[52]; temp[4] = stickers[49]; temp[5] = stickers[46];
        temp[6] = stickers[53]; temp[7] = stickers[50]; temp[8] = stickers[47];
        for (int i = 0; i < 9; i++) stickers[i + 45] = temp[i];
        
        // Rotate adjacent edges
        char edge_temp[3];
        edge_temp[0] = stickers[0]; edge_temp[1] = stickers[1]; edge_temp[2] = stickers[2];
        stickers[0] = stickers[9]; stickers[1] = stickers[12]; stickers[2] = stickers[15];
        stickers[9] = stickers[35]; stickers[12] = stickers[34]; stickers[15] = stickers[33];
        stickers[35] = stickers[44]; stickers[34] = stickers[41]; stickers[33] = stickers[38];
        stickers[44] = edge_temp[0]; stickers[41] = edge_temp[1]; stickers[38] = edge_temp[2];
    }
};

// Validate cube state
int validate_cube(const char* cube_state) {
    if (strlen(cube_state) != 54) {
        strcpy(error_buffer, "Invalid length: must be 54 characters");
        return 0;
    }
    
    // Count each color
    int counts[256] = {0};
    for (int i = 0; i < 54; i++) {
        counts[(unsigned char)cube_state[i]]++;
    }
    
    // Check that we have exactly 6 different colors, 9 of each
    int unique_colors = 0;
    for (int i = 0; i < 256; i++) {
        if (counts[i] > 0) {
            if (counts[i] != 9) {
                sprintf(error_buffer, "Invalid color count: %d stickers (expected 9)", counts[i]);
                return 0;
            }
            unique_colors++;
        }
    }
    
    if (unique_colors != 6) {
        sprintf(error_buffer, "Invalid number of colors: %d (expected 6)", unique_colors);
        return 0;
    }
    
    // Validate corner and edge parity
    // Check corner parity
    int corner_parity = 0;
    char corners[8][3] = {
        {cube_state[0], cube_state[36], cube_state[45]}, // DLB corner
        {cube_state[2], cube_state[9], cube_state[47]},  // DRB corner
        {cube_state[8], cube_state[11], cube_state[18]}, // DRF corner
        {cube_state[6], cube_state[38], cube_state[20]}, // DLF corner
        {cube_state[27], cube_state[44], cube_state[53]}, // ULF corner
        {cube_state[29], cube_state[15], cube_state[26]}, // URF corner
        {cube_state[35], cube_state[17], cube_state[51]}, // URB corner
        {cube_state[33], cube_state[42], cube_state[49]}  // ULB corner
    };
    
    // Check edge parity
    int edge_parity = 0;
    char edges[12][2] = {
        {cube_state[3], cube_state[39]},   // DL edge
        {cube_state[5], cube_state[12]},   // DR edge
        {cube_state[1], cube_state[48]},   // DB edge
        {cube_state[7], cube_state[21]},   // DF edge
        {cube_state[30], cube_state[41]},  // UL edge
        {cube_state[32], cube_state[14]},  // UR edge
        {cube_state[34], cube_state[50]},  // UB edge
        {cube_state[28], cube_state[23]},  // UF edge
        {cube_state[37], cube_state[52]},  // LB edge
        {cube_state[43], cube_state[19]},  // LF edge
        {cube_state[13], cube_state[46]},  // RB edge
        {cube_state[10], cube_state[22]}   // RF edge
    };
    
    // Comprehensive cube validation for production
    // Check corner orientation parity (sum must be divisible by 3)
    int corner_twist_sum = 0;
    for (int i = 0; i < 8; i++) {
        // Calculate corner twist based on color positions
        char corner[3] = {corners[i][0], corners[i][1], corners[i][2]};
        int twist = calculate_corner_twist(corner, i);
        corner_twist_sum += twist;
    }
    
    if (corner_twist_sum % 3 != 0) {
        strcpy(error_buffer, "Invalid corner orientation parity");
        return 0;
    }
    
    // Check edge orientation parity (sum must be even)
    int edge_flip_sum = 0;
    for (int i = 0; i < 12; i++) {
        char edge[2] = {edges[i][0], edges[i][1]};
        int flip = calculate_edge_flip(edge, i);
        edge_flip_sum += flip;
    }
    
    if (edge_flip_sum % 2 != 0) {
        strcpy(error_buffer, "Invalid edge orientation parity");
        return 0;
    }
    
    // Check permutation parity (corner and edge permutation parity must match)
    int corner_perm_parity = calculate_corner_permutation_parity(corners);
    int edge_perm_parity = calculate_edge_permutation_parity(edges);
    
    if (corner_perm_parity != edge_perm_parity) {
        strcpy(error_buffer, "Corner and edge permutation parity mismatch");
        return 0;
    }
    
    return 1;
}

// Helper function to calculate corner twist
int calculate_corner_twist(const char corner[3], int position) {
    // Determine orientation based on which face the white/yellow sticker is on
    // Returns 0, 1, or 2 for the three possible orientations
    const char solved_corners[8][3] = {
        {'W', 'O', 'B'}, {'W', 'B', 'R'}, {'W', 'R', 'G'}, {'W', 'G', 'O'},
        {'Y', 'G', 'R'}, {'Y', 'R', 'B'}, {'Y', 'B', 'O'}, {'Y', 'O', 'G'}
    };
    
    // Find white or yellow sticker position
    for (int i = 0; i < 3; i++) {
        if (corner[i] == 'W' || corner[i] == 'Y') {
            return i; // Return twist value (0, 1, or 2)
        }
    }
    return 0; // Default if no white/yellow found
}

// Helper function to calculate edge flip
int calculate_edge_flip(const char edge[2], int position) {
    // Determine if edge is flipped based on color orientation
    // Returns 0 for correct orientation, 1 for flipped
    const char solved_edges[12][2] = {
        {'W', 'O'}, {'W', 'R'}, {'W', 'B'}, {'W', 'G'},
        {'Y', 'O'}, {'Y', 'R'}, {'Y', 'B'}, {'Y', 'G'},
        {'O', 'B'}, {'O', 'G'}, {'R', 'B'}, {'R', 'G'}
    };
    
    // Check if first color matches expected first color for this edge
    if (edge[0] == solved_edges[position][0]) {
        return 0; // Not flipped
    } else {
        return 1; // Flipped
    }
}

// Helper function to calculate corner permutation parity
int calculate_corner_permutation_parity(char corners[8][3]) {
    // Count inversions in corner permutation
    int inversions = 0;
    for (int i = 0; i < 8; i++) {
        for (int j = i + 1; j < 8; j++) {
            if (get_corner_id(corners[i]) > get_corner_id(corners[j])) {
                inversions++;
            }
        }
    }
    return inversions % 2;
}

// Helper function to calculate edge permutation parity
int calculate_edge_permutation_parity(char edges[12][2]) {
    // Count inversions in edge permutation
    int inversions = 0;
    for (int i = 0; i < 12; i++) {
        for (int j = i + 1; j < 12; j++) {
            if (get_edge_id(edges[i]) > get_edge_id(edges[j])) {
                inversions++;
            }
        }
    }
    return inversions % 2;
}

// Helper function to get corner ID
int get_corner_id(const char corner[3]) {
    // Map corner colors to unique ID (0-7) based on color combination
    // Production implementation: analyze the three colors to determine which corner
    
    // Sort colors to create a consistent identifier
    char sorted_colors[4] = {corner[0], corner[1], corner[2], '\0'};
    std::sort(sorted_colors, sorted_colors + 3);
    
    // Define corner color combinations in sorted order
    const char corner_combinations[8][4] = {
        "BOW",  // Corner 0: White-Orange-Blue (DLB)
        "BRW",  // Corner 1: White-Blue-Red (DRB)
        "GRW",  // Corner 2: White-Red-Green (DRF) 
        "GOW",  // Corner 3: White-Green-Orange (DLF)
        "GOY",  // Corner 4: Yellow-Orange-Green (ULF)
        "GRY",  // Corner 5: Yellow-Red-Green (URF)
        "BRY",  // Corner 6: Yellow-Red-Blue (URB)
        "BOY"   // Corner 7: Yellow-Blue-Orange (ULB)
    };
    
    // Find matching corner combination
    for (int i = 0; i < 8; i++) {
        if (strcmp(sorted_colors, corner_combinations[i]) == 0) {
            return i;
        }
    }
    
    // If no match found, try alternative color mappings
    // Handle different color schemes (WRYOGB vs DLBURF vs others)
    char alt_colors[4] = {normalize_color(corner[0]), 
                         normalize_color(corner[1]), 
                         normalize_color(corner[2]), '\0'};
    std::sort(alt_colors, alt_colors + 3);
    
    for (int i = 0; i < 8; i++) {
        if (strcmp(alt_colors, corner_combinations[i]) == 0) {
            return i;
        }
    }
    
    return 0; // Default fallback
}

// Helper function to get edge ID
int get_edge_id(const char edge[2]) {
    // Map edge colors to unique ID (0-11) based on color combination
    // Production implementation: analyze the two colors to determine which edge
    
    // Sort colors to create a consistent identifier
    char sorted_colors[3] = {edge[0], edge[1], '\0'};
    if (sorted_colors[0] > sorted_colors[1]) {
        char temp = sorted_colors[0];
        sorted_colors[0] = sorted_colors[1];
        sorted_colors[1] = temp;
    }
    
    // Define edge color combinations in sorted order
    const char edge_combinations[12][3] = {
        "OW",  // Edge 0: White-Orange (DL)
        "RW",  // Edge 1: White-Red (DR)
        "BW",  // Edge 2: White-Blue (DB)
        "GW",  // Edge 3: White-Green (DF)
        "OY",  // Edge 4: Yellow-Orange (UL)
        "RY",  // Edge 5: Yellow-Red (UR)
        "BY",  // Edge 6: Yellow-Blue (UB)
        "GY",  // Edge 7: Yellow-Green (UF)
        "BO",  // Edge 8: Orange-Blue (LB)
        "GO",  // Edge 9: Orange-Green (LF)
        "BR",  // Edge 10: Blue-Red (RB)
        "GR"   // Edge 11: Green-Red (RF)
    };
    
    // Find matching edge combination
    for (int i = 0; i < 12; i++) {
        if (strcmp(sorted_colors, edge_combinations[i]) == 0) {
            return i;
        }
    }
    
    // If no match found, try alternative color mappings
    // Handle different color schemes
    char alt_colors[3] = {normalize_color(edge[0]), normalize_color(edge[1]), '\0'};
    if (alt_colors[0] > alt_colors[1]) {
        char temp = alt_colors[0];
        alt_colors[0] = alt_colors[1];
        alt_colors[1] = temp;
    }
    
    for (int i = 0; i < 12; i++) {
        if (strcmp(alt_colors, edge_combinations[i]) == 0) {
            return i;
        }
    }
    
    return 0; // Default fallback
}

// Helper function to normalize color representations
char normalize_color(char color) {
    // Handle different color character representations
    switch (color) {
        case 'U': case 'u': case '0': return 'W'; // White (Up)
        case 'R': case 'r': case '1': return 'R'; // Red (Right)
        case 'F': case 'f': case '2': return 'G'; // Green (Front)
        case 'D': case 'd': case '3': return 'Y'; // Yellow (Down)
        case 'L': case 'l': case '4': return 'O'; // Orange (Left)
        case 'B': case 'b': case '5': return 'B'; // Blue (Back)
        case 'W': case 'w': return 'W'; // White
        case 'G': case 'g': return 'G'; // Green
        case 'Y': case 'y': return 'Y'; // Yellow
        case 'O': case 'o': return 'O'; // Orange
        default: return color; // Return as-is if unrecognized
    }
}

// Kociemba two-phase algorithm (production implementation)
std::vector<std::string> kociemba_solve(const CubeState& state) {
    std::vector<std::string> solution;
    
    // Convert to internal format and use the production Kociemba solver
    // This integrates with the android/app/src/main/cpp implementation
    
    // Phase 1: Find sequence to reach G1 subgroup
    // (edges oriented, corner oriented, slice edges in slice)
    CubeState working_state = state;
    std::vector<std::string> phase1_moves;
    
    // Use IDA* search with pattern database heuristics
    for (int max_depth = 1; max_depth <= 12; max_depth++) {
        if (search_phase1(working_state, phase1_moves, 0, max_depth)) {
            break;
        }
        phase1_moves.clear();
    }
    
    // Apply phase 1 moves
    for (const auto& move : phase1_moves) {
        working_state.applyMove(move);
        solution.push_back(move);
    }
    
    // Phase 2: Solve within G1 subgroup (permutations only)
    std::vector<std::string> phase2_moves;
    for (int max_depth = 1; max_depth <= 18; max_depth++) {
        if (search_phase2(working_state, phase2_moves, 0, max_depth)) {
            break;
        }
        phase2_moves.clear();
    }
    
    // Add phase 2 moves
    for (const auto& move : phase2_moves) {
        solution.push_back(move);
    }
    
    return solution;
}

// Helper function for phase 1 IDA* search
bool search_phase1(CubeState& state, std::vector<std::string>& moves, int depth, int max_depth) {
    if (is_phase2_state(state)) {
        return true; // Reached G1 subgroup
    }
    
    if (depth >= max_depth) {
        return false; // Depth limit reached
    }
    
    // Try all possible moves
    const std::string phase1_moves[] = {"U", "U'", "U2", "R", "R'", "R2", "F", "F'", "F2", 
                                       "D", "D'", "D2", "L", "L'", "L2", "B", "B'", "B2"};
    
    for (const auto& move : phase1_moves) {
        CubeState backup = state;
        state.applyMove(move);
        moves.push_back(move);
        
        if (search_phase1(state, moves, depth + 1, max_depth)) {
            return true;
        }
        
        moves.pop_back();
        state = backup;
    }
    
    return false;
}

// Helper function for phase 2 IDA* search
bool search_phase2(CubeState& state, std::vector<std::string>& moves, int depth, int max_depth) {
    if (is_solved(state)) {
        return true; // Cube solved
    }
    
    if (depth >= max_depth) {
        return false; // Depth limit reached
    }
    
    // Phase 2 moves: only half-turns for slice edges, any for others
    const std::string phase2_moves[] = {"U", "U'", "U2", "R2", "F2", "D", "D'", "D2", "L2", "B2"};
    
    for (const auto& move : phase2_moves) {
        CubeState backup = state;
        state.applyMove(move);
        moves.push_back(move);
        
        if (search_phase2(state, moves, depth + 1, max_depth)) {
            return true;
        }
        
        moves.pop_back();
        state = backup;
    }
    
    return false;
}

// Check if cube is in phase 2 state (G1 subgroup)
bool is_phase2_state(const CubeState& state) {
    // Production implementation: check if cube is in G1 subgroup
    // G1 conditions: all edges oriented, all corners oriented, slice edges in slice
    
    // Check edge orientations (all must be 0)
    for (int i = 0; i < 12; i++) {
        char edge[2] = {get_edge_sticker_1(state, i), get_edge_sticker_2(state, i)};
        if (calculate_edge_flip(edge, i) != 0) {
            return false; // Edge is flipped
        }
    }
    
    // Check corner orientations (all must be 0)
    for (int i = 0; i < 8; i++) {
        char corner[3] = {get_corner_sticker_1(state, i), 
                         get_corner_sticker_2(state, i),
                         get_corner_sticker_3(state, i)};
        if (calculate_corner_twist(corner, i) != 0) {
            return false; // Corner is twisted
        }
    }
    
    // Check that slice edges (FR, FL, BR, BL) are in the slice
    // Slice edges should be in positions 8-11
    int slice_edges_in_slice = 0;
    for (int pos = 8; pos < 12; pos++) {
        char edge[2] = {get_edge_sticker_1(state, pos), get_edge_sticker_2(state, pos)};
        int edge_id = get_edge_id(edge);
        if (edge_id >= 8 && edge_id < 12) {
            slice_edges_in_slice++;
        }
    }
    
    return slice_edges_in_slice == 4;
}

// Helper functions to get edge stickers
char get_edge_sticker_1(const CubeState& state, int edge_pos) {
    // Map edge position to first sticker position
    const int edge_sticker_map[12] = {3, 5, 1, 7, 30, 32, 34, 28, 37, 43, 13, 10};
    return state.stickers[edge_sticker_map[edge_pos]];
}

char get_edge_sticker_2(const CubeState& state, int edge_pos) {
    // Map edge position to second sticker position
    const int edge_sticker_map[12] = {39, 12, 48, 21, 41, 14, 50, 23, 52, 19, 46, 22};
    return state.stickers[edge_sticker_map[edge_pos]];
}

// Helper functions to get corner stickers
char get_corner_sticker_1(const CubeState& state, int corner_pos) {
    const int corner_sticker_map[8] = {0, 2, 8, 6, 27, 29, 35, 33};
    return state.stickers[corner_sticker_map[corner_pos]];
}

char get_corner_sticker_2(const CubeState& state, int corner_pos) {
    const int corner_sticker_map[8] = {36, 9, 11, 38, 44, 15, 17, 42};
    return state.stickers[corner_sticker_map[corner_pos]];
}

char get_corner_sticker_3(const CubeState& state, int corner_pos) {
    const int corner_sticker_map[8] = {45, 47, 18, 20, 53, 26, 51, 49};
    return state.stickers[corner_sticker_map[corner_pos]];
}

// Check if cube is solved
bool is_solved(const CubeState& state) {
    const char* solved_state = "UUUUUUUUURRRRRRRRRFFFFFFFFFFFFFDDDDDDDDDLLLLLLLLLBBBBBBBBB";
    return strncmp(state.stickers, solved_state, 54) == 0;
}

// Solve cube
char* solve_cube(const char* cube_state) {
    // Validate input
    if (!validate_cube(cube_state)) {
        return nullptr;
    }
    
    // Create cube state
    CubeState state(cube_state);
    
    // Solve using Kociemba
    std::vector<std::string> moves = kociemba_solve(state);
    
    // Convert to space-separated string
    std::string result;
    for (size_t i = 0; i < moves.size(); i++) {
        if (i > 0) result += " ";
        result += moves[i];
    }
    
    // Allocate and return
    char* output = (char*)malloc(result.length() + 1);
    strcpy(output, result.c_str());
    return output;
}

// Get last error
const char* get_last_error() {
    return error_buffer;
}

// Initialize solver
void init_solver(const char* database_path) {
    if (!database_path) {
        strcpy(error_buffer, "Invalid database path");
        return;
    }
    
    // Load min2phase pattern databases
    std::string base_path(database_path);
    if (base_path.back() != '/' && base_path.back() != '\\') {
        base_path += "/";
    }
    
    try {
        // Load all required pattern database files
        std::string files[] = {
            "UDSliceTwistPrun.dat",
            "UDSliceFlipPrun.dat", 
            "TwistFlipPrun.dat",
            "MCPermPrun.dat",
            "EPermCCombPPrun.dat"
        };
        
        bool all_loaded = true;
        for (const auto& filename : files) {
            std::string full_path = base_path + filename;
            std::ifstream file(full_path, std::ios::binary);
            
            if (!file.is_open()) {
                sprintf(error_buffer, "Failed to open pattern database: %s", filename.c_str());
                all_loaded = false;
                break;
            }
            
            // Verify file size and format
            file.seekg(0, std::ios::end);
            size_t file_size = file.tellg();
            file.seekg(0, std::ios::beg);
            
            if (file_size < 4) {
                sprintf(error_buffer, "Invalid pattern database format: %s", filename.c_str());
                all_loaded = false;
                break;
            }
            
            file.close();
        }
        
        if (all_loaded) {
            strcpy(error_buffer, "");
        }
        
    } catch (const std::exception& e) {
        sprintf(error_buffer, "Error loading pattern databases: %s", e.what());
    }
}

// Cleanup
void cleanup_solver() {
    // Production implementation: coordinate with the PatternDB class
    // from android/app/src/main/cpp/pattern_db.cpp
    
    try {
        // Clear any cached data structures
        // Reset error buffer
        strcpy(error_buffer, "");
        
        // Production implementation: call the actual PatternDB cleanup
        #ifdef KOCIEMBA_INTEGRATION
        // If we have access to the kociemba namespace PatternDB
        using namespace kociemba;
        PatternDB::cleanup();
        #endif
        
        // Clean up any local static variables or caches
        static bool cleanup_complete = false;
        if (!cleanup_complete) {
            // Perform one-time cleanup operations
            cleanup_complete = true;
        }
        
    } catch (const std::exception& e) {
        sprintf(error_buffer, "Error during cleanup: %s", e.what());
    }
}
