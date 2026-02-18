package com.example.cubevision

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import org.tensorflow.lite.Interpreter
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * CubeDetectorPlugin - TFLite YOLO cube face detector via platform channel.
 *
 * Architecture:
 *   Flutter Camera -> MethodChannel("cube_detector") -> This Kotlin class -> TFLite Java API
 *
 * Uses TFLite Java/Kotlin API (officially supported, no C++ needed for inference).
 * Model: YOLOv8 INT8 quantized, Input: (1,640,640,3), Output: (1,5,8400)
 */
class CubeDetectorPlugin : FlutterPlugin, MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private var interpreter: Interpreter? = null
    private var isInitialized = false

    // Reusable buffers (allocated once, reused per frame)
    private var inputBuffer: ByteBuffer? = null
    private var outputBuffer: ByteBuffer? = null

    companion object {
        private const val TAG = "CubeDetectorPlugin"
        private const val CHANNEL_NAME = "cube_detector"
        private const val MODEL_FILENAME = "best_int8.tflite"
        private const val MODEL_INPUT_SIZE = 640
        private const val NUM_DETECTIONS = 8400
        private const val CONF_THRESHOLD = 0.25f // Restored from 0.20 - be more selective
        private const val NMS_IOU_THRESHOLD = 0.45f
        
        // Load OpenCV native library
        init {
            try {
                System.loadLibrary("opencv_java4")
                System.loadLibrary("opencv_color_detector")
                Log.i(TAG, "OpenCV native libraries loaded successfully")
            } catch (e: UnsatisfiedLinkError) {
                Log.e(TAG, "Failed to load OpenCV libraries: ${e.message}")
            }
        }
    }
    
    // ================================================================
    // Native Methods (OpenCV C++)
    // ================================================================
    
    /**
     * Detect 9 colors using OpenCV with YOLO bounding box.
     * @param imagePath Path to JPEG file
     * @param normX Normalized center x (0-1)
     * @param normY Normalized center y (0-1)
     * @param normW Normalized width (0-1)
     * @param normH Normalized height (0-1)
     * @return Array of 9 color codes ["W","R","G","Y","O","B",...]
     */
    private external fun detectColorsNative(
        imagePath: String,
        normX: Float,
        normY: Float,
        normW: Float,
        normH: Float
    ): Array<String>?
    
    /**
     * Detect 9 colors using full image (no YOLO bbox).
     * @param imagePath Path to JPEG file
     * @return Array of 9 color codes
     */
    private external fun detectColorsFullImage(imagePath: String): Array<String>?

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME)
        channel.setMethodCallHandler(this)
        context = binding.applicationContext
        Log.i(TAG, "CubeDetectorPlugin attached to Flutter engine")
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        releaseModel()
        Log.i(TAG, "CubeDetectorPlugin detached from Flutter engine")
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "init" -> handleInit(result)
            "detect" -> handleDetect(call, result)
            "detectFromFile" -> handleDetectFromFile(call, result)
            "detectColorsWithOpenCV" -> handleDetectColorsWithOpenCV(call, result)
            "release" -> handleRelease(result)
            else -> result.notImplemented()
        }
    }

    // ================================================================
    // Init - load model once
    // ================================================================
    private fun handleInit(result: Result) {
        if (isInitialized) {
            result.success(true)
            return
        }

        try {
            // Copy model from Flutter assets to internal storage
            val modelFile = File(context.filesDir, "models/$MODEL_FILENAME")
            if (!modelFile.exists()) {
                modelFile.parentFile?.mkdirs()
                context.assets.open("models/$MODEL_FILENAME").use { input ->
                    FileOutputStream(modelFile).use { output ->
                        input.copyTo(output)
                    }
                }
                Log.i(TAG, "Model copied to: ${modelFile.absolutePath} (${modelFile.length()} bytes)")
            }

            // Configure interpreter options
            val options = Interpreter.Options().apply {
                setNumThreads(2)
            }

            // Create interpreter
            interpreter = Interpreter(modelFile, options)

            // Log tensor info
            val inputTensor = interpreter!!.getInputTensor(0)
            val outputTensor = interpreter!!.getOutputTensor(0)
            Log.i(TAG, "Input: shape=${inputTensor.shape().contentToString()}, type=${inputTensor.dataType()}")
            Log.i(TAG, "Output: shape=${outputTensor.shape().contentToString()}, type=${outputTensor.dataType()}")

            // Pre-allocate buffers
            inputBuffer = ByteBuffer.allocateDirect(inputTensor.numBytes()).apply {
                order(ByteOrder.nativeOrder())
            }
            outputBuffer = ByteBuffer.allocateDirect(outputTensor.numBytes()).apply {
                order(ByteOrder.nativeOrder())
            }

            isInitialized = true
            Log.i(TAG, "TFLite model initialized successfully!")
            result.success(true)

        } catch (e: Exception) {
            Log.e(TAG, "Init failed: ${e.message}", e)
            result.error("INIT_FAILED", "Failed to initialize TFLite: ${e.message}", null)
        }
    }

    // ================================================================
    // Detect - run inference on camera frame
    // ================================================================
    private fun handleDetect(call: MethodCall, result: Result) {
        if (!isInitialized || interpreter == null) {
            result.error("NOT_INITIALIZED", "Call init first", null)
            return
        }

        try {
            val yPlane = call.argument<ByteArray>("yPlane")!!
            val uPlane = call.argument<ByteArray>("uPlane")!!
            val vPlane = call.argument<ByteArray>("vPlane")!!
            val width = call.argument<Int>("width")!!
            val height = call.argument<Int>("height")!!
            val yRowStride = call.argument<Int>("yRowStride") ?: width
            val uvRowStride = call.argument<Int>("uvRowStride") ?: (width / 2)
            val uvPixelStride = call.argument<Int>("uvPixelStride") ?: 1

            // 1. Convert YUV -> RGB Bitmap
            val bitmap = yuv420ToBitmap(
                yPlane, uPlane, vPlane, width, height,
                yRowStride, uvRowStride, uvPixelStride
            )

            // 2. Resize to model input (640x640)
            val resized = Bitmap.createScaledBitmap(bitmap, MODEL_INPUT_SIZE, MODEL_INPUT_SIZE, true)
            bitmap.recycle()

            // 3. Fill input buffer
            val input = inputBuffer!!
            input.rewind()

            val inputTensor = interpreter!!.getInputTensor(0)
            val inputType = inputTensor.dataType()

            val pixels = IntArray(MODEL_INPUT_SIZE * MODEL_INPUT_SIZE)
            resized.getPixels(pixels, 0, MODEL_INPUT_SIZE, 0, 0, MODEL_INPUT_SIZE, MODEL_INPUT_SIZE)
            resized.recycle()

            when (inputType) {
                org.tensorflow.lite.DataType.UINT8 -> {
                    for (pixel in pixels) {
                        input.put(((pixel shr 16) and 0xFF).toByte())
                        input.put(((pixel shr 8) and 0xFF).toByte())
                        input.put((pixel and 0xFF).toByte())
                    }
                }
                org.tensorflow.lite.DataType.INT8 -> {
                    for (pixel in pixels) {
                        input.put((((pixel shr 16) and 0xFF) - 128).toByte())
                        input.put((((pixel shr 8) and 0xFF) - 128).toByte())
                        input.put(((pixel and 0xFF) - 128).toByte())
                    }
                }
                org.tensorflow.lite.DataType.FLOAT32 -> {
                    for (pixel in pixels) {
                        input.putFloat(((pixel shr 16) and 0xFF) / 255.0f)
                        input.putFloat(((pixel shr 8) and 0xFF) / 255.0f)
                        input.putFloat((pixel and 0xFF) / 255.0f)
                    }
                }
                else -> {
                    result.error("UNSUPPORTED_TYPE", "Input type $inputType not supported", null)
                    return
                }
            }

            // 4. Run inference
            val output = outputBuffer!!
            output.rewind()
            interpreter!!.run(input, output)
            output.rewind()

            // 5. Parse output: shape (1, 5, 8400)
            val outputTensor = interpreter!!.getOutputTensor(0)
            val outputType = outputTensor.dataType()
            val outputShape = outputTensor.shape()
            val numRows = outputShape[1]  // 5
            val numBoxes = outputShape[2] // 8400

            // Read raw output into float array
            val rawOutput = FloatArray(numRows * numBoxes)

            when (outputType) {
                org.tensorflow.lite.DataType.FLOAT32 -> {
                    output.asFloatBuffer().get(rawOutput)
                }
                org.tensorflow.lite.DataType.INT8 -> {
                    val params = outputTensor.quantizationParams()
                    val scale = params.scale
                    val zeroPoint = params.zeroPoint
                    for (i in rawOutput.indices) {
                        rawOutput[i] = (output.get().toInt() - zeroPoint) * scale
                    }
                }
                org.tensorflow.lite.DataType.UINT8 -> {
                    val params = outputTensor.quantizationParams()
                    val scale = params.scale
                    val zeroPoint = params.zeroPoint
                    for (i in rawOutput.indices) {
                        rawOutput[i] = ((output.get().toInt() and 0xFF) - zeroPoint) * scale
                    }
                }
                else -> {
                    result.error("UNSUPPORTED_TYPE", "Output type $outputType not supported", null)
                    return
                }
            }

            // 6. Extract detections above confidence threshold
            // Output layout: row 0=cx, row 1=cy, row 2=w, row 3=h, row 4=conf
            val detections = mutableListOf<FloatArray>()  // [x, y, w, h, conf]

            for (i in 0 until numBoxes) {
                val conf = rawOutput[4 * numBoxes + i]
                if (conf > CONF_THRESHOLD) {
                    detections.add(floatArrayOf(
                        rawOutput[0 * numBoxes + i] / MODEL_INPUT_SIZE,
                        rawOutput[1 * numBoxes + i] / MODEL_INPUT_SIZE,
                        rawOutput[2 * numBoxes + i] / MODEL_INPUT_SIZE,
                        rawOutput[3 * numBoxes + i] / MODEL_INPUT_SIZE,
                        conf
                    ))
                }
            }

            // 7. Apply NMS
            val finalDets = applyNMS(detections, NMS_IOU_THRESHOLD)

            Log.d(TAG, "Detections: ${detections.size} raw -> ${finalDets.size} after NMS")

            // 8. Return to Flutter
            val resultList = finalDets.map { det ->
                mapOf(
                    "x" to det[0].toDouble(),
                    "y" to det[1].toDouble(),
                    "w" to det[2].toDouble(),
                    "h" to det[3].toDouble(),
                    "confidence" to det[4].toDouble()
                )
            }

            result.success(resultList)

        } catch (e: Exception) {
            Log.e(TAG, "Detection error: ${e.message}", e)
            result.error("DETECT_ERROR", e.message, null)
        }
    }

    // ================================================================
    // Detect from JPEG file - for photo capture workflow
    // ================================================================
    private fun handleDetectFromFile(call: MethodCall, result: Result) {
        if (!isInitialized || interpreter == null) {
            result.error("NOT_INITIALIZED", "Call init first", null)
            return
        }

        try {
            val filePath = call.argument<String>("filePath")
                ?: throw IllegalArgumentException("filePath is required")

            // 1. Load JPEG file
            val file = File(filePath)
            if (!file.exists()) {
                result.error("FILE_NOT_FOUND", "Image file not found: $filePath", null)
                return
            }

            val bitmap = BitmapFactory.decodeFile(filePath)
                ?: throw IllegalArgumentException("Failed to decode image: $filePath")

            // 2. Resize to model input (640x640)
            val resized = Bitmap.createScaledBitmap(bitmap, MODEL_INPUT_SIZE, MODEL_INPUT_SIZE, true)
            bitmap.recycle()

            // 3. Fill input buffer
            val input = inputBuffer!!
            input.rewind()

            val inputTensor = interpreter!!.getInputTensor(0)
            val inputType = inputTensor.dataType()

            val pixels = IntArray(MODEL_INPUT_SIZE * MODEL_INPUT_SIZE)
            resized.getPixels(pixels, 0, MODEL_INPUT_SIZE, 0, 0, MODEL_INPUT_SIZE, MODEL_INPUT_SIZE)
            resized.recycle()

            when (inputType) {
                org.tensorflow.lite.DataType.UINT8 -> {
                    for (pixel in pixels) {
                        input.put(((pixel shr 16) and 0xFF).toByte())
                        input.put(((pixel shr 8) and 0xFF).toByte())
                        input.put((pixel and 0xFF).toByte())
                    }
                }
                org.tensorflow.lite.DataType.INT8 -> {
                    for (pixel in pixels) {
                        input.put((((pixel shr 16) and 0xFF) - 128).toByte())
                        input.put((((pixel shr 8) and 0xFF) - 128).toByte())
                        input.put(((pixel and 0xFF) - 128).toByte())
                    }
                }
                org.tensorflow.lite.DataType.FLOAT32 -> {
                    for (pixel in pixels) {
                        input.putFloat(((pixel shr 16) and 0xFF) / 255.0f)
                        input.putFloat(((pixel shr 8) and 0xFF) / 255.0f)
                        input.putFloat((pixel and 0xFF) / 255.0f)
                    }
                }
                else -> {
                    result.error("UNSUPPORTED_TYPE", "Input type $inputType not supported", null)
                    return
                }
            }

            // 4. Run inference
            val output = outputBuffer!!
            output.rewind()
            interpreter!!.run(input, output)
            output.rewind()

            // 5. Parse output: shape (1, 5, 8400)
            val outputTensor = interpreter!!.getOutputTensor(0)
            val outputType = outputTensor.dataType()
            val outputShape = outputTensor.shape()
            val numRows = outputShape[1]  // 5
            val numBoxes = outputShape[2] // 8400

            // Read raw output into float array
            val rawOutput = FloatArray(numRows * numBoxes)

            when (outputType) {
                org.tensorflow.lite.DataType.FLOAT32 -> {
                    output.asFloatBuffer().get(rawOutput)
                }
                org.tensorflow.lite.DataType.INT8 -> {
                    val params = outputTensor.quantizationParams()
                    val scale = params.scale
                    val zeroPoint = params.zeroPoint
                    for (i in rawOutput.indices) {
                        rawOutput[i] = (output.get().toInt() - zeroPoint) * scale
                    }
                }
                org.tensorflow.lite.DataType.UINT8 -> {
                    val params = outputTensor.quantizationParams()
                    val scale = params.scale
                    val zeroPoint = params.zeroPoint
                    for (i in rawOutput.indices) {
                        rawOutput[i] = ((output.get().toInt() and 0xFF) - zeroPoint) * scale
                    }
                }
                else -> {
                    result.error("UNSUPPORTED_TYPE", "Output type $outputType not supported", null)
                    return
                }
            }

            // 6. Extract detections above confidence threshold
            val detections = mutableListOf<FloatArray>()

            for (i in 0 until numBoxes) {
                val conf = rawOutput[4 * numBoxes + i]
                if (conf > CONF_THRESHOLD) {
                    detections.add(floatArrayOf(
                        rawOutput[0 * numBoxes + i] / MODEL_INPUT_SIZE,
                        rawOutput[1 * numBoxes + i] / MODEL_INPUT_SIZE,
                        rawOutput[2 * numBoxes + i] / MODEL_INPUT_SIZE,
                        rawOutput[3 * numBoxes + i] / MODEL_INPUT_SIZE,
                        conf
                    ))
                }
            }

            // 7. Apply NMS
            val finalDets = applyNMS(detections, NMS_IOU_THRESHOLD)

            Log.d(TAG, "DetectFromFile: ${detections.size} raw -> ${finalDets.size} after NMS")

            // 8. Return to Flutter
            val resultList = finalDets.map { det ->
                mapOf(
                    "x" to det[0].toDouble(),
                    "y" to det[1].toDouble(),
                    "w" to det[2].toDouble(),
                    "h" to det[3].toDouble(),
                    "confidence" to det[4].toDouble()
                )
            }

            result.success(resultList)

        } catch (e: Exception) {
            Log.e(TAG, "DetectFromFile error: ${e.message}", e)
            result.error("DETECT_FROM_FILE_ERROR", e.message, null)
        }
    }

    // ================================================================
    // Detect Colors with OpenCV - Full Pipeline (YOLO + OpenCV)
    // ================================================================
    private fun handleDetectColorsWithOpenCV(call: MethodCall, result: Result) {
        if (!isInitialized) {
            result.error("NOT_INITIALIZED", "Model not initialized. Call init() first.", null)
            return
        }

        val imagePath = call.argument<String>("imagePath")
        if (imagePath == null) {
            result.error("INVALID_ARGS", "imagePath is required", null)
            return
        }

        try {
            // Step 1: Run YOLO detection to get bounding box
            Log.d(TAG, "OpenCV Pipeline: Running YOLO detection on $imagePath")
            val file = File(imagePath)
            if (!file.exists()) {
                result.error("FILE_NOT_FOUND", "Image file not found: $imagePath", null)
                return
            }

            // Load and preprocess image for YOLO
            val bitmap = BitmapFactory.decodeFile(imagePath)
            val resized = Bitmap.createScaledBitmap(
                bitmap,
                MODEL_INPUT_SIZE,
                MODEL_INPUT_SIZE,
                true
            )

            // Prepare input buffer
            val input = inputBuffer!!
            input.rewind()

            val inputTensor = interpreter!!.getInputTensor(0)
            val inputType = inputTensor.dataType()

            val pixels = IntArray(MODEL_INPUT_SIZE * MODEL_INPUT_SIZE)
            resized.getPixels(pixels, 0, MODEL_INPUT_SIZE, 0, 0, MODEL_INPUT_SIZE, MODEL_INPUT_SIZE)
            resized.recycle()

            when (inputType) {
                org.tensorflow.lite.DataType.FLOAT32 -> {
                    for (pixel in pixels) {
                        input.putFloat(((pixel shr 16) and 0xFF) / 255.0f)
                        input.putFloat(((pixel shr 8) and 0xFF) / 255.0f)
                        input.putFloat((pixel and 0xFF) / 255.0f)
                    }
                }
                org.tensorflow.lite.DataType.INT8 -> {
                    for (pixel in pixels) {
                        input.put((((pixel shr 16) and 0xFF) - 128).toByte())
                        input.put((((pixel shr 8) and 0xFF) - 128).toByte())
                        input.put(((pixel and 0xFF) - 128).toByte())
                    }
                }
                else -> {
                    result.error("UNSUPPORTED_TYPE", "Input type $inputType not supported", null)
                    return
                }
            }

            // Run inference
            val output = outputBuffer!!
            output.rewind()
            interpreter!!.run(input, output)
            output.rewind()

            // Parse YOLO output
            val outputTensor = interpreter!!.getOutputTensor(0)
            val outputType = outputTensor.dataType()
            val outputShape = outputTensor.shape()
            val numRows = outputShape[1]
            val numBoxes = outputShape[2]

            val rawOutput = FloatArray(numRows * numBoxes)
            when (outputType) {
                org.tensorflow.lite.DataType.FLOAT32 -> {
                    output.asFloatBuffer().get(rawOutput)
                }
                org.tensorflow.lite.DataType.INT8 -> {
                    val params = outputTensor.quantizationParams()
                    val scale = params.scale
                    val zeroPoint = params.zeroPoint
                    for (i in rawOutput.indices) {
                        rawOutput[i] = (output.get().toInt() - zeroPoint) * scale
                    }
                }
                else -> {
                    result.error("UNSUPPORTED_TYPE", "Output type $outputType not supported", null)
                    return
                }
            }

            // Extract detections
            val detections = mutableListOf<FloatArray>()
            for (i in 0 until numBoxes) {
                val conf = rawOutput[4 * numBoxes + i]
                if (conf > CONF_THRESHOLD) {
                    val rawX = rawOutput[0 * numBoxes + i]
                    val rawY = rawOutput[1 * numBoxes + i]
                    val rawW = rawOutput[2 * numBoxes + i]
                    val rawH = rawOutput[3 * numBoxes + i]
                    
                    // Log raw values for debugging
                    if (detections.isEmpty()) {
                        Log.d(TAG, "Raw YOLO values: x=$rawX y=$rawY w=$rawW h=$rawH conf=$conf")
                    }
                    
                    // FIXED: YOLOv8 already outputs normalized coordinates (0-1 range)
                    // No need to divide by MODEL_INPUT_SIZE again!
                    detections.add(floatArrayOf(
                        rawX,
                        rawY,
                        rawW,
                        rawH,
                        conf
                    ))
                }
            }

            val finalDets = applyNMS(detections, NMS_IOU_THRESHOLD)

            if (finalDets.isEmpty()) {
                Log.w(TAG, "YOLO found no cubes - cannot detect colors without cube bbox")
                // Don't use fallback - return error so auto-detection knows to keep looking
                result.error("NO_CUBE_DETECTED", "Point camera at cube face", null)
                return
            }

            // Use best detection
            val bestDet = finalDets.maxByOrNull { it[4] }!!
            
            // Validate aspect ratio - cube face should be roughly square
            val aspectRatio = bestDet[2] / bestDet[3] // width / height
            if (aspectRatio < 0.7f || aspectRatio > 1.4f) {
                Log.w(TAG, "YOLO bbox rejected: aspect ratio $aspectRatio too far from square")
                result.error("BAD_DETECTION", "Bbox too rectangular - adjust angle", null)
                return
            }
            
            Log.i(TAG, "YOLO detection: (${bestDet[0]}, ${bestDet[1]}, ${bestDet[2]}, ${bestDet[3]}) conf=${bestDet[4]}")

            // Step 2: Call OpenCV native method to detect colors
            val colors = detectColorsNative(imagePath, bestDet[0], bestDet[1], bestDet[2], bestDet[3])

            if (colors != null && colors.size == 9) {
                Log.i(TAG, "OpenCV color detection succeeded: ${colors.joinToString("")}")
                result.success(colors.toList())
            } else {
                result.error("OPENCV_ERROR", "Failed to detect 9 colors", null)
            }

            bitmap.recycle()

        } catch (e: Exception) {
            Log.e(TAG, "OpenCV detection error: ${e.message}", e)
            result.error("OPENCV_ERROR", e.message, null)
        }
    }

    // ================================================================
    // YUV420 -> Bitmap conversion
    // ================================================================
    private fun yuv420ToBitmap(
        yPlane: ByteArray, uPlane: ByteArray, vPlane: ByteArray,
        width: Int, height: Int,
        yRowStride: Int, uvRowStride: Int, uvPixelStride: Int
    ): Bitmap {
        val nv21 = ByteArray(width * height * 3 / 2)

        // Copy Y plane
        if (yRowStride == width) {
            System.arraycopy(yPlane, 0, nv21, 0, width * height)
        } else {
            for (row in 0 until height) {
                System.arraycopy(yPlane, row * yRowStride, nv21, row * width, width)
            }
        }

        // Interleave V and U for NV21 format
        val uvHeight = height / 2
        val uvWidth = width / 2
        var nv21Offset = width * height

        for (row in 0 until uvHeight) {
            for (col in 0 until uvWidth) {
                val vIdx = row * uvRowStride + col * uvPixelStride
                val uIdx = row * uvRowStride + col * uvPixelStride
                nv21[nv21Offset++] = vPlane[vIdx]
                nv21[nv21Offset++] = uPlane[uIdx]
            }
        }

        // Convert NV21 -> JPEG -> Bitmap
        val yuvImage = YuvImage(nv21, ImageFormat.NV21, width, height, null)
        val out = ByteArrayOutputStream()
        yuvImage.compressToJpeg(Rect(0, 0, width, height), 90, out)
        val jpegBytes = out.toByteArray()

        return BitmapFactory.decodeByteArray(jpegBytes, 0, jpegBytes.size)
    }

    // ================================================================
    // Non-Maximum Suppression
    // ================================================================
    private fun applyNMS(
        detections: List<FloatArray>,
        iouThreshold: Float
    ): List<FloatArray> {
        if (detections.isEmpty()) return emptyList()

        // Sort by confidence descending
        val sorted = detections.indices.sortedByDescending { detections[it][4] }
        val selected = mutableListOf<Int>()
        val suppressed = BooleanArray(sorted.size)

        for (i in sorted.indices) {
            val idx = sorted[i]
            if (suppressed[i]) continue
            selected.add(idx)

            val a = detections[idx]
            for (j in i + 1 until sorted.size) {
                if (suppressed[j]) continue
                val jdx = sorted[j]
                val b = detections[jdx]

                val iou = computeIoU(a[0], a[1], a[2], a[3], b[0], b[1], b[2], b[3])
                if (iou > iouThreshold) {
                    suppressed[j] = true
                }
            }
        }

        return selected.map { detections[it] }
    }

    private fun computeIoU(
        ax: Float, ay: Float, aw: Float, ah: Float,
        bx: Float, by: Float, bw: Float, bh: Float
    ): Float {
        val ax1 = ax - aw / 2; val ay1 = ay - ah / 2
        val ax2 = ax + aw / 2; val ay2 = ay + ah / 2
        val bx1 = bx - bw / 2; val by1 = by - bh / 2
        val bx2 = bx + bw / 2; val by2 = by + bh / 2

        val ix1 = maxOf(ax1, bx1); val iy1 = maxOf(ay1, by1)
        val ix2 = minOf(ax2, bx2); val iy2 = minOf(ay2, by2)

        val interArea = maxOf(0f, ix2 - ix1) * maxOf(0f, iy2 - iy1)
        val unionArea = aw * ah + bw * bh - interArea

        return if (unionArea > 0) interArea / unionArea else 0f
    }

    // ================================================================
    // Release
    // ================================================================
    private fun handleRelease(result: Result) {
        releaseModel()
        result.success(true)
    }

    private fun releaseModel() {
        interpreter?.close()
        interpreter = null
        inputBuffer = null
        outputBuffer = null
        isInitialized = false
        Log.i(TAG, "TFLite model released")
    }
}
