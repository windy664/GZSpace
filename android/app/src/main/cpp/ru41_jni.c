// JNI 薄壳：把 Kotlin 的后台调用接到 re41-ffi 的 C ABI 上。
//
// 不链接 libru41_ffi.so，用 dlopen/dlsym：这样本模块可以先编译，
// 真库由 jniLibs/<abi>/libru41_ffi.so 提供（Ru41 CI 的 android artifact）。
// 符号不对/库缺失时返回 JSON 错误，不 abort 进程。
#include <android/log.h>
#include <dlfcn.h>
#include <jni.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define TAG "ru41-headless"
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)

typedef int32_t (*ru41_open_fn)(const char *config_json, void **out_handle);
typedef int32_t (*ru41_run_once_fn)(void *handle, const char *request_json, char **out_resp);
typedef int32_t (*ru41_call_fn)(void *handle, const char *request_json, char **out_resp);
typedef void (*ru41_free_string_fn)(char *text);
typedef void (*ru41_close_fn)(void *handle);

typedef struct {
    void *lib;
    ru41_open_fn open;
    ru41_run_once_fn run_once;
    ru41_call_fn call;
    ru41_free_string_fn free_string;
    ru41_close_fn close;
} Api;

static Api api;
static int api_ready = 0;

static int load_api(void) {
    if (api_ready) return 1;
    api.lib = dlopen("libru41_ffi.so", RTLD_NOW | RTLD_LOCAL);
    if (!api.lib) {
        LOGE("dlopen libru41_ffi.so failed: %s", dlerror());
        return 0;
    }
    api.open = (ru41_open_fn)dlsym(api.lib, "ru41_open");
    api.run_once = (ru41_run_once_fn)dlsym(api.lib, "ru41_engine_run_once");
    api.call = (ru41_call_fn)dlsym(api.lib, "ru41_call");
    api.free_string = (ru41_free_string_fn)dlsym(api.lib, "ru41_free_string");
    api.close = (ru41_close_fn)dlsym(api.lib, "ru41_close");
    if (!api.open || !api.run_once || !api.free_string || !api.close) {
        LOGE("libru41_ffi.so missing symbols");
        return 0;
    }
    api_ready = 1;
    return 1;
}

static jstring make_string(JNIEnv *env, const char *text) {
    return (*env)->NewStringUTF(env, text ? text : "");
}

static jstring error_json(JNIEnv *env, const char *code, const char *message) {
    char buffer[1024];
    snprintf(buffer, sizeof(buffer), "{\"error\":{\"code\":\"%s\",\"message\":\"%s\"}}",
             code, message ? message : "");
    return make_string(env, buffer);
}

// Java_com_torin_gzspace_Headless_ru41RunOnce
JNIEXPORT jstring JNICALL
Java_com_torin_gzspace_Headless_ru41RunOnce(JNIEnv *env, jobject thiz, jstring db_path,
                                            jstring config_path, jstring request_json) {
    (void)thiz;
    if (!db_path) return error_json(env, "invalid_argument", "db_path is required");
    if (!load_api()) return error_json(env, "unavailable", "libru41_ffi.so not loaded");

    const char *db = (*env)->GetStringUTFChars(env, db_path, NULL);
    const char *cfg = config_path ? (*env)->GetStringUTFChars(env, config_path, NULL) : NULL;
    const char *req = "{}";
    int req_from_java = 0;
    if (request_json) {
        req = (*env)->GetStringUTFChars(env, request_json, NULL);
        req_from_java = 1;
    }

    char open_json[2048];
    if (cfg && cfg[0]) {
        snprintf(open_json, sizeof(open_json),
                 "{\"db_path\":\"%s\",\"config_path\":\"%s\"}", db, cfg);
    } else {
        snprintf(open_json, sizeof(open_json), "{\"db_path\":\"%s\"}", db);
    }

    void *handle = NULL;
    int rc = api.open(open_json, &handle);
    jstring result;
    if (rc != 0 || handle == NULL) {
        result = error_json(env, "open_failed", "ru41_open failed");
    } else {
        char *out = NULL;
        rc = api.run_once(handle, req, &out);
        if (out) {
            result = make_string(env, out);
            api.free_string(out);
        } else {
            result = error_json(env, "run_failed", "ru41_engine_run_once returned no body");
        }
        if (rc != 0) {
            api.close(handle);
            // 仍把 JSON 错误体交给 Kotlin（rc 只在日志里）。
            LOGE("run_once rc=%d", rc);
        } else {
            api.close(handle);
        }
    }

    if (req_from_java) (*env)->ReleaseStringUTFChars(env, request_json, req);
    if (cfg) (*env)->ReleaseStringUTFChars(env, config_path, cfg);
    (*env)->ReleaseStringUTFChars(env, db_path, db);
    return result;
}
