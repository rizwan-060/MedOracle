import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../assessment/providers/assessment_session_provider.dart';
import '../widgets/auth_hero_header.dart';
import '../widgets/auth_page_shell.dart';
import '../widgets/auth_pill_text_field.dart';
import '../../../core/widgets/pill_button.dart';

/// Sign Up screen matching `designs-refs/SignUp.dc.html`.
///
/// Required fields only: email, password and confirmation. Submitting
/// navigates to the dashboard, exactly like the previous unified auth screen.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _confirmPasswordFocus = FocusNode();

  bool _showPassword = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Required';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Required';
    }
    if (value.length < 8) {
      return 'Minimum 8 characters';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Required';
    }
    if (value != _passwordController.text) {
      return 'Passwords do not match';
    }
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final ok = await ref.read(authControllerProvider.notifier).register(
          email: _emailController.text,
          password: _passwordController.text,
        );
    if (!mounted) return;
    if (ok) {
      ref.read(assessmentSessionProvider.notifier).resetSessionAndIntake();
      final syncErr = ref.read(authControllerProvider).profileSyncError;
      if (syncErr != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Account created, but profile sync failed: $syncErr'),
            ),
          );
      }
      context.go(RouteNames.dashboard);
    } else {
      final err = ref.read(authControllerProvider).error ??
          'Sign up failed. Try again.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
    }
  }

  void _backToLogin() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPageShell(
      header: AuthHeroHeader(
        title: 'Sign Up',
        subtitle: 'Create your account',
        onBack: _backToLogin,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AuthPillTextField(
              controller: _emailController,
              focusNode: _emailFocus,
              hintText: 'name@example.com',
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const <String>[AutofillHints.email],
              validator: _required,
              onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
            const SizedBox(height: 20),
            AuthPillTextField(
              controller: _passwordController,
              focusNode: _passwordFocus,
              hintText: 'Create password',
              icon: Icons.lock_outline_rounded,
              obscureText: !_showPassword,
              onToggleVisibility: () {
                setState(() {
                  _showPassword = !_showPassword;
                });
              },
              autofillHints: const <String>[AutofillHints.newPassword],
              validator: _validatePassword,
              onFieldSubmitted: (_) => _confirmPasswordFocus.requestFocus(),
            ),
            const SizedBox(height: 20),
            AuthPillTextField(
              controller: _confirmPasswordController,
              focusNode: _confirmPasswordFocus,
              hintText: 'Confirm password',
              icon: Icons.lock_outline_rounded,
              obscureText: !_showPassword,
              onToggleVisibility: () {
                setState(() {
                  _showPassword = !_showPassword;
                });
              },
              textInputAction: TextInputAction.done,
              autofillHints: const <String>[AutofillHints.newPassword],
              validator: _validateConfirmPassword,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 24),
            Builder(
              builder: (context) {
                final isLoading = ref.watch(
                  authControllerProvider.select((s) => s.isLoading),
                );
                return PillButton(
                  label: isLoading ? 'Creating Account...' : 'Sign Up',
                  onPressed: isLoading ? null : _submit,
                );
              },
            ),
            const SizedBox(height: 32),
            Text.rich(
              TextSpan(
                style: AppText.lexend(
                  size: 12.5,
                  color: AppColors.authSlate80,
                  height: 20 / 12.5,
                ),
                children: <InlineSpan>[
                  const TextSpan(text: 'By signing up, you agree to our '),
                  TextSpan(
                    text: 'Terms',
                    style: AppText.lexend(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: AppColors.slate,
                      height: 20 / 12.5,
                    ),
                  ),
                  const TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Privacy Policy',
                    style: AppText.lexend(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: AppColors.slate,
                      height: 20 / 12.5,
                    ),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
