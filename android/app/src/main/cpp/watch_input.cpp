#include <jni.h>
#include <dlfcn.h>
#include <algorithm>
#include <cstdint>
#include <new>
#include <string>

// Layout from libmpv's stream_cb.h, including cancel_fn (client API 1.106).
// Android packages the player binary without its C headers.
struct StreamCallbacks {
    void *cookie;
    int64_t (*read)(void *, char *, uint64_t);
    int64_t (*seek)(void *, int64_t);
    int64_t (*size)(void *);
    void (*close)(void *);
    void (*cancel)(void *);
};
using OpenCallback = int (*)(void *, char *, StreamCallbacks *);
using RegisterStream = int (*)(void *, const char *, void *, OpenCallback);

namespace {
JavaVM *vm;
jclass sources;
jmethodID open_reader, read_at, reader_size, close_reader, cancel_reader;

class CallbackEnv {
public:
    JNIEnv *env = nullptr;
    CallbackEnv() {
        if (vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6) == JNI_EDETACHED) {
            attached = vm->AttachCurrentThread(&env, nullptr) == JNI_OK;
        }
    }
    ~CallbackEnv() { if (attached) vm->DetachCurrentThread(); }
private:
    bool attached = false;
};

bool failed(JNIEnv *env) {
    if (!env->ExceptionCheck()) return false;
    env->ExceptionClear();
    return true;
}

struct Reader {
    jobject source;
    int64_t size;
    int64_t position;
};

int64_t read_bytes(void *cookie, char *buffer, uint64_t requested) {
    auto *r = static_cast<Reader *>(cookie);
    const auto count = std::min<uint64_t>({requested, 256 * 1024,
                                           static_cast<uint64_t>(r->size - r->position)});
    if (count == 0) return 0;
    CallbackEnv ctx;
    if (!ctx.env) return -1;
    jobject target = ctx.env->NewDirectByteBuffer(buffer, static_cast<jlong>(count));
    if (failed(ctx.env) || !target) return -1;
    jint n = ctx.env->CallIntMethod(r->source, read_at, static_cast<jlong>(r->position), target);
    ctx.env->DeleteLocalRef(target);
    if (failed(ctx.env) || n <= 0 || static_cast<uint64_t>(n) > count) return -1;
    r->position += n;
    return n;
}

int64_t seek_bytes(void *cookie, int64_t offset) {
    auto *r = static_cast<Reader *>(cookie);
    if (offset < 0 || offset > r->size) return -1;
    return r->position = offset;
}

int64_t size_bytes(void *cookie) { return static_cast<Reader *>(cookie)->size; }

void cancel(void *cookie) {
    CallbackEnv ctx;
    if (ctx.env) {
        ctx.env->CallVoidMethod(static_cast<Reader *>(cookie)->source, cancel_reader);
        failed(ctx.env);
    }
}

void close_stream(void *cookie) {
    auto *r = static_cast<Reader *>(cookie);
    CallbackEnv ctx;
    if (ctx.env) {
        ctx.env->CallVoidMethod(r->source, close_reader);
        failed(ctx.env);
        ctx.env->DeleteGlobalRef(r->source);
    }
    delete r;
}

int open_stream(void *cookie, char *uri, StreamCallbacks *info) {
    // The registration lives until libmpv destroys the core. Only a numeric
    // key survives release; no pointer to an old player or HTTP session does.
    const uintptr_t id = reinterpret_cast<uintptr_t>(cookie);
    if ("watchmedia" + std::to_string(id) + "://video" != uri) return -13;
    CallbackEnv ctx;
    if (!ctx.env) return -13;
    auto *env = ctx.env;
    jobject local = env->CallStaticObjectMethod(sources, open_reader, static_cast<jlong>(id));
    if (failed(env) || !local) return -13;
    const jlong size = env->CallLongMethod(local, reader_size);
    jobject ref = env->NewGlobalRef(local);
    env->DeleteLocalRef(local);
    if (failed(env) || !ref || size <= 0) {
        if (ref) env->DeleteGlobalRef(ref);
        return -13;
    }
    auto *r = new (std::nothrow) Reader{ref, size, 0};
    if (!r) { env->DeleteGlobalRef(ref); return -13; }
    *info = {r, read_bytes, seek_bytes, size_bytes, close_stream, cancel};
    return 0;
}
}  // namespace

extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *java_vm, void *) {
    vm = java_vm;
    CallbackEnv ctx;
    auto *env = ctx.env;
    if (!env) return JNI_ERR;
    jclass registry = env->FindClass("cn/sakuralovesmile/mediaplayer/WatchStreamSources");
    jclass reader = env->FindClass("cn/sakuralovesmile/mediaplayer/WatchRangeReader");
    if (!registry || !reader) return JNI_ERR;
    sources = static_cast<jclass>(env->NewGlobalRef(registry));
    open_reader = env->GetStaticMethodID(registry, "openReader", "(J)Lcn/sakuralovesmile/mediaplayer/WatchRangeReader;");
    read_at = env->GetMethodID(reader, "readAt", "(JLjava/nio/ByteBuffer;)I");
    reader_size = env->GetMethodID(reader, "getLength", "()J");
    close_reader = env->GetMethodID(reader, "close", "()V");
    cancel_reader = env->GetMethodID(reader, "cancel", "()V");
    if (!sources || !open_reader || !read_at || !reader_size || !close_reader || !cancel_reader) return JNI_ERR;
    return JNI_VERSION_1_6;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_cn_sakuralovesmile_mediaplayer_WatchStreamSources_registerProtocol(
        JNIEnv *, jobject, jlong handle, jlong key) {
    // media_kit already owns the loaded libmpv instance and the mpv_handle.
    static void *library = dlopen("libmpv.so", RTLD_NOW | RTLD_LOCAL);
    if (!library || !handle || key <= 0 || static_cast<uint64_t>(key) > UINTPTR_MAX) return false;
    static auto add = reinterpret_cast<RegisterStream>(dlsym(library, "mpv_stream_cb_add_ro"));
    using ApiVersion = unsigned long (*)();
    static auto version = reinterpret_cast<ApiVersion>(dlsym(library, "mpv_client_api_version"));
    if (!add || !version || version() < 0x1006a) return false;
    std::string protocol = "watchmedia" + std::to_string(key);
    return add(reinterpret_cast<void *>(static_cast<uintptr_t>(handle)), protocol.c_str(),
               reinterpret_cast<void *>(static_cast<uintptr_t>(key)), open_stream) == 0;
}
