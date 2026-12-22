// ONNX Runtime C API 직접 호출 (안드로이드, #675)
// 플러그인 경로는 추론마다 텐서를 Dart↔Kotlin 으로 여러 번 복사 > 같은 라이브러리·같은 세션 설정을 복사 없이 실행
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "third_party/onnxruntime/onnxruntime_c_api.h"

#define EXPORT __attribute__((visibility("default"), used))
// 오류 문구 버퍼 크기 (바이트)
#define ERROR_CAPACITY 512

typedef struct {
  const OrtApi* api;
  OrtEnv* env;
  OrtSession* session;
  OrtMemoryInfo* memory;
} BsOrtSession;

// ORT 상태 > 성공이면 1, 실패면 문구를 옮기고 0 (상태는 항상 해제)
static int bs_ok(const OrtApi* api, OrtStatus* status, char* error) {
  if (status == NULL) return 1;
  snprintf(error, ERROR_CAPACITY, "%s", api->GetErrorMessage(status));
  api->ReleaseStatus(status);
  return 0;
}

static const OrtApi* bs_load_api(char* error) {
  // 앱에 플러그인이 넣은 라이브러리를 그대로 사용
  void* library = dlopen("libonnxruntime.so", RTLD_NOW | RTLD_LOCAL);
  if (library == NULL) {
    snprintf(error, ERROR_CAPACITY, "dlopen libonnxruntime.so failed");
    return NULL;
  }
  const OrtApiBase* (*get_base)(void) =
      (const OrtApiBase* (*)(void))dlsym(library, "OrtGetApiBase");
  const OrtApi* api = get_base == NULL ? NULL : get_base()->GetApi(ORT_API_VERSION);
  if (api == NULL) snprintf(error, ERROR_CAPACITY, "ORT api %d not available", ORT_API_VERSION);
  return api;
}

EXPORT void bs_ort_close(BsOrtSession* handle) {
  if (handle == NULL) return;
  if (handle->session != NULL) handle->api->ReleaseSession(handle->session);
  if (handle->memory != NULL) handle->api->ReleaseMemoryInfo(handle->memory);
  if (handle->env != NULL) handle->api->ReleaseEnv(handle->env);
  free(handle);
}

// 모델 바이트 > 세션 (CPU). 스레드 수·그래프 최적화는 ORT 기본, 설정 키·값은 플러그인 세션과 동일하게 전달받음
EXPORT BsOrtSession* bs_ort_open(const void* model, size_t model_length,
                                 const char* const* keys,
                                 const char* const* values, int32_t config_count,
                                 char* error) {
  const OrtApi* api = bs_load_api(error);
  if (api == NULL) return NULL;
  BsOrtSession* handle = (BsOrtSession*)calloc(1, sizeof(BsOrtSession));
  if (handle == NULL) return NULL;
  handle->api = api;
  OrtSessionOptions* options = NULL;
  int is_opened =
      bs_ok(api, api->CreateEnv(ORT_LOGGING_LEVEL_WARNING, "ballpen", &handle->env), error) &&
      bs_ok(api, api->CreateSessionOptions(&options), error);
  for (int32_t index = 0; is_opened && index < config_count; index++) {
    is_opened = bs_ok(api, api->AddSessionConfigEntry(options, keys[index], values[index]), error);
  }
  is_opened = is_opened &&
      bs_ok(api, api->CreateSessionFromArray(handle->env, model, model_length, options, &handle->session), error) &&
      bs_ok(api, api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &handle->memory), error);
  if (options != NULL) api->ReleaseSessionOptions(options);
  if (is_opened) return handle;
  bs_ort_close(handle);
  return NULL;
}

// float32 입력 1개 > 출력 1개. 반환 버퍼는 bs_ort_free 로 해제, 실패면 NULL
EXPORT float* bs_ort_run(BsOrtSession* handle, const char* input_name,
                         float* input, size_t input_count, const int64_t* shape,
                         size_t rank, const char* output_name,
                         int64_t* output_count, char* error) {
  const OrtApi* api = handle->api;
  OrtValue* input_value = NULL;
  OrtValue* output_value = NULL;
  OrtTensorTypeAndShapeInfo* info = NULL;
  float* result = NULL;
  const char* input_names[] = {input_name};
  const char* output_names[] = {output_name};
  size_t count = 0;
  float* data = NULL;
  // 입력 텐서는 받은 버퍼를 그대로 감쌈 (복사 없음)
  if (bs_ok(api, api->CreateTensorWithDataAsOrtValue(handle->memory, input, input_count * sizeof(float), shape, rank, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &input_value), error) &&
      bs_ok(api, api->Run(handle->session, NULL, input_names, (const OrtValue* const*)&input_value, 1, output_names, 1, &output_value), error) &&
      bs_ok(api, api->GetTensorTypeAndShape(output_value, &info), error) &&
      bs_ok(api, api->GetTensorShapeElementCount(info, &count), error) &&
      bs_ok(api, api->GetTensorMutableData(output_value, (void**)&data), error)) {
    result = (float*)malloc(count * sizeof(float));
    if (result != NULL) {
      memcpy(result, data, count * sizeof(float));
      *output_count = (int64_t)count;
    }
  }
  if (info != NULL) api->ReleaseTensorTypeAndShapeInfo(info);
  if (output_value != NULL) api->ReleaseValue(output_value);
  if (input_value != NULL) api->ReleaseValue(input_value);
  return result;
}

EXPORT void bs_ort_free(float* buffer) { free(buffer); }
