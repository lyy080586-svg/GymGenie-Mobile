import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/chat_deletion_harness.dart';

void main() {
  testWidgets('Delete for Me remains hidden after reopening this conversation',
      (tester) async {
    final repository = ChatDeletionRepository();
    await tester.pumpWidget(buildChatDeletionApp(repository, 'owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trainer Ada').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Message options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete for me'));
    await tester.pumpAndSettle();
    expect(repository.deletedForMe, isEmpty);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(repository.deletedForMe, contains('message-own'));
    expect(find.text('My message'), findsNothing);

    await tester.tap(find.text('Trainer Ada').first);
    await tester.pumpAndSettle();
    expect(find.text('My message'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });
}
