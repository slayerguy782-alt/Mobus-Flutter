import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../firebase_options.dart';
import '../models/mobus_models.dart';

class MobusFirebaseService extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  late final FirebaseFirestore _db = FirebaseFirestore.instanceFor(
    app: Firebase.app(),
    databaseId: DefaultFirebaseOptions.firestoreDatabaseId,
  );
  final _uuid = const Uuid();
  final _rand = Random.secure();

  User? firebaseUser;
  UserProfileModel? profile;
  bool loading = true;
  String? authError;
  String? _syncingUid;
  Future<void>? _syncFuture;

  MobusFirebaseService() {
    unawaited(_loadPinLockState());
    _auth.authStateChanges().listen((user) async {
      firebaseUser = user;
      if (user != null) {
        await _syncProfile(user, preferCacheFirst: true);
      } else {
        profile = null;
        _syncingUid = null;
        _syncFuture = null;
      }
      loading = false;
      notifyListeners();
    });
  }

  int _nextId() =>
      (DateTime.now().millisecondsSinceEpoch % 100000000) * 10 + _rand.nextInt(10);

  String _nowIso() => DateTime.now().toUtc().toIso8601String();

  String _fourDigitPin() => (1000 + _rand.nextInt(9000)).toString();

  Future<bool> _isBootstrapAdmin(String uid) async {
    try {
      final adminSnap = await _db
          .collection('admins')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 4));
      return adminSnap.exists;
    } catch (_) {
      return false;
    }
  }

  Future<void> _upgradeBootstrapIfNeeded(
    DocumentReference<Map<String, dynamic>> ref,
    String uid,
    Map<String, dynamic> existing,
  ) async {
    if (existing['primaryRole'] == 'mobuss_super_admin') return;
    final isBootstrap = await _isBootstrapAdmin(uid);
    if (!isBootstrap) return;
    final updated = Map<String, dynamic>.from(existing);
    updated['primaryRole'] = 'mobuss_super_admin';
    updated['active'] = true;
    updated['schoolId'] = updated['schoolId'] ?? 1;
    updated['driverId'] = updated['driverId'] ?? 1;
    updated['ownerId'] = updated['ownerId'] ?? 1;
    updated['updatedAt'] = _nowIso();
    try {
      await ref.set(updated).timeout(const Duration(seconds: 6));
      if (firebaseUser?.uid == uid) {
        profile = UserProfileModel.fromMap(updated);
        notifyListeners();
      }
    } catch (_) {
      // Keep current loaded profile if upgrade write fails offline
    }
  }

  Future<void> _syncProfile(
    User user, {
    bool preferCacheFirst = false,
  }) async {
    if (profile?.uid == user.uid && authError == null) {
      return;
    }
    if (_syncingUid == user.uid && _syncFuture != null) {
      await _syncFuture;
      return;
    }
    _syncingUid = user.uid;
    final future = _performSyncProfile(
      user,
      preferCacheFirst: preferCacheFirst,
    );
    _syncFuture = future;
    try {
      await future;
    } finally {
      if (_syncingUid == user.uid) {
        _syncingUid = null;
        _syncFuture = null;
      }
    }
  }

  Future<void> _performSyncProfile(
    User user, {
    required bool preferCacheFirst,
  }) async {
    try {
      authError = null;
      final ref = _db.collection('users').doc(user.uid);
      final iso = _nowIso();

      // Fast path on app relaunch: show cached profile immediately, then refresh in background
      if (preferCacheFirst && profile == null) {
        try {
          final cached = await ref.get(const GetOptions(source: Source.cache));
          if (cached.exists && cached.data() != null) {
            final existing = Map<String, dynamic>.from(cached.data()!);
            profile = UserProfileModel.fromMap(existing);
            loading = false;
            notifyListeners();
            unawaited(_refreshProfileFromServer(ref, user));
            return;
          }
        } catch (_) {
          // Cache miss — fall through to single server fetch
        }
      }

      final snap = await ref.get().timeout(const Duration(seconds: 10));

      if (!snap.exists || snap.data() == null) {
        final isBootstrap = await _isBootstrapAdmin(user.uid);
        final data = <String, dynamic>{
          'uid': user.uid,
          'email': user.email ?? '${user.uid}@mobus.com',
          'fullName': user.displayName?.trim().isNotEmpty == true
              ? user.displayName!.trim()
              : (user.email ?? 'Utilizador MôBus').split('@').first,
          'phone': '+244 923 000 000',
          'primaryRole': isBootstrap ? 'mobuss_super_admin' : 'parent_guardian',
          'active': true,
          'numericId': isBootstrap ? 1 : _nextId(),
          'schoolId': isBootstrap ? 1 : null,
          'driverId': isBootstrap ? 1 : null,
          'ownerId': isBootstrap ? 1 : null,
          'createdAt': iso,
          'updatedAt': iso,
        };
        await ref.set(data).timeout(const Duration(seconds: 10));
        profile = UserProfileModel.fromMap(data);
      } else {
        final existing = Map<String, dynamic>.from(snap.data()!);
        profile = UserProfileModel.fromMap(existing);
        // Check bootstrap admin upgrade in background so normal logins never wait on it
        if (existing['primaryRole'] != 'mobuss_super_admin') {
          unawaited(_upgradeBootstrapIfNeeded(ref, user.uid, existing));
        }
      }
    } on TimeoutException {
      if (profile == null) {
        authError =
            'Ligação lenta ao servidor. Verifique os dados móveis ou Wi-Fi e tente novamente.';
      }
    } catch (e) {
      if (profile == null) {
        authError = 'Erro ao carregar perfil Firebase: $e';
      }
    }
  }

  Future<void> _refreshProfileFromServer(
    DocumentReference<Map<String, dynamic>> ref,
    User user,
  ) async {
    try {
      final fresh = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      if (firebaseUser?.uid != user.uid) return;
      if (fresh.exists && fresh.data() != null) {
        final data = Map<String, dynamic>.from(fresh.data()!);
        profile = UserProfileModel.fromMap(data);
        notifyListeners();
        if (data['primaryRole'] != 'mobuss_super_admin') {
          unawaited(_upgradeBootstrapIfNeeded(ref, user.uid, data));
        }
      }
    } catch (_) {
      // Keep cached profile while offline or on slow network
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    authError = null;
    notifyListeners();
    final raw = email.trim();
    final identifier = raw.contains('@') ? raw : '${raw.toLowerCase()}@mobus.com';
    try {
      final cred = await _auth
          .signInWithEmailAndPassword(
            email: identifier,
            password: password,
          )
          .timeout(const Duration(seconds: 15));
      if (cred.user != null) {
        firebaseUser = cred.user;
        await _syncProfile(cred.user!, preferCacheFirst: false);
        loading = false;
        notifyListeners();
      }
    } on TimeoutException {
      authError =
          'Tempo esgotado ao iniciar sessão. Verifique a ligação à internet e tente novamente.';
      notifyListeners();
      rethrow;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'operation-not-allowed') {
        authError =
            'Email/Password ainda não está ativado no Firebase Console. Ative em Authentication → Sign-in method.';
      } else {
        authError = e.message ?? 'Credenciais inválidas.';
      }
      notifyListeners();
      rethrow;
    }
  }

  Future<void> sendPasswordResetEmail(String input) async {
    authError = null;
    final raw = input.trim();
    if (raw.isEmpty) {
      throw ArgumentError('Introduza o seu utilizador ou e-mail.');
    }
    final identifier =
        raw.contains('@') ? raw : '${raw.toLowerCase()}@mobus.com';
    await _auth.sendPasswordResetEmail(email: identifier);
  }

  Future<void> signOut() async {
    authError = null;
    _syncingUid = null;
    _syncFuture = null;
    loading = false;
    await _auth.signOut();
    profile = null;
    firebaseUser = null;
    notifyListeners();
  }

  // ---- Real-time Streams ----

  Stream<List<RouteModel>> routesStream() {
    return _db.collection('routes').limit(30).snapshots().map(
          (snap) => snap.docs.map((d) => RouteModel.fromMap(d.data())).toList(),
        );
  }

  Stream<List<TripModel>> tripsStream() {
    return _db.collection('trips').limit(30).snapshots().map(
          (snap) => snap.docs.map((d) => TripModel.fromMap(d.data())).toList(),
        );
  }

  Stream<List<StudentModel>> myStudentsStream() {
    final p = profile;
    if (p == null) return Stream.value([]);
    final query = p.isStaff
        ? _db.collection('students').limit(50)
        : _db
            .collection('students')
            .where('guardianUid', isEqualTo: p.uid)
            .limit(20);
    return query.snapshots().map(
          (snap) =>
              snap.docs.map((d) => StudentModel.fromMap(d.data())).toList(),
        );
  }

  Stream<List<StudentModel>> allStudentsStream({int? schoolId}) {
    Query<Map<String, dynamic>> q = _db.collection('students').limit(100);
    if (schoolId != null) {
      q = _db
          .collection('students')
          .where('schoolId', isEqualTo: schoolId)
          .limit(100);
    }
    return q.snapshots().map(
          (snap) =>
              snap.docs.map((d) => StudentModel.fromMap(d.data())).toList(),
        );
  }

  Stream<List<VehicleModel>> vehiclesStream({int? schoolId}) {
    Query<Map<String, dynamic>> q = _db.collection('vehicles').limit(100);
    if (schoolId != null) {
      q = _db
          .collection('vehicles')
          .where('assignedSchoolId', isEqualTo: schoolId)
          .limit(100);
    }
    return q.snapshots().map(
          (snap) =>
              snap.docs.map((d) => VehicleModel.fromMap(d.data())).toList(),
        );
  }

  Stream<List<DriverModel>> driversStream({int? schoolId}) {
    Query<Map<String, dynamic>> q = _db.collection('drivers').limit(100);
    if (schoolId != null) {
      q = _db
          .collection('drivers')
          .where('employerSchoolId', isEqualTo: schoolId)
          .limit(100);
    }
    return q.snapshots().map(
          (snap) =>
              snap.docs.map((d) => DriverModel.fromMap(d.data())).toList(),
        );
  }

  Stream<List<IncidentModel>> incidentsStream() {
    return _db
        .collection('incidents')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => IncidentModel.fromMap(d.data())).toList());
  }

  Stream<List<InvoiceModel>> invoicesStream({bool ownOnly = false}) {
    final p = profile;
    if (p == null) return Stream.value([]);
    Query<Map<String, dynamic>> q = ownOnly && !p.isStaff
        ? _db
            .collection('invoices')
            .where('guardianUid', isEqualTo: p.uid)
            .limit(30)
        : _db.collection('invoices').limit(50);
    return q.snapshots().map((snap) =>
        snap.docs.map((d) => InvoiceModel.fromMap(d.data())).toList());
  }

  Stream<List<Map<String, dynamic>>> contractRequestsStream() {
    return _db
        .collection('contract_requests')
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  Stream<List<Map<String, dynamic>>> auditLogsStream() {
    return _db
        .collection('audit_logs')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  Stream<PricingConfigModel> pricingStream() {
    return _db
        .collection('pricing_configs')
        .doc('default')
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) {
        return const PricingConfigModel();
      }
      return PricingConfigModel.fromMap(snap.data()!);
    });
  }

  Stream<List<NotificationModel>> notificationsStream() {
    final p = profile;
    if (p == null) return Stream.value([]);
    return _db
        .collection('notifications')
        .where('userUid', isEqualTo: p.uid)
        .limit(40)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => NotificationModel.fromMap(d.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<Map<String, dynamic>?> myOwnerProfileStream() {
    final ownerId = profile?.ownerId;
    if (ownerId == null) return Stream.value(null);
    return _db
        .collection('vehicle_owners')
        .doc('$ownerId')
        .snapshots()
        .map((snap) => snap.data());
  }

  Stream<List<VehicleModel>> myOwnerVehiclesStream() {
    final ownerId = profile?.ownerId;
    if (ownerId == null) return Stream.value([]);
    return _db
        .collection('vehicles')
        .where('ownerId', isEqualTo: ownerId)
        .limit(50)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => VehicleModel.fromMap(d.data())).toList());
  }

  // ---- Parent & Client Actions ----

  Future<void> markNotificationRead(int notificationId) async {
    await _db.collection('notifications').doc('$notificationId').update({
      'readAt': _nowIso(),
    });
  }

  Future<void> markAllNotificationsRead(List<NotificationModel> items) async {
    final unread = items.where((n) => n.isUnread).toList();
    if (unread.isEmpty) return;
    final batch = _db.batch();
    final iso = _nowIso();
    for (final n in unread) {
      batch.update(_db.collection('notifications').doc('${n.id}'), {
        'readAt': iso,
      });
    }
    await batch.commit();
  }

  Future<void> updateMyProfile({
    required String fullName,
    required String phone,
  }) async {
    final p = profile;
    if (p == null) return;
    final trimmedName = fullName.trim();
    final trimmedPhone = phone.trim();
    if (trimmedName.isEmpty) return;
    await _db.collection('users').doc(p.uid).update({
      'fullName': trimmedName,
      'phone': trimmedPhone,
      'updatedAt': _nowIso(),
    });
    profile = UserProfileModel(
      uid: p.uid,
      email: p.email,
      fullName: trimmedName,
      phone: trimmedPhone,
      primaryRole: p.primaryRole,
      active: p.active,
      schoolId: p.schoolId,
      driverId: p.driverId,
      ownerId: p.ownerId,
    );
    notifyListeners();
  }

  Future<void> submitAccountDeletionRequest(String reason) async {
    final p = profile;
    if (p == null) return;
    final id = _nextId();
    final note =
        reason.trim().isEmpty ? 'solicitado na app' : reason.trim();
    final rawSummary = 'Pedido de eliminação de conta: $note';
    final safeSummary =
        rawSummary.length > 500 ? rawSummary.substring(0, 500) : rawSummary;
    await _db.collection('audit_logs').doc('$id').set({
      'id': id,
      'actorUid': p.uid,
      'actorEmail': p.email,
      'actorRole': p.primaryRole,
      'action': 'auth.deletion_requested',
      'targetEntity': 'users',
      'targetId': p.uid,
      'summary': safeSummary,
      'createdAt': _nowIso(),
    });
  }

  Future<String> rotateStudentPin(int studentId) async {
    final newPin = _fourDigitPin();
    await _db.collection('students').doc('$studentId').update({
      'handoverPin': newPin,
      'handoverPinStatus': 'active',
      'handoverPinMasked': '••••',
      'handoverPinRotatedAt': _nowIso(),
    });
    return newPin;
  }

  Future<void> updateStudentPhoto(int studentId, String photoUrl) async {
    final trimmed = photoUrl.trim();
    if (trimmed.isEmpty || trimmed.length > 40000) {
      throw ArgumentError(
        'A imagem é demasiado grande. Escolha uma fotografia mais leve.',
      );
    }
    await _db.collection('students').doc('$studentId').update({
      'photoUrl': trimmed,
    });
  }

  Future<void> markStudentAbsent(int studentId, String reason) async {
    final id = _nextId();
    await _db.collection('attendance_events').doc('$id').set({
      'id': id,
      'eventId': _uuid.v4(),
      'studentId': studentId,
      'actorUid': profile?.uid,
      'eventType': 'absent',
      'verificationResult': 'accepted',
      'occurredAt': _nowIso(),
      'notes': reason,
    });
    await _db.collection('students').doc('$studentId').update({
      'currentJourneyState': 'absent',
      'absentDate': _nowIso().substring(0, 10),
    });
  }

  Future<void> clearStudentAbsence(int studentId) async {
    await _db.collection('students').doc('$studentId').update({
      'currentJourneyState': 'expected',
      'absentDate': null,
    });
  }

  Future<InvoiceModel?> createPaymentIntent({
    required StudentModel student,
    int? amountAoa,
  }) async {
    final p = profile;
    if (p == null) return null;

    PricingConfigModel pricing = const PricingConfigModel();
    try {
      final snap = await _db.collection('pricing_configs').doc('default').get();
      if (snap.exists && snap.data() != null) {
        pricing = PricingConfigModel.fromMap(snap.data()!);
      }
    } catch (_) {
      // Fallback to default Angola pricing config
    }

    final finalAmount = amountAoa ?? pricing.studentMonthlyFeeAoa;
    final id = _nextId();
    final ref =
        '${100 + _rand.nextInt(899)} ${100 + _rand.nextInt(899)} ${100 + _rand.nextInt(899)}';
    final data = <String, dynamic>{
      'id': id,
      'invoiceNumber': 'FT-MB-${DateTime.now().year}-${id % 10000}',
      'schoolId': student.schoolId,
      'guardianUid': p.uid,
      'studentId': student.id,
      'studentName': student.fullName,
      'guardianName': p.fullName,
      'payerType': 'guardian',
      'phone': p.phone,
      'description': 'Transporte escolar – mensalidade',
      'amountAoa': finalAmount,
      'ivaPercent': pricing.ivaPercent,
      'paymentMethod': 'multicaixa_express_entity',
      'paymentEntity': pricing.multicaixaEntityCode,
      'paymentReferencePin': ref,
      'status': 'pending_provider',
      'fiscalStatus': 'proforma_unverified',
      'createdAt': _nowIso(),
    };
    await _db.collection('invoices').doc('$id').set(data);
    return InvoiceModel.fromMap(data);
  }

  // ---- Driver Actions, Offline Queue & Parent Notifications ----

  static const String _offlineQueueKey = 'mobus_driver_offline_queue_v1';
  static const String _pinLockKey = 'mobus_pin_lockout_v1';
  static const int maxPinAttempts = 5;
  final Map<int, int> _failedPinAttempts = {};
  final Map<int, DateTime> _pinLockedUntil = {};

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<void> _loadPinLockState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pinLockKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final attemptsMap = decoded['attempts'];
      final locksMap = decoded['locks'];
      final now = DateTime.now();
      if (attemptsMap is Map) {
        attemptsMap.forEach((k, v) {
          final id = int.tryParse(k.toString());
          if (id != null && v is num) _failedPinAttempts[id] = v.toInt();
        });
      }
      if (locksMap is Map) {
        locksMap.forEach((k, v) {
          final id = int.tryParse(k.toString());
          final until = DateTime.tryParse(v.toString());
          if (id != null && until != null && until.isAfter(now)) {
            _pinLockedUntil[id] = until;
          } else if (id != null) {
            _failedPinAttempts.remove(id);
          }
        });
      }
    } catch (_) {
      // Ignore corrupt local lockout cache
    }
  }

  Future<void> _savePinLockState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        'attempts': _failedPinAttempts.map((k, v) => MapEntry('$k', v)),
        'locks': _pinLockedUntil
            .map((k, v) => MapEntry('$k', v.toIso8601String())),
      };
      await prefs.setString(_pinLockKey, jsonEncode(payload));
    } catch (_) {
      // Non-fatal persistence error
    }
  }

  int remainingPinAttempts(int studentId) =>
      max(0, maxPinAttempts - (_failedPinAttempts[studentId] ?? 0));

  DateTime? getPinLockExpiry(int studentId) {
    final until = _pinLockedUntil[studentId];
    if (until == null) return null;
    if (DateTime.now().isAfter(until)) {
      _pinLockedUntil.remove(studentId);
      _failedPinAttempts.remove(studentId);
      unawaited(_savePinLockState());
      return null;
    }
    return until;
  }

  Future<void> _pushGuardianNotification({
    required String guardianUid,
    required String type,
    required String title,
    required String body,
    int? tripId,
    int? studentId,
  }) async {
    if (guardianUid.trim().isEmpty) return;
    try {
      final id = _nextId();
      await _db.collection('notifications').doc('$id').set({
        'id': id,
        'userUid': guardianUid,
        'type': type,
        'title': title.length > 160 ? title.substring(0, 160) : title,
        'body': body.length > 600 ? body.substring(0, 600) : body,
        'tripId': tripId,
        'studentId': studentId,
        'deliveryStatus': 'in_app_only',
        'createdAt': _nowIso(),
      });
    } catch (_) {
      // Non-fatal notification write
    }
  }

  Future<List<Map<String, dynamic>>> getOfflineQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_offlineQueueKey);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> queueOfflineAttendance({
    required int studentId,
    required String studentName,
    required String eventType,
    int? tripId,
    double? latitude,
    double? longitude,
    String? notes,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = await getOfflineQueue();
    queue.add({
      'eventId': _uuid.v4(),
      'tripId': tripId,
      'studentId': studentId,
      'studentName': studentName,
      'eventType': eventType,
      'occurredAt': _nowIso(),
      'latitude': latitude,
      'longitude': longitude,
      'notes': notes ?? 'Registado offline pelo motorista.',
    });
    await prefs.setString(_offlineQueueKey, jsonEncode(queue));
  }

  Future<int> flushOfflineQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final queue = await getOfflineQueue();
    if (queue.isEmpty) return 0;

    final remaining = <Map<String, dynamic>>[];
    int synced = 0;

    for (final item in queue) {
      try {
        final id = _nextId();
        final studentId = (item['studentId'] as num).toInt();
        final eventType = (item['eventType'] ?? 'boarded').toString();
        await _db.collection('attendance_events').doc('$id').set({
          'id': id,
          'eventId': (item['eventId'] ?? _uuid.v4()).toString(),
          'tripId': (item['tripId'] as num?)?.toInt(),
          'studentId': studentId,
          'actorUid': profile?.uid,
          'eventType': eventType,
          'verificationResult': 'accepted',
          'occurredAt': (item['occurredAt'] ?? _nowIso()).toString(),
          'receivedAt': _nowIso(),
          'latitude': item['latitude'] != null
              ? (item['latitude'] as num).toStringAsFixed(6)
              : null,
          'longitude': item['longitude'] != null
              ? (item['longitude'] as num).toStringAsFixed(6)
              : null,
          'notes': (item['notes'] ?? 'Sincronizado da fila offline.').toString(),
        });
        await _db.collection('students').doc('$studentId').update({
          'currentJourneyState': eventType,
        });
        synced++;
      } catch (_) {
        remaining.add(item);
      }
    }

    await prefs.setString(_offlineQueueKey, jsonEncode(remaining));
    return synced;
  }

  Future<void> markQuickAttendance({
    required StudentModel student,
    required String eventType,
    int? tripId,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final id = _nextId();
      await _db.collection('attendance_events').doc('$id').set({
        'id': id,
        'eventId': _uuid.v4(),
        'tripId': tripId,
        'studentId': student.id,
        'actorUid': profile?.uid,
        'eventType': eventType,
        'verificationResult': 'accepted',
        'occurredAt': _nowIso(),
        'latitude': latitude?.toStringAsFixed(6),
        'longitude': longitude?.toStringAsFixed(6),
        'notes': 'Presença registada pelo motorista.',
      });
      await _db.collection('students').doc('${student.id}').update({
        'currentJourneyState': eventType,
      });
      if (student.guardianUid != null && student.guardianUid!.isNotEmpty) {
        await _pushGuardianNotification(
          guardianUid: student.guardianUid!,
          type: eventType == 'boarded' ? 'boarded' : 'info',
          title: eventType == 'boarded'
              ? 'Embarque registado'
              : 'Estado do aluno atualizado',
          body: '${student.fullName} — estado atualizado para $eventType.',
          tripId: tripId,
          studentId: student.id,
        );
      }
    } catch (_) {
      await queueOfflineAttendance(
        studentId: student.id,
        studentName: student.fullName,
        eventType: eventType,
        tripId: tripId,
        latitude: latitude,
        longitude: longitude,
      );
      rethrow;
    }
  }

  Future<void> updateTripState(
    int tripId,
    String nextState, {
    String? routeCode,
    bool emptyBusSweepVerified = false,
  }) async {
    if (nextState == 'completed' && !emptyBusSweepVerified) {
      throw StateError(
        'Confirme primeiro a vistoria anti-esquecimento (Autocarro Vazio) antes de concluir a viagem.',
      );
    }

    await _db.collection('trips').doc('$tripId').update({
      'state': nextState,
      'updatedAt': _nowIso(),
    });

    if ((nextState == 'in_progress' || nextState == 'return_in_progress') &&
        routeCode != null &&
        routeCode.isNotEmpty) {
      try {
        final studentsSnap = await _db
            .collection('students')
            .where('routeCode', isEqualTo: routeCode)
            .limit(100)
            .get();
        for (final doc in studentsSnap.docs) {
          final data = doc.data();
          final gUid = (data['guardianUid'] ?? '').toString();
          if (gUid.isNotEmpty) {
            await _pushGuardianNotification(
              guardianUid: gUid,
              type: 'trip_started',
              title: nextState == 'return_in_progress'
                  ? 'Regresso escolar iniciado'
                  : 'Autocarro a caminho',
              body:
                  'A rota $routeCode iniciou viagem. Acompanhe no mapa em tempo real.',
              tripId: tripId,
              studentId: (data['id'] as num?)?.toInt(),
            );
          }
        }
      } catch (_) {
        // Non-fatal fanout error
      }
    }
  }

  Future<void> publishTripLocation(int tripId, double lat, double lng) async {
    await _db.collection('trips').doc('$tripId').update({
      'lastLat': lat.toStringAsFixed(6),
      'lastLng': lng.toStringAsFixed(6),
      'lastLocationAt': _nowIso(),
      'gpsStatus': 'live',
      'updatedAt': _nowIso(),
    });
  }

  Future<void> verifyEmptyBusSweep(int tripId) async {
    await _db.collection('trips').doc('$tripId').update({
      'emptyBusSweepVerified': true,
      'emptyBusSweepAt': _nowIso(),
      'updatedAt': _nowIso(),
    });
  }

  Future<void> reportTripDelay(
    int tripId,
    String reason,
    String note, {
    String? routeCode,
    double? latitude,
    double? longitude,
  }) async {
    final patch = <String, dynamic>{
      'state': 'delayed',
      'delayReason': reason,
      'delayNote': note,
      'delayReportedAt': _nowIso(),
      'updatedAt': _nowIso(),
    };
    if (latitude != null && longitude != null) {
      patch['lastLat'] = latitude.toStringAsFixed(6);
      patch['lastLng'] = longitude.toStringAsFixed(6);
      patch['lastLocationAt'] = _nowIso();
      patch['gpsStatus'] = 'live';
    }
    await _db.collection('trips').doc('$tripId').update(patch);

    if (routeCode != null && routeCode.isNotEmpty) {
      try {
        final studentsSnap = await _db
            .collection('students')
            .where('routeCode', isEqualTo: routeCode)
            .limit(100)
            .get();
        for (final doc in studentsSnap.docs) {
          final data = doc.data();
          final gUid = (data['guardianUid'] ?? '').toString();
          if (gUid.isNotEmpty) {
            await _pushGuardianNotification(
              guardianUid: gUid,
              type: 'delay',
              title: 'Atraso na rota $routeCode',
              body:
                  'Motivo: $reason.${note.trim().isNotEmpty ? ' ${note.trim()}' : ''}',
              tripId: tripId,
              studentId: (data['id'] as num?)?.toInt(),
            );
          }
        }
      } catch (_) {
        // Non-fatal fanout error
      }
    }
  }

  Future<bool> validateHandoverPin({
    required StudentModel student,
    required String enteredPin,
    required String phase,
    int? tripId,
  }) async {
    final lockUntil = getPinLockExpiry(student.id);
    if (lockUntil != null) {
      throw StateError(
        'Muitas tentativas falhadas. Aguarde antes de tentar novamente.',
      );
    }

    final expectedPin = (student.handoverPin ?? '').trim();
    final candidatePin = enteredPin.trim();
    final valid = expectedPin.length == 4 &&
        candidatePin.length == 4 &&
        _constantTimeEquals(expectedPin, candidatePin);
    final id = _nextId();
    await _db.collection('attendance_events').doc('$id').set({
      'id': id,
      'eventId': _uuid.v4(),
      'tripId': tripId,
      'studentId': student.id,
      'actorUid': profile?.uid,
      'eventType': valid
          ? (phase == 'boarding' ? 'boarded' : 'handed_over')
          : 'pin_failed',
      'pinPhase': phase,
      'verificationResult': valid ? 'valid' : 'invalid',
      'occurredAt': _nowIso(),
      'notes': valid ? 'PIN validado ($phase).' : 'PIN incorreto.',
    });

    if (valid) {
      _failedPinAttempts.remove(student.id);
      _pinLockedUntil.remove(student.id);
      unawaited(_savePinLockState());
      await _db.collection('students').doc('${student.id}').update({
        'currentJourneyState':
            phase == 'boarding' ? 'boarded' : 'handed_over',
        'handoverPinStatus': phase == 'dropoff' ? 'used' : 'active',
      });
      if (student.guardianUid != null && student.guardianUid!.isNotEmpty) {
        await _pushGuardianNotification(
          guardianUid: student.guardianUid!,
          type: phase == 'boarding' ? 'boarded' : 'handed_over',
          title: phase == 'boarding'
              ? 'Embarque validado'
              : 'Entrega segura confirmada',
          body:
              '${student.fullName} — ${phase == 'boarding' ? 'embarque' : 'entrega'} confirmado via PIN.',
          tripId: tripId,
          studentId: student.id,
        );
      }
    } else {
      final attempts = (_failedPinAttempts[student.id] ?? 0) + 1;
      _failedPinAttempts[student.id] = attempts;
      if (attempts >= maxPinAttempts) {
        _pinLockedUntil[student.id] =
            DateTime.now().add(const Duration(minutes: 2));
      }
      unawaited(_savePinLockState());
      await _db.collection('students').doc('${student.id}').update({
        'currentJourneyState': 'verification_failed',
      });
    }
    return valid;
  }

  Future<void> createIncident({
    required String category,
    required String severity,
    required String description,
    String? routeCode,
    int? tripId,
    double? latitude,
    double? longitude,
  }) async {
    final p = profile;
    if (p == null) return;
    final id = _nextId();
    await _db.collection('incidents').doc('$id').set({
      'id': id,
      'tripId': tripId,
      'schoolId': p.schoolId ?? 1,
      'routeCode': routeCode ?? 'ROTA-A',
      'category': category,
      'severity': severity,
      'description': description,
      'reporterName': p.fullName,
      'reporterRole': p.primaryRole,
      'reporterUid': p.uid,
      'latitude': latitude,
      'longitude': longitude,
      'status': 'new',
      'createdAt': _nowIso(),
      'updatedAt': _nowIso(),
    });
  }

  // ---- School Portal & Admin Actions ----

  Future<String> addStudent({
    required int schoolId,
    required String fullName,
    required String routeCode,
    required String stopName,
    required String guardianName,
    required String guardianPhone,
    String? guardianEmail,
    String? photoUrl,
  }) async {
    final id = _nextId();
    final pin = _fourDigitPin();
    final emailTrim = guardianEmail?.trim().toLowerCase();
    final photoTrim = photoUrl?.trim() ?? '';
    if (photoTrim.length > 40000) {
      throw ArgumentError('A fotografia é demasiado pesada.');
    }
    await _db.collection('students').doc('$id').set({
      'id': id,
      'fullName': fullName.trim(),
      'schoolId': schoolId,
      'routeCode': routeCode.trim().toUpperCase(),
      'stopName': stopName.trim(),
      'shift': 'both',
      'enrollmentStatus': 'active',
      'currentJourneyState': 'expected',
      'pinPolicy': 'both',
      'guardianUid': profile?.uid ?? '',
      'guardianName': guardianName.trim(),
      'guardianPhone': guardianPhone.trim(),
      'guardianEmail': (emailTrim != null && emailTrim.isNotEmpty) ? emailTrim : null,
      'photoUrl': photoTrim.isNotEmpty ? photoTrim : null,
      'handoverPin': pin,
      'handoverPinStatus': 'active',
      'handoverPinMasked': '••••',
      'handoverPinRotatedAt': _nowIso(),
      'createdAt': _nowIso(),
    });
    return pin;
  }

  Future<void> updateStudent({
    required int studentId,
    required String fullName,
    required String routeCode,
    required String stopName,
    required String guardianName,
    required String guardianPhone,
    String? guardianEmail,
    String? photoUrl,
    bool updatePhoto = false,
  }) async {
    final emailTrim = guardianEmail?.trim().toLowerCase() ?? '';
    final patch = <String, dynamic>{
      'fullName': fullName.trim(),
      'routeCode': routeCode.trim().toUpperCase(),
      'stopName': stopName.trim(),
      'guardianName': guardianName.trim(),
      'guardianPhone': guardianPhone.trim(),
      'guardianEmail': emailTrim.isNotEmpty ? emailTrim : null,
    };
    if (updatePhoto) {
      final photoTrim = photoUrl?.trim() ?? '';
      if (photoTrim.length > 40000) {
        throw ArgumentError('A fotografia é demasiado pesada.');
      }
      patch['photoUrl'] = photoTrim.isNotEmpty ? photoTrim : null;
    }
    await _db.collection('students').doc('$studentId').update(patch);
  }

  Stream<List<SchoolModel>> schoolsStream() {
    return _db.collection('schools').limit(50).snapshots().map(
          (snap) => snap.docs.map((d) => SchoolModel.fromMap(d.data())).toList(),
        );
  }

  Stream<List<RouteScheduleModel>> routeSchedulesStream({int? schoolId}) {
    Query<Map<String, dynamic>> q = _db.collection('route_schedules').limit(80);
    if (schoolId != null) {
      q = _db
          .collection('route_schedules')
          .where('schoolId', isEqualTo: schoolId)
          .limit(80);
    }
    return q.snapshots().map((snap) =>
        snap.docs.map((d) => RouteScheduleModel.fromMap(d.data())).toList());
  }

  Stream<List<TransportChangeRequestModel>> changeRequestsStream({
    int? schoolId,
  }) {
    Query<Map<String, dynamic>> q =
        _db.collection('transport_change_requests').limit(80);
    if (schoolId != null) {
      q = _db
          .collection('transport_change_requests')
          .where('schoolId', isEqualTo: schoolId)
          .limit(80);
    }
    return q.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => TransportChangeRequestModel.fromMap(d.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> linkStudentGuardian({
    required int studentId,
    required String guardianName,
    required String guardianPhone,
    required String guardianEmail,
    String? guardianUid,
  }) async {
    final patch = <String, dynamic>{
      'guardianName': guardianName.trim(),
      'guardianPhone': guardianPhone.trim(),
      'guardianEmail': guardianEmail.trim().toLowerCase(),
    };
    if (guardianUid != null && guardianUid.trim().isNotEmpty) {
      patch['guardianUid'] = guardianUid.trim();
    }
    await _db.collection('students').doc('$studentId').update(patch);
  }

  Future<void> addDriver({
    required int schoolId,
    required String fullName,
    required String phone,
    required String licenceNumber,
    String licenceCategory = 'Pesados Profissional D',
    String licenceExpiry = '2028-12-31',
    String? photoUrl,
  }) async {
    final id = _nextId();
    final photoTrim = photoUrl?.trim() ?? '';
    if (photoTrim.length > 40000) {
      throw ArgumentError('A fotografia é demasiado pesada.');
    }
    await _db.collection('drivers').doc('$id').set({
      'id': id,
      'fullName': fullName.trim(),
      'phone': phone.trim(),
      'licenceCategory': licenceCategory.trim(),
      'licenceNumber': licenceNumber.trim(),
      'licenceExpiry': licenceExpiry.trim(),
      'employerType': 'school',
      'employerSchoolId': schoolId,
      'verificationStatus': 'verified',
      'availabilityStatus': 'available',
      'ratingAvg': '5.0',
      'tripsCompleted': 0,
      'monthlyCompensationAoa': 33000,
      'photoUrl': photoTrim.isNotEmpty ? photoTrim : null,
      'createdAt': _nowIso(),
    });
  }

  Future<void> updateDriver({
    required int driverId,
    required String fullName,
    required String phone,
    required String licenceNumber,
    required String licenceCategory,
    required String licenceExpiry,
    String? photoUrl,
    bool updatePhoto = false,
  }) async {
    final patch = <String, dynamic>{
      'fullName': fullName.trim(),
      'phone': phone.trim(),
      'licenceNumber': licenceNumber.trim(),
      'licenceCategory': licenceCategory.trim(),
      'licenceExpiry': licenceExpiry.trim(),
    };
    String? normalizedPhoto;
    if (updatePhoto) {
      final photoTrim = photoUrl?.trim() ?? '';
      if (photoTrim.length > 40000) {
        throw ArgumentError('A fotografia é demasiado pesada.');
      }
      normalizedPhoto = photoTrim.isNotEmpty ? photoTrim : null;
      patch['photoUrl'] = normalizedPhoto;
    }
    await _db.collection('drivers').doc('$driverId').update(patch);

    if (updatePhoto) {
      try {
        final vehSnap = await _db
            .collection('vehicles')
            .where('assignedDriverId', isEqualTo: driverId)
            .limit(20)
            .get();
        final routeCodes = vehSnap.docs
            .map((d) => (d.data()['routeCode'] ?? '').toString().trim().toUpperCase())
            .where((rc) => rc.isNotEmpty)
            .toSet();
        for (final rc in routeCodes) {
          final stuSnap = await _db
              .collection('students')
              .where('routeCode', isEqualTo: rc)
              .limit(100)
              .get();
          for (final sd in stuSnap.docs) {
            await sd.reference.update({'assignedDriverPhotoUrl': normalizedPhoto});
          }
        }
        if (profile?.isStaff == true) {
          final tripSnap = await _db
              .collection('trips')
              .where('driverId', isEqualTo: driverId)
              .limit(40)
              .get();
          for (final td in tripSnap.docs) {
            await td.reference.update({'driverPhotoUrl': normalizedPhoto});
          }
        }
      } catch (_) {
        // Best-effort denormalization sync
      }
    }
  }

  Future<void> updateDriverStatus({
    required int driverId,
    String? verificationStatus,
    String? availabilityStatus,
  }) async {
    final patch = <String, dynamic>{};
    if (verificationStatus != null) {
      patch['verificationStatus'] = verificationStatus;
      if (verificationStatus == 'suspended') {
        patch['availabilityStatus'] = 'off_duty';
      }
    }
    if (availabilityStatus != null) {
      patch['availabilityStatus'] = availabilityStatus;
    }
    if (patch.isEmpty) return;
    await _db.collection('drivers').doc('$driverId').update(patch);
  }

  Future<void> addVehicle({
    required int schoolId,
    required int fleetNumber,
    required String plate,
    required int capacity,
    String? routeCode,
    int? assignedDriverId,
    String insuranceProvider = 'ENSA Seguros de Angola',
    String dnvtExpiry = '2028-06-30',
  }) async {
    final id = _nextId();
    await _db.collection('vehicles').doc('$id').set({
      'id': id,
      'fleetNumber': fleetNumber,
      'plate': plate.trim().toUpperCase(),
      'ownershipType': 'school_owned',
      'assignedSchoolId': schoolId,
      'assignedDriverId': assignedDriverId,
      'routeCode': (routeCode != null && routeCode.trim().isNotEmpty)
          ? routeCode.trim().toUpperCase()
          : 'ROTA-A',
      'capacity': capacity.clamp(1, 120),
      'status': assignedDriverId != null ? 'assigned' : 'available',
      'fuelPercent': 100,
      'dnvtExpiry': dnvtExpiry.trim(),
      'dnvtStatus': 'valid',
      'insuranceProvider': insuranceProvider.trim(),
      'insuranceStatus': 'valid',
      'verificationStatus': 'verified',
      'createdAt': _nowIso(),
    });
  }

  Future<void> updateVehicleStatus({
    required int vehicleId,
    required String status,
  }) async {
    await _db.collection('vehicles').doc('$vehicleId').update({
      'status': status,
    });
  }

  Future<void> assignVehicleToRoute({
    required int vehicleId,
    required String routeCode,
    String? routeName,
    int? driverId,
  }) async {
    await _db.collection('vehicles').doc('$vehicleId').update({
      'routeCode': routeCode.trim().toUpperCase(),
      'routeName': (routeName ?? routeCode).trim(),
      'assignedDriverId': driverId,
      'status': 'assigned',
    });
  }

  Future<void> addRouteSchedule({
    required int schoolId,
    required String routeCode,
    String? routeName,
    int? vehicleId,
    int? driverId,
    required String daysOfWeek,
    required String shiftType,
    required String departureTime,
    required String arrivalTime,
    String? notes,
  }) async {
    final id = _nextId();
    final iso = _nowIso();
    await _db.collection('route_schedules').doc('$id').set({
      'id': id,
      'schoolId': schoolId,
      'vehicleId': vehicleId,
      'driverId': driverId,
      'routeCode': routeCode.trim().toUpperCase(),
      'routeName': (routeName ?? routeCode).trim(),
      'daysOfWeek': daysOfWeek.trim(),
      'shiftType': shiftType == 'afternoon' ? 'afternoon' : 'morning',
      'departureTime': departureTime.trim(),
      'arrivalTime': arrivalTime.trim(),
      'active': true,
      'notes': (notes != null && notes.trim().isNotEmpty)
          ? (notes.trim().length > 500
              ? notes.trim().substring(0, 500)
              : notes.trim())
          : null,
      'createdByUid': profile?.uid,
      'createdAt': iso,
      'updatedAt': iso,
    });
  }

  Future<void> toggleRouteScheduleActive(int scheduleId, bool active) async {
    await _db.collection('route_schedules').doc('$scheduleId').update({
      'active': active,
      'updatedAt': _nowIso(),
    });
  }

  Future<void> deleteRouteSchedule(int scheduleId) async {
    await _db.collection('route_schedules').doc('$scheduleId').delete();
  }

  Future<void> submitChangeRequest({
    required int schoolId,
    required String requestType,
    required String title,
    required String details,
  }) async {
    final p = profile;
    if (p == null) return;
    final id = _nextId();
    final safeTitle = title.trim();
    final safeDetails = details.trim();
    await _db.collection('transport_change_requests').doc('$id').set({
      'id': id,
      'schoolId': schoolId,
      'requestedByUid': p.uid,
      'requestedByName': p.fullName,
      'requestType': requestType,
      'title': safeTitle.length > 180 ? safeTitle.substring(0, 180) : safeTitle,
      'details':
          safeDetails.length > 1000 ? safeDetails.substring(0, 1000) : safeDetails,
      'status': 'pending',
      'createdAt': _nowIso(),
    });
  }

  Future<void> updateIncidentStatus(int incidentId, String status) async {
    await _db.collection('incidents').doc('$incidentId').update({
      'status': status,
      'updatedAt': _nowIso(),
    });
  }

  Future<void> reconcileInvoice(int invoiceId) async {
    await _db.collection('invoices').doc('$invoiceId').update({
      'status': 'confirmed',
      'confirmedAt': _nowIso(),
      'providerReference': 'MCX-${DateTime.now().millisecondsSinceEpoch}',
    });
  }

  Future<void> updateContractRequestStatus(int requestId, String status) async {
    await _db.collection('contract_requests').doc('$requestId').update({
      'status': status,
      'reviewedByUid': profile?.uid,
    });
    await writeAuditLog(
      action: 'contract_request.status_updated',
      targetEntity: 'contract_requests',
      targetId: '$requestId',
      summary: 'Estado do pedido de contrato atualizado para $status.',
    );
  }

  Future<void> updateTransportChangeRequestStatus(
    int requestId,
    String status, {
    String? reviewNotes,
  }) async {
    final patch = <String, dynamic>{
      'status': status,
      'reviewedByUid': profile?.uid,
    };
    if (reviewNotes != null && reviewNotes.trim().isNotEmpty) {
      final safe = reviewNotes.trim();
      patch['reviewNotes'] = safe.length > 500 ? safe.substring(0, 500) : safe;
    }
    await _db
        .collection('transport_change_requests')
        .doc('$requestId')
        .update(patch);
    await writeAuditLog(
      action: 'transport_request.reviewed',
      targetEntity: 'transport_change_requests',
      targetId: '$requestId',
      summary: 'Pedido escolar #$requestId atualizado para $status.',
    );
  }

  Future<void> resolveIncident(
    int incidentId,
    String status, {
    String? resolutionNotes,
  }) async {
    final patch = <String, dynamic>{
      'status': status,
      'updatedAt': _nowIso(),
    };
    if (resolutionNotes != null && resolutionNotes.trim().isNotEmpty) {
      final safe = resolutionNotes.trim();
      patch['resolutionNotes'] =
          safe.length > 600 ? safe.substring(0, 600) : safe;
    }
    await _db.collection('incidents').doc('$incidentId').update(patch);
    await writeAuditLog(
      action: 'incident.status_updated',
      targetEntity: 'incidents',
      targetId: '$incidentId',
      summary: 'Ocorrência #$incidentId atualizada para $status.',
    );
  }

  Future<void> addSchool({
    required String name,
    required String municipality,
    String? address,
    String? contactName,
    String? contactPhone,
    String? contactEmail,
    String status = 'active',
  }) async {
    final id = _nextId();
    await _db.collection('schools').doc('$id').set({
      'id': id,
      'name': name.trim(),
      'municipality': municipality.trim(),
      'province': 'Luanda',
      'address': address?.trim().isNotEmpty == true ? address!.trim() : null,
      'contactName':
          contactName?.trim().isNotEmpty == true ? contactName!.trim() : null,
      'contactPhone':
          contactPhone?.trim().isNotEmpty == true ? contactPhone!.trim() : null,
      'contactEmail':
          contactEmail?.trim().isNotEmpty == true ? contactEmail!.trim() : null,
      'status': status,
      'createdAt': _nowIso(),
    });
    await writeAuditLog(
      action: 'school.created',
      targetEntity: 'schools',
      targetId: '$id',
      summary: 'Escola "${name.trim()}" ($municipality) registada.',
    );
  }

  Future<void> updatePricingConfig(PricingConfigModel pricing) async {
    await _db.collection('pricing_configs').doc('default').set({
      'studentMonthlyFeeAoa': pricing.studentMonthlyFeeAoa,
      'driverMonthlyFeeAoa': pricing.driverMonthlyFeeAoa,
      'ivaPercent': pricing.ivaPercent.clamp(0, 50),
      'companyName': pricing.companyName.trim(),
      'companyNif': pricing.companyNif.trim(),
      'companyAddress': pricing.companyAddress.trim(),
      'multicaixaEntityCode': pricing.multicaixaEntityCode.trim(),
      'updatedByUid': profile?.uid,
      'updatedAt': _nowIso(),
    }, SetOptions(merge: true));
    await writeAuditLog(
      action: 'pricing.updated',
      targetEntity: 'pricing_configs',
      targetId: 'default',
      summary:
          'Tarifário atualizado: Aluno ${pricing.studentMonthlyFeeAoa} Kz, IVA ${pricing.ivaPercent}%, Entidade ${pricing.multicaixaEntityCode}.',
    );
  }

  Stream<List<UserProfileModel>> usersStream() {
    return _db.collection('users').limit(100).snapshots().map(
          (snap) => snap.docs
              .map((d) => UserProfileModel.fromMap(d.data()))
              .toList(),
        );
  }

  Future<void> updateUserRole({
    required String uid,
    required String primaryRole,
    bool? active,
    int? schoolId,
    int? driverId,
    int? ownerId,
  }) async {
    final patch = <String, dynamic>{
      'primaryRole': primaryRole,
      'updatedAt': _nowIso(),
    };
    if (active != null) patch['active'] = active;
    if (schoolId != null) patch['schoolId'] = schoolId;
    if (driverId != null) patch['driverId'] = driverId;
    if (ownerId != null) patch['ownerId'] = ownerId;
    await _db.collection('users').doc(uid).update(patch);
    await writeAuditLog(
      action: 'user.role_updated',
      targetEntity: 'users',
      targetId: uid,
      summary: 'Papel do utilizador $uid alterado para $primaryRole.',
    );
  }

  Future<void> writeAuditLog({
    required String action,
    required String targetEntity,
    String? targetId,
    required String summary,
  }) async {
    final p = profile;
    if (p == null) return;
    try {
      final id = _nextId();
      final safeSummary =
          summary.length > 500 ? summary.substring(0, 500) : summary;
      await _db.collection('audit_logs').doc('$id').set({
        'id': id,
        'actorUid': p.uid,
        'actorEmail': p.email,
        'actorRole': p.primaryRole,
        'action': action,
        'targetEntity': targetEntity,
        'targetId': targetId,
        'summary': safeSummary,
        'createdAt': _nowIso(),
      });
    } catch (_) {
      // Non-fatal audit write
    }
  }

  // ---- Live Walkie-Talkie Messages (per route) ----

  Stream<List<RouteMessageModel>> routeMessagesStream(String routeCode) {
    final code = routeCode.trim().toUpperCase();
    if (code.isEmpty) return Stream.value([]);
    return _db
        .collection('route_messages')
        .where('routeCode', isEqualTo: code)
        .limit(40)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => RouteMessageModel.fromMap(d.data()))
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return list;
    });
  }

  Future<void> sendRouteMessage({
    required String routeCode,
    required String text,
    required bool fromDriver,
    int? tripId,
    int? schoolId,
  }) async {
    final p = profile;
    if (p == null) return;
    final clean = text.trim();
    if (clean.isEmpty) return;
    final id = _nextId();
    final safeText = clean.length > 300 ? clean.substring(0, 300) : clean;
    final code = routeCode.trim().toUpperCase();
    final safeCode = code.length < 2 ? 'ROTA' : (code.length > 32 ? code.substring(0, 32) : code);
    final payload = <String, dynamic>{
      'id': id,
      'routeCode': safeCode,
      'senderUid': p.uid,
      'senderName': p.fullName,
      'senderRole': p.primaryRole,
      'fromDriver': fromDriver,
      'text': safeText,
      'createdAt': _nowIso(),
    };
    if (tripId != null) payload['tripId'] = tripId;
    if (schoolId != null) payload['schoolId'] = schoolId;
    await _db.collection('route_messages').doc('$id').set(payload);
  }

  // ---- Live Waze Road Hazards (per route) ----

  Stream<List<RoadHazardModel>> roadHazardsStream(String routeCode) {
    final code = routeCode.trim().toUpperCase();
    if (code.isEmpty) return Stream.value([]);
    return _db
        .collection('road_hazards')
        .where('routeCode', isEqualTo: code)
        .limit(20)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => RoadHazardModel.fromMap(d.data()))
          .where((h) => h.active)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> reportRoadHazard({
    required String routeCode,
    required String label,
    int? tripId,
    int? schoolId,
    double? latitude,
    double? longitude,
  }) async {
    final p = profile;
    if (p == null) return;
    final id = _nextId();
    final code = routeCode.trim().toUpperCase();
    final safeCode = code.length < 2 ? 'ROTA' : (code.length > 32 ? code.substring(0, 32) : code);
    final payload = <String, dynamic>{
      'id': id,
      'routeCode': safeCode,
      'label': label,
      'reportedByUid': p.uid,
      'reportedByName': p.fullName,
      'active': true,
      'createdAt': _nowIso(),
    };
    if (tripId != null) payload['tripId'] = tripId;
    if (schoolId != null) payload['schoolId'] = schoolId;
    if (latitude != null) payload['latitude'] = latitude;
    if (longitude != null) payload['longitude'] = longitude;
    await _db.collection('road_hazards').doc('$id').set(payload);
  }

  Future<void> clearRoadHazard(int hazardId) async {
    await _db.collection('road_hazards').doc('$hazardId').update({
      'active': false,
      'clearedAt': _nowIso(),
    });
  }

  // ---- Live Fuel Logs ----

  Stream<List<FuelLogModel>> fuelLogsStream() {
    final p = profile;
    if (p == null) return Stream.value([]);
    Query<Map<String, dynamic>> q = p.isStaff
        ? _db.collection('fuel_logs').limit(30)
        : p.primaryRole == 'school_admin' && p.schoolId != null
            ? _db
                .collection('fuel_logs')
                .where('schoolId', isEqualTo: p.schoolId)
                .limit(30)
            : _db
                .collection('fuel_logs')
                .where('loggedByUid', isEqualTo: p.uid)
                .limit(30);
    return q.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => FuelLogModel.fromMap(d.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> logFuel({
    required String routeCode,
    required double liters,
    String station = 'Posto Pumangol',
    int? vehicleId,
    int? fleetNumber,
    int? schoolId,
    String? notes,
  }) async {
    final p = profile;
    if (p == null) return;
    final clamped = liters.clamp(1.0, 500.0);
    final id = _nextId();
    final code = routeCode.trim().toUpperCase();
    final safeCode = code.length < 2 ? 'ROTA' : (code.length > 32 ? code.substring(0, 32) : code);
    final payload = <String, dynamic>{
      'id': id,
      'routeCode': safeCode,
      'liters': clamped,
      'station': station.trim().length > 120
          ? station.trim().substring(0, 120)
          : station.trim(),
      'loggedByUid': p.uid,
      'loggedByName': p.fullName,
      'createdAt': _nowIso(),
    };
    if (vehicleId != null) payload['vehicleId'] = vehicleId;
    if (fleetNumber != null) payload['fleetNumber'] = fleetNumber;
    if (schoolId != null) payload['schoolId'] = schoolId;
    if (notes != null && notes.trim().isNotEmpty) {
      final n = notes.trim();
      payload['notes'] = n.length > 300 ? n.substring(0, 300) : n;
    }
    await _db.collection('fuel_logs').doc('$id').set(payload);
  }
}

