import 'package:Cartoria/data/sync/sync_config.dart';
import 'package:Cartoria/util/commit_url.dart';
import 'package:flutter_test/flutter_test.dart';

SyncConfig _cfg(SyncProviderKind p, {String? host}) => SyncConfig(
      id: 'c',
      name: 'n',
      provider: p,
      host: host,
      owner: 'o',
      repo: 'r',
    );

void main() {
  test('github public → /commit/', () {
    expect(commitUrlFor(_cfg(SyncProviderKind.github), 'abc'),
        'https://github.com/o/r/commit/abc');
  });
  test('gitlab public → /-/commit/', () {
    expect(commitUrlFor(_cfg(SyncProviderKind.gitlab), 'abc'),
        'https://gitlab.com/o/r/-/commit/abc');
  });
  test('self-hosted host preserved', () {
    expect(
        commitUrlFor(
            _cfg(SyncProviderKind.gitlab, host: 'git.example.com'), 'abc'),
        'https://git.example.com/o/r/-/commit/abc');
  });
  test('null sha → null', () {
    expect(commitUrlFor(_cfg(SyncProviderKind.github), null), isNull);
    expect(commitUrlFor(_cfg(SyncProviderKind.github), ''), isNull);
  });
}