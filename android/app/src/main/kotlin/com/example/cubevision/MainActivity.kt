package com.example.cubevision

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Register the cube detector platform channel plugin
        flutterEngine.plugins.add(CubeDetectorPlugin())
    }
}
