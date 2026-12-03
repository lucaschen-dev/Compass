import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase/firebase_bootstrap.dart';

const _subjectLimit = 120;
const _messageLimit = 4000;

typedef SupportSender = Future<void> Function(String subject, String body);

Future<void> _submitSupport(String subject, String body) async {
  if (!FirebaseBootstrap.isReady) throw StateError('Firebase is unavailable.');
  final firestore = FirebaseFirestore.instance;
  final request = firestore.collection('supportRequests').doc();
  // Wait for a server commit so a failed offline send keeps the draft editable.
  await firestore.runTransaction<void>(
    (transaction) async => transaction.set(request, {
      'subject': subject,
      'body': body,
      'createdAt': FieldValue.serverTimestamp(),
    }),
    timeout: const Duration(seconds: 20),
    maxAttempts: 1,
  );
}

Future<void> showCompassSupport(
  BuildContext context, {
  SupportSender? onSend,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _SupportComposer(onSend: onSend ?? _submitSupport),
  );
  if (context.mounted && sent == true) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Support message sent.')));
  }
}

class _SupportComposer extends StatefulWidget {
  const _SupportComposer({required this.onSend});

  final SupportSender onSend;

  @override
  State<_SupportComposer> createState() => _SupportComposerState();
}

class _SupportComposerState extends State<_SupportComposer> {
  final _form = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || _form.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.onSend(_subject.text.trim(), _body.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not send your message. Try again.';
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_sending,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 80,
                        child: TextButton(
                          onPressed: _sending
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Support',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      SizedBox(
                        width: 80,
                        child: TextButton(
                          onPressed: _sending ? null : _send,
                          child: _sending
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    semanticsLabel: 'Sending support message',
                                  ),
                                )
                              : const Text('Send'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _subject,
                    readOnly: _sending,
                    maxLength: _subjectLimit,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Subject',
                      counterText: '',
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter a subject.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _body,
                    readOnly: _sending,
                    maxLength: _messageLimit,
                    minLines: 5,
                    maxLines: 8,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Message',
                      alignLabelWithHint: true,
                      counterText: '',
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter a message.'
                        : null,
                  ),
                  if (_error case final error?) ...[
                    const SizedBox(height: 12),
                    Text(
                      error,
                      style: TextStyle(color: theme.colorScheme.error),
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
