import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/constants/app_config.dart';

void main() {
  test('developer links use the canonical public identity', () {
    expect(githubDeveloperUsername, 'Shenepoy');
    expect(twitterDeveloperUsername, 'Shenepoy');
    expect(githubDeveloperProfileUrl, 'https://github.com/Shenepoy');
    expect(
      githubDeveloperAvatarUrl,
      'https://github.com/Shenepoy.png?size=160',
    );
    expect(twitterDeveloperProfileUrl, 'https://x.com/Shenepoy');
    expect(githubDonateUrl, 'https://github.com/sponsors/Shenepoy');
  });
}
