import 'dart:convert';

import 'package:aichat/core/report/report_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _url = 'https://docs.google.com/forms/d/e/test/formResponse';
const _field = 'entry.1';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ReportOutbox outbox(http.Client client, {bool configured = true}) =>
      ReportOutbox(
        client: client,
        formUrl: configured ? _url : '',
        formField: configured ? _field : '',
      );

  test('a report is posted to the form as one JSON field', () async {
    final posted = <Map<String, String>>[];
    final client = MockClient((req) async {
      expect(req.url.toString(), _url);
      posted.add(Uri.splitQueryString(req.body));
      return http.Response('', 200);
    });

    final result = await outbox(client).submit({'reason': 'offensive'});

    expect(result, ReportResult.sent);
    expect(posted, hasLength(1));
    expect(jsonDecode(posted.single[_field]!), {'reason': 'offensive'});
    expect(await ReportOutbox.pendingCount(), 0);
  });

  test('offline: the report is kept, then sent by a later flush', () async {
    var online = false;
    var delivered = 0;
    final client = MockClient((req) async {
      if (!online) throw http.ClientException('offline');
      delivered++;
      return http.Response('', 200);
    });
    final box = outbox(client);

    expect(await box.submit({'reason': 'wrong'}), ReportResult.queued);
    expect(await ReportOutbox.pendingCount(), 1);

    online = true;
    expect(await box.flush(), 1);
    expect(delivered, 1);
    expect(await ReportOutbox.pendingCount(), 0);
  });

  test('a server error keeps the report', () async {
    final client = MockClient((_) async => http.Response('', 500));
    expect(await outbox(client).submit({'r': 1}), ReportResult.queued);
    expect(await ReportOutbox.pendingCount(), 1);
  });

  test('a build without a form queues without trying the network', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('', 200);
    });
    final result = await outbox(client, configured: false).submit({'r': 1});
    expect(result, ReportResult.queued);
    expect(calls, 0);
    expect(await ReportOutbox.pendingCount(), 1);
  });

  test('the queue keeps only the newest reports', () async {
    final client = MockClient((_) async => http.Response('', 500));
    final box = outbox(client);
    for (var i = 0; i < ReportOutbox.maxQueued + 5; i++) {
      await box.submit({'i': i});
    }
    final prefs = await SharedPreferences.getInstance();
    final kept = prefs.getStringList('report_outbox')!;
    expect(kept, hasLength(ReportOutbox.maxQueued));
    expect(jsonDecode(kept.first), {'i': 5});
  });
}
