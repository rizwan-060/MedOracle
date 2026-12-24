import 'package:material_ui/material_ui.dart';

import '../network/api_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Formats an [ApiException] or unexpected error into a user-friendly message
/// covering 401, 403, 404, 422, 500, timeout, and offline errors.
String formatApiError(Object error) {
  if (error is ApiException) {
    switch (error.statusCode) {
      case 0:
        final lower = error.message.toLowerCase();
        if (lower.contains('timeout')) {
          return 'Request timed out. Please try again.';
        }
        return 'No internet connection or backend unreachable. Check your connection and retry.';
      case 401:
        return 'Your session has ended. Please sign in again.';
      case 403:
        return 'You do not have permission to perform this action.';
      case 404:
        return 'The requested record was not found.';
      case 422:
        return error.message.isNotEmpty
            ? 'Please check the highlighted input: ${error.message}'
            : 'Some input values are invalid. Please review and try again.';
      case 500:
      case 502:
      case 503:
      case 504:
        return 'The server encountered an error. Please try again later.';
      default:
        return error.message.isNotEmpty
            ? error.message
            : 'Request failed (error ${error.statusCode}).';
    }
  }
  return 'Something went wrong. Please try again.';
}

/// Shared clean card container following AGENTS.md (radius 12, subtle border).
class ModuleCard extends StatelessWidget {
  const ModuleCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: child,
    );
  }
}

/// Shared loading indicator view.
class ModuleLoadingView extends StatelessWidget {
  const ModuleLoadingView({super.key, this.message = 'Loading...'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(color: AppColors.primaryAccent),
            const SizedBox(height: 16),
            Text(
              message,
              style: AppTextStyles.helperText,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared signed-out / preview mode prompt.
class ModuleSignedOutView extends StatelessWidget {
  const ModuleSignedOutView({
    super.key,
    required this.onSignIn,
    this.message = 'Sign in to view and manage your health data.',
  });

  final VoidCallback onSignIn;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ModuleCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.lock_outline,
                size: 40,
                color: AppColors.headerText,
              ),
              const SizedBox(height: 16),
              Text(
                'Sign in required',
                style: AppTextStyles.cardHeadline,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: AppTextStyles.helperText,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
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
                  onPressed: onSignIn,
                  child: const Text('Sign In'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared empty state view.
class ModuleEmptyView extends StatelessWidget {
  const ModuleEmptyView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ModuleCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 40, color: AppColors.headerText),
              const SizedBox(height: 16),
              Text(
                title,
                style: AppTextStyles.cardHeadline,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: AppTextStyles.helperText,
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...<Widget>[
                const SizedBox(height: 24),
                SizedBox(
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
                    onPressed: onAction,
                    child: Text(actionLabel!),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared error state view with Retry button.
class ModuleErrorView extends StatelessWidget {
  const ModuleErrorView({
    super.key,
    required this.message,
    required this.onRetry,
    this.retryLabel = 'Retry',
  });

  final String message;
  final VoidCallback onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ModuleCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.error_outline,
                size: 40,
                color: AppColors.primaryAccent,
              ),
              const SizedBox(height: 16),
              Text(
                'Could not load data',
                style: AppTextStyles.cardHeadline,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: AppTextStyles.helperText,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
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
                  onPressed: onRetry,
                  child: Text(retryLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared single-container clean text field matching AGENTS.md.
InputDecoration moduleFieldDecoration({
  required String label,
  String? hint,
  String? suffixText,
  String? errorText,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    suffixText: suffixText,
    errorText: errorText,
    filled: true,
    fillColor: AppColors.cardSurface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.borderSubtle),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.borderSubtle),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.headerText, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.primaryAccent),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.primaryAccent, width: 1.5),
    ),
  );
}
