import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/routing/route_names.dart';
import '../../assessment/providers/assessment_session_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/widgets/pill_button.dart';
import '../widgets/auth_footer_prompt.dart';
import '../widgets/auth_hero_header.dart';
import '../widgets/auth_page_shell.dart';
import '../widgets/auth_pill_text_field.dart';
import '../widgets/auth_social_row.dart';

/// Login screen matching `designs-refs/Login.dc.html`.
///
/// Required fields only: email and password. Submitting navigates to the
/// dashboard, exactly like the previous unified auth screen.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  bool _showPassword = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Required';
    }
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final ok = await ref.read(authControllerProvider.notifier).login(
          email: _emailController.text,
          password: _passwordController.text,
        );
    if (!mounted) return;
    if (ok) {
      ref.read(assessmentSessionProvider.notifier).loadLatestAndHistory();
      context.go(RouteNames.dashboard);
    } else {
      final err =
          ref.read(authControllerProvider).error ?? 'Login failed. Try again.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
    }
  }

  void _comingSoon(String feature) {
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$feature is coming soon.')));
  }

  @override
  Widget build(BuildContext context) {
    return AuthPageShell(
      header: const AuthHeroHeader(title: 'Hello!', subtitle: 'Welcome back'),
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
              autofillHints: const <String>[
                AutofillHints.username,
                AutofillHints.email,
              ],
              validator: _required,
              onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
            const SizedBox(height: 20),
            AuthPillTextField(
              controller: _passwordController,
              focusNode: _passwordFocus,
              hintText: 'Enter password',
              icon: Icons.lock_outline_rounded,
              obscureText: !_showPassword,
              onToggleVisibility: () {
                setState(() {
                  _showPassword = !_showPassword;
                });
              },
              textInputAction: TextInputAction.done,
              autofillHints: const <String>[AutofillHints.password],
              validator: _required,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _comingSoon('Password reset'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.headerText,
                  minimumSize: const Size(0, 36),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Forgot Password?',
                  style: AppText.lexend(
                    size: 13.5,
                    weight: FontWeight.w500,
                    color: AppColors.slate,
                    height: 18 / 13.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Builder(
              builder: (context) {
                final isLoading = ref.watch(
                  authControllerProvider.select((s) => s.isLoading),
                );
                return PillButton(
                  label: isLoading ? 'Logging In...' : 'Log In',
                  onPressed: isLoading ? null : _submit,
                );
              },
            ),
            const SizedBox(height: 32),
            AuthSocialRow(
              onGoogle: () => _comingSoon('Google sign-in'),
              onApple: () => _comingSoon('Apple sign-in'),
            ),
            const SizedBox(height: 32),
            AuthFooterPrompt(
              prompt: 'New to MedOracle? ',
              actionLabel: 'Sign Up',
              onAction: () => context.push(RouteNames.signup),
            ),
          ],
        ),
      ),
    );
  }
}
