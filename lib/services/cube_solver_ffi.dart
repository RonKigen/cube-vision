import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart';

/// FFI bridge to C++ Kociemba solver
class CubeSolverFFI {
  static DynamicLibrary? _lib;
  static bool _initialized = false;

  /// Initialize the native library and pattern databases
  static Future<void> initialize() async {
    if (_initialized) return;

    // Load native library
    _loadLibrary();

    // Copy pattern databases from assets to app directory
    await _copyPatternDatabases();

    // Initialize native solver with database path
    final appDir = await getApplicationSupportDirectory();
    final dbPath = '${appDir.path}/solver_data';

    final initFn = _lib!
        .lookupFunction<
          Bool Function(Pointer<Char>),
          bool Function(Pointer<Char>)
        >('kociemba_init');

    final pathPtr = dbPath.toNativeUtf8();
    final success = initFn(pathPtr.cast());
    malloc.free(pathPtr);

    if (!success) {
      throw Exception('Failed to initialize Kociemba solver databases');
    }

    _initialized = true;
    print('✅ Kociemba solver initialized successfully');
  }

  /// Load the native library
  static void _loadLibrary() {
    if (_lib != null) return;

    if (Platform.isAndroid) {
      _lib = DynamicLibrary.open('libkociemba_solver.so');
    } else if (Platform.isIOS) {
      _lib = DynamicLibrary.process();
    } else if (Platform.isWindows) {
      _lib = DynamicLibrary.open('kociemba_solver.dll');
    } else if (Platform.isLinux) {
      _lib = DynamicLibrary.open('libkociemba_solver.so');
    } else if (Platform.isMacOS) {
      _lib = DynamicLibrary.open('libkociemba_solver.dylib');
    } else {
      throw UnsupportedError('Platform not supported');
    }
  }

  /// Copy pattern database files from assets to app directory
  static Future<void> _copyPatternDatabases() async {
    final appDir = await getApplicationSupportDirectory();
    final targetDir = Directory('${appDir.path}/solver_data');

    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    // List of min2phase pattern database files
    final dbFiles = [
      'UDSliceTwistPrun.dat',
      'UDSliceFlipPrun.dat',
      'TwistFlipPrun.dat',
      'MCPermPrun.dat',
      'EPermCCombPPrun.dat',
    ];

    for (final filename in dbFiles) {
      final targetFile = File('${targetDir.path}/$filename');

      // Only copy if file doesn't exist (databases are large)
      if (!await targetFile.exists()) {
        try {
          final assetData = await rootBundle.load(
            'assets/solver_data/$filename',
          );
          await targetFile.writeAsBytes(assetData.buffer.asUint8List());
          print(
            '✅ Copied $filename to app directory (${assetData.lengthInBytes} bytes)',
          );
        } catch (e) {
          print('❌ Error: Could not copy $filename: $e');
          throw Exception(
            'Failed to copy required pattern database: $filename',
          );
        }
      } else {
        print('✅ Pattern database $filename already exists');
      }
    }
  }

  /// Solve cube asynchronously
  static Future<List<String>> solveCube(String kociembaString) async {
    if (!_initialized) {
      await initialize();
    }

    if (_lib == null) {
      throw StateError('Library not loaded');
    }

    final solveFn = _lib!
        .lookupFunction<
          Pointer<Char> Function(Pointer<Char>),
          Pointer<Char> Function(Pointer<Char>)
        >('kociemba_solve');

    final inputPtr = kociembaString.toNativeUtf8();
    final outputPtr = solveFn(inputPtr.cast());
    malloc.free(inputPtr);

    if (outputPtr.address == 0) {
      // No solution found or invalid cube
      return [];
    }

    final solution = outputPtr.cast<Utf8>().toDartString();

    // Free the native string (allocated by C++)
    final freeFn = _lib!
        .lookupFunction<
          Void Function(Pointer<Char>),
          void Function(Pointer<Char>)
        >('kociemba_free_string');
    freeFn(outputPtr.cast());

    // Parse move string
    if (solution.trim().isEmpty) {
      return []; // No moves needed (solved)
    }

    return solution.trim().split(' ').where((s) => s.isNotEmpty).toList();
  }

  /// Validate cube state (returns error message or null if valid)
  static Future<String?> validateCube(String kociembaString) async {
    if (!_initialized) {
      await initialize();
    }

    if (kociembaString.length != 54) {
      return 'Invalid cube state: must have 54 stickers';
    }

    final validateFn = _lib!
        .lookupFunction<
          Bool Function(Pointer<Char>),
          bool Function(Pointer<Char>)
        >('kociemba_validate');

    final inputPtr = kociembaString.toNativeUtf8();
    final isValid = validateFn(inputPtr.cast());
    malloc.free(inputPtr);

    if (!isValid) {
      return 'Invalid cube state: impossible configuration detected';
    }

    return null; // Valid
  }

  /// Check if solver is ready
  static Future<bool> isReady() async {
    if (!_initialized) {
      return false;
    }

    final readyFn = _lib!.lookupFunction<Bool Function(), bool Function()>(
      'kociemba_is_initialized',
    );

    return readyFn();
  }

  /// Get solver version info
  static String getVersion() {
    if (_lib == null) {
      return 'Not loaded';
    }

    final versionFn = _lib!
        .lookupFunction<Pointer<Char> Function(), Pointer<Char> Function()>(
          'kociemba_version',
        );

    final versionPtr = versionFn();
    return versionPtr.cast<Utf8>().toDartString();
  }

  /// Test the solver with a known scramble
  static Future<List<String>> testSolver() async {
    if (!_initialized) {
      await initialize();
    }

    final testFn = _lib!
        .lookupFunction<Pointer<Char> Function(), Pointer<Char> Function()>(
          'kociemba_test_solve',
        );

    final outputPtr = testFn();

    if (outputPtr.address == 0) {
      return [];
    }

    final solution = outputPtr.cast<Utf8>().toDartString();

    final freeFn = _lib!
        .lookupFunction<
          Void Function(Pointer<Char>),
          void Function(Pointer<Char>)
        >('kociemba_free_string');
    freeFn(outputPtr.cast());

    return solution.trim().split(' ').where((s) => s.isNotEmpty).toList();
  }
}
