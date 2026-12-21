import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef LibraryEntry = ({String id, String title});

/// The library owns the selection. A completed route can select a saved
/// entry without keeping the transcript or its processing session alive.
final librarySelectionProvider =
    NotifierProvider.autoDispose<LibrarySelection, LibraryEntry?>(
      LibrarySelection.new,
    );

class LibrarySelection extends Notifier<LibraryEntry?> {
  @override
  LibraryEntry? build() => null;

  void clearIfSelected(String id) {
    if (state?.id == id) state = null;
  }

  void select(String id, String title) => state = (id: id, title: title);
}
