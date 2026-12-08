import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('revokes only TRUNCATE, REFERENCES and TRIGGER from client roles', () {
    final sql = File(
      'supabase/migrations/20261208060125_revoke_unneeded_table_privileges.sql',
    ).readAsStringSync().replaceAll('\r\n', '\n').toLowerCase();

    expect(
      sql,
      contains(
        'revoke truncate, references, trigger on table %i.%i from anon, authenticated',
      ),
    );
    expect(sql, contains("where schemaname = 'public'"));
    expect(sql, isNot(contains('revoke select')));
    expect(sql, isNot(contains('revoke insert')));
    expect(sql, isNot(contains('revoke update')));
    expect(sql, isNot(contains('revoke delete')));
    expect(sql, isNot(contains('revoke all')));
    expect(sql, isNot(contains('disable row level security')));
  });
}
