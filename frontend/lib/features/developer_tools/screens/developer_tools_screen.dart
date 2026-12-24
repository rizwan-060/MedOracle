import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/module_state_views.dart';
import '../models/developer_tool_action.dart';
import '../providers/developer_tools_provider.dart';

class DeveloperToolsScreen extends ConsumerStatefulWidget {
  const DeveloperToolsScreen({super.key});

  @override
  ConsumerState<DeveloperToolsScreen> createState() =>
      _DeveloperToolsScreenState();
}

class _DeveloperToolsScreenState extends ConsumerState<DeveloperToolsScreen> {
  final TextEditingController _requestController = TextEditingController(
    text: '{}',
  );
  DeveloperToolAction _selectedAction = DeveloperToolAction.actions.first;

  @override
  void dispose() {
    _requestController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final state = ref.watch(developerToolsProvider);
    if (!kDebugMode) {
      return const Scaffold(
        body: ModuleEmptyView(
          title: 'Developer tools unavailable',
          message: 'This screen is only included in debug builds.',
          icon: Icons.lock_outline,
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.canvasBackground,
      appBar: AppBar(
        backgroundColor: AppColors.canvasBackground,
        foregroundColor: AppColors.headerText,
        title: Text(
          'Developer Tools',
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
                message: 'Sign in to run protected developer diagnostics.',
              )
            : _buildContent(state),
      ),
    );
  }

  Widget _buildContent(DeveloperToolsState state) {
    final action = _selectedAction;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ModuleCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Use synthetic test inputs only.',
                  style: AppTextStyles.cardHeadline,
                ),
                const SizedBox(height: 8),
                Text(
                  'Do not enter patient identifiers or raw patient notes. Some backend test schemas provide sample defaults for omitted fields. Responses are shown here and are not written to app logs.',
                  style: AppTextStyles.helperText,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: action.id,
            decoration: moduleFieldDecoration(label: 'Diagnostic action'),
            items: DeveloperToolAction.actions
                .map(
                  (item) => DropdownMenuItem<String>(
                    value: item.id,
                    child: Text(
                      '${_categoryLabel(item.category)} · ${item.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(growable: false),
            onChanged: state.isRunning
                ? null
                : (id) {
                    if (id == null) return;
                    setState(() {
                      _selectedAction = DeveloperToolAction.actions.firstWhere(
                        (item) => item.id == id,
                      );
                      _requestController.text = _selectedAction.requiresBody
                          ? '{}'
                          : '';
                    });
                  },
          ),
          const SizedBox(height: 12),
          ModuleCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '${action.method} ${action.path}',
                  style: AppTextStyles.dashboardCardTitle,
                ),
                const SizedBox(height: 8),
                Text(action.description, style: AppTextStyles.helperText),
                if (action.requestHelp != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(action.requestHelp!, style: AppTextStyles.helperText),
                ],
                if (action.requiresBody) ...<Widget>[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _requestController,
                    minLines: 5,
                    maxLines: 12,
                    maxLength: 10000,
                    keyboardType: TextInputType.multiline,
                    decoration: moduleFieldDecoration(
                      label: 'JSON request body',
                      hint: 'Enter the request fields for this action',
                    ),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
                if (action.requiresConfirmation) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    'This action changes shared data and will ask for confirmation before sending.',
                    style: AppTextStyles.helperText.copyWith(
                      color: AppColors.alertMedium,
                    ),
                  ),
                ],
                if (state.error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    state.error!,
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
                    onPressed: state.isRunning ? null : _runAction,
                    child: state.isRunning
                        ? const CircularProgressIndicator(
                            color: AppColors.cardSurface,
                          )
                        : Text(
                            state.error == null
                                ? 'Run diagnostic'
                                : 'Retry diagnostic',
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (state.hasResponse) ...<Widget>[
            const SizedBox(height: 16),
            _ResponseCard(response: state.response),
          ],
        ],
      ),
    );
  }

  Future<void> _runAction() async {
    final action = _selectedAction;
    Map<String, dynamic>? body;
    if (action.requiresBody) {
      Object? decoded;
      try {
        decoded = jsonDecode(_requestController.text);
      } on FormatException {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid JSON object.')),
        );
        return;
      }
      if (decoded is! Map<String, dynamic> || decoded.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter a non-empty JSON object for this action.'),
          ),
        );
        return;
      }
      body = decoded;
      if (action.id == 'llm-test' &&
          (body['prompt'] is! String ||
              (body['prompt'] as String).trim().length < 3)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter a prompt of at least 3 characters.'),
          ),
        );
        return;
      }
    }

    if (needsWriteConfirmation(action, body ?? const <String, dynamic>{})) {
      final confirmed = await _confirmSharedWrite(action);
      if (!confirmed || !mounted) return;
    }
    await ref.read(developerToolsProvider.notifier).execute(action, body: body);
  }

  Future<bool> _confirmSharedWrite(DeveloperToolAction action) async {
    final isUnmappedExtraction = action.id == 'nlp-extract';
    final explanation = isUnmappedExtraction
        ? 'This request may add unmatched phrases to the shared active-learning buffer. Continue only with synthetic text.'
        : 'This request changes shared project data. Continue only with synthetic/test information.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Confirm ${action.title}'),
        content: Text(explanation),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirm and run'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }
}

class _ResponseCard extends StatelessWidget {
  const _ResponseCard({required this.response});

  final dynamic response;

  @override
  Widget build(BuildContext context) {
    final pretty = const JsonEncoder.withIndent('  ').convert(response);
    return ModuleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Response', style: AppTextStyles.cardHeadline),
          const SizedBox(height: 12),
          SelectableText(pretty, style: AppTextStyles.helperText),
        ],
      ),
    );
  }
}

String _categoryLabel(DeveloperToolCategory category) {
  return switch (category) {
    DeveloperToolCategory.predictions => 'Predictions',
    DeveloperToolCategory.nlp => 'NLP',
    DeveloperToolCategory.llm => 'LLM',
    DeveloperToolCategory.agents => 'Agents',
  };
}
