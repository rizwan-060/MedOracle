import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/module_state_views.dart';
import '../data/reasoning_debate_api.dart';
import '../models/reasoning_debate_models.dart';

class ReasoningDebateState {
  const ReasoningDebateState({
    this.sessions = const <ReasoningSessionSummary>[],
    this.selectedSessionId,
    this.graph,
    this.consensus,
    this.transcript,
    this.exportedGraph,
    this.events = const <ReasoningDebateEvent>[],
    this.lastEventId = 0,
    this.isLoadingHistory = false,
    this.isLoadingDetails = false,
    this.isExporting = false,
    this.isStreaming = false,
    this.error,
    this.streamError,
    this.exportError,
  });

  final List<ReasoningSessionSummary> sessions;
  final String? selectedSessionId;
  final Map<String, dynamic>? graph;
  final Map<String, dynamic>? consensus;
  final Map<String, dynamic>? transcript;
  final Map<String, dynamic>? exportedGraph;
  final List<ReasoningDebateEvent> events;
  final int lastEventId;
  final bool isLoadingHistory;
  final bool isLoadingDetails;
  final bool isExporting;
  final bool isStreaming;
  final String? error;
  final String? streamError;
  final String? exportError;

  ReasoningDebateState copyWith({
    List<ReasoningSessionSummary>? sessions,
    String? selectedSessionId,
    bool clearSelectedSessionId = false,
    Map<String, dynamic>? graph,
    bool clearGraph = false,
    Map<String, dynamic>? consensus,
    bool clearConsensus = false,
    Map<String, dynamic>? transcript,
    bool clearTranscript = false,
    Map<String, dynamic>? exportedGraph,
    bool clearExportedGraph = false,
    List<ReasoningDebateEvent>? events,
    int? lastEventId,
    bool? isLoadingHistory,
    bool? isLoadingDetails,
    bool? isExporting,
    bool? isStreaming,
    String? error,
    bool clearError = false,
    String? streamError,
    bool clearStreamError = false,
    String? exportError,
    bool clearExportError = false,
  }) {
    return ReasoningDebateState(
      sessions: sessions ?? this.sessions,
      selectedSessionId: clearSelectedSessionId
          ? null
          : (selectedSessionId ?? this.selectedSessionId),
      graph: clearGraph ? null : (graph ?? this.graph),
      consensus: clearConsensus ? null : (consensus ?? this.consensus),
      transcript: clearTranscript ? null : (transcript ?? this.transcript),
      exportedGraph: clearExportedGraph
          ? null
          : (exportedGraph ?? this.exportedGraph),
      events: events ?? this.events,
      lastEventId: lastEventId ?? this.lastEventId,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      isLoadingDetails: isLoadingDetails ?? this.isLoadingDetails,
      isExporting: isExporting ?? this.isExporting,
      isStreaming: isStreaming ?? this.isStreaming,
      error: clearError ? null : (error ?? this.error),
      streamError: clearStreamError ? null : (streamError ?? this.streamError),
      exportError: clearExportError ? null : (exportError ?? this.exportError),
    );
  }
}

class ReasoningDebateNotifier extends Notifier<ReasoningDebateState> {
  StreamSubscription<ReasoningDebateEvent>? _streamSubscription;
  int _loadGeneration = 0;

  @override
  ReasoningDebateState build() {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      final loggedOut =
          previous?.isAuthenticated == true && !next.isAuthenticated;
      final switchedUser =
          previous?.user?.id != null &&
          next.user?.id != null &&
          previous!.user!.id != next.user!.id;
      if (loggedOut || switchedUser) {
        _loadGeneration++;
        unawaited(_cancelStream());
        state = const ReasoningDebateState();
      }
    });
    ref.onDispose(() => unawaited(_cancelStream()));
    return const ReasoningDebateState();
  }

  Future<void> loadHistory() async {
    if (!ref.read(authControllerProvider).isAuthenticated ||
        state.isLoadingHistory) {
      return;
    }
    state = state.copyWith(isLoadingHistory: true, clearError: true);
    final userId = ref.read(authControllerProvider).user?.id;
    try {
      final sessions = await ref.read(reasoningDebateApiProvider).getHistory();
      if (!ref.read(authControllerProvider).isAuthenticated ||
          ref.read(authControllerProvider).user?.id != userId) {
        return;
      }
      state = state.copyWith(sessions: sessions, isLoadingHistory: false);
    } catch (error) {
      if (!ref.read(authControllerProvider).isAuthenticated ||
          ref.read(authControllerProvider).user?.id != userId) {
        return;
      }
      state = state.copyWith(
        isLoadingHistory: false,
        error: formatApiError(error),
      );
    }
  }

  Future<void> selectSession(String sessionId) async {
    if (sessionId.isEmpty || state.isLoadingDetails) return;
    await _cancelStream();
    final generation = ++_loadGeneration;
    final userId = ref.read(authControllerProvider).user?.id;
    state = state.copyWith(
      selectedSessionId: sessionId,
      clearGraph: true,
      clearConsensus: true,
      clearTranscript: true,
      clearExportedGraph: true,
      events: const <ReasoningDebateEvent>[],
      lastEventId: 0,
      isLoadingDetails: true,
      isStreaming: false,
      clearError: true,
      clearStreamError: true,
    );
    try {
      final api = ref.read(reasoningDebateApiProvider);
      final results = await Future.wait<Object?>(<Future<Object?>>[
        api.getReasoningGraph(sessionId),
        _optional(api.getConsensus(sessionId)),
        _optional(api.getTranscript(sessionId)),
      ]);
      if (generation != _loadGeneration ||
          !ref.read(authControllerProvider).isAuthenticated ||
          ref.read(authControllerProvider).user?.id != userId) {
        return;
      }
      state = state.copyWith(
        graph: results[0] as Map<String, dynamic>,
        consensus: results[1] as Map<String, dynamic>?,
        transcript: results[2] as Map<String, dynamic>?,
        isLoadingDetails: false,
      );
    } catch (error) {
      if (generation != _loadGeneration ||
          !ref.read(authControllerProvider).isAuthenticated ||
          ref.read(authControllerProvider).user?.id != userId) {
        return;
      }
      state = state.copyWith(
        isLoadingDetails: false,
        error: formatApiError(error),
      );
    }
  }

  Future<Map<String, dynamic>?> _optional(
    Future<Map<String, dynamic>?> request,
  ) async {
    try {
      return await request;
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<void> startStream() async {
    final sessionId = state.selectedSessionId;
    if (sessionId == null ||
        state.isStreaming ||
        !ref.read(authControllerProvider).isAuthenticated) {
      return;
    }
    await _cancelStream();
    state = state.copyWith(isStreaming: true, clearStreamError: true);
    try {
      _streamSubscription = ref
          .read(reasoningDebateApiProvider)
          .streamEvents(sessionId, afterSequence: state.lastEventId)
          .listen(
            (event) {
              if (!ref.read(authControllerProvider).isAuthenticated ||
                  state.selectedSessionId != sessionId) {
                return;
              }
              final events = List<ReasoningDebateEvent>.from(state.events);
              if (event.sequenceNumber > 0 &&
                  events.every(
                    (item) => item.sequenceNumber != event.sequenceNumber,
                  )) {
                events.add(event);
                if (events.length > 100) events.removeAt(0);
              }
              state = state.copyWith(
                events: events,
                lastEventId: event.sequenceNumber > state.lastEventId
                    ? event.sequenceNumber
                    : state.lastEventId,
              );
            },
            onError: (Object error) {
              state = state.copyWith(
                isStreaming: false,
                streamError: formatApiError(error),
              );
              _streamSubscription = null;
            },
            onDone: () {
              state = state.copyWith(isStreaming: false);
              _streamSubscription = null;
            },
            cancelOnError: true,
          );
    } catch (error) {
      state = state.copyWith(
        isStreaming: false,
        streamError: formatApiError(error),
      );
    }
  }

  Future<void> stopStream() async {
    state = state.copyWith(isStreaming: false);
    await _cancelStream();
  }

  Future<void> cancelStream() async {
    state = state.copyWith(isStreaming: false);
    await _cancelStream();
  }

  Future<void> _cancelStream() async {
    final subscription = _streamSubscription;
    _streamSubscription = null;
    if (subscription != null) await subscription.cancel();
  }

  Future<void> exportGraph() async {
    final sessionId = state.selectedSessionId;
    if (sessionId == null || state.isExporting) return;
    state = state.copyWith(
      isExporting: true,
      clearExportError: true,
      clearExportedGraph: true,
    );
    final userId = ref.read(authControllerProvider).user?.id;
    try {
      final result = await ref
          .read(reasoningDebateApiProvider)
          .exportGraph(sessionId: sessionId, events: state.events);
      final graph = result['reasoning_graph'];
      if (graph is! Map<String, dynamic>) {
        throw const FormatException('Export response did not include a graph.');
      }
      if (!ref.read(authControllerProvider).isAuthenticated ||
          ref.read(authControllerProvider).user?.id != userId ||
          state.selectedSessionId != sessionId) {
        return;
      }
      state = state.copyWith(
        isExporting: false,
        exportedGraph: Map<String, dynamic>.from(graph),
      );
    } catch (error) {
      if (!ref.read(authControllerProvider).isAuthenticated ||
          ref.read(authControllerProvider).user?.id != userId ||
          state.selectedSessionId != sessionId) {
        return;
      }
      state = state.copyWith(
        isExporting: false,
        exportError: formatApiError(error),
      );
    }
  }
}

final reasoningDebateProvider =
    NotifierProvider<ReasoningDebateNotifier, ReasoningDebateState>(
      ReasoningDebateNotifier.new,
    );
