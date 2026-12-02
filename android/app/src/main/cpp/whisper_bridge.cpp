#include <jni.h>
#include <algorithm>
#include <cstdio>
#include <sstream>
#include <string>
#include <vector>
#include "whisper.h"
#ifdef ALESSANDRIA_VULKAN
#include "ggml-vulkan.h"
#endif

namespace {
struct JavaString {
    JNIEnv *env;
    jstring string;
    const char *chars;
    JavaString(JNIEnv *env, jstring string) : env(env), string(string), chars(env->GetStringUTFChars(string, nullptr)) {}
    ~JavaString() { if (chars) env->ReleaseStringUTFChars(string, chars); }
};

void fail(JNIEnv *env, const char *message) {
    env->ThrowNew(env->FindClass("java/io/IOException"), message);
}

std::string quoted(const std::string &text) {
    std::string value = "\"";
    for (unsigned char c : text) {
        if (c == '"' || c == '\\') {
            value += '\\';
            value += c;
        } else if (c < 32) {
            char escape[7];
            std::snprintf(escape, sizeof(escape), "\\u%04x", c);
            value += escape;
        } else {
            value += static_cast<char>(c);
        }
    }
    return value + '"';
}

double seconds(int64_t ticks) { return ticks / 100.0; }

struct Word {
    int64_t start, end;
    std::string text;
};

void write_segments(std::ostringstream &json, whisper_context *context) {
    json << '[';
    const int segments = whisper_full_n_segments(context);
    for (int segment = 0; segment < segments; ++segment) {
        if (segment) json << ',';
        const int64_t start = whisper_full_get_segment_t0(context, segment);
        const int64_t end = whisper_full_get_segment_t1(context, segment);
        json << "{\"start\":" << seconds(start) << ",\"end\":" << seconds(end)
             << ",\"text\":" << quoted(whisper_full_get_segment_text(context, segment)) << ",\"words\":[";
        std::vector<Word> words;
        const int tokens = whisper_full_n_tokens(context, segment);
        for (int token = 0; token < tokens; ++token) {
            const auto data = whisper_full_get_token_data(context, segment, token);
            if (data.id >= whisper_token_eot(context)) continue;
            std::string text = whisper_full_get_token_text(context, segment, token);
            const auto first = text.find_first_not_of(" \t\n\r");
            if (first == std::string::npos) continue;
            if (words.empty() || first != 0) {
                words.push_back({data.t0, data.t1, text.substr(first)});
            } else {
                words.back().text += text;
                words.back().end = std::max(words.back().end, data.t1);
            }
        }
        bool wrote_word = false;
        for (const auto &word : words) {
            if (word.start < 0 || word.end <= word.start) continue;
            if (wrote_word) json << ',';
            wrote_word = true;
            json << "{\"start\":" << seconds(word.start) << ",\"end\":" << seconds(word.end)
                 << ",\"text\":" << quoted(word.text) << '}';
        }
        json << "]}";
    }
    json << ']';
}
}

extern "C" JNIEXPORT jstring JNICALL
Java_it_alessandria_reader_WhisperEngine_00024Native_gpu(JNIEnv *env, jclass) {
#ifdef ALESSANDRIA_VULKAN
    try {
        if (ggml_backend_vk_get_device_count() > 0) {
            char name[256] = {};
            ggml_backend_vk_get_device_description(0, name, sizeof(name));
            return env->NewStringUTF(name);
        }
    } catch (...) {}
#endif
    return env->NewStringUTF("");
}

extern "C" JNIEXPORT jlong JNICALL
Java_it_alessandria_reader_WhisperEngine_00024Native_load(JNIEnv *env, jclass, jstring model, jboolean gpu) {
    const JavaString path(env, model);
    if (!path.chars) return 0;
    auto parameters = whisper_context_default_params();
    parameters.use_gpu = gpu;
    whisper_context *context = nullptr;
    try {
        context = whisper_init_from_file_with_params(path.chars, parameters);
    } catch (const std::exception &error) {
        fail(env, error.what());
        return 0;
    }
    if (!context) fail(env, "Could not load the bundled Whisper model.");
    return reinterpret_cast<jlong>(context);
}

extern "C" JNIEXPORT void JNICALL
Java_it_alessandria_reader_WhisperEngine_00024Native_release(JNIEnv *, jclass, jlong handle) {
    whisper_free(reinterpret_cast<whisper_context *>(handle));
}

extern "C" JNIEXPORT jbyteArray JNICALL
Java_it_alessandria_reader_WhisperEngine_00024Native_infer(JNIEnv *env, jclass, jlong handle,
        jfloatArray input, jint count, jstring language, jint threads) {
    auto *context = reinterpret_cast<whisper_context *>(handle);
    if (!context || count <= 0 || count > env->GetArrayLength(input)) {
        fail(env, "Invalid Whisper audio buffer.");
        return nullptr;
    }
    const JavaString locale(env, language);
    if (!locale.chars) return nullptr;
    if (locale.chars[0] && whisper_lang_id(locale.chars) < 0) {
        fail(env, "Unsupported Whisper language code.");
        return nullptr;
    }
    std::vector<float> samples(count);
    env->GetFloatArrayRegion(input, 0, count, samples.data());
    auto params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    params.language = locale.chars[0] ? locale.chars : "auto";
    params.n_threads = threads;
    params.no_context = true;
    params.token_timestamps = true;
    params.print_progress = false;
    params.print_realtime = false;
    params.print_timestamps = false;
    int result;
    try {
        result = whisper_full(context, params, samples.data(), count);
    } catch (const std::exception &error) {
        fail(env, error.what());
        return nullptr;
    }
    if (result != 0) {
        fail(env, "Whisper could not transcribe this audio.");
        return nullptr;
    }
    std::ostringstream json;
    write_segments(json, context);
    const std::string value = json.str();
    jbyteArray bytes = env->NewByteArray(static_cast<jsize>(value.size()));
    if (bytes) env->SetByteArrayRegion(bytes, 0, static_cast<jsize>(value.size()),
        reinterpret_cast<const jbyte *>(value.data()));
    return bytes;
}

