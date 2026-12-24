import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/module_state_views.dart';
import '../models/risk_calculator_models.dart';
import '../providers/risk_calculators_provider.dart';

/// Heart, diabetes, and kidney clinical risk calculator forms with result cards.
class RiskCalculatorsScreen extends ConsumerStatefulWidget {
  const RiskCalculatorsScreen({super.key});

  @override
  ConsumerState<RiskCalculatorsScreen> createState() =>
      _RiskCalculatorsScreenState();
}

class _RiskCalculatorsScreenState extends ConsumerState<RiskCalculatorsScreen> {
  // Cardio controllers
  final _cvdKey = GlobalKey<FormState>();
  final _cvdAge = TextEditingController(text: '45');
  String _cvdGender = 'male';
  final _cvdTotalChol = TextEditingController(text: '200');
  final _cvdHdl = TextEditingController(text: '50');
  final _cvdSbp = TextEditingController(text: '125');
  bool _cvdHtnTreated = false;
  bool _cvdSmoker = false;
  bool _cvdDiabetes = false;

  // Diabetes controllers
  final _dmKey = GlobalKey<FormState>();
  final _dmAge = TextEditingController(text: '45');
  String _dmGender = 'male';
  final _dmHeight = TextEditingController(text: '170');
  final _dmWeight = TextEditingController(text: '75');
  final _dmWaist = TextEditingController(text: '88');
  bool _dmActivity = true;
  bool _dmVeg = true;
  bool _dmBpMeds = false;
  bool _dmHighGlucose = false;
  String _dmFamily = 'none';

  // Kidney controllers
  final _ckdKey = GlobalKey<FormState>();
  final _ckdAge = TextEditingController(text: '45');
  String _ckdGender = 'male';
  final _ckdCreat = TextEditingController(text: '0.9');

  @override
  void dispose() {
    _cvdAge.dispose();
    _cvdTotalChol.dispose();
    _cvdHdl.dispose();
    _cvdSbp.dispose();
    _dmAge.dispose();
    _dmHeight.dispose();
    _dmWeight.dispose();
    _dmWaist.dispose();
    _ckdAge.dispose();
    _ckdCreat.dispose();
    super.dispose();
  }

  String? _reqNum(String? v, double min, double max, String unit) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'Required';
    final n = double.tryParse(t);
    if (n == null) return 'Numbers only';
    if (n < min || n > max) return 'Must be $min - $max $unit';
    return null;
  }

  String? _optNum(String? v, double min, double max, String unit) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    final n = double.tryParse(t);
    if (n == null) return 'Numbers only';
    if (n < min || n > max) return 'Must be $min - $max $unit';
    return null;
  }

  Widget _resultCard(RiskCalculatorResult r) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: ModuleCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(r.model, style: AppTextStyles.fieldLabel),
            const SizedBox(height: 6),
            Text(
              r.headline,
              style: AppTextStyles.instrumentSerif(
                fontSize: 24,
                color: AppColors.headerText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Category: ${r.category.replaceAll('_', ' ')}',
              style: AppTextStyles.dashboardCardTitle.copyWith(
                color: AppColors.primaryAccent,
              ),
            ),
            for (final d in r.details) ...<Widget>[
              const SizedBox(height: 8),
              Text('${d.key}: ${d.value}', style: AppTextStyles.helperText),
            ],
            const SizedBox(height: 12),
            Text(
              'This is not a diagnosis. ${r.disclaimer}',
              style: AppTextStyles.helperText.copyWith(
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _genderDropdown(String value, ValueChanged<String> onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: moduleFieldDecoration(label: 'Biological sex'),
      items: const <DropdownMenuItem<String>>[
        DropdownMenuItem(value: 'male', child: Text('male')),
        DropdownMenuItem(value: 'female', child: Text('female')),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }

  Widget _submitButton(bool isBusy, VoidCallback onPressed, String label) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryAccent,
          foregroundColor: AppColors.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: isBusy ? null : onPressed,
        child: isBusy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.cardSurface,
                ),
              )
            : Text(label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final state = ref.watch(riskCalculatorsProvider);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.canvasBackground,
        appBar: AppBar(
          backgroundColor: AppColors.canvasBackground,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: AppColors.headerText,
          title: Text(
            'Risk Calculators',
            style: AppTextStyles.instrumentSerif(
              fontSize: 28,
              color: AppColors.headerText,
            ),
          ),
          bottom: const TabBar(
            labelColor: AppColors.primaryAccent,
            unselectedLabelColor: AppColors.textMuted,
            indicatorColor: AppColors.primaryAccent,
            tabs: <Widget>[
              Tab(text: 'Heart'),
              Tab(text: 'Diabetes'),
              Tab(text: 'Kidney'),
            ],
          ),
        ),
        body: !auth.isAuthenticated
            ? ModuleSignedOutView(
                message: 'Sign in to use clinical risk calculators.',
                onSignIn: () => context.go(RouteNames.login),
              )
            : TabBarView(
                children: <Widget>[
                  _buildCardioTab(state),
                  _buildDiabetesTab(state),
                  _buildKidneyTab(state),
                ],
              ),
      ),
    );
  }

  Widget _buildCardioTab(RiskCalculatorsState state) {
    final err = state.errors[RiskCalculatorType.cardiovascular];
    final res = state.results[RiskCalculatorType.cardiovascular];
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Form(
        key: _cvdKey,
        child: Column(
          children: <Widget>[
            ModuleCard(
              child: Column(
                children: <Widget>[
                  TextFormField(
                    controller: _cvdAge,
                    keyboardType: TextInputType.number,
                    decoration: moduleFieldDecoration(label: 'Age', suffixText: 'yrs'),
                    validator: (v) => _reqNum(v, 20, 100, 'yrs'),
                  ),
                  const SizedBox(height: 16),
                  _genderDropdown(_cvdGender, (v) => setState(() => _cvdGender = v)),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _cvdTotalChol,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: moduleFieldDecoration(label: 'Total cholesterol', suffixText: 'mg/dL'),
                    validator: (v) => _reqNum(v, 50, 600, 'mg/dL'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _cvdHdl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: moduleFieldDecoration(label: 'HDL cholesterol', suffixText: 'mg/dL'),
                    validator: (v) => _reqNum(v, 10, 150, 'mg/dL'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _cvdSbp,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: moduleFieldDecoration(label: 'Systolic BP', suffixText: 'mmHg'),
                    validator: (v) => _reqNum(v, 60, 260, 'mmHg'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Treated for hypertension'),
                    activeThumbColor: AppColors.primaryAccent,
                    value: _cvdHtnTreated,
                    onChanged: (v) => setState(() => _cvdHtnTreated = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Current smoker'),
                    activeThumbColor: AppColors.primaryAccent,
                    value: _cvdSmoker,
                    onChanged: (v) => setState(() => _cvdSmoker = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Has diabetes'),
                    activeThumbColor: AppColors.primaryAccent,
                    value: _cvdDiabetes,
                    onChanged: (v) => setState(() => _cvdDiabetes = v),
                  ),
                  const SizedBox(height: 16),
                  _submitButton(state.isSubmitting, () {
                    FocusScope.of(context).unfocus();
                    if (!_cvdKey.currentState!.validate()) return;
                    ref.read(riskCalculatorsProvider.notifier).submit(
                      RiskCalculatorType.cardiovascular,
                      <String, dynamic>{
                        'age': int.parse(_cvdAge.text.trim()),
                        'gender': _cvdGender,
                        'total_cholesterol_mg_dl': double.parse(_cvdTotalChol.text.trim()),
                        'hdl_cholesterol_mg_dl': double.parse(_cvdHdl.text.trim()),
                        'systolic_bp': double.parse(_cvdSbp.text.trim()),
                        'is_treated_for_hypertension': _cvdHtnTreated,
                        'is_smoker': _cvdSmoker,
                        'has_diabetes': _cvdDiabetes,
                      },
                    );
                  }, 'Calculate Heart Risk'),
                ],
              ),
            ),
            if (err != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ModuleCard(
                  child: Text(err, style: AppTextStyles.helperText.copyWith(color: AppColors.primaryAccent)),
                ),
              ),
            if (res != null) _resultCard(res),
          ],
        ),
      ),
    );
  }

  Widget _buildDiabetesTab(RiskCalculatorsState state) {
    final err = state.errors[RiskCalculatorType.diabetes];
    final res = state.results[RiskCalculatorType.diabetes];
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Form(
        key: _dmKey,
        child: Column(
          children: <Widget>[
            ModuleCard(
              child: Column(
                children: <Widget>[
                  TextFormField(
                    controller: _dmAge,
                    keyboardType: TextInputType.number,
                    decoration: moduleFieldDecoration(label: 'Age', suffixText: 'yrs'),
                    validator: (v) => _reqNum(v, 18, 110, 'yrs'),
                  ),
                  const SizedBox(height: 16),
                  _genderDropdown(_dmGender, (v) => setState(() => _dmGender = v)),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _dmHeight,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: moduleFieldDecoration(label: 'Height (optional)', suffixText: 'cm'),
                    validator: (v) => _optNum(v, 40, 250, 'cm'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _dmWeight,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: moduleFieldDecoration(label: 'Weight (optional)', suffixText: 'kg'),
                    validator: (v) => _optNum(v, 20, 350, 'kg'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _dmWaist,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: moduleFieldDecoration(label: 'Waist (optional)', suffixText: 'cm'),
                    validator: (v) => _optNum(v, 30, 200, 'cm'),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _dmFamily,
                    isExpanded: true,
                    decoration: moduleFieldDecoration(label: 'Family history of diabetes'),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem(value: 'none', child: Text('None')),
                      DropdownMenuItem(value: 'second_degree', child: Text('Second degree')),
                      DropdownMenuItem(value: 'first_degree', child: Text('First degree')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _dmFamily = v);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('30+ min daily physical activity'),
                    activeThumbColor: AppColors.primaryAccent,
                    value: _dmActivity,
                    onChanged: (v) => setState(() => _dmActivity = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Daily fruits / vegetables'),
                    activeThumbColor: AppColors.primaryAccent,
                    value: _dmVeg,
                    onChanged: (v) => setState(() => _dmVeg = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Takes blood pressure meds'),
                    activeThumbColor: AppColors.primaryAccent,
                    value: _dmBpMeds,
                    onChanged: (v) => setState(() => _dmBpMeds = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('History of high blood glucose'),
                    activeThumbColor: AppColors.primaryAccent,
                    value: _dmHighGlucose,
                    onChanged: (v) => setState(() => _dmHighGlucose = v),
                  ),
                  const SizedBox(height: 16),
                  _submitButton(state.isSubmitting, () {
                    FocusScope.of(context).unfocus();
                    if (!_dmKey.currentState!.validate()) return;
                    ref.read(riskCalculatorsProvider.notifier).submit(
                      RiskCalculatorType.diabetes,
                      <String, dynamic>{
                        'age': int.parse(_dmAge.text.trim()),
                        'gender': _dmGender,
                        if (_dmHeight.text.trim().isNotEmpty)
                          'height_cm': double.parse(_dmHeight.text.trim()),
                        if (_dmWeight.text.trim().isNotEmpty)
                          'weight_kg': double.parse(_dmWeight.text.trim()),
                        if (_dmWaist.text.trim().isNotEmpty)
                          'waist_circumference_cm': double.parse(_dmWaist.text.trim()),
                        'daily_physical_activity_30min': _dmActivity,
                        'daily_vegetable_fruit_intake': _dmVeg,
                        'takes_antihypertensive_meds': _dmBpMeds,
                        'history_of_high_blood_glucose': _dmHighGlucose,
                        'family_history_of_diabetes': _dmFamily,
                      },
                    );
                  }, 'Calculate Diabetes Risk'),
                ],
              ),
            ),
            if (err != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ModuleCard(
                  child: Text(err, style: AppTextStyles.helperText.copyWith(color: AppColors.primaryAccent)),
                ),
              ),
            if (res != null) _resultCard(res),
          ],
        ),
      ),
    );
  }

  Widget _buildKidneyTab(RiskCalculatorsState state) {
    final err = state.errors[RiskCalculatorType.kidney];
    final res = state.results[RiskCalculatorType.kidney];
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Form(
        key: _ckdKey,
        child: Column(
          children: <Widget>[
            ModuleCard(
              child: Column(
                children: <Widget>[
                  TextFormField(
                    controller: _ckdAge,
                    keyboardType: TextInputType.number,
                    decoration: moduleFieldDecoration(label: 'Age', suffixText: 'yrs'),
                    validator: (v) => _reqNum(v, 18, 120, 'yrs'),
                  ),
                  const SizedBox(height: 16),
                  _genderDropdown(_ckdGender, (v) => setState(() => _ckdGender = v)),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _ckdCreat,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: moduleFieldDecoration(label: 'Serum creatinine', suffixText: 'mg/dL'),
                    validator: (v) => _reqNum(v, 0.1, 25.0, 'mg/dL'),
                  ),
                  const SizedBox(height: 16),
                  _submitButton(state.isSubmitting, () {
                    FocusScope.of(context).unfocus();
                    if (!_ckdKey.currentState!.validate()) return;
                    ref.read(riskCalculatorsProvider.notifier).submit(
                      RiskCalculatorType.kidney,
                      <String, dynamic>{
                        'age': int.parse(_ckdAge.text.trim()),
                        'gender': _ckdGender,
                        'serum_creatinine_mg_dl': double.parse(_ckdCreat.text.trim()),
                      },
                    );
                  }, 'Calculate Kidney Function'),
                ],
              ),
            ),
            if (err != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ModuleCard(
                  child: Text(err, style: AppTextStyles.helperText.copyWith(color: AppColors.primaryAccent)),
                ),
              ),
            if (res != null) _resultCard(res),
          ],
        ),
      ),
    );
  }
}
