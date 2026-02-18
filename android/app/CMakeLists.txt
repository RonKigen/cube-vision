# Android CMakeLists.txt for Rubik's Cube Solver

cmake_minimum_required(VERSION 3.10.2)

project(rubiksolver)

# Set C++ standard
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Include directories
include_directories(
    ${CMAKE_CURRENT_SOURCE_DIR}/../../cpp
)

# Source files
set(SOLVER_SOURCES
    ${CMAKE_CURRENT_SOURCE_DIR}/../../cpp/rubiks_solver.cpp
)

# Create shared library
add_library(rubiksolver SHARED ${SOLVER_SOURCES})

# Link libraries
target_link_libraries(rubiksolver
    android
    log
)

# Set output directory
set_target_properties(rubiksolver PROPERTIES
    LIBRARY_OUTPUT_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}/../jniLibs/${ANDROID_ABI}
)
