import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'data/school_registry.dart';

class SchoolSignInSettings extends StatefulWidget {
  const SchoolSignInSettings({
    super.key,
    required this.repository,
    required this.schoolId,
    this.showLoadStatus = false,
  });

  final SchoolRegistrationRepository repository;
  final String schoolId;
  final bool showLoadStatus;

  @override
  State<SchoolSignInSettings> createState() => _SchoolSignInSettingsState();
}

class _SchoolSignInSettingsState extends State<SchoolSignInSettings> {
  late Future<SchoolAdminSettings?> _settings = _load();
  bool? _savedValue;
  bool _saving = false;

  Future<SchoolAdminSettings?> _load() =>
      widget.repository.loadSchoolAdminSettings(widget.schoolId);

  @override
  void didUpdateWidget(covariant SchoolSignInSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.schoolId != oldWidget.schoolId) {
      _savedValue = null;
      _settings = _load();
    }
  }

  Future<void> _update(bool value) async {
    if (_saving) return;
    setState(() => _saving = true);
    final schoolId = widget.schoolId;
    try {
      await widget.repository.updateSchoolSignIn(
        schoolId,
        allowGoogleSignIn: value,
      );
      if (mounted && schoolId == widget.schoolId) {
        setState(() => _savedValue = value);
      }
    } on SchoolRegistrationException catch (error) {
      if (mounted && schoolId == widget.schoolId) {
        showAppError(context, error.message);
      }
    } catch (_) {
      if (mounted && schoolId == widget.schoolId) {
        showAppError(context, 'Could not update the school sign-in setting.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<SchoolAdminSettings?>(
    future: _settings,
    builder: (context, snapshot) {
      final settings = snapshot.data;
      if (snapshot.connectionState != ConnectionState.done) {
        return widget.showLoadStatus
            ? const Center(child: CircularProgressIndicator())
            : const SizedBox.shrink();
      }
      if (settings == null) {
        return widget.showLoadStatus
            ? const Text('Could not load the school settings.')
            : const SizedBox.shrink();
      }
      return SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Allow school Google sign-in'),
        subtitle: const Text(
          'Students can use a Google account with a verified school email on supported devices.',
        ),
        value: _savedValue ?? settings.allowGoogleSignIn,
        onChanged: _saving ? null : _update,
      );
    },
  );
}
