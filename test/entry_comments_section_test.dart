import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/entry_comment.dart';
import 'package:between_us/features/timeline/entry_comments_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

EntryComment _comment(
  String id, {
  required String author,
  required String body,
  String? parentId,
  String? replyTo,
  int minute = 0,
  bool deleted = false,
}) {
  final created = DateTime.utc(2026, 10, 26, 9, minute);
  return EntryComment(
    id: id,
    coupleSpaceId: 'space-a',
    entryType: 'plan',
    entryId: 'plan-1',
    authorProfileId: author,
    body: deleted ? '[deleted]' : body,
    createdAt: created,
    parentCommentId: parentId,
    replyToProfileId: replyTo,
    deletedAt: deleted ? DateTime.utc(2026, 10, 26, 10) : null,
  );
}

Widget _harness({
  required List<EntryComment> comments,
  required String selfProfileId,
  required String entryOwnerId,
  CommentSubmitCallback? onSubmit,
  CommentDeleteCallback? onDelete,
}) {
  final controller = AppController();
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('zh', 'CN'),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: EntryCommentsSection(
            entryOwnerId: entryOwnerId,
            comments: comments,
            selfProfileId: selfProfileId,
            resolveAuthorName: (id) => switch (id) {
              'a' => '小 A',
              'b' => '小 B',
              _ => id,
            },
            onSubmit:
                onSubmit ??
                ({required body, parentCommentId, replyToProfileId}) async {},
            onDelete: onDelete ?? (comment) async {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('empty comments show the friendly empty state', (tester) async {
    await tester.pumpWidget(
      _harness(comments: const [], selfProfileId: 'a', entryOwnerId: 'a'),
    );
    expect(find.text('评论 0'), findsOneWidget);
    expect(find.text('还没有评论，说点什么吧'), findsOneWidget);
  });

  testWidgets('collapses to the latest three roots and expands', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        comments: [
          for (var i = 1; i <= 4; i++)
            _comment('c$i', author: 'a', body: '评论$i', minute: i),
        ],
        selfProfileId: 'a',
        entryOwnerId: 'a',
      ),
    );
    expect(find.text('评论4'), findsOneWidget);
    expect(find.text('评论3'), findsOneWidget);
    expect(find.text('评论2'), findsOneWidget);
    expect(find.text('评论1'), findsNothing);
    expect(find.text('查看全部 4 条评论'), findsOneWidget);

    await tester.tap(find.text('查看全部 4 条评论'));
    await tester.pumpAndSettle();
    expect(find.text('评论1'), findsOneWidget);
    expect(find.text('收起评论'), findsOneWidget);
  });

  testWidgets('reply mode stores the root and target and displays A 回复 B', (
    tester,
  ) async {
    String? sentParent;
    String? sentTarget;
    String? sentBody;
    await tester.pumpWidget(
      _harness(
        comments: [
          _comment('root', author: 'b', body: '一起去看海', minute: 1),
          _comment(
            'reply',
            author: 'a',
            body: '好呀',
            parentId: 'root',
            replyTo: 'b',
            minute: 2,
          ),
        ],
        selfProfileId: 'a',
        entryOwnerId: 'b',
        onSubmit: ({required body, parentCommentId, replyToProfileId}) async {
          sentBody = body;
          sentParent = parentCommentId;
          sentTarget = replyToProfileId;
        },
      ),
    );
    expect(find.textContaining('回复 小 B'), findsWidgets);

    await tester.tap(find.text('回复').first);
    await tester.pumpAndSettle();
    expect(find.text('回复 @小 B'), findsWidgets);

    await tester.enterText(find.byType(TextField), '那走吧');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();

    expect(sentBody, '那走吧');
    expect(sentParent, 'root');
    expect(sentTarget, 'b');
  });

  testWidgets('deleted root keeps other users replies under a tombstone', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        comments: [
          _comment(
            'root',
            author: 'b',
            body: 'original secret',
            deleted: true,
            minute: 1,
          ),
          _comment(
            'reply',
            author: 'a',
            body: 'reply survives',
            parentId: 'root',
            replyTo: 'b',
            minute: 2,
          ),
        ],
        selfProfileId: 'a',
        entryOwnerId: 'b',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('这条评论已删除'), findsOneWidget);
    expect(find.text('reply survives'), findsOneWidget);
    expect(find.text('original secret'), findsNothing);
    expect(find.text('评论 1'), findsOneWidget);
  });

  testWidgets('delete entry only appears for author or entry owner', (
    tester,
  ) async {
    final comments = [
      _comment('a', author: 'a', body: 'A 的评论', minute: 1),
      _comment('b', author: 'b', body: 'B 的评论', minute: 2),
    ];

    await tester.pumpWidget(
      _harness(comments: comments, selfProfileId: 'b', entryOwnerId: 'a'),
    );
    // B owns comment b and the entry belongs to A: B can delete only own.
    await tester.tap(find.text('删除').first);
    await tester.pumpAndSettle();
    expect(find.text('删除这条评论？'), findsOneWidget);
    expect(find.text('删除后双方都将看不到这条评论。'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // Owner A can delete either comment.
    await tester.pumpWidget(
      _harness(comments: comments, selfProfileId: 'a', entryOwnerId: 'a'),
    );
    expect(find.text('删除'), findsNWidgets(2));
  });
}
