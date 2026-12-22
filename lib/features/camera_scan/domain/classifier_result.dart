class ClassifierResult {
  final String label;
  final double confidence;
  final bool isHealthy;
  final String diseaseName;
  final String treatmentPlan;
  final String severity;

  // Comprehensive plant & agronomic fields
  final String plantName;
  final String cropType;
  final String botanicalName;
  final String symptoms;
  final String immediateActions;
  final String organicRemedies;
  final String chemicalRemedies;
  final String preventiveTips;
  final bool isPlant;
  final bool isOfflineFallback;
  final String failureReason;

  ClassifierResult({
    required this.label,
    required this.confidence,
    this.isHealthy = false,
    this.diseaseName = '',
    this.treatmentPlan = '',
    this.severity = 'Unknown',
    this.plantName = '',
    this.cropType = '',
    this.botanicalName = '',
    this.symptoms = '',
    this.immediateActions = '',
    this.organicRemedies = '',
    this.chemicalRemedies = '',
    this.preventiveTips = '',
    this.isPlant = true,
    this.isOfflineFallback = false,
    this.failureReason = '',
  });

  ClassifierResult copyWith({
    String? label,
    double? confidence,
    bool? isHealthy,
    String? diseaseName,
    String? treatmentPlan,
    String? severity,
    String? plantName,
    String? cropType,
    String? botanicalName,
    String? symptoms,
    String? immediateActions,
    String? organicRemedies,
    String? chemicalRemedies,
    String? preventiveTips,
    bool? isPlant,
    bool? isOfflineFallback,
    String? failureReason,
  }) {
    return ClassifierResult(
      label: label ?? this.label,
      confidence: confidence ?? this.confidence,
      isHealthy: isHealthy ?? this.isHealthy,
      diseaseName: diseaseName ?? this.diseaseName,
      treatmentPlan: treatmentPlan ?? this.treatmentPlan,
      severity: severity ?? this.severity,
      plantName: plantName ?? this.plantName,
      cropType: cropType ?? this.cropType,
      botanicalName: botanicalName ?? this.botanicalName,
      symptoms: symptoms ?? this.symptoms,
      immediateActions: immediateActions ?? this.immediateActions,
      organicRemedies: organicRemedies ?? this.organicRemedies,
      chemicalRemedies: chemicalRemedies ?? this.chemicalRemedies,
      preventiveTips: preventiveTips ?? this.preventiveTips,
      isPlant: isPlant ?? this.isPlant,
      isOfflineFallback: isOfflineFallback ?? this.isOfflineFallback,
      failureReason: failureReason ?? this.failureReason,
    );
  }

  @override
  String toString() {
    return 'ClassifierResult(label: $label, plant: $plantName, cropType: $cropType, confidence: ${(confidence * 100).toStringAsFixed(2)}%, healthy: $isHealthy, disease: $diseaseName)';
  }
}
