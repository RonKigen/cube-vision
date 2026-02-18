cmake_minimum_required(VERSION 3.18.1)

project("kociemba_solver")

# Configure C++17
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Add include directories
include_directories(${CMAKE_CURRENT_SOURCE_DIR})

# ============================================================
# Kociemba Solver Library
# ============================================================
set(KOCIEMBA_SOURCES
    kociemba_solver.h
    pattern_db.cpp
    cube_state.cpp
    solver.cpp
    kociemba_ffi.cpp
)

add_library(kociemba_solver SHARED ${KOCIEMBA_SOURCES})

find_library(log-lib log)
target_link_libraries(kociemba_solver ${log-lib})

target_compile_options(kociemba_solver PRIVATE
    -O3
    -DNDEBUG
    -ffast-math
    -fomit-frame-pointer
)

target_compile_definitions(kociemba_solver PRIVATE
    ANDROID=1
    __ANDROID__=1
)

set_target_properties(kociemba_solver PROPERTIES
    VERSION 1.0
    SOVERSION 1
    PUBLIC_HEADER kociemba_solver.h
)

# ============================================================
# OpenCV Configuration
# ============================================================
set(OPENCV_SDK_PATH "C:/Users/ronal/Downloads/OpenCV-android-sdk")
set(OPENCV_INCLUDE_DIR "${OPENCV_SDK_PATH}/sdk/native/jni/include")

include_directories(${OPENCV_INCLUDE_DIR})

# Import OpenCV prebuilt library based on ABI
set(OPENCV_LIB_PATH "${OPENCV_SDK_PATH}/sdk/native/libs/${ANDROID_ABI}/libopencv_java4.so")

add_library(opencv_java4 SHARED IMPORTED)
set_target_properties(opencv_java4 PROPERTIES
    IMPORTED_LOCATION ${OPENCV_LIB_PATH}
)

message(STATUS "OpenCV SDK Path: ${OPENCV_SDK_PATH}")
message(STATUS "OpenCV ABI: ${ANDROID_ABI}")
message(STATUS "OpenCV Library: ${OPENCV_LIB_PATH}")

# ============================================================
# OpenCV Color Detector (TFLite + OpenCV Vision Pipeline)
# ============================================================
set(COLOR_DETECTOR_SOURCES
    opencv_color_detector.cpp
)

add_library(opencv_color_detector SHARED ${COLOR_DETECTOR_SOURCES})

find_library(log-lib log)
find_library(jnigraphics-lib jnigraphics)

target_link_libraries(opencv_color_detector
    ${log-lib}
    ${jnigraphics-lib}
    opencv_java4
)

target_compile_options(opencv_color_detector PRIVATE
    -O3
    -DNDEBUG
    -ffast-math
    -fomit-frame-pointer
    -fopenmp
)

target_compile_definitions(opencv_color_detector PRIVATE
    ANDROID=1
    __ANDROID__=1
)

# ============================================================
# TFLite Cube Detector - handled via Kotlin TFLite Java API
# (no native C++ build needed; see CubeDetectorPlugin.kt)
# ============================================================