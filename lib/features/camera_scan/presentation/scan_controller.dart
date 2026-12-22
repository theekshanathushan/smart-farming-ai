import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../data/crop_disease_classifier.dart';
import '../domain/classifier_result.dart';
import 'scan_history_screen.dart';
import '../../../core/local_db/app_database.dart';
import '../../../core/services/firebase_sync_service.dart';
import '../../../core/providers/locale_provider.dart';

class ScanState {
  final bool isLoading;
  final String? imagePath;
  final ClassifierResult? result;
  final String? error;
  final bool isSaved;

  ScanState({
    this.isLoading = false,
    this.imagePath,
    this.result,
    this.error,
    this.isSaved = false,
  });

  ScanState copyWith({
    bool? isLoading,
    String? imagePath,
    ClassifierResult? result,
    String? error,
    bool? isSaved,
  }) {
    return ScanState(
      isLoading: isLoading ?? this.isLoading,
      imagePath: imagePath ?? this.imagePath,
      result: result ?? this.result,
      error: error ?? this.error,
      isSaved: isSaved ?? this.isSaved,
    );
  }
}

class ScanController extends StateNotifier<ScanState> {
  final ICropDiseaseClassifier _classifier;
  final AppDatabase _db;
  final FirebaseSyncService _syncService;
  final Ref _ref;
  final ImagePicker _picker = ImagePicker();

  ScanController(this._classifier, this._db, this._syncService, this._ref) : super(ScanState());

  Future<String> _persistImageToAppStorage(String sourcePath) async {
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final scanDir = Directory(p.join(docsDir.path, 'scan_images'));
      if (sourcePath.startsWith(scanDir.path)) {
        return sourcePath;
      }
      if (!await scanDir.exists()) {
        await scanDir.create(recursive: true);
      }
      final ext = p.extension(sourcePath).isNotEmpty ? p.extension(sourcePath) : '.jpg';
      final destPath = p.join(scanDir.path, 'scan_${DateTime.now().millisecondsSinceEpoch}$ext');
      final copied = await File(sourcePath).copy(destPath);
      return copied.path;
    } catch (e) {
      debugPrint('Persist scan image warning: $e');
      return sourcePath;
    }
  }

  String _buildNotesFromResult(ClassifierResult res) {
    final parts = <String>[];
    if (res.plantName.isNotEmpty) parts.add('Plant: ${res.plantName}');
    if (!res.isHealthy && res.diseaseName.isNotEmpty) parts.add('Disease: ${res.diseaseName}');
    if (!res.isHealthy && res.severity.isNotEmpty && res.severity != 'None') {
      parts.add('Severity: ${res.severity}');
    }
    if (res.treatmentPlan.isNotEmpty) parts.add(res.treatmentPlan);
    return parts.join(' • ');
  }

  Future<void> captureAndClassify(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (image == null) return;

      final permanentPath = await _persistImageToAppStorage(image.path);
      state = ScanState(
        isLoading: true,
        imagePath: permanentPath,
        error: null,
        isSaved: false,
      );

      final currentLang = _ref.read(localeProvider).languageCode;
      final results = await _classifier.classifyImage(permanentPath, language: currentLang);
      final topResult = results.isNotEmpty ? results.first : null;

      state = state.copyWith(
        isLoading: false,
        result: topResult,
      );

      // Automatically save every valid plant scan & photo to Scan History
      if (topResult != null && topResult.isPlant && topResult.confidence > 0) {
        await saveResult(_buildNotesFromResult(topResult));
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<bool> saveResult(String? notes) async {
    if (state.imagePath == null || state.result == null) return false;
    if (state.isSaved) return true;

    try {
      final permanentPath = await _persistImageToAppStorage(state.imagePath!);
      final now = DateTime.now();
      final effectiveNotes = (notes != null && notes.trim().isNotEmpty)
          ? notes.trim()
          : _buildNotesFromResult(state.result!);

      await _db.insertScanResult(ScanResultsCompanion(
        imagePath: Value(permanentPath),
        predictedLabel: Value(state.result!.label),
        confidence: Value(state.result!.confidence),
        timestamp: Value(now),
        notes: effectiveNotes.isNotEmpty ? Value(effectiveNotes) : const Value.absent(),
      ));

      _syncService.syncScanResult(
        predictedLabel: state.result!.label,
        confidence: state.result!.confidence,
        imagePath: permanentPath,
        notes: effectiveNotes.isNotEmpty ? effectiveNotes : null,
        timestamp: now,
      );

      _ref.invalidate(scanHistoryProvider);
      state = state.copyWith(imagePath: permanentPath, isSaved: true);
      return true;
    } catch (e) {
      state = state.copyWith(error: "Failed to save: $e");
      return false;
    }
  }

  void reset() {
    state = ScanState();
  }
}

final scanControllerProvider = StateNotifierProvider<ScanController, ScanState>((ref) {
  final classifier = ref.watch(cropDiseaseClassifierProvider);
  final db = ref.watch(databaseProvider);
  final syncService = ref.watch(firebaseSyncServiceProvider);
  return ScanController(classifier, db, syncService, ref);
});
