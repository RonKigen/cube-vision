#include "kociemba_solver.h"
#include <fstream>
#include <iostream>
#include <cstring>
#include <cstdlib>
#include <sstream>

namespace kociemba {

// Static member initialization - updated for min2phase format
bool PatternDB::initialized = false;
int* PatternDB::UDSliceTwistPrun = nullptr;
int* PatternDB::UDSliceFlipPrun = nullptr;
int* PatternDB::TwistFlipPrun = nullptr;
int* PatternDB::MCPermPrun = nullptr;
int* PatternDB::EPermCCombPPrun = nullptr;

// Legacy tables (kept for compatibility but not used)
uint16_t* PatternDB::twist_move_table = nullptr;
uint16_t* PatternDB::flip_move_table = nullptr;
uint16_t* PatternDB::slice_move_table = nullptr;
uint16_t* PatternDB::corner_move_table = nullptr;
uint16_t* PatternDB::edge_move_table = nullptr;
uint8_t* PatternDB::phase1_pruning = nullptr;
uint8_t* PatternDB::phase2_pruning = nullptr;

bool PatternDB::load_int_table(const char* filename, int** dest, int expected_length) {
    std::ifstream file(filename, std::ios::binary);
    if (!file.is_open()) {
        std::cerr << "Failed to open: " << filename << std::endl;
        return false;
    }
    
    // Get file size in bytes
    file.seekg(0, std::ios::end);
    size_t file_size = file.tellg();
    file.seekg(0, std::ios::beg);
    
    // Calculate number of integers (each int is 4 bytes)
    int file_length = file_size / sizeof(int);
    
    if (file_length != expected_length) {
        std::cerr << "Length mismatch in " << filename 
                  << ": expected " << expected_length 
                  << ", got " << file_length << " (file size: " << file_size << " bytes)" << std::endl;
        return false;
    }
    
    // Allocate memory
    *dest = new int[file_length];
    if (!*dest) {
        std::cerr << "Failed to allocate memory for: " << filename << std::endl;
        return false;
    }
    
    // Read the data directly without header
    file.read(reinterpret_cast<char*>(*dest), file_size);
    if (!file.good()) {
        std::cerr << "Failed to read data from: " << filename << std::endl;
        delete[] *dest;
        *dest = nullptr;
        return false;
    }
    
    std::cout << "✅ Loaded " << filename << " (" << file_length << " ints)" << std::endl;
    return true;
}

bool PatternDB::load_table(const char* filename, void** dest, size_t size) {
    std::ifstream file(filename, std::ios::binary);
    if (!file.is_open()) {
        std::cerr << "Failed to open: " << filename << std::endl;
        return false;
    }
    
    *dest = malloc(size);
    if (!*dest) {
        std::cerr << "Failed to allocate memory for: " << filename << std::endl;
        return false;
    }
    
    file.read(static_cast<char*>(*dest), size);
    if (!file.good()) {
        std::cerr << "Failed to read: " << filename << std::endl;
        free(*dest);
        *dest = nullptr;
        return false;
    }
    
    std::cout << "Loaded " << filename << " (" << size << " bytes)" << std::endl;
    return true;
}

bool PatternDB::load_from_assets(const char* asset_path) {
    if (initialized) {
        return true; // Already loaded
    }
    
    std::string base_path(asset_path);
    if (base_path.back() != '/' && base_path.back() != '\\') {
        base_path += "/";
    }
    
    // Load min2phase pattern databases with correct sizes
    std::string udslice_twist_path = base_path + "UDSliceTwistPrun.dat";
    std::string udslice_flip_path = base_path + "UDSliceFlipPrun.dat"; 
    std::string twist_flip_path = base_path + "TwistFlipPrun.dat";
    std::string mcperm_path = base_path + "MCPermPrun.dat";
    std::string epermccomb_path = base_path + "EPermCCombPPrun.dat";
    
    bool success = true;
    
    // Load pattern databases with correct expected sizes (bytes / 4 = ints)
    success &= load_int_table(udslice_twist_path.c_str(), &UDSliceTwistPrun, 80196 / 4);  // 20049 ints
    success &= load_int_table(udslice_flip_path.c_str(), &UDSliceFlipPrun, 83168 / 4);   // 20792 ints
    success &= load_int_table(twist_flip_path.c_str(), &TwistFlipPrun, 331784 / 4);     // 82946 ints
    success &= load_int_table(mcperm_path.c_str(), &MCPermPrun, 33224 / 4);             // 8306 ints
    success &= load_int_table(epermccomb_path.c_str(), &EPermCCombPPrun, 193768 / 4);   // 48442 ints
    
    if (success) {
        initialized = true;
        std::cout << "✅ min2phase pattern databases loaded successfully!" << std::endl;
    } else {
        std::cerr << "❌ Failed to load min2phase pattern databases" << std::endl;
    }
    
    return success;
}

bool PatternDB::is_initialized() {
    return initialized;
}

uint8_t PatternDB::get_phase1_distance(const Phase1Coord& coord) {
    if (!initialized) {
        return 0;
    }
    
    uint8_t max_dist = 0;
    
    // Use TwistFlipPrun for combined twist/flip heuristic
    if (TwistFlipPrun && coord.twist < 2187 && coord.flip < 2048) {
        int twist_flip_index = coord.twist * 2048 + coord.flip;
        if (twist_flip_index < 82945) {
            // Extract distance from min2phase format (packed 4-bit values)
            int raw_val = TwistFlipPrun[twist_flip_index];
            uint8_t dist = (raw_val == -1) ? 15 : (raw_val & 0x0F);
            max_dist = std::max(max_dist, dist);
        }
    }
    
    // Use UDSliceTwistPrun for UD slice + twist heuristic
    if (UDSliceTwistPrun && coord.twist < 2187 && coord.slice < 495) {
        int slice_twist_index = coord.twist * 495 + coord.slice;
        if (slice_twist_index < 20048) {
            int raw_val = UDSliceTwistPrun[slice_twist_index];
            uint8_t dist = (raw_val == -1) ? 15 : (raw_val & 0x0F);
            max_dist = std::max(max_dist, dist);
        }
    }
    
    // Use UDSliceFlipPrun for UD slice + flip heuristic
    if (UDSliceFlipPrun && coord.flip < 2048 && coord.slice < 495) {
        int slice_flip_index = coord.flip * 495 + coord.slice;
        if (slice_flip_index < 20791) {
            int raw_val = UDSliceFlipPrun[slice_flip_index];
            uint8_t dist = (raw_val == -1) ? 15 : (raw_val & 0x0F);
            max_dist = std::max(max_dist, dist);
        }
    }
    
    return max_dist;
}

uint8_t PatternDB::get_phase2_distance(const Phase2Coord& coord) {
    if (!initialized) {
        return 0;
    }
    
    uint8_t max_dist = 0;
    
    // Use MCPermPrun for mid-layer corner permutation heuristic
    if (MCPermPrun && coord.corner_perm < 8305) {
        int raw_val = MCPermPrun[coord.corner_perm];
        uint8_t dist = (raw_val == -1) ? 15 : (raw_val & 0x0F);
        max_dist = std::max(max_dist, dist);
    }
    
    // Use EPermCCombPPrun for edge permutation + corner combination heuristic
    if (EPermCCombPPrun && coord.edge_perm < 40320 && coord.slice_perm < 24) {
        // Calculate combined index for edge permutation and corner combination
        // This uses min2phase's coordinate system for phase 2
        int eperm_ccomb_index = coord.edge_perm * 24 + coord.slice_perm;
        if (eperm_ccomb_index < 48441) {
            int raw_val = EPermCCombPPrun[eperm_ccomb_index];
            uint8_t dist = (raw_val == -1) ? 15 : (raw_val & 0x0F);
            max_dist = std::max(max_dist, dist);
        }
    }
    
    // Additional heuristic: corner permutation coordinate validation
    if (coord.corner_perm >= 40320 || coord.edge_perm >= 40320 || coord.slice_perm >= 24) {
        return 15; // Invalid coordinates get maximum distance
    }
    
    return max_dist;
}

void PatternDB::cleanup() {
    if (UDSliceTwistPrun) {
        delete[] UDSliceTwistPrun;
        UDSliceTwistPrun = nullptr;
    }
    if (UDSliceFlipPrun) {
        delete[] UDSliceFlipPrun;
        UDSliceFlipPrun = nullptr;
    }
    if (TwistFlipPrun) {
        delete[] TwistFlipPrun;
        TwistFlipPrun = nullptr;
    }
    if (MCPermPrun) {
        delete[] MCPermPrun;
        MCPermPrun = nullptr;
    }
    if (EPermCCombPPrun) {
        delete[] EPermCCombPPrun;
        EPermCCombPPrun = nullptr;
    }
    
    // Cleanup legacy tables if allocated
    if (twist_move_table) {
        free(twist_move_table);
        twist_move_table = nullptr;
    }
    if (flip_move_table) {
        free(flip_move_table);
        flip_move_table = nullptr;
    }
    if (slice_move_table) {
        free(slice_move_table);
        slice_move_table = nullptr;
    }
    if (corner_move_table) {
        free(corner_move_table);
        corner_move_table = nullptr;
    }
    if (edge_move_table) {
        free(edge_move_table);
        edge_move_table = nullptr;
    }
    if (phase1_pruning) {
        free(phase1_pruning);
        phase1_pruning = nullptr;
    }
    if (phase2_pruning) {
        free(phase2_pruning);
        phase2_pruning = nullptr;
    }
    
    initialized = false;
}

} // namespace kociemba