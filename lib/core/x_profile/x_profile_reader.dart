import 'dart:convert';

import 'package:http/http.dart' as http;

/// Result of reading an X profile page as text (via reader proxy).
class XReadablePage {
  const XReadablePage({required this.text, this.profileImageUrl});

  final String text;

  /// First HTTPS profile image URL found (e.g. pbs.twimg.com), if any.
  final String? profileImageUrl;
}

/// Who an X handle belongs to, shown before importing.
class XProfilePreview {
  const XProfilePreview({
    required this.name,
    required this.handle,
    required this.bio,
    this.avatarUrl,
  });

  final String name;
  final String handle;
  final String bio;
  final String? avatarUrl;
}

/// Everything read from a profile: shown as a preview, fed to the persona.
class XProfileData {
  const XProfileData({
    required this.name,
    required this.handle,
    required this.bio,
    required this.location,
    required this.avatarUrl,
    required this.tweets,
  });

  final String name;
  final String handle;
  final String bio;
  final String location;
  final String? avatarUrl;
  final List<String> tweets;
}

/// Fetches a public X (Twitter) profile URL as plain text via a reader proxy.
///
/// Uses Jina AI Reader (`r.jina.ai`). X may return login walls; a second request
/// tries image-summary headers. [profileImageUrl] is parsed from markdown/text.
class XProfileReader {
  XProfileReader({Duration? timeout})
    : _timeout = timeout ?? const Duration(seconds: 28);

  final Duration _timeout;

  static final RegExp _xHost = RegExp(
    r'^(?:https?://)?(?:www\.)?(?:x\.com|twitter\.com)/',
    caseSensitive: false,
  );

  static final RegExp _handleOnly = RegExp(r'^@?([A-Za-z0-9_]{1,15})$');

  /// Twitter/X CDN profile images (allowlist for suggested avatar).
  static final RegExp twimgProfileImagePattern = RegExp(
    r'https://pbs\.twimg\.com/profile_images/\d+/[A-Za-z0-9_.\-]+(?:\?[^\s)\]"<>]*)?',
    caseSensitive: false,
  );

  /// First profile image URL in [text], or null.
  static String? extractProfileImageUrlFromText(String text) {
    final m = twimgProfileImagePattern.firstMatch(
      text.replaceAll('&amp;', '&'),
    );
    final raw = m?.group(0)?.trim();
    if (raw == null || raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    return uri
        .replace(queryParameters: {...uri.queryParameters, 'name': '400x400'})
        .toString();
  }

  /// Returns canonical `https://x.com/username` or null if not an X/Twitter profile URL.
  static String? normalizeXUrl(String input) {
    var s = input.trim();
    if (s.isEmpty) return null;
    // A bare "@handle" or "handle" (X usernames: letters, digits, _, ≤15).
    final handle = _handleOnly.firstMatch(s);
    if (handle != null) s = 'x.com/${handle.group(1)}';
    if (!s.startsWith('http')) {
      s = 'https://$s';
    }
    final uri = Uri.tryParse(s);
    if (uri == null) return null;
    var host = uri.host.toLowerCase();
    if (host.startsWith('www.')) host = host.substring(4);
    if (host != 'x.com' &&
        host != 'twitter.com' &&
        host != 'mobile.twitter.com' &&
        host != 'mobile.x.com') {
      return null;
    }
    var path = uri.path;
    if (path.isEmpty || path == '/') return null;
    var segments = path.split('/').where((e) => e.isNotEmpty).toList();
    if (segments.isEmpty) return null;

    // x.com/i/user/123 → keep path (reader may still fail)
    final first = segments.first.toLowerCase();
    const reserved = {
      'home',
      'search',
      'explore',
      'settings',
      'i',
      'intent',
      'share',
      'login',
      'signup',
      'compose',
    };
    if (reserved.contains(first)) return null;

    // x.com/user/status/… → profile root only for persona import
    if (segments.length >= 2) {
      final second = segments[1].toLowerCase();
      if (second == 'status' ||
          second == 'photo' ||
          second == 'video' ||
          second == 'communitynotes') {
        segments = [segments[0]];
      }
    }

    return Uri(
      scheme: 'https',
      host: 'x.com',
      pathSegments: segments,
      queryParameters: uri.queryParameters.isEmpty ? null : uri.queryParameters,
    ).toString();
  }

  /// Internal only — never displayed. The caller logs this and shows the
  /// localized `characterImportFromXError` instead, so the text stays English
  /// on purpose; the doc used to claim it was the user-facing Korean message,
  /// which would have made someone "fix" it by surfacing it untranslated.
  static const String _fetchFailedMessage = 'X profile fetch failed';

  /// A realistic browser User-Agent for the syndication request.
  static const String _userAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/125.0.0.0 Safari/537.36';

  /// First path segment (the @username) of a normalized X URL, or null.
  static String? _usernameFromUrl(String canonicalXUrl) {
    final uri = Uri.tryParse(canonicalXUrl);
    if (uri == null) return null;
    final segs = uri.pathSegments.where((e) => e.isNotEmpty).toList();
    if (segs.isEmpty) return null;
    final u = segs.first.trim();
    if (u.isEmpty || u == 'i') return null;
    return u;
  }

  /// Profiles fetched in the last few minutes, by lower-case username. The
  /// preview and the import that follows it read the same profile; without
  /// this the import fetched it again, and the endpoint rate-limits quickly.
  static final Map<String, (DateTime, XProfileData)> _cache = {};
  static const _cacheFor = Duration(minutes: 5);

  /// Keyless path: X's public syndication (embed) endpoint returns the profile
  /// (name, bio, avatar, recent posts) as JSON — unlike r.jina.ai, it does not
  /// block anonymous access to x.com. Null when the profile has nothing
  /// usable; throws on network or HTTP failure.
  Future<XProfileData?> _fetchProfile(String username) async {
    final key = username.toLowerCase();
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.$1) < _cacheFor) {
      return hit.$2;
    }
    final uri = Uri.parse(
      'https://syndication.twitter.com/srv/timeline-profile/screen-name/$username',
    );
    final res = await http
        .get(uri, headers: {'User-Agent': _userAgent, 'Accept': 'text/html'})
        .timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw http.ClientException('HTTP ${res.statusCode}', uri);
    }
    final profile = parseSyndicationHtml(
      utf8.decode(res.bodyBytes, allowMalformed: true),
      username,
    );
    if (profile != null) _cache[key] = (DateTime.now(), profile);
    return profile;
  }

  /// Reads the profile out of the syndication page's `__NEXT_DATA__` JSON.
  static XProfileData? parseSyndicationHtml(String html, String username) {
    final m = RegExp(
      r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>',
      dotAll: true,
    ).firstMatch(html);
    if (m == null) return null;
    dynamic data;
    try {
      data = jsonDecode(m.group(1)!);
    } catch (_) {
      return null;
    }

    // The timeline also holds retweets and quotes, whose authors are other
    // users. Taking the first user found showed (and imported) the wrong
    // person — "@NASA" came back as @NASARoman. Only the requested handle
    // counts; a page without it is treated as not found.
    Map? owner;
    final tweets = <String>[];
    void walk(dynamic o) {
      if (o is Map) {
        if (o.containsKey('screen_name') && o.containsKey('name')) {
          final sn = (o['screen_name'] as String?)?.trim().toLowerCase();
          if (owner == null && sn == username.toLowerCase()) owner = o;
        }
        final ft = o['full_text'];
        if (ft is String && ft.trim().isNotEmpty && tweets.length < 40) {
          tweets.add(ft.trim());
        }
        for (final v in o.values) {
          walk(v);
        }
      } else if (o is List) {
        for (final v in o) {
          walk(v);
        }
      }
    }

    walk(data);
    final user = owner;
    if (user == null) return null;
    String? field(String k) => (user[k] as String?)?.trim();
    final name = field('name');
    final handle = field('screen_name');
    final description = field('description');
    final location = field('location');
    final img = field('profile_image_url_https');
    final avatar = (img == null || img.isEmpty) ? null : img;
    if ((name == null || name.isEmpty) &&
        (description == null || description.isEmpty) &&
        tweets.isEmpty) {
      return null;
    }
    return XProfileData(
      name: name ?? '',
      handle: (handle == null || handle.isEmpty) ? username : handle,
      bio: description ?? '',
      location: location ?? '',
      // `_normal.jpg` → `_400x400.jpg` for a higher-res avatar.
      avatarUrl: avatar?.replaceAll(RegExp(r'_normal\.'), '_400x400.'),
      tweets: tweets,
    );
  }

  static XReadablePage? _toReadable(XProfileData p) {
    final buf = StringBuffer();
    if (p.name.isNotEmpty) buf.writeln('Name: ${p.name}');
    buf.writeln('X: @${p.handle}');
    if (p.bio.isNotEmpty) buf.writeln('Bio: ${p.bio}');
    if (p.location.isNotEmpty) buf.writeln('Location: ${p.location}');
    if (p.tweets.isNotEmpty) {
      buf.writeln('\nRecent posts:');
      for (final t in p.tweets) {
        buf.writeln('- ${t.replaceAll('\n', ' ').trim()}');
      }
    }
    var text = buf.toString().trim();
    if (text.length < 20) return null;
    if (text.length > 14000) text = text.substring(0, 14000);
    return XReadablePage(text: text, profileImageUrl: p.avatarUrl);
  }

  /// Who [input] (a profile link, "@handle" or "handle") points at, for the
  /// user to confirm before importing. Null when there is no such profile, or
  /// it cannot be read right now.
  Future<XProfilePreview?> fetchPreview(String input) async {
    final canonical = normalizeXUrl(input);
    if (canonical == null) return null;
    final username = _usernameFromUrl(canonical);
    if (username == null) return null;
    try {
      final p = await _fetchProfile(username);
      if (p == null) return null;
      return XProfilePreview(
        name: p.name,
        handle: p.handle,
        bio: p.bio,
        avatarUrl: p.avatarUrl,
      );
    } catch (_) {
      return null;
    }
  }

  /// GET reader text for [canonicalXUrl] (must be normalized).
  Future<XReadablePage> fetchReadablePage(String canonicalXUrl) async {
    if (!_xHost.hasMatch(canonicalXUrl)) {
      throw FormatException('Not an X/Twitter URL: $canonicalXUrl');
    }
    final username = _usernameFromUrl(canonicalXUrl);
    if (username != null) {
      try {
        final p = await _fetchProfile(username);
        final page = p == null ? null : _toReadable(p);
        if (page != null) return page;
      } catch (_) {}
    }
    throw Exception(_fetchFailedMessage);
  }
}
