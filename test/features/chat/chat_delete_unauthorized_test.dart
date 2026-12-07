import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/chat_deletion_harness.dart';

void main() {
  testWidgets('message receiver cannot choose Delete for Everyone',
      (tester) async {
    final repository = ChatDeletionRepository(callerRole: 'trainer');
    await tester.pumpWidget(buildChatDeletionApp(repository, 'trainer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gym Owner').first);
    await tester.pumpAndSettle();
    expect(find.text('Their message'), findsOneWidget);
    await tester.tap(find.byTooltip('Message options').first);
    await tester.pumpAndSettle();

    expect(find.text('Delete for me'), findsOneWidget);
    expect(find.text('Delete for everyone'), findsNothing);
    expect(repository.deletedForEveryone, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await repository.dispose();
  });
}
