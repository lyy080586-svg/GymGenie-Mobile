import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/chat_deletion_harness.dart';

void main() {
  testWidgets(
      'sender confirms Delete for Everyone before the RPC and tombstone',
      (tester) async {
    final repository = ChatDeletionRepository();
    await tester.pumpWidget(buildChatDeletionApp(repository, 'owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trainer Ada').first);
    await tester.pumpAndSettle();
    expect(find.text('My message'), findsOneWidget);
    await tester.tap(find.byTooltip('Message options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete for everyone'));
    await tester.pumpAndSettle();
    expect(repository.deletedForEveryone, isNull);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(repository.deletedForEveryone, 'message-own');
    expect(find.text('My message'), findsNothing);
    expect(find.text('This message was deleted'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });
}
