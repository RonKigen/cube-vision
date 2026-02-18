// CubeVision - TFLite YOLO Cube Face Detector
// Runs INT8 quantized YOLOv8 model for Rubik's cube face detection
//
// Architecture:
//   Flutter Camera → Platform Channel → JNI → This C++ code → TFLite
//   Returns bounding boxes back to Flutter for overlay rendering

#include <jni.h>
#include <android/log.h>
#include <android/asset_manager.h>
#include <android/asset_manager_jni.h>
#include <cstdlib>
#include <cstring>
#include <cmath>
#include <vector>
#include <algorithm>
#include <string>
#include <fstream>

#include "tensorflow/lite/c/c_api.h"

#define LOG_TAG "CubeDetector"
#define LOGD(...) __android_log_print(ANDROID_LOG_DEBUG, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)

// ============================================================
// Model Constants
// ============================================================
static constexpr int MODEL_INPUT_W = 640;
static constexpr int MODEL_INPUT_H = 640;
static constexpr int MODEL_INPUT_C = 3;
static constexpr int NUM_DETECTIONS = 8400;  // YOLOv8 output grid
static constexpr int OUTPUT_COLS = 5;        // x, y, w, h, confidence
static constexpr float CONF_THRESHOLD = 0.25f;
static constexpr float NMS_IOU_THRESHOLD = 0.45f;

// ============================================================
// Global State (loaded once, reused per frame)
// ============================================================
static TfLiteModel* g_model = nullptr;
static TfLiteInterpreter* g_interpreter = nullptr;
static TfLiteInterpreterOptions* g_options = nullptr;
static bool g_initialized = false;

// ============================================================
// Detection result
// ============================================================
struct Detection {
    float x, y, w, h;  // Center x, y, width, height (normalized 0-1)
    float confidence;
};

// ============================================================
// YUV420 → RGB conversion
// ============================================================
static inline uint8_t clamp_u8(int val) {
    return static_cast<uint8_t>(val < 0 ? 0 : (val > 255 ? 255 : val));
}

static void yuv420_to_rgb(
    const uint8_t* y_plane, const uint8_t* u_plane, const uint8_t* v_plane,
    int y_row_stride, int uv_row_stride, int uv_pixel_stride,
    int width, int height,
    uint8_t* rgb_out)
{
    for (int j = 0; j < height; j++) {
        for (int i = 0; i < width; i++) {
            int y_idx = j * y_row_stride + i;
            int uv_idx = (j / 2) * uv_row_stride + (i / 2) * uv_pixel_stride;

            int Y = y_plane[y_idx] & 0xFF;
            int U = (u_plane[uv_idx] & 0xFF) - 128;
            int V = (v_plane[uv_idx] & 0xFF) - 128;

            int R = Y + (int)(1.370705f * V);
            int G = Y - (int)(0.337633f * U) - (int)(0.698001f * V);
            int B = Y + (int)(1.732446f * U);

            int out_idx = (j * width + i) * 3;
            rgb_out[out_idx + 0] = clamp_u8(R);
            rgb_out[out_idx + 1] = clamp_u8(G);
            rgb_out[out_idx + 2] = clamp_u8(B);
        }
    }
}

// ============================================================
// Bilinear resize RGB to model input size
// ============================================================
static void resize_rgb(
    const uint8_t* src, int src_w, int src_h,
    uint8_t* dst, int dst_w, int dst_h)
{
    float x_ratio = static_cast<float>(src_w) / dst_w;
    float y_ratio = static_cast<float>(src_h) / dst_h;

    for (int j = 0; j < dst_h; j++) {
        float src_y = j * y_ratio;
        int y0 = static_cast<int>(src_y);
        int y1 = std::min(y0 + 1, src_h - 1);
        float fy = src_y - y0;

        for (int i = 0; i < dst_w; i++) {
            float src_x = i * x_ratio;
            int x0 = static_cast<int>(src_x);
            int x1 = std::min(x0 + 1, src_w - 1);
            float fx = src_x - x0;

            for (int c = 0; c < 3; c++) {
                float v00 = src[(y0 * src_w + x0) * 3 + c];
                float v10 = src[(y0 * src_w + x1) * 3 + c];
                float v01 = src[(y1 * src_w + x0) * 3 + c];
                float v11 = src[(y1 * src_w + x1) * 3 + c];

                float val = v00 * (1 - fx) * (1 - fy) +
                           v10 * fx * (1 - fy) +
                           v01 * (1 - fx) * fy +
                           v11 * fx * fy;

                dst[(j * dst_w + i) * 3 + c] = clamp_u8(static_cast<int>(val));
            }
        }
    }
}

// ============================================================
// Non-Maximum Suppression
// ============================================================
static float iou(const Detection& a, const Detection& b) {
    float a_x1 = a.x - a.w / 2, a_y1 = a.y - a.h / 2;
    float a_x2 = a.x + a.w / 2, a_y2 = a.y + a.h / 2;
    float b_x1 = b.x - b.w / 2, b_y1 = b.y - b.h / 2;
    float b_x2 = b.x + b.w / 2, b_y2 = b.y + b.h / 2;

    float inter_x1 = std::max(a_x1, b_x1);
    float inter_y1 = std::max(a_y1, b_y1);
    float inter_x2 = std::min(a_x2, b_x2);
    float inter_y2 = std::min(a_y2, b_y2);

    float inter_area = std::max(0.0f, inter_x2 - inter_x1) *
                       std::max(0.0f, inter_y2 - inter_y1);
    float union_area = a.w * a.h + b.w * b.h - inter_area;

    return union_area > 0 ? inter_area / union_area : 0;
}

static std::vector<Detection> nms(std::vector<Detection>& dets, float iou_thresh) {
    std::sort(dets.begin(), dets.end(),
        [](const Detection& a, const Detection& b) {
            return a.confidence > b.confidence;
        });

    std::vector<Detection> result;
    std::vector<bool> suppressed(dets.size(), false);

    for (size_t i = 0; i < dets.size(); i++) {
        if (suppressed[i]) continue;
        result.push_back(dets[i]);
        for (size_t j = i + 1; j < dets.size(); j++) {
            if (!suppressed[j] && iou(dets[i], dets[j]) > iou_thresh) {
                suppressed[j] = true;
            }
        }
    }
    return result;
}

// ============================================================
// JNI Functions
// ============================================================
extern "C" {

/// Initialize TFLite model from file path
JNIEXPORT jboolean JNICALL
Java_com_example_cubevision_CubeDetectorPlugin_nativeInit(
    JNIEnv* env, jobject /* this */,
    jstring model_path_j)
{
    if (g_initialized) {
        LOGI("Model already initialized, reusing.");
        return JNI_TRUE;
    }

    const char* model_path = env->GetStringUTFChars(model_path_j, nullptr);
    LOGI("Loading TFLite model from: %s", model_path);

    // Load model from file
    g_model = TfLiteModelCreateFromFile(model_path);
    env->ReleaseStringUTFChars(model_path_j, model_path);

    if (!g_model) {
        LOGE("Failed to load TFLite model");
        return JNI_FALSE;
    }

    // Create interpreter options
    g_options = TfLiteInterpreterOptionsCreate();
    TfLiteInterpreterOptionsSetNumThreads(g_options, 2);

    // Create interpreter
    g_interpreter = TfLiteInterpreterCreate(g_model, g_options);
    if (!g_interpreter) {
        LOGE("Failed to create TFLite interpreter");
        TfLiteModelDelete(g_model);
        g_model = nullptr;
        return JNI_FALSE;
    }

    // Allocate tensors
    if (TfLiteInterpreterAllocateTensors(g_interpreter) != kTfLiteOk) {
        LOGE("Failed to allocate tensors");
        TfLiteInterpreterDelete(g_interpreter);
        TfLiteModelDelete(g_model);
        g_interpreter = nullptr;
        g_model = nullptr;
        return JNI_FALSE;
    }

    // Log input/output tensor info
    TfLiteTensor* input = TfLiteInterpreterGetInputTensor(g_interpreter, 0);
    LOGI("Input tensor: type=%d, dims=%d", TfLiteTensorType(input), TfLiteTensorNumDims(input));
    for (int i = 0; i < TfLiteTensorNumDims(input); i++) {
        LOGI("  dim[%d] = %d", i, TfLiteTensorDim(input, i));
    }

    const TfLiteTensor* output = TfLiteInterpreterGetOutputTensor(g_interpreter, 0);
    LOGI("Output tensor: type=%d, dims=%d", TfLiteTensorType(output), TfLiteTensorNumDims(output));
    for (int i = 0; i < TfLiteTensorNumDims(output); i++) {
        LOGI("  dim[%d] = %d", i, TfLiteTensorDim(output, i));
    }

    g_initialized = true;
    LOGI("TFLite model initialized successfully!");
    return JNI_TRUE;
}

/// Run inference on a YUV420 camera frame
/// Returns float array: [n, x1,y1,w1,h1,conf1, x2,y2,w2,h2,conf2, ...]
JNIEXPORT jfloatArray JNICALL
Java_com_example_cubevision_CubeDetectorPlugin_nativeDetect(
    JNIEnv* env, jobject /* this */,
    jbyteArray y_plane_j, jbyteArray u_plane_j, jbyteArray v_plane_j,
    jint width, jint height,
    jint y_row_stride, jint uv_row_stride, jint uv_pixel_stride)
{
    if (!g_initialized || !g_interpreter) {
        LOGE("Model not initialized!");
        jfloatArray empty = env->NewFloatArray(1);
        float zero = 0;
        env->SetFloatArrayRegion(empty, 0, 1, &zero);
        return empty;
    }

    // Get YUV data
    jbyte* y_data = env->GetByteArrayElements(y_plane_j, nullptr);
    jbyte* u_data = env->GetByteArrayElements(u_plane_j, nullptr);
    jbyte* v_data = env->GetByteArrayElements(v_plane_j, nullptr);

    // Convert YUV → RGB
    std::vector<uint8_t> rgb(width * height * 3);
    yuv420_to_rgb(
        reinterpret_cast<uint8_t*>(y_data),
        reinterpret_cast<uint8_t*>(u_data),
        reinterpret_cast<uint8_t*>(v_data),
        y_row_stride, uv_row_stride, uv_pixel_stride,
        width, height,
        rgb.data());

    env->ReleaseByteArrayElements(y_plane_j, y_data, JNI_ABORT);
    env->ReleaseByteArrayElements(u_plane_j, u_data, JNI_ABORT);
    env->ReleaseByteArrayElements(v_plane_j, v_data, JNI_ABORT);

    // Resize to model input (640x640)
    std::vector<uint8_t> resized(MODEL_INPUT_W * MODEL_INPUT_H * MODEL_INPUT_C);
    resize_rgb(rgb.data(), width, height, resized.data(), MODEL_INPUT_W, MODEL_INPUT_H);

    // Get input tensor and check type
    TfLiteTensor* input_tensor = TfLiteInterpreterGetInputTensor(g_interpreter, 0);
    TfLiteType input_type = TfLiteTensorType(input_tensor);

    if (input_type == kTfLiteUInt8) {
        // INT8/UINT8 quantized model - copy directly
        TfLiteTensorCopyFromBuffer(input_tensor, resized.data(), resized.size());
    } else if (input_type == kTfLiteInt8) {
        // Signed INT8 - offset by 128
        std::vector<int8_t> input_int8(resized.size());
        for (size_t i = 0; i < resized.size(); i++) {
            input_int8[i] = static_cast<int8_t>(static_cast<int>(resized[i]) - 128);
        }
        TfLiteTensorCopyFromBuffer(input_tensor, input_int8.data(), input_int8.size());
    } else if (input_type == kTfLiteFloat32) {
        // Float model - normalize to [0, 1]
        std::vector<float> input_float(resized.size());
        for (size_t i = 0; i < resized.size(); i++) {
            input_float[i] = resized[i] / 255.0f;
        }
        TfLiteTensorCopyFromBuffer(input_tensor, input_float.data(),
            input_float.size() * sizeof(float));
    }

    // Run inference
    if (TfLiteInterpreterInvoke(g_interpreter) != kTfLiteOk) {
        LOGE("Inference failed!");
        jfloatArray empty = env->NewFloatArray(1);
        float zero = 0;
        env->SetFloatArrayRegion(empty, 0, 1, &zero);
        return empty;
    }

    // Parse output: shape (1, 5, 8400) → transposed to 8400 detections of 5 values
    const TfLiteTensor* output_tensor = TfLiteInterpreterGetOutputTensor(g_interpreter, 0);
    TfLiteType output_type = TfLiteTensorType(output_tensor);

    // Read output into float buffer
    int num_outputs = TfLiteTensorDim(output_tensor, 1);  // 5
    int num_boxes = TfLiteTensorDim(output_tensor, 2);     // 8400

    std::vector<float> output_float(num_outputs * num_boxes);

    if (output_type == kTfLiteFloat32) {
        TfLiteTensorCopyToBuffer(output_tensor, output_float.data(),
            output_float.size() * sizeof(float));
    } else if (output_type == kTfLiteInt8) {
        // Dequantize
        std::vector<int8_t> raw(output_float.size());
        TfLiteTensorCopyToBuffer(output_tensor, raw.data(), raw.size());
        // Get quantization params
        TfLiteQuantizationParams params = TfLiteTensorQuantizationParams(output_tensor);
        for (size_t i = 0; i < raw.size(); i++) {
            output_float[i] = (static_cast<float>(raw[i]) - params.zero_point) * params.scale;
        }
    } else if (output_type == kTfLiteUInt8) {
        std::vector<uint8_t> raw(output_float.size());
        TfLiteTensorCopyToBuffer(output_tensor, raw.data(), raw.size());
        TfLiteQuantizationParams params = TfLiteTensorQuantizationParams(output_tensor);
        for (size_t i = 0; i < raw.size(); i++) {
            output_float[i] = (static_cast<float>(raw[i]) - params.zero_point) * params.scale;
        }
    }

    // Parse detections: output is (1, 5, 8400)
    // Row 0: cx, Row 1: cy, Row 2: w, Row 3: h, Row 4: confidence
    std::vector<Detection> detections;
    for (int i = 0; i < num_boxes; i++) {
        float conf = output_float[4 * num_boxes + i];
        if (conf > CONF_THRESHOLD) {
            Detection det;
            det.x = output_float[0 * num_boxes + i] / MODEL_INPUT_W;  // normalize
            det.y = output_float[1 * num_boxes + i] / MODEL_INPUT_H;
            det.w = output_float[2 * num_boxes + i] / MODEL_INPUT_W;
            det.h = output_float[3 * num_boxes + i] / MODEL_INPUT_H;
            det.confidence = conf;
            detections.push_back(det);
        }
    }

    // Apply NMS
    auto final_dets = nms(detections, NMS_IOU_THRESHOLD);

    LOGD("Detections: %zu raw, %zu after NMS", detections.size(), final_dets.size());

    // Build result: [count, x1,y1,w1,h1,conf1, ...]
    int result_size = 1 + static_cast<int>(final_dets.size()) * 5;
    std::vector<float> result(result_size);
    result[0] = static_cast<float>(final_dets.size());

    for (size_t i = 0; i < final_dets.size(); i++) {
        int offset = 1 + static_cast<int>(i) * 5;
        result[offset + 0] = final_dets[i].x;
        result[offset + 1] = final_dets[i].y;
        result[offset + 2] = final_dets[i].w;
        result[offset + 3] = final_dets[i].h;
        result[offset + 4] = final_dets[i].confidence;
    }

    jfloatArray jresult = env->NewFloatArray(result_size);
    env->SetFloatArrayRegion(jresult, 0, result_size, result.data());
    return jresult;
}

/// Release model resources
JNIEXPORT void JNICALL
Java_com_example_cubevision_CubeDetectorPlugin_nativeRelease(
    JNIEnv* /* env */, jobject /* this */)
{
    if (g_interpreter) {
        TfLiteInterpreterDelete(g_interpreter);
        g_interpreter = nullptr;
    }
    if (g_options) {
        TfLiteInterpreterOptionsDelete(g_options);
        g_options = nullptr;
    }
    if (g_model) {
        TfLiteModelDelete(g_model);
        g_model = nullptr;
    }
    g_initialized = false;
    LOGI("TFLite model released.");
}

} // extern "C"
