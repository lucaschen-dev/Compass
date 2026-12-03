import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'data/support_requests.dart';

class SupportInboxPage extends StatefulWidget {
  const SupportInboxPage({super.key, required this.watchMessages});

  final Stream<List<SupportMessage>> Function() watchMessages;

  @override
  State<SupportInboxPage> createState() => _SupportInboxPageState();
}

class _SupportInboxPageState extends State<SupportInboxPage> {
  late Stream<List<SupportMessage>> _messages = widget.watchMessages();

  void _openMessage(SupportMessage message) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) {
          final theme = Theme.of(context);
          final sentAt = message.createdAt?.toLocal();
          final localizations = MaterialLocalizations.of(context);
          return Scaffold(
            appBar: AppBar(title: const Text('Support message')),
            body: SafeArea(
              top: false,
              child: ContentColumn(
                maxWidth: 640,
                children: [
                  Text(message.subject, style: theme.textTheme.headlineSmall),
                  if (sentAt != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${localizations.formatShortDate(sentAt)} · '
                      '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(sentAt))}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  SelectableText(
                    message.body,
                    style: theme.textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Support inbox')),
    body: SafeArea(
      top: false,
      child: StreamBuilder<List<SupportMessage>>(
        stream: _messages,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load support messages.'),
                  TextButton(
                    onPressed: () => setState(() {
                      _messages = widget.watchMessages();
                    }),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            );
          }
          final messages = snapshot.data;
          if (messages == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (messages.isEmpty) {
            return const Center(child: Text('No support messages yet.'));
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                itemCount: messages.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final sentAt = message.createdAt?.toLocal();
                  return ListTile(
                    key: ValueKey(message.id),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      message.subject,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      message.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: sentAt == null
                        ? null
                        : Text(
                            MaterialLocalizations.of(context)
                                .formatShortDate(sentAt),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                    onTap: () => _openMessage(message),
                  );
                },
              ),
            ),
          );
        },
      ),
    ),
  );
}
