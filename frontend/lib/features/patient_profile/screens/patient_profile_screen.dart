import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/module_state_views.dart';
import '../models/patient_profile_model.dart';
import '../providers/patient_profile_provider.dart';

/// View and edit patient profile + menu for all frontend modules.
class PatientProfileScreen extends ConsumerStatefulWidget {
  const PatientProfileScreen({super.key});

  @override
  ConsumerState<PatientProfileScreen> createState() =>
      _PatientProfileScreenState();
}

class _PatientProfileScreenState extends ConsumerState<PatientProfileScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _dobController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();
  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _waistController = TextEditingController();
  final TextEditingController _sleepController = TextEditingController();

  String? _gender;
  String? _smokingStatus;
  String? _activityLevel;
  String? _bloodGroup;
  String? _stressLevel;
  bool? _dailyFruitVeg;

  bool _isDirty = false;
  bool _hydrated = false;

  static const List<String> _genders = <String>['male', 'female', 'other'];
  static const List<String> _smokingOptions = <String>[
    'never',
    'former',
    'current_smoker',
  ];
  static const List<String> _activityOptions = <String>[
    'sedentary',
    'low',
    'moderate',
    'high',
  ];
  static const List<String> _bloodGroups = <String>[
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];
  static const List<String> _stressOptions = <String>['low', 'moderate', 'high'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = ref.read(authControllerProvider);
      if (auth.isAuthenticated) {
        ref.read(patientProfileProvider.notifier).loadProfile();
      }
    });
  }

  @override
  void dispose() {
    _dobController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _waistController.dispose();
    _sleepController.dispose();
    super.dispose();
  }

  void _populateFromProfile(PatientProfile profile) {
    _dobController.text = profile.dateOfBirth ?? '';
    _heightController.text =
        profile.heightCm != null ? profile.heightCm!.toString() : '';
    _weightController.text =
        profile.weightKg != null ? profile.weightKg!.toString() : '';
    _waistController.text = profile.waistCircumferenceCm != null
        ? profile.waistCircumferenceCm!.toString()
        : '';
    _sleepController.text =
        profile.sleepHours != null ? profile.sleepHours!.toString() : '';
    _gender = _genders.contains(profile.gender) ? profile.gender : null;
    _smokingStatus = _smokingOptions.contains(profile.smokingStatus)
        ? profile.smokingStatus
        : null;
    _activityLevel = _activityOptions.contains(profile.activityLevel)
        ? profile.activityLevel
        : null;
    _bloodGroup = _bloodGroups.contains(profile.bloodGroup)
        ? profile.bloodGroup
        : null;
    _stressLevel = _stressOptions.contains(profile.stressLevel)
        ? profile.stressLevel
        : null;
    _dailyFruitVeg = profile.dailyFruitVegIntake;
    _hydrated = true;
    _isDirty = false;
  }

  void _markDirty() {
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
  }

  String? _validateDate(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return null;
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) {
      return 'Use YYYY-MM-DD format';
    }
    final parsed = DateTime.tryParse(v);
    if (parsed == null) return 'Enter a valid date';
    if (parsed.isAfter(DateTime.now())) {
      return 'Date of birth cannot be in the future';
    }
    return null;
  }

  String? _validateNumber(String? value, double min, double max, String unit) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return null;
    final parsed = double.tryParse(v);
    if (parsed == null) return 'Enter numbers only';
    if (parsed < min || parsed > max) {
      return 'Must be between $min and $max $unit';
    }
    return null;
  }

  Future<bool> _confirmDiscardIfDirty() async {
    if (!_isDirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        title: const Text('Unsaved changes'),
        content: const Text(
          'You have unsaved profile changes. Discard them and leave?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Discard',
              style: TextStyle(color: AppColors.primaryAccent),
            ),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _onSave() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final payload = <String, dynamic>{
      if (_dobController.text.trim().isNotEmpty)
        'date_of_birth': _dobController.text.trim(),
      if (_gender != null) 'gender': _gender,
      if (_heightController.text.trim().isNotEmpty)
        'height_cm': double.parse(_heightController.text.trim()),
      if (_weightController.text.trim().isNotEmpty)
        'weight_kg': double.parse(_weightController.text.trim()),
      if (_waistController.text.trim().isNotEmpty)
        'waist_circumference_cm': double.parse(_waistController.text.trim()),
      if (_smokingStatus != null) 'smoking_status': _smokingStatus,
      if (_activityLevel != null) 'activity_level': _activityLevel,
      if (_bloodGroup != null) 'blood_group': _bloodGroup,
      if (_sleepController.text.trim().isNotEmpty)
        'sleep_hours': double.parse(_sleepController.text.trim()),
      if (_dailyFruitVeg != null) 'daily_fruit_veg_intake': _dailyFruitVeg,
      if (_stressLevel != null) 'stress_level': _stressLevel,
    };

    final ok =
        await ref.read(patientProfileProvider.notifier).saveProfile(payload);
    if (!mounted) return;
    if (ok) {
      setState(() => _isDirty = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Profile saved.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final profileState = ref.watch(patientProfileProvider);

    ref.listen<PatientProfileState>(patientProfileProvider,
        (PatientProfileState? prev, PatientProfileState next) {
      if (next.profile != null &&
          (!_hydrated || prev?.profile?.updatedAt != next.profile?.updatedAt) &&
          !_isDirty) {
        setState(() => _populateFromProfile(next.profile!));
      }
    });

    if (!_hydrated && profileState.profile != null && !profileState.isLoading) {
      _populateFromProfile(profileState.profile!);
    }

    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: (bool didPop, Object? _) async {
        if (didPop) return;
        final allow = await _confirmDiscardIfDirty();
        if (allow && context.mounted) {
          context.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.canvasBackground,
        appBar: AppBar(
          backgroundColor: AppColors.canvasBackground,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: AppColors.headerText,
          title: Text(
            'Profile',
            style: AppTextStyles.instrumentSerif(
              fontSize: 28,
              color: AppColors.headerText,
            ),
          ),
          actions: <Widget>[
            if (auth.isAuthenticated)
              TextButton(
                onPressed: () {
                  ref.read(authControllerProvider.notifier).logout();
                  context.go(RouteNames.login);
                },
                child: const Text(
                  'Sign out',
                  style: TextStyle(color: AppColors.primaryAccent),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: !auth.isAuthenticated
              ? ModuleSignedOutView(
                  message: 'Sign in to view and edit your patient profile.',
                  onSignIn: () => context.go(RouteNames.login),
                )
              : profileState.isLoading && profileState.profile == null
                  ? const ModuleLoadingView(message: 'Loading your profile...')
                  : profileState.error != null && profileState.profile == null
                      ? ModuleErrorView(
                          message: profileState.error!,
                          onRetry: () => ref
                              .read(patientProfileProvider.notifier)
                              .loadProfile(),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 16,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              if (auth.user != null) ...<Widget>[
                                ModuleCard(
                                  child: Row(
                                    children: <Widget>[
                                      CircleAvatar(
                                        backgroundColor:
                                            AppColors.secondarySurface,
                                        foregroundColor: AppColors.headerText,
                                        child: Text(
                                          auth.user!.fullName.isNotEmpty
                                              ? auth.user!.fullName[0]
                                                  .toUpperCase()
                                              : '?',
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: <Widget>[
                                            Text(
                                              auth.user!.fullName.isNotEmpty
                                                  ? auth.user!.fullName
                                                  : 'Patient',
                                              style: AppTextStyles
                                                  .dashboardCardTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              auth.user!.email,
                                              style: AppTextStyles.helperText,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                              if (profileState.profile != null &&
                                  profileState.profile!.isEmpty) ...<Widget>[
                                const ModuleCard(
                                  child: Text(
                                    'Your profile is empty. Add your details below to personalize future assessments.',
                                    style: AppTextStyles.helperText,
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                              if (profileState.saveError != null) ...<Widget>[
                                ModuleCard(
                                  child: Text(
                                    profileState.saveError!,
                                    style: AppTextStyles.helperText.copyWith(
                                      color: AppColors.primaryAccent,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                              ModuleCard(
                                child: Form(
                                  key: _formKey,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      Text(
                                        'Biometrics & lifestyle',
                                        style: AppTextStyles.instrumentSerif(
                                          fontSize: 24,
                                          color: AppColors.headerText,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        controller: _dobController,
                                        decoration: moduleFieldDecoration(
                                          label: 'Date of birth',
                                          hint: 'YYYY-MM-DD',
                                        ),
                                        onChanged: (_) => _markDirty(),
                                        validator: _validateDate,
                                      ),
                                      const SizedBox(height: 16),
                                      DropdownButtonFormField<String>(
                                        initialValue: _gender,
                                        isExpanded: true,
                                        decoration: moduleFieldDecoration(
                                          label: 'Gender',
                                        ),
                                        items: _genders
                                            .map(
                                              (g) => DropdownMenuItem<String>(
                                                value: g,
                                                child: Text(g),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (val) {
                                          setState(() => _gender = val);
                                          _markDirty();
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        controller: _heightController,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(decimal: true),
                                        decoration: moduleFieldDecoration(
                                          label: 'Height',
                                          hint: '40 - 250',
                                          suffixText: 'cm',
                                        ),
                                        onChanged: (_) => _markDirty(),
                                        validator: (v) =>
                                            _validateNumber(v, 40, 250, 'cm'),
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        controller: _weightController,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(decimal: true),
                                        decoration: moduleFieldDecoration(
                                          label: 'Weight',
                                          hint: '2 - 350',
                                          suffixText: 'kg',
                                        ),
                                        onChanged: (_) => _markDirty(),
                                        validator: (v) =>
                                            _validateNumber(v, 2, 350, 'kg'),
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        controller: _waistController,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(decimal: true),
                                        decoration: moduleFieldDecoration(
                                          label: 'Waist circumference',
                                          hint: '30 - 200',
                                          suffixText: 'cm',
                                        ),
                                        onChanged: (_) => _markDirty(),
                                        validator: (v) =>
                                            _validateNumber(v, 30, 200, 'cm'),
                                      ),
                                      const SizedBox(height: 16),
                                      DropdownButtonFormField<String>(
                                        initialValue: _bloodGroup,
                                        isExpanded: true,
                                        decoration: moduleFieldDecoration(
                                          label: 'Blood group',
                                        ),
                                        items: _bloodGroups
                                            .map(
                                              (b) => DropdownMenuItem<String>(
                                                value: b,
                                                child: Text(b),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (val) {
                                          setState(() => _bloodGroup = val);
                                          _markDirty();
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      DropdownButtonFormField<String>(
                                        initialValue: _smokingStatus,
                                        isExpanded: true,
                                        decoration: moduleFieldDecoration(
                                          label: 'Smoking status',
                                        ),
                                        items: _smokingOptions
                                            .map(
                                              (s) => DropdownMenuItem<String>(
                                                value: s,
                                                child: Text(
                                                  s.replaceAll('_', ' '),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (val) {
                                          setState(() => _smokingStatus = val);
                                          _markDirty();
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      DropdownButtonFormField<String>(
                                        initialValue: _activityLevel,
                                        isExpanded: true,
                                        decoration: moduleFieldDecoration(
                                          label: 'Activity level',
                                        ),
                                        items: _activityOptions
                                            .map(
                                              (a) => DropdownMenuItem<String>(
                                                value: a,
                                                child: Text(a),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (val) {
                                          setState(() => _activityLevel = val);
                                          _markDirty();
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        controller: _sleepController,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(decimal: true),
                                        decoration: moduleFieldDecoration(
                                          label: 'Sleep hours',
                                          hint: '0 - 24',
                                          suffixText: 'hrs',
                                        ),
                                        onChanged: (_) => _markDirty(),
                                        validator: (v) =>
                                            _validateNumber(v, 0, 24, 'hrs'),
                                      ),
                                      const SizedBox(height: 16),
                                      DropdownButtonFormField<String>(
                                        initialValue: _stressLevel,
                                        isExpanded: true,
                                        decoration: moduleFieldDecoration(
                                          label: 'Stress level',
                                        ),
                                        items: _stressOptions
                                            .map(
                                              (s) => DropdownMenuItem<String>(
                                                value: s,
                                                child: Text(s),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (val) {
                                          setState(() => _stressLevel = val);
                                          _markDirty();
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      SwitchListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: const Text(
                                          'Daily fruit & vegetable intake',
                                        ),
                                        activeThumbColor: AppColors.primaryAccent,
                                        value: _dailyFruitVeg ?? false,
                                        onChanged: (bool val) {
                                          setState(() => _dailyFruitVeg = val);
                                          _markDirty();
                                        },
                                      ),
                                      const SizedBox(height: 24),
                                      SizedBox(
                                        height: 56,
                                        child: ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                AppColors.primaryAccent,
                                            foregroundColor:
                                                AppColors.cardSurface,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          onPressed: profileState.isSaving
                                              ? null
                                              : _onSave,
                                          child: profileState.isSaving
                                              ? const SizedBox(
                                                  height: 20,
                                                  width: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color:
                                                        AppColors.cardSurface,
                                                  ),
                                                )
                                              : const Text('Save Profile'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              _buildToolsMenu(context),
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
        ),
      ),
    );
  }

  Widget _buildToolsMenu(BuildContext context) {
    final items = <_MenuEntry>[
      const _MenuEntry(
        title: 'Health Records',
        subtitle: 'Medical history, symptoms & labs',
        icon: Icons.folder_outlined,
        route: RouteNames.healthRecords,
      ),
      const _MenuEntry(
        title: 'Saved Scenarios',
        subtitle: 'Past lifestyle simulations',
        icon: Icons.tune_outlined,
        route: RouteNames.savedScenarios,
      ),
      const _MenuEntry(
        title: 'Risk Calculators',
        subtitle: 'Heart, diabetes & kidney estimates',
        icon: Icons.calculate_outlined,
        route: RouteNames.riskCalculators,
      ),
      const _MenuEntry(
        title: 'Normalize Lab Text',
        subtitle: 'Standardize pasted lab biomarkers',
        icon: Icons.biotech_outlined,
        route: RouteNames.labNormalize,
      ),
      const _MenuEntry(
        title: 'Reasoning & Debate',
        subtitle: 'Graph, export, contradictions & live SSE',
        icon: Icons.account_tree_outlined,
        route: RouteNames.reasoningDebate,
      ),
      const _MenuEntry(
        title: 'Trajectory History',
        subtitle: 'Compare forecasts & add observations',
        icon: Icons.trending_up_outlined,
        route: RouteNames.trajectoryHistory,
      ),
      if (kDebugMode)
        const _MenuEntry(
          title: 'Developer Tools',
          subtitle: 'Debug only: predictions, NLP, LLM & agents',
          icon: Icons.bug_report_outlined,
          route: RouteNames.developerTools,
        ),
    ];

    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Health tools & records',
            style: AppTextStyles.instrumentSerif(
              fontSize: 24,
              color: AppColors.headerText,
            ),
          ),
          const SizedBox(height: 8),
          ...items.map(
            (item) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(item.icon, color: AppColors.headerText),
              title: Text(
                item.title,
                style: AppTextStyles.dashboardCardTitle,
              ),
              subtitle: Text(
                item.subtitle,
                style: AppTextStyles.helperText,
              ),
              trailing: const Icon(
                Icons.chevron_right,
                color: AppColors.textMuted,
              ),
              onTap: () => context.push(item.route),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuEntry {
  const _MenuEntry({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String route;
}
