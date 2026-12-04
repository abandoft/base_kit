#include "include/base_kit/base_kit_plugin_c_api.h"

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <shellapi.h>
#include <charconv>
#include <cstdint>
#include <cwctype>
#include <filesystem>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using List = flutter::EncodableList;
using Result = flutter::MethodResult<Value>;
namespace fs = std::filesystem;

std::string arg(const Map& args, const char* key) {
  auto it = args.find(Value(key));
  if (it == args.end()) return {};
  const auto* text = std::get_if<std::string>(&it->second);
  return text ? *text : "";
}

std::wstring wide(const std::string& value) {
  const int size = static_cast<int>(value.size());
  int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(), size, nullptr, 0);
  if (count <= 0) return {};
  std::wstring out(count, L'\0');
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(), size, out.data(), count);
  return out;
}

std::wstring host_name() {
  std::vector<wchar_t> path(32768);
  DWORD len = GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size()));
  if (!len || len == path.size()) throw std::runtime_error("Cannot determine host executable");
  return std::wstring(path.data(), len);
}

std::wstring metadata(std::vector<BYTE>& info, const wchar_t* field) {
  wchar_t query[96]{};
  for (unsigned codepage : {1252u, 1200u}) {
    swprintf_s(query, sizeof(query) / sizeof(*query), L"\\StringFileInfo\\0409%04x\\%ls", codepage, field);
    wchar_t* text = nullptr;
    UINT count = 0;
    if (!VerQueryValueW(info.data(), query, reinterpret_cast<void**>(&text), &count) || !count) continue;
    std::wstring value(text);
    while (!value.empty() && iswspace(value.back())) value.pop_back();
    for (auto& c : value) {
      if (c < L' ' || wcschr(L"\\/:*?\"<>|", c)) c = L'_';
    }
    if (value.size() > 255) {
      value.resize(255);
      if (value.back() >= 0xd800 && value.back() <= 0xdbff) value.pop_back();
    }
    while (!value.empty() && (iswspace(value.back()) || value.back() == L'.')) value.pop_back();
    return value;
  }
  return {};
}

fs::path app_id() {
  const auto exe = host_name();
  DWORD unused = 0;
  std::vector<BYTE> info(GetFileVersionInfoSizeW(exe.c_str(), &unused));
  if (!info.empty() && GetFileVersionInfoW(exe.c_str(), 0, static_cast<DWORD>(info.size()), info.data())) {
    const auto company = metadata(info, L"CompanyName");
    const auto product = metadata(info, L"ProductName");
    return fs::path(company) / (product.empty() ? fs::path(exe).stem() : fs::path(product));
  }
  return fs::path(exe).stem();
}

HRESULT folder(REFKNOWNFOLDERID id, fs::path& path) {
  PWSTR raw = nullptr;
  const HRESULT status = SHGetKnownFolderPath(id, KF_FLAG_DEFAULT, nullptr, &raw);
  std::unique_ptr<wchar_t, decltype(&CoTaskMemFree)> resolved(raw, &CoTaskMemFree);
  if (SUCCEEDED(status) && resolved) path = resolved.get();
  return status;
}

void paths(const std::string& kind, const Map& args, Result& result) {
  fs::path dir;
  HRESULT status = S_OK;
  const bool app_directory = kind == "support" || kind == "cache";
  if (kind == "temporary") {
    std::vector<wchar_t> buffer(32768);
    const DWORD length = GetTempPathW(static_cast<DWORD>(buffer.size()), buffer.data());
    if (length == 0 || length >= buffer.size())
      throw std::system_error(length ? ERROR_INSUFFICIENT_BUFFER : GetLastError(), std::system_category());
    dir = buffer.data();
    if (!dir.has_filename() && dir != dir.root_path()) dir = dir.parent_path();
    fs::create_directories(dir);
  }
  else if (kind == "downloads") status = folder(FOLDERID_Downloads, dir);
  else if (kind == "documents") status = folder(FOLDERID_Documents, dir);
  else if (kind == "knownFolder") {
    GUID id{};
    if (FAILED(CLSIDFromString(wide(arg(args, "folderId")).c_str(), &id))) {
      result.Error("invalid_argument", "Invalid Known Folder GUID");
      return;
    }
    status = folder(id, dir);
  } else if (app_directory) {
    status = folder(kind == "support" ? FOLDERID_RoamingAppData : FOLDERID_LocalAppData, dir);
  } else { result.Error("unsupported", "Directory unavailable on Windows"); return; }
  if (status == E_INVALIDARG || status == E_FAIL) {
    result.Error("known_folder", "SHGetKnownFolderPath failed", Value(static_cast<std::int32_t>(status)));
    return;
  }
  if (app_directory && !dir.empty()) {
    dir /= app_id();
    if (dir.native().size() <= MAX_PATH) fs::create_directories(dir);
  }
  List found;
  if (!dir.empty()) found.emplace_back(dir.u8string());
  result.Success(Value(found));
}

// Keep ASCII escapes for PathCreateFromUrlW so that it handles spaces, literal
// percent signs and path separators once. Convert UTF-8 filenames to UTF-16 first.
std::string decode_non_ascii_escapes(const std::string& text) {
  std::string bytes;
  bytes.reserve(text.size());
  for (size_t i = 0; i < text.size(); ++i) {
    if (text[i] == '%' && i + 2 < text.size()) {
      const char* end = text.data() + i + 3;
      unsigned int byte = 0;
      const auto hex = std::from_chars(text.data() + i + 1, end, byte, 16);
      if (hex.ptr == end && byte >= 0x80) {
        bytes.push_back(static_cast<char>(byte));
        i += 2;
        continue;
      }
    }
    bytes.push_back(text[i]);
  }
  return bytes;
}

void open_url(const std::string& text, bool probe, Result& result) {
  const std::wstring url = wide(text);
  if (probe) {
    const auto colon = url.find(L':');
    const bool found = colon != url.npos && colon != 0 &&
        RegGetValueW(HKEY_CLASSES_ROOT, url.substr(0, colon).c_str(), L"URL Protocol",
                     RRF_RT_ANY, nullptr, nullptr, nullptr) == ERROR_SUCCESS;
    result.Success(Value(found));
    return;
  }
  if (!UrlIsW(url.c_str(), URLIS_URL)) { result.Success(Value(false)); return; }
  std::wstring target = url;
  if (UrlIsFileUrlW(url.c_str())) {
    std::vector<wchar_t> buffer(32768);
    DWORD size = static_cast<DWORD>(buffer.size());
    const std::wstring file_url = wide(decode_non_ascii_escapes(text));
    const auto& source = file_url.empty() ? url : file_url;
    if (FAILED(PathCreateFromUrlW(source.c_str(), buffer.data(), &size, 0))) {
      result.Error("open_error", "Invalid file URL");
      return;
    }
    target.assign(buffer.data(), size);
  }
  SHELLEXECUTEINFOW command{};
  command.cbSize = sizeof(command);
  command.fMask = SEE_MASK_FLAG_NO_UI;
  command.lpVerb = L"open";
  command.lpFile = target.c_str();
  command.nShow = SW_SHOWNORMAL;
  if (ShellExecuteExW(&command)) { result.Success(Value(true)); return; }
  const DWORD code = GetLastError();
  if (code == ERROR_NO_ASSOCIATION || reinterpret_cast<INT_PTR>(command.hInstApp) == SE_ERR_NOASSOC) {
    result.Success(Value(false));
  } else {
    result.Error("open_error", "ShellExecuteExW failed with error " + std::to_string(code));
  }
}

void handle(const flutter::MethodCall<Value>& call, Result& result) {
  const auto& args = std::get<Map>(*call.arguments());
  const auto& method = call.method_name();
  if (method == "paths") paths(arg(args, "kind"), args, result);
  else if (method == "preferences.read" || method == "preferences.write" || method == "preferences.clear")
    paths("support", args, result);
  else if (method == "canLaunch" || method == "launch")
    open_url(arg(args, "url"), method == "canLaunch", result);
  else if (method == "supportsMode")
    result.Success(Value(arg(args, "mode") == "platformDefault" || arg(args, "mode") == "externalApplication"));
  else if (method == "supportsClose") result.Success(Value(false));
  else if (method == "closeWebView") result.Success();
  else result.NotImplemented();
}
}  // namespace

void BaseKitPluginCApiRegisterWithRegistrar(FlutterDesktopPluginRegistrarRef registrar) {
  auto* win = flutter::PluginRegistrarManager::GetInstance()->GetRegistrar<flutter::PluginRegistrarWindows>(registrar);
  flutter::MethodChannel<Value> channel(win->messenger(), "com.abandoft.base_kit", &flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler([](const flutter::MethodCall<Value>& call, std::unique_ptr<Result> result) {
    try { handle(call, *result); }
    catch (const std::exception& e) { result->Error("base_kit", e.what()); }
  });
}
