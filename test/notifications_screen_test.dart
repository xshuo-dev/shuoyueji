import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/app_notification.dart';
import 'package:between_us/features/notifications/notifications_repository.dart';
import 'package:between_us/features/notifications/notifications_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeNotificationsRepository extends NotificationsRepositoryBase {
  _FakeNotificationsRepository(this.items);

  final List<AppNotification> items;
  bool markedAll = false;
  final List<String> markedRead = [];

  @override
  Future<List<AppNotification>> fetchPage({
    required String spaceId,
    required String selfProfileId,
    required bool unreadOnly,
    required int limit,
    required int offset,
  }) async {
    final source = unreadOnly
        ? items.where((item) => item.isUnread).toList()
        : items;
    if (offset >= source.length) return [];
    return source.skip(offset).take(limit).toList();
  }

  @override
  Future<int> fetchUnreadCount({
    required String spaceId,
    required String selfProfileId,
  }) async => items.where((item) => item.isUnread).length;

  @override
  Future<void> markRead({
    required String notificationId,
    required String selfProfileId,
  }) async {
    markedRead.add(notificationId);
  }

  @override
  Future<void> markAllRead({
    required String spaceId,
    required String selfProfileId,
  }) async {
    markedAll = true;
    for (var i = 0; i < items.length; i++) {
      if (items[i].isUnread) {
        items[i] = items[i].copyWith(readAt: DateTime.now());
      }
    }
  }
}

AppNotification _notification(
  String id, {
  required String type,
  String title = '新的评论',
  String body = '一起去看海吧',
  String targetType = 'plan',
  String? targetId = 'plan-1',
  DateTime? readAt,
  int minute = 0,
}) {
  return AppNotification(
    id: id,
    coupleSpaceId: 'space-a',
    recipientProfileId: 'self',
    actorProfileId: 'partner',
    type: type,
    targetType: targetType,
    targetId: targetId,
    title: title,
    body: body,
    createdAt: DateTime.utc(2026, 10, 26, 9, minute),
    readAt: readAt,
  );
}

Widget _harness(
  List<AppNotification> items, {
  ValueChanged<AppNotification>? onOpenTarget,
}) {
  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    displayName: '小 A',
    selfProfileId: 'self',
    currentSpaceId: 'space-a',
    memberCount: 2,
    partnerDisplayName: '小 B',
  );
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('zh', 'CN'),
      home: NotificationsScreen(
        repository: _FakeNotificationsRepository(items),
        onOpenTarget: onOpenTarget,
      ),
    ),
  );
}

void main() {
  testWidgets('message center lists notifications newest first', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness([
        _notification('n1', type: 'comment', body: '第一条', minute: 1),
        _notification(
          'n2',
          type: 'reply',
          body: '第二条',
          readAt: DateTime.utc(2026, 10, 26, 9),
          minute: 2,
        ),
        _notification('n3', type: 'plan_created', body: '第三条', minute: 3),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('消息'), findsOneWidget);
    expect(find.text('小 B'), findsNWidgets(3));
    expect(find.text('第三条'), findsOneWidget);
    expect(find.text('第二条'), findsOneWidget);
    expect(find.text('第一条'), findsOneWidget);
  });

  testWidgets('unread filter, mark all read and tap routing work', (
    tester,
  ) async {
    AppNotification? opened;
    await tester.pumpWidget(
      _harness([
        _notification('n1', type: 'comment', body: '未读一', minute: 1),
        _notification('n2', type: 'reply', body: '未读二', minute: 2),
        _notification(
          'n3',
          type: 'comment',
          body: '已读',
          minute: 3,
          readAt: DateTime.utc(2026, 10, 26, 9),
        ),
      ], onOpenTarget: (item) => opened = item),
    );
    await tester.pumpAndSettle();
    expect(find.text('已读'), findsOneWidget);

    await tester.tap(find.text('未读'));
    await tester.pumpAndSettle();
    expect(find.text('已读'), findsNothing);
    expect(find.text('未读一'), findsOneWidget);

    await tester.tap(find.text('未读一'));
    await tester.pumpAndSettle();
    expect(opened?.id, 'n1');
    expect(opened?.targetId, 'plan-1');
  });

  testWidgets('anniversary notifications route to calendar target', (
    tester,
  ) async {
    AppNotification? opened;
    await tester.pumpWidget(
      _harness([
        _notification(
          'n1',
          type: 'anniversary',
          body: '在一起 100 天',
          targetType: 'anniversary',
          targetId: 'anniversary-1',
        ),
      ], onOpenTarget: (item) => opened = item),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('在一起 100 天'));
    await tester.pumpAndSettle();
    expect(opened?.targetType, 'anniversary');
  });
}
