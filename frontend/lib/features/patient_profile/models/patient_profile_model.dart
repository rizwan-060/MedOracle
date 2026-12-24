/// Data model matching backend `PatientProfileResponse` / `PatientProfileUpdate`.
class PatientProfile {
  const PatientProfile({
    this.id,
    this.userId,
    this.dateOfBirth,
    this.gender,
    this.heightCm,
    this.weightKg,
    this.waistCircumferenceCm,
    this.smokingStatus,
    this.activityLevel,
    this.bloodGroup,
    this.sleepHours,
    this.dailyFruitVegIntake,
    this.stressLevel,
    this.createdAt,
    this.updatedAt,
  });

  final String? id;
  final String? userId;
  final String? dateOfBirth;
  final String? gender;
  final double? heightCm;
  final double? weightKg;
  final double? waistCircumferenceCm;
  final String? smokingStatus;
  final String? activityLevel;
  final String? bloodGroup;
  final double? sleepHours;
  final bool? dailyFruitVegIntake;
  final String? stressLevel;
  final String? createdAt;
  final String? updatedAt;

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  factory PatientProfile.fromJson(Map<String, dynamic> json) {
    return PatientProfile(
      id: json['id']?.toString(),
      userId: json['user_id']?.toString(),
      dateOfBirth: json['date_of_birth']?.toString(),
      gender: json['gender']?.toString(),
      heightCm: _toDouble(json['height_cm']),
      weightKg: _toDouble(json['weight_kg']),
      waistCircumferenceCm: _toDouble(json['waist_circumference_cm']),
      smokingStatus: json['smoking_status']?.toString(),
      activityLevel: json['activity_level']?.toString(),
      bloodGroup: json['blood_group']?.toString(),
      sleepHours: _toDouble(json['sleep_hours']),
      dailyFruitVegIntake: json['daily_fruit_veg_intake'] is bool
          ? json['daily_fruit_veg_intake'] as bool
          : null,
      stressLevel: json['stress_level']?.toString(),
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
    );
  }

  /// Payload for `PUT /api/v1/patient/profile` (`PatientProfileUpdate`).
  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      if (dateOfBirth != null && dateOfBirth!.trim().isNotEmpty)
        'date_of_birth': dateOfBirth!.trim(),
      if (gender != null && gender!.isNotEmpty) 'gender': gender,
      if (heightCm != null) 'height_cm': heightCm,
      if (weightKg != null) 'weight_kg': weightKg,
      if (waistCircumferenceCm != null)
        'waist_circumference_cm': waistCircumferenceCm,
      if (smokingStatus != null && smokingStatus!.isNotEmpty)
        'smoking_status': smokingStatus,
      if (activityLevel != null && activityLevel!.isNotEmpty)
        'activity_level': activityLevel,
      if (bloodGroup != null && bloodGroup!.isNotEmpty)
        'blood_group': bloodGroup,
      if (sleepHours != null) 'sleep_hours': sleepHours,
      if (dailyFruitVegIntake != null)
        'daily_fruit_veg_intake': dailyFruitVegIntake,
      if (stressLevel != null && stressLevel!.isNotEmpty)
        'stress_level': stressLevel,
    };
  }

  bool get isEmpty =>
      dateOfBirth == null &&
      gender == null &&
      heightCm == null &&
      weightKg == null &&
      waistCircumferenceCm == null &&
      smokingStatus == null &&
      activityLevel == null &&
      bloodGroup == null &&
      sleepHours == null &&
      dailyFruitVegIntake == null &&
      stressLevel == null;

  PatientProfile copyWith({
    String? dateOfBirth,
    String? gender,
    double? heightCm,
    double? weightKg,
    double? waistCircumferenceCm,
    String? smokingStatus,
    String? activityLevel,
    String? bloodGroup,
    double? sleepHours,
    bool? dailyFruitVegIntake,
    String? stressLevel,
  }) {
    return PatientProfile(
      id: id,
      userId: userId,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      gender: gender ?? this.gender,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      waistCircumferenceCm: waistCircumferenceCm ?? this.waistCircumferenceCm,
      smokingStatus: smokingStatus ?? this.smokingStatus,
      activityLevel: activityLevel ?? this.activityLevel,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      sleepHours: sleepHours ?? this.sleepHours,
      dailyFruitVegIntake: dailyFruitVegIntake ?? this.dailyFruitVegIntake,
      stressLevel: stressLevel ?? this.stressLevel,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
