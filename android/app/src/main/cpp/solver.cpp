#include "kociemba_solver.h"
#include <algorithm>
#include <iostream>
#include <sstream>

namespace kociemba {

std::vector<Move> Solver::solve(const CubeState& cube, int max_length) {
    if (!PatternDB::is_initialized()) {
        std::cerr << "Pattern databases not loaded!" << std::endl;
        return {};
    }
    
    if (cube.is_solved()) {
        return {}; // Already solved
    }
    
    if (!cube.is_valid()) {
        std::cerr << "Invalid cube state!" << std::endl;
        return {};
    }
    
    // Phase 1: Solve to G1 subgroup
    CubeState working_cube = cube;
    std::vector<Move> phase1_moves = phase1_search(working_cube, max_length);
    
    if (phase1_moves.empty()) {
        return {}; // No solution found in phase 1
    }
    
    // Apply phase 1 moves
    for (Move move : phase1_moves) {
        working_cube.apply_move(move);
    }
    
    if (!working_cube.is_phase2()) {
        std::cerr << "Phase 1 did not reach G1 subgroup!" << std::endl;
        return {};
    }
    
    // Phase 2: Solve within G1 subgroup
    int remaining_length = max_length - static_cast<int>(phase1_moves.size());
    std::vector<Move> phase2_moves = phase2_search(working_cube, remaining_length);
    
    // Combine solutions
    std::vector<Move> solution = phase1_moves;
    solution.insert(solution.end(), phase2_moves.begin(), phase2_moves.end());
    
    return solution;
}

std::vector<Move> Solver::phase1_search(const CubeState& cube, int max_length) {
    std::vector<Move> solution;
    
    // Try increasing depths with IDA*
    for (int max_depth = 1; max_depth <= max_length; max_depth++) {
        CubeState working_cube = cube;
        std::vector<Move> moves;
        
        if (ida_star_phase1(working_cube, moves, 0, max_depth, -1)) {
            return moves;
        }
    }
    
    return {}; // No solution found
}

std::vector<Move> Solver::phase2_search(const CubeState& cube, int max_length) {
    std::vector<Move> solution;
    
    if (cube.is_solved()) {
        return {}; // Already solved
    }
    
    // Try increasing depths with IDA*
    for (int max_depth = 1; max_depth <= max_length; max_depth++) {
        CubeState working_cube = cube;
        std::vector<Move> moves;
        
        if (ida_star_phase2(working_cube, moves, 0, max_depth, -1)) {
            return moves;
        }
    }
    
    return {}; // No solution found
}

bool Solver::ida_star_phase1(CubeState& cube, std::vector<Move>& moves, 
                            int depth, int max_depth, int last_move) {
    // Check if we've reached G1 subgroup
    if (cube.is_phase2()) {
        return true; // Solution found
    }
    
    // Pruning: check if remaining depth is sufficient
    Phase1Coord coord = cube.get_phase1_coord();
    int heuristic = PatternDB::get_phase1_distance(coord);
    
    if (depth + heuristic > max_depth) {
        return false; // Pruned
    }
    
    if (depth >= max_depth) {
        return false; // Depth limit reached
    }
    
    // Try all possible moves
    for (int move_int = 0; move_int < 18; move_int++) {
        Move move = static_cast<Move>(move_int);
        
        // Skip redundant moves
        if (is_redundant_move(move, last_move)) {
            continue;
        }
        
        // Apply move
        cube.apply_move(move);
        moves.push_back(move);
        
        // Recursive search
        if (ida_star_phase1(cube, moves, depth + 1, max_depth, move_int)) {
            return true;
        }
        
        // Backtrack
        moves.pop_back();
        cube.apply_move(get_inverse_move(move));
    }
    
    return false;
}

bool Solver::ida_star_phase2(CubeState& cube, std::vector<Move>& moves,
                            int depth, int max_depth, int last_move) {
    // Check if solved
    if (cube.is_solved()) {
        return true; // Solution found
    }
    
    // Pruning: check if remaining depth is sufficient
    Phase2Coord coord = cube.get_phase2_coord();
    int heuristic = PatternDB::get_phase2_distance(coord);
    
    if (depth + heuristic > max_depth) {
        return false; // Pruned
    }
    
    if (depth >= max_depth) {
        return false; // Depth limit reached
    }
    
    // In phase 2, only use moves that preserve G1 subgroup
    // These are: U, U2, U', D, D2, D', R2, L2, F2, B2
    static const Move phase2_moves[] = {
        U1, U2, U3, D1, D2, D3, R2, L2, F2, B2
    };
    
    for (Move move : phase2_moves) {
        int move_int = static_cast<int>(move);
        
        // Skip redundant moves
        if (is_redundant_move(move, last_move)) {
            continue;
        }
        
        // Apply move
        cube.apply_move(move);
        moves.push_back(move);
        
        // Recursive search
        if (ida_star_phase2(cube, moves, depth + 1, max_depth, move_int)) {
            return true;
        }
        
        // Backtrack
        moves.pop_back();
        cube.apply_move(get_inverse_move(move));
    }
    
    return false;
}

bool Solver::is_redundant_move(Move current, int last_move) {
    if (last_move == -1) {
        return false; // No previous move
    }
    
    int current_face = static_cast<int>(current) / 3;
    int last_face = last_move / 3;
    
    // Don't do the same face twice in a row
    if (current_face == last_face) {
        return true;
    }
    
    // Don't do opposite faces in wrong order (R before L, U before D, F before B)
    if ((current_face == 0 && last_face == 3) ||  // U after D
        (current_face == 1 && last_face == 4) ||  // R after L
        (current_face == 2 && last_face == 5)) {  // F after B
        return true;
    }
    
    return false;
}

Move Solver::get_inverse_move(Move move) {
    int move_int = static_cast<int>(move);
    int face = move_int / 3;
    int rotation = move_int % 3;
    
    // Inverse rotations: 1->3, 2->2, 3->1
    int inverse_rotation;
    switch (rotation) {
        case 0: inverse_rotation = 2; break; // 90° -> 270°
        case 1: inverse_rotation = 1; break; // 180° -> 180°
        case 2: inverse_rotation = 0; break; // 270° -> 90°
        default: inverse_rotation = 0; break;
    }
    
    return static_cast<Move>(face * 3 + inverse_rotation);
}

std::string Solver::moves_to_string(const std::vector<Move>& moves) {
    if (moves.empty()) {
        return "";
    }
    
    std::ostringstream oss;
    for (size_t i = 0; i < moves.size(); i++) {
        if (i > 0) oss << " ";
        oss << move_names[static_cast<int>(moves[i])];
    }
    return oss.str();
}

std::vector<Move> Solver::string_to_moves(const std::string& move_string) {
    std::vector<Move> moves;
    std::istringstream iss(move_string);
    std::string move_str;
    
    while (iss >> move_str) {
        // Parse move string (e.g., "R", "U2", "F'")
        Move move = parse_move_string(move_str);
        moves.push_back(move);
    }
    
    return moves;
}

Move Solver::parse_move_string(const std::string& move_str) {
    if (move_str.empty()) {
        return U1; // Default
    }
    
    char face = move_str[0];
    int face_index;
    
    switch (face) {
        case 'U': face_index = 0; break;
        case 'R': face_index = 1; break;
        case 'F': face_index = 2; break;
        case 'D': face_index = 3; break;
        case 'L': face_index = 4; break;
        case 'B': face_index = 5; break;
        default: return U1;
    }
    
    int rotation = 0; // Default to 90°
    
    if (move_str.length() > 1) {
        if (move_str[1] == '2') {
            rotation = 1; // 180°
        } else if (move_str[1] == '\'' || move_str[1] == '3') {
            rotation = 2; // 270°
        }
    }
    
    return static_cast<Move>(face_index * 3 + rotation);
}

} // namespace kociemba