import 'package:file_selector/file_selector.dart' show getSaveLocation;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'app_ui.dart';
import 'data/school_registry.dart';

class SchoolApplicationsPage extends StatefulWidget {
  const SchoolApplicationsPage({
    super.key,
    required this.repository,
    this.onSwitchAccount,
  });

  final SchoolRegistrationRepository repository;
  final Future<bool> Function()? onSwitchAccount;

  @override
  State<SchoolApplicationsPage> createState() => _SchoolApplicationsPageState();
}

class _SchoolApplicationsPageState extends State<SchoolApplicationsPage> {
  late Future<List<SchoolApplication>> _applications = _load();
  bool _switching = false;

  Future<List<SchoolApplication>> _load() async {
    if (!await widget.repository.canReviewApplications()) {
      throw const SchoolRegistrationException(
        'Applications are available to Compass administrators.',
      );
    }
    return widget.repository.listApplications();
  }

  void _refresh() {
    setState(() {
      _applications = _load();
    });
  }

  Future<void> _switchAccount() async {
    if (_switching) return;
    setState(() => _switching = true);
    try {
      if (await widget.onSwitchAccount!() && mounted) _refresh();
    } catch (_) {
      if (mounted) showAppError(context, 'Could not switch accounts.');
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _open(SchoolApplication application) async {
    final reviewed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _SchoolApplicationReview(
          application: application,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted && reviewed == true) _refresh();
  }

  Widget _list(
    List<SchoolApplication> applications,
    SchoolApplicationStatus status,
  ) {
    final matching = applications.where(
      (application) => application.status == status,
    );
    final label = _statusLabel(status).toLowerCase();
    return ContentColumn(
      maxWidth: 760,
      children: [
        if (matching.isEmpty) Text('No $label applications.'),
        for (final application in matching) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: _ApplicationLogo(application.draft.logoBytes),
            title: Text(application.draft.schoolName),
            subtitle: Text('@${application.draft.emailDomain}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(application),
          ),
          const Divider(height: 16),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: SchoolApplicationStatus.values.length,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Applications'),
        actions: [
          IconButton(
            tooltip: 'Refresh applications',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          tabs: [
            for (final status in SchoolApplicationStatus.values)
              Tab(text: _statusLabel(status)),
          ],
        ),
      ),
      body: FutureBuilder<List<SchoolApplication>>(
        future: _applications,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return ContentColumn(
              children: [
                Text(
                  error is SchoolRegistrationException
                      ? error.message
                      : 'Could not load the applications.',
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: _refresh,
                    child: const Text('Try again'),
                  ),
                ),
                if (widget.onSwitchAccount != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: _switching ? null : _switchAccount,
                      child: const Text('Sign in with a different account'),
                    ),
                  ),
              ],
            );
          }
          return TabBarView(
            children: [
              for (final status in SchoolApplicationStatus.values)
                _list(snapshot.data ?? const [], status),
            ],
          );
        },
      ),
    ),
  );
}

String _statusLabel(SchoolApplicationStatus status) => switch (status) {
  SchoolApplicationStatus.pending => 'Pending',
  SchoolApplicationStatus.approved => 'Approved',
  SchoolApplicationStatus.rejected => 'Declined',
};

class _SchoolApplicationReview extends StatefulWidget {
  const _SchoolApplicationReview({
    required this.application,
    required this.repository,
  });

  final SchoolApplication application;
  final SchoolRegistrationRepository repository;

  @override
  State<_SchoolApplicationReview> createState() =>
      _SchoolApplicationReviewState();
}

class _SchoolApplicationReviewState extends State<_SchoolApplicationReview> {
  late final _adminEmails = List.generate(
    3,
    (index) => TextEditingController(
      text: index == 0 ? widget.application.draft.contactEmail : '',
    ),
  );
  final _formKey = GlobalKey<FormState>();
  static final _emailPattern = RegExp(r'^[^\s@<>]+@[a-z0-9.-]+$');
  bool _saving = false;
  bool _exporting = false;
  String? _approvalError;

  @override
  void dispose() {
    for (final controller in _adminEmails) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validateEmail(String? value, {required bool first}) {
    final email = value?.trim().toLowerCase() ?? '';
    if (email.isEmpty) {
      return first ? 'Enter a school administrator email.' : null;
    }
    final domain = widget.application.draft.emailDomain;
    return _emailPattern.hasMatch(email) && email.split('@').last == domain
        ? null
        : 'Use a verified address at @$domain.';
  }

  Future<void> _approve() async {
    if (_saving || _formKey.currentState?.validate() != true) return;
    final adminEmails = [
      for (final email in _adminEmails.map(
        (item) => item.text.trim().toLowerCase(),
      ))
        if (email.isNotEmpty) email,
    ];
    if (adminEmails.toSet().length != adminEmails.length) {
      setState(
        () => _approvalError =
            'Each school administrator must have a different email.',
      );
      return;
    }
    await _review(
      () => widget.repository.approveApplication(
        widget.application,
        adminEmails: adminEmails,
      ),
    );
  }

  Future<void> _decline() async {
    final confirmed = await confirmAction(
      context,
      title: 'Decline this application?',
      action: 'Decline',
    );
    if (!mounted || !confirmed) return;
    await _review(
      () => widget.repository.rejectApplication(widget.application),
    );
  }

  Future<void> _review(Future<void> Function() decision) async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _approvalError = null;
    });
    try {
      await decision();
      if (mounted) Navigator.of(context).pop(true);
    } on SchoolRegistrationException catch (error) {
      if (mounted) showAppError(context, error.message);
    } catch (_) {
      if (mounted) {
        showAppError(
          context,
          'Could not save your decision. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _downloadCatalogue(BuildContext buttonContext) async {
    if (_exporting) return;
    final renderObject = buttonContext.findRenderObject();
    final anchor = renderObject is RenderBox
        ? renderObject.localToGlobal(Offset.zero) & renderObject.size
        : null;
    setState(() => _exporting = true);
    try {
      final files = await widget.repository.loadAttachments(widget.application);
      final bytes = files.catalogueBytes;
      if (bytes == null) {
        throw const SchoolRegistrationException(
          'A course catalogue was not included.',
        );
      }
      if (!mounted) return;
      await _exportCatalogue(bytes, files.catalogueName, anchor);
    } on SchoolRegistrationException catch (error) {
      if (mounted) showAppError(context, error.message);
    } catch (_) {
      if (mounted) {
        showAppError(context, 'Could not open the course catalogue.');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final application = widget.application;
    final draft = application.draft;
    final text = Theme.of(context).textTheme;
    final color = int.tryParse(draft.color.replaceFirst('#', ''), radix: 16);
    final canApprove =
        application.hasRequiredAttachments && draft.webcalConfirmed;
    return Scaffold(
      appBar: AppBar(title: const Text('School application')),
      body: ContentColumn(
        maxWidth: 620,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _ApplicationLogo(draft.logoBytes, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Text(draft.schoolName, style: text.headlineSmall),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ReviewField('Status', _statusLabel(application.status)),
          _ReviewField('Email domain', '@${draft.emailDomain}'),
          _ReviewField('Location', draft.location),
          Row(
            children: [
              if (color != null) ...[
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: Color(0xff000000 | color),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                draft.color,
                style: text.bodyMedium,
                semanticsLabel: 'School color ${draft.color}',
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text('Applicant', style: text.titleMedium),
          const SizedBox(height: 8),
          _ReviewField('Name', draft.applicantName),
          _ReviewField('Email', application.applicantEmail),
          _ReviewField('Role', draft.applicantRole),
          const SizedBox(height: 16),
          Text('School contact', style: text.titleMedium),
          const SizedBox(height: 8),
          _ReviewField('Name', draft.contactName),
          _ReviewField('Email', draft.contactEmail),
          const SizedBox(height: 16),
          _ReviewField(
            'WebCal',
            draft.webcalConfirmed ? 'Confirmed' : 'Confirmation needed',
          ),
          if (application.catalogueBytesCount > 0)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(
                draft.catalogueName.isEmpty
                    ? 'Course catalogue'
                    : draft.catalogueName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Builder(
                builder: (buttonContext) => TextButton(
                  onPressed: _exporting || _saving
                      ? null
                      : () => _downloadCatalogue(buttonContext),
                  child: Text(
                    _exporting
                        ? 'Opening…'
                        : kIsWeb
                        ? 'Download PDF'
                        : 'Export PDF',
                  ),
                ),
              ),
            )
          else
            const _ReviewField('Course catalogue', 'PDF needed'),
          if (application.status == SchoolApplicationStatus.pending) ...[
            const SizedBox(height: 24),
            if (canApprove)
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('School administrators', style: text.titleMedium),
                    const SizedBox(height: 8),
                    const Text(
                      'Enter one to three school email addresses. Each administrator verifies their email to gain access.',
                    ),
                    const SizedBox(height: 14),
                    for (
                      var index = 0;
                      index < _adminEmails.length;
                      index++
                    ) ...[
                      TextFormField(
                        controller: _adminEmails[index],
                        enabled: !_saving,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: switch (index) {
                            0 => 'Administrator email',
                            1 => 'Second email (optional)',
                            _ => 'Third email (optional)',
                          },
                        ),
                        validator: (value) =>
                            _validateEmail(value, first: index == 0),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_approvalError case final error?)
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              )
            else
              const Text(
                'A school logo, course catalogue, and WebCal confirmation are required for approval.',
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (canApprove)
                    FilledButton(
                      onPressed: _saving ? null : _approve,
                      child: const Text('Approve school'),
                    ),
                  OutlinedButton(
                    onPressed: _saving ? null : _decline,
                    child: const Text('Decline application'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ApplicationLogo extends StatelessWidget {
  const _ApplicationLogo(this.bytes, {this.size = 40});

  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(Icons.school_outlined, size: size / 2);
    final image = bytes;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: image == null
          ? fallback
          : Image.memory(
              image,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

class _ReviewField extends StatelessWidget {
  const _ReviewField(this.heading, this.value);

  final String heading;
  final String value;

  @override
  Widget build(BuildContext context) => value.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$heading  ',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(text: value),
              ],
            ),
          ),
        );
}

Future<void> _exportCatalogue(
  Uint8List bytes,
  String catalogueName,
  Rect? anchor,
) async {
  final base = catalogueName.trim().replaceAll(
    RegExp(r'[^a-zA-Z0-9._ -]'),
    '_',
  );
  final name = base.toLowerCase().endsWith('.pdf') && base.length > 4
      ? base
      : 'course-catalogue.pdf';
  final file = XFile.fromData(bytes, name: name, mimeType: 'application/pdf');
  if (kIsWeb) {
    await file.saveTo(name);
  } else if (defaultTargetPlatform == TargetPlatform.linux) {
    final location = await getSaveLocation(suggestedName: name);
    if (location != null) await file.saveTo(location.path);
  } else {
    await SharePlus.instance.share(
      ShareParams(
        files: [file],
        fileNameOverrides: [name],
        sharePositionOrigin: anchor,
      ),
    );
  }
}
