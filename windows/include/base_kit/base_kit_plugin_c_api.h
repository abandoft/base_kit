#pragma once
#include <flutter_plugin_registrar.h>

#ifdef BASE_KIT_PLUGIN_IMPL
#define BASE_KIT_EXPORT __declspec(dllexport)
#else
#define BASE_KIT_EXPORT __declspec(dllimport)
#endif

#ifdef __cplusplus
extern "C" {
#endif
BASE_KIT_EXPORT void BaseKitPluginCApiRegisterWithRegistrar(FlutterDesktopPluginRegistrarRef registrar);
#ifdef __cplusplus
}
#endif
