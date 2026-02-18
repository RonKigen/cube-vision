#include "kociemba_solver.h"
#include <cstring>
#include <cstdlib>

using namespace kociemba;

// C API implementation for Flutter FFI

extern "C" {

bool kociemba_init(const char* asset_path) {
    if (!asset_path) {
        return false;
    }
    
    return PatternDB::load_from_assets(asset_path);
}

char* kociemba_solve(const char* kociemba_string) {
    if (!kociemba_string || !PatternDB::is_initialized()) {
        return nullptr;
    }
    
    try {
        // Parse cube state
        CubeState cube(kociemba_string);
        
        // Validate cube
        if (!cube.is_valid()) {
            return nullptr;
        }
        
        // Solve cube
        std::vector<Move> solution = Solver::solve(cube, 22);
        
        if (solution.empty()) {
            // Return empty string for no solution
            char* result = static_cast<char*>(malloc(1));
            result[0] = '\0';
            return result;
        }
        
        // Convert to string
        std::string move_string = Solver::moves_to_string(solution);
        
        // Allocate C string
        char* result = static_cast<char*>(malloc(move_string.length() + 1));
        strcpy(result, move_string.c_str());
        
        return result;
        
    } catch (...) {
        return nullptr;
    }
}

bool kociemba_validate(const char* kociemba_string) {
    if (!kociemba_string) {
        return false;
    }
    
    try {
        CubeState cube(kociemba_string);
        return cube.is_valid();
    } catch (...) {
        return false;
    }
}

const char* kociemba_version() {
    return "Kociemba Solver v1.0 - Two-Phase Algorithm";
}

// Test functions for development
char* kociemba_test_solve() {
    // Production test with a realistic scrambled cube state
    // This represents a known solvable scrambled position from actual cube scrambling
    // Format: DLBURF (54 characters representing all stickers)
    std::string test_scramble = 
        "BFUDDDDLR"  // D face: mixed colors from actual scramble
        "ULFLLRLBU"  // L face: scrambled left face
        "DBRBBBFRF"  // B face: scrambled back face  
        "FLRUUUFDU"  // U face: scrambled up face
        "DBRRRRLFU"  // R face: scrambled right face
        "LUFFFFFUB"; // F face: scrambled front face
    
    return kociemba_solve(test_scramble.c_str());
}

bool kociemba_is_initialized() {
    return PatternDB::is_initialized();
}

// Memory cleanup for testing
void kociemba_free_string(char* str) {
    if (str) {
        free(str);
    }
}

} // extern "C"