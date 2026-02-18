# CubeVision 🎲

<div align="center">

![Flutter](https://img.shields.io/badge/Flutter-3.9%2B-02569B?logo=flutter)
![C++](https://img.shields.io/badge/C%2B%2B-17-00599C?logo=cplusplus)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS-green)

**AI-Powered Rubik's Cube Solver with 3D Visualization**

[Features](#features) • [Getting Started](#getting-started) • [Architecture](#architecture) • [Documentation](#documentation)

</div>

---

## 🎯 Overview

CubeVision is a cross-platform mobile app that uses ML-powered computer vision to scan any Rubik's Cube, computes the optimal solution using the Kociemba algorithm in C++, and displays step-by-step instructions with a beautiful 3D animated interface.

### Why CubeVision?

- 📸 **Smart Scanning**: Just photograph all 6 faces - ML detects colors automatically
- 🚀 **Lightning Fast**: C++ Kociemba solver finds optimal solutions in <100ms
- 🎮 **Interactive 3D**: Rotate, zoom, and follow along with animated solutions
- 🔊 **Voice Guidance**: Optional TTS announces each move
- 📱 **Offline First**: Works without internet, all processing on-device

## ✨ Features

### Core Functionality
- ✅ **Guided Camera Scanning** - 3×3 overlay guides photo capture of all 6 faces
- ✅ **HSV Color Detection** - Robust color classification even in varied lighting
- ✅ **Cube State Validation** - Ensures scanned cube is actually solvable
- ✅ **Optimal Solving** - Kociemba two-phase algorithm (≤20 moves)
- ✅ **3D Visualization** - View solution in 2D face viewer (3D coming soon)
- ✅ **Playback Controls** - Play, pause, step forward/backward
- ✅ **Voice Narration** - "R prime", "U twice", etc.
- ✅ **Copy Solution** - Export move notation to clipboard


---

<div align="center">

**Built with ❤️ by the CubeVision team**

[⬆ Back to top](#cubevision-)

</div>

