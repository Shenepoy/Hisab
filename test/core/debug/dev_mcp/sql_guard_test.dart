import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/debug/dev_mcp/sql_guard.dart';

void main() {
  group('sqlLooksLikeWrite', () {
    test('allows reads', () {
      expect(sqlLooksLikeWrite('SELECT * FROM groups'), isFalse);
      expect(
        sqlLooksLikeWrite('WITH x AS (SELECT 1) SELECT * FROM x'),
        isFalse,
      );
      expect(sqlLooksLikeWrite('PRAGMA table_info(groups)'), isFalse);
      expect(
        sqlLooksLikeWrite("SELECT 'delete from groups' FROM expenses"),
        isFalse,
      );
    });

    test('flags writes unless comments hide them', () {
      expect(sqlLooksLikeWrite('DELETE FROM pending_writes'), isTrue);
      expect(sqlLooksLikeWrite('INSERT INTO groups (name) VALUES (1)'), isTrue);
      expect(
        sqlLooksLikeWrite('UPDATE expenses SET title = ? WHERE id = ?'),
        isTrue,
      );
      expect(sqlLooksLikeWrite('DROP TABLE groups'), isTrue);
      expect(sqlLooksLikeWrite('PRAGMA journal_mode=WAL'), isTrue);
      expect(sqlLooksLikeWrite('-- DELETE FROM groups\nSELECT 1'), isFalse);
    });
  });
}
