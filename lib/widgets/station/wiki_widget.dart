import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/achievement_service.dart';
import '../../services/station/station_law_service.dart';
import '../../services/station/wiki_service.dart';
import '../report_dialog.dart';

const Map<String, String> _wikiCategoryPrompts = <String, String>{
  '設施與空間': '站點設施',
  '站點規範': '站點規範',
  '站點歷史': '站點歷史',
  '站點傳說': '站點傳說',
  '站點生活': '站點生活',
  '其他': '其他',
};

const List<String> _wikiPostReportReasons = <String>[
  '與本站點無關',
  '本文為聊天或心情分享',
  '內容錯誤或具誤導性',
  '廣告或垃圾內容',
  '不當或令人不適的內容',
  '其他',
];

const List<String> _wikiCommentReportReasons = <String>[
  '不是資訊補充或修正',
  '內容錯誤或具誤導性',
  '廣告或垃圾內容',
  '不當或令人不適的內容',
  '其他',
];

typedef WikiPageLoader =
    Future<WikiPage> Function({
      String? categoryId,
      String? searchText,
      DocumentSnapshot<Map<String, dynamic>>? startAfter,
    });

String _dateLabel(DateTime? value) {
  if (value == null) return '時間未記錄';
  return DateFormat('yyyy/MM/dd HH:mm').format(value.toLocal());
}

String _errorLabel(Object error) {
  if (error is FirebaseFunctionsException) {
    final message = error.message?.trim();
    if (message != null && message.isNotEmpty) return message;
  }
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return '目前沒有執行此操作的權限。';
      case 'failed-precondition':
        return '資料服務尚未準備完成，請稍後再試。';
      case 'unavailable':
      case 'deadline-exceeded':
      case 'network-request-failed':
        return '目前無法連線，請檢查網路後再試。';
    }
  }
  if (error is StateError) return error.message;
  return '操作失敗，請稍後再試。';
}

class WikiWidget extends StatefulWidget {
  final String stationId;
  final ValueChanged<bool>? onEditorVisibilityChanged;

  const WikiWidget({
    super.key,
    required this.stationId,
    this.onEditorVisibilityChanged,
  });

  @override
  State<WikiWidget> createState() => _WikiWidgetState();
}

class _WikiWidgetState extends State<WikiWidget> {
  late final WikiService _service;
  late Future<List<WikiArticle>> _popularFuture;
  late final Future<bool> _citizenFuture;

  @override
  void initState() {
    super.initState();
    _service = WikiService(stationId: widget.stationId);
    _popularFuture = _service.loadPopular();
    final uid = AppData.stationUser?.uid;
    _citizenFuture = uid == null
        ? Future<bool>.value(false)
        : StationLawService(stationId: widget.stationId).checkCitizenship(uid);
  }

  Future<void> _refreshPopular() async {
    final popularFuture = _service.loadPopular();
    setState(() {
      _popularFuture = popularFuture;
    });
    await popularFuture;
  }

  Future<bool> _citizenStatus() async {
    try {
      return await _citizenFuture;
    } catch (_) {
      return false;
    }
  }

  Future<void> _openArticle(WikiArticle article) async {
    final isCitizen = await _citizenStatus();
    if (!mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _WikiDetailPage(
          stationId: widget.stationId,
          initialArticle: article,
          isCitizen: isCitizen,
          onEditorVisibilityChanged: widget.onEditorVisibilityChanged,
        ),
      ),
    );
    if (changed == true && mounted) await _refreshPopular();
  }

  Future<void> _openList({String? categoryId, bool search = false}) async {
    final isCitizen = await _citizenStatus();
    if (!mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WikiListPage(
          stationId: widget.stationId,
          categoryId: categoryId,
          searchMode: search,
          isCitizen: isCitizen,
          onEditorVisibilityChanged: widget.onEditorVisibilityChanged,
        ),
      ),
    );
    if (changed == true && mounted) await _refreshPopular();
  }

  Future<void> _openCreate() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _WikiEditorPage(
          stationId: widget.stationId,
          onVisibilityChanged: widget.onEditorVisibilityChanged,
        ),
      ),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Wiki 已建立')));
      await _refreshPopular();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.backgroundDark,
      child: RefreshIndicator(
        onRefresh: _refreshPopular,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '站點 Wiki',
                        style: TextStyle(
                          color: AppColors.titleText,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '本站點的實用資訊',
                        style: TextStyle(color: AppColors.bodyText),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _openCreate,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('新增'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Material(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(4),
              child: InkWell(
                onTap: () => _openList(search: true),
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: AppColors.primaryBlue.withValues(alpha: 0.3),
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 3),
                      const Expanded(
                        child: Text(
                          '搜尋本站點 Wiki',
                          style: TextStyle(color: AppColors.bodyText),
                        ),
                      ),
                      Icon(
                        Icons.search,
                        color: AppColors.bodyText.withValues(alpha: 0.65),
                        size: 19,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle(label: '熱門'),
            const SizedBox(height: 10),
            FutureBuilder<List<WikiArticle>>(
              future: _popularFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return _InlineMessage(
                    message: _errorLabel(snapshot.error!),
                    actionLabel: '重試',
                    onAction: _refreshPopular,
                  );
                }
                final articles = snapshot.data ?? const <WikiArticle>[];
                if (articles.isEmpty) {
                  return const _InlineMessage(
                    message: '目前還沒有 Wiki。\n你可以建立第一篇站點資訊。',
                  );
                }
                return Column(
                  children: [
                    for (final article in articles)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _WikiArticleCard(
                          article: article,
                          onTap: () => _openArticle(article),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 22),
            const _SectionTitle(label: '我想知道...'),
            const SizedBox(height: 10),
            _CategoryList(
              onTap: (categoryId) => _openList(categoryId: categoryId),
            ),
          ],
        ),
      ),
    );
  }
}

ButtonStyle _outlinedActionStyle() {
  return OutlinedButton.styleFrom(
    foregroundColor: AppColors.primaryBlue,
    side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: 0.55)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
  );
}

class _SectionTitle extends StatelessWidget {
  final String label;

  const _SectionTitle({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: AppColors.titleText,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}

class _CategoryList extends StatelessWidget {
  final ValueChanged<String> onTap;

  const _CategoryList({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(4),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var index = 0; index < wikiCategoryIds.length; index++) ...[
            InkWell(
              onTap: () => onTap(wikiCategoryIds[index]),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _wikiCategoryPrompts[wikiCategoryIds[index]] ??
                            wikiCategoryIds[index],
                        style: const TextStyle(
                          color: AppColors.titleText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.bodyText.withValues(alpha: 0.7),
                    ),
                  ],
                ),
              ),
            ),
            if (index < wikiCategoryIds.length - 1)
              Divider(
                height: 1,
                color: AppColors.bodyText.withValues(alpha: 0.12),
              ),
          ],
        ],
      ),
    );
  }
}

class _WikiArticleCard extends StatelessWidget {
  final WikiArticle article;
  final VoidCallback onTap;

  const _WikiArticleCard({required this.article, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(
              color: AppColors.primaryBlue.withValues(alpha: 0.24),
            ),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                article.categoryId,
                style: const TextStyle(
                  color: AppColors.primaryBlue,
                  fontFamily: 'monospace',
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                article.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _CountLabel(
                    icon: Icons.thumb_up_alt_outlined,
                    count: article.usefulCount,
                  ),
                  const SizedBox(width: 14),
                  _CountLabel(
                    icon: Icons.chat_bubble_outline_rounded,
                    count: article.comments.length,
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      _dateLabel(article.updatedAt),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.bodyText,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountLabel extends StatelessWidget {
  final IconData icon;
  final int count;

  const _CountLabel({required this.icon, required this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.bodyText),
        const SizedBox(width: 4),
        Text(
          '$count',
          style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
        ),
      ],
    );
  }
}

class _InlineMessage extends StatelessWidget {
  final String message;
  final String? actionLabel;
  final Future<void> Function()? onAction;

  const _InlineMessage({this.message = '', this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.bodyText, height: 1.5),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class WikiListPage extends StatefulWidget {
  final String stationId;
  final String? categoryId;
  final bool searchMode;
  final bool isCitizen;
  final WikiPageLoader? pageLoader;
  final ValueChanged<bool>? onEditorVisibilityChanged;

  const WikiListPage({
    super.key,
    required this.stationId,
    required this.categoryId,
    required this.searchMode,
    required this.isCitizen,
    this.pageLoader,
    this.onEditorVisibilityChanged,
  });

  @override
  State<WikiListPage> createState() => _WikiListPageState();
}

class _WikiListPageState extends State<WikiListPage> {
  late final WikiPageLoader _pageLoader;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final List<WikiArticle> _articles = <WikiArticle>[];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _loading = false;
  bool _hasMore = true;
  bool _hasSearched = false;
  String? _error;
  String _searchText = '';
  bool _changed = false;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    _pageLoader =
        widget.pageLoader ??
        WikiService(stationId: widget.stationId).loadLatestPage;
    _scrollController.addListener(_onScroll);
    if (widget.searchMode) {
      _hasMore = false;
    } else {
      _loadNextPage();
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 180) _loadNextPage();
  }

  Future<void> _loadNextPage() async {
    if (_loading || !_hasMore || (widget.searchMode && !_hasSearched)) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _pageLoader(
        categoryId: widget.categoryId,
        searchText: _searchText,
        startAfter: _cursor,
      );
      if (!mounted) return;
      setState(() {
        _articles.addAll(page.articles);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _errorLabel(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runSearch() async {
    final normalized = normalizeWikiSearchText(_searchController.text);
    if (normalized.isEmpty) {
      setState(() {
        _searchText = '';
        _articles.clear();
        _cursor = null;
        _hasMore = false;
        _hasSearched = false;
        _error = '請輸入搜尋關鍵字。';
      });
      return;
    }
    if (normalized.length > 20) {
      setState(() => _error = '搜尋關鍵字最多 20 字。');
      return;
    }
    setState(() {
      _searchText = normalized;
      _articles.clear();
      _cursor = null;
      _hasMore = true;
      _hasSearched = true;
      _error = null;
    });
    await _loadNextPage();
  }

  Future<void> _openArticle(WikiArticle article) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _WikiDetailPage(
          stationId: widget.stationId,
          initialArticle: article,
          isCitizen: widget.isCitizen,
          onEditorVisibilityChanged: widget.onEditorVisibilityChanged,
        ),
      ),
    );
    if (changed == true && mounted) {
      _changed = true;
      setState(() {
        _articles.clear();
        _cursor = null;
        _hasMore = !widget.searchMode || _hasSearched;
      });
      if (_hasMore) await _loadNextPage();
    }
  }

  Future<void> _createWiki() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _WikiEditorPage(
          stationId: widget.stationId,
          onVisibilityChanged: widget.onEditorVisibilityChanged,
        ),
      ),
    );
    if (changed == true && mounted) {
      _changed = true;
      setState(() {
        _articles.clear();
        _cursor = null;
        _hasMore = !widget.searchMode || _hasSearched;
      });
      if (_hasMore) await _loadNextPage();
    }
  }

  Future<void> _requestPop() async {
    if (_allowPop) return;
    setState(() => _allowPop = true);
    await Future<void>.delayed(Duration.zero);
    if (mounted) Navigator.of(context).pop(_changed);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.searchMode
        ? '搜尋站點 Wiki'
        : (_wikiCategoryPrompts[widget.categoryId] ??
              widget.categoryId ??
              '站點 Wiki');
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _requestPop();
      },
      child: Scaffold(
        backgroundColor: AppColors.backgroundDark,
        appBar: AppBar(
          backgroundColor: AppColors.backgroundDark,
          foregroundColor: AppColors.titleText,
          title: Text(title, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: '建立 Wiki',
              onPressed: _createWiki,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (widget.searchMode)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    maxLength: 20,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _runSearch(),
                    style: const TextStyle(color: AppColors.titleText),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: '搜尋標題、內文與資訊補充',
                      hintStyle: const TextStyle(color: AppColors.bodyText),
                      prefixIcon: const Icon(
                        Icons.radar,
                        color: AppColors.primaryBlue,
                      ),
                      suffixIcon: IconButton(
                        onPressed: _runSearch,
                        icon: const Icon(Icons.search_rounded),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: BorderSide(
                          color: AppColors.primaryBlue.withValues(alpha: 0.4),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: const BorderSide(
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: _articles.isEmpty && !_loading
                    ? _InlineMessage(
                        message:
                            _error ??
                            (widget.searchMode && !_hasSearched
                                ? '輸入關鍵字後開始搜尋。'
                                : '目前沒有符合條件的 Wiki。'),
                        actionLabel: _error == null || !_hasSearched
                            ? null
                            : '重試',
                        onAction: _error == null || !_hasSearched
                            ? null
                            : _loadNextPage,
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount:
                            _articles.length +
                            (_loading || _error != null ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= _articles.length) {
                            if (_error != null) {
                              return _InlineMessage(
                                message: _error!,
                                actionLabel: '重試',
                                onAction: _loadNextPage,
                              );
                            }
                            return const Padding(
                              padding: EdgeInsets.all(20),
                              child: Center(
                                child: CircularProgressIndicator(
                                  color: AppColors.primaryBlue,
                                ),
                              ),
                            );
                          }
                          final article = _articles[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _WikiArticleCard(
                              article: article,
                              onTap: () => _openArticle(article),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WikiDetailPage extends StatefulWidget {
  final String stationId;
  final WikiArticle initialArticle;
  final bool isCitizen;
  final ValueChanged<bool>? onEditorVisibilityChanged;

  const _WikiDetailPage({
    required this.stationId,
    required this.initialArticle,
    required this.isCitizen,
    this.onEditorVisibilityChanged,
  });

  @override
  State<_WikiDetailPage> createState() => _WikiDetailPageState();
}

class _WikiDetailPageState extends State<_WikiDetailPage> {
  late final WikiService _service;
  late WikiArticle _article;
  bool _loading = false;
  bool _reacting = false;
  bool _addingComment = false;
  bool _deleting = false;
  bool _reactionInteracted = false;
  String? _error;
  String? _selectedReaction;
  bool _changed = false;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    _service = WikiService(stationId: widget.stationId);
    _article = widget.initialArticle;
    final uid = AppData.stationUser?.uid;
    if (uid != null) _loadSelectedReaction(uid);
  }

  Future<void> _loadSelectedReaction(String uid) async {
    try {
      final reaction = await _service.loadMyReaction(
        wikiId: _article.wikiId,
        userId: uid,
      );
      if (mounted && !_reactionInteracted && reaction != null) {
        setState(() => _selectedReaction = reaction);
      }
    } catch (_) {
      // 反應狀態讀取失敗不影響 Wiki 內容閱讀與其他操作。
    }
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final article = await _service.getArticle(_article.wikiId);
      if (mounted) setState(() => _article = article);
    } catch (error) {
      if (mounted) setState(() => _error = _errorLabel(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _react(String reaction) async {
    if (_reacting) return;
    final previousArticle = _article;
    final previousReaction = _selectedReaction;
    final nextReaction = previousReaction == reaction ? null : reaction;
    final previousChanged = _changed;
    var usefulCount = _article.usefulCount;
    var notHelpfulCount = _article.notHelpfulCount;
    if (previousReaction != nextReaction) {
      if (previousReaction == 'useful') {
        usefulCount = usefulCount > 0 ? usefulCount - 1 : 0;
      } else if (previousReaction == 'not_helpful') {
        notHelpfulCount = notHelpfulCount > 0 ? notHelpfulCount - 1 : 0;
      }
      if (nextReaction == 'useful') {
        usefulCount += 1;
      } else if (nextReaction == 'not_helpful') {
        notHelpfulCount += 1;
      }
    }
    setState(() {
      _reacting = true;
      _reactionInteracted = true;
      _selectedReaction = nextReaction;
      _article = _articleWithReactionCounts(usefulCount, notHelpfulCount);
      _changed = _changed || previousReaction != nextReaction;
    });
    try {
      final result = await _service.react(
        wikiId: _article.wikiId,
        reaction: nextReaction ?? 'none',
        userId: AppData.stationUser?.uid ?? '',
      );
      if (!mounted) return;
      setState(() {
        _selectedReaction = result.reaction == 'none' ? null : result.reaction;
        _article = _articleWithReactionCounts(
          result.usefulCount,
          result.notHelpfulCount,
        );
        _changed = _changed || result.changed;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _selectedReaction = previousReaction;
          _article = _articleWithReactionCounts(
            previousArticle.usefulCount,
            previousArticle.notHelpfulCount,
          );
          _changed = previousChanged;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_errorLabel(error))));
      }
    } finally {
      if (mounted) setState(() => _reacting = false);
    }
  }

  WikiArticle _articleWithReactionCounts(int usefulCount, int notHelpfulCount) {
    return WikiArticle(
      wikiId: _article.wikiId,
      title: _article.title,
      body: _article.body,
      categoryId: _article.categoryId,
      status: _article.status,
      createdBy: _article.createdBy,
      createdAt: _article.createdAt,
      updatedBy: _article.updatedBy,
      updatedAt: _article.updatedAt,
      currentVersion: _article.currentVersion,
      comments: _article.comments,
      usefulCount: usefulCount,
      notHelpfulCount: notHelpfulCount,
      historyYears: _article.historyYears,
    );
  }

  Future<void> _addComment() async {
    if (_addingComment) return;
    final body = await showDialog<String>(
      context: context,
      builder: (_) => const WikiCommentDialog(),
    );
    if (!mounted || body == null || body.isEmpty) return;
    setState(() => _addingComment = true);
    try {
      await _service.addComment(wikiId: _article.wikiId, body: body);
      _changed = true;
      await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_errorLabel(error))));
      }
    } finally {
      if (mounted) setState(() => _addingComment = false);
    }
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _WikiEditorPage(
          stationId: widget.stationId,
          article: _article,
          onVisibilityChanged: widget.onEditorVisibilityChanged,
        ),
      ),
    );
    if (changed == true && mounted) {
      _changed = true;
      await _refresh();
    }
  }

  Future<void> _showHistory() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            _WikiHistoryPage(stationId: widget.stationId, article: _article),
      ),
    );
    if (changed == true && mounted) {
      _changed = true;
      await _refresh();
    }
  }

  Future<void> _reportPost() {
    return ReportDialog.show(
      context: context,
      reportedUserId: _article.createdBy,
      stationId: widget.stationId,
      contentType: 'wiki_post',
      contentId: _article.wikiId,
      contentSummary: '${_article.title}\n${_article.body}',
      reasons: _wikiPostReportReasons,
      wikiId: _article.wikiId,
    );
  }

  Future<void> _showCommentReportAction(WikiComment comment) async {
    final shouldReport = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.cardBackground,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: const Icon(
            Icons.report_gmailerrorred_rounded,
            color: AppColors.accentPink,
          ),
          title: const Text(
            '檢舉留言',
            style: TextStyle(color: AppColors.titleText),
          ),
          onTap: () => Navigator.of(context).pop(true),
        ),
      ),
    );
    if (!mounted || shouldReport != true) return;
    await ReportDialog.show(
      context: context,
      reportedUserId: comment.authorUid,
      stationId: widget.stationId,
      contentType: 'wiki_comment',
      contentId: comment.commentId,
      contentSummary: comment.body,
      reasons: _wikiCommentReportReasons,
      wikiId: _article.wikiId,
      commentId: comment.commentId,
    );
  }

  Future<void> _delete() async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: const Text(
          '刪除 Wiki？',
          style: TextStyle(color: AppColors.titleText),
        ),
        content: const Text(
          '刪除後無法復原',
          style: TextStyle(color: AppColors.bodyText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              '刪除',
              style: TextStyle(color: AppColors.accentPink),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _deleting = true);
    try {
      await _service.deleteWiki(_article.wikiId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_errorLabel(error))));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _requestPop() async {
    if (_allowPop) return;
    setState(() => _allowPop = true);
    await Future<void>.delayed(Duration.zero);
    if (mounted) Navigator.of(context).pop(_changed);
  }

  @override
  Widget build(BuildContext context) {
    final uid = AppData.stationUser?.uid;
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _requestPop();
      },
      child: Scaffold(
        backgroundColor: AppColors.backgroundDark,
        appBar: AppBar(
          backgroundColor: AppColors.backgroundDark,
          foregroundColor: AppColors.titleText,
          title: const Text('站點 Wiki'),
          actions: [
            if (widget.isCitizen)
              IconButton(
                tooltip: '編輯內文',
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined),
              ),
            if (widget.isCitizen)
              IconButton(
                tooltip: '編輯歷史',
                onPressed: _showHistory,
                icon: const Icon(Icons.history_rounded),
              ),
            if (uid != _article.createdBy)
              IconButton(
                tooltip: '檢舉 Wiki',
                onPressed: _reportPost,
                icon: const Icon(
                  Icons.report_gmailerrorred_rounded,
                  color: AppColors.accentPink,
                ),
              ),
            if (uid == _article.createdBy)
              IconButton(
                tooltip: '刪除 Wiki',
                onPressed: _deleting ? null : _delete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.accentPink,
                ),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: _error != null && _article.body.isEmpty
              ? _InlineMessage(
                  message: _error!,
                  actionLabel: '重試',
                  onAction: _refresh,
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                    children: [
                      Text(
                        _article.categoryId,
                        style: const TextStyle(
                          color: AppColors.primaryBlue,
                          fontFamily: 'monospace',
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _article.title,
                        style: const TextStyle(
                          color: AppColors.titleText,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '建立 ${_dateLabel(_article.createdAt)}　更新 ${_dateLabel(_article.updatedAt)}　v${_article.currentVersion}',
                        style: const TextStyle(
                          color: AppColors.bodyText,
                          fontSize: 11,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.cardBackground,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: AppColors.primaryBlue.withValues(
                              alpha: 0.22,
                            ),
                          ),
                        ),
                        child: SelectableText(
                          _article.body,
                          style: const TextStyle(
                            color: AppColors.titleText,
                            fontSize: 16,
                            height: 1.65,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _reacting
                                  ? null
                                  : () => _react('useful'),
                              icon: const Icon(Icons.thumb_up_alt_outlined),
                              label: Text('有用 ${_article.usefulCount}'),
                              style: _reactionStyle(
                                _selectedReaction == 'useful',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _reacting
                                  ? null
                                  : () => _react('not_helpful'),
                              icon: const Icon(Icons.thumb_down_alt_outlined),
                              label: Text('沒幫助 ${_article.notHelpfulCount}'),
                              style: _reactionStyle(
                                _selectedReaction == 'not_helpful',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '資訊補充 ${_article.comments.length}',
                              style: const TextStyle(
                                color: AppColors.titleText,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addingComment ? null : _addComment,
                            icon: const Icon(Icons.add_comment_outlined),
                            label: Text(_addingComment ? '送出中' : '補充資訊'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_article.comments.isEmpty)
                        const _InlineMessage(message: '尚無資訊補充。')
                      else
                        for (final comment in _article.comments)
                          _WikiCommentCard(
                            comment: comment,
                            canReport: uid != comment.authorUid,
                            onReport: () => _showCommentReportAction(comment),
                          ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  ButtonStyle _reactionStyle(bool selected) {
    return OutlinedButton.styleFrom(
      foregroundColor: selected
          ? AppColors.backgroundDark
          : AppColors.primaryBlue,
      backgroundColor: selected ? AppColors.primaryBlue : Colors.transparent,
      side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: 0.55)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    );
  }
}

class WikiCommentDialog extends StatefulWidget {
  const WikiCommentDialog({super.key});

  @override
  State<WikiCommentDialog> createState() => _WikiCommentDialogState();
}

class _WikiCommentDialogState extends State<WikiCommentDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = _controller.text.trim();
    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      title: const Text('補充資訊', style: TextStyle(color: AppColors.titleText)),
      content: SingleChildScrollView(
        child: TextField(
          controller: _controller,
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          maxLength: wikiCommentMaximumLength,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(color: AppColors.titleText),
          decoration: const InputDecoration(
            hintText: '請補充或修正本站點相關資訊',
            hintStyle: TextStyle(color: AppColors.bodyText),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ElevatedButton(
          onPressed: body.isEmpty
              ? null
              : () => Navigator.of(context).pop(body),
          child: const Text('送出補充'),
        ),
      ],
    );
  }
}

class _WikiCommentCard extends StatelessWidget {
  final WikiComment comment;
  final bool canReport;
  final VoidCallback onReport;

  const _WikiCommentCard({
    required this.comment,
    required this.canReport,
    required this.onReport,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          onLongPress: canReport ? onReport : null,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  comment.authorName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.primaryBlue,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  comment.body,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  _dateLabel(comment.createdAt),
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WikiEditorPage extends StatefulWidget {
  final String stationId;
  final WikiArticle? article;
  final ValueChanged<bool>? onVisibilityChanged;

  const _WikiEditorPage({
    required this.stationId,
    this.article,
    this.onVisibilityChanged,
  });

  @override
  State<_WikiEditorPage> createState() => _WikiEditorPageState();
}

class _WikiEditorPageState extends State<_WikiEditorPage> {
  late final WikiService _service;
  late final TextEditingController _titleController;
  late final TextEditingController _bodyController;
  late final TextEditingController _summaryController;
  late String _categoryId;
  bool _submitting = false;
  String? _error;

  bool get _editing => widget.article != null;

  @override
  void initState() {
    super.initState();
    widget.onVisibilityChanged?.call(true);
    _service = WikiService(stationId: widget.stationId);
    _titleController = TextEditingController(text: widget.article?.title ?? '');
    _bodyController = TextEditingController(text: widget.article?.body ?? '');
    _summaryController = TextEditingController();
    _categoryId = widget.article?.categoryId ?? wikiCategoryIds.first;
  }

  @override
  void dispose() {
    widget.onVisibilityChanged?.call(false);
    _titleController.dispose();
    _bodyController.dispose();
    _summaryController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    final summary = _summaryController.text.trim();
    if (title.isEmpty || body.isEmpty || (_editing && summary.isEmpty)) {
      setState(() => _error = '請完成所有必填欄位。');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (_editing) {
        await _service.editWiki(
          wikiId: widget.article!.wikiId,
          baseVersion: widget.article!.currentVersion,
          body: body,
          editSummary: summary,
        );
      } else {
        await _service.createWiki(
          title: title,
          body: body,
          categoryId: _categoryId,
        );
        await AchievementService.trackProgress(
          achievementId: 'station_wiki_count',
          count: 1,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = _errorLabel(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        title: Text(_editing ? '編輯 Wiki 內文' : '建立站點 Wiki'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: AppColors.accentPink.withValues(alpha: 0.45),
                ),
              ),
              child: const Text(
                '本 Wiki 用於記錄本站點有用的資訊，請勿撰寫心情分享、聊天內容或與本站無關的內容。',
                style: TextStyle(color: AppColors.titleText, height: 1.5),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              readOnly: _editing,
              maxLength: wikiTitleMaximumLength,
              style: const TextStyle(color: AppColors.titleText),
              decoration: const InputDecoration(
                labelText: '標題',
                labelStyle: TextStyle(color: AppColors.bodyText),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _categoryId,
              dropdownColor: AppColors.cardBackground,
              style: const TextStyle(color: AppColors.titleText),
              decoration: const InputDecoration(
                labelText: '分類',
                labelStyle: TextStyle(color: AppColors.bodyText),
              ),
              items: wikiCategoryIds
                  .map(
                    (category) => DropdownMenuItem(
                      value: category,
                      child: Text(category),
                    ),
                  )
                  .toList(growable: false),
              onChanged: _editing
                  ? null
                  : (value) {
                      if (value != null) setState(() => _categoryId = value);
                    },
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _bodyController,
              minLines: 10,
              maxLines: 20,
              maxLength: wikiBodyMaximumLength,
              style: const TextStyle(color: AppColors.titleText, height: 1.5),
              decoration: const InputDecoration(
                labelText: 'Wiki 內文',
                alignLabelWithHint: true,
                labelStyle: TextStyle(color: AppColors.bodyText),
              ),
            ),
            if (_editing) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _summaryController,
                maxLength: 200,
                style: const TextStyle(color: AppColors.titleText),
                decoration: const InputDecoration(
                  labelText: '本次修改摘要',
                  labelStyle: TextStyle(color: AppColors.bodyText),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.accentPink),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_editing ? '建立新版本' : '發布 Wiki'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WikiHistoryPage extends StatefulWidget {
  final String stationId;
  final WikiArticle article;

  const _WikiHistoryPage({required this.stationId, required this.article});

  @override
  State<_WikiHistoryPage> createState() => _WikiHistoryPageState();
}

class _WikiHistoryPageState extends State<_WikiHistoryPage> {
  late final WikiService _service;
  late final List<int> _years;
  late int _selectedYear;
  late Future<List<WikiRevision>> _historyFuture;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();
    _service = WikiService(stationId: widget.stationId);
    _years =
        widget.article.historyYears.isEmpty
              ? <int>[DateTime.now().toUtc().year]
              : widget.article.historyYears.toList()
          ..sort((left, right) => right.compareTo(left));
    _selectedYear = _years.first;
    _historyFuture = _service.getHistory(widget.article.wikiId, _selectedYear);
  }

  void _selectYear(int year) {
    setState(() {
      _selectedYear = year;
      _historyFuture = _service.getHistory(widget.article.wikiId, year);
    });
  }

  Future<void> _showSnapshot(WikiRevision revision) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: AppColors.cardBackground,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.78,
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'v${revision.version} 完整快照',
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: SelectableText(
                      revision.body,
                      style: const TextStyle(
                        color: AppColors.titleText,
                        height: 1.55,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('關閉'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _restore(WikiRevision revision) async {
    if (_restoring || revision.version == widget.article.currentVersion) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: const Text(
          '建立回溯版本？',
          style: TextStyle(color: AppColors.titleText),
        ),
        content: Text(
          '將以 v${revision.version} 的完整內文建立新的 v${widget.article.currentVersion + 1}；既有歷史不會被覆蓋。',
          style: const TextStyle(color: AppColors.bodyText, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('確認回溯'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _restoring = true);
    try {
      await _service.restoreRevision(
        wikiId: widget.article.wikiId,
        baseVersion: widget.article.currentVersion,
        sourceYear: _selectedYear,
        sourceVersion: revision.version,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_errorLabel(error))));
      }
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        title: const Text('Wiki 編輯歷史'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: DropdownButtonFormField<int>(
                initialValue: _selectedYear,
                dropdownColor: AppColors.cardBackground,
                style: const TextStyle(color: AppColors.titleText),
                decoration: const InputDecoration(
                  labelText: '年度 history 文件',
                  labelStyle: TextStyle(color: AppColors.bodyText),
                ),
                items: _years
                    .map(
                      (year) =>
                          DropdownMenuItem(value: year, child: Text('$year 年')),
                    )
                    .toList(growable: false),
                onChanged: _restoring
                    ? null
                    : (year) {
                        if (year != null) _selectYear(year);
                      },
              ),
            ),
            Expanded(
              child: FutureBuilder<List<WikiRevision>>(
                future: _historyFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primaryBlue,
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return _InlineMessage(
                      message: _errorLabel(snapshot.error!),
                    );
                  }
                  final revisions = snapshot.data ?? const <WikiRevision>[];
                  if (revisions.isEmpty) {
                    return const _InlineMessage(message: '此年度沒有編輯紀錄。');
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: revisions.length,
                    itemBuilder: (context, index) {
                      final revision = revisions[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.cardBackground,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'v${revision.version} ← v${revision.parentVersion}',
                                  style: const TextStyle(
                                    color: AppColors.primaryBlue,
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  _dateLabel(revision.createdAt),
                                  style: const TextStyle(
                                    color: AppColors.bodyText,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              revision.editSummary,
                              style: const TextStyle(
                                color: AppColors.titleText,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                TextButton(
                                  onPressed: () => _showSnapshot(revision),
                                  child: const Text('查看完整快照'),
                                ),
                                if (revision.version !=
                                    widget.article.currentVersion)
                                  OutlinedButton(
                                    onPressed: _restoring
                                        ? null
                                        : () => _restore(revision),
                                    style: _outlinedActionStyle(),
                                    child: const Text('回溯此版本'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
