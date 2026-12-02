import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/entry_comment.dart';
import 'package:between_us/features/home/daily_qa_comments_repository.dart';
import 'package:between_us/features/home/daily_qa_comments_section.dart';
import 'package:between_us/features/timeline/entry_comments_section.dart';

class _FakeDailyQaCommentsRepository implements DailyQaCommentsRepository {
  _FakeDailyQaCommentsRepository([List<EntryComment>? initial])
    : items = List<EntryComment>.from(initial ?? const <EntryComment>[]);

  final List<EntryComment> items;
  int fetchCalls = 0;
  int createCalls = 0;
  String? lastBody;
  String? lastParentId;

  @override
  Future<List<EntryComment>> fetch({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
    int limit = 60,
    int offset = 0,
  }) async {
    fetchCalls++;
    final sorted = List<EntryComment>.from(items)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return sorted.skip(offset).take(limit).toList();
  }

  @override
  Future<void> create({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
    required String authorId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
  }) async {
    createCalls++;
    lastBody = body;
    lastParentId = parentCommentId;
    items.add(
      EntryComment(
        id: 'new-$createCalls',
        coupleSpaceId: spaceId,
        entryType: 'daily_question',
        entryId: questionId,
        authorProfileId: authorId,
        body: body,
        createdAt: DateTime(2026, 10, 24, 12, createCalls),
        parentCommentId: parentCommentId,
        replyToProfileId: replyToProfileId,
        questionDate: questionDate,
      ),
    );
  }

  @override
  Future<void> archive(String commentId) async {
    final index = items.indexWhere((item) => item.id == commentId);
    if (index >= 0) {
      items[index] = items[index].markDeleted(DateTime(2026, 10, 24, 13));
    }
  }

  @override
  Stream<List<EntryComment>> watch({
    required String spaceId,
    required DateTime questionDate,
    required String questionId,
  }) => const Stream.empty();
}

EntryComment _comment({
  required String id,
  required String author,
  required String body,
  bool deleted = false,
  String? parentId,
}) {
  return EntryComment(
    id: id,
    coupleSpaceId: 'space-1',
    entryType: 'daily_question',
    entryId: 'q-1',
    authorProfileId: author,
    body: body,
    createdAt: DateTime(2026, 10, 24, 10),
    deletedAt: deleted ? DateTime(2026, 10, 24, 11) : null,
    parentCommentId: parentId,
    questionDate: DateTime(2026, 10, 24),
  );
}

Widget _wrap(Widget child) {
  final controller = AppController();
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('zh', 'CN'),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('comments stay locked until both answers open', (tester) async {
    final repository = _FakeDailyQaCommentsRepository();
    await tester.pumpWidget(
      _wrap(
        DailyQaCommentsSection(
          spaceId: 'space-1',
          questionId: 'q-1',
          questionDate: DateTime(2026, 10, 24),
          selfProfileId: 'alice',
          selfName: '小满',
          partnerName: '阿澈',
          unlocked: false,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('我们的悄悄话'), findsOneWidget);
    expect(find.text('等你们都回答后，悄悄话就打开'), findsOneWidget);
    expect(find.text('写评论'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(repository.fetchCalls, 0);
  });

  testWidgets('unlocked comments show authors and can be sent', (tester) async {
    final repository = _FakeDailyQaCommentsRepository([
      _comment(id: 'c-1', author: 'bob', body: '今天也想你'),
    ]);
    await tester.pumpWidget(
      _wrap(
        DailyQaCommentsSection(
          spaceId: 'space-1',
          questionId: 'q-1',
          questionDate: DateTime(2026, 10, 24),
          selfProfileId: 'alice',
          selfName: '小满',
          partnerName: '阿澈',
          unlocked: true,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('我们的悄悄话'), findsOneWidget);
    expect(find.text('阿澈'), findsOneWidget);
    expect(find.text('今天也想你'), findsOneWidget);

    await tester.tap(find.text('写评论'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '一起去散步吧');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();

    expect(repository.createCalls, 1);
    expect(repository.lastBody, '一起去散步吧');
    expect(find.text('一起去散步吧'), findsOneWidget);
  });

  testWidgets('deleted root keeps its replies visible without actions', (
    tester,
  ) async {
    final comments = [
      _comment(id: 'root', author: 'alice', body: '旧话', deleted: true),
      _comment(id: 'reply', author: 'bob', body: '我还记得', parentId: 'root'),
    ];
    await tester.pumpWidget(
      _wrap(
        EntryCommentsSection(
          entryOwnerId: '',
          comments: comments,
          selfProfileId: 'alice',
          resolveAuthorName: (id) => id == 'alice' ? '小满' : '阿澈',
          onSubmit:
              ({required body, parentCommentId, replyToProfileId}) async {},
          onDelete: (_) async {},
          title: '我们的悄悄话',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('这条评论已删除'), findsOneWidget);
    expect(find.text('我还记得'), findsOneWidget);
    expect(find.text('删除'), findsNothing);
    expect(find.text('回复'), findsOneWidget);
  });
}
