import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/module_state_views.dart';
import '../../intake/providers/as4_labs_vitals_provider.dart';
import '../models/health_records_models.dart';
import '../providers/health_records_provider.dart';

/// Lists, inspects, and deletes saved medical history, symptoms, and lab records.
class HealthRecordsScreen extends ConsumerStatefulWidget {
  const HealthRecordsScreen({super.key});

  @override
  ConsumerState<HealthRecordsScreen> createState() =>
      _HealthRecordsScreenState();
}

class _HealthRecordsScreenState extends ConsumerState<HealthRecordsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(authControllerProvider).isAuthenticated) {
        ref.read(healthRecordsProvider.notifier).loadAll();
      }
    });
  }

  Future<void> _confirmAndDelete({
    required String label,
    required Future<bool> Function() onDelete,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        title: Text('Delete $label?'),
        content: Text('This will permanently delete this $label record.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(color: AppColors.primaryAccent),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final ok = await onDelete();
      if (!mounted) return;
      if (ok) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('$label deleted.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    }
  }

  void _prefillIntakeFromLab(LabResultRecord lab) {
    final notifier = ref.read(as4LabsProvider.notifier);
    final b = lab.biomarkers;
    final hba1c = b['hba1c_percent'] ?? b['hba1c'];
    if (hba1c != null) notifier.setBloodField(0, hba1c.toString());
    final fbg = b['fasting_blood_glucose_mg_dl'] ?? b['glucose'];
    if (fbg != null) notifier.setBloodField(1, fbg.toString());
    final chol = b['total_cholesterol_mg_dl'] ?? b['cholesterol'];
    if (chol != null) notifier.setBloodField(2, chol.toString());
    final hdl = b['hdl_cholesterol_mg_dl'];
    if (hdl != null) notifier.setBloodField(3, hdl.toString());
    final ldl = b['ldl_cholesterol_mg_dl'];
    if (ldl != null) notifier.setBloodField(4, ldl.toString());
    context.push(RouteNames.step4Labs);
  }

  void _showDetailSheet(String title, List<MapEntry<String, String>> rows) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  title,
                  style: AppTextStyles.instrumentSerif(
                    fontSize: 24,
                    color: AppColors.headerText,
                  ),
                ),
                const SizedBox(height: 16),
                ...rows.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(r.key, style: AppTextStyles.fieldLabel),
                        const SizedBox(height: 2),
                        Text(r.value, style: AppTextStyles.helperText),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryAccent,
                      foregroundColor: AppColors.cardSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final state = ref.watch(healthRecordsProvider);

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
            'Health Records',
            style: AppTextStyles.instrumentSerif(
              fontSize: 28,
              color: AppColors.headerText,
            ),
          ),
          actions: <Widget>[
            if (auth.isAuthenticated)
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: state.isLoading
                    ? null
                    : () => ref.read(healthRecordsProvider.notifier).loadAll(),
              ),
          ],
          bottom: const TabBar(
            labelColor: AppColors.primaryAccent,
            unselectedLabelColor: AppColors.textMuted,
            indicatorColor: AppColors.primaryAccent,
            tabs: <Widget>[
              Tab(text: 'History'),
              Tab(text: 'Symptoms'),
              Tab(text: 'Labs'),
            ],
          ),
        ),
        body: !auth.isAuthenticated
            ? ModuleSignedOutView(
                message: 'Sign in to view your saved health records.',
                onSignIn: () => context.go(RouteNames.login),
              )
            : state.isLoading && !state.loaded
                ? const ModuleLoadingView(message: 'Loading health records...')
                : state.error != null && !state.loaded
                    ? ModuleErrorView(
                        message: state.error!,
                        onRetry: () =>
                            ref.read(healthRecordsProvider.notifier).loadAll(),
                      )
                    : Column(
                        children: <Widget>[
                          if (state.actionError != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 8,
                              ),
                              child: ModuleCard(
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  state.actionError!,
                                  style: AppTextStyles.helperText.copyWith(
                                    color: AppColors.primaryAccent,
                                  ),
                                ),
                              ),
                            ),
                          Expanded(
                            child: TabBarView(
                              children: <Widget>[
                                _buildHistoryTab(state.medicalHistory),
                                _buildSymptomsTab(state),
                                _buildLabsTab(state),
                              ],
                            ),
                          ),
                        ],
                      ),
      ),
    );
  }

  Widget _buildHistoryTab(MedicalHistoryRecord? history) {
    if (history == null || history.isEmpty) {
      return ModuleEmptyView(
        title: 'No medical history saved',
        message: 'Complete an intake to save your conditions, medications, and allergies.',
        icon: Icons.history_edu_outlined,
        actionLabel: 'Start Intake',
        onAction: () => context.push(RouteNames.step1Clinical),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      children: <Widget>[
        ModuleCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Latest medical history',
                style: AppTextStyles.instrumentSerif(
                  fontSize: 24,
                  color: AppColors.headerText,
                ),
              ),
              const SizedBox(height: 12),
              _kv('Chronic conditions',
                  history.chronicConditions.isEmpty ? 'None' : history.chronicConditions.join(', ')),
              _kv('Past surgeries',
                  history.pastSurgeries.isEmpty ? 'None' : history.pastSurgeries.join(', ')),
              _kv('Allergies',
                  history.allergies.isEmpty ? 'None' : history.allergies.join(', ')),
              _kv(
                'Medications',
                history.currentMedications.isEmpty
                    ? 'None'
                    : history.currentMedications
                        .map((m) => m['name']?.toString() ?? m.toString())
                        .join(', '),
              ),
              if (history.notes != null && history.notes!.trim().isNotEmpty)
                _kv('Notes', history.notes!),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.headerText,
                    side: const BorderSide(color: AppColors.borderSubtle),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => context.push(RouteNames.step1Clinical),
                  child: const Text('Update in Intake'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSymptomsTab(HealthRecordsState state) {
    if (state.symptoms.isEmpty) {
      return ModuleEmptyView(
        title: 'No symptom reports',
        message: 'Saved symptom reports will appear here.',
        icon: Icons.healing_outlined,
        actionLabel: 'Report Symptoms',
        onAction: () => context.push(RouteNames.step3Symptoms),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      itemCount: state.symptoms.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (BuildContext context, int index) {
        final item = state.symptoms[index];
        final isDeleting = state.deletingId == item.id;
        return ModuleCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                item.reportedText,
                style: AppTextStyles.dashboardCardTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                'Severity: ${item.severitySelfRating ?? '—'}/10 • Duration: ${item.durationDays ?? '—'} days',
                style: AppTextStyles.helperText,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => _showDetailSheet(
                      'Symptom report',
                      <MapEntry<String, String>>[
                        MapEntry('Report', item.reportedText),
                        MapEntry('Severity', '${item.severitySelfRating ?? '—'}/10'),
                        MapEntry('Duration', '${item.durationDays ?? '—'} days'),
                        MapEntry(
                          'Structured symptoms',
                          item.structuredSymptoms.isEmpty
                              ? 'None'
                              : item.structuredSymptoms.join(', '),
                        ),
                        MapEntry(
                          'Body locations',
                          item.bodyLocations.isEmpty
                              ? 'None'
                              : item.bodyLocations.join(', '),
                        ),
                        MapEntry(
                          'Triggers',
                          item.triggers.isEmpty ? 'None' : item.triggers.join(', '),
                        ),
                      ],
                    ),
                    child: const Text('Details'),
                  ),
                  TextButton(
                    onPressed: isDeleting
                        ? null
                        : () => _confirmAndDelete(
                              label: 'symptom report',
                              onDelete: () => ref
                                  .read(healthRecordsProvider.notifier)
                                  .deleteSymptom(item.id),
                            ),
                    child: Text(
                      isDeleting ? 'Deleting...' : 'Delete',
                      style: const TextStyle(color: AppColors.primaryAccent),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLabsTab(HealthRecordsState state) {
    if (state.labs.isEmpty) {
      return ModuleEmptyView(
        title: 'No lab results',
        message: 'Saved laboratory reports will appear here.',
        icon: Icons.science_outlined,
        actionLabel: 'Add Lab Results',
        onAction: () => context.push(RouteNames.step4Labs),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      itemCount: state.labs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (BuildContext context, int index) {
        final item = state.labs[index];
        final isDeleting = state.deletingId == item.id;
        return ModuleCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                item.labName?.isNotEmpty == true ? item.labName! : 'Lab Report',
                style: AppTextStyles.dashboardCardTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                'Date: ${item.testDate} • ${item.biomarkers.length} biomarker(s)',
                style: AppTextStyles.helperText,
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: <Widget>[
                  TextButton(
                    onPressed: () => _prefillIntakeFromLab(item),
                    child: const Text('Pre-fill intake'),
                  ),
                  TextButton(
                    onPressed: () => _showDetailSheet(
                      item.labName?.isNotEmpty == true ? item.labName! : 'Lab Report',
                      <MapEntry<String, String>>[
                        MapEntry('Date', item.testDate),
                        ...item.biomarkers.entries.map(
                          (e) => MapEntry(e.key, '${e.value}'),
                        ),
                        if (item.notes != null && item.notes!.isNotEmpty)
                          MapEntry('Notes', item.notes!),
                      ],
                    ),
                    child: const Text('Details'),
                  ),
                  TextButton(
                    onPressed: isDeleting
                        ? null
                        : () => _confirmAndDelete(
                              label: 'lab report',
                              onDelete: () => ref
                                  .read(healthRecordsProvider.notifier)
                                  .deleteLab(item.id),
                            ),
                    child: Text(
                      isDeleting ? 'Deleting...' : 'Delete',
                      style: const TextStyle(color: AppColors.primaryAccent),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: AppTextStyles.fieldLabel),
          const SizedBox(height: 2),
          Text(value, style: AppTextStyles.helperText),
        ],
      ),
    );
  }
}
