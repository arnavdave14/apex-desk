import 'dart:async';
import '../mock/demo_leaves.dart';
import '../mock/demo_documents.dart';
import '../mock/demo_employees.dart';
import '../mock/demo_attendance.dart';
import '../mock/demo_support.dart';

class FirebaseOptions {
  final String apiKey;
  final String appId;
  final String messagingSenderId;
  final String projectId;
  final String? storageBucket;
  final String? iosBundleId;
  final String? authDomain;
  final String? measurementId;
  const FirebaseOptions({
    required this.apiKey,
    required this.appId,
    required this.messagingSenderId,
    required this.projectId,
    this.storageBucket,
    this.iosBundleId,
    this.authDomain,
    this.measurementId,
  });
}

class Source {
  static const serverAndCache = Source();
  static const server = Source();
  static const cache = Source();
  const Source();
}

class GetOptions {
  final Source source;
  const GetOptions({this.source = Source.serverAndCache});
}

class Timestamp implements Comparable<Timestamp> {
  final DateTime _dt;
  Timestamp(this._dt);
  factory Timestamp.fromDate(DateTime dt) => Timestamp(dt);
  DateTime toDate() => _dt;
  static Timestamp now() => Timestamp(DateTime.now());
  int get millisecondsSinceEpoch => _dt.millisecondsSinceEpoch;

  @override
  int compareTo(Timestamp other) => _dt.compareTo(other._dt);

  @override
  String toString() => _dt.toIso8601String();
}

class FieldValue {
  static dynamic serverTimestamp() => Timestamp.now();
  static dynamic increment(int n) => n;
}

class SetOptions {
  final bool merge;
  const SetOptions({this.merge = false});
}

class DocumentSnapshot {
  final String id;
  final Map<String, dynamic>? _data;
  DocumentSnapshot(this.id, [this._data]);
  Map<String, dynamic> data() => _data ?? {};
  DocumentReference get reference => DocumentReference("stub_id", id);
}

typedef QueryDocumentSnapshot = DocumentSnapshot;
typedef User = StubUser;

class QuerySnapshot {
  final List<DocumentSnapshot> docs;
  QuerySnapshot([this.docs = const []]);
}

class DocumentReference {
  final String path;
  final String id;
  DocumentReference(this.path, [this.id = 'stub_id']);

  CollectionReference collection(String subPath) =>
      CollectionReference('$path/$subPath');

  Future<DocumentSnapshot> get([dynamic options]) async {
    final data = _InMemoryFirestoreStore.instance.getDoc(path, id);
    return DocumentSnapshot(id, data);
  }

  Future<void> set(Map<String, dynamic> data, [dynamic options]) async {
    _InMemoryFirestoreStore.instance.setDoc(path, id, data);
  }

  Future<void> update(Map<String, dynamic> data) async {
    _InMemoryFirestoreStore.instance.updateDoc(path, id, data);
  }

  Future<void> delete() async {
    _InMemoryFirestoreStore.instance.deleteDoc(path, id);
  }

  Stream<DocumentSnapshot> snapshots() {
    return _InMemoryFirestoreStore.instance.watchDoc(path, id);
  }
}

class WriteBatch {
  void set(DocumentReference ref, Map<String, dynamic> data, [dynamic options]) {
    ref.set(data, options);
  }
  void update(DocumentReference ref, Map<String, dynamic> data) {
    ref.update(data);
  }
  void delete(DocumentReference ref) {
    ref.delete();
  }
  Future<void> commit() async {}
}

class CollectionReference {
  final String path;
  final String id;
  final List<QueryFilter> _filters;
  final String? _orderByField;
  final bool _descending;
  final int? _limitCount;

  CollectionReference(
    this.path, [
    this.id = 'stub_id',
    List<QueryFilter>? filters,
    this._orderByField,
    this._descending = false,
    this._limitCount,
  ]) : _filters = filters ?? [];

  CollectionReference collection(String subPath) =>
      CollectionReference('$path/$subPath');

  DocumentReference doc([String? docId]) =>
      DocumentReference(path, docId ?? 'doc_${DateTime.now().millisecondsSinceEpoch}');

  CollectionReference where(
    String field, {
    dynamic isEqualTo,
    dynamic isGreaterThanOrEqualTo,
    dynamic whereIn,
    dynamic arrayContains,
  }) {
    final newFilters = List<QueryFilter>.from(_filters);
    newFilters.add(
      QueryFilter(
        field: field,
        isEqualTo: isEqualTo,
        isGreaterThanOrEqualTo: isGreaterThanOrEqualTo,
        whereIn: whereIn,
        arrayContains: arrayContains,
      ),
    );
    return CollectionReference(
      path,
      id,
      newFilters,
      _orderByField,
      _descending,
      _limitCount,
    );
  }

  CollectionReference orderBy(String field, {bool descending = false}) {
    return CollectionReference(
      path,
      id,
      _filters,
      field,
      descending,
      _limitCount,
    );
  }

  CollectionReference limit(int n) {
    return CollectionReference(
      path,
      id,
      _filters,
      _orderByField,
      _descending,
      n,
    );
  }

  Stream<QuerySnapshot> snapshots() {
    return _InMemoryFirestoreStore.instance.watchCollection(
      path,
      _filters,
      _orderByField,
      _descending,
      _limitCount,
    );
  }

  Future<QuerySnapshot> get([dynamic options]) async {
    return _InMemoryFirestoreStore.instance.getCollection(
      path,
      _filters,
      _orderByField,
      _descending,
      _limitCount,
    );
  }

  Future<DocumentReference> add(Map<String, dynamic> data) async {
    final newId = 'doc_${DateTime.now().millisecondsSinceEpoch}_${_docCounter++}';
    _InMemoryFirestoreStore.instance.setDoc(path, newId, data);
    return DocumentReference(path, newId);
  }

  static int _docCounter = 0;
}

class QueryFilter {
  final String field;
  final dynamic isEqualTo;
  final dynamic isGreaterThanOrEqualTo;
  final dynamic whereIn;
  final dynamic arrayContains;

  QueryFilter({
    required this.field,
    this.isEqualTo,
    this.isGreaterThanOrEqualTo,
    this.whereIn,
    this.arrayContains,
  });

  bool matches(Map<String, dynamic> data) {
    final val = data[field];
    if (isEqualTo != null) {
      if (isEqualTo == 'user_123' ||
          isEqualTo == 'mock_user_123' ||
          isEqualTo == 'EMP001' ||
          isEqualTo == 'emp_001' ||
          isEqualTo == 'mock_employee_uid') {
        if (val == 'user_123' ||
            val == 'mock_user_123' ||
            val == 'EMP001' ||
            val == 'emp_001' ||
            val == 'mock_employee_uid' ||
            val == 'Aarav Sharma') {
          return true;
        }
      }
      if (val != isEqualTo) return false;
    }
    if (isGreaterThanOrEqualTo != null) {
      if (val == null) return false;
      if (val is Comparable && isGreaterThanOrEqualTo is Comparable) {
        if (val.compareTo(isGreaterThanOrEqualTo) < 0) return false;
      }
    }
    if (whereIn != null && whereIn is List) {
      if (!whereIn.contains(val)) return false;
    }
    if (arrayContains != null) {
      if (val is List) {
        if (!val.contains(arrayContains)) return false;
      } else {
        return false;
      }
    }
    return true;
  }
}

class _InMemoryFirestoreStore {
  static final instance = _InMemoryFirestoreStore._init();
  final Map<String, Map<String, Map<String, dynamic>>> _data = {};
  final StreamController<String> _changeController = StreamController<String>.broadcast();

  _InMemoryFirestoreStore._init() {
    _seedInitialData();
  }

  void _seedInitialData() {
    // 1. Leave requests
    final leaveMap = <String, Map<String, dynamic>>{};
    for (final l in DemoLeavesData.leaves) {
      leaveMap[l.id] = {
        'id': l.id,
        'employeeId': l.employeeId,
        'userId': l.employeeId,
        'name': l.employeeName,
        'employeeName': l.employeeName,
        'leaveType': l.leaveType,
        'startDate': Timestamp.fromDate(l.fromDate),
        'endDate': Timestamp.fromDate(l.toDate),
        'fromDate': Timestamp.fromDate(l.fromDate),
        'toDate': Timestamp.fromDate(l.toDate),
        'numberOfDays': l.days,
        'days': l.days,
        'reason': l.reason,
        'status': l.status,
        'appliedDate': Timestamp.fromDate(l.appliedDate),
        'createdAt': Timestamp.fromDate(l.appliedDate),
      };
    }

    // Duplicate Aarav Sharma's specific leave history for all alias IDs
    final aaravLeaves = [
      {
        'id': 'leave_aarav_1',
        'leaveType': 'Casual Leave',
        'fromDate': DateTime(2026, 8, 5),
        'toDate': DateTime(2026, 8, 6),
        'days': 2,
        'reason': 'Personal outstation visit to Ujjain.',
        'status': 'Approved',
        'appliedDate': DateTime(2026, 8, 1),
      },
      {
        'id': 'leave_aarav_2',
        'leaveType': 'Sick Leave',
        'fromDate': DateTime(2026, 7, 12),
        'toDate': DateTime(2026, 7, 12),
        'days': 1,
        'reason': 'Viral fever and rest.',
        'status': 'Approved',
        'appliedDate': DateTime(2026, 7, 11),
      },
      {
        'id': 'leave_aarav_3',
        'leaveType': 'Earned Leave',
        'fromDate': DateTime(2026, 5, 18),
        'toDate': DateTime(2026, 5, 20),
        'days': 3,
        'reason': 'Annual family vacation trip.',
        'status': 'Approved',
        'appliedDate': DateTime(2026, 5, 5),
      },
      {
        'id': 'leave_aarav_4',
        'leaveType': 'Casual Leave',
        'fromDate': DateTime(2026, 8, 20),
        'toDate': DateTime(2026, 8, 21),
        'days': 2,
        'reason': 'Attending sibling graduation ceremony in Bhopal.',
        'status': 'Pending',
        'appliedDate': DateTime(2026, 8, 12),
      },
    ];

    for (final uid in ['user_123', 'mock_user_123', 'EMP001', 'emp_001', 'mock_employee_uid']) {
      for (final al in aaravLeaves) {
        final docKey = "${al['id']}_$uid";
        leaveMap[docKey] = {
          'id': docKey,
          'employeeId': uid,
          'userId': uid,
          'name': 'Aarav Sharma',
          'employeeName': 'Aarav Sharma',
          'leaveType': al['leaveType'],
          'startDate': Timestamp.fromDate(al['fromDate'] as DateTime),
          'endDate': Timestamp.fromDate(al['toDate'] as DateTime),
          'fromDate': Timestamp.fromDate(al['fromDate'] as DateTime),
          'toDate': Timestamp.fromDate(al['toDate'] as DateTime),
          'numberOfDays': al['days'],
          'days': al['days'],
          'reason': al['reason'],
          'status': al['status'],
          'appliedDate': Timestamp.fromDate(al['appliedDate'] as DateTime),
          'createdAt': Timestamp.fromDate(al['appliedDate'] as DateTime),
        };
      }
    }
    _data['leave_requests'] = leaveMap;

    // 2. Documents
    final docMap = <String, Map<String, dynamic>>{};
    for (final d in DemoDocumentsData.documents) {
      docMap[d.id] = {
        'id': d.id,
        'title': d.title,
        'name': d.title,
        'category': d.category,
        'projectId': d.projectId,
        'projectName': d.projectName,
        'uploadedBy': d.uploadedBy,
        'uploadedById': d.uploadedById,
        'fileSize': d.fileSize,
        'fileUrl': d.fileUrl,
        'uploadedAt': Timestamp.fromDate(d.uploadedAt),
        'createdAt': Timestamp.fromDate(d.uploadedAt),
      };
    }
    _data['documents'] = docMap;

    // 3. Badges for all employee UIDs
    final badgeMap = <String, Map<String, dynamic>>{};
    final userIds = ['user_123', 'mock_user_123', 'EMP001', 'emp_001', 'mock_employee_uid', 'admin_001'];
    int badgeIdx = 1;
    for (final uid in userIds) {
      for (final a in DemoAttendanceData.getAchievements()) {
        final bId = 'b_${uid}_${badgeIdx++}';
        badgeMap[bId] = {
          'id': bId,
          'userId': uid,
          'employeeId': uid,
          'title': a.title,
          'description': a.description,
          'iconId': a.icon,
          'dateAssigned': Timestamp.fromDate(a.dateEarned),
        };
      }
    }
    _data['badges'] = badgeMap;

    // 4. Announcements
    final announcementMap = <String, Map<String, dynamic>>{};
    announcementMap['ann_1'] = {
      'id': 'ann_1',
      'title': 'ApexDesk Local Enterprise Desktop Suite Released',
      'description': 'Welcome to ApexDesk Technologies! All employee attendance, tasks, and project sync features are live.',
      'timestamp': Timestamp.now(),
    };
    announcementMap['ann_2'] = {
      'id': 'ann_2',
      'title': 'Q3 Staff Townhall Meeting',
      'description': 'Quarterly company review and product milestone presentation scheduled for Friday at 4 PM in the main conference hall.',
      'timestamp': Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 2))),
    };
    _data['announcements'] = announcementMap;

    // 5. Holidays
    final holidayMap = <String, Map<String, dynamic>>{};
    final now = DateTime.now();
    holidayMap['hol_1'] = {
      'id': 'hol_1',
      'name': 'Independence Day',
      'type': 'National Public Holiday',
      'date': Timestamp.fromDate(DateTime(now.year, 8, 15)),
    };
    holidayMap['hol_2'] = {
      'id': 'hol_2',
      'name': 'Raksha Bandhan',
      'type': 'Public Holiday',
      'date': Timestamp.fromDate(DateTime(now.year, 8, 28)),
    };
    holidayMap['hol_3'] = {
      'id': 'hol_3',
      'name': 'Ganesh Chaturthi',
      'type': 'Public Holiday',
      'date': Timestamp.fromDate(DateTime(now.year, 9, 7)),
    };
    holidayMap['hol_4'] = {
      'id': 'hol_4',
      'name': 'Gandhi Jayanti',
      'type': 'National Public Holiday',
      'date': Timestamp.fromDate(DateTime(now.year, 10, 2)),
    };
    holidayMap['hol_5'] = {
      'id': 'hol_5',
      'name': 'Diwali (Deepavali)',
      'type': 'Festival Holiday',
      'date': Timestamp.fromDate(DateTime(now.year, 11, 1)),
    };
    _data['holidays'] = holidayMap;

    // 6. Users
    final userMap = <String, Map<String, dynamic>>{};
    for (final emp in DemoEmployeeData.employees) {
      userMap[emp.id] = {
        'id': emp.id,
        'empId': emp.id,
        'name': emp.name,
        'email': emp.email,
        'role': emp.role,
        'department': emp.department,
        'status': emp.status,
        'isOnline': emp.status == 'Active',
      };
    }
    _data['users'] = userMap;

    // 7. Chat messages
    final chatMap = <String, Map<String, dynamic>>{};
    for (final msg in DemoSupportData.getSampleChatMessages('chatbot')) {
      chatMap[msg.id] = {
        'id': msg.id,
        'senderId': msg.senderId,
        'senderName': msg.senderName,
        'receiverId': msg.receiverId,
        'text': msg.text,
        'timestamp': Timestamp.fromDate(msg.timestamp),
        'isRead': true,
      };
    }
    _data['chats/chatbot/messages'] = chatMap;
  }

  Map<String, dynamic>? getDoc(String collectionPath, String docId) {
    return _data[collectionPath]?[docId];
  }

  void setDoc(String collectionPath, String docId, Map<String, dynamic> data) {
    _data.putIfAbsent(collectionPath, () => {});
    _data[collectionPath]![docId] = Map<String, dynamic>.from(data)..['id'] = docId;
    _changeController.add(collectionPath);
  }

  void updateDoc(String collectionPath, String docId, Map<String, dynamic> data) {
    if (_data[collectionPath]?.containsKey(docId) == true) {
      _data[collectionPath]![docId]!.addAll(data);
      _changeController.add(collectionPath);
    }
  }

  void deleteDoc(String collectionPath, String docId) {
    if (_data[collectionPath]?.containsKey(docId) == true) {
      _data[collectionPath]!.remove(docId);
      _changeController.add(collectionPath);
    }
  }

  QuerySnapshot getCollection(
    String collectionPath,
    List<QueryFilter> filters,
    String? orderByField,
    bool descending,
    int? limitCount,
  ) {
    final colMap = _data[collectionPath] ?? {};
    var docs = colMap.entries
        .map((e) => DocumentSnapshot(e.key, e.value))
        .where((doc) => filters.every((f) => f.matches(doc.data())))
        .toList();

    if (orderByField != null) {
      docs.sort((a, b) {
        final valA = a.data()[orderByField];
        final valB = b.data()[orderByField];
        if (valA == null && valB == null) return 0;
        if (valA == null) return descending ? 1 : -1;
        if (valB == null) return descending ? -1 : 1;
        if (valA is Comparable && valB is Comparable) {
          final cmp = valA.compareTo(valB);
          return descending ? -cmp : cmp;
        }
        return 0;
      });
    }

    if (limitCount != null && limitCount > 0 && docs.length > limitCount) {
      docs = docs.sublist(0, limitCount);
    }

    return QuerySnapshot(docs);
  }

  Stream<QuerySnapshot> watchCollection(
    String collectionPath,
    List<QueryFilter> filters,
    String? orderByField,
    bool descending,
    int? limitCount,
  ) async* {
    yield getCollection(collectionPath, filters, orderByField, descending, limitCount);

    await for (final changedPath in _changeController.stream) {
      if (changedPath == collectionPath || changedPath.startsWith('$collectionPath/')) {
        yield getCollection(collectionPath, filters, orderByField, descending, limitCount);
      }
    }
  }

  Stream<DocumentSnapshot> watchDoc(String collectionPath, String docId) async* {
    yield DocumentSnapshot(docId, getDoc(collectionPath, docId));

    await for (final changedPath in _changeController.stream) {
      if (changedPath == collectionPath) {
        yield DocumentSnapshot(docId, getDoc(collectionPath, docId));
      }
    }
  }
}

class FirebaseFirestore {
  static final instance = FirebaseFirestore();
  CollectionReference collection(String path) => CollectionReference(path);
  WriteBatch batch() => WriteBatch();
}

class FirebaseStorage {
  static final instance = FirebaseStorage();
  StorageRef ref([String? path]) => StorageRef();
  StorageRef refFromURL(String url) => StorageRef();
}

class StorageRef {
  StorageRef child(String path) => this;
  Future<String> getDownloadURL() async => 'https://assets.apexdesk.io/demo_document.pdf';
  Future<void> delete() async {}
  UploadTask putData(dynamic bytes, [dynamic metadata]) => UploadTask();
  UploadTask putFile(dynamic file, [dynamic metadata]) => UploadTask();
}

class TaskSnapshot {
  StorageRef get ref => StorageRef();
}

class UploadTask {
  TaskSnapshot get snapshot => TaskSnapshot();
  StorageRef get ref => StorageRef();
  Future<void> whenComplete(Function() action) async {
    action();
  }
}

class SettableMetadata {
  final String? contentType;
  final Map<String, String>? customMetadata;
  SettableMetadata({this.contentType, this.customMetadata});
}

class FirebaseAuth {
  static final instance = FirebaseAuth();
  final currentUser = StubUser();
  Stream<StubUser?> authStateChanges() =>
      Stream.value(currentUser).asBroadcastStream();
}

class StubUser {
  final String uid = 'mock_user_123';
  final String? email = 'aarav.sharma@apexdesk.io';
  final String? displayName = 'Aarav Sharma';
}
