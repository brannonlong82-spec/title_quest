import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class AuthScreen extends StatefulWidget {
  final TitleQuestApi api;
  final void Function(String token, Map<String, dynamic> user) onAuthenticated;

  const AuthScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  bool _loading = false;
  String? _error;

  final _nameCtrl = TextEditingController();
  final _kennelCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  String _selectedDivision = 'Division 4 (Midwest)';

  static const _divisions = [
    'Division 1 (New England)',
    'Division 2 (Mid-Atlantic)',
    'Division 3 (Southeast)',
    'Division 4 (Midwest)',
    'Division 5 (Southwest)',
    'Division 6 (Rocky Mountain)',
    'Division 7 (Pacific Northwest)',
  ];

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = _isRegister
          ? await widget.api.register(
              fullName: _nameCtrl.text,
              email: _emailCtrl.text,
              password: _passCtrl.text,
              kennelName: _kennelCtrl.text,
              akcDivision: _selectedDivision,
            )
          : await widget.api.login(
              email: _emailCtrl.text,
              password: _passCtrl.text,
            );

      final token = res['token'] as String;
      final user = res['user'] as Map<String, dynamic>;
      widget.onAuthenticated(token, user);
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.emoji_events, size: 48, color: Color(0xFF1E3A8A)),
                    const SizedBox(height: 12),
                    const Text(
                      'Title Quest',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isRegister
                          ? 'Create your cross-platform handler & kennel account'
                          : 'Sign in to sync your dogs across mobile & web',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.blueGrey, fontSize: 13),
                    ),
                    const SizedBox(height: 24),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Sign In')),
                        ButtonSegment(value: true, label: Text('Create Account')),
                      ],
                      selected: {_isRegister},
                      onSelectionChanged: (s) => setState(() {
                        _isRegister = s.first;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 20),
                    if (_isRegister) ...[
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Full Name (Handler / Owner)',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _kennelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Kennel Name (Optional)',
                          prefixIcon: Icon(Icons.house_siding),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedDivision,
                        decoration: const InputDecoration(
                          labelText: 'AKC Conformation Division',
                          prefixIcon: Icon(Icons.map_outlined),
                          border: OutlineInputBorder(),
                        ),
                        items: _divisions
                            .map((d) => DropdownMenuItem(value: d, child: Text(d, style: const TextStyle(fontSize: 13))))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedDivision = v);
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password (min 6 characters)',
                        prefixIcon: Icon(Icons.lock_outline),
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text(_error!, style: TextStyle(color: Colors.red.shade800, fontSize: 13)),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 50,
                      child: FilledButton(
                        onPressed: _loading ? null : _submit,
                        child: _loading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(_isRegister ? 'Create Account & Continue' : 'Sign In', style: const TextStyle(fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}