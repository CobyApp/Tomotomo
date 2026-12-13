import 'package:aichat/core/network/network_kind.dart';
import 'package:aichat/core/ui/paper/paper_theme.dart';
import 'package:aichat/data/on_device/on_device_ai_runtime.dart';
import 'package:aichat/data/on_device/on_device_model_manager.dart';
import 'package:aichat/domain/on_device/on_device_model_snapshot.dart';
import 'package:aichat/domain/repositories/profile_repository.dart';
import 'package:aichat/presentation/locale/locale_notifier.dart';
import 'package:aichat/presentation/on_device/model_download_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

final class _StubProfiles implements ProfileRepository {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

final class _StubRuntime implements OnDeviceAiRuntime {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

/// A manager frozen in one phase that records install requests.
class _FakeManager extends OnDeviceModelManager {
  _FakeManager(this.phase) : super(_StubRuntime());
  final OnDeviceModelPhase phase;
  int installs = 0;

  @override
  OnDeviceModelSnapshot get snapshot => OnDeviceModelSnapshot(phase: phase);
  @override
  bool get isReady => phase == OnDeviceModelPhase.ready;
  @override
  Future<void> install() async => installs++;
  @override
  Future<void> retryInstall() async => installs++;
}

void main() {
  late Future<bool> Function() realCheck;
  setUp(() => realCheck = NetworkKind.isOnMobileData);
  tearDown(() => NetworkKind.isOnMobileData = realCheck);

  Widget host(_FakeManager m, {bool waiting = false}) => MultiProvider(
    providers: [
      ChangeNotifierProvider<LocaleNotifier>(
        create: (_) => LocaleNotifier(_StubProfiles(), initialLanguage: 'ko'),
      ),
      ChangeNotifierProvider<OnDeviceModelManager>.value(value: m),
    ],
    child: MaterialApp(
      theme: PaperTheme.light,
      home: Scaffold(
        body: Center(
          child: ModelDownloadPill(manager: m, waitingForWifi: waiting),
        ),
      ),
    ),
  );

  testWidgets('not installed: offers a download button', (tester) async {
    NetworkKind.isOnMobileData = () async => false;
    final m = _FakeManager(OnDeviceModelPhase.notInstalled);
    await tester.pumpWidget(host(m));
    expect(find.text('대화 엔진이 아직 없어요'), findsOneWidget);
    await tester.tap(find.text('받기'));
    await tester.pumpAndSettle();
    expect(m.installs, 1);
  });

  testWidgets('waiting for Wi-Fi: says so and offers to start now', (
    tester,
  ) async {
    NetworkKind.isOnMobileData = () async => true;
    final m = _FakeManager(OnDeviceModelPhase.notInstalled);
    await tester.pumpWidget(host(m, waiting: true));
    expect(find.text('Wi‑Fi에 연결되면 받을게요'), findsOneWidget);

    await tester.tap(find.text('지금 받기'));
    await tester.pumpAndSettle();
    // On mobile data it asks before pulling 2.6 GB.
    expect(find.text('모바일 데이터로 받을까요?'), findsOneWidget);
    await tester.tap(find.text('Wi‑Fi에서 받기'));
    await tester.pumpAndSettle();
    expect(m.installs, 0);
  });

  testWidgets('retry on mobile data starts only after the user agrees', (
    tester,
  ) async {
    NetworkKind.isOnMobileData = () async => true;
    final m = _FakeManager(OnDeviceModelPhase.error);
    await tester.pumpWidget(host(m));
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('모바일 데이터로 받을까요?'), findsOneWidget);
    // In the error state the card says 다시 시도, so this is the dialog's.
    await tester.tap(find.text('지금 받기'));
    await tester.pumpAndSettle();
    expect(m.installs, 1);
  });
}
