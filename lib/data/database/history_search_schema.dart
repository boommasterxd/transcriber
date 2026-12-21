import 'package:drift/drift.dart';

String normalizeTitleSearch(String text) =>
    text.replaceAll('\u0000', '').toLowerCase();

/// Runs inside the schema transaction after title normalization.
Future<void> createHistorySearchSchema(GeneratedDatabase database) async {
  final availability = await database
      .customSelect(
        "SELECT sqlite_compileoption_used('ENABLE_FTS5') AS enabled",
      )
      .getSingle();
  final indexTitles = availability.read<int>('enabled') == 1;
  await database.customStatement(
    'CREATE TABLE notes_history_state ('
    'singleton INTEGER PRIMARY KEY CHECK (singleton = 1), '
    'revision INTEGER NOT NULL CHECK (revision >= 0), '
    'title_index INTEGER NOT NULL CHECK (title_index IN (0, 1)))',
  );
  await database.customStatement(
    'INSERT INTO notes_history_state VALUES (1, 0, ?)',
    [indexTitles ? 1 : 0],
  );
  if (indexTitles) {
    await database.customStatement(
      "CREATE VIRTUAL TABLE notes_title_search USING fts5(title_search, "
      "content='notes', tokenize='trigram case_sensitive 1')",
    );
    await database.customStatement(
      "INSERT INTO notes_title_search(notes_title_search) VALUES ('rebuild')",
    );
    await database.customStatement(
      'INSERT INTO notes_title_search(notes_title_search, rank) '
      "VALUES ('secure-delete', 1)",
    );
  }
  await _createHistoryTriggers(database, indexTitles);
}

Future<void> _createHistoryTriggers(
  GeneratedDatabase database,
  bool indexTitles,
) async {
  const addTitle =
      'INSERT INTO notes_title_search(rowid, title_search) '
      'VALUES (new.rowid, new.title_search);';
  const removeTitle =
      'INSERT INTO notes_title_search(notes_title_search, rowid, title_search) '
      "VALUES ('delete', old.rowid, old.title_search);";
  final changes = {
    'insert': ('INSERT', indexTitles ? addTitle : ''),
    'delete': ('DELETE', indexTitles ? removeTitle : ''),
    'update': (
      'UPDATE OF title_search',
      indexTitles ? '$removeTitle $addTitle' : '',
    ),
  };
  for (final MapEntry(key: name, value: (event, indexSql)) in changes.entries) {
    await database.customStatement(
      'CREATE TRIGGER notes_history_$name AFTER $event ON notes BEGIN '
      'UPDATE notes_history_state SET revision = revision + 1; '
      '$indexSql END',
    );
  }
}

/// Exact one- and two-code-point postings in keyset order, independent of FTS5.
Future<void> createShortTitleIndex(GeneratedDatabase db) async {
  await db.customStatement('''
    CREATE TABLE title_terms (
      term TEXT NOT NULL, created_at INTEGER NOT NULL, id TEXT NOT NULL,
      PRIMARY KEY (term, created_at DESC, id DESC)
    ) WITHOUT ROWID
  ''');
  await db.customStatement('CREATE INDEX title_terms_note ON title_terms(id)');
  const remove = 'DELETE FROM title_terms WHERE id = old.id;';
  for (final (name, event, body) in [
    ('insert', 'INSERT', _postings('new')),
    ('delete', 'DELETE', remove),
    (
      'update',
      'UPDATE OF title_search, created_at, id',
      '$remove ${_postings("new")}',
    ),
  ]) {
    await db.customStatement(
      'CREATE TRIGGER title_terms_$name AFTER $event ON notes BEGIN $body END',
    );
  }
  await _backfillTerms(db);
}

Future<void> _backfillTerms(GeneratedDatabase db) async {
  int? after;
  while (true) {
    final rows = await db
        .customSelect(
          'SELECT rowid AS key FROM notes ${after == null ? "" : "WHERE rowid > ?"} '
          'ORDER BY rowid LIMIT 128',
          variables: [if (after != null) Variable(after)],
        )
        .get();
    if (rows.isEmpty) return;
    after = rows.last.read<int>('key');
    await db.customStatement(
      _postings(
        'n',
        from: 'FROM (SELECT id, created_at, title_search FROM notes WHERE rowid BETWEEN ? AND ?) n',
      ),
      [rows.first.read<int>('key'), after],
    );
  }
}

String _postings(String row, {String from = ''}) =>
    '''
  INSERT INTO title_terms(term, created_at, id)
  WITH RECURSIVE chars(id, stamp, title, pos, len) AS (
    SELECT $row.id, $row.created_at, $row.title_search, 1, length($row.title_search)
    $from WHERE length($row.title_search) > 0
    UNION ALL
    SELECT id, stamp, title, pos + 1, len FROM chars WHERE pos < len
  )
  SELECT DISTINCT substr(title, pos, width), stamp, id
  FROM chars CROSS JOIN (SELECT 1 AS width UNION ALL SELECT 2)
  WHERE pos + width - 1 <= len;
''';
