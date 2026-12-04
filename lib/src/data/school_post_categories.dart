import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SchoolPostCategory {
  const SchoolPostCategory(this.id, this.name);

  final String id, name;
}

abstract interface class SchoolPostCategories {
  Stream<List<SchoolPostCategory>> watch();
  Future<bool> canManage();
  Future<void> save(String name, {String? id});
  Future<void> remove(String id);
}

class FirebaseSchoolPostCategories implements SchoolPostCategories {
  const FirebaseSchoolPostCategories({
    required this.firestore,
    required this.schoolId,
    required this.mayManage,
  });

  final FirebaseFirestore firestore;
  final String schoolId;
  final Future<bool> Function() mayManage;

  @override
  Future<bool> canManage() => mayManage();

  CollectionReference<Map<String, dynamic>> get _collection =>
      firestore.collection('schools/$schoolId/postCategories');

  @override
  Stream<List<SchoolPostCategory>> watch() => _collection
      .orderBy('name')
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            if (doc.data()['active'] == true)
              SchoolPostCategory(doc.id, doc.data()['name'] as String),
        ],
      );

  @override
  Future<void> save(String name, {String? id}) => _collection.doc(id).set({
    'name': _categoryName(name),
    'active': true,
    'updatedAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> remove(String id) => _collection.doc(id).update({
    'active': false,
    'updatedAt': FieldValue.serverTimestamp(),
  });
}

List<SchoolPostCategory> demoPostCategories(String schoolId) =>
    switch (schoolId) {
      'alderline' => const [
        SchoolPostCategory('campus-life', 'Campus life'),
        SchoolPostCategory('after-school', 'After school'),
      ],
      _ => const [
        SchoolPostCategory('campus-life', 'Around Cedarbrook'),
        SchoolPostCategory('after-school', 'Activities'),
      ],
    };

class DemoSchoolPostCategories implements SchoolPostCategories {
  DemoSchoolPostCategories(this.preferences, this.schoolId, this._allowed);

  final SharedPreferencesAsync preferences;
  final String schoolId;
  final bool Function() _allowed;
  final _changed = StreamController<void>.broadcast();
  Future<void> _writing = Future.value();
  String get _key => 'compass.preview.$schoolId.postCategories';

  Future<List<SchoolPostCategory>> _read() async {
    final raw = await preferences.getString(_key);
    if (raw == null) return demoPostCategories(schoolId);
    final names = jsonDecode(raw) as Map<String, dynamic>;
    return [
      for (final entry in names.entries)
        SchoolPostCategory(entry.key, entry.value as String),
    ];
  }

  @override
  Stream<List<SchoolPostCategory>> watch() =>
      Stream<void>.multi((events) {
        events.add(null);
        final subscription = _changed.stream.listen((_) => events.add(null));
        events.onCancel = subscription.cancel;
      }).asyncMap(
        (_) async =>
            (await _read()).toList()..sort((a, b) => a.name.compareTo(b.name)),
      );

  @override
  Future<bool> canManage() async => _allowed();

  Future<void> _modify(void Function(Map<String, String>) change) {
    final write = _writing.then((_) async {
      if (!_allowed()) {
        throw StateError('Only school administrators can edit categories.');
      }
      final current = {
        for (final category in await _read()) category.id: category.name,
      };
      change(current);
      await preferences.setString(_key, jsonEncode(current));
      if (!_changed.isClosed) _changed.add(null);
    });
    _writing = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }

  @override
  Future<void> save(String name, {String? id}) => _modify((current) {
    current[id ?? DateTime.now().microsecondsSinceEpoch.toString()] =
        _categoryName(name);
  });

  @override
  Future<void> remove(String id) => _modify((current) => current.remove(id));

  void dispose() => unawaited(_changed.close());
}

String _categoryName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || trimmed.length > 40) {
    throw ArgumentError('Use a category name between 1 and 40 characters.');
  }
  return trimmed;
}
