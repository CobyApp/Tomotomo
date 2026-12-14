import 'dart:convert';

import 'package:aichat/core/x_profile/x_profile_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a bare handle or @handle becomes a profile link', () {
    expect(XProfileReader.normalizeXUrl('@NASA'), 'https://x.com/NASA');
    expect(XProfileReader.normalizeXUrl('nasa_jp'), 'https://x.com/nasa_jp');
    expect(XProfileReader.normalizeXUrl('x.com/NASA'), 'https://x.com/NASA');
  });

  test('text that cannot be a handle is not looked up', () {
    expect(XProfileReader.normalizeXUrl('two words'), isNull);
    expect(XProfileReader.normalizeXUrl('@way_too_long_handle_x'), isNull);
    expect(XProfileReader.normalizeXUrl('home'), isNull,
        reason: 'reserved X paths are not profiles');
  });

  test('the syndication page yields name, handle, bio and a large avatar', () {
    final data = {
      'props': {
        'pageProps': {
          'timeline': {
            'entries': [
              {
                'content': {
                  'tweet': {
                    'full_text': 'Hello from orbit',
                    'user': {
                      'name': 'NASA',
                      'screen_name': 'NASA',
                      'description': 'Exploring the universe.',
                      'location': 'Earth',
                      'profile_image_url_https':
                          'https://pbs.twimg.com/profile_images/1/a_normal.jpg',
                    },
                  },
                },
              },
            ],
          },
        },
      },
    };
    final html =
        '<script id="__NEXT_DATA__" type="application/json">${jsonEncode(data)}</script>';
    final p = XProfileReader.parseSyndicationHtml(html, 'nasa')!;
    expect(p.name, 'NASA');
    expect(p.handle, 'NASA');
    expect(p.bio, 'Exploring the universe.');
    expect(p.avatarUrl, 'https://pbs.twimg.com/profile_images/1/a_400x400.jpg');
    expect(p.tweets, ['Hello from orbit']);
  });

  test('a retweeted author does not stand in for the profile owner', () {
    Map user(String sn) => {
      'name': sn,
      'screen_name': sn,
      'description': 'bio of $sn',
    };
    final data = {
      'entries': [
        {'retweeted': {'user': user('NASARoman')}},
        {'user': user('NASA')},
      ],
    };
    final html =
        '<script id="__NEXT_DATA__" type="application/json">${jsonEncode(data)}</script>';
    final p = XProfileReader.parseSyndicationHtml(html, 'nasa')!;
    expect(p.handle, 'NASA');
    expect(p.bio, 'bio of NASA');
  });

  test('a page with no profile in it is not a match', () {
    expect(XProfileReader.parseSyndicationHtml('<html></html>', 'x'), isNull);
    final others = jsonEncode({
      'user': {'name': 'Other', 'screen_name': 'other', 'description': 'x'},
    });
    expect(
      XProfileReader.parseSyndicationHtml(
        '<script id="__NEXT_DATA__" type="application/json">$others</script>',
        'nasa',
      ),
      isNull,
      reason: 'someone else on the page is not the profile asked for',
    );
  });
}
