import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'campus_photo_media.dart';
import 'data/school_registry.dart';

typedef SchoolCatalogueFile = ({String name, Uint8List bytes});
const _logoInputLimit = 20 * 1024 * 1024;

class SchoolRegistrationPage extends StatefulWidget {
  const SchoolRegistrationPage({
    super.key,
    required this.loadApplication,
    required this.submit,
    this.initialContactEmail,
    this.verifiedApplicantEmail,
    this.verifyApplicant,
    this.accountActions,
    this.pickLogo = _pickLogoFile,
    this.pickCatalogue = _pickCatalogueFile,
  });

  final Future<SchoolApplication?> Function() loadApplication;
  final Future<void> Function(SchoolApplicationDraft) submit;
  final String? initialContactEmail;
  final String? verifiedApplicantEmail;
  final Future<bool> Function(String? email)? verifyApplicant;
  final Widget? accountActions;
  final Future<Uint8List?> Function() pickLogo;
  final Future<SchoolCatalogueFile?> Function() pickCatalogue;

  @override
  State<SchoolRegistrationPage> createState() => _SchoolRegistrationPageState();
}

class _SchoolRegistrationPageState extends State<SchoolRegistrationPage> {
  static final _domainPattern = RegExp(
    r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$',
  );
  static final _emailPattern = RegExp(r'^[^\s@<>]+@[a-z0-9.-]+\.[a-z]{2,63}$');
  static final _colorPattern = RegExp(r'^#?[0-9a-fA-F]{6}$');

  final _formKey = GlobalKey<FormState>();
  final _schoolName = TextEditingController();
  final _location = TextEditingController();
  final _applicantName = TextEditingController();
  final _applicantEmail = TextEditingController();
  final _role = TextEditingController();
  final _contactName = TextEditingController();
  final _contact = TextEditingController();
  final _color = TextEditingController();
  late Future<SchoolApplication?> _application;
  String? _submittedSchool;
  Uint8List? _logo;
  SchoolCatalogueFile? _catalogue;
  bool _webcalConfirmed = false;
  bool _differentContact = false;
  String? _requirementsError;
  bool _pickingAttachment = false;
  bool _submitting = false;
  bool _openingAccountView = false;

  bool get _busy => _pickingAttachment || _submitting || _openingAccountView;

  @override
  void initState() {
    super.initState();
    _contact.text = widget.initialContactEmail ?? '';
    _applicantEmail.text = widget.initialContactEmail ?? '';
    _application = widget.loadApplication();
  }

  @override
  void dispose() {
    _schoolName.dispose();
    _location.dispose();
    _applicantName.dispose();
    _applicantEmail.dispose();
    _role.dispose();
    _contactName.dispose();
    _contact.dispose();
    _color.dispose();
    super.dispose();
  }

  String? _required(String? value) => value == null || value.trim().length < 2
      ? 'Enter at least 2 characters.'
      : null;

  String? _validateEmail(String? value, {required bool schoolContact}) {
    final email = (value ?? '').trim().toLowerCase();
    if (!_emailPattern.hasMatch(email) ||
        (schoolContact && !_domainPattern.hasMatch(email.split('@').last))) {
      return schoolContact
          ? 'Enter a valid school email.'
          : 'Enter your email address.';
    }
    return null;
  }

  String? _validateColor(String? value) {
    final color = (value ?? '').trim();
    return color.isEmpty || _colorPattern.hasMatch(color)
        ? null
        : 'Enter a six-digit color like #244A73.';
  }

  String _normalizedColor(String input) {
    final color = input.trim().replaceFirst('#', '').toUpperCase();
    return color.isEmpty ? schoolRegistrationDefaultColor : '#$color';
  }

  Future<void> _submit() async {
    if (_busy) return;
    final valid = _formKey.currentState?.validate() == true;
    final applicantEmail =
        (widget.verifiedApplicantEmail ?? _applicantEmail.text)
            .trim()
            .toLowerCase();
    final contactEmail = _differentContact
        ? _contact.text.trim().toLowerCase()
        : applicantEmail;
    final contactError = _validateEmail(contactEmail, schoolContact: true);
    final colorError = _validateColor(_color.text);
    final logo = _logo;
    final catalogue = _catalogue;
    final errors = [
      if (!valid) 'Check the highlighted fields.',
      if (valid && contactError != null) contactError,
      if (valid && colorError != null) colorError,
      if (!_webcalConfirmed) 'Confirm that your school uses WebCal.',
      if (logo == null) 'Attach a school logo.',
      if (catalogue == null) 'Attach a course catalogue PDF.',
    ];
    setState(
      () => _requirementsError = errors.isEmpty ? null : errors.join(' '),
    );
    if (!valid ||
        contactError != null ||
        colorError != null ||
        !_webcalConfirmed ||
        logo == null ||
        catalogue == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    final applicantName = _applicantName.text.trim();
    final draft = SchoolApplicationDraft(
      schoolName: _schoolName.text.trim(),
      applicantName: applicantName,
      applicantRole: _role.text.trim(),
      contactName: _differentContact ? _contactName.text.trim() : applicantName,
      contactEmail: contactEmail,
      emailDomain: contactEmail.split('@').last,
      location: _location.text.trim(),
      color: _normalizedColor(_color.text),
      webcalConfirmed: _webcalConfirmed,
      logoBytes: logo,
      logoMimeType: schoolLogoMimeType(logo) ?? '',
      catalogueBytes: catalogue.bytes,
      catalogueName: catalogue.name,
    );
    setState(() => _submitting = true);
    try {
      if (widget.verifyApplicant case final verify?) {
        if (!await verify(applicantEmail) || !mounted) return;
      }
      await widget.submit(draft);
      if (mounted) setState(() => _submittedSchool = draft.schoolName);
    } on SchoolRegistrationException catch (error) {
      SchoolApplication? existing;
      try {
        existing = await widget.loadApplication();
      } catch (_) {
        // Preserve the submission error when status cannot be refreshed.
      }
      if (mounted && existing != null) {
        setState(() {
          _application = Future.value(existing);
        });
      } else if (mounted) {
        showAppError(context, error.message);
      }
    } catch (_) {
      if (mounted) showAppError(context, 'Could not submit. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openAccountView(Future<void> Function() open) async {
    if (_busy) return;
    setState(() => _openingAccountView = true);
    try {
      await open();
    } catch (_) {
      if (mounted) showAppError(context, 'Could not open applications.');
    } finally {
      if (mounted) setState(() => _openingAccountView = false);
    }
  }

  Future<void> _checkStatus() async {
    if (!await widget.verifyApplicant!(null) || !mounted) return;
    final application = await widget.loadApplication();
    if (!mounted) return;
    if (application == null) {
      showAppError(context, 'No application found for this email.');
      return;
    }
    setState(() => _application = Future.value(application));
  }

  Future<void> _pickAttachment<T>(
    Future<T?> Function() pick,
    void Function(T) store,
  ) async {
    if (_busy) return;
    setState(() => _pickingAttachment = true);
    try {
      final file = await pick();
      if (mounted && file != null) {
        setState(() {
          store(file);
          _requirementsError = null;
        });
      }
    } on SchoolRegistrationException catch (error) {
      if (mounted) showAppError(context, error.message);
    } catch (_) {
      if (mounted) showAppError(context, 'Could not open the file.');
    } finally {
      if (mounted) setState(() => _pickingAttachment = false);
    }
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required int limit,
    String? hint,
    FormFieldValidator<String>? validator,
    TextInputType? keyboardType,
    TextCapitalization capitalization = TextCapitalization.words,
    Widget? suffix,
  }) => TextFormField(
    controller: controller,
    enabled: !_submitting && !_openingAccountView,
    textCapitalization: capitalization,
    textInputAction: TextInputAction.next,
    keyboardType: keyboardType,
    autocorrect: keyboardType != TextInputType.emailAddress,
    inputFormatters: [LengthLimitingTextInputFormatter(limit)],
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: suffix,
      errorMaxLines: 2,
    ),
  );

  Widget _receipt(String school, SchoolApplicationStatus status) {
    final (headline, detail, icon) = switch (status) {
      SchoolApplicationStatus.pending => (
        'Application submitted',
        'Your school will appear in Find your school after approval.',
        Icons.hourglass_empty_rounded,
      ),
      SchoolApplicationStatus.approved => (
        'Application approved',
        'Your school is listed in Find your school.',
        Icons.check_circle_outline_rounded,
      ),
      SchoolApplicationStatus.rejected => (
        'Application declined',
        null,
        Icons.info_outline_rounded,
      ),
    };
    final theme = Theme.of(context);
    return ContentColumn(
      maxWidth: 540,
      children: [
        const SizedBox(height: 18),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Icon(icon, size: 28, color: theme.colorScheme.primary),
        ),
        const SizedBox(height: 16),
        Text(headline, style: theme.textTheme.headlineLarge),
        const SizedBox(height: 6),
        Text(school, style: theme.textTheme.titleMedium),
        if (detail != null) ...[
          const SizedBox(height: 10),
          Text(detail, style: theme.textTheme.bodyMedium),
        ],
        const SizedBox(height: 24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Wrap(
            spacing: 12,
            children: [
              FilledButton(
                onPressed: () => Navigator.maybePop(context),
                child: const Text('Done'),
              ),
              if (status == SchoolApplicationStatus.pending)
                TextButton(
                  onPressed: () => setState(() {
                    _submittedSchool = null;
                    _application = widget.loadApplication();
                  }),
                  child: const Text('Refresh status'),
                ),
            ],
          ),
        ),
        ?widget.accountActions,
      ],
    );
  }

  Widget _colorSwatch() => ValueListenableBuilder<TextEditingValue>(
    valueListenable: _color,
    builder: (context, value, _) {
      final code = _normalizedColor(value.text).substring(1);
      final parsed = code.length == 6 ? int.tryParse(code, radix: 16) : null;
      return Center(
        widthFactor: 1,
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: parsed == null
                ? Theme.of(context).colorScheme.outlineVariant
                : Color(0xff000000 | parsed),
            shape: BoxShape.circle,
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: const SizedBox.square(dimension: 18),
        ),
      );
    },
  );

  Widget _attachment({
    required String label,
    required String hint,
    required String? fileName,
    required IconData icon,
    required VoidCallback onPressed,
    Widget? preview,
  }) => ListTile(
    dense: false,
    contentPadding: EdgeInsets.zero,
    leading: SizedBox.square(
      dimension: 36,
      child: Center(child: preview ?? Icon(icon)),
    ),
    title: Text(label),
    subtitle: Text(
      fileName ?? hint,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: TextButton(
      onPressed: _busy ? null : onPressed,
      child: Text(fileName == null ? 'Choose' : 'Replace'),
    ),
  );

  Widget _section(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(label, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _form() => Form(
    key: _formKey,
    child: ContentColumn(
      maxWidth: 540,
      children: [
        _section('School'),
        _field(
          controller: _schoolName,
          label: 'School name',
          limit: 120,
          validator: _required,
        ),
        CheckboxListTile(
          value: _webcalConfirmed,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: _busy
              ? null
              : (confirmed) => setState(() {
                  _webcalConfirmed = confirmed ?? false;
                  _requirementsError = null;
                }),
          title: const Text('Our school uses WebCal for scheduling'),
        ),
        const SizedBox(height: 20),
        _section('Contact'),
        _field(
          controller: _applicantName,
          label: 'Your full name',
          limit: 80,
          validator: _required,
        ),
        const SizedBox(height: 14),
        if (widget.verifiedApplicantEmail case final email?)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Your verified email'),
            child: Text(email, overflow: TextOverflow.ellipsis),
          )
        else
          _field(
            controller: _applicantEmail,
            label: _differentContact ? 'Your email' : 'Your school email',
            hint: _differentContact ? null : 'name@school.edu',
            limit: 254,
            keyboardType: TextInputType.emailAddress,
            capitalization: TextCapitalization.none,
            validator: (value) =>
                _validateEmail(value, schoolContact: !_differentContact),
          ),
        CheckboxListTile(
          value: _differentContact,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: _busy
              ? null
              : (different) => setState(() {
                  _differentContact = different ?? false;
                  _requirementsError = null;
                }),
          title: const Text('Use a different school contact'),
        ),
        if (_differentContact) ...[
          _field(
            controller: _contactName,
            label: 'School contact name',
            limit: 80,
            validator: _required,
          ),
          const SizedBox(height: 14),
          _field(
            controller: _contact,
            label: 'School contact email',
            hint: 'office@school.edu',
            limit: 254,
            keyboardType: TextInputType.emailAddress,
            capitalization: TextCapitalization.none,
            validator: (value) => _validateEmail(value, schoolContact: true),
          ),
        ],
        const SizedBox(height: 20),
        _section('Files'),
        _attachment(
          label: 'School logo',
          hint: 'PNG, JPEG or WebP · up to 20 MB',
          fileName: _logo == null ? null : 'Logo attached',
          icon: Icons.image_outlined,
          onPressed: () =>
              _pickAttachment(widget.pickLogo, (file) => _logo = file),
          preview: _logo == null
              ? null
              : Image.memory(
                  _logo!,
                  width: 36,
                  height: 36,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
                ),
        ),
        _attachment(
          label: 'Course catalogue PDF',
          hint: 'Up to ${schoolCatalogueMaxBytes ~/ (1024 * 1024)} MB',
          fileName: _catalogue?.name,
          icon: Icons.picture_as_pdf_outlined,
          onPressed: () => _pickAttachment(
            widget.pickCatalogue,
            (file) => _catalogue = file,
          ),
        ),
        ExpansionTile(
          title: const Text('Optional details'),
          tilePadding: EdgeInsets.zero,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          children: [
            _field(
              controller: _role,
              label: 'Your role at the school',
              limit: 80,
            ),
            const SizedBox(height: 14),
            _field(controller: _location, label: 'City or region', limit: 120),
            const SizedBox(height: 14),
            _field(
              controller: _color,
              label: 'School color',
              hint: schoolRegistrationDefaultColor,
              limit: 7,
              capitalization: TextCapitalization.characters,
              validator: _validateColor,
              suffix: _colorSwatch(),
            ),
          ],
        ),
        if (_requirementsError case final error?) ...[
          const SizedBox(height: 8),
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _submitting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: 'Submitting application',
                  ),
                )
              : const Text('Submit for review'),
        ),
        if (widget.verifiedApplicantEmail == null &&
            widget.verifyApplicant != null)
          TextButton(
            onPressed: _busy ? null : () => _openAccountView(_checkStatus),
            child: const Text('Check application status'),
          ),
        ?widget.accountActions,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final submittedSchool = _submittedSchool;
    return Scaffold(
      appBar: AppBar(title: const Text('Register a school')),
      body: SafeArea(
        top: false,
        child: submittedSchool != null
            ? _receipt(submittedSchool, SchoolApplicationStatus.pending)
            : FutureBuilder<SchoolApplication?>(
                future: _application,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return ContentColumn(
                      maxWidth: 540,
                      children: [
                        const Text('Could not load your application.'),
                        TextButton(
                          onPressed: () => setState(() {
                            _application = widget.loadApplication();
                          }),
                          child: const Text('Try again'),
                        ),
                      ],
                    );
                  }
                  final application = snapshot.data;
                  return application == null
                      ? _form()
                      : _receipt(
                          application.draft.schoolName,
                          application.status,
                        );
                },
              ),
      ),
    );
  }
}

Future<Uint8List?> _pickLogoFile() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'School logo',
        extensions: ['jpg', 'jpeg', 'png', 'webp'],
        mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
        uniformTypeIdentifiers: ['public.image'],
      ),
    ],
  );
  if (file == null) return null;
  if (await file.length() > _logoInputLimit) {
    throw const SchoolRegistrationException('Choose a logo up to 20 MB.');
  }
  try {
    return await encodeBoundedPng(
      await file.readAsBytes(),
      maxBytes: schoolLogoMaxBytes,
    );
  } catch (_) {
    throw const SchoolRegistrationException(
      'Choose a valid PNG, JPEG, or WebP logo.',
    );
  }
}

Future<SchoolCatalogueFile?> _pickCatalogueFile() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'PDF',
        extensions: ['pdf'],
        mimeTypes: ['application/pdf'],
        uniformTypeIdentifiers: ['com.adobe.pdf'],
      ),
    ],
  );
  if (file == null) return null;
  if (await file.length() > schoolCatalogueMaxBytes) {
    throw SchoolRegistrationException(
      'Choose a course catalogue PDF of ${schoolCatalogueMaxBytes ~/ (1024 * 1024)} MiB or less.',
    );
  }
  final bytes = await file.readAsBytes();
  if (bytes.length > schoolCatalogueMaxBytes) {
    throw SchoolRegistrationException(
      'Choose a course catalogue PDF up to ${schoolCatalogueMaxBytes ~/ (1024 * 1024)} MB.',
    );
  }
  if (!isSchoolCataloguePdf(bytes)) {
    throw const SchoolRegistrationException('Choose a valid PDF file.');
  }
  final filename = file.name.trim();
  return (
    name:
        filename.length >= 5 &&
            filename.length <= 180 &&
            filename.toLowerCase().endsWith('.pdf') &&
            !filename.contains(RegExp(r'[/\\\r\n]'))
        ? filename
        : 'Course catalogue.pdf',
    bytes: bytes,
  );
}
