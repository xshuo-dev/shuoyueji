import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/app_notification.dart';
import '../../shared/widgets/journal_state_view.dart';
import 'notifications_repository.dart';
import '../../shared/design/shuo_accents.dart';

/// Standalone message center reached from the home bell.
///
/// It is intentionally not a bottom-navigation destination: notifications are
/// an overlay on the couple space, like QQ/WeChat system messages.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.repository, this.onOpenTarget});

  final NotificationsRepository? repository;
  final ValueChanged<AppNotification>? onOpenTarget;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const int _pageSize = 20;

  late final NotificationsRepository _repository;
  final ScrollController _scroll = ScrollController();
  final List<AppNotification> _items = [];
  AppController? _controller;
  int _seenRevision = 0;
  int _offset = 0;
  bool _hasMore = true;
  bool _loading = true;
  bool _loadingMore = false;
  bool _failed = false;
  bool _unreadOnly = false;
  bool _markingAll = false;
  bool _hasLoaded = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SupabaseNotificationsRepository();
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context);
    if (identical(controller, _controller)) return;
    _controller?.removeListener(_onControllerChanged);
    _controller = controller;
    controller.addListener(_onControllerChanged);
    if (!_hasLoaded) {
      _hasLoaded = true;
      _seenRevision = controller.notificationRevision;
      unawaited(_load(reset: true));
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onControllerChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    if (controller.notificationRevision == _seenRevision) return;
    _seenRevision = controller.notificationRevision;
    unawaited(_load(reset: true, silent: true));
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loading || _loadingMore || !_hasMore) return;
    if (_scroll.position.extentAfter < 280) {
      unawaited(_load(reset: false));
    }
  }

  bool get _canLoad {
    final controller = _controller;
    return controller != null &&
        controller.hasActiveCoupleSpace &&
        controller.supabaseReady &&
        controller.currentSpaceId != null &&
        controller.selfProfileId != null;
  }

  Future<void> _load({required bool reset, bool silent = false}) async {
    final controller = _controller;
    if (controller == null || !_canLoad) {
      if (mounted && reset) {
        setState(() {
          _loading = false;
          _failed = false;
          _items.clear();
        });
      }
      return;
    }
    if (reset) {
      setState(() {
        _loading = true;
        _failed = false;
        _hasMore = true;
        _offset = 0;
        if (!silent) _items.clear();
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      if (reset) {
        unawaited(_repository.generateAnniversaryNotifications());
      }
      final page = await _repository.fetchPage(
        spaceId: controller.currentSpaceId!,
        selfProfileId: controller.selfProfileId!,
        unreadOnly: _unreadOnly,
        limit: _pageSize,
        offset: reset ? 0 : _offset,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(page);
        _offset = _items.length;
        _hasMore = page.length == _pageSize;
        _loading = false;
        _loadingMore = false;
        _failed = false;
      });
    } catch (error) {
      debugPrint('[Notifications] load failed: $error');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _failed = reset;
      });
    }
  }

  Future<void> _markAllRead() async {
    final controller = _controller;
    if (controller == null || _markingAll || !_canLoad) return;
    setState(() => _markingAll = true);
    try {
      final now = DateTime.now();
      await _repository.markAllRead(
        spaceId: controller.currentSpaceId!,
        selfProfileId: controller.selfProfileId!,
      );
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _items.length; i++) {
          _items[i] = _items[i].copyWith(readAt: now);
        }
      });
      await controller.refreshNotificationUnreadCount();
      if (!mounted) return;
      final strings = AppStrings.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.notificationsMarkedAll)));
    } catch (error) {
      debugPrint('[Notifications] mark all read failed: $error');
      if (!mounted) return;
      final strings = AppStrings.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.commentDeleteFailed)));
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _open(AppNotification item) async {
    final controller = _controller;
    if (controller == null) return;
    if (item.isUnread) {
      try {
        await _repository.markRead(
          notificationId: item.id,
          selfProfileId: controller.selfProfileId!,
        );
        if (!mounted) return;
        final index = _items.indexWhere((entry) => entry.id == item.id);
        if (index >= 0) {
          setState(() {
            _items[index] = _items[index].copyWith(readAt: DateTime.now());
          });
        }
        await controller.refreshNotificationUnreadCount();
      } catch (error) {
        debugPrint('[Notifications] mark read failed: $error');
      }
    }
    if (!mounted) return;
    if (widget.onOpenTarget != null) {
      widget.onOpenTarget!(item);
    } else {
      Navigator.of(context).pop(item);
    }
  }

  void _switchFilter(bool unreadOnly) {
    if (_unreadOnly == unreadOnly) return;
    setState(() => _unreadOnly = unreadOnly);
    unawaited(_load(reset: true));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final strings = AppStrings.of(context);
    final unreadCount = _controller?.notificationUnreadCount ?? 0;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.deepNight : AppTheme.cream,
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [AppTheme.deepNight, ShuoAccents.notificationNightEnd]
                      : const [AppTheme.cream, ShuoAccents.notificationCreamEnd],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _header(context, strings, isDark, unreadCount),
                _filterBar(strings, isDark),
                Expanded(child: _body(context, strings, isDark)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(
    BuildContext context,
    AppStrings strings,
    bool isDark,
    int unreadCount,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 16, 4),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('notifications-back'),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
            color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
          ),
          Text(
            strings.notificationsTitle,
            style: AppTheme.displaySerif.copyWith(
              fontSize: 25,
              color: isDark ? AppTheme.warmWhite : AppTheme.roseInk,
            ),
          ),
          const Spacer(),
          if (unreadCount > 0)
            TextButton(
              key: const ValueKey('notifications-mark-all'),
              onPressed: _markingAll ? null : _markAllRead,
              child: Text(
                _markingAll ? '…' : strings.notificationsMarkAllRead,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filterBar(AppStrings strings, bool isDark) {
    final filters = [
      (false, strings.notificationsAll),
      (true, strings.notificationsUnread),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      child: Row(
        children: [
          for (final (unread, label) in filters) ...[
            Expanded(
              child: GestureDetector(
                onTap: () => _switchFilter(unread),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _unreadOnly == unread
                        ? AppTheme.roseDeep
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : AppTheme.warmWhite.withValues(alpha: 0.62)),
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(
                      color: _unreadOnly == unread
                          ? AppTheme.roseDeep
                          : (isDark ? Colors.white12 : AppTheme.hairline),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _unreadOnly == unread
                          ? AppTheme.warmWhite
                          : (isDark ? AppTheme.warmWhite60 : AppTheme.roseInk),
                    ),
                  ),
                ),
              ),
            ),
            if (unread == false) const SizedBox(width: 10),
          ],
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppStrings strings, bool isDark) {
    if (_loading && _items.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_failed && _items.isEmpty) {
      return JournalStateView.error(
        title: strings.notificationsLoadFailed,
        retryLabel: strings.authRetryLabel,
        onRetry: () => _load(reset: true),
      );
    }
    if (_items.isEmpty) {
      return _emptyState(strings, isDark);
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      color: AppTheme.roseDeep,
      backgroundColor: isDark ? AppTheme.nightSurface : AppTheme.paper,
      child: ListView.builder(
        key: const ValueKey('notifications-list'),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
        itemCount: _items.length + (_hasMore || _loadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: _loadingMore
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const SizedBox(height: 8),
              ),
            );
          }
          final item = _items[index];
          return _NotificationCard(
            notification: item,
            strings: strings,
            isDark: isDark,
            actorName: _actorName(item.actorProfileId),
            onTap: () => _open(item),
          );
        },
      ),
    );
  }

  Widget _emptyState(AppStrings strings, bool isDark) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 100),
        Icon(
          Icons.notifications_none_rounded,
          size: 42,
          color: (isDark ? AppTheme.champagne : AppTheme.roseDeep).withValues(
            alpha: 0.65,
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            _unreadOnly
                ? strings.notificationsUnreadEmpty
                : strings.notificationsEmpty,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.6,
              color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
            ),
          ),
        ),
      ],
    );
  }

  String _actorName(String? actorId) {
    final controller = _controller;
    if (actorId == null) return '烁悦纪';
    if (actorId == controller?.selfProfileId) {
      return controller?.displayName ?? '我';
    }
    return controller?.partnerDisplayName ?? 'TA';
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.strings,
    required this.isDark,
    required this.actorName,
    required this.onTap,
  });

  final AppNotification notification;
  final AppStrings strings;
  final bool isDark;
  final String actorName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unread = notification.isUnread;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: unread
            ? (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : AppTheme.warmWhite.withValues(alpha: 0.82))
            : (isDark
                  ? Colors.white.withValues(alpha: 0.035)
                  : AppTheme.warmWhite.withValues(alpha: 0.55)),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? AppTheme.rose.withValues(alpha: 0.16)
                        : AppTheme.blushMist,
                  ),
                  child: Icon(
                    _typeIcon(notification.type),
                    size: 17,
                    color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              actorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? AppTheme.warmWhite90
                                    : AppTheme.roseInk,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            strings.notificationTypeLabel(notification.type),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 9.5,
                              color: isDark
                                  ? AppTheme.champagne
                                  : AppTheme.roseDeep,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _relativeTime(strings, notification.createdAt),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 9,
                              color: isDark
                                  ? AppTheme.warmWhite60
                                  : AppTheme.brown,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        notification.body.isEmpty
                            ? notification.title
                            : notification.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          height: 1.45,
                          color: isDark
                              ? AppTheme.warmWhite90
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (unread) ...[
                  const SizedBox(width: 7),
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(top: 5),
                    decoration: const BoxDecoration(
                      color: AppTheme.roseDeep,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'comment':
        return Icons.chat_bubble_outline_rounded;
      case 'reply':
        return Icons.reply_rounded;
      case 'plan_created':
      case 'plan_updated':
        return Icons.edit_note_rounded;
      case 'note_created':
      case 'note_updated':
        return Icons.auto_stories_outlined;
      case 'anniversary':
        return Icons.favorite_border_rounded;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  String _relativeTime(AppStrings strings, DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp.toLocal());
    if (diff.inMinutes < 1) {
      return strings.notificationTimeJustNow;
    }
    if (diff.inHours < 1) {
      return strings.notificationTimeMinutes(diff.inMinutes);
    }
    if (diff.inDays < 1) {
      return strings.notificationTimeHours(diff.inHours);
    }
    return strings.notificationTimeDays(diff.inDays);
  }
}
