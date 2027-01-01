import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import 'pages.dart';
import 'songs.dart';
import 'voice.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.session, required this.onSongs});

  final Session session;
  final VoidCallback onSongs;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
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
    if (_busy || _username.text.trim().isEmpty || _password.text.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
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

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return TilePage(
      button: _create ? 'Create account' : 'Sign in',
      onPressed: _busy ? null : _submit,
      onSongs: widget.onSongs,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Meet your coach', style: heading(36, weight: FontWeight.w700)),
            const SizedBox(height: 12),
            const Text(
              'With an account the coach remembers your songs and builds levels for you.',
              style: TextStyle(fontSize: 17, height: 1.4, color: muted),
            ),
            const SizedBox(height: 22),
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
            if (error != null) _Problem(error),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy ? null : () => setState(() => _create = !_create),
              child: Text(_create ? 'I already have an account' : 'Create an account'),
            ),
          ],
        ),
      ),
    );
  }
}

class CoachPage extends StatefulWidget {
  const CoachPage({
    super.key,
    required this.session,
    required this.voice,
    required this.title,
    required this.score,
    required this.onPractice,
    required this.onAgain,
    required this.onSongs,
  });

  final Session session;
  final Voice voice;
  final String title;
  final Future<int> Function() score;
  final ValueChanged<TileSong> onPractice;
  final VoidCallback onAgain;
  final VoidCallback onSongs;

  @override
  State<CoachPage> createState() => _CoachPageState();
}

class _CoachPageState extends State<CoachPage> {
  final _question = TextEditingController();
  final _tips = <CoachTip>[];
  String? _asked;
  String? _error;
  TileSong? _practice;
  bool _busy = false;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void dispose() {
    if (_listening) widget.voice.cancel();
    _question.dispose();
    super.dispose();
  }

  Future<void> _ask([String question = '']) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _asked = question;
      _error = null;
    });
    try {
      final score = await widget.score();
      final tip = await widget.session.api.coach(score, question);
      if (!mounted) return;
      final practice = tip.practice;
      setState(() {
        _tips.add(tip);
        if (practice != null) _practice = TileSong.fromJson(practice);
        if (question.isNotEmpty) _question.clear();
      });
    } on ApiException catch (error) {
      if (error.status == 401) return widget.session.expire();
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _listen() async {
    if (_busy) return;
    if (_listening) return _hear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _error = null);
    try {
      await widget.voice.start(_hear);
      if (!mounted) return widget.voice.cancel();
      setState(() => _listening = true);
    } on Object {
      if (!mounted) return;
      setState(() => _error = 'The microphone did not start. Allow it, or type the question.');
    }
  }

  Future<void> _hear() async {
    if (!_listening || !mounted) return;
    setState(() {
      _listening = false;
      _busy = true;
      _asked = null;
    });
    var question = '';
    String? problem;
    try {
      question = await widget.session.api.listen(await widget.voice.finish());
      if (question.trim().isEmpty) problem = 'I heard no question. Try again, a bit louder.';
    } on ApiException catch (error) {
      if (error.status == 401) return widget.session.expire();
      problem = error.message;
    } on Object {
      problem = 'The sound could not be read. Type the question.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = problem;
    });
    if (problem != null) return;
    _question.text = question;
    await _ask(question.trim());
  }

  void _send() {
    final question = _question.text.trim();
    if (question.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _ask(question);
  }

  @override
  Widget build(BuildContext context) {
    final practice = _practice;
    final failed = _tips.isEmpty && !_busy;
    final error = _error;
    final asked = _asked;
    return TilePage(
      button: failed
          ? 'Try again'
          : practice == null
          ? 'Play again'
          : 'Play my practice level',
      onPressed: _busy
          ? null
          : failed
          ? _ask
          : practice == null
          ? widget.onAgain
          : () => widget.onPractice(practice),
      onSongs: widget.onSongs,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your coach', style: heading(34, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(widget.title, style: const TextStyle(fontSize: 17, color: muted)),
          const SizedBox(height: 20),
          for (final tip in _tips) ...[
            if (tip.question.isNotEmpty) _Asked(tip.question),
            _Bubble(child: Text(tip.text, style: const TextStyle(fontSize: 18, height: 1.45))),
          ],
          if (_busy) ...[
            if (asked != null && asked.isNotEmpty) _Asked(asked),
            _Bubble(
              child: Row(
                children: [
                  const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      _tips.isEmpty
                          ? 'Looking at every tile you played…'
                          : asked == null
                          ? 'Writing your question down…'
                          : 'Thinking…',
                      style: const TextStyle(fontSize: 17, color: muted),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (error != null) _Problem(error),
          if (_tips.isNotEmpty && _tips.first.byAgent) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _question,
              enabled: !_busy && !_listening,
              maxLength: 300,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                labelText: _listening ? 'Listening…' : 'Ask the coach in English',
                counterText: '',
                suffixIcon: IconButton(
                  onPressed: _busy ? null : _send,
                  tooltip: 'Send',
                  color: amber,
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
              ),
            ),
            if (widget.voice.available) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _listen,
                style: FilledButton.styleFrom(
                  backgroundColor: _listening ? coral : teal,
                  foregroundColor: ink,
                ),
                icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(_listening ? 'Stop and ask' : 'Ask with your voice'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
    child: child,
  );
}

class _Asked extends StatelessWidget {
  const _Asked(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(40, 4, 4, 12),
    child: Text(
      text,
      textAlign: TextAlign.end,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: teal),
    ),
  );
}

class _Problem extends StatelessWidget {
  const _Problem(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Text(text, style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.error)),
  );
}
