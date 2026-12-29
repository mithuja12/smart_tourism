// sign_in.dart
import 'package:flutter/material.dart';
import '../auth.dart';
import '../hill_scene.dart';
import '../layout.dart';
import '../theme.dart';

class SignInScreen extends StatefulWidget {
  /// Whether this is the first screen of the app, which offers guest access.
  final bool first;

  const SignInScreen({super.key, this.first = false});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isNew = false;
  bool _showPassword = false;
  bool _isBusy = false;

  /// Nothing can be sent while busy, or in a build without account settings.
  bool get _locked => _isBusy || !Auth.enabled;

  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    Auth.user.addListener(_onUser);
    Auth.linkNotice.addListener(_onLink);
    _notice = Auth.linkNotice.value;
  }

  @override
  void dispose() {
    Auth.user.removeListener(_onUser);
    Auth.linkNotice.removeListener(_onLink);
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Returns to where they were. The first screen is replaced by the app itself.
  void _onUser() {
    if (Auth.user.value != null && !widget.first && mounted) {
      Navigator.pop(context);
    }
  }

  void _onLink() {
    if (mounted) setState(() => _notice = Auth.linkNotice.value);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _isBusy = true;
      _error = _notice = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _submit() {
    if (_locked || !_form.currentState!.validate()) return;
    final email = _email.text.trim();
    _run(() async {
      if (!_isNew) return Auth.backend!.signIn(email, _password.text);
      final signedIn = await Auth.backend!.signUp(email, _password.text);
      if (!signedIn && mounted) {
        setState(() {
          _notice = 'Check $email for a link to confirm your account, '
              'then sign in here.';
          _isNew = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [ThemeToggleButton(), SizedBox(width: 8)]),
      body: !isWide(context)
          ? Column(
              children: [
                const SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: HillScene(),
                ),
                Expanded(child: _buildForm()),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(child: HillScene(lake: true)),
                Expanded(child: Center(child: _buildForm())),
              ],
            ),
    );
  }

  Widget _buildForm() {
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _isNew ? 'Create an account' : 'Kodaikanal, without the queues',
                      style: text.displaySmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sign in to save your trips and favourite places.',
                      style: text.bodyLarge,
                    ),
                    const SizedBox(height: 28),
                    if (!Auth.enabled) ...[
                      Panel(
                        borderColor: colors.moderate,
                        child: Text(
                          'Accounts are not connected in this version yet. '
                          'Everything else works without one.',
                          style: text.bodyMedium,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (Auth.backend?.hasGoogle ?? false) ...[
                      OutlinedButton(
                        onPressed: _isBusy
                            ? null
                            : () => _run(Auth.backend!.signInWithGoogle),
                        child: const Text('Continue with Google'),
                      ),
                      const SizedBox(height: 20),
                      Text('or use your email',
                          textAlign: TextAlign.center, style: text.bodySmall),
                      const SizedBox(height: 20),
                    ],
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: (value) =>
                          RegExp(r'^\S+@\S+\.\S+$').hasMatch(value!.trim())
                              ? null
                              : 'Enter your email address',
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
                      obscureText: !_showPassword,
                      autofillHints: [
                        _isNew ? AutofillHints.newPassword : AutofillHints.password,
                      ],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        helperText: _isNew ? 'At least 8 characters' : null,
                        suffixIcon: IconButton(
                          tooltip: _showPassword ? 'Hide password' : 'Show password',
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                          icon: Icon(_showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined),
                        ),
                      ),
                      validator: (value) => value!.isEmpty
                          ? 'Enter your password'
                          : _isNew && value.length < 8
                              ? 'Use at least 8 characters'
                              : null,
                    ),
                    for (final (message, color) in [
                      (_error, colors.busy),
                      (_notice, colors.quiet),
                    ])
                      if (message != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(message,
                                style: text.bodyMedium!.copyWith(color: color)),
                          ),
                        ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _locked ? null : _submit,
                      child: Text(_isBusy
                          ? 'Please wait...'
                          : _isNew
                              ? 'Create account'
                              : 'Sign in'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _isBusy
                          ? null
                          : () => setState(() {
                                _isNew = !_isNew;
                                _error = _notice = null;
                              }),
                      child: Text(_isNew
                          ? 'I already have an account'
                          : 'New here? Create an account'),
                    ),
                    if (widget.first) ...[
                      const SizedBox(height: 8),
                      const Divider(),
                      const SizedBox(height: 8),
                      const TextButton(
                        onPressed: Auth.continueAsGuest,
                        child: Text('Continue without an account'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
  }
}
