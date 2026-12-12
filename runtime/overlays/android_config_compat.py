"""修复 AzurPilot 配置服务中的时间戳微秒、数值区间及类型不一致问题。

Fixes timestamp microseconds, numeric bounds clamping, and type coercion in upstream
`module.api.config_service`.
"""

import functools
import importlib.abc
import importlib.machinery
import inspect
import json
from pathlib import Path
import re
import sys
from typing import Any, Optional

TARGET_MODULE = 'module.api.config_service'
DATETIME_PATTERN = re.compile(r'^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2}:\d{2})(?:\.\d+)?.*$')

_SCHEMA_CACHE: Optional[dict[str, Any]] = None

ANDROID_BACKEND = 'azurpilot_android'
ANDROID_BACKEND_FIELDS = frozenset({'Serial', 'ScreenshotMethod', 'ControlMethod'})


def normalize_backend_name(value: Any) -> Any:
    """将旧版 `azurpilot-android`（连字符/大小写/空白）统一为 `azurpilot_android`。

    Upstream compares Serial/ScreenshotMethod/ControlMethod with exact `== 'azurpilot_android'`,
    so legacy spellings (hyphen, case, whitespace) must be canonicalized or the backend is not matched.
    """
    if isinstance(value, str) and value.strip().lower().replace('-', '_') == ANDROID_BACKEND:
        return ANDROID_BACKEND
    return value


def _load_schema(module) -> Optional[dict[str, Any]]:
    """加载上游 args.json 字典；失败时返回 None。 / Loads upstream args.json or returns None."""
    global _SCHEMA_CACHE
    if _SCHEMA_CACHE is not None:
        return _SCHEMA_CACHE

    candidates = []
    if hasattr(module, '__file__') and module.__file__:
        candidates.append(Path(module.__file__).resolve().parents[1] / 'config/argument/args.json')
    candidates.extend([
        Path('/opt/azurpilot/module/config/argument/args.json'),
        Path('module/config/argument/args.json'),
    ])

    for path in candidates:
        if path.is_file():
            try:
                _SCHEMA_CACHE = json.loads(path.read_text(encoding='utf-8'))
                return _SCHEMA_CACHE
            except Exception:
                pass
    return None


def _sanitize_value(path: str, value: Any, schema: Optional[dict[str, Any]]) -> Any:
    """根据字段路径和 schema 约束规整值。 / Sanitizes value according to path and schema."""
    if not isinstance(path, str):
        return value

    parts = path.split('.')
    if len(parts) == 3 and parts[1] == 'Emulator' and parts[2] in ANDROID_BACKEND_FIELDS:
        value = normalize_backend_name(value)
    field_def = None
    if schema and len(parts) == 3:
        task, group, arg = parts
        field_def = schema.get(task, {}).get(group, {}).get(arg)

    if field_def:
        is_datetime = field_def.get('type') == 'datetime' or field_def.get('validate') == 'datetime'
    else:
        is_datetime = path.endswith('.Record') or 'Record' in path

    if (is_datetime or (isinstance(value, str) and DATETIME_PATTERN.match(value.strip()))) and isinstance(value, str):
        match = DATETIME_PATTERN.match(value.strip())
        if match:
            return f"{match.group(1)} {match.group(2)}"

    if field_def and isinstance(field_def.get('validate'), list) and len(field_def['validate']) == 2:
        val_range = field_def['validate']
        if isinstance(val_range[0], (int, float)) and isinstance(val_range[1], (int, float)):
            min_val, max_val = val_range[0], val_range[1]
            num = None
            if isinstance(value, (int, float)):
                num = value
            elif isinstance(value, str) and value.lstrip('-').replace('.', '', 1).isdigit():
                try:
                    num = float(value)
                except ValueError:
                    num = None
            if num is not None:
                clamped = max(min_val, min(max_val, num))
                if isinstance(field_def.get('value'), int) or isinstance(value, int):
                    return int(clamped)
                return clamped
    elif 'Emotion.Fleet' in path and path.endswith('Value'):
        if isinstance(value, (int, float)):
            return max(0, min(150, int(value)))
        if isinstance(value, str) and value.lstrip('-').isdigit():
            return max(0, min(150, int(value)))

    if field_def:
        expects_string = isinstance(field_def.get('value'), str) or (
            field_def.get('type') in {'input', 'textarea', 'select'}
            and not isinstance(field_def.get('value'), (int, float, bool))
        )
    else:
        expects_string = path in {
            'Dorm.Dorm.FeedFilter',
            'OpsiMeowfficerFarming.OpsiMeowfficerFarming.TargetZone',
            'EventC.EventDaily.LastStage',
            'EventD.EventDaily.LastStage',
            'Ambush11.GemsFarming.EventFallbackStage',
            'OpsiScheduling.OpsiScheduling.MonthEndMeowTargetZone',
        }

    if expects_string and not isinstance(value, (dict, list)):
        if value is None:
            return ""
        if isinstance(value, (int, float, bool)):
            return str(value)

    if value is None:
        if expects_string or (
            'RemoteStartCommand' in path
            or 'RemoteStopCommand' in path
            or 'CropTargets' in path
            or 'SeasonTaskTargets' in path
            or 'CargoTargets' in path
            or 'ExtraTargets' in path
            or 'RemoteSSH' in path
            or path.endswith('.Progress')
            or path.endswith('.Blacklist')
        ):
            return ""

    return value


def _sanitize_dict_dates(data: dict) -> None:
    """递归截断字典中带微秒的时间戳。 / Recursively truncates microsecond timestamps."""
    for key, val in data.items():
        if isinstance(val, dict):
            _sanitize_dict_dates(val)
        elif isinstance(val, str) and ('Record' in str(key) or DATETIME_PATTERN.match(val)):
            match = DATETIME_PATTERN.match(val.strip())
            if match:
                data[key] = f"{match.group(1)} {match.group(2)}"


def _sanitize_config_json(content: str, schema: Optional[dict[str, Any]]) -> str:
    """对完整配置 JSON 文本做全量规整。 / Sanitizes an entire config JSON document."""
    try:
        data = json.loads(content)
    except Exception:
        return content

    values = data.get('values', data) if isinstance(data, dict) else None
    if isinstance(values, dict):
        for task, groups in values.items():
            if not isinstance(groups, dict):
                continue
            for group, fields in groups.items():
                if not isinstance(fields, dict):
                    continue
                for arg, val in fields.items():
                    fields[arg] = _sanitize_value(f"{task}.{group}.{arg}", val, schema)
    return json.dumps(data, ensure_ascii=False, indent=2)


def patch_ap_module(module) -> None:
    """为上游 config_service 注入微秒截断与参数规整补丁。

    Injects microsecond truncation and value coercion patches into config_service.
    """
    if getattr(module, '_android_config_compat_installed', False):
        return

    schema = _load_schema(module)
    orig_fullmatch = getattr(module, 're', re).fullmatch

    def compat_fullmatch(pattern, string, flags=0):
        if pattern == r'\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}' and isinstance(string, str):
            match = DATETIME_PATTERN.match(string)
            if match:
                return match
        return orig_fullmatch(pattern, string, flags)

    if hasattr(module, 're'):
        module.re.fullmatch = compat_fullmatch

    service_cls = getattr(module, 'ConfigService', None)
    targets = []
    if service_cls:
        targets.append(service_cls)
    if hasattr(module, 'config_service'):
        targets.append(module.config_service)

    for target in targets:
        if hasattr(target, '_sync_record_time'):
            raw_sync = inspect.getattr_static(target, '_sync_record_time')
            sync_kind = type(raw_sync) if isinstance(raw_sync, (staticmethod, classmethod)) else None
            sync_func = raw_sync.__func__ if sync_kind else raw_sync

            @functools.wraps(sync_func)
            def wrapped_sync(*args, _orig=sync_func, **kwargs):
                res = _orig(*args, **kwargs)
                for value in args + tuple(kwargs.values()):
                    if isinstance(value, dict):
                        _sanitize_dict_dates(value)
                    elif hasattr(value, 'data') and isinstance(value.data, dict):
                        _sanitize_dict_dates(value.data)
                return res

            setattr(target, '_sync_record_time', sync_kind(wrapped_sync) if sync_kind else wrapped_sync)

        for val_name in ('validate', '_validate'):
            if hasattr(target, val_name):
                orig_val = getattr(target, val_name)

                @functools.wraps(orig_val)
                def wrapped_val(self, path, value, *args, _orig=orig_val, **kwargs):
                    return _orig(self, path, _sanitize_value(path, value, schema), *args, **kwargs)

                setattr(target, val_name, wrapped_val)
                break

        if hasattr(target, 'patch'):
            orig_patch = getattr(target, 'patch')

            @functools.wraps(orig_patch)
            def wrapped_patch(self, *args, _orig=orig_patch, **kwargs):
                changes = args[2] if len(args) >= 3 and isinstance(args[2], list) else kwargs.get('changes')
                for change in changes if isinstance(changes, list) else []:
                    if isinstance(change, dict):
                        if 'path' in change and 'value' in change:
                            change['value'] = _sanitize_value(change['path'], change['value'], schema)
                    else:
                        path = getattr(change, 'path', None)
                        if isinstance(path, str) and hasattr(change, 'value'):
                            change.value = _sanitize_value(path, change.value, schema)
                return _orig(self, *args, **kwargs)

            setattr(target, 'patch', wrapped_patch)

        for import_name in ('save_import', 'import_config'):
            if hasattr(target, import_name):
                orig_import = getattr(target, import_name)

                @functools.wraps(orig_import)
                def wrapped_import(self, *args, _orig=orig_import, **kwargs):
                    if len(args) >= 2 and isinstance(args[1], str):
                        args = list(args)
                        args[1] = _sanitize_config_json(args[1], schema)
                    elif 'content' in kwargs and isinstance(kwargs['content'], str):
                        kwargs['content'] = _sanitize_config_json(kwargs['content'], schema)
                    return _orig(self, *args, **kwargs)

                setattr(target, import_name, wrapped_import)
                break

    module._android_config_compat_installed = True


class _Loader(importlib.abc.Loader):
    def __init__(self, original):
        self.original = original

    def create_module(self, spec):
        return self.original.create_module(spec)

    def exec_module(self, module):
        self.original.exec_module(module)
        patch_ap_module(module)


class _Finder(importlib.abc.MetaPathFinder):
    _android_config_adapter = True

    def find_spec(self, fullname, path, target=None):
        if fullname != TARGET_MODULE:
            return None
        spec = importlib.machinery.PathFinder.find_spec(fullname, path)
        if spec and spec.loader:
            spec.loader = _Loader(spec.loader)
        return spec


def install():
    """安装配置兼容层。 / Installs config compatibility layer idempotently."""
    module = sys.modules.get(TARGET_MODULE)
    if module is not None:
        patch_ap_module(module)
    if not any(getattr(finder, '_android_config_adapter', False) for finder in sys.meta_path):
        sys.meta_path.insert(0, _Finder())
