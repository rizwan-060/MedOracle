import 'dart:async';
import 'dart:convert';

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
import '../models/reasoning_debate_models.dart';
import '../providers/reasoning_debate_provider.dart';

class ReasoningDebateScreen extends ConsumerStatefulWidget {
  const ReasoningDebateScreen({super.key});

  @override
  ConsumerState<ReasoningDebateScreen> createState() =>
      _ReasoningDebateScreenState();
}

class _ReasoningDebateScreenState extends ConsumerState<ReasoningDebateScreen> {
  late final ReasoningDebateNotifier _notifier;

  @override
  void initState() {
    super.initState();
    _notifier = ref.read(reasoningDebateProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(authControllerProvider).isAuthenticated) {
        _notifier.loadHistory();
      }
    });
  }

  @override
  void dispose() {
    unawaited(_notifier.cancelStream());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final state = ref.watch(reasoningDebateProvider);

    return Scaffold(
      backgroundColor: AppColors.canvasBackground,
      appBar: AppBar(
        backgroundColor: AppColors.canvasBackground,
        foregroundColor: AppColors.headerText,
        title: Text(
          'Reasoning & Debate',
          style: AppTextStyles.instrumentSerif(
            fontSize: 28,
            color: AppColors.headerText,
          ),
        ),
      ),
      body: SafeArea(
        child: !auth.isAuthenticated
            ? ModuleSignedOutView(
                onSignIn: () => context.go(RouteNames.login),
                message:
                    'Sign in to view your reasoning graph and debate history.',
              )
            : _buildContent(context, state),
      ),
    );
  }

  Widget _buildContent(BuildContext context, ReasoningDebateState state) {
    if (state.isLoadingHistory) {
      return const ModuleLoadingView(message: 'Loading analysis sessions...');
    }
    if (state.error != null && state.sessions.isEmpty) {
      return ModuleErrorView(
        message: state.error!,
        onRetry: () => ref.read(reasoningDebateProvider.notifier).loadHistory(),
      );
    }
    if (state.sessions.isEmpty) {
      return const ModuleEmptyView(
        title: 'No analysis sessions yet',
        message: 'Complete an assessment before opening its reasoning graph.',
        icon: Icons.account_tree_outlined,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Choose an assessment to inspect its evidence graph, contradictions, and debate transcript.',
            style: AppTextStyles.helperText,
          ),
          const SizedBox(height: 16),
          for (final session in state.sessions)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SessionCard(
                session: session,
                selected: session.sessionId == state.selectedSessionId,
                onTap: () => ref
                    .read(reasoningDebateProvider.notifier)
                    .selectSession(session.sessionId),
              ),
            ),
          if (state.error != null) ...<Widget>[
            const SizedBox(height: 8),
            ModuleErrorView(
              message: state.error!,
              onRetry: () {
                final selected = state.selectedSessionId;
                if (selected != null) {
                  ref
                      .read(reasoningDebateProvider.notifier)
                      .selectSession(selected);
                }
              },
            ),
          ],
          if (state.isLoadingDetails)
            const ModuleLoadingView(message: 'Loading reasoning details...')
          else if (state.selectedSessionId != null && state.graph != null) ...[
            const SizedBox(height: 8),
            _GraphCard(graph: state.graph!),
            const SizedBox(height: 16),
            _ContradictionsCard(
              consensus: state.consensus,
              transcript: state.transcript,
            ),
            const SizedBox(height: 16),
            _LiveDebateCard(
              state: state,
              onStart: () =>
                  ref.read(reasoningDebateProvider.notifier).startStream(),
              onStop: () =>
                  ref.read(reasoningDebateProvider.notifier).stopStream(),
            ),
            const SizedBox(height: 16),
            _TranscriptCard(transcript: state.transcript),
            const SizedBox(height: 16),
            _ExportCard(
              state: state,
              onExport: () =>
                  ref.read(reasoningDebateProvider.notifier).exportGraph(),
            ),
            const SizedBox(height: 20),
            const DisclaimerText(),
          ],
        ],
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.session,
    required this.selected,
    required this.onTap,
  });

  final ReasoningSessionSummary session;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final createdAt = session.createdAt;
    return Material(
      color: AppColors.cardSurface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.headerText : AppColors.borderSubtle,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                session.primaryCondition ?? 'Assessment ${session.sessionId}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.cardHeadline,
              ),
              const SizedBox(height: 6),
              Text(
                'Status: ${session.status}${createdAt == null ? '' : '  •  $createdAt'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.helperText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GraphCard extends StatelessWidget {
  const _GraphCard({required this.graph});

  final Map<String, dynamic> graph;

  @override
  Widget build(BuildContext context) {
    final nodes = graph['nodes'] is List
        ? (graph['nodes'] as List).whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];
    final edges = graph['edges'] is List
        ? (graph['edges'] as List).whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];

    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Reasoning graph', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 8),
          Text(
            graph['narrative_summary']?.toString() ??
                '${nodes.length} nodes connected by ${edges.length} evidence relationships.',
            style: AppTextStyles.helperText,
          ),
          const SizedBox(height: 12),
          if (nodes.isEmpty)
            Text(
              'No graph nodes were returned.',
              style: AppTextStyles.helperText,
            )
          else
            for (final node in nodes.take(100))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _GraphNodeTile(node: node),
              ),
          if (edges.isNotEmpty) ...<Widget>[
            const Divider(color: AppColors.borderSubtle),
            Text('Connections', style: AppTextStyles.resultsBody),
            const SizedBox(height: 8),
            for (final edge in edges.take(100))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${edge['source'] ?? 'Unknown'} → ${edge['target'] ?? 'Unknown'}'
                  '${edge['relation_type'] == null ? '' : '  (${edge['relation_type']})'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.helperText,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _GraphNodeTile extends StatelessWidget {
  const _GraphNodeTile({required this.node});

  final Map<String, dynamic> node;

  @override
  Widget build(BuildContext context) {
    final confidence = node['confidence'];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.lightNeutralFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            (node['label'] ?? 'Evidence').toString(),
            style: AppTextStyles.resultsBody,
          ),
          const SizedBox(height: 4),
          Text(
            '${node['type'] ?? 'evidence'}'
            '${confidence is num ? '  •  ${confidence.toStringAsFixed(0)}% confidence' : ''}',
            style: AppTextStyles.helperText,
          ),
          if (node['summary'] is String &&
              (node['summary'] as String).trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(node['summary'] as String, style: AppTextStyles.helperText),
          ],
        ],
      ),
    );
  }
}

class _ContradictionsCard extends StatelessWidget {
  const _ContradictionsCard({
    required this.consensus,
    required this.transcript,
  });

  final Map<String, dynamic>? consensus;
  final Map<String, dynamic>? transcript;

  @override
  Widget build(BuildContext context) {
    final raw =
        transcript?['contradiction_records'] ??
        _nestedMap(consensus?['audit_transcript'])?['contradiction_records'];
    final contradictions = raw is List
        ? raw.whereType<Map<String, dynamic>>().toList(growable: false)
        : const <Map<String, dynamic>>[];

    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Contradictions', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 8),
          if (contradictions.isEmpty)
            Text(
              'No contradiction records are available for this session.',
              style: AppTextStyles.helperText,
            )
          else
            for (final record in contradictions.take(100))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _firstText(record, const <String>[
                        'description',
                        'summary',
                        'contradiction_type',
                        'issue',
                      ]) ??
                      'Contradiction details unavailable.',
                  style: AppTextStyles.resultsBody,
                ),
              ),
        ],
      ),
    );
  }
}

class _LiveDebateCard extends StatelessWidget {
  const _LiveDebateCard({
    required this.state,
    required this.onStart,
    required this.onStop,
  });

  final ReasoningDebateState state;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Live debate', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 8),
          Text(
            state.isStreaming
                ? 'Connected to the live event stream.'
                : 'Connect to receive replayed and live debate events.',
            style: AppTextStyles.helperText,
          ),
          if (state.streamError != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '${state.streamError} Reconnect to resume from the last event.',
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
              onPressed: state.isStreaming ? onStop : onStart,
              child: Text(
                state.isStreaming
                    ? 'Disconnect'
                    : state.streamError == null
                    ? 'Connect to live debate'
                    : 'Reconnect',
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (state.events.isEmpty)
            Text(
              'No debate events received yet.',
              style: AppTextStyles.helperText,
            )
          else
            for (final event in state.events.reversed.take(100))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '#${event.sequenceNumber}  ${event.eventType}'
                  '${event.agentRole == null ? '' : '  •  ${event.agentRole}'}'
                  '${_eventSummary(event.payload)}',
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.helperText,
                ),
              ),
        ],
      ),
    );
  }
}

class _TranscriptCard extends StatelessWidget {
  const _TranscriptCard({required this.transcript});

  final Map<String, dynamic>? transcript;

  @override
  Widget build(BuildContext context) {
    final transcript = this.transcript;
    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Debate transcript', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 8),
          if (transcript == null)
            Text(
              'No saved audit transcript is available for this session.',
              style: AppTextStyles.helperText,
            )
          else ...<Widget>[
            Text(
              _firstText(transcript, const <String>[
                    'final_resolution_rationale',
                    'overall_outcome',
                  ]) ??
                  'Transcript loaded.',
              style: AppTextStyles.resultsBody,
            ),
            const SizedBox(height: 8),
            Text(
              'Integrity: ${transcript['canonical_transcript_hash'] == null ? 'hash unavailable' : 'hash recorded'}'
              '  •  ${transcript['debate_rounds_executed'] ?? 0} round(s)',
              style: AppTextStyles.helperText,
            ),
            if (transcript['unresolved_issues'] is List) ...<Widget>[
              const SizedBox(height: 8),
              for (final issue
                  in (transcript['unresolved_issues'] as List).take(30))
                Text('• ${issue.toString()}', style: AppTextStyles.helperText),
            ],
          ],
        ],
      ),
    );
  }
}

class _ExportCard extends StatelessWidget {
  const _ExportCard({required this.state, required this.onExport});

  final ReasoningDebateState state;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final encoded = state.exportedGraph == null
        ? null
        : const JsonEncoder.withIndent('  ').convert(state.exportedGraph);
    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Export graph', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 8),
          Text(
            'Generate a sanitized graph export from this session’s saved analysis.',
            style: AppTextStyles.helperText,
          ),
          if (state.exportError != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              state.exportError!,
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
              onPressed: state.isExporting ? null : onExport,
              child: state.isExporting
                  ? const CircularProgressIndicator(
                      color: AppColors.cardSurface,
                    )
                  : const Text('Generate export'),
            ),
          ),
          if (encoded != null) ...<Widget>[
            const SizedBox(height: 12),
            SelectableText(encoded, style: AppTextStyles.helperText),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: encoded));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Graph JSON copied.')),
                  );
                }
              },
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copy graph JSON'),
            ),
          ],
        ],
      ),
    );
  }
}

Map<String, dynamic>? _nestedMap(dynamic value) {
  return value is Map<String, dynamic> ? value : null;
}

String? _firstText(Map<String, dynamic> value, List<String> keys) {
  for (final key in keys) {
    final entry = value[key];
    if (entry is String && entry.trim().isNotEmpty) return entry.trim();
  }
  return null;
}

String _eventSummary(Map<String, dynamic> payload) {
  final summary = _firstText(payload, const <String>[
    'summary',
    'description',
    'message',
    'outcome',
  ]);
  return summary == null ? '' : '  —  $summary';
}
