"""用运行时内置 Git 和 Node.js 更新源码与前端，保留上游恢复与事务回滚协议。

Prepares candidate source and frontend builds outside the live tree, checks lockfile
compatibility, writes an atomic rollback journal, and signals gui.py supervisor reload.
"""

import datetime
import hashlib
import importlib.abc
import importlib.machinery
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

STATE_FILE = 'config/android-update-state.json'
JOURNAL_FILE = 'config/android-update-transaction.json'
CNB_REPOSITORY = 'https://cnb.cool/AzurPilot/AzurPilot.git'
GITCODE_REPOSITORY = 'https://gitcode.com/ddl2/AzurPilot.git'
GITHUB_REPOSITORY = 'https://github.com/wess09/AzurPilot.git'
# 上游用哨兵值表达「国内源」；这里必须先解析成真实地址，否则 git 会去连假域名。
# Upstream stores domestic sources as sentinels; resolve them before git ever sees one.
CNB_SENTINELS = ('git://git.pull/AzurPilot', 'cn', 'cnb', 'mirrorchyan')
GITCODE_SENTINEL = 'gitcode'
GLOBAL_SENTINEL = 'global'
# Mirror 酱稳定通道只发布 master 的 Git Pack，上游也只在 master 上启用它。
# MirrorChyan's stable channel only ships master Git packs; upstream enables it on master alone.
MIRROR_CHYAN_BRANCH = 'master'


def resolve_repository(repository):
    """把上游部署配置里的源标识解析成真实仓库地址。

    Maps upstream repository sentinels (`git://git.pull/AzurPilot` etc.) to real URLs.
    """
    cleaned = (repository or '').strip()
    if cleaned in CNB_SENTINELS:
        return CNB_REPOSITORY
    if cleaned == GITCODE_SENTINEL:
        return GITCODE_REPOSITORY
    if cleaned == GLOBAL_SENTINEL:
        return GITHUB_REPOSITORY
    return cleaned


def write_json(path, value):
    """原子保存更新状态或恢复日志。 / Atomically writes update state or transaction journal."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + '.tmp')
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    temporary.replace(path)


def now():
    """返回 UTC ISO 时间戳。 / Returns current UTC ISO-8601 timestamp."""
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def tools_ready(root):
    """只为已内置本地 Git/Node 工具链的镜像启用源码热更新。

    Enables local git+node updates only when BUILD_MANIFEST declares local mode and tools exist.
    """
    try:
        manifest = json.loads((Path(root) / 'BUILD_MANIFEST').read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return False
    return manifest.get('hot_update_mode') == 'local' and all(shutil.which(tool) for tool in ('git', 'node', 'npm'))


def git(root, *args, timeout=900):
    """限时执行 Git 命令并在失败时保留 stderr 诊断。 / Executes bounded Git command."""
    result = subprocess.run(
        ['git', '-c', 'http.lowSpeedLimit=1024', '-c', 'http.lowSpeedTime=30', *args],
        cwd=root,
        check=True,
        capture_output=True,
        text=True,
        encoding='utf-8',
        errors='replace',
        timeout=timeout,
        env={**os.environ, 'GIT_TERMINAL_PROMPT': '0'},
    )
    return result.stdout.strip()


def workspace(root):
    """返回与正式源码同文件系统的临时更新工作目录。 / Returns same-FS update staging dir."""
    return Path(root).parent / 'azurpilot-update'


def ensure_reload(root):
    """确保本地热更模式开启 EnableReload。 / Ensures EnableReload: true for local updates."""
    if not tools_ready(root):
        return
    path = Path(root) / 'config/deploy.yaml'
    if not path.is_file():
        return
    text = path.read_text(encoding='utf-8')
    updated = re.sub(
        r'(?m)^([ \t]*EnableReload:[ \t]*)false([ \t]*(?:#.*)?)$',
        r'\g<1>true\g<2>',
        text,
        count=1,
    )
    if updated != text:
        temporary = path.with_name(path.name + '.tmp')
        temporary.write_text(updated, encoding='utf-8')
        temporary.replace(path)


def recover(root):
    """在 WebUI 未运行时恢复未完成的热更切换，防止中断造成源码与前端失配。

    Rolls back interrupted update transactions and clears orphaned busy states before WebUI starts.
    """
    root = Path(root)
    journal = root / JOURNAL_FILE
    if journal.exists():
        state = json.loads(journal.read_text(encoding='utf-8'))
        old = state['oldHead']
        if not re.fullmatch(r'[0-9a-f]{40}', old):
            raise RuntimeError('更新恢复日志中的提交无效')
        for name in ('index.lock', 'HEAD.lock'):
            (root / '.git' / name).unlink(missing_ok=True)
        git(root, 'reset', '--hard', old)
        backup = workspace(root) / 'dist.previous'
        if backup.exists():
            shutil.rmtree(root / 'frontend/dist', ignore_errors=True)
            backup.replace(root / 'frontend/dist')
        write_json(root / 'BUILD_MANIFEST', state['manifest'])
        journal.unlink()
        write_json(
            root / STATE_FILE,
            {'phase': 'done', 'result': 'failed', 'error': '更新中断，已恢复旧版本', 'updatedAt': now()},
        )
    state_path = root / STATE_FILE
    if state_path.exists():
        state = json.loads(state_path.read_text(encoding='utf-8'))
        if state.get('phase') not in (None, 'done'):
            write_json(
                state_path,
                {'phase': 'done', 'result': 'failed', 'error': '更新中断，请重试', 'updatedAt': now()},
            )
    shutil.rmtree(workspace(root), ignore_errors=True)


def build_frontend(module, root):
    """按上游源码指纹构建前端；失败时回滚保留旧 dist。 / Builds frontend dist with rollback."""
    directory = Path(root) / 'frontend'
    fingerprint = module.source_fingerprint(directory)
    marker = directory / 'dist/.source-fingerprint'
    if (
        (directory / 'dist/index.html').is_file()
        and marker.is_file()
        and marker.read_text(encoding='utf-8').strip() == fingerprint
    ):
        return
    temporary = directory / '.android-dist'
    previous = directory / '.android-dist.previous'
    shutil.rmtree(temporary, ignore_errors=True)
    command = module.npm_command()
    ensure_dependencies = getattr(module, '_ensure_dependencies', None)
    if ensure_dependencies is None:
        module._install_dependencies(command, directory, {})
    else:
        ensure_dependencies(command, directory, {})
    try:
        subprocess.run(
            [*command, 'run', 'build', '--', '--outDir', str(temporary.resolve())],
            cwd=directory,
            check=True,
            timeout=600,
            capture_output=True,
            text=True,
            encoding='utf-8',
            errors='replace',
        )
        if not (temporary / 'index.html').is_file():
            raise RuntimeError('前端构建未生成页面入口')
        (temporary / '.source-fingerprint').write_text(fingerprint + '\n', encoding='utf-8')
        shutil.rmtree(previous, ignore_errors=True)
        dist = directory / 'dist'
        if dist.exists():
            dist.replace(previous)
        try:
            temporary.replace(dist)
        except Exception:
            if previous.exists():
                previous.replace(dist)
            raise
        shutil.rmtree(previous, ignore_errors=True)
    finally:
        shutil.rmtree(temporary, ignore_errors=True)


def patch_frontend(module):
    """接入本地前端构建逻辑。 / Patches deploy.frontend.ensure_frontend when local tools exist."""
    original = module.ensure_frontend

    def ensure_frontend(root=None):
        root = Path(root) if root else Path(module.__file__).resolve().parents[1]
        if tools_ready(root):
            return build_frontend(module, root)
        return original(root)

    module.ensure_frontend = ensure_frontend


def patch_service(module):
    """替换 AndroidUpdateService 为本地事务可回滚热更控制器。

    Replaces upstream AndroidUpdateService with transactional local git + frontend updater.
    """
    original = module.AndroidUpdateService

    class LocalUpdateService(original):
        _ls_remote_error = ''

        def sources(self):
            manifest = module.frontend_deploy.android_manifest(self.root)
            repository = resolve_repository(manifest.get('azurpilot_repo') or self.updater.Repository)
            # 宿主把渠道也同步进 deploy.yaml 的 Branch（Mirror 酱下是 master），
            # 因此部署配置优先，只有缺失时才退回镜像构建分支。
            # The host mirrors the channel into deploy.yaml Branch (master under MirrorChyan),
            # so deploy config wins and the build branch is only a fallback.
            branch = (getattr(self.updater, 'Branch', '') or '').strip() \
                or manifest.get('azurpilot_branch') or MIRROR_CHYAN_BRANCH
            mirror = os.environ.get('AZURPILOT_ANDROID_GIT_MIRROR', '')
            if mirror and repository.startswith('https://github.com/'):
                repository = mirror + repository
            official = (
                manifest.get('azurpilot_repo', '').rstrip('/').removesuffix('.git')
                == GITHUB_REPOSITORY.removesuffix('.git')
            )
            # 部署配置里的国内源哨兵已解析成真实地址，官方源仍优先走 CNB。
            # Sentinels are resolved above, and the official source still prefers CNB.
            update_repo = resolve_repository(manifest.get('azurpilot_update_repo') or '')
            primary = update_repo or (CNB_REPOSITORY if official else repository)
            return list(dict.fromkeys((primary, repository))), branch

        def mirror_chyan(self, folder=None):
            """按部署配置构造 Mirror 酱客户端；未启用、缺 CDK 或条件不满足时返回 None。

            Builds a MirrorChyan client from deploy config; None when disabled or unavailable.
            """
            if not getattr(self.updater, 'UseMirrorChyan', False):
                return None
            cdk = (getattr(self.updater, 'MirrorChyanCdk', None) or '').strip()
            if not cdk:
                return None
            try:
                from deploy.mirrorchyan.client import MirrorChyanClient
            except ImportError:
                module.logger.warning('[Android-热更] 上游缺少 Mirror 酱客户端，回退到 Git 通道')
                return None
            _, branch = self.sources()
            # 与上游同一门控：镜像检出不是 master 时不套用 master 的 Git Pack，
            # 否则会把 dev 检出整体换成更旧的 master 快照。
            # Same gate as upstream: a non-master checkout must not take master packs,
            # otherwise the dev tree would be replaced by an older master snapshot.
            if branch != MIRROR_CHYAN_BRANCH:
                module.logger.warning(
                    f'[Android-热更] Mirror 酱仅支持 {MIRROR_CHYAN_BRANCH} 分支，'
                    f'当前为 {branch}，回退到 Git 通道'
                )
                return None
            return MirrorChyanClient(
                folder=str(folder or self.root),
                cdk=cdk,
                source='origin',
                branch=branch,
                git=shutil.which('git') or 'git',
            )

        def _mirror_fetch(self, candidate, target):
            """在候选仓库用 Mirror 酱 Git Pack 取目标版本；失败返回 None 交给 Git 通道。

            Imports the MirrorChyan pack into the candidate repo; returns the commit or None.
            """
            client = self.mirror_chyan(candidate)
            if client is None:
                return None
            try:
                if not client.fetch():
                    return None
                _, branch = self.sources()
                resolved = git(candidate, 'rev-parse', f'refs/remotes/origin/{branch}')
                if re.fullmatch(r'[0-9a-f]{40}', resolved or ''):
                    return resolved
                return None
            except Exception:
                module.logger.exception('[Android-热更] Mirror 酱增量拉取失败，回退到 Git 通道')
                return None
            finally:
                client.close()

        def apply(self):
            """Mirror 酱模式下放宽「必须先知上游 commit」的限制，其余校验保持一致。

            In MirrorChyan mode the target commit is only known after the pack download,
            so availability comes from the version check instead of a remote commit.
            """
            if self.mirror_chyan() is None:
                return super().apply()
            if self.updater_state_locked():
                raise module.ApiError('UPDATE_BUSY', '更新器正在处理其他操作')
            status = self.status()
            if not status['enabled']:
                raise module.ApiError('UPDATE_MANAGED_BY_ANDROID', '宿主未注入预构建前端下载地址')
            if status['busy']:
                raise module.ApiError('UPDATE_BUSY', '增量更新正在进行中')
            if not status['available']:
                raise module.ApiError('UPDATE_UNAVAILABLE', '已是最新版本')
            with self.lock:
                state = self._read_state()
                if state.get('phase') not in (None, 'done'):
                    raise module.ApiError('UPDATE_BUSY', '增量更新正在进行中')
                target = status.get('upstreamHead')
                self._write_state({'phase': 'git', 'target': target, 'error': '', 'updatedAt': self._now()})
                try:
                    thread = threading.Thread(target=self._run, args=(target,), daemon=True)
                    thread.start()
                except RuntimeError as error:
                    self._write_state({'phase': 'done', 'error': '无法启动更新任务', 'updatedAt': self._now()})
                    raise module.ApiError('UPDATE_FAILED', '无法启动更新任务，请重试') from error
            return {'accepted': True, 'target': target}

        def upstream_head(self, force=False):
            cached = self._ls_remote_cache
            if not force and cached and cached[1] and time.monotonic() - cached[0] < 60:
                return cached[1]
            repositories, branch = self.sources()
            head = ''
            failure = ''
            for repository in repositories:
                try:
                    output = git(self.root, 'ls-remote', repository, f'refs/heads/{branch}', timeout=15)
                    head = output.split()[0] if output else ''
                except (OSError, subprocess.SubprocessError) as error:
                    head = ''
                    detail = (getattr(error, 'stderr', None) or str(error)).strip()
                    failure = f'{repository}: {detail}'[-300:]
                if re.fullmatch(r'[0-9a-f]{40}', head):
                    failure = ''
                    break
                head = ''
            if head:
                self._ls_remote_cache = (time.monotonic(), head)
            else:
                self._ls_remote_cache = None
            self._ls_remote_error = failure
            return head

        def dist_ready(self, commit, force=False):
            return True if tools_ready(self.root) else super().dist_ready(commit, force)

        def status(self):
            state = self._read_state()
            manifest = module.frontend_deploy.android_manifest(self.root)
            local = manifest.get('azurpilot_commit')
            if not local:
                try:
                    local = git(self.root, 'rev-parse', 'HEAD')
                except (OSError, subprocess.SubprocessError):
                    local = None
            if not tools_ready(self.root):
                legacy = super().status()
                upstream = legacy.get('upstreamHead') or self.upstream_head()
                return {
                    **legacy,
                    'localBuild': False,
                    'localHead': legacy.get('localHead') or local,
                    'upstreamHead': upstream or None,
                    'error': legacy.get('error') or self._ls_remote_error,
                }
            busy = state.get('phase') not in (None, 'done')
            upstream = state.get('target') if busy else self.upstream_head()
            full = bool(upstream and state.get('target') == upstream and state.get('requiresRuntimeUpdate'))
            error = state.get('error', '') or ('' if busy else self._ls_remote_error)
            if not busy:
                client = self.mirror_chyan()
                if client is not None:
                    try:
                        verdict = client.get_status()
                    except Exception:
                        module.logger.exception('[Android-热更] Mirror 酱版本查询失败，回退到 Git 通道')
                        verdict = 'failed'
                    finally:
                        client.close()
                    if verdict in ('uptodate', 'behind'):
                        # Mirror 酱只给 version_name、不给 commit：可用性以版本结论为准，
                        # upstreamHead 仅用于展示与 Git 回退，可能是 None。
                        # Only version_name is available, so the verdict drives availability.
                        return {
                            'enabled': True,
                            'localHead': local,
                            'upstreamHead': local if verdict == 'uptodate' else (upstream or None),
                            'available': verdict == 'behind',
                            'distReady': True,
                            'localBuild': True,
                            'busy': False,
                            'phase': state.get('phase'),
                            'target': state.get('target'),
                            'error': '',
                            'updatedAt': state.get('updatedAt'),
                            'requiresRuntimeUpdate': False,
                            'mirrorChyan': True,
                        }
            return {
                'enabled': True,
                'localHead': local,
                'upstreamHead': upstream or None,
                'available': bool(upstream and local and local != upstream and not full),
                'distReady': True,
                'localBuild': True,
                'busy': busy,
                'phase': state.get('phase'),
                'target': state.get('target'),
                'error': error,
                'updatedAt': state.get('updatedAt'),
                'requiresRuntimeUpdate': full,
            }

        def _run(self, target):
            if not tools_ready(self.root):
                return super()._run(target)
            from module.runtime.setting import State, mark_dependency_sync_pending
            from module.runtime.startup_memory import mark_update_restart

            def reload():
                with State.restart_lock:
                    if State._restart_requested:
                        raise RuntimeError('WebUI 已请求重启')
                    from module.api.lifecycle import clearup

                    if not clearup():
                        raise RuntimeError('运行中的任务未能安全停止')
                    mark_update_restart()
                    State.dependency_sync_event.set()
                    State._restart_requested = True
                    State.restart_event.set()

            suspended = False
            full = False
            stage = workspace(self.root)
            try:
                if State.restart_event is None or State.dependency_sync_event is None:
                    raise RuntimeError('父监督器不可用，无法安全重启')
                try:
                    old_head = git(self.root, 'rev-parse', 'HEAD')
                except (OSError, subprocess.SubprocessError) as error:
                    full = True
                    raise RuntimeError('源码仓库损坏，请更新完整运行时') from error
                manifest = module.frontend_deploy.android_manifest(self.root)
                if old_head != manifest.get('azurpilot_commit'):
                    full = True
                    raise RuntimeError('源码与版本记录不一致，请更新完整运行时')
                shutil.rmtree(stage, ignore_errors=True)
                stage.mkdir()
                candidate = stage / 'source'
                git(stage, 'clone', '--local', '--no-hardlinks', '--no-checkout', str(self.root), str(candidate))
                # 增量更新优先用 Mirror 酱 Git Pack，失败再走 Git 远端通道。
                # Try the MirrorChyan pack first and fall back to git remotes.
                mirrored = self._mirror_fetch(candidate, target)
                if mirrored:
                    target = mirrored
                else:
                    if not target:
                        raise RuntimeError('无法获取更新目标，请检查 Mirror 酱 CDK 或网络')
                    repositories, _ = self.sources()
                    for index, repository in enumerate(repositories):
                        git(candidate, 'remote', 'set-url', 'origin', repository)
                        try:
                            git(candidate, 'fetch', '--depth', '1', 'origin', target)
                            break
                        except (OSError, subprocess.SubprocessError):
                            if index == len(repositories) - 1:
                                raise
                git(candidate, 'reset', '--hard', target)
                if (candidate / 'uv.lock').read_bytes() != (self.root / 'uv.lock').read_bytes():
                    full = True
                    raise RuntimeError('Python 依赖已变化，请更新完整运行时')
                self._phase('dist')
                build_frontend(module.frontend_deploy, candidate)
                from module.runtime.process_manager import ProcessManager

                names = [instance.config_name + '\n' for instance in ProcessManager.running_instances()]
                mark_dependency_sync_pending()
                module.atomic_write('./config/reloadalas', ''.join(names))
                from module.api.lifecycle import clearup

                suspended = True
                if not clearup():
                    raise RuntimeError('运行中的任务未能安全停止')
                self._phase('manifest')
                write_json(self.root / JOURNAL_FILE, {'oldHead': old_head, 'manifest': manifest})
                if (self.root / 'frontend/dist').exists():
                    (self.root / 'frontend/dist').replace(stage / 'dist.previous')
                git(self.root, 'fetch', '--depth', '1', str(candidate), target)
                git(self.root, 'reset', '--hard', target)
                (candidate / 'frontend/dist').replace(self.root / 'frontend/dist')
                manifest.update(
                    azurpilot_commit=target,
                    frontend_sha256=hashlib.sha256(
                        (self.root / 'frontend/dist/index.html').read_bytes()
                    ).hexdigest(),
                    uv_lock_sha256=hashlib.sha256((self.root / 'uv.lock').read_bytes()).hexdigest(),
                    built_at_utc=now(),
                )
                write_json(self.root / 'BUILD_MANIFEST', manifest)
                self._phase('reload')
                write_json(
                    self.root / STATE_FILE,
                    {'phase': 'done', 'result': 'updated', 'target': target, 'error': '', 'updatedAt': now()},
                )
                reload()
                (self.root / JOURNAL_FILE).unlink()
            except Exception as error:
                module.logger.exception('[Android-热更] 本地更新失败')
                recover_error = None
                try:
                    if (self.root / JOURNAL_FILE).exists():
                        recover(self.root)
                except Exception as rollback_error:
                    recover_error = rollback_error
                write_json(
                    self.root / STATE_FILE,
                    {
                        'phase': 'done',
                        'result': 'failed',
                        'target': target,
                        'requiresRuntimeUpdate': full,
                        'error': (getattr(recover_error or error, 'stderr', None) or str(recover_error or error))[-300:],
                        'updatedAt': now(),
                    },
                )
                if suspended and recover_error is None and not State._restart_requested:
                    try:
                        reload()
                    except Exception:
                        module.logger.exception('[Android-热更] 恢复任务失败')
            finally:
                if not (self.root / JOURNAL_FILE).exists():
                    shutil.rmtree(stage, ignore_errors=True)

    module.AndroidUpdateService = LocalUpdateService
    module.android_update_service = LocalUpdateService()


class _Loader(importlib.abc.Loader):
    def __init__(self, original, patch):
        self.original = original
        self.patch = patch

    def create_module(self, spec):
        return self.original.create_module(spec)

    def exec_module(self, module):
        self.original.exec_module(module)
        self.patch(module)


class _Finder(importlib.abc.MetaPathFinder):
    _android_update_adapter = True
    patches = {'deploy.frontend': patch_frontend, 'module.api.android_update': patch_service}

    def find_spec(self, fullname, path, target=None):
        if fullname not in self.patches:
            return None
        spec = importlib.machinery.PathFinder.find_spec(fullname, path)
        if spec and spec.loader:
            spec.loader = _Loader(spec.loader, self.patches[fullname])
        return spec


def install():
    """幂等安装前端构建与本地更新钩子。 / Installs frontend build and local updater hooks lazily."""
    if any(getattr(finder, '_android_update_adapter', False) for finder in sys.meta_path):
        return
    sys.meta_path.insert(0, _Finder())
    for name, patch in _Finder.patches.items():
        if name in sys.modules:
            patch(sys.modules[name])
