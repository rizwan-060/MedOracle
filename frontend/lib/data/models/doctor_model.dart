/// A specialist that the results flow can point the patient to.
///
/// Field names mirror the backend `doctors` schema so the mock repository can
/// be swapped for the live API without touching the UI.
class Doctor {
  const Doctor({
    required this.name,
    required this.specialty,
    required this.clinic,
    this.distanceKm,
    required this.nextAvailable,
    this.experienceYears = 0,
    this.city,
    this.area,
  });

  /// Full name of the specialist.
  final String name;

  /// Specialty, e.g. `Cardiologist`.
  final String specialty;

  /// Clinic or hospital the specialist works at.
  final String clinic;

  /// Distance from the patient in kilometres (`null` when coordinates are not supplied).
  final double? distanceKm;

  /// Earliest appointment slot, formatted for display.
  final String nextAvailable;

  /// Years of clinical experience.
  final int experienceYears;

  /// City where the clinic is located.
  final String? city;

  /// Neighborhood or area within the city.
  final String? area;

  /// Distance or area formatted for display.
  String get distanceLabel {
    if (distanceKm != null) {
      return '${distanceKm!.toStringAsFixed(1)} km away';
    }
    final parts = <String>[
      if (area != null && area!.trim().isNotEmpty) area!.trim(),
      if (city != null && city!.trim().isNotEmpty) city!.trim(),
    ];
    if (parts.isNotEmpty) {
      return parts.join(', ');
    }
    return 'Location on file';
  }
}
