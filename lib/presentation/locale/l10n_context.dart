import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_strings.dart';
import 'locale_notifier.dart';

extension L10nBuildContext on BuildContext {
  /// Localized string; rebuilds when [LocaleNotifier] changes.
  ///
  /// Only subscribes while a frame is being built. Tap handlers and async
  /// callbacks call this too (to title a confirm dialog, say), and a listening
  /// lookup there trips provider's assertion, so the report and delete
  /// dialogs silently failed to open in debug builds.
  String tr(String key, {Map<String, String>? params}) {
    final building =
        SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks;
    final code = Provider.of<LocaleNotifier>(
      this,
      listen: building,
    ).languageCode;
    return AppStrings.of(code, key, params: params);
  }

  /// Use in [onPressed], [Future] callbacks, etc. — must not call [watch] outside [build].
  String trRead(String key, {Map<String, String>? params}) {
    final code = read<LocaleNotifier>().languageCode;
    return AppStrings.of(code, key, params: params);
  }
}
