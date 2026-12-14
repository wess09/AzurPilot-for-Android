import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/host.dart';
import 'package:flutter/widgets.dart';

/// 桌面端独立预览宿主：模拟本地运行态与接口数据，用于窗口拖拽与热重载调试。
/// Standalone desktop preview host supplying sample state for window-resize & hot-reload debugging.
class DesktopPreviewHost extends Host {
  DesktopPreviewHost() {
    state = <String, dynamic>{
      'loaded': true,
      'oobeCompleted': true,
      'local': true,
      'installed': true,
      'runtime': 'running',
      'runner': true,
      'connection': 'connected',
      'target': 'desktop-preview',
      'name': 'Desktop Preview',
      'instance': 'Alas',
      'instances': const ['Alas'],
      'targets': const <dynamic>[],
      'busy': false,
      'theme': 'system',
      'pureBlack': false,
      'liquidGlass': true,
      'floatingBar': true,
      'localeTag': 'zh-CN',
      'mirrorId': 'cdn',
      'mirrorChyanEnabled': false,
      'device': const {
        'mode': 'VIRTUAL_DISPLAY',
        'ready': false,
        'width': 1280,
        'height': 720,
      },
      'topics': {
        'overview': {
          'status': 'running',
          'resources': [
            {'name': 'Oil', 'value': '18420'},
            {'name': 'Coin', 'value': '142800'},
            {'name': 'Gem', 'value': '1280'},
            {'name': 'Pt', 'value': '46500'},
            {'name': 'Cube', 'value': '312'},
            {'name': 'ActionPoint', 'value': '180'},
            {'name': 'YellowCoin', 'value': '96000'},
            {'name': 'PurpleCoin', 'value': '3400'},
          ],
          'tasks': [
            {'name': 'Commission', 'nextRun': '2026-12-14 21:15:00'},
            {'name': 'Research', 'nextRun': '2026-12-14 21:40:00'},
            {'name': 'Tactical', 'nextRun': '2026-12-14 22:05:00'},
          ],
        },
        'logs': [
          {'level': 'INFO', 'time': '21:00:12', 'message': 'Scheduler running (Desktop Preview)'},
          {'level': 'INFO', 'time': '21:00:18', 'message': 'Commission check completed'},
        ],
      },
      'updates': const <String, dynamic>{},
    };
  }

  bool _autoStart = true;

  final Map<String, dynamic> _mockValues = {
    'Alas': {
      'Scheduler': {'Enable': true, 'Command': 'Alas'},
      'Emulator': {'PackageName': 'com.bilibili.azurlane'},
      'Error': {'HandleError': true},
    },
    'Restart': {
      'Scheduler': {'Enable': true},
    },
    'Main': {
      'Scheduler': {'Enable': true},
      'Campaign': {'Name': '12-4', 'Mode': 'normal'},
      'StopCondition': {'OilLimit': 1000},
    },
    'Main2': {
      'Scheduler': {'Enable': false},
    },
    'Commission': {
      'Scheduler': {'Enable': true},
    },
    'Research': {
      'Scheduler': {'Enable': true},
    },
    'Tactical': {
      'Scheduler': {'Enable': false},
    },
    'Event': {
      'Scheduler': {'Enable': false},
    },
    'OpsiHazard1Farming': {
      'Scheduler': {'Enable': false},
    },
  };

  @override
  Future<void> attach() async {}

  @override
  Future<Map<String, dynamic>> fetchSchema(String schemaKey, String lang) async => {
    'translations': {
      'Task': {
        'Alas': {'name': '全局设置'},
        'Restart': {'name': '重启设置'},
        'Main': {'name': '主线图-1'},
        'Main2': {'name': '主线图-2'},
        'Commission': {'name': '委托收菜'},
        'Research': {'name': '科研项目'},
        'Tactical': {'name': '战术学院'},
        'Event': {'name': '活动图-1'},
        'OpsiHazard1Farming': {'name': '侵蚀1自律'},
      },
      'Scheduler': {
        '_info': {'name': '任务设置'},
        'Enable': {'name': '启用该功能'},
        'Command': {'name': '调度指令'},
      },
      'Emulator': {
        '_info': {'name': '模拟器设置'},
        'PackageName': {'name': '游戏包名'},
      },
      'Error': {
        '_info': {'name': '错误处理'},
        'HandleError': {'name': '自动处理异常'},
      },
      'Campaign': {
        '_info': {'name': '关卡设置'},
        'Name': {'name': '关卡名称'},
        'Mode': {'name': '关卡模式'},
      },
      'StopCondition': {
        '_info': {'name': '停止条件'},
        'OilLimit': {'name': '石油低于 X 后推迟'},
      },
    },
    'args': {
      'Alas': {
        'Scheduler': {
          'Enable': {'type': 'checkbox'},
          'Command': {'type': 'input'},
        },
        'Emulator': {
          'PackageName': {'type': 'input'},
        },
        'Error': {
          'HandleError': {'type': 'checkbox'},
        },
      },
      'Main': {
        'Scheduler': {'Enable': {'type': 'checkbox'}},
        'Campaign': {
          'Name': {'type': 'input'},
          'Mode': {'type': 'select', 'option': ['normal', 'hard']},
        },
        'StopCondition': {
          'OilLimit': {'type': 'input'},
        },
      },
    },
  };

  @override
  Future<dynamic> call(
    String name, [
    Map<String, dynamic> args = const {},
  ]) async {
    if (name == 'setUiPrefs') {
      state = {...state, ...args};
      notifyListeners();
      return null;
    }
    if (name == 'api') {
      final method = '${args['method'] ?? ''}';
      final params = (args['params'] as Map?) ?? const {};
      if (method == 'config.get') {
        return <String, dynamic>{
          'instance': 'Alas',
          'revision': 'desktop-1',
          'values': _mockValues,
        };
      }
      if (method == 'config.set') {
        final task = '${params['task'] ?? ''}';
        final group = '${params['group'] ?? ''}';
        final arg = '${params['arg'] ?? ''}';
        final taskMap = (_mockValues[task] as Map<String, dynamic>?) ?? {};
        final groupMap = (taskMap[group] as Map<String, dynamic>?) ?? {};
        groupMap[arg] = params['value'];
        taskMap[group] = groupMap;
        _mockValues[task] = taskMap;
        return <String, dynamic>{'revision': 'desktop-2'};
      }
      if (method == 'startup.get') {
        return <String, dynamic>{'enabled': _autoStart};
      }
      if (method == 'startup.set') {
        _autoStart = params['enabled'] == true;
        return <String, dynamic>{'enabled': _autoStart};
      }
      return <String, dynamic>{};
    }
    return null;
  }

  @override
  Future<dynamic> callQuiet(
    String name, [
    Map<String, dynamic> args = const {},
  ]) => call(name, args);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    AzurPilot(
      showStartupNotice: false,
      host: DesktopPreviewHost(),
    ),
  );
}
