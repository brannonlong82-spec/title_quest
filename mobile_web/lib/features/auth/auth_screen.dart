import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class AuthScreen extends StatefulWidget {
  final TitleQuestApi api;
  final Future<void> Function(String token, JsonObj user, bool staySignedIn) onAuthenticated;

  const AuthScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _verifyPasswordCtrl = TextEditingController();
  final _fullNameCtrl = TextEditingController();
  final _kennelNameCtrl = TextEditingController();
  final _resetCodeCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();

  bool _isRegister = false;
  bool _staySignedIn = true;
  bool _obscurePassword = true;
  bool _obscureVerify = true;
  bool _submitting = false;
  String? _errorMsg;
  String? _infoMsg;

  // Password reset sub-state: 0 = normal auth, 1 = enter email for code, 2 = enter code + new password
  int _resetStep = 0;
  String? _devResetCodeHint;

  String _akcDivision = 'Division 4 (Midwest)';

  static const _divisions = [
    'Division 1 (Northeast)',
    'Division 2 (Mid-Atlantic)',
    'Division 3 (Southeast)',
    'Division 4 (Midwest)',
    'Division 5 (Great Lakes)',
    'Division 6 (Southwest)',
    'Division 7 (West / Pacific)',
  ];

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _verifyPasswordCtrl.dispose();
    _fullNameCtrl.dispose();
    _kennelNameCtrl.dispose();
    _resetCodeCtrl.dispose();
    _newPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitAuth() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _errorMsg = null;
      _infoMsg = null;
    });

    try {
      final res = _isRegister
          ? await widget.api.register(
              fullName: _fullNameCtrl.text.trim(),
              email: _emailCtrl.text.trim(),
              password: _passwordCtrl.text,
              kennelName: _kennelNameCtrl.text.trim(),
              akcDivision: _akcDivision,
            )
          : await widget.api.login(
              email: _emailCtrl.text.trim(),
              password: _passwordCtrl.text,
            );

      final token = (res['token'] ?? '').toString();
      final user = (res['user'] as JsonObj?) ?? <String, dynamic>{};
      if (token.isEmpty) {
        throw Exception('Authentication succeeded without a session token.');
      }
      await widget.onAuthenticated(token, user, _isRegister ? true : _staySignedIn);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _requestResetCode() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorMsg = 'Enter a valid account email address first.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorMsg = null;
      _infoMsg = null;
      _devResetCodeHint = null;
    });

    try {
      final res = await widget.api.requestPasswordReset(email: email);
      final devCode = res['dev_reset_code']?.toString();
      if (mounted) {
        setState(() {
          _resetStep = 2;
          _devResetCodeHint = (devCode != null && devCode.isNotEmpty) ? devCode : null;
          _infoMsg = 'If an account exists for $email, a 6-digit reset code has been sent.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmPasswordReset() async {
    final email = _emailCtrl.text.trim();
    final code = _resetCodeCtrl.text.trim();
    final newPass = _newPasswordCtrl.text;

    if (code.length < 4) {
      setState(() => _errorMsg = 'Enter the reset code from your email.');
      return;
    }
    if (newPass.length < 6) {
      setState(() => _errorMsg = 'New password must be at least 6 characters.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorMsg = null;
      _infoMsg = null;
    });

    try {
      await widget.api.resetPassword(
        email: email,
        code: code,
        newPassword: newPass,
      );
      if (mounted) {
        _passwordCtrl.text = newPass;
        setState(() {
          _resetStep = 0;
          _isRegister = false;
          _devResetCodeHint = null;
          _infoMsg = 'Password updated! Sign in with your new password.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _resetStep > 0 ? _buildResetView() : _buildAuthForm(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthForm() {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.emoji_events, size: 44, color: Color(0xFF1E3A8A)),
          const SizedBox(height: 8),
          const Text(
            'Title Quest',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          Text(
            _isRegister ? 'Create your handler & kennel account' : 'Sign in to track titles, points & trials',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Colors.blueGrey),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Sign In')),
              ButtonSegment(value: true, label: Text('Create Account')),
            ],
            selected: {_isRegister},
            onSelectionChanged: (s) {
              setState(() {
                _isRegister = s.first;
                _errorMsg = null;
                _infoMsg = null;
              });
            },
          ),
          const SizedBox(height: 16),
          if (_isRegister) ...[
            TextFormField(
              controller: _fullNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Full Name *',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              validator: (v) {
                if (!_isRegister) return null;
                return (v == null || v.trim().isEmpty) ? 'Full name is required' : null;
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _kennelNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Kennel / Team Name (Optional)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _akcDivision,
              decoration: const InputDecoration(
                labelText: 'AKC Conformation Division',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: _divisions.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _akcDivision = v);
              },
            ),
            const SizedBox(height: 10),
          ],
          TextFormField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email Address *',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            validator: (v) {
              final s = (v ?? '').trim();
              if (s.isEmpty || !s.contains('@')) return 'Enter a valid email address';
              return null;
            },
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _passwordCtrl,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: 'Password *',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: IconButton(
                icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (v) {
              if ((v ?? '').length < 6) return 'Password must be at least 6 characters';
              return null;
            },
          ),
          if (_isRegister) ...[
            const SizedBox(height: 10),
            TextFormField(
              controller: _verifyPasswordCtrl,
              obscureText: _obscureVerify,
              decoration: InputDecoration(
                labelText: 'Verify Password *',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: IconButton(
                  icon: Icon(_obscureVerify ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _obscureVerify = !_obscureVerify),
                ),
              ),
              validator: (v) {
                if (!_isRegister) return null;
                if (v != _passwordCtrl.text) return 'Passwords do not match';
                return null;
              },
            ),
          ] else ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _staySignedIn = !_staySignedIn),
                    child: Row(
                      children: [
                        Checkbox(
                          value: _staySignedIn,
                          onChanged: (v) => setState(() => _staySignedIn = v ?? true),
                          visualDensity: VisualDensity.compact,
                        ),
                        const Text('Stay signed in', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _resetStep = 1;
                      _errorMsg = null;
                      _infoMsg = null;
                    });
                  },
                  child: const Text('Forgot password?'),
                ),
              ],
            ),
          ],
          if (_infoMsg != null) ...[
            const SizedBox(height: 8),
            Text(_infoMsg!, style: const TextStyle(color: Colors.teal, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
          if (_errorMsg != null) ...[
            const SizedBox(height: 8),
            Text(_errorMsg!, style: TextStyle(color: Colors.red.shade700, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: _submitting ? null : _submitAuth,
              child: _submitting
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(_isRegister ? 'Create Account' : 'Sign In'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResetView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Reset Password', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
          _resetStep == 1
              ? 'Enter your account email to receive a 6-digit reset code.'
              : 'Enter the code sent to ${_emailCtrl.text.trim()} and choose a new password.',
          style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder(), isDense: true),
        ),
        if (_devResetCodeHint != null) ...[
          const SizedBox(height: 8),
          Text('Dev Reset Code: $_devResetCodeHint', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber)),
        ],
        if (_resetStep >= 2) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _resetCodeCtrl,
            decoration: const InputDecoration(labelText: '6-Digit Reset Code', border: OutlineInputBorder(), isDense: true),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _newPasswordCtrl,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New Password (min 6 chars)', border: OutlineInputBorder(), isDense: true),
          ),
        ],
        if (_infoMsg != null) ...[
          const SizedBox(height: 8),
          Text(_infoMsg!, style: const TextStyle(color: Colors.teal, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
        if (_errorMsg != null) ...[
          const SizedBox(height: 8),
          Text(_errorMsg!, style: TextStyle(color: Colors.red.shade700, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _submitting ? null : (_resetStep == 1 ? _requestResetCode : _confirmPasswordReset),
          child: Text(_resetStep == 1 ? 'Send Reset Code' : 'Update Password'),
        ),
        TextButton(
          onPressed: () => setState(() {
            _resetStep = 0;
            _errorMsg = null;
            _infoMsg = null;
          }),
          child: const Text('Back to Sign In'),
        ),
      ],
    );
  }
}