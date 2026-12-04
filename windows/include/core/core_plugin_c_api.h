#pragma once
#include <flutter_plugin_registrar.h>

#ifdef CORE_PLUGIN_IMPL
#define CORE_EXPORT __declspec(dllexport)
#else
#define CORE_EXPORT __declspec(dllimport)
#endif

#ifdef __cplusplus
extern "C" {
#endif
CORE_EXPORT void CorePluginCApiRegisterWithRegistrar(FlutterDesktopPluginRegistrarRef registrar);
#ifdef __cplusplus
}
#endif
