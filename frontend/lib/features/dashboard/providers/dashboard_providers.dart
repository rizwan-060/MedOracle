import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../assessment/providers/assessment_session_provider.dart';
import '../models/dashboard_models.dart';

/// The signed-in user (falls back to a neutral greeting when unauthenticated).
final dashboardUserProvider = Provider<DashboardUser>((Ref ref) {
  final authUser = ref.watch(authControllerProvider).user;
  if (authUser != null && authUser.fullName.trim().isNotEmpty) {
    final firstName = authUser.fullName.trim().split(RegExp(r'\s+')).first;
    return DashboardUser(firstName: firstName);
  }
  return const DashboardUser(firstName: 'there');
});

/// The latest risk result shown in the hero metric card, or null if none yet.
final latestRiskResultProvider = Provider<DashboardRiskResult?>((Ref ref) {
  final session = ref.watch(assessmentSessionProvider);
  final cardioScore = session.cardiovascularRiskPercent;
  if (cardioScore != null) {
    final rounded = cardioScore.round().clamp(0, 100);
    final urgency = rounded >= 20
        ? DashboardRiskUrgency.high
        : (rounded >= 10
            ? DashboardRiskUrgency.moderate
            : DashboardRiskUrgency.low);
    return DashboardRiskResult(
      score: rounded,
      condition: 'Cardiovascular Risk Assessment',
      urgency: urgency,
    );
  }
  return null;
});

/// Assessments the user ran recently, newest first.
final recentAssessmentsProvider = Provider<List<DashboardAssessment>>(
  (Ref ref) {
    final session = ref.watch(assessmentSessionProvider);
    if (session.history.isNotEmpty) {
      return session.history.map((item) {
        final createdStr = item['created_at'] as String?;
        final parsedDate =
            createdStr != null ? DateTime.tryParse(createdStr) : null;
        final statusStr = (item['status'] ?? 'completed').toString();
        final status = statusStr == 'completed'
            ? DashboardAssessmentStatus.completed
            : DashboardAssessmentStatus.inProgress;
        final title = (item['primary_condition'] as String?)?.isNotEmpty == true
            ? item['primary_condition'] as String
            : 'Multi-Model Risk Assessment';
        return DashboardAssessment(
          title: title,
          date: parsedDate ?? DateTime.now(),
          status: status,
        );
      }).toList();
    }
    if (session.hasLiveAssessment && session.lastSubmittedAt != null) {
      return <DashboardAssessment>[
        DashboardAssessment(
          title: 'Multi-Model Risk Assessment',
          date: session.lastSubmittedAt!,
          status: DashboardAssessmentStatus.completed,
        ),
      ];
    }
    return const <DashboardAssessment>[];
  },
);

/// Unread flag backing the notification bell badge.
///
/// Tapping the bell marks every notification as read.
class DashboardNotificationBadge extends Notifier<bool> {
  @override
  bool build() => true;

  /// Clears the unread badge.
  void markAllRead() => state = false;
}

/// Provider of the [DashboardNotificationBadge] notifier.
final dashboardNotificationBadgeProvider =
    NotifierProvider<DashboardNotificationBadge, bool>(
      DashboardNotificationBadge.new,
    );
