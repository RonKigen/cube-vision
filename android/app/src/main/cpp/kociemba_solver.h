#ifndef KOCIEMBA_SOLVER_H
#define KOCIEMBA_SOLVER_H

#include <string>
#include <vector>
#include <cstdint>

// Kociemba two-phase algorithm implementation
// Based on Herbert Kociemba's reference implementation

namespace kociemba {

// Move constants
enum Move {
    U1 = 0, U2, U3, R1, R2, R3, F1, F2, F3,
    D1, D2, D3, L1, L2, L3, B1, B2, B3
};

// Move names for string conversion
extern const char* move_names[];

// Phase 1 coordinates
struct Phase1Coord {
    uint16_t twist;     // Corner orientation (0-2186)
    uint16_t flip;      // Edge orientation (0-2047)
    uint16_t slice;     // Slice edge permutation (0-11879)
};

// Phase 2 coordinates  
struct Phase2Coord {
    uint16_t corner_perm;   // Corner permutation (0-40319)
    uint16_t edge_perm;     // UD edge permutation (0-40319)
    uint16_t slice_perm;    // Slice edge permutation (0-23)
};

// Cube representation for solving
class CubeState {
public:
    // Constructor from Kociemba string (DLBURF format)
    CubeState(const std::string& kociemba_string);
    
    // Default scrambled state
    CubeState();
    
    // Apply a move to the cube
    void apply_move(Move move);
    
    // Get phase 1 coordinates
    Phase1Coord get_phase1_coord() const;
    
    // Get phase 2 coordinates
    Phase2Coord get_phase2_coord() const;
    
    // Check if cube is in phase 2 subgroup
    bool is_phase2() const;
    
    // Check if cube is solved
    bool is_solved() const;
    
    // Validate cube state
    bool is_valid() const;
    
private:
    // Cube representation: corner orientations, corner positions,
    // edge orientations, edge positions
    uint8_t corner_orient[8];   // 0-2 for each corner
    uint8_t corner_pos[8];      // 0-7 corner positions
    uint8_t edge_orient[12];    // 0-1 for each edge  
    uint8_t edge_pos[12];       // 0-11 edge positions
    
    void parse_kociemba_string(const std::string& s);
    
    // Move application helpers
    void apply_u_move(int count);
    void apply_r_move(int count);
    void apply_f_move(int count);
    void apply_d_move(int count);
    void apply_l_move(int count);
    void apply_b_move(int count);
    
    // Utility functions
    int binomial(int n, int k) const;
    
    // Helper functions for parsing Kociemba string
    bool corner_matches(const char stickers[3], int corner_pos, int orientation, const char centers[6]) const;
    bool edge_matches(const char stickers[2], int edge_pos, int orientation, const char centers[6]) const;
};

// Pattern database manager
class PatternDB {
public:
    // Initialize from asset directory
    static bool load_from_assets(const char* asset_path);
    
    // Phase 1 pruning tables
    static uint8_t get_phase1_distance(const Phase1Coord& coord);
    
    // Phase 2 pruning tables
    static uint8_t get_phase2_distance(const Phase2Coord& coord);
    
    // Check if databases are loaded
    static bool is_initialized();
    
private:
    static bool initialized;
    
    // min2phase pattern databases (int arrays)
    static int* UDSliceTwistPrun;
    static int* UDSliceFlipPrun; 
    static int* TwistFlipPrun;
    static int* MCPermPrun;
    static int* EPermCCombPPrun;
    
    // Legacy move tables (kept for compatibility)
    static uint16_t* twist_move_table;
    static uint16_t* flip_move_table;
    static uint16_t* slice_move_table;
    static uint16_t* corner_move_table;
    static uint16_t* edge_move_table;
    
    // Legacy pruning tables (kept for compatibility)
    static uint8_t* phase1_pruning;
    static uint8_t* phase2_pruning;
    
    static bool load_table(const char* filename, void** dest, size_t size);
    static bool load_int_table(const char* filename, int** dest, int expected_length);
    
public:
    static void cleanup(); // Cleanup method to free memory
};

// Two-phase solver
class Solver {
public:
    // Solve cube and return move sequence
    // Returns empty vector if no solution found
    static std::vector<Move> solve(const CubeState& cube, int max_length = 22);
    
    // Convert move sequence to string notation
    static std::string moves_to_string(const std::vector<Move>& moves);
    
    // Convert string notation to moves
    static std::vector<Move> string_to_moves(const std::string& move_string);
    
private:
    static std::vector<Move> phase1_search(const CubeState& cube, int max_length);
    static std::vector<Move> phase2_search(const CubeState& cube, int max_length);
    
    // IDA* search
    static bool ida_star_phase1(CubeState& cube, std::vector<Move>& moves, 
                               int depth, int max_depth, int last_move);
    static bool ida_star_phase2(CubeState& cube, std::vector<Move>& moves,
                               int depth, int max_depth, int last_move);
    
    // Move utilities
    static bool is_redundant_move(Move current, int last_move);
    static Move get_inverse_move(Move move);
    static Move parse_move_string(const std::string& move_str);
};

} // namespace kociemba

// C API for FFI
extern "C" {
    // Initialize solver with pattern databases
    bool kociemba_init(const char* asset_path);
    
    // Solve cube from Kociemba string
    // Returns null-terminated move string, caller must free()
    char* kociemba_solve(const char* kociemba_string);
    
    // Validate cube state
    bool kociemba_validate(const char* kociemba_string);
    
    // Get solver info
    const char* kociemba_version();
}

#endif // KOCIEMBA_SOLVER_H