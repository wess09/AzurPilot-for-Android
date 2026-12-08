# Android 打包入口；实现仅从 src/ 的职责模块读取。
# Android packaging entry; implementations live exclusively in src/ responsibility modules.
cmake_minimum_required(VERSION 3.22.1)
project(AzurPilotNative LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
get_filename_component(AZURPILOT_REPOSITORY_ROOT "${CMAKE_CURRENT_LIST_DIR}/../../../.." ABSOLUTE)
include("${CMAKE_CURRENT_LIST_DIR}/coredevice.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/coreml.cmake")
add_executable(runtime_launcher "${AZURPILOT_REPOSITORY_ROOT}/src/core/runtime/native/runtime_launcher.c")
set_target_properties(runtime_launcher PROPERTIES OUTPUT_NAME "libruntime_launcher" SUFFIX ".so")
