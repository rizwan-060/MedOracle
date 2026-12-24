import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/widgets/module_state_views.dart';
import '../data/developer_tools_api.dart';
import '../models/developer_tool_action.dart';

class DeveloperToolsState {
  const DeveloperToolsState({
    this.isRunning = false,
    this.hasResponse = false,
    this.response,
    this.error,
    this.lastAction,
  });

  final bool isRunning;
  final bool hasResponse;
  final dynamic response;
  final String? error;
  final DeveloperToolAction? lastAction;

  DeveloperToolsState copyWith({
    bool? isRunning,
    bool? hasResponse,
    dynamic response,
    bool clearResponse = false,
    String? error,
    bool clearError = false,
    DeveloperToolAction? lastAction,
  }) {
    return DeveloperToolsState(
      isRunning: isRunning ?? this.isRunning,
      hasResponse: hasResponse ?? this.hasResponse,
      response: clearResponse ? null : (response ?? this.response),
      error: clearError ? null : (error ?? this.error),
      lastAction: lastAction ?? this.lastAction,
    );
  }
}

class DeveloperToolsNotifier extends Notifier<DeveloperToolsState> {
  int _requestGeneration = 0;

  @override
  DeveloperToolsState build() {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      final loggedOut =
          previous?.isAuthenticated == true && !next.isAuthenticated;
      final switchedUser =
          previous?.user?.id != null &&
          next.user?.id != null &&
          previous!.user!.id != next.user!.id;
      if (loggedOut || switchedUser) {
        _requestGeneration++;
        state = const DeveloperToolsState();
      }
    });
    return const DeveloperToolsState();
  }

  Future<bool> execute(
    DeveloperToolAction action, {
    Map<String, dynamic>? body,
  }) async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated || state.isRunning) return false;
    final generation = ++_requestGeneration;
    final userId = auth.user?.id;
    state = state.copyWith(
      isRunning: true,
      clearError: true,
      clearResponse: true,
      hasResponse: false,
      lastAction: action,
    );
    try {
      final result = await ref
          .read(developerToolsApiProvider)
          .execute(action, body: body);
      if (!_isCurrentRequest(generation, userId)) return false;
      state = state.copyWith(
        isRunning: false,
        hasResponse: true,
        response: result,
      );
      return true;
    } catch (error) {
      if (!_isCurrentRequest(generation, userId)) return false;
      state = state.copyWith(isRunning: false, error: formatApiError(error));
      return false;
    }
  }

  bool _isCurrentRequest(int generation, String? userId) {
    final auth = ref.read(authControllerProvider);
    return generation == _requestGeneration &&
        auth.isAuthenticated &&
        auth.user?.id == userId;
  }
}

final developerToolsProvider =
    NotifierProvider<DeveloperToolsNotifier, DeveloperToolsState>(
      DeveloperToolsNotifier.new,
    );
