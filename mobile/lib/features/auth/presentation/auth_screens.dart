import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/brand_mark.dart';
import '../../../core/widgets/common.dart';
import '../application/auth_controller.dart';

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

String? validateEmail(String? v) {
  final value = v?.trim() ?? '';
  if (value.isEmpty) return 'Enter your email address.';
  if (!_emailPattern.hasMatch(value)) return 'Enter a valid email address.';
  return null;
}

String? validateNewPassword(String? v) {
  final value = v ?? '';
  if (value.length < 10) return 'Use at least 10 characters.';
  if (!RegExp('[A-Za-z]').hasMatch(value) || !RegExp(r'\d').hasMatch(value)) {
    return 'Use at least one letter and one number.';
  }
  return null;
}

/// Leaves the sign-in or register screen after success.
///
/// Pushed over another screen (the cart's checkout button, a heart): pop with `true` so the caller
/// carries on with what the customer was doing. Reached with `go` (onboarding, a redirected deep
/// link): the router's redirect normally moves on by itself; if not, go to [from].
void leaveAfterAuth(BuildContext context, String? from) {
  if (!context.mounted) return;
  final router = GoRouter.maybeOf(context);
  if (router == null) {
    unawaited(Navigator.maybePop(context, true));
  } else if (router.canPop()) {
    router.pop(true);
  } else {
    router.go(from != null && from.startsWith('/') ? from : '/discover');
  }
}

/// Shared layout for the sign-in and register forms.
class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/discover'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              padding: context.centered(
                const EdgeInsets.fromLTRB(
                  QbSpace.page,
                  0,
                  QbSpace.page,
                  QbSpace.xxxl,
                ),
              ),
              children: [
                const FadeSlideIn(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: QbLogoMark(size: 52),
                  ),
                ),
                const SizedBox(height: QbSpace.xl),
                Semantics(
                  header: true,
                  child: Text(title, style: text.headlineMedium),
                ),
                const SizedBox(height: QbSpace.sm),
                Text(
                  subtitle,
                  style: text.bodyLarge?.copyWith(color: QbColors.muted),
                ),
                const SizedBox(height: QbSpace.xxl),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormError extends StatelessWidget {
  const _FormError(this.message);

  final String? message;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: message == null
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: QbSpace.lg),
              padding: const EdgeInsets.all(QbSpace.md),
              decoration: BoxDecoration(
                color: QbColors.errorSoft,
                borderRadius: BorderRadius.circular(QbRadius.sm),
              ),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: QbColors.error,
                      size: 20,
                    ),
                    const SizedBox(width: QbSpace.sm),
                    Expanded(
                      child: Text(
                        message!,
                        style: const TextStyle(
                          color: QbColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.from});

  final String? from;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).signIn(_email.text.trim(), _password.text);
      if (mounted) leaveAfterAuth(context, widget.from);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final notice = auth is SignedOut ? auth.notice : null;
    return _AuthScaffold(
      title: 'Welcome back',
      subtitle: 'Sign in to check out, track orders and save favourites.',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              children: [
                _FormError(_error ?? notice),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  validator: validateEmail,
                ),
                const SizedBox(height: QbSpace.lg),
                TextFormField(
                  controller: _password,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  obscureText: _obscure,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  onFieldSubmitted: (_) => _submit(),
                  validator: (v) => (v ?? '').isEmpty ? 'Enter your password.' : null,
                ),
                const SizedBox(height: QbSpace.xxl),
                PrimaryButton(
                  label: 'Sign in',
                  busy: _busy,
                  onPressed: _submit,
                ),
                const SizedBox(height: QbSpace.md),
                TextButton(
                  onPressed: () => context.pushReplacement(
                    '/register${widget.from == null ? '' : '?from=${Uri.encodeComponent(widget.from!)}'}',
                  ),
                  child: const Text('New to QuickBite? Create an account'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.from});

  final String? from;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  Map<String, List<String>> _fieldErrors = const {};

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _fieldErrors = const {});
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).register(_name.text.trim(), _email.text.trim(), _password.text);
      if (mounted) leaveAfterAuth(context, widget.from);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _fieldErrors = e.fieldErrors;
        _error = e.fieldErrors.isEmpty ? e.message : null;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _server(String field) => _fieldErrors[field]?.first;

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: 'Create your account',
      subtitle: 'It takes a few seconds. We only ask for what an order needs.',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              children: [
                _FormError(_error),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your name.' : _server('name'),
                ),
                const SizedBox(height: QbSpace.lg),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  validator: (v) => validateEmail(v) ?? _server('email'),
                ),
                const SizedBox(height: QbSpace.lg),
                TextFormField(
                  controller: _password,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: 'At least 10 characters, with a letter and a number.',
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.newPassword],
                  onFieldSubmitted: (_) => _submit(),
                  validator: (v) => validateNewPassword(v) ?? _server('password'),
                ),
                const SizedBox(height: QbSpace.xxl),
                PrimaryButton(
                  label: 'Create account',
                  busy: _busy,
                  onPressed: _submit,
                ),
                const SizedBox(height: QbSpace.md),
                TextButton(
                  onPressed: () => context.pushReplacement(
                    '/sign-in${widget.from == null ? '' : '?from=${Uri.encodeComponent(widget.from!)}'}',
                  ),
                  child: const Text('Already have an account? Sign in'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
