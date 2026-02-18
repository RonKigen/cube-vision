// C++ Header file for Rubik's Cube Solver
// This defines the interface between Flutter and C++ code

#ifndef RUBIKS_SOLVER_H
#define RUBIKS_SOLVER_H

#ifdef __cplusplus
extern "C" {
#endif

// Solve a Rubik's cube given its state in Kociemba notation
// Input: 54-character string representing cube state (URFDLB format)
// Output: Space-separated move sequence (e.g., "R U R' U' F2")
// Caller must free the returned string
char* solve_cube(const char* cube_state);

// Validate cube state
// Returns 1 if valid, 0 if invalid
int validate_cube(const char* cube_state);

// Get error message from last operation
// Returns pointer to static error buffer
const char* get_last_error();

// Initialize solver (load pattern databases)
// Must be called before first solve
void init_solver(const char* database_path);

// Free resources
void cleanup_solver();

#ifdef __cplusplus
}
#endif

#endif // RUBIKS_SOLVER_H
