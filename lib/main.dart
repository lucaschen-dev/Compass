import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/account_deletion_ui.dart';
import 'src/compass_admin_page.dart';
import 'src/compass_welcome.dart';
import 'src/calendar_storage.dart';
import 'src/app_ui.dart';
import 'src/local_accounts.dart';
import 'src/community_models.dart';
import 'src/mac_window_layout.dart';
import 'src/school_auth_page.dart';
import 'src/preview_shell.dart';
import 'src/preview_theme.dart';
import 'src/data/firestore_repositories.dart';
import 'src/data/school_post_categories.dart';
import 'src/data/school_post_review.dart';
import 'src/data/school_chat_groups.dart';
import 'src/data/school_registry.dart';
import 'src/data/support_requests.dart';
import 'src/data/sync_codec.dart';
import 'src/data/user_state.dart';
import 'src/demo_activities.dart';
import 'src/existing_account_sign_in.dart';
import 'src/live_calendar_service.dart';
import 'src/firebase/account_deletion.dart';
import 'src/firebase/compass_remote.dart';
import 'src/firebase/compass_scope.dart';
import 'src/firebase/firebase_accounts.dart';
import 'src/firebase/firebase_bootstrap.dart';
import 'src/moderation/text_moderation.dart';
import 'src/recommendations.dart';
import 'src/school_calendar_data.dart';
import 'src/school_demo.dart';
import 'src/school_registration_page.dart';
import 'src/school_sign_in_settings.dart';

const compassDemoBuild = bool.fromEnvironment('demo');
const _selectedSchoolKey = 'compass.preview.selectedSchool';
const _demoSchoolIds = {'alderline', 'cedarbrook'};

String _cultureReadKey(DemoSchool school, String id) =>
    'compass.preview.${school.id}.culture.read.$id';

String _legacyCultureReadKey(String id) => 'compass.preview.culture.read.$id';

String _friendKey(DemoSchool school, LocalAccount account) =>
    'compass.preview.${school.id}.friends.${Uri.encodeComponent(account.sessionKey)}';

String _ucInterestKey(DemoSchool school) =>
    'compass.preview.${school.id}.ucInterest';

String _requirementCompletedKey(DemoSchool school, String requirementId) =>
    'compass.preview.${school.id}.req.completed.$requirementId';

Iterable<String> _requirementIdsFor(DemoSchool school) => {
  for (final requirement in school.graduationRequirements) requirement.id,
  for (final requirement in school.ucRequirements) requirement.id,
};

// The built-in requirements come from Buckley's own schoolrequirements.pdf.
// Registry IDs change if a school registers again, so match its name.
bool _isBuckley(RegisteredSchool school) =>
    school.name.trim().toLowerCase() == 'the buckley school';

DemoSchool _schoolFromRegistry(RegisteredSchool school) => DemoSchool(
  id: school.id,
  name: school.name,
  location: school.location,
  initials: school.name
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((word) => String.fromCharCode(word.runes.first))
      .join()
      .toUpperCase(),
  emailDomain: school.emailDomain,
  brandColor: int.tryParse(school.color.replaceFirst('#', ''), radix: 16),
  logoBytes: school.logoBytes,
  allowGoogleSignIn: school.allowGoogleSignIn,
  student: const DemoPerson(
    id: 'me',
    name: 'Student',
    grade: 9,
    bio: '',
    interests: [],
  ),
  classmates: const [],
  announcements: const [],
  conversations: const [],
  guide: const [],
  courses: const [],
  graduationRequirements: _isBuckley(school)
      ? highSchoolGraduationRequirements
      : const [],
  ucRequirements: _isBuckley(school) ? ucAdmissionRequirements : const [],
);

Future<void> main() => runCompass(demoBuild: compassDemoBuild);

Future<void> runCompass({
  required bool demoBuild,
  bool startInDemo = false,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  TextModeration.ensureReady();
  if (!demoBuild) await FirebaseBootstrap.initialize();
  final preferences = SharedPreferencesAsync();
  Map<String, Object?> saved = {};
  try {
    const catalogueRefresh = 'compass.cache.schoolCatalogue.v2';
    if (!demoBuild &&
        !startInDemo &&
        await preferences.getBool(catalogueRefresh) != true) {
      await preferences.remove('compass.catalog.schools');
      await preferences.setBool(catalogueRefresh, true);
    }
    final all = await preferences.getAll();
    saved = {
      for (final entry in all.entries)
        if (entry.key.startsWith('compass.preview.') ||
            entry.key == deletionReceiptKey)
          entry.key: entry.value,
    };
    for (final school in demoBuild ? demoSchools : const <DemoSchool>[]) {
      final accounts = LocalAccounts(
        preferences,
        school,
        saved[accountStoreKey(school)],
      );
      final account = accounts.find(
        saved['compass.preview.${school.id}.session'] as String? ?? '',
      );
      if (account != null) {
        await migrateAccountCalendar(preferences, saved, school, account);
      }
    }
  } catch (error) {
    debugPrint('Could not load saved Compass preview data: $error');
  }

  runApp(
    CompassApp(
      preferences: preferences,
      saved: saved,
      demoBuild: demoBuild,
      startInDemo: startInDemo,
    ),
  );
}

class CompassApp extends StatefulWidget {
  const CompassApp({
    super.key,
    required this.preferences,
    required this.saved,
    this.schoolRegistry,
    this.demoBuild = false,
    this.startInDemo = false,
  }) : assert(!startInDemo || demoBuild);

  final SharedPreferencesAsync preferences;
  final Map<String, Object?> saved;
  final SchoolRegistry? schoolRegistry;
  final bool demoBuild;
  final bool startInDemo;

  @override
  State<CompassApp> createState() => _CompassAppState();
}

class _CompassAppState extends State<CompassApp> {
  ThemeMode _themeMode = ThemeMode.system;
  DemoSchool? _school;
  LocalAccount? _account;
  final _accountsBySchool = <String, SchoolAccounts>{};
  final _syncNotice = ValueNotifier<String?>(null);
  CompassRemote? _remote;
  FirestoreGateway? _gateway;
  bool get _firebaseEnabled => !widget.demoBuild && FirebaseBootstrap.isReady;
  late bool _demoActive = widget.demoBuild && widget.startInDemo;
  late final SchoolRegistry? _registry =
      widget.schoolRegistry ??
      (_firebaseEnabled
          ? FirebaseSchoolRegistry(firestore: FirebaseFirestore.instance)
          : null);
  late final _registration = FirebaseSchoolRegistrationRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
  );
  bool _restoring = false;
  final _communities = <String, CommunityController>{};
  late final Map<String, Object?> _stored;
  bool _choosingSchool = false;
  bool _openingAdmin = false;
  final _pendingWrites = <String>{};
  final _readIdsBySchool = <String, Set<String>>{};
  final _friendIdsByAccount = <String, Set<String>>{};
  final _preferencesBySchool = <String, StudentPreferences>{};
  final _calendarsByAccount = <String, ImportedSchoolCalendar?>{};
  final _ucInterestBySchool = <String, bool>{};
  final _completedBySchool = <String, Map<String, int>>{};

  @override
  void initState() {
    super.initState();
    final saved = widget.saved;
    _stored = Map.of(saved);
    _themeMode =
        ThemeMode.values
            .where((m) => m.name == saved['compass.preview.theme'])
            .firstOrNull ??
        ThemeMode.system;
    if (_demoActive) _restoreDemoSession();
    if (_firebaseEnabled) {
      _restoring = true;
      unawaited(_restoreRemoteSession());
    }
  }

  void _restoreDemoSession() {
    for (final school in demoSchools) {
      _initializeSchool(school);
      if (_stored[_selectedSchoolKey] != school.id) continue;
      final savedKey = _stored['compass.preview.${school.id}.session'];
      final account = _accountsBySchool[school.id]!.find(
        savedKey is String ? savedKey : '',
      );
      if (account != null) {
        _school = school;
        _account = account;
      }
    }
  }

  void _activateDemo(BuildContext context) {
    if (!widget.demoBuild || _demoActive) return;
    setState(() {
      _demoActive = true;
      _restoreDemoSession();
    });
    if (_account == null) unawaited(_chooseSchool(context));
  }

  void _initializeSchool(DemoSchool school) {
    final previous = _accountsBySchool[school.id];
    if (previous != null) {
      if (previous is FirebaseSchoolAccounts &&
          previous.school.allowGoogleSignIn != school.allowGoogleSignIn) {
        _accountsBySchool[school.id] = _accountsFor(school, null);
      }
      return;
    }
    final saved = _stored;
    _accountsBySchool[school.id] = _accountsFor(
      school,
      saved[accountStoreKey(school)],
    );
    final account = _accountsBySchool[school.id]!.find(
      saved['compass.preview.${school.id}.session'] as String? ?? '',
    );
    if (account != null) {
      final key = accountCalendarKey(school, account);
      _calendarsByAccount[key] = ImportedSchoolCalendar.fromStorage(saved[key]);
    }
    _preferencesBySchool[school.id] = StudentPreferences.fromStorage(
      saved[studentPreferencesKey(school)],
      school,
    );
    _readIdsBySchool[school.id] = {
      for (final item in school.guide)
        if ((saved[_cultureReadKey(school, item.id)] ??
                (school.id == 'alderline'
                    ? saved[_legacyCultureReadKey(item.id)]
                    : null)) ==
            true)
          item.id,
    };
    _ucInterestBySchool[school.id] = saved[_ucInterestKey(school)] == true;
    _completedBySchool[school.id] = {
      for (final id in _requirementIdsFor(school))
        if (saved[_requirementCompletedKey(school, id)] case final num value)
          id: value.toInt().clamp(0, 99),
    };
  }

  SchoolAccounts _accountsFor(DemoSchool school, Object? stored) {
    if (_firebaseEnabled) {
      return FirebaseSchoolAccounts(
        school: school,
        preferences: widget.preferences,
      );
    }
    if (_demoActive) return LocalAccounts(widget.preferences, school, stored);
    return UnavailableAccounts(school);
  }

  Future<void> _restoreRemoteSession() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) await _enterExistingAccount(user);
    } catch (error) {
      debugPrint('Could not restore the Compass session: $error');
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<bool> _enterExistingAccount(
    User user, {
    bool reviewOnly = false,
  }) async {
    final profile = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    final schoolId = profile.data()?['schoolId'] as String?;
    if (schoolId == null || _demoSchoolIds.contains(schoolId) || !mounted) {
      return false;
    }
    final registered = await _registry?.getApprovedSchool(schoolId);
    if (registered == null || (reviewOnly && !registered.isReviewSchool)) {
      return false;
    }
    final school = _schoolFromRegistry(registered);
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != user.uid) {
      return false;
    }
    _initializeSchool(school);
    final account = await _accountsBySchool[school.id]!.restore(user.uid);
    if (account == null || !mounted) return false;
    await _enterSchool(school, account);
    return true;
  }

  Future<bool> _signInVerifiedAccount(
    BuildContext context, {
    String? applicantEmail,
    bool reuseSession = true,
    bool adminLogin = false,
  }) async {
    final auth = FirebaseAuth.instance;
    bool matchesEmail(User? user) {
      final email = user?.email?.toLowerCase();
      return email != null &&
          (applicantEmail == null || email == applicantEmail.toLowerCase());
    }

    EmailVerificationRequired? pendingVerification;
    if (reuseSession && matchesEmail(auth.currentUser)) {
      try {
        return matchesEmail(await verifyCompassEmail(auth));
      } on EmailVerificationRequired catch (error) {
        pendingVerification = error;
      } on AccountException catch (error) {
        throw SchoolRegistrationException(error.message);
      }
    }
    if (!context.mounted) return false;
    final verified = await openExistingAccountSignIn(
      context,
      emailToVerify: applicantEmail,
      title: adminLogin ? 'Admin Login' : null,
      pendingVerification: pendingVerification,
      onPassword: (email, password) async {
        await signInToCompassWithPassword(auth, email, password);
        await verifyCompassEmail(auth);
      },
      onGoogle: adminLogin && allowsGoogleSignIn
          ? () async {
              await signInToCompassWithGoogle(auth);
              await verifyCompassEmail(auth);
            }
          : null,
      onCreate: applicantEmail == null && !adminLogin
          ? null
          : (email, password) =>
                createCompassPasswordAccount(auth, email, password),
      onPasswordReset: (email) => sendCompassPasswordReset(auth, email),
      onVerify: () async => verifyCompassEmail(auth),
      onResendVerification: () => resendCompassVerification(auth),
      pendingAccountActions: _unlinkedAccountActions(context),
    );
    final user = auth.currentUser;
    return verified && user?.emailVerified == true && matchesEmail(user);
  }

  Future<void> _openAdminLogin(BuildContext context) async {
    if (_openingAdmin) return;
    _openingAdmin = true;
    try {
      final signedIn = await _signInVerifiedAccount(
        context,
        reuseSession: false,
        adminLogin: true,
      );
      if (!signedIn || !context.mounted) return;
      final auth = FirebaseAuth.instance;
      final user = auth.currentUser;
      if (user == null) return;
      // App Review accounts still open their unlisted school.
      if (await _enterExistingAccount(user, reviewOnly: true)) return;
      final (platform, schools) = await (
        _registration.platformAdminAccess(),
        _registration.listAdminSchools(),
      ).wait;
      if (!context.mounted || auth.currentUser?.uid != user.uid) return;
      if (!platform.canReview && schools.isEmpty) {
        showAppError(
          context,
          'No administrator access. Use the email and sign-in method assigned by your school.',
        );
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => CompassAdminPage(
            repository: _registration,
            canReviewApplications: platform.canReview,
            schools: schools,
            groupsForSchool: (schoolId) => SchoolChatGroups(
              FirebaseFirestore.instance,
              schoolId,
              user.uid,
            ),
            postReviewForSchool: (schoolId) => FirebaseSchoolPostReview(
              firestore: FirebaseFirestore.instance,
              auth: auth,
              schoolId: schoolId,
              uid: user.uid,
            ),
            postCategoriesForSchool: (schoolId) => FirebaseSchoolPostCategories(
              firestore: FirebaseFirestore.instance,
              schoolId: schoolId,
              mayManage: () async =>
                  schools.any((school) => school.id == schoolId),
            ),
            watchSupportMessages: platform.canReadSupport
                ? FirebaseSupportRequests(FirebaseFirestore.instance).watchInbox
                : null,
          ),
        ),
      );
    } catch (_) {
      if (context.mounted) {
        showAppError(
          context,
          'Could not load administrator access. Try again.',
        );
      }
    } finally {
      _openingAdmin = false;
    }
  }

  Future<void> _registerSchool(BuildContext context) async {
    final auth = FirebaseAuth.instance;
    final repository = _registration;
    final user = auth.currentUser;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (applicationContext) => SchoolRegistrationPage(
          verifiedApplicantEmail: user?.emailVerified == true
              ? user?.email
              : null,
          accountActions: _unlinkedAccountActions(applicationContext),
          loadApplication: () async => auth.currentUser?.emailVerified == true
              ? repository.loadMyApplication()
              : null,
          verifyApplicant: (email) =>
              _signInVerifiedAccount(applicationContext, applicantEmail: email),
          submit: repository.submitApplication,
        ),
      ),
    );
  }

  Widget _unlinkedAccountActions(BuildContext routeContext) {
    final auth = FirebaseAuth.instance;
    return StreamBuilder<User?>(
      stream: auth.authStateChanges(),
      initialData: auth.currentUser,
      builder: (context, snapshot) => snapshot.data == null
          ? const SizedBox.shrink()
          : AccountDeletionButton(
              onRequested: (receipt) async {
                if (auth.currentUser?.uid == _account?.uid &&
                    _account != null) {
                  await _finishDeletionRequest(receipt);
                } else {
                  await _rememberDeletionReceipt(receipt);
                  await auth.signOut();
                }
                if (routeContext.mounted) {
                  Navigator.of(routeContext).popUntil((route) => route.isFirst);
                }
              },
            ),
    );
  }

  @override
  void dispose() {
    for (final controller in _communities.values) {
      controller.dispose();
    }
    unawaited(_remote?.dispose());
    _syncNotice.dispose();
    super.dispose();
  }

  CommunityController _community(DemoSchool school, LocalAccount account) {
    final key = communityStoreKey(school, account);
    return _communities.putIfAbsent(
      key,
      () => CommunityController(
        school: school,
        account: account,
        saved: _stored[key],
        write: (value) async {
          final cached = compactSharedGalleryCache(value);
          await widget.preferences.setString(key, cached);
          _stored[key] = cached;
          final remote = _remote;
          if (remote != null &&
              remote.uid == account.uid &&
              remote.school.id == school.id) {
            remote.onCommunityWrite(value);
          }
        },
      ),
    );
  }

  Future<void> _setTheme(ThemeMode mode) async {
    await widget.preferences.setString('compass.preview.theme', mode.name);
    if (mounted) setState(() => _themeMode = mode);
  }

  Future<void> _rememberDeletionReceipt(String receipt) async {
    await widget.preferences.setString(deletionReceiptKey, receipt);
    if (mounted) setState(() => _stored[deletionReceiptKey] = receipt);
  }

  Future<void> _dismissDeletionReceipt() async {
    await widget.preferences.remove(deletionReceiptKey);
    if (mounted) setState(() => _stored.remove(deletionReceiptKey));
  }

  Future<void> _finishDeletionRequest(String receipt) async {
    final account = _account;
    final school = _school;
    await _rememberDeletionReceipt(receipt);
    await _logout();
    if (account == null || school == null) return;
    final prefix = 'compass.preview.${school.id}';
    final legacyCalendar = schoolCalendarKey(school.id);
    final legacyOwner = '$legacyCalendar.legacyOwner';
    final keys = {
      communityStoreKey(school, account),
      accountCalendarKey(school, account),
      calendarPromptKey(school.id, account.email),
      _friendKey(school, account),
      if (account.uid case final uid?) 'compass.auth.profile.$uid',
      if (_stored[legacyOwner] == account.email) ...[
        legacyOwner,
        legacyCalendar,
        calendarFeedKey(school.id),
      ],
    };
    final allKeys = await widget.preferences.getKeys();
    for (final key in allKeys) {
      if (key.startsWith('$prefix.culture.read.') ||
          key.startsWith('$prefix.req.completed.') ||
          key == studentPreferencesKey(school) ||
          key == _ucInterestKey(school) ||
          key.startsWith('compass.sync.${account.uid}.${school.id}.')) {
        keys.add(key);
      }
    }
    await widget.preferences.clear(allowList: keys);
    _friendIdsByAccount.remove(_friendKey(school, account));
    _communities.remove(communityStoreKey(school, account))?.dispose();
    _calendarsByAccount.remove(accountCalendarKey(school, account));
    _accountsBySchool.remove(school.id);
    _preferencesBySchool.remove(school.id);
    _readIdsBySchool.remove(school.id);
    _completedBySchool.remove(school.id);
    _ucInterestBySchool.remove(school.id);
    for (final key in keys) {
      _stored.remove(key);
    }
  }

  Future<void> _logout() async {
    if (_firebaseEnabled) {
      await FirebaseAuth.instance.signOut();
    }
    await _remote?.dispose();
    _remote = null;
    if (_school case final school?) {
      await widget.preferences.remove('compass.preview.${school.id}.session');
      _stored.remove('compass.preview.${school.id}.session');
    }
    await widget.preferences.remove(_selectedSchoolKey);
    if (mounted) {
      setState(() {
        _account = null;
        _school = null;
      });
    }
  }

  Future<void> _enterSchool(DemoSchool school, LocalAccount account) async {
    await migrateAccountCalendar(widget.preferences, _stored, school, account);
    _calendarsByAccount[accountCalendarKey(
      school,
      account,
    )] = ImportedSchoolCalendar.fromStorage(
      _stored[accountCalendarKey(school, account)],
    );
    await widget.preferences.setString(
      'compass.preview.${school.id}.session',
      account.sessionKey,
    );
    await widget.preferences.setString(_selectedSchoolKey, school.id);
    _stored['compass.preview.${school.id}.session'] = account.sessionKey;
    await _bindRemote(school, account);
    if (mounted) {
      setState(() {
        _school = school;
        _account = account;
      });
    }
  }

  Future<void> _bindRemote(DemoSchool school, LocalAccount account) async {
    final uid = account.uid;
    await _remote?.dispose();
    if (!_firebaseEnabled || uid == null) {
      _remote = null;
      return;
    }
    _gateway ??= FirestoreGateway(
      FirebaseFirestore.instance,
      widget.preferences,
    );
    final remote = CompassRemote(
      uid: uid,
      school: school,
      gateway: _gateway!,
      readState: () => _stateFor(school, account),
      applyState: (state) => _applyState(school, account, state),
      notice: _syncNotice,
    );
    _remote = remote;
    await remote.hydrate(_community(school, account));
  }

  UserSchoolState _stateFor(DemoSchool school, LocalAccount account) {
    final preferences = _preferencesBySchool[school.id] ?? StudentPreferences();
    final community = _communities[communityStoreKey(school, account)];
    final friends = _friendsFor(school, account).toList()..sort();
    return UserSchoolState(
      interests: preferences.sortedInterests,
      meetupTime: preferences.meetupTime.name,
      friends: friends,
      clubApplies: (community?.clubApplies ?? const <String>{}).toList()
        ..sort(),
      requirementProgress: Map<String, int>.from(
        _completedBySchool[school.id] ?? const {},
      ),
      guideProgress: (_readIdsBySchool[school.id] ?? const <String>{}).toList()
        ..sort(),
      savedPosts: (community?.savedPosts ?? const <String>{}).toList()..sort(),
      likedPosts: (community?.likedPosts ?? const <String>{}).toList()..sort(),
      followedTags: (community?.followedTags ?? const <String>{}).toList()
        ..sort(),
    );
  }

  Future<void> _applyState(
    DemoSchool school,
    LocalAccount account,
    UserSchoolState state,
  ) async {
    final preferences = StudentPreferences(
      interests: state.interests,
      meetupTime: MeetupTime.values.firstWhere(
        (time) => time.name == state.meetupTime,
        orElse: () => MeetupTime.any,
      ),
    );
    await widget.preferences.setString(
      studentPreferencesKey(school),
      preferences.toStorage(),
    );
    final friends = _rosterFriends(school, state.friends)
      ..addAll(_friendsFor(school, account));
    await _saveFriends(school, account, friends);
    final previousRead = _readIdsBySchool[school.id] ?? {};
    final nextRead = state.guideProgress.toSet();
    for (final id in previousRead.difference(nextRead)) {
      await widget.preferences.remove(_cultureReadKey(school, id));
    }
    for (final id in nextRead) {
      await widget.preferences.setBool(_cultureReadKey(school, id), true);
    }
    final previousProgress = _completedBySchool[school.id] ?? {};
    for (final id in previousProgress.keys) {
      if (!state.requirementProgress.containsKey(id)) {
        await widget.preferences.remove(_requirementCompletedKey(school, id));
      }
    }
    for (final entry in state.requirementProgress.entries) {
      await widget.preferences.setInt(
        _requirementCompletedKey(school, entry.key),
        entry.value,
      );
    }
    _preferencesBySchool[school.id] = preferences;
    _readIdsBySchool[school.id] = nextRead;
    _completedBySchool[school.id] = Map<String, int>.from(
      state.requirementProgress,
    );
    if (mounted) setState(() {});
  }

  void _noteSync() => _remote?.schedulePush();

  Future<void> _chooseSchool(BuildContext context) async {
    if (_choosingSchool) return;
    _choosingSchool = true;
    final navigator = Navigator.of(context);
    late final MaterialPageRoute<void> pickerRoute;
    pickerRoute = MaterialPageRoute(
      builder: (pickerContext) => _SchoolPicker(
        loadSchools: _loadSchools,
        currentSchool: _school,
        production: !_demoActive,
        onRegister: _firebaseEnabled
            ? () => _registerSchool(pickerContext)
            : null,
        onSelect: (school) =>
            _signInToSelectedSchool(navigator, pickerRoute, school),
      ),
    );
    try {
      await navigator.push(pickerRoute);
    } finally {
      _choosingSchool = false;
    }
  }

  Future<void> _signInToSelectedSchool(
    NavigatorState navigator,
    Route<void> picker,
    DemoSchool school,
  ) async {
    if (_school?.id == school.id && _account != null) {
      navigator.pop();
      return;
    }
    final switchingRemoteAccount = _firebaseEnabled && _account != null;
    if (switchingRemoteAccount) await _logout();
    if (!mounted || !picker.isCurrent) return;
    _initializeSchool(school);
    final accounts = _accountsBySchool[school.id]!;
    final existing = accounts.find(
      _stored['compass.preview.${school.id}.session'] as String? ?? '',
    );
    if (existing != null) {
      await _enterSchool(school, existing);
      if (picker.isCurrent) navigator.popUntil((route) => route.isFirst);
      return;
    }
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (authContext) => SchoolAuthPage(
          school: school,
          accounts: accounts,
          pendingAccountActions: _firebaseEnabled
              ? _unlinkedAccountActions(authContext)
              : null,
          onAuthenticated: (account) async {
            await _enterSchool(school, account);
            if (!authContext.mounted || !navigator.mounted) return;
            // The campus is ready underneath the login route. Drop the
            // picker before returning so neither entry screen flashes.
            if (picker.isActive) navigator.removeRoute(picker);
            if (ModalRoute.of(authContext)?.isCurrent == true) {
              navigator.popUntil((route) => route.isFirst);
            }
          },
        ),
      ),
    );
    if (switchingRemoteAccount &&
        mounted &&
        _account == null &&
        navigator.mounted &&
        picker.isCurrent) {
      navigator.popUntil((route) => route.isFirst);
    }
  }

  Future<List<DemoSchool>> _loadSchools() async {
    if (widget.demoBuild) return _demoActive ? demoSchools : const [];
    final registry = _registry;
    if (registry == null) return const [];
    return (await registry.listApprovedSchools())
        .where((school) => !_demoSchoolIds.contains(school.id))
        .map(_schoolFromRegistry)
        .toList();
  }

  Future<void> _setFlag(String key, bool value, VoidCallback update) async {
    if (!_pendingWrites.add(key)) return;
    try {
      // Separate keys keep writes to different schools and items independent.
      // https://pub.dev/documentation/shared_preferences/latest/shared_preferences/SharedPreferencesAsync-class.html
      await widget.preferences.setBool(key, value);
      if (mounted) setState(update);
      _noteSync();
    } finally {
      _pendingWrites.remove(key);
    }
  }

  Future<void> _toggleCultureRead(DemoSchool school, String id) {
    final readIds = _readIdsBySchool[school.id]!;
    final markRead = !readIds.contains(id);
    return _setFlag(_cultureReadKey(school, id), markRead, () {
      if (markRead) {
        readIds.add(id);
      } else {
        readIds.remove(id);
      }
    });
  }

  Set<String> _rosterFriends(DemoSchool school, Iterable<String> savedIds) => {
    for (final chat in school.conversations) chat.personId,
    for (final person in school.classmates)
      if (savedIds.contains(person.id)) person.id,
  };

  Set<String> _friendsFor(DemoSchool school, LocalAccount account) {
    final key = _friendKey(school, account);
    return _friendIdsByAccount.putIfAbsent(key, () {
      final saved = _stored[key];
      return _rosterFriends(
        school,
        saved is List ? saved.whereType<String>() : const [],
      );
    });
  }

  Future<void> _saveFriends(
    DemoSchool school,
    LocalAccount account,
    Set<String> friends,
  ) async {
    final key = _friendKey(school, account);
    final ids = friends.toList()..sort();
    final current = _friendsFor(school, account);
    await widget.preferences.setStringList(key, ids);
    _stored[key] = ids;
    current
      ..clear()
      ..addAll(ids);
  }

  Future<void> _addFriend(
    DemoSchool school,
    LocalAccount account,
    String id,
  ) async {
    final friends = _friendsFor(school, account);
    if (friends.contains(id) || !school.classmates.any((p) => p.id == id)) {
      return;
    }
    final key = _friendKey(school, account);
    if (!_pendingWrites.add(key)) {
      throw StateError('Friend list is being saved.');
    }
    try {
      await _saveFriends(school, account, {...friends, id});
      if (mounted) setState(() {});
      final remote = _remote;
      if (remote != null &&
          remote.uid == account.uid &&
          remote.school.id == school.id) {
        remote.schedulePush();
      }
    } finally {
      _pendingWrites.remove(key);
    }
  }

  Future<void> _setUcInterest(DemoSchool school, bool value) {
    return _setFlag(_ucInterestKey(school), value, () {
      _ucInterestBySchool[school.id] = value;
    });
  }

  Future<void> _setRequirementCompleted(
    DemoSchool school,
    DemoCreditRequirement requirement,
    int next,
  ) async {
    final key = _requirementCompletedKey(school, requirement.id);
    if (!_pendingWrites.add(key)) return;
    final capped = next.clamp(0, requirement.maxTracked);
    final completed = _completedBySchool[school.id]!;
    final DemoCreditRequirement? totalRequirement =
        requirement.countsTowardCourseTotal
        ? school.graduationRequirements
              .where((item) => item.id.endsWith('-total'))
              .firstOrNull
        : null;
    try {
      await widget.preferences.setInt(key, capped);
      completed[requirement.id] = capped;

      if (totalRequirement != null) {
        final courseSum = school
            .requirementsChecklist(
              ucInterest: _ucInterestBySchool[school.id] ?? false,
            )
            .where((item) => item.countsTowardCourseTotal)
            .fold<int>(0, (total, item) => total + (completed[item.id] ?? 0));
        final totalKey = _requirementCompletedKey(school, totalRequirement.id);
        final currentTotal = completed[totalRequirement.id] ?? 0;
        final fromSubjects = courseSum.clamp(0, totalRequirement.maxTracked);
        // Extra subject courses raise the 25-course total, never lower it.
        if (fromSubjects > currentTotal) {
          await widget.preferences.setInt(totalKey, fromSubjects);
          completed[totalRequirement.id] = fromSubjects;
        }
      }

      if (!mounted) return;
      setState(() {});
      _noteSync();
    } finally {
      _pendingWrites.remove(key);
    }
  }

  Future<void> _savePreferences(
    DemoSchool school,
    StudentPreferences next,
  ) async {
    final key = studentPreferencesKey(school);
    if (!_pendingWrites.add(key)) {
      throw StateError('Preferences are already being saved.');
    }
    try {
      // One JSON value keeps a school's interests and meetup time together.
      // https://pub.dev/packages/shared_preferences#sharedpreferencesasync
      await widget.preferences.setString(key, next.toStorage());
      if (mounted) setState(() => _preferencesBySchool[school.id] = next);
      _noteSync();
    } finally {
      _pendingWrites.remove(key);
    }
  }

  Future<void> _saveCalendar(
    DemoSchool school,
    LocalAccount account,
    ImportedSchoolCalendar? calendar,
  ) async {
    final key = accountCalendarKey(school, account);
    if (!_pendingWrites.add(key)) throw StateError('Calendar is being saved.');
    try {
      await widget.preferences.setString(key, calendar?.toStorage() ?? 'null');
      _stored[key] = calendar?.toStorage() ?? 'null';
      if (mounted) setState(() => _calendarsByAccount[key] = calendar);
    } finally {
      _pendingWrites.remove(key);
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Compass · Local schools',
    debugShowCheckedModeBanner: false,
    builder: !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS
        ? macWindowLayout
        : null,
    theme: localCompassTheme(Brightness.light),
    darkTheme: localCompassTheme(Brightness.dark),
    themeMode: _themeMode,
    home: _restoring
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : Builder(
            builder: (context) {
              final school = _school;
              final account = _account;
              if (school == null || account == null) {
                final receipt = _stored[deletionReceiptKey] as String?;
                return CompassWelcome(
                  deletionStatus: _firebaseEnabled && receipt != null
                      ? DeletionStatus(
                          key: ValueKey(receipt),
                          receipt: receipt,
                          onDismiss: _dismissDeletionReceipt,
                        )
                      : null,
                  onFindSchool: () => _chooseSchool(context),
                  onAdminLogin: _firebaseEnabled
                      ? () => _openAdminLogin(context)
                      : null,
                  onActivateDemo: widget.demoBuild && !_demoActive
                      ? () => _activateDemo(context)
                      : null,
                );
              }
              return CompassScope(
                remote: _remote,
                child: PreviewShell(
                  key: ValueKey(communityStoreKey(school, account)),
                  school: school,
                  onSwitchSchool: () => _chooseSchool(context),
                  themeMode: _themeMode,
                  onChangeTheme: _setTheme,
                  onLogout: _logout,
                  schoolSignInSettings: _remote == null
                      ? null
                      : (_) => SchoolSignInSettings(
                          repository: _registration,
                          schoolId: school.id,
                        ),
                  onRequestDeletion: _remote == null
                      ? null
                      : _finishDeletionRequest,
                  community: _community(school, account),
                  accountEmail: account.email,
                  localPreferences: widget.preferences,
                  initialSaved: _stored,
                  cultureReadIds: _readIdsBySchool[school.id]!,
                  onToggleCultureRead: (id) => _toggleCultureRead(school, id),
                  friendIds: _friendsFor(school, account),
                  onAddFriend: (id) => _addFriend(school, account, id),
                  preferences: _preferencesBySchool[school.id]!,
                  onSavePreferences: (next) => _savePreferences(school, next),
                  calendar:
                      _calendarsByAccount[accountCalendarKey(school, account)],
                  onSaveCalendar: (next) =>
                      _saveCalendar(school, account, next),
                  ucInterest: _ucInterestBySchool[school.id] ?? false,
                  onUcInterestChanged: (value) => _setUcInterest(school, value),
                  completedByRequirement: _completedBySchool[school.id]!,
                  onAdjustRequirementCompleted: (requirement, next) =>
                      _setRequirementCompleted(school, requirement, next),
                ),
              );
            },
          ),
  );
}

class _SchoolPicker extends StatefulWidget {
  const _SchoolPicker({
    required this.loadSchools,
    required this.production,
    required this.currentSchool,
    required this.onSelect,
    this.onRegister,
  });
  final Future<List<DemoSchool>> Function() loadSchools;
  final bool production;
  final DemoSchool? currentSchool;
  final Future<void> Function(DemoSchool) onSelect;
  final Future<void> Function()? onRegister;
  @override
  State<_SchoolPicker> createState() => _SchoolPickerState();
}

class _SchoolPickerState extends State<_SchoolPicker> {
  String _query = '';
  bool _selecting = false;
  late Future<List<DemoSchool>> _schools = widget.loadSchools();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: SafeArea(
      top: false,
      child: FutureBuilder<List<DemoSchool>>(
        future: _schools,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ContentColumn(
              maxWidth: 560,
              children: [
                const Text('Could not load schools.'),
                TextButton(
                  onPressed: _refreshSchools,
                  child: const Text('Try again'),
                ),
              ],
            );
          }
          return _catalog(context, snapshot.data ?? const []);
        },
      ),
    ),
  );

  void _refreshSchools() {
    setState(() {
      _schools = widget.loadSchools();
    });
  }

  Future<void> _register() async {
    try {
      await widget.onRegister!();
      if (mounted) _refreshSchools();
    } catch (_) {
      if (mounted) {
        showAppError(context, 'Could not open school registration.');
      }
    }
  }

  Future<void> _select(DemoSchool school) async {
    if (_selecting) return;
    setState(() => _selecting = true);
    try {
      await widget.onSelect(school);
    } catch (_) {
      if (mounted) showAppError(context, 'Could not open this school.');
    } finally {
      if (mounted) setState(() => _selecting = false);
    }
  }

  Widget _catalog(BuildContext context, List<DemoSchool> schools) {
    final theme = Theme.of(context);
    final secondaryText = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final results =
        schools
            .where(
              (school) => '${school.name} ${school.location}'
                  .toLowerCase()
                  .contains(_query),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    return ContentColumn(
      maxWidth: 560,
      children: [
        Text(
          widget.currentSchool == null ? 'Find your school' : 'Switch school',
          style: theme.textTheme.headlineLarge,
        ),
        const SizedBox(height: 28),
        TextField(
          decoration: const InputDecoration(
            hintText: 'Search schools',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        const SizedBox(height: 32),
        if (results.isEmpty)
          Text(
            widget.production && schools.isEmpty
                ? 'Student sign-in opens after your school is approved.'
                : 'No schools found.',
            textAlign: TextAlign.center,
            style: secondaryText,
          ),
        for (var i = 0; i < results.length; i++) ...[
          if (i == 0 || results[i].name[0] != results[i - 1].name[0])
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 12),
              child: Text(
                results[i].name[0],
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const Divider(),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            leading: SchoolMark(school: results[i], size: 42),
            title: Text(
              results[i].isRegistered
                  ? results[i].name
                  : shortSchoolName(results[i]),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            trailing: results[i].id == widget.currentSchool?.id
                ? Icon(Icons.check_rounded, color: theme.colorScheme.primary)
                : const Icon(Icons.chevron_right),
            onTap: _selecting ? null : () => _select(results[i]),
          ),
        ],
        if (widget.production) ...[
          SizedBox(height: results.isEmpty ? 20 : 32),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Contact your school admin to register your school.',
                    textAlign: TextAlign.center,
                    style: secondaryText,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: widget.onRegister == null ? null : _register,
                    child: const Text('Register'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
