import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'campus_photo_media.dart';
import 'data/school_registry.dart';

typedef SchoolCatalogueFile = ({String name, Uint8List bytes});

class SchoolRegistrationPage extends StatefulWidget {
  const SchoolRegistrationPage({
    super.key,
    required this.loadApplication,
    required this.submit,
    this.initialContactEmail,
    this.verifiedApplicantEmail,
    this.verifyApplicant,
    this.accountActions,
    this.onReviewApplications,
    this.pickLogo = _pickLogoFile,
    this.pickCatalogue = _pickCatalogueFile,
  });

  final Future<SchoolApplication?> Function() loadApplication;
  final Future<void> Function(SchoolApplicationDraft) submit;
  final String? initialContactEmail;
  final String? verifiedApplicantEmail;
  final Future<bool> Function(String? email)? verifyApplicant;
  final Widget? accountActions;
  final Future<void> Function()? onReviewApplications;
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
  final _domain = TextEditingController();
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
  String? _requirementsError;
  bool _pickingAttachment = false;
  bool _submitting = false;
  bool _openingAccountView = false;

  bool get _busy => _pickingAttachment || _submitting || _openingAccountView;

  @override
  void initState() {
    super.initState();
    _contact.text = widget.initialContactEmail ?? '';
    _application = widget.loadApplication();
  }

  @override
  void dispose() {
    _schoolName.dispose();
    _location.dispose();
    _domain.dispose();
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

  String? _validateDomain(String? value) {
    final domain = (value ?? '').trim().toLowerCase();
    return _domainPattern.hasMatch(domain)
        ? null
        : 'Enter a domain like school.edu.';
  }

  String? _validateContact(String? value) {
    final email = (value ?? '').trim().toLowerCase();
    if (!_emailPattern.hasMatch(email)) return 'Enter a valid school email.';
    final domain = _domain.text.trim().toLowerCase();
    if (_domainPattern.hasMatch(domain) && email.split('@').last != domain) {
      return 'Use an email from the school domain above.';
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
    final logo = _logo;
    final catalogue = _catalogue;
    final errors = [
      if (!valid) 'Check the highlighted fields.',
      if (!_webcalConfirmed) 'Confirm that your school uses WebCal.',
      if (logo == null) 'Attach a school logo.',
      if (catalogue == null) 'Attach a course catalogue PDF.',
    ];
    setState(
      () => _requirementsError = errors.isEmpty ? null : errors.join(' '),
    );
    if (!valid || !_webcalConfirmed || logo == null || catalogue == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    final draft = SchoolApplicationDraft(
      schoolName: _schoolName.text.trim(),
      applicantName: _applicantName.text.trim(),
      applicantRole: _role.text.trim(),
      contactName: _contactName.text.trim(),
      contactEmail: _contact.text.trim().toLowerCase(),
      emailDomain: _domain.text.trim().toLowerCase(),
      location: _location.text.trim(),
      color: _normalizedColor(_color.text),
      webcalConfirmed: _webcalConfirmed,
      logoBytes: logo,
      logoMimeType: 'image/png',
      catalogueBytes: catalogue.bytes,
      catalogueName: catalogue.name,
    );
    setState(() => _submitting = true);
    try {
      if (widget.verifyApplicant case final verify?) {
        final email =
            widget.verifiedApplicantEmail ??
            _applicantEmail.text.trim().toLowerCase();
        if (!await verify(email) || !mounted) return;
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
    required String? fileName,
    required IconData icon,
    required VoidCallback onPressed,
  }) => ListTile(
    dense: false,
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(label),
    subtitle: fileName == null
        ? null
        : Text(fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: TextButton(
      onPressed: _busy ? null : onPressed,
      child: Text(fileName == null ? 'Choose' : 'Replace'),
    ),
  );

  Widget _form() => Form(
    key: _formKey,
    child: ContentColumn(
      maxWidth: 540,
      children: [
        if (widget.verifiedApplicantEmail case final email?) ...[
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Your verified email'),
            child: Text(email, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(height: 14),
        ],
        _field(
          controller: _schoolName,
          label: 'School name',
          limit: 120,
          validator: _required,
        ),
        const SizedBox(height: 14),
        _field(
          controller: _contactName,
          label: 'School contact name',
          limit: 80,
          validator: _required,
        ),
        const SizedBox(height: 14),
        _field(
          controller: _location,
          label: 'City or region (optional)',
          limit: 120,
        ),
        const SizedBox(height: 14),
        _field(
          controller: _domain,
          label: 'School email domain',
          hint: 'school.edu',
          limit: 253,
          keyboardType: TextInputType.emailAddress,
          capitalization: TextCapitalization.none,
          validator: _validateDomain,
        ),
        const SizedBox(height: 14),
        _field(
          controller: _contact,
          label: 'School contact email',
          limit: 254,
          keyboardType: TextInputType.emailAddress,
          capitalization: TextCapitalization.none,
          validator: _validateContact,
        ),
        const SizedBox(height: 14),
        _field(
          controller: _color,
          label: 'School color (optional)',
          hint: schoolRegistrationDefaultColor,
          limit: 7,
          capitalization: TextCapitalization.characters,
          validator: _validateColor,
          suffix: _colorSwatch(),
        ),
        const SizedBox(height: 14),
        _field(
          controller: _applicantName,
          label: 'Your full name',
          limit: 80,
          validator: _required,
        ),
        if (widget.verifiedApplicantEmail == null &&
            widget.verifyApplicant != null) ...[
          const SizedBox(height: 14),
          _field(
            controller: _applicantEmail,
            label: 'Your email',
            limit: 254,
            keyboardType: TextInputType.emailAddress,
            capitalization: TextCapitalization.none,
            validator: (value) =>
                _emailPattern.hasMatch((value ?? '').trim().toLowerCase())
                ? null
                : 'Enter your email address.',
          ),
        ],
        const SizedBox(height: 14),
        _field(
          controller: _role,
          label: 'Your role at the school',
          limit: 80,
          validator: _required,
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: _webcalConfirmed,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: _submitting || _openingAccountView
              ? null
              : (confirmed) => setState(() {
                  _webcalConfirmed = confirmed ?? false;
                  _requirementsError = null;
                }),
          title: const Text('Our school uses WebCal for scheduling'),
        ),
        _attachment(
          label: 'School logo',
          fileName: _logo == null ? null : 'Logo attached',
          icon: Icons.image_outlined,
          onPressed: () =>
              _pickAttachment(widget.pickLogo, (file) => _logo = file),
        ),
        if (_logo case final logo?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Image.memory(
                  logo,
                  width: 44,
                  height: 44,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        _attachment(
          label: 'Course catalogue PDF',
          fileName: _catalogue?.name,
          icon: Icons.picture_as_pdf_outlined,
          onPressed: () => _pickAttachment(
            widget.pickCatalogue,
            (file) => _catalogue = file,
          ),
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
      appBar: AppBar(
        title: const Text('Register a school'),
        actions: [
          if (widget.onReviewApplications case final openReview?)
            TextButton(
              onPressed: _busy ? null : () => _openAccountView(openReview),
              child: const Text('Applications'),
            ),
        ],
      ),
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
  if (await file.length() > 8 * 1024 * 1024) {
    throw const SchoolRegistrationException('Choose a logo smaller than 8 MB.');
  }
  try {
    return base64Decode(await encodeGalleryPhoto(await file.readAsBytes()));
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
  if (!isSchoolCataloguePdf(bytes)) {
    throw const SchoolRegistrationException('Choose a valid PDF file.');
  }
  return (name: file.name, bytes: bytes);
}
