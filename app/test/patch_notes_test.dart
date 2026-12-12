import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/patch_notes.dart';
import 'package:nightfall/ui/screens/patch_notes.dart';

void main() {
  testWidgets('a generated PR entry has a date and precedes Winter Update', (tester) async {
    final patches = decodePatches('''
    [
      {"id": "pr-123", "title": "Spring Balance Update", "date": "2026-03-05", "sections": [{"heading": "Balance", "items": [["Ranger", "Faster dash."]]}]},
      {"id": "winter", "title": "Winter Update", "sections": []}
    ]
    ''');
    expect(patches.first.id, 'pr-123');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PatchNotesScreen(patches: patches, onBack: () {}))));
    expect(find.text('2026-03-05'), findsOneWidget);
    expect(find.textContaining('Faster dash.', findRichText: true), findsOneWidget);
    expect(tester.getTopLeft(find.text('Spring Balance Update')).dy, lessThan(tester.getTopLeft(find.text('Winter Update')).dy));
  });
}
