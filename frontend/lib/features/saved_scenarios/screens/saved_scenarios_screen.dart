import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/module_state_views.dart';
import '../models/saved_scenario_model.dart';
import '../providers/saved_scenarios_provider.dart';

/// List, inspect, and delete saved counterfactual lifestyle simulations.
class SavedScenariosScreen extends ConsumerStatefulWidget {
  const SavedScenariosScreen({super.key});

  @override
  ConsumerState<SavedScenariosScreen> createState() =>
      _SavedScenariosScreenState();
}

class _SavedScenariosScreenState extends ConsumerState<SavedScenariosScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(authControllerProvider).isAuthenticated) {
        ref.read(savedScenariosProvider.notifier).loadScenarios();
      }
    });
  }

  Future<void> _confirmDelete(SavedScenarioModel s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        title: const Text('Delete scenario?'),
        content: const Text(
          'This will permanently remove this saved lifestyle simulation.',
        ),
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
      await ref
          .read(savedScenariosProvider.notifier)
          .deleteScenario(s.scenarioId);
    }
  }

  void _openDetail(SavedScenarioModel s) {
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
                  '${s.diseaseDomain.toUpperCase()} scenario',
                  style: AppTextStyles.instrumentSerif(
                    fontSize: 24,
                    color: AppColors.headerText,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Status: ${s.status} • ${s.baselineDirection} → ${s.counterfactualDirection}',
                  style: AppTextStyles.helperText,
                ),
                const SizedBox(height: 16),
                if (s.horizonComparisons.isNotEmpty) ...<Widget>[
                  Text('Projected horizons', style: AppTextStyles.fieldLabel),
                  const SizedBox(height: 8),
                  ...s.horizonComparisons.map(
                    (h) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        '${h.horizonLabel}: baseline ${h.baselineRiskPercent?.toStringAsFixed(1) ?? '—'}% → simulated ${h.counterfactualRiskPercent?.toStringAsFixed(1) ?? '—'}% (Δ ${h.deltaRiskPercent?.toStringAsFixed(1) ?? '—'}%)',
                        style: AppTextStyles.helperText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (s.interventionsEvaluated.isNotEmpty) ...<Widget>[
                  Text('Interventions', style: AppTextStyles.fieldLabel),
                  const SizedBox(height: 6),
                  ...s.interventionsEvaluated.map(
                    (i) => Text(
                      '• ${i['intervention_type']} (${i['status']})',
                      style: AppTextStyles.helperText,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (s.disclaimer != null && s.disclaimer!.isNotEmpty) ...<Widget>[
                  Text(
                    s.disclaimer!,
                    style: AppTextStyles.helperText.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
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
    final state = ref.watch(savedScenariosProvider);

    return Scaffold(
      backgroundColor: AppColors.canvasBackground,
      appBar: AppBar(
        backgroundColor: AppColors.canvasBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.headerText,
        title: Text(
          'Saved Scenarios',
          style: AppTextStyles.instrumentSerif(
            fontSize: 28,
            color: AppColors.headerText,
          ),
        ),
        actions: <Widget>[
          if (auth.isAuthenticated)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: state.isLoading
                  ? null
                  : () => ref
                      .read(savedScenariosProvider.notifier)
                      .loadScenarios(),
            ),
        ],
      ),
      body: !auth.isAuthenticated
          ? ModuleSignedOutView(
              message: 'Sign in to view your saved lifestyle simulations.',
              onSignIn: () => context.go(RouteNames.login),
            )
          : state.isLoading && !state.loaded
              ? const ModuleLoadingView(message: 'Loading scenarios...')
              : state.error != null && !state.loaded
                  ? ModuleErrorView(
                      message: state.error!,
                      onRetry: () => ref
                          .read(savedScenariosProvider.notifier)
                          .loadScenarios(),
                    )
                  : state.scenarios.isEmpty
                      ? ModuleEmptyView(
                          title: 'No saved scenarios',
                          message:
                              'Run a lifestyle simulation to save and compare scenarios here.',
                          icon: Icons.tune_outlined,
                          actionLabel: 'Simulate Lifestyle',
                          onAction: () =>
                              context.push(RouteNames.resultsTrajectory),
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
                              child: ListView.separated(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 16,
                                ),
                                itemCount: state.scenarios.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder:
                                    (BuildContext context, int index) {
                                  final s = state.scenarios[index];
                                  final isDeleting =
                                      state.deletingId == s.scenarioId;
                                  return ModuleCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          '${s.diseaseDomain} • ${s.status}',
                                          style:
                                              AppTextStyles.dashboardCardTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${s.interventionsEvaluated.length} intervention(s) • ${s.horizonComparisons.length} horizon(s)',
                                          style: AppTextStyles.helperText,
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: <Widget>[
                                            TextButton(
                                              onPressed: () => _openDetail(s),
                                              child: const Text('Open'),
                                            ),
                                            TextButton(
                                              onPressed: isDeleting
                                                  ? null
                                                  : () => _confirmDelete(s),
                                              child: Text(
                                                isDeleting
                                                    ? 'Deleting...'
                                                    : 'Delete',
                                                style: const TextStyle(
                                                  color:
                                                      AppColors.primaryAccent,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
    );
  }
}
