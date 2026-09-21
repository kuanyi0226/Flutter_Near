import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';

import '../crash_reporting_service.dart';

const int wikiPageSize = 10;
const int wikiTitleMaximumLength = 80;
const int wikiBodyMaximumLength = 8000;
const int wikiCommentMaximumLength = 280;

const List<String> wikiCategoryIds = <String>[
  '設施與空間',
  '站點規範',
  '站點歷史',
  '站點傳說',
  '站點生活',
  '其他',
];

String normalizeWikiSearchText(String value) {
  return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
}

String wikiSearchKeywordHash(String value) {
  final normalized = normalizeWikiSearchText(value);
  return sha256.convert(utf8.encode(normalized)).toString().substring(0, 16);
}

DateTime? _dateTimeFrom(dynamic value) {
  return value is Timestamp ? value.toDate() : null;
}

int _safeInt(dynamic value) => value is num ? value.toInt() : 0;

class WikiComment {
  final String commentId;
  final String authorUid;
  final String authorName;
  final String body;
  final DateTime? createdAt;
  final String status;

  const WikiComment({
    required this.commentId,
    required this.authorUid,
    required this.authorName,
    required this.body,
    required this.createdAt,
    required this.status,
  });

  factory WikiComment.fromMap(Map<String, dynamic> data) {
    return WikiComment(
      commentId: data['commentId'] as String? ?? '',
      authorUid: data['authorUid'] as String? ?? '',
      authorName: (data['authorName'] as String?)?.trim().isNotEmpty == true
          ? (data['authorName'] as String).trim()
          : '過客',
      body: data['body'] as String? ?? '',
      createdAt: _dateTimeFrom(data['createdAt']),
      status: data['status'] as String? ?? '',
    );
  }
}

class WikiArticle {
  final String wikiId;
  final String title;
  final String body;
  final String categoryId;
  final String status;
  final String createdBy;
  final DateTime? createdAt;
  final String updatedBy;
  final DateTime? updatedAt;
  final int currentVersion;
  final List<WikiComment> comments;
  final int usefulCount;
  final int notHelpfulCount;
  final List<int> historyYears;

  const WikiArticle({
    required this.wikiId,
    required this.title,
    required this.body,
    required this.categoryId,
    required this.status,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
    required this.currentVersion,
    required this.comments,
    required this.usefulCount,
    required this.notHelpfulCount,
    required this.historyYears,
  });

  factory WikiArticle.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    return WikiArticle.fromMap(
      document.id,
      document.data() ?? const <String, dynamic>{},
    );
  }

  factory WikiArticle.fromMap(String wikiId, Map<String, dynamic> data) {
    final rawComments = data['comments'] as List? ?? const <dynamic>[];
    final comments = rawComments
        .whereType<Map>()
        .map((value) => WikiComment.fromMap(Map<String, dynamic>.from(value)))
        .where(
          (comment) =>
              comment.commentId.isNotEmpty && comment.status == 'published',
        )
        .toList(growable: false);
    final historyYears =
        (data['historyYears'] as List? ?? const <dynamic>[])
            .whereType<num>()
            .map((value) => value.toInt())
            .where((value) => value >= 2000 && value <= 2100)
            .toSet()
            .toList()
          ..sort();

    return WikiArticle(
      wikiId: wikiId,
      title: data['title'] as String? ?? '未命名 Wiki',
      body: data['body'] as String? ?? '',
      categoryId: data['categoryId'] as String? ?? '其他',
      status: data['status'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
      createdAt: _dateTimeFrom(data['createdAt']),
      updatedBy: data['updatedBy'] as String? ?? '',
      updatedAt: _dateTimeFrom(data['updatedAt']),
      currentVersion: _safeInt(data['currentVersion']),
      comments: comments,
      usefulCount: _safeInt(data['usefulCount']),
      notHelpfulCount: _safeInt(data['notHelpfulCount']),
      historyYears: historyYears,
    );
  }
}

class WikiRevision {
  final int version;
  final int parentVersion;
  final String body;
  final String editorUid;
  final String editSummary;
  final DateTime? createdAt;
  final String bodyHash;
  final int? restoredFromVersion;

  const WikiRevision({
    required this.version,
    required this.parentVersion,
    required this.body,
    required this.editorUid,
    required this.editSummary,
    required this.createdAt,
    required this.bodyHash,
    required this.restoredFromVersion,
  });

  factory WikiRevision.fromMap(Map<String, dynamic> data) {
    final restored = data['restoredFromVersion'];
    return WikiRevision(
      version: _safeInt(data['version']),
      parentVersion: _safeInt(data['parentVersion']),
      body: data['body'] as String? ?? '',
      editorUid: data['editorUid'] as String? ?? '',
      editSummary: data['editSummary'] as String? ?? '',
      createdAt: _dateTimeFrom(data['createdAt']),
      bodyHash: data['bodyHash'] as String? ?? '',
      restoredFromVersion: restored is num ? restored.toInt() : null,
    );
  }
}

class WikiPage {
  final List<WikiArticle> articles;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;

  const WikiPage({
    required this.articles,
    required this.cursor,
    required this.hasMore,
  });
}

class WikiReactionResult {
  final String reaction;
  final int usefulCount;
  final int notHelpfulCount;
  final bool changed;

  const WikiReactionResult({
    required this.reaction,
    required this.usefulCount,
    required this.notHelpfulCount,
    required this.changed,
  });
}

class WikiService {
  static final Map<String, String> _reactionCache = <String, String>{};

  final String stationId;
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  WikiService({
    required this.stationId,
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _functions = functions ?? FirebaseFunctions.instance;

  CollectionReference<Map<String, dynamic>> get _wikiCollection =>
      _firestore.collection('stations').doc(stationId).collection('wiki');

  Future<WikiPage> loadLatestPage({
    String? categoryId,
    String? searchText,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) async {
    return CrashReportingService.runBoundary<WikiPage>(
      feature: 'station_wiki',
      operation: 'load_page',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        Query<Map<String, dynamic>> query = _wikiCollection
            .where('status', isEqualTo: 'published')
            .where('deleted', isEqualTo: false);
        if (categoryId != null) {
          query = query.where('categoryId', isEqualTo: categoryId);
        }
        final keyword = normalizeWikiSearchText(searchText ?? '');
        if (keyword.isNotEmpty) {
          query = query
              .where(
                'searchKeywordHashes',
                arrayContains: wikiSearchKeywordHash(keyword),
              )
              .limit(wikiPageSize);
        } else {
          query = query
              .orderBy('updatedAt', descending: true)
              .limit(wikiPageSize);
        }
        if (startAfter != null) query = query.startAfterDocument(startAfter);

        final snapshot = await query.get();
        final articles = snapshot.docs
            .map(WikiArticle.fromDocument)
            .toList(growable: false);
        return WikiPage(
          articles: articles,
          cursor: snapshot.docs.isEmpty ? startAfter : snapshot.docs.last,
          hasMore: snapshot.docs.length == wikiPageSize,
        );
      },
    );
  }

  Future<List<WikiArticle>> loadPopular() async {
    return CrashReportingService.runBoundary<List<WikiArticle>>(
      feature: 'station_wiki',
      operation: 'load_popular',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        final snapshot = await _wikiCollection
            .where('status', isEqualTo: 'published')
            .where('deleted', isEqualTo: false)
            .orderBy('usefulCount', descending: true)
            .orderBy('updatedAt', descending: true)
            .limit(3)
            .get();
        return snapshot.docs
            .map(WikiArticle.fromDocument)
            .toList(growable: false);
      },
    );
  }

  Future<WikiArticle> getArticle(String wikiId) async {
    return CrashReportingService.runBoundary<WikiArticle>(
      feature: 'station_wiki',
      operation: 'get_article',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        final snapshot = await _wikiCollection.doc(wikiId).get();
        final data = snapshot.data();
        if (!snapshot.exists || data == null || data['deleted'] == true) {
          throw StateError('找不到這篇 Wiki');
        }
        return WikiArticle.fromMap(snapshot.id, data);
      },
    );
  }

  Future<List<WikiRevision>> getHistory(String wikiId, int year) async {
    return CrashReportingService.runBoundary<List<WikiRevision>>(
      feature: 'station_wiki',
      operation: 'get_history',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        final snapshot = await _wikiCollection
            .doc(wikiId)
            .collection('history')
            .doc(year.toString())
            .get();
        final data = snapshot.data() ?? const <String, dynamic>{};
        final rawRevisions = data['revisions'] as List? ?? const <dynamic>[];
        final revisions = rawRevisions
            .whereType<Map>()
            .map(
              (value) => WikiRevision.fromMap(Map<String, dynamic>.from(value)),
            )
            .where((revision) => revision.version > 0)
            .toList();
        revisions.sort((left, right) => right.version.compareTo(left.version));
        return revisions;
      },
    );
  }

  Future<String> createWiki({
    required String title,
    required String body,
    required String categoryId,
  }) async {
    final data = await _call('createStationWiki', <String, dynamic>{
      'stationId': stationId,
      'title': title,
      'body': body,
      'categoryId': categoryId,
    });
    return data['wikiId'] as String? ?? '';
  }

  Future<int> editWiki({
    required String wikiId,
    required int baseVersion,
    required String body,
    required String editSummary,
  }) async {
    final data = await _call('editStationWiki', <String, dynamic>{
      'stationId': stationId,
      'wikiId': wikiId,
      'baseVersion': baseVersion,
      'body': body,
      'editSummary': editSummary,
    });
    return _safeInt(data['currentVersion']);
  }

  Future<void> deleteWiki(String wikiId) async {
    await _call('deleteStationWiki', <String, dynamic>{
      'stationId': stationId,
      'wikiId': wikiId,
    });
  }

  Future<int> restoreRevision({
    required String wikiId,
    required int baseVersion,
    required int sourceYear,
    required int sourceVersion,
  }) async {
    final data = await _call('restoreStationWikiRevision', <String, dynamic>{
      'stationId': stationId,
      'wikiId': wikiId,
      'baseVersion': baseVersion,
      'sourceYear': sourceYear,
      'sourceVersion': sourceVersion,
    });
    return _safeInt(data['currentVersion']);
  }

  Future<String> addComment({
    required String wikiId,
    required String body,
  }) async {
    final data = await _call('addStationWikiComment', <String, dynamic>{
      'stationId': stationId,
      'wikiId': wikiId,
      'body': body,
    });
    return data['commentId'] as String? ?? '';
  }

  Future<WikiReactionResult> react({
    required String wikiId,
    required String reaction,
    required String userId,
  }) async {
    final data = await _call('reactToStationWiki', <String, dynamic>{
      'stationId': stationId,
      'wikiId': wikiId,
      'reaction': reaction,
    });
    final result = WikiReactionResult(
      reaction: data['reaction'] as String? ?? reaction,
      usefulCount: _safeInt(data['usefulCount']),
      notHelpfulCount: _safeInt(data['notHelpfulCount']),
      changed: data['changed'] == true,
    );
    if (userId.isNotEmpty) {
      _reactionCache['$stationId/$wikiId/$userId'] = result.reaction;
    }
    return result;
  }

  Future<String?> loadMyReaction({
    required String wikiId,
    required String userId,
  }) async {
    final cacheKey = '$stationId/$wikiId/$userId';
    final cached = _reactionCache[cacheKey];
    if (cached != null) return cached == 'none' ? null : cached;
    return CrashReportingService.runBoundary<String?>(
      feature: 'station_wiki',
      operation: 'load_my_reaction',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        final snapshot = await _wikiCollection
            .doc(wikiId)
            .collection('reactions')
            .doc(userId)
            .get();
        final reaction = snapshot.data()?['reaction'];
        if (reaction != 'useful' && reaction != 'not_helpful') return null;
        _reactionCache[cacheKey] = reaction as String;
        return reaction;
      },
    );
  }

  Future<Map<String, dynamic>> _call(
    String functionName,
    Map<String, dynamic> data,
  ) async {
    return CrashReportingService.runBoundary<Map<String, dynamic>>(
      feature: 'station_wiki',
      operation: functionName,
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        final result = await _functions.httpsCallable(functionName).call(data);
        return Map<String, dynamic>.from(result.data as Map);
      },
    );
  }
}
