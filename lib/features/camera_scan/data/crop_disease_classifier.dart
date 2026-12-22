import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import '../domain/classifier_result.dart';
import 'gemini_crop_classifier.dart';

abstract class ICropDiseaseClassifier {
  Future<void> initialize();
  Future<List<ClassifierResult>> classifyImage(String imagePath, {String language = 'en'});
  void dispose();
}

class HybridCropDiseaseClassifier implements ICropDiseaseClassifier {
  final _tfliteClassifier = TFLiteCropDiseaseClassifier();
  final _geminiClassifier = GeminiCropClassifier();

  @override
  Future<void> initialize() async {
    await _tfliteClassifier.initialize();
  }

  @override
  Future<List<ClassifierResult>> classifyImage(String imagePath, {String language = 'en'}) async {
    String cloudFailureReason = '';

    // 1. Online AI (Gemini) - Accurate Plant Verification & Agronomic Diagnostics
    try {
      final geminiResult = await _geminiClassifier
          .analyzeImage(imagePath, language: language)
          .timeout(const Duration(seconds: 30));
      if (geminiResult != null &&
          !geminiResult.label.contains('API/Network Error') &&
          !geminiResult.label.contains('API Blocked Response')) {
        return [geminiResult];
      }
      cloudFailureReason = _geminiClassifier.lastError ?? 'Cloud AI could not analyze this image';
    } catch (e) {
      debugPrint('Gemini classification notice: $e');
      cloudFailureReason = e.toString().toLowerCase().contains('timeout')
          ? 'Cloud AI request timed out'
          : 'Cloud AI unavailable';
    }

    // 2. On-Device Offline TFLite + Computer Vision Fallback
    try {
      final offlineResults = await _tfliteClassifier.classifyImage(imagePath, language: language);
      if (offlineResults.isNotEmpty) {
        final first = offlineResults.first;
        final combinedReason = first.isPlant
            ? cloudFailureReason
            : '${first.failureReason}${cloudFailureReason.isNotEmpty ? " ($cloudFailureReason)" : ""}';
        return [
          first.copyWith(
            isOfflineFallback: true,
            failureReason: combinedReason,
          ),
        ];
      }
    } catch (e) {
      debugPrint('TFLite fallback error: $e');
      cloudFailureReason = '$cloudFailureReason; offline model error: $e';
    }

    final notRecognizedLabel = language == 'si'
        ? 'හඳුනාගත නොහැක / ශාකයක් නොවේ'
        : (language == 'ta' ? 'தாவரம் கண்டறியப்படவில்லை' : 'Scan Failed');

    final rescanPrompt = language == 'si'
        ? 'ඡායාරූපය විශ්ලේෂණය කිරීමට නොහැකි විය ($cloudFailureReason). කරුණාකර හොඳ ආලෝකයක් යටතේ ශාක පත්‍රයේ පැහැදිලි ඡායාරූපයක් ගෙන නැවත උත්සාහ කරන්න.'
        : (language == 'ta'
            ? 'படத்தை பகுப்பாய்வு செய்ய முடியவில்லை ($cloudFailureReason). நல்ல வெளிச்சத்தில் தெளிவான இலைப் படத்தை எடுத்து மீண்டும் முயற்சிக்கவும்.'
            : 'Could not analyze image ($cloudFailureReason). Please take a clear photo of a plant leaf in good lighting and try again.');

    return [
      ClassifierResult(
        label: notRecognizedLabel,
        confidence: 0.0,
        isHealthy: false,
        diseaseName: '',
        treatmentPlan: rescanPrompt,
        severity: language == 'si' ? 'නැත' : (language == 'ta' ? 'இல்லை' : 'None'),
        isPlant: false,
        isOfflineFallback: true,
        failureReason: cloudFailureReason,
      )
    ];
  }

  @override
  void dispose() {
    _tfliteClassifier.dispose();
  }
}

class TFLiteCropDiseaseClassifier implements ICropDiseaseClassifier {
  Interpreter? _interpreter;
  List<String>? _labels;

  static const String _modelPath = 'assets/models/model.tflite';
  static const String _labelsPath = 'assets/models/labels.txt';
  
  static const int _inputSize = 224;

  @override
  Future<void> initialize() async {
    try {
      _interpreter = await Interpreter.fromAsset(_modelPath);
      final labelsData = await rootBundle.loadString(_labelsPath);
      _labels = labelsData.split('\n').where((s) => s.trim().isNotEmpty).toList();
    } catch (e) {
      debugPrint('Warning: TFLite model initialization notice: $e');
      _interpreter = null;
      _labels = null;
    }
  }

  @override
  Future<List<ClassifierResult>> classifyImage(String imagePath, {String language = 'en'}) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      throw Exception("Image file not found: $imagePath");
    }

    final imageBytes = await file.readAsBytes();
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw Exception("Failed to decode image");
    }
    final image = img.bakeOrientation(decoded);

    // Attempt lazy initialize if not already done
    if (_interpreter == null) {
      try {
        await initialize();
      } catch (_) {}
    }

    final resizedImage = img.copyResize(image, width: _inputSize, height: _inputSize);

    // 1. Vegetative Leaf Analysis (Excess Green + Chlorosis/Necrosis)
    // Accepts healthy green and yellowing/spotted diseased leaves while rejecting non-plant items.
    int greenChlorophyllPixels = 0;
    int necroticChlorosisPixels = 0;
    int totalSampled = 0;

    for (int y = 0; y < resizedImage.height; y += 2) {
      for (int x = 0; x < resizedImage.width; x += 2) {
        final pixel = resizedImage.getPixel(x, y);
        final r = pixel.r.toDouble();
        final g = pixel.g.toDouble();
        final b = pixel.b.toDouble();

        // Skip pure blacks or overexposed whites
        if (r < 20 && g < 20 && b < 20) continue;
        if (r > 240 && g > 240 && b > 240) continue;
        totalSampled++;

        final excessGreen = (2 * g) - r - b;
        // Genuine green chlorophyll pigment (includes pale/olive greens)
        if ((g > r + 6 && g > b + 8 && g > 38) || (excessGreen > 18 && g >= r && g > b)) {
          greenChlorophyllPixels++;
        }
        // Yellowing chlorosis or brown necrotic spots on leaves
        else if (r > 70 && g > 55 && b < 95 && (r - g).abs() < 65 && (g - b) > 15) {
          necroticChlorosisPixels++;
        }
      }
    }

    final greenRatio = totalSampled > 0 ? greenChlorophyllPixels / totalSampled : 0.0;
    final vegetativeRatio = totalSampled > 0
        ? (greenChlorophyllPixels + necroticChlorosisPixels) / totalSampled
        : 0.0;
    final bool isActuallyPlant = totalSampled > 50 &&
        (greenRatio >= 0.08 || (vegetativeRatio >= 0.16 && greenRatio >= 0.04));

    if (!isActuallyPlant) {
      final greenPct = (greenRatio * 100).toStringAsFixed(0);
      final notPlantLabel = language == 'si'
          ? 'හඳුනාගත නොහැක / ශාකයක් නොවේ'
          : (language == 'ta' ? 'தாவரம் கண்டறியப்படவில்லை' : 'Not a Plant / Non-Vegetative Object');

      final notPlantAdvice = language == 'si'
          ? 'මෙම ඡායාරූපයෙහි ශාක පත්‍රයක් හෝ බෝගයක් ප්‍රමාණවත් ලෙස හඳුනාගත නොහැක (හරිත ප්‍රමාණය: $greenPct%). කරුණාකර සැබෑ ශාක පත්‍රයක් සමීපව, හොඳ ආලෝකයක් යටතේ ඡායාරූපගත කර නැවත ස්කෑන් කරන්න.'
          : (language == 'ta'
              ? 'இந்த படத்தில் போதுமான தாவர இலை கண்டறியப்படவில்லை ($greenPct%). நல்ல வெளிச்சத்தில் இலையை அருகில் படம் எடுத்து மீண்டும் ஸ்கேன் செய்யவும்.'
              : 'Not enough leaf/plant foliage detected ($greenPct% green area). Hold the camera closer to a single well-lit leaf and rescan.');

      return [
        ClassifierResult(
          label: notPlantLabel,
          confidence: 0.0,
          isHealthy: false,
          diseaseName: '',
          treatmentPlan: notPlantAdvice,
          severity: language == 'si' ? 'නැත' : (language == 'ta' ? 'இல்லை' : 'None'),
          isPlant: false,
          isOfflineFallback: true,
          failureReason: 'Low plant foliage in frame ($greenPct%)',
        )
      ];
    }

    // 2. Real leaf verified: Run TFLite inference if model loaded
    bool isDiseased = false;
    double confidence = 0.80;

    if (_interpreter != null && _labels != null && _labels!.length >= 2) {
      try {
        var input = List.generate(
          1,
          (i) => List.generate(
            _inputSize,
            (y) => List.generate(
              _inputSize,
              (x) {
                final pixel = resizedImage.getPixel(x, y);
                return [
                  (pixel.r - 127.5) / 127.5,
                  (pixel.g - 127.5) / 127.5,
                  (pixel.b - 127.5) / 127.5,
                ];
              },
            ),
          ),
        );

        var output = List.generate(1, (i) => List.filled(_labels!.length, 0.0));
        _interpreter!.run(input, output);

        final raw0 = output[0][0].toDouble();
        final raw1 = output[0][1].toDouble();
        final sum = raw0 + raw1;
        final double healthyProb;
        final double diseasedProb;
        if (raw0 >= 0 && raw1 >= 0 && (sum - 1.0).abs() < 0.05) {
          healthyProb = raw0;
          diseasedProb = raw1;
        } else {
          final maxLogit = math.max(raw0, raw1);
          final e0 = math.exp(raw0 - maxLogit);
          final e1 = math.exp(raw1 - maxLogit);
          final eSum = e0 + e1;
          healthyProb = e0 / eSum;
          diseasedProb = e1 / eSum;
        }

        isDiseased = diseasedProb > healthyProb;
        confidence = (isDiseased ? diseasedProb : healthyProb).clamp(0.55, 0.98);
      } catch (e) {
        debugPrint('TFLite inference error: $e');
        isDiseased = necroticChlorosisPixels > (greenChlorophyllPixels * 0.25);
      }
    } else {
      isDiseased = necroticChlorosisPixels > (greenChlorophyllPixels * 0.25);
    }

    // Return honest offline result WITHOUT mock plant species
    if (isDiseased) {
      return [
        ClassifierResult(
          label: language == 'si'
              ? 'රෝගී පත්‍ර ලක්ෂණ'
              : (language == 'ta' ? 'பாதிக்கப்பட்ட இலை' : 'Diseased Foliage'),
          confidence: confidence,
          isHealthy: false,
          diseaseName: language == 'si'
              ? 'පත්‍ර ආසාදනයක් හඳුනාගන්නා ලදී'
              : (language == 'ta' ? 'இலை பாதிப்பு கண்டறியப்பட்டது' : 'Leaf Disease Detected'),
          treatmentPlan: language == 'si'
              ? 'බෝගයේ නිශ්චිත නම, විද්‍යාත්මක වර්ගීකරණය සහ නිවැරදි රසායනික හා කාබනික ප්‍රතිකාර ලබා ගැනීමට කරුණාකර අන්තර්ජාල සම්බන්ධතාවය සක්‍රිය කර නැවත ස්කෑන් කරන්න.'
              : (language == 'ta'
                  ? 'துல்லியமான பயிர் வகை மற்றும் முழுமையான சிகிச்சை பெற இணையத்தை இயக்கி மீண்டும் ஸ்கேன் செய்யவும்.'
                  : 'To get the exact crop name, botanical identification, and verified treatment dosages, please connect to the internet and rescan.'),
          severity: language == 'si' ? 'මධ්‍යම' : (language == 'ta' ? 'நடுத்தரம்' : 'Moderate'),
          plantName: language == 'si'
              ? 'හඳුනාගත් ශාකය'
              : (language == 'ta' ? 'அடையாளம் காணப்பட்ட பயிர்' : 'Identified Plant'),
          cropType: language == 'si'
              ? 'ගොවිපළ බෝගය'
              : (language == 'ta' ? 'பயிர்' : 'Crop'),
          botanicalName: '',
          symptoms: language == 'si'
              ? 'පත්‍රයේ දුර්වර්ණ වීම් හෝ ලප නිරීක්ෂණය වේ.'
              : (language == 'ta' ? 'இலையில் நிறமாற்றம் அல்லது புள்ளிகள் காணப்படுகின்றன.' : 'Foliage discoloration or spotting detected.'),
          immediateActions: language == 'si'
              ? 'ආසාදිත කොළ අනෙක් පැළ වලින් වෙන් කර නිරීක්ෂණය කරන්න.'
              : (language == 'ta' ? 'பாதிக்கப்பட்ட செடியை ஆரோக்கியமான பயிர்களிலிருந்து தனிமைப்படுத்தவும்.' : 'Isolate affected plant from healthy crops.'),
          organicRemedies: '',
          chemicalRemedies: '',
          preventiveTips: '',
          isPlant: true,
        )
      ];
    } else {
      return [
        ClassifierResult(
          label: language == 'si'
              ? 'නිරෝගී ශාක පත්‍රය'
              : (language == 'ta' ? 'ஆரோக்கியமான இலை' : 'Healthy Leaf'),
          confidence: confidence,
          isHealthy: true,
          diseaseName: '',
          treatmentPlan: language == 'si'
              ? 'ශාක පත්‍රය නිරෝගී තත්ත්වයේ පවතී. නිතිපතා ජලය සහ කාබනික පොහොර යොදන්න.'
              : (language == 'ta'
                  ? 'இலை ஆரோக்கியமாக உள்ளது. வழக்கமான நீர் மற்றும் இயற்கை உரங்களை இடவும்.'
                  : 'Foliage appears healthy. Maintain regular watering schedule.'),
          severity: language == 'si' ? 'නැත' : (language == 'ta' ? 'இல்லை' : 'None'),
          plantName: language == 'si'
              ? 'නිරෝගී ශාකය'
              : (language == 'ta' ? 'ஆரோக்கியமான செடி' : 'Healthy Plant'),
          cropType: language == 'si'
              ? 'ගොවිපළ බෝගය'
              : (language == 'ta' ? 'பயிர்' : 'Crop'),
          botanicalName: '',
          symptoms: language == 'si'
              ? 'නිරෝගී හරිත පැහැය.'
              : (language == 'ta' ? 'ஆரோக்கியமான பச்சை இலை.' : 'Healthy green foliage.'),
          immediateActions: '',
          organicRemedies: '',
          chemicalRemedies: '',
          preventiveTips: '',
          isPlant: true,
        )
      ];
    }
  }

  @override
  void dispose() {
    _interpreter?.close();
  }
}

final cropDiseaseClassifierProvider = Provider<ICropDiseaseClassifier>((ref) {
  final classifier = HybridCropDiseaseClassifier();
  classifier.initialize();
  ref.onDispose(() => classifier.dispose());
  return classifier;
});

