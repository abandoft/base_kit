#include "include/base_kit/base_kit_plugin.h"

#include <gio/gio.h>
#include <glib/gstdio.h>
#include <gtk/gtk.h>
#include <cerrno>
#include <string>

namespace {
using std::string;

string argument(FlValue* args, const char* name) {
  FlValue* value = fl_value_lookup_string(args, name);
  return value && fl_value_get_type(value) == FL_VALUE_TYPE_STRING ? fl_value_get_string(value) : "";
}

FlMethodResponse* success(FlValue* value = nullptr) {
  return FL_METHOD_RESPONSE(fl_method_success_response_new(value));
}
FlMethodResponse* error(const char* message, const char* code = "base_kit") {
  return FL_METHOD_RESPONSE(fl_method_error_response_new(code, message, nullptr));
}

string app_directory(const char* parent) {
  GApplication* app = g_application_get_default();
  const char* id = app ? g_application_get_application_id(app) : nullptr;
  if (id && *id) return string(parent) + "/" + id;
  g_autofree gchar* path = g_file_read_link("/proc/self/exe", nullptr);
  g_autofree gchar* executable = g_path_get_basename(path ? path : (g_get_prgname() ? g_get_prgname() : "app"));
  string name(executable);
  const auto dot = name.rfind('.');
  if (dot != string::npos && dot != 0) name.erase(dot);
  return string(parent) + "/" + name;
}

FlMethodResponse* directories(const string& kind) {
  string path;
  if (kind == "support" || kind == "cache") {
    path = app_directory(kind == "support" ? g_get_user_data_dir() : g_get_user_cache_dir());
    if (g_mkdir_with_parents(path.c_str(), 0700) < 0) return error(g_strerror(errno));
  } else if (kind == "documents" || kind == "downloads") {
    const bool documents = kind == "documents";
    const auto flags = static_cast<GSubprocessFlags>(G_SUBPROCESS_FLAGS_STDOUT_PIPE | G_SUBPROCESS_FLAGS_STDERR_SILENCE);
    g_autoptr(GSubprocess) query = g_subprocess_new(flags, nullptr, "xdg-user-dir", documents ? "DOCUMENTS" : "DOWNLOAD", nullptr);
    g_autofree gchar* output = nullptr;
    if (query && g_subprocess_communicate_utf8(query, nullptr, nullptr, &output, nullptr, nullptr) &&
        g_subprocess_get_successful(query) && output && *output) {
      path = output;
      path.erase(path.find_last_not_of("\r\n") + 1);
    } else {
      const char* dir = g_get_user_special_dir(documents ? G_USER_DIRECTORY_DOCUMENTS : G_USER_DIRECTORY_DOWNLOAD);
      if (dir) path = dir;
    }
  } else if (kind == "temporary") {
    path = g_get_tmp_dir();
  } else {
    return error("Directory unavailable on Linux", "unsupported");
  }
  g_autoptr(FlValue) paths = fl_value_new_list();
  if (!path.empty()) fl_value_append_take(paths, fl_value_new_string(path.c_str()));
  return success(paths);
}

FlMethodResponse* handle(FlMethodCall* call, FlPluginRegistrar* registrar) {
  const string method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  if (method == "paths") return directories(argument(args, "kind"));
  if (method == "preferences.read" || method == "preferences.write" || method == "preferences.clear")
    return directories("support");
  if (method == "closeWebView") return success();
  bool supported = false;
  if (method == "supportsMode") {
    const string mode = argument(args, "mode");
    supported = mode == "platformDefault" || mode == "externalApplication";
  } else if (method == "launch" || method == "canLaunch") {
    const string url = argument(args, "url");
    g_autofree gchar* scheme = g_uri_parse_scheme(url.c_str());
    if (method == "launch") {
      g_autoptr(GError) failure = nullptr;
      FlView* view = fl_plugin_registrar_get_view(registrar);
      GtkWidget* parent = view ? gtk_widget_get_toplevel(GTK_WIDGET(view)) : nullptr;
      if (GTK_IS_WINDOW(parent)) {
        supported = gtk_show_uri_on_window(GTK_WINDOW(parent), url.c_str(), GDK_CURRENT_TIME, &failure);
      } else {
        supported = g_app_info_launch_default_for_uri(url.c_str(), nullptr, &failure);
      }
      if (!supported) {
        const string message = string("Failed to launch URL: ") + (failure ? failure->message : url);
        return error(message.c_str(), "Launch Error");
      }
    }
    else if (scheme) {
      g_autoptr(GAppInfo) app = g_app_info_get_default_for_uri_scheme(scheme);
      if (!app) {
        g_autoptr(GFile) file = g_file_new_for_uri(url.c_str());
        app = g_file_query_default_handler(file, nullptr, nullptr);
      }
      supported = app != nullptr;
    }
  } else if (method != "supportsClose") {
    return FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  g_autoptr(FlValue) value = fl_value_new_bool(supported);
  return success(value);
}
}  // namespace

void base_kit_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel = fl_method_channel_new(fl_plugin_registrar_get_messenger(registrar),
      "com.abandoft.base_kit", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, [](FlMethodChannel*, FlMethodCall* call, gpointer data) {
    g_autoptr(FlMethodResponse) response = handle(call, FL_PLUGIN_REGISTRAR(data));
    fl_method_call_respond(call, response, nullptr);
  }, g_object_ref(registrar), g_object_unref);
}
