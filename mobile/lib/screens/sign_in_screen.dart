import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/note_stream.dart';
import 'scan_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.session});

  final Session session;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _create = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.signIn(_username.text.trim(), _password.text, create: _create);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeServer() async {
    final link = await scanQr(context);
    if (link != null) await widget.session.connect(link);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            const SizedBox(height: 168, child: NoteStream()),
            Padding(padding: const EdgeInsets.fromLTRB(28, 32, 28, 0), child: _form(context)),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_create ? 'Create an account' : 'Sign in', style: heading(34)),
        const SizedBox(height: 8),
        Text(
          'on ${Uri.parse(widget.session.api.server ?? '').host}',
          style: const TextStyle(fontSize: 15, color: muted),
        ),
        const SizedBox(height: 28),
        TextField(
          controller: _username,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username],
          decoration: const InputDecoration(labelText: 'Username'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _password,
          obscureText: true,
          onSubmitted: (_) => _submit(),
          autofillHints: [_create ? AutofillHints.newPassword : AutofillHints.password],
          decoration: InputDecoration(
            labelText: 'Password',
            helperText: _create ? 'At least 6 characters' : null,
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_create ? 'Create account' : 'Sign in'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => setState(() => _create = !_create),
          child: Text(_create ? 'I already have an account' : 'Create an account'),
        ),
        TextButton(onPressed: _changeServer, child: const Text('Scan another computer')),
      ],
    );
  }
}
