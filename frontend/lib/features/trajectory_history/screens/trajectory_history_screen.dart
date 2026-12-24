import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/disclaimer_text.dart';
import '../../../core/widgets/module_state_views.dart';
import '../models/trajectory_history_models.dart';
import '../providers/trajectory_history_provider.dart';

class TrajectoryHistoryScreen extends ConsumerStatefulWidget {
  const TrajectoryHistoryScreen({super.key});

  @override
  ConsumerState<TrajectoryHistoryScreen> createState() =>
      _TrajectoryHistoryScreenState();
}

class _TrajectoryHistoryScreenState
    extends ConsumerState<TrajectoryHistoryScreen> {
  final TextEditingController _riskController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  String _outcome = 'not_recorded';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(authControllerProvider).isAuthenticated) {
        ref.read(trajectoryHistoryProvider.notifier).loadHistory();
      }
    });
  }

  @override
  void dispose() {
    _riskController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final state = ref.watch(trajectoryHistoryProvider);

    return Scaffold(
      backgroundColor: AppColors.canvasBackground,
      appBar: AppBar(
        backgroundColor: AppColors.canvasBackground,
        foregroundColor: AppColors.headerText,
        title: Text(
          'Trajectory History',
          style: AppTextStyles.instrumentSerif(
            fontSize: 28,
            color: AppColors.headerText,
          ),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh history',
            onPressed: state.isLoading
                ? null
                : () => ref
                      .read(trajectoryHistoryProvider.notifier)
                      .loadHistory(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: !auth.isAuthenticated
            ? ModuleSignedOutView(
                onSignIn: () => context.go(RouteNames.login),
                message:
                    'Sign in to view and compare your saved risk forecasts.',
              )
            : _buildContent(state),
      ),
    );
  }

  Widget _buildContent(TrajectoryHistoryState state) {
    if (state.isLoading && state.forecasts.isEmpty) {
      return const ModuleLoadingView(message: 'Loading forecast history...');
    }
    if (state.error != null && state.forecasts.isEmpty) {
      return ModuleErrorView(
        message: state.error!,
        onRetry: () =>
            ref.read(trajectoryHistoryProvider.notifier).loadHistory(),
      );
    }
    if (state.forecasts.isEmpty) {
      return const ModuleEmptyView(
        title: 'No forecasts saved yet',
        message: 'A forecast will appear here after it is generated.',
        icon: Icons.trending_up_outlined,
      );
    }

    final notifier = ref.read(trajectoryHistoryProvider.notifier);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Saved forecasts', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 12),
          if (state.forecasts.length > 100)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Showing the latest 100 forecasts.',
                style: AppTextStyles.helperText,
              ),
            ),
          for (final forecast in state.forecasts.take(100)) ...<Widget>[
            _ForecastCard(
              forecast: forecast,
              isLoading:
                  state.isLoadingDetails &&
                  state.detailForecastId == forecast.forecastId,
              onOpen: () => notifier.loadForecastDetails(forecast.forecastId),
            ),
            const SizedBox(height: 12),
          ],
          if (state.isLoadingDetails)
            const ModuleLoadingView(message: 'Loading forecast details...')
          else if (state.detailsError != null) ...<Widget>[
            ModuleErrorView(
              message: state.detailsError!,
              onRetry: () {
                final forecastId = state.detailForecastId;
                if (forecastId != null) {
                  notifier.loadForecastDetails(forecastId);
                }
              },
            ),
          ] else if (state.forecastDetails != null) ...<Widget>[
            _ForecastDetailsCard(forecast: state.forecastDetails!),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 12),
          _ComparisonCard(
            state: state,
            onSelectA: notifier.selectForecastA,
            onSelectB: notifier.selectForecastB,
            onCompare: notifier.compareSelected,
          ),
          const SizedBox(height: 16),
          _ObservationCard(
            forecasts: state.forecasts,
            selectedForecastId: state.observationForecastId,
            riskController: _riskController,
            notesController: _notesController,
            outcome: _outcome,
            isSaving: state.isSavingObservation,
            error: state.observationError,
            observation: state.observation,
            onSelectForecast: notifier.selectObservationForecast,
            onSelectOutcome: (value) => setState(() => _outcome = value),
            onSave: () => _saveObservation(state),
          ),
          const SizedBox(height: 20),
          const DisclaimerText(),
        ],
      ),
    );
  }

  Future<void> _saveObservation(TrajectoryHistoryState state) async {
    final rawRisk = _riskController.text.trim();
    final parsedRisk = rawRisk.isEmpty ? null : double.tryParse(rawRisk);
    if (rawRisk.isNotEmpty && parsedRisk == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid numeric risk value.')),
      );
      return;
    }
    final outcome = switch (_outcome) {
      'event' => 1,
      'no_event' => 0,
      _ => null,
    };
    final saved = await ref
        .read(trajectoryHistoryProvider.notifier)
        .addObservation(
          observedRiskPercent: parsedRisk,
          actualOutcomeLabel: outcome,
          notes: _notesController.text,
        );
    if (!mounted) return;
    if (saved) {
      _riskController.clear();
      _notesController.clear();
      setState(() => _outcome = 'not_recorded');
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Observation recorded.')));
    }
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({
    required this.forecast,
    required this.isLoading,
    required this.onOpen,
  });

  final TrajectoryForecast forecast;
  final bool isLoading;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final currentRisk = forecast.currentRiskPercent;
    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            _forecastTitle(forecast),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.cardHeadline,
          ),
          const SizedBox(height: 8),
          Text(
            'Direction: ${forecast.direction}'
            '${currentRisk == null ? '' : '  •  Current risk ${currentRisk.toStringAsFixed(1)}%'}',
            style: AppTextStyles.resultsBody,
          ),
          if (forecast.generatedAt != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              forecast.generatedAt!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.helperText,
            ),
          ],
          if (forecast.horizons.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            for (final horizon in forecast.horizons.take(20))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${horizon.label}: ${horizon.projectedRiskPercent == null ? 'not available' : '${horizon.projectedRiskPercent!.toStringAsFixed(1)}%'}'
                  '${horizon.status == null ? '' : '  •  ${horizon.status}'}',
                  style: AppTextStyles.helperText,
                ),
              ),
          ],
          if (forecast.limitations.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              'Limitations: ${forecast.limitations.take(3).join(' ')}',
              style: AppTextStyles.helperText,
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: isLoading ? null : onOpen,
              child: Text(isLoading ? 'Loading...' : 'Open forecast details'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastDetailsCard extends StatelessWidget {
  const _ForecastDetailsCard({required this.forecast});

  final TrajectoryForecast forecast;

  @override
  Widget build(BuildContext context) {
    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Forecast details', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 8),
          Text(
            'Forecast ID: ${forecast.forecastId}',
            style: AppTextStyles.helperText,
          ),
          if (forecast.disclaimer != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(forecast.disclaimer!, style: AppTextStyles.helperText),
          ],
          if (forecast.limitations.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            for (final limitation in forecast.limitations.take(30))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $limitation', style: AppTextStyles.helperText),
              ),
          ],
        ],
      ),
    );
  }
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({
    required this.state,
    required this.onSelectA,
    required this.onSelectB,
    required this.onCompare,
  });

  final TrajectoryHistoryState state;
  final ValueChanged<String?> onSelectA;
  final ValueChanged<String?> onSelectB;
  final Future<bool> Function() onCompare;

  @override
  Widget build(BuildContext context) {
    final canCompare =
        state.forecasts.length >= 2 &&
        state.forecastAId != null &&
        state.forecastBId != null;
    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Compare two forecasts', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 12),
          _ForecastDropdown(
            label: 'Earlier forecast',
            forecasts: state.forecasts,
            value: state.forecastAId,
            onChanged: onSelectA,
          ),
          const SizedBox(height: 12),
          _ForecastDropdown(
            label: 'Later forecast',
            forecasts: state.forecasts,
            value: state.forecastBId,
            onChanged: onSelectB,
          ),
          const SizedBox(height: 12),
          if (state.comparisonError != null)
            Text(
              state.comparisonError!,
              style: AppTextStyles.helperText.copyWith(
                color: AppColors.primaryAccent,
              ),
            ),
          SizedBox(
            height: 56,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryAccent,
                foregroundColor: AppColors.cardSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: !canCompare || state.isComparing ? null : onCompare,
              child: state.isComparing
                  ? const CircularProgressIndicator(
                      color: AppColors.cardSurface,
                    )
                  : Text(
                      state.comparisonError == null
                          ? 'Compare forecasts'
                          : 'Retry comparison',
                    ),
            ),
          ),
          if (state.comparison != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(state.comparison!.summary, style: AppTextStyles.resultsBody),
            const SizedBox(height: 4),
            Text(
              'Direction: ${state.comparison!.directionShift}',
              style: AppTextStyles.helperText,
            ),
            for (final delta in state.comparison!.horizonDeltas.take(20))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${delta['horizon_days'] ?? '?'} days: '
                  '${delta['delta_risk_percent'] ?? 'not available'}% change',
                  style: AppTextStyles.helperText,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ObservationCard extends StatelessWidget {
  const _ObservationCard({
    required this.forecasts,
    required this.selectedForecastId,
    required this.riskController,
    required this.notesController,
    required this.outcome,
    required this.isSaving,
    required this.error,
    required this.observation,
    required this.onSelectForecast,
    required this.onSelectOutcome,
    required this.onSave,
  });

  final List<TrajectoryForecast> forecasts;
  final String? selectedForecastId;
  final TextEditingController riskController;
  final TextEditingController notesController;
  final String outcome;
  final bool isSaving;
  final String? error;
  final TrajectoryObservation? observation;
  final ValueChanged<String?> onSelectForecast;
  final ValueChanged<String> onSelectOutcome;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Add an observation', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 8),
          Text(
            'Record a later outcome to help evaluate this forecast.',
            style: AppTextStyles.helperText,
          ),
          const SizedBox(height: 12),
          _ForecastDropdown(
            label: 'Forecast',
            forecasts: forecasts,
            value: selectedForecastId,
            onChanged: onSelectForecast,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: riskController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(
                RegExp(r'^\d{0,3}(\.\d{0,2})?$'),
              ),
            ],
            decoration: moduleFieldDecoration(
              label: 'Observed risk',
              suffixText: '%',
              hint: 'Optional, 0 to 100',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: outcome,
            decoration: moduleFieldDecoration(label: 'Observed outcome'),
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem(
                value: 'not_recorded',
                child: Text('Not recorded'),
              ),
              DropdownMenuItem(value: 'no_event', child: Text('No event (0)')),
              DropdownMenuItem(value: 'event', child: Text('Event (1)')),
            ],
            onChanged: (value) {
              if (value != null) onSelectOutcome(value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: notesController,
            minLines: 2,
            maxLines: 4,
            maxLength: 2000,
            decoration: moduleFieldDecoration(
              label: 'Notes',
              hint: 'Optional context for this observation',
            ),
          ),
          if (error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              error!,
              style: AppTextStyles.helperText.copyWith(
                color: AppColors.primaryAccent,
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 56,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryAccent,
                foregroundColor: AppColors.cardSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isSaving ? null : onSave,
              child: isSaving
                  ? const CircularProgressIndicator(
                      color: AppColors.cardSurface,
                    )
                  : Text(error == null ? 'Save observation' : 'Retry save'),
            ),
          ),
          if (observation != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              'Observation recorded: ${observation!.observedAt}',
              style: AppTextStyles.helperText,
            ),
          ],
        ],
      ),
    );
  }
}

class _ForecastDropdown extends StatelessWidget {
  const _ForecastDropdown({
    required this.label,
    required this.forecasts,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final List<TrajectoryForecast> forecasts;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: forecasts.any((item) => item.forecastId == value)
          ? value
          : null,
      decoration: moduleFieldDecoration(label: label),
      items: forecasts
          .map(
            (forecast) => DropdownMenuItem<String>(
              value: forecast.forecastId,
              child: Text(
                _forecastTitle(forecast),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(growable: false),
      onChanged: onChanged,
    );
  }
}

String _forecastTitle(TrajectoryForecast forecast) {
  final time = forecast.generatedAt;
  if (time == null || time.isEmpty) return 'Forecast ${forecast.forecastId}';
  return '${forecast.direction} • $time';
}
