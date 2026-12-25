import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'floating_overlay.dart';
import 'host.dart';
import 'recovery.dart';

/// 系统悬浮窗独立 Flutter 引擎入口。
@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AzurPilotOverlayApp());
}

/// 应用入口：统一捕获框架与异步未处理异常并完整输出堆栈到 logcat，便于定位崩溃。
/// Entry point: routes framework and uncaught async errors, with full stacks, to logcat.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final diagnostics = UiDiagnostics(
    fallbackTheme: (brightness) =>
        brightness == Brightness.dark ? darkTheme : lightTheme,
    presentFatal: (message, stack) async =>
        await Host.channel.invokeMethod<bool>('ui.showFatalError', {
          'message': message,
          'stack': stack,
        }) ??
        false,
  );
  installRecoveryUi(diagnostics);
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('AZP_FLUTTER_ERROR ${details.exceptionAsString()}');
    debugPrintStack(stackTrace: details.stack, label: 'AZP_FLUTTER_STACK');
    diagnostics.report(
      details.exceptionAsString(),
      details.stack,
      needsReload:
          details.library == 'rendering library' ||
          (details.library == 'widgets library' &&
              details.exception is AssertionError),
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('AZP_ASYNC_ERROR $error');
    debugPrintStack(stackTrace: stack, label: 'AZP_ASYNC_STACK');
    diagnostics.report('$error', stack);
    // 已记录，不再让异步异常终止应用。
    return true;
  };
  runApp(
    UiRecoveryHost(
      diagnostics: diagnostics,
      child: AzurPilot(diagnostics: diagnostics),
    ),
  );
}
