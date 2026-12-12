import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef Patch = ({String id, String title, String date, List<(String, List<(String, String)>)> sections});

Future<List<Patch>> loadPatches() async {
  try {
    return decodePatches(await rootBundle.loadString('assets/patch_notes.json'));
  } catch (error) {
    // A failed asset request must not keep the player out of the game.
    debugPrint('Could not load patch notes: $error');
    return [];
  }
}

List<Patch> decodePatches(String source) {
  final entries = jsonDecode(source) as List;
  return [
    for (final entry in entries)
      (
        id: entry['id'] as String,
        title: entry['title'] as String,
        date: entry['date'] as String? ?? '',
        sections: [
          for (final section in entry['sections'] as List)
            (
              section['heading'] as String,
              [for (final item in section['items'] as List) (item[0] as String, item[1] as String)],
            ),
        ],
      ),
  ];
}
