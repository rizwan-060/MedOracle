import 'package:flutter_riverpod/flutter_riverpod.dart';

class As4BloodField {
  const As4BloodField({
    required this.label,
    required this.value,
    required this.unit,
    required this.reference,
  });

  final String label;
  final String value;
  final String unit;
  final String reference;

  As4BloodField copyWith({String? value}) => As4BloodField(
        label: label,
        value: value ?? this.value,
        unit: unit,
        reference: reference,
      );
}

/// Immutable state for the AS4 Labs & Vitals reference screen.
class As4LabsState {
  const As4LabsState({
    this.heartOpen = false,
    this.bloodOpen = false,
    this.detailsOpen = false,
    this.vitalsEntered = false,
    this.systolic = 120,
    this.diastolic = 80,
    this.bloodFields = const <As4BloodField>[
      As4BloodField(
        label: 'HbA1c',
        value: '',
        unit: '%',
        reference: 'Ref: < 5.7%',
      ),
      As4BloodField(
        label: 'Total Cholesterol',
        value: '',
        unit: 'mg/dL',
        reference: 'Ref: < 200 mg/dL',
      ),
      As4BloodField(
        label: 'HDL Cholesterol',
        value: '',
        unit: 'mg/dL',
        reference: 'Ref: > 40 mg/dL',
      ),
      As4BloodField(
        label: 'LDL Cholesterol',
        value: '',
        unit: 'mg/dL',
        reference: 'Ref: < 100 mg/dL',
      ),
      As4BloodField(
        label: 'Serum Creatinine',
        value: '',
        unit: 'mg/dL',
        reference: 'Ref: 0.6 to 1.3 mg/dL',
      ),
      As4BloodField(
        label: 'Fasting Blood Glucose',
        value: '',
        unit: 'mg/dL',
        reference: 'Ref: 70 to 99 mg/dL',
      ),
    ],
    this.testDate = '',
    this.labClinic = '',
    this.uploadedFileName = '',
  });

  final bool heartOpen;
  final bool bloodOpen;
  final bool detailsOpen;
  final bool vitalsEntered;
  final int systolic;
  final int diastolic;
  final List<As4BloodField> bloodFields;
  final String testDate;
  final String labClinic;
  final String uploadedFileName;

  int get bloodAddedCount =>
      bloodFields.where((As4BloodField field) => field.value.trim().isNotEmpty).length;

  String get bloodStatus => '$bloodAddedCount of 6 added';
  String get detailsStatus =>
      uploadedFileName.isEmpty ? 'Not added yet' : 'Added';

  As4LabsState copyWith({
    bool? heartOpen,
    bool? bloodOpen,
    bool? detailsOpen,
    bool? vitalsEntered,
    int? systolic,
    int? diastolic,
    List<As4BloodField>? bloodFields,
    String? testDate,
    String? labClinic,
    String? uploadedFileName,
  }) {
    return As4LabsState(
      heartOpen: heartOpen ?? this.heartOpen,
      bloodOpen: bloodOpen ?? this.bloodOpen,
      detailsOpen: detailsOpen ?? this.detailsOpen,
      vitalsEntered: vitalsEntered ?? this.vitalsEntered,
      systolic: systolic ?? this.systolic,
      diastolic: diastolic ?? this.diastolic,
      bloodFields: bloodFields ?? this.bloodFields,
      testDate: testDate ?? this.testDate,
      labClinic: labClinic ?? this.labClinic,
      uploadedFileName: uploadedFileName ?? this.uploadedFileName,
    );
  }
}

class As4LabsController extends Notifier<As4LabsState> {
  @override
  As4LabsState build() => const As4LabsState();

  void toggleHeart() =>
      state = state.copyWith(heartOpen: !state.heartOpen);

  void toggleBlood() => state = state.copyWith(bloodOpen: !state.bloodOpen);

  void toggleDetails() =>
      state = state.copyWith(detailsOpen: !state.detailsOpen);

  void changeVital({required bool systolic, required int delta}) {
    if (systolic) {
      final int next = (state.systolic + delta).clamp(70, 250);
      state = state.copyWith(systolic: next, vitalsEntered: true);
      return;
    }
    final int next = (state.diastolic + delta).clamp(40, 150);
    state = state.copyWith(diastolic: next, vitalsEntered: true);
  }

  void setBloodField(int index, String value) {
    if (index < 0 || index >= state.bloodFields.length) return;
    final List<As4BloodField> fields = List<As4BloodField>.from(state.bloodFields);
    fields[index] = fields[index].copyWith(value: value);
    state = state.copyWith(bloodFields: fields);
  }

  void setTestDate(String value) => state = state.copyWith(testDate: value);

  void setLabClinic(String value) => state = state.copyWith(labClinic: value);

  void setUploadedFileName(String value) =>
      state = state.copyWith(uploadedFileName: value);

  void removeUploadedFile() =>
      state = state.copyWith(uploadedFileName: '');

  /// Restores labs and vitals intake state to clean initial values.
  void reset() => state = const As4LabsState();
}

final as4LabsProvider =
    NotifierProvider<As4LabsController, As4LabsState>(As4LabsController.new);
