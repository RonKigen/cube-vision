// CubeVision OpenCV Color Detector
// Production-ready architecture: TFLite (face detection) + OpenCV (color extraction)
//
// Pipeline:
//   1. Load JPEG image
//   2. Get YOLO bounding box (from Kotlin TFLite)
//   3. Crop to detected cube face
//   4. Apply perspective correction (optional)
//   5. Split into 3x3 grid
//   6. Detect color for each cell using HSV thresholds
//   7. Return array of 9 colors ["W","R","G","Y","O","B",...]

#include <jni.h>
#include <android/log.h>
#include <android/bitmap.h>
#include <string>
#include <vector>
#include <algorithm>
#include <cmath>

#include <opencv2/core.hpp>
#include <opencv2/imgproc.hpp>
#include <opencv2/imgcodecs.hpp>

#define LOG_TAG "OpenCVColorDetector"
#define LOGD(...) __android_log_print(ANDROID_LOG_DEBUG, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)

using namespace cv;

// ============================================================
// HSV Color Classification Thresholds
// ============================================================
struct ColorRange {
    const char* name;
    char code;  // W, R, G, Y, O, B
    Scalar hsv_low;
    Scalar hsv_high;
    float min_value;  // Brightness threshold
};

// HSV ranges optimized for Rubik's cube colors under indoor lighting
static const ColorRange COLOR_RANGES[] = {
    // White: Low saturation + high brightness
    {"White", 'W', Scalar(0, 0, 200), Scalar(180, 30, 255), 200},
    
    // Red: Hue wraps around (0-10° or 170-180°)
    {"Red", 'R', Scalar(0, 100, 100), Scalar(10, 255, 255), 100},
    {"Red2", 'R', Scalar(170, 100, 100), Scalar(180, 255, 255), 100},  // Second red range
    
    // Orange: Between red and yellow
    {"Orange", 'O', Scalar(11, 100, 100), Scalar(25, 255, 255), 100},
    
    // Yellow: Bright and saturated
    {"Yellow", 'Y', Scalar(26, 100, 150), Scalar(35, 255, 255), 150},
    
    // Green: Mid-hue range
    {"Green", 'G', Scalar(36, 80, 80), Scalar(85, 255, 255), 80},
    
    // Blue: Cool hues
    {"Blue", 'B', Scalar(86, 80, 80), Scalar(130, 255, 255), 80},
};

// ============================================================
// Classify a single HSV color
// ============================================================
char classifyColor(const Vec3b& hsv) {
    int h = hsv[0];  // 0-180 in OpenCV
    int s = hsv[1];  // 0-255
    int v = hsv[2];  // 0-255
    
    // Check each color range
    for (const auto& range : COLOR_RANGES) {
        if (h >= range.hsv_low[0] && h <= range.hsv_high[0] &&
            s >= range.hsv_low[1] && s <= range.hsv_high[1] &&
            v >= range.hsv_low[2] && v <= range.hsv_high[2] &&
            v >= range.min_value) {
            return range.code;
        }
    }
    
    // Default fallback: classify by dominant feature
    if (v > 200 && s < 30) return 'W';  // White
    if (v < 80) return 'B';  // Dark → Blue (common misclassification)
    if (s < 50) return 'W';  // Low saturation → White
    
    // Classify by hue if saturated
    if (h < 15 || h > 165) return 'R';  // Red
    if (h >= 15 && h < 30) return 'O';   // Orange
    if (h >= 30 && h < 40) return 'Y';   // Yellow
    if (h >= 40 && h < 85) return 'G';   // Green
    return 'B';  // Blue
}

// ============================================================
// Detect color in a region by averaging pixels
// ============================================================
char detectRegionColor(const Mat& hsv, const Rect& roi) {
    // Ensure ROI is within bounds
    Rect safeRoi = roi & Rect(0, 0, hsv.cols, hsv.rows);
    if (safeRoi.width <= 0 || safeRoi.height <= 0) {
        LOGE("Invalid ROI: %d,%d %dx%d", roi.x, roi.y, roi.width, roi.height);
        return 'W';  // Default to white
    }
    
    Mat region = hsv(safeRoi);
    
    // Sample center 60% of region to avoid edges
    int centerW = static_cast<int>(safeRoi.width * 0.6);
    int centerH = static_cast<int>(safeRoi.height * 0.6);
    int offsetX = (safeRoi.width - centerW) / 2;
    int offsetY = (safeRoi.height - centerH) / 2;
    
    Rect centerRect(offsetX, offsetY, centerW, centerH);
    Mat centerRegion = region(centerRect);
    
    // Calculate average HSV
    Scalar avgHSV = mean(centerRegion);
    Vec3b avgColor(static_cast<uchar>(avgHSV[0]), 
                   static_cast<uchar>(avgHSV[1]), 
                   static_cast<uchar>(avgHSV[2]));
    
    char detectedColor = classifyColor(avgColor);
    
    LOGD("Region [%d,%d %dx%d]: HSV(%.1f,%.1f,%.1f) → %c",
         roi.x, roi.y, roi.width, roi.height,
         avgHSV[0], avgHSV[1], avgHSV[2], detectedColor);
    
    return detectedColor;
}

// ============================================================
// Apply perspective correction if cube is tilted
// Using "Geometry First, Color Second" approach
// ============================================================
Mat correctPerspective(const Mat& cropped) {
    // Step 1: Convert to grayscale
    Mat gray;
    cvtColor(cropped, gray, COLOR_BGR2GRAY);
    
    // Step 2: Apply Gaussian blur to reduce noise (stronger blur for better contours)
    Mat blurred;
    GaussianBlur(gray, blurred, Size(7, 7), 0);
    
    // Step 3: Use Adaptive Threshold instead of Canny for better lighting handling
    Mat thresh;
    adaptiveThreshold(blurred, thresh, 255, ADAPTIVE_THRESH_GAUSSIAN_C, 
                      THRESH_BINARY, 11, 2);
    
    // Step 4: Morphological operations to clean up the edges
    Mat kernel = getStructuringElement(MORPH_RECT, Size(3, 3));
    morphologyEx(thresh, thresh, MORPH_CLOSE, kernel);
    morphologyEx(thresh, thresh, MORPH_OPEN, kernel);
    
    // Step 5: Find contours
    std::vector<std::vector<Point>> contours;
    findContours(thresh, contours, RETR_EXTERNAL, CHAIN_APPROX_SIMPLE);
    
    // Step 6: Find the best square-like contour
    double maxScore = 0;
    std::vector<Point> largestQuad;
    
    for (const auto& contour : contours) {
        double area = contourArea(contour);
        double imageArea = cropped.rows * cropped.cols;
        
        // Must be at least 15% of image (more forgiving for tilted cubes)
        if (area < imageArea * 0.15) continue;
        
        // Approximate contour to polygon (more aggressive for better corner detection)
        std::vector<Point> approx;
        double perimeter = arcLength(contour, true);
        double epsilon = 0.04 * perimeter; // Increased from 0.02 for better approximation
        approxPolyDP(contour, approx, epsilon, true);
        
        // Look for quadrilaterals (4 corners)
        if (approx.size() == 4) {
            // Calculate "squareness" score
            Rect bounds = boundingRect(approx);
            double aspectRatio = static_cast<double>(bounds.width) / bounds.height;
            
            // Prefer squares (aspect ratio close to 1.0)
            double squareness = 1.0 - fabs(1.0 - aspectRatio);
            
            // Prefer larger areas
            double areaScore = area / imageArea;
            
            // Combined score: prefer square-ish, large contours
            double score = squareness * 0.7 + areaScore * 0.3;
            
            if (score > maxScore) {
                maxScore = score;
                largestQuad = approx;
            }
        }
    }
    
    // Step 7: Apply perspective transform if we found a good quadrilateral
    if (largestQuad.size() == 4 && maxScore > 0.3) {
        LOGD("Found quadrilateral with score %.3f, applying perspective correction", maxScore);
        
        // Order points: top-left, top-right, bottom-right, bottom-left
        std::vector<Point2f> srcPoints(4);
        std::vector<Point2f> dstPoints(4);
        
        // Sort points by y-coordinate
        std::sort(largestQuad.begin(), largestQuad.end(), 
                  [](const Point& a, const Point& b) { return a.y < b.y; });
        
        // Top two points
        if (largestQuad[0].x < largestQuad[1].x) {
            srcPoints[0] = largestQuad[0];  // top-left
            srcPoints[1] = largestQuad[1];  // top-right
        } else {
            srcPoints[0] = largestQuad[1];  // top-left
            srcPoints[1] = largestQuad[0];  // top-right
        }
        
        // Bottom two points
        if (largestQuad[2].x < largestQuad[3].x) {
            srcPoints[3] = largestQuad[2];  // bottom-left
            srcPoints[2] = largestQuad[3];  // bottom-right
        } else {
            srcPoints[3] = largestQuad[3];  // bottom-left
            srcPoints[2] = largestQuad[2];  // bottom-right
        }
        
        // Destination points for 300x300 square
        dstPoints[0] = Point2f(0, 0);           // top-left
        dstPoints[1] = Point2f(299, 0);         // top-right
        dstPoints[2] = Point2f(299, 299);       // bottom-right
        dstPoints[3] = Point2f(0, 299);         // bottom-left
        
        // Get perspective transform matrix
        Mat transform = getPerspectiveTransform(srcPoints, dstPoints);
        
        // Apply transform
        Mat corrected;
        warpPerspective(cropped, corrected, transform, Size(300, 300));
        
        LOGD("Perspective correction applied successfully");
        return corrected;
    }
    
    // Fallback: No quadrilateral found, just resize
    LOGD("No quadrilateral found (maxScore=%.3f), using simple resize - may capture background!", maxScore);
    Mat corrected;
    resize(cropped, corrected, Size(300, 300), 0, 0, INTER_LINEAR);
    return corrected;
}

// ============================================================
// JNI Method: Process image and return 9 colors
// 
// Input: imagePath (JPEG file), bounding box (x, y, w, h normalized 0-1)
// Output: String array of 9 colors in row-major order [0..8]
// ============================================================
extern "C"
JNIEXPORT jobjectArray JNICALL
Java_com_example_cubevision_CubeDetectorPlugin_detectColorsNative(
    JNIEnv* env,
    jobject /* this */,
    jstring jImagePath,
    jfloat normX,
    jfloat normY,
    jfloat normW,
    jfloat normH
) {
    // Convert Java string to C++ string
    const char* imagePath = env->GetStringUTFChars(jImagePath, nullptr);
    if (!imagePath) {
        LOGE("Failed to get image path");
        return nullptr;
    }
    
    LOGI("Processing image: %s, bbox: (%.2f,%.2f,%.2f,%.2f)",
         imagePath, normX, normY, normW, normH);
    
    // Load image from file
    Mat image = imread(imagePath, IMREAD_COLOR);
    env->ReleaseStringUTFChars(jImagePath, imagePath);
    
    if (image.empty()) {
        LOGE("Failed to load image");
        return nullptr;
    }
    
    int imgW = image.cols;
    int imgH = image.rows;
    LOGD("Image loaded: %dx%d", imgW, imgH);
    
    // Convert normalized bbox to pixel coordinates
    int x = static_cast<int>(normX * imgW);
    int y = static_cast<int>(normY * imgH);
    int w = static_cast<int>(normW * imgW);
    int h = static_cast<int>(normH * imgH);
    
    // Ensure bbox is within image bounds
    x = std::max(0, std::min(x, imgW - 1));
    y = std::max(0, std::min(y, imgH - 1));
    w = std::max(1, std::min(w, imgW - x));
    h = std::max(1, std::min(h, imgH - y));
    
    LOGD("Pixel bbox: (%d,%d,%d,%d)", x, y, w, h);
    
    // Crop to detected cube face
    Rect bbox(x, y, w, h);
    Mat cropped = image(bbox);
    
    // Apply perspective correction and resize to 300x300
    Mat corrected = correctPerspective(cropped);
    
    // Convert to HSV for color detection
    Mat hsv;
    cvtColor(corrected, hsv, COLOR_BGR2HSV);
    
    LOGD("Processing 3x3 grid on %dx%d image", corrected.cols, corrected.rows);
    
    // Split into 3x3 grid and detect colors
    const int gridSize = 3;
    const int cellW = corrected.cols / gridSize;
    const int cellH = corrected.rows / gridSize;
    
    std::vector<char> colors;
    std::vector<Vec3b> hsvSamples;  // Store HSV values for relative comparison
    colors.reserve(9);
    hsvSamples.reserve(9);
    
    for (int row = 0; row < gridSize; row++) {
        for (int col = 0; col < gridSize; col++) {
            Rect cellRect(col * cellW, row * cellH, cellW, cellH);
            char color = detectRegionColor(hsv, cellRect);
            colors.push_back(color);
            
            // Also store average HSV for relative comparison
            Mat cellRegion = hsv(cellRect);
            int centerW = static_cast<int>(cellRect.width * 0.6);
            int centerH = static_cast<int>(cellRect.height * 0.6);
            int offsetX = (cellRect.width - centerW) / 2;
            int offsetY = (cellRect.height - centerH) / 2;
            Rect centerRect(offsetX, offsetY, centerW, centerH);
            Mat centerRegion = cellRegion(centerRect);
            Scalar avgHSV = mean(centerRegion);
            hsvSamples.push_back(Vec3b(static_cast<uchar>(avgHSV[0]), 
                                       static_cast<uchar>(avgHSV[1]), 
                                       static_cast<uchar>(avgHSV[2])));
        }
    }
    
    // Relative comparison: If too many "whites", check if some are actually colored
    int whiteCount = 0;
    for (char c : colors) {
        if (c == 'W') whiteCount++;
    }
    
    if (whiteCount >= 6) {
        LOGD("Too many whites detected (%d/9), applying relative comparison", whiteCount);
        
        // Find the highest saturation among "whites"
        int maxSaturation = 0;
        for (int i = 0; i < 9; i++) {
            if (colors[i] == 'W' && hsvSamples[i][1] > maxSaturation) {
                maxSaturation = hsvSamples[i][1];
            }
        }
        
        // Re-classify "whites" with saturation > 50% of max as colored
        if (maxSaturation > 40) {
            for (int i = 0; i < 9; i++) {
                if (colors[i] == 'W' && hsvSamples[i][1] > maxSaturation * 0.5) {
                    // Re-classify by hue using more lenient thresholds
                    int h = hsvSamples[i][0];
                    if (h < 15 || h > 165) colors[i] = 'R';
                    else if (h >= 15 && h < 30) colors[i] = 'O';
                    else if (h >= 30 && h < 40) colors[i] = 'Y';
                    else if (h >= 40 && h < 85) colors[i] = 'G';
                    else colors[i] = 'B';
                    
                    LOGD("Re-classified sticker %d from W to %c (H=%d, S=%d)", 
                         i, colors[i], h, hsvSamples[i][1]);
                }
            }
        }
    }
    
    // Log detected color pattern
    LOGI("Detected 3x3 grid: [%c %c %c] [%c %c %c] [%c %c %c]",
         colors[0], colors[1], colors[2],
         colors[3], colors[4], colors[5],
         colors[6], colors[7], colors[8]);
    
    // Convert to Java String array
    jclass stringClass = env->FindClass("java/lang/String");
    jobjectArray result = env->NewObjectArray(9, stringClass, nullptr);
    
    for (int i = 0; i < 9; i++) {
        char colorStr[2] = {colors[i], '\0'};
        jstring jColor = env->NewStringUTF(colorStr);
        env->SetObjectArrayElement(result, i, jColor);
        env->DeleteLocalRef(jColor);
    }
    
    return result;
}

// ============================================================
// JNI Method: Process image without YOLO bbox (use full image)
// Useful for manual captures or when YOLO fails
// ============================================================
extern "C"
JNIEXPORT jobjectArray JNICALL
Java_com_example_cubevision_CubeDetectorPlugin_detectColorsFullImage(
    JNIEnv* env,
    jobject /* this */,
    jstring jImagePath
) {
    // Use center 80% of image as default ROI
    return Java_com_example_cubevision_CubeDetectorPlugin_detectColorsNative(
        env, nullptr, jImagePath, 0.5f, 0.5f, 0.8f, 0.8f
    );
}
