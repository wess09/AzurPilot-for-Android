# 仓库目录 / Repository layout

## 中文

仓库的五个业务目录固定为：

```text
src/
  ui/           全部 GUI 与 Flutter 平台接线
  core/         runtime、communication、manage
  coreml/       模型服务、MNN 推理、模型资产
  coredevice/   虚拟屏、无障碍、输入、截图及平台基础设施
test/           单元测试、设备测试、集成测试及测试夹具
runtime/        Linux 运行环境构建材料
tools/          开发工具、依赖准备及构建系统
docs/           文档和图片
```

源码文件直接按能力归类；Kotlin 的 `package` 声明保留，目录不重复展开包名。
Gradle 工程位于 `tools/build/android/`，显式读取四个源码目录及 `test/`。
CMake 构建声明位于 `tools/build/android/native/`，C/C++ 实现位于对应源码模块。
Android 入口位于 `src/ui/`，应用初始化及生命周期协调位于 `src/core/`。

服务端是独立仓库，不作为 Android 仓库的目录或子模块。此次迁出的本地仓库位于同级
`ALAS-AOS-server/`，没有创建远端或提交。

目录结构验证：

```powershell
uv run --python 3.12 python test/repository/test_layout.py
```

## English

The five product directories are `src`, `test`, `runtime`, `tools`, and `docs`.
`src` contains exactly four responsibility modules: `ui`, `core`, `coreml`, and
`coredevice`. Source files are grouped by capability without repeating Kotlin
package paths. Package declarations remain unchanged.

The Gradle project lives in `tools/build/android` and explicitly reads production
sources and external tests. CMake definitions live in `tools/build/android/native`;
native implementations belong to their source modules. The Android entry belongs
to `src/ui`; application initialization and lifecycle orchestration belong to `src/core`.

Server code belongs to an independent repository. The existing code was moved into
the sibling local repository `ALAS-AOS-server`; no remote or commit was created.
