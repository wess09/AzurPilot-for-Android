import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'host.dart';

/// Transport state only. DevicePage owns layout, viewport and pointer dispatch.
class EmulatorPlayer {
  EmulatorPlayer(this.onChange);
  final VoidCallback onChange;
  final points = <int, List<int>>{};
  int? texture;
  Timer? _poll;
  String label = '正在连接模拟器…';
  String? error;
  int width = 0, height = 0;
  bool _closed = false;
  bool get ready => !_closed && texture != null && width > 0 && height > 0;

  Future<void> open(String instance) async {
    try {
      texture = await Host.channel.invokeMethod<int>('play.open', instance);
      if (!_closed) await _status();
    } on PlatformException catch (e) {
      _fail(e.message ?? e.code);
    }
  }

  Future<void> _status() async {
    try {
      final info = await Host.channel.invokeMapMethod<String, dynamic>(
        'play.status',
      );
      if (_closed) return;
      if (info == null) return _fail('操控会话已结束');
      final message = info['error'] as String;
      if (message.isNotEmpty) return _fail(message);
      final size = info['size'] as List;
      final path = info['path'] as String;
      if (width != size[0] || height != size[1] || label != path) {
        if (points.isNotEmpty && (width > height) != (size[0] > size[1])) {
          points.clear();
          send();
        }
        width = size[0] as int;
        height = size[1] as int;
        label = path;
        onChange();
      }
      _poll = Timer(const Duration(milliseconds: 250), _status);
    } on PlatformException catch (e) {
      _fail(e.message ?? e.code);
    }
  }

  void _fail(String message) {
    if (_closed) return;
    error = message;
    close();
    onChange();
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _poll?.cancel();
    points.clear();
    unawaited(Host.channel.invokeMethod<void>('play.close'));
  }

  void send({int key = 0, bool move = false}) {
    if (!ready) return;
    unawaited(
      Host.channel.invokeMethod<void>('play.input', {
        'key': key,
        'move': move,
        'points': [for (final point in points.values) ...point],
      }),
    );
  }

  void touch(PointerEvent event, Size size) {
    final id = event.pointer;
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      if (points.remove(id) != null) send();
      return;
    }
    if (event is PointerDownEvent && points.length < 10) {
      final slot = List.generate(
        10,
        (i) => i,
      ).firstWhere((i) => !points.values.any((p) => p.first == i));
      points[id] = [slot];
    }
    final slot = points[id]?.first;
    if (slot == null) return;
    int norm(double x) => (x.clamp(0, 1) * 65535).round();
    points[id] = [
      slot,
      norm(event.localPosition.dx / size.width),
      norm(event.localPosition.dy / size.height),
    ];
    send(move: event is PointerMoveEvent);
  }
}
