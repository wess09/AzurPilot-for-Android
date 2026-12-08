/**
 * MNN 的通用 FP32 张量桥；每个句柄拥有独立会话，由调用方串行访问。
 * Generic MNN FP32 tensor bridge. Each handle owns a session, serialized by its caller.
 */
#include <jni.h>
#include <MNN/Interpreter.hpp>
#include <MNN/Tensor.hpp>
#include <memory>
#include <vector>
#include <stdexcept>

namespace {
struct Model {
    std::unique_ptr<MNN::Interpreter> interpreter;
    MNN::Session* session = nullptr;
    ~Model() { if (session) interpreter->releaseSession(session); }
};
void fail(JNIEnv* env, const char* message) {
    if (!env->ExceptionCheck()) env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), message);
}
Model& model(jlong handle) {
    if (!handle) throw std::runtime_error("MNN session is closed");
    return *reinterpret_cast<Model*>(handle);
}
MNN::BackendConfig::PrecisionMode mapPrecision(jint mode) {
    switch (mode) {
        case 1: return MNN::BackendConfig::Precision_High;
        case 2: return MNN::BackendConfig::Precision_Low;
        case 3: return MNN::BackendConfig::Precision_Low_BF16;
        default: return MNN::BackendConfig::Precision_Normal;
    }
}
MNN::BackendConfig::PowerMode mapPower(jint mode) {
    switch (mode) {
        case 1: return MNN::BackendConfig::Power_High;
        case 2: return MNN::BackendConfig::Power_Low;
        default: return MNN::BackendConfig::Power_Normal;
    }
}
MNN::BackendConfig::MemoryMode mapMemory(jint mode) {
    switch (mode) {
        case 1: return MNN::BackendConfig::Memory_High;
        case 2: return MNN::BackendConfig::Memory_Low;
        default: return MNN::BackendConfig::Memory_Normal;
    }
}
jlong createSession(JNIEnv* env, jstring path, jint threads, jint precision, jint power, jint memory) {
    try {
        if (!path) throw std::runtime_error("Missing model path");
        const char* bytes = env->GetStringUTFChars(path, nullptr);
        if (!bytes) return 0;
        auto owner = std::make_unique<Model>();
        owner->interpreter.reset(MNN::Interpreter::createFromFile(bytes));
        env->ReleaseStringUTFChars(path, bytes);
        if (!owner->interpreter) throw std::runtime_error("Cannot load MNN model");
        MNN::BackendConfig backendConfig;
        backendConfig.precision = mapPrecision(precision);
        backendConfig.power = mapPower(power);
        backendConfig.memory = mapMemory(memory);
        MNN::ScheduleConfig config;
        config.type = MNN_FORWARD_CPU;
        config.numThread = threads < 1 ? 1 : (threads > 16 ? 16 : threads);
        config.backendConfig = &backendConfig;
        owner->session = owner->interpreter->createSession(config);
        if (!owner->session) throw std::runtime_error("Cannot create MNN session");
        if (owner->interpreter->getSessionInputAll(owner->session).size() != 1 ||
            owner->interpreter->getSessionOutputAll(owner->session).size() != 1)
            throw std::runtime_error("Expected one input and one output");
        return reinterpret_cast<jlong>(owner.release());
    } catch (const std::exception& error) { fail(env, error.what()); return 0; }
}
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_azurpilot_ghio_coreml_MnnNative_create(JNIEnv* env, jclass, jstring path, jint threads) {
    return createSession(env, path, threads, 0, 0, 0);
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_azurpilot_ghio_coreml_MnnNative_createWithConfig(JNIEnv* env, jclass, jstring path, jint threads,
                                                         jint precision, jint power, jint memory) {
    return createSession(env, path, threads, precision, power, memory);
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_azurpilot_ghio_coreml_MnnNative_version(JNIEnv* env, jclass) {
    const char* ver = MNN::getVersion();
    return env->NewStringUTF(ver ? ver : "unknown");
}

extern "C" JNIEXPORT jfloatArray JNICALL
Java_com_azurpilot_ghio_coreml_MnnNative_run(JNIEnv* env, jclass, jlong handle,
                                         jintArray dimensions, jfloatArray values) {
    try {
        auto& owner = model(handle);
        const auto rank = env->GetArrayLength(dimensions);
        if (rank < 1 || rank > 8) throw std::runtime_error("Invalid tensor rank");
        std::vector<int> shape(rank);
        env->GetIntArrayRegion(dimensions, 0, rank, shape.data());
        int64_t count = 1;
        for (auto dimension : shape) {
            if (dimension < 1 || dimension > 4096) throw std::runtime_error("Invalid tensor dimension");
            count *= dimension;
            if (count > 16 * 1024 * 1024) throw std::runtime_error("Tensor is too large");
        }
        if (count != env->GetArrayLength(values)) throw std::runtime_error("Input size mismatch");
        auto input = owner.interpreter->getSessionInput(owner.session, nullptr);
        owner.interpreter->resizeTensor(input, shape);
        owner.interpreter->resizeSession(owner.session);
        MNN::Tensor hostInput(input, MNN::Tensor::CAFFE);
        if (hostInput.elementSize() != count) throw std::runtime_error("MNN input shape mismatch");
        env->GetFloatArrayRegion(values, 0, count, hostInput.host<float>());
        input->copyFromHostTensor(&hostInput);
        if (owner.interpreter->runSession(owner.session) != MNN::NO_ERROR)
            throw std::runtime_error("MNN inference failed");
        auto output = owner.interpreter->getSessionOutput(owner.session, nullptr);
        MNN::Tensor hostOutput(output, MNN::Tensor::CAFFE);
        if (hostOutput.elementSize() < 1 || hostOutput.elementSize() > 16 * 1024 * 1024)
            throw std::runtime_error("MNN output is too large");
        output->copyToHostTensor(&hostOutput);
        auto result = env->NewFloatArray(hostOutput.elementSize());
        if (result) env->SetFloatArrayRegion(result, 0, hostOutput.elementSize(), hostOutput.host<float>());
        return result;
    } catch (const std::exception& error) { fail(env, error.what()); return nullptr; }
}

extern "C" JNIEXPORT jintArray JNICALL
Java_com_azurpilot_ghio_coreml_MnnNative_shape(JNIEnv* env, jclass, jlong handle) {
    try {
        auto& owner = model(handle);
        MNN::Tensor output(owner.interpreter->getSessionOutput(owner.session, nullptr), MNN::Tensor::CAFFE);
        const auto shape = output.shape();
        auto result = env->NewIntArray(shape.size());
        if (result) env->SetIntArrayRegion(result, 0, shape.size(), shape.data());
        return result;
    } catch (const std::exception& error) { fail(env, error.what()); return nullptr; }
}

extern "C" JNIEXPORT void JNICALL
Java_com_azurpilot_ghio_coreml_MnnNative_close(JNIEnv*, jclass, jlong handle) {
    delete reinterpret_cast<Model*>(handle);
}
