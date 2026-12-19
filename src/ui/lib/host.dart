import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'data.dart';

/// 单次二维码识别结果：包含协议文本、屏幕归一化位置与裁剪图像。
class QrDetection {
  const QrDetection({
    required this.payload,
    this.left,
    this.top,
    this.right,
    this.bottom,
    this.angle = 0.0,
    this.image,
  });

  final String payload;
  final double? left;
  final double? top;
  final double? right;
  final double? bottom;
  final double angle;
  final Uint8List? image;

  bool get hasBounds =>
      left != null &&
      top != null &&
      right != null &&
      bottom != null &&
      right! > left! &&
      bottom! > top!;
}

/// GUI 只消费 Core 的状态和命令；不建立 AP 连接或修改本地 AP 文件。
/// GUI consumes Core states and commands without AP connections or local AP file writes.
class Host extends ChangeNotifier {
  static const channel = MethodChannel('azurpilot/host');
  static const events = EventChannel('azurpilot/state');
  Map<String, dynamic> state = {};
  String? failure;
  /// 会话级缓存：按 `target@localeTag` 缓存完整 schema，按 `target/instance` 缓存配置与自启状态，
  /// 避免主页与配置页重复拉取大体积 schema，切页重进时立即可用并在后台静默刷新。
  final Map<String, Map<String, dynamic>> schemaCache = {};
  final Map<String, Map<String, dynamic>> configCache = {};
  final Map<String, Map<String, dynamic>> startupCache = {};
  final Map<String, Map<String, dynamic>> statsCache = {};
  final _schemaRequests = <String, Future<dynamic>>{};

  // Overview and configuration can overlap during a tab transition.
  Future<dynamic> fetchSchema(String key, String language) {
    return _schemaRequests.putIfAbsent(key, () {
      late final Future<dynamic> request;
      request = api('schema.get', {'language': language}).whenComplete(() {
        if (identical(_schemaRequests[key], request)) {
          _schemaRequests.remove(key);
        }
      });
      return request;
    });
  }

  StreamSubscription<dynamic>? _subscription;
  bool _disposed = false;
  bool _attached = false;
  int _stateRevision = 0;

  /// 每次成功接收宿主状态都会递增，用于等待命令结果经通道异步回推。
  /// Increments on every accepted host state, for waiting on pushed command results.
  int get stateRevision => _stateRevision;

  final _qrCodes = StreamController<String>.broadcast();
  final _qrDetections = StreamController<QrDetection>.broadcast();
  final _shortcuts = StreamController<String>.broadcast();
  Stream<String> get qrCodes => _qrCodes.stream;
  Stream<QrDetection> get qrDetections => _qrDetections.stream;
  Stream<String> get shortcuts => _shortcuts.stream;

  Future<void> attach() async {
    if (_disposed || _attached) return;
    _attached = true;
    channel.setMethodCallHandler((call) async {
      if (_disposed) return;
      if (call.method == 'qr.detected') {
        final args = call.arguments;
        if (args is String) {
          _qrCodes.add(args);
          _qrDetections.add(QrDetection(payload: args));
        } else if (args is Map) {
          final payload = args['payload'];
          if (payload is String) {
            double? numAt(String key) => (args[key] as num?)?.toDouble();
            final rawImage = args['image'];
            _qrCodes.add(payload);
            _qrDetections.add(
              QrDetection(
                payload: payload,
                left: numAt('left'),
                top: numAt('top'),
                right: numAt('right'),
                bottom: numAt('bottom'),
                angle: numAt('angle') ?? 0.0,
                image: rawImage is Uint8List ? rawImage : null,
              ),
            );
          }
        }
      } else if (call.method == 'shortcut.navigate' &&
          call.arguments is String) {
        _shortcuts.add(call.arguments as String);
      }
    });
    _subscription = events.receiveBroadcastStream().listen(
      _accept,
      onError: (Object error) {
        _reportFailure(error);
      },
    );
    try {
      final revision = _stateRevision;
      final snapshot = await channel.invokeMethod<String>('snapshot');
      // 订阅先于快照返回时，以更新的事件为准。
      if (revision == _stateRevision) _accept(snapshot);
      if (_disposed) return;
      final pending = await channel.invokeMethod<String>(
        'shortcut.pending',
        '{}',
      );
      if (pending != null &&
          pending.isNotEmpty &&
          pending != 'null' &&
          !_disposed) {
        _shortcuts.add(pending);
      }
    } catch (error) {
      _reportFailure(error);
    }
  }

  void _reportFailure(Object error) {
    if (_disposed) return;
    failure = error is PlatformException
        ? error.message ?? error.code
        : '$error';
    notifyListeners();
  }

  void _accept(dynamic event) {
    if (_disposed || event == null) return;
    try {
      final next = requireDataMap(event is String ? jsonDecode(event) : event);
      for (final key in [
        'topics',
        'device',
        'updates',
        'keepalive',
        'ocrConfig',
      ]) {
        if (next[key] != null && next[key] is! Map) {
          throw const FormatException('状态数据格式异常，请重新连接');
        }
      }
      for (final key in ['instances', 'targets', 'hiddenResources']) {
        if (next[key] != null && next[key] is! List) {
          throw const FormatException('状态列表格式异常，请重新连接');
        }
      }
      if ((next['localeTag'] != null && next['localeTag'] is! String) ||
          (next['customAccentArgb'] != null &&
              (next['customAccentArgb'] is! num ||
                  !(next['customAccentArgb'] as num).isFinite))) {
        throw const FormatException('界面设置格式异常，请重新连接');
      }
      if (next['connection'] != state['connection'] ||
          next['target'] != state['target']) {
        _schemaRequests.clear();
      }
      state = next;
      _stateRevision++;
    } catch (error) {
      _reportFailure(error);
      return;
    }
    notifyListeners();
  }

  Future<dynamic> call(
    String name, [
    Map<String, dynamic> args = const {},
  ]) async {
    if (_disposed) throw StateError('连接已关闭，请重新打开页面');
    try {
      final response = await channel.invokeMethod<String>(
        name,
        jsonEncode({'target': state['target'], ...args}),
      );
      // Large schema/config payloads can block the route animation.
      if (response != null &&
          response.length >= 64 * 1024 &&
          name == 'api' &&
          (args['method'] == 'schema.get' || args['method'] == 'config.get')) {
        return await compute(_decodeResponse, response);
      }
      return response == null ? null : jsonDecode(response);
    } catch (error) {
      _reportFailure(error);
      rethrow;
    }
  }

  static dynamic _decodeResponse(String response) => jsonDecode(response);

  /// 调用后端方法但不把预期的异常写入全局 `failure` 横幅。
  Future<dynamic> callQuiet(
    String name, [
    Map<String, dynamic> args = const {},
  ]) async {
    if (_disposed) throw StateError('连接已关闭，请重新打开页面');
    final response = await channel.invokeMethod<String>(
      name,
      jsonEncode({'target': state['target'], ...args, 'quiet': true}),
    );
    return response == null ? null : jsonDecode(response);
  }

  Future<void> command(
    String name, [
    Map<String, dynamic> args = const {},
  ]) async {
    try {
      await call(name, args);
    } catch (_) {
      /* 状态已包含错误，交由 GUI 显示。 */
    }
  }

  Future<dynamic> api(
    String method, [
    Map<String, dynamic> params = const {},
  ]) => call('api', {'method': method, 'params': params});

  Future<dynamic> apiQuiet(
    String method, [
    Map<String, dynamic> params = const {},
  ]) => callQuiet('api', {'method': method, 'params': params});

  Future<Uint8List?> screenshot() =>
      channel.invokeMethod<Uint8List>('device.screenshot');

  /// 打开系统文件选择器读取配置 JSON 文件，返回 `{name, content}`；用户取消返回 `null`。
  /// Opens the system file picker to read a config JSON file, returning `{name, content}` or `null` if cancelled.
  Future<({String name, String content})?> pickConfigFile() async {
    final raw = await channel.invokeMethod<String>('config.pickFile');
    if (raw == null || raw.isEmpty) return null;
    final decoded = requireDataMap(jsonDecode(raw));
    final fileName = '${decoded['name'] ?? 'config.json'}';
    final fileContent = decoded['content'];
    if (fileContent is! String) {
      throw const FormatException('Invalid config file payload');
    }
    return (name: fileName, content: fileContent);
  }

  /// 打开系统文件保存器导出配置 JSON 文件，成功写入返回 `true`，取消返回 `false`。
  /// Opens the system file saver to export a config JSON file, returning `true` if saved.
  Future<bool> exportConfigFile({
    required String fileName,
    required String content,
  }) async =>
      await channel.invokeMethod<bool>(
        'config.exportFile',
        jsonEncode({'fileName': fileName, 'content': content}),
      ) ??
      false;

  Future<String> readLegalDocument(String lang, String doc) async =>
      await channel.invokeMethod<String>(
        'legal.read',
        jsonEncode({'lang': lang, 'doc': doc}),
      ) ??
      '';

  Future<List<dynamic>> loadLicenses() async {
    final raw = await channel.invokeMethod<String>('licenses.list');
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is Map && decoded['components'] is List) {
      final components = decoded['components'] as List;
      final licenses = decoded['licenses'];
      // Android stores shared license texts once, keyed by each component's licenseId.
      for (final component in components.whereType<Map<String, dynamic>>()) {
        final id = component['licenseId'];
        if (id is! String) continue;
        final license = licenses is Map ? licenses[id] : null;
        if (license is Map) {
          component['spdx'] ??= license['spdxId'];
          component['licenseText'] ??= license['text'];
        }
        component['license'] ??= component['spdx'] ?? id;
      }
      return components;
    }
    if (decoded is List) return decoded;
    return const [];
  }

  Future<bool> pinWidget({required bool control}) async =>
      await channel.invokeMethod<bool>(
        'widget.pin',
        jsonEncode({'control': control}),
      ) ??
      false;

  Future<bool> showScreenSaver() async =>
      await channel.invokeMethod<bool>('screenSaver.show') ?? false;
  Future<void> openOverlaySettings() =>
      channel.invokeMethod<void>('overlay.openSettings');
  Future<void> openBatterySettings() =>
      channel.invokeMethod<void>('battery.openSettings');

  /// 用系统浏览器打开外部链接（仅 http/https）。
  /// Opens an external link in the system browser (http/https only).
  Future<void> openUrl(String url) =>
      channel.invokeMethod<void>('system.openUrl', jsonEncode({'url': url}));
  Future<void> consumeShortcut() =>
      channel.invokeMethod<void>('shortcut.consume');

  Future<Map<String, dynamic>> appLockStatus() async {
    final raw = await channel.invokeMethod<String>('appLock.status');
    if (raw == null || raw.isEmpty) return const {};
    return requireDataMap(jsonDecode(raw));
  }

  Future<bool> authenticateAppLock({String? title, String? subtitle}) async =>
      await channel.invokeMethod<bool>(
        'appLock.authenticate',
        jsonEncode({
          if (title != null) 'title': title,
          if (subtitle != null) 'subtitle': subtitle,
        }),
      ) ??
      false;

  Map<String, dynamic> get overview =>
      dataMap(dataMap(state['topics'])['overview']);
  bool get overviewLoading =>
      state['loaded'] != true ||
      state['overviewLoading'] == true ||
      state['connection'] == 'connecting' ||
      (local && state['runtime'] == 'starting');

  String? get transport =>
      connected && !local ? state['transport'] as String? : null;

  bool get connected => state['connection'] == 'connected';
  bool get local => state['local'] == true;

  /// 本机模式下是否已配置所需特权服务（Shizuku / 内置 ADB / Root / 无障碍）；远程模式始终返回 `true`。
  bool get localPrivilegeConfigured {
    if (!local) return true;
    final dev = dataMap(state['device']);
    if (dev['privilegeConfigured'] is bool) {
      return dev['privilegeConfigured'] == true;
    }
    if (dev['ready'] == true) return true;
    final savedMode = '${dev['savedMode'] ?? 'VIRTUAL_DISPLAY'}';
    if (savedMode == 'ACCESSIBILITY') {
      return dev['accessibilityConnected'] == true;
    }
    return dev['shizukuGranted'] == true ||
        dev['embeddedAdbReady'] == true ||
        dev['rootGranted'] == true;
  }

  void dismissFailure() {
    failure = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    channel.setMethodCallHandler(null);
    unawaited(_qrCodes.close());
    unawaited(_qrDetections.close());
    unawaited(_shortcuts.close());
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
