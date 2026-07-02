#include "windows_serial_channel.h"

#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>

#include <algorithm>
#include <atomic>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <variant>
#include <vector>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

std::string ValueString(const EncodableMap& map, const char* key,
                        const std::string& fallback = "") {
  auto it = map.find(EncodableValue(std::string(key)));
  if (it == map.end() || !std::holds_alternative<std::string>(it->second)) {
    return fallback;
  }
  return std::get<std::string>(it->second);
}

int ValueInt(const EncodableMap& map, const char* key, int fallback) {
  auto it = map.find(EncodableValue(std::string(key)));
  if (it == map.end()) {
    return fallback;
  }
  if (std::holds_alternative<int>(it->second)) {
    return std::get<int>(it->second);
  }
  if (std::holds_alternative<int64_t>(it->second)) {
    return static_cast<int>(std::get<int64_t>(it->second));
  }
  return fallback;
}

std::wstring Utf8ToWide(const std::string& value) {
  if (value.empty()) {
    return std::wstring();
  }
  int size = MultiByteToWideChar(CP_UTF8, 0, value.c_str(), -1, nullptr, 0);
  std::wstring result(size - 1, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, value.c_str(), -1, result.data(), size);
  return result;
}

EncodableMap MakeEvent(const std::string& port) {
  return EncodableMap{{EncodableValue("port"), EncodableValue(port)}};
}

class SerialConnection {
 public:
  SerialConnection(std::string port, HANDLE handle,
                   std::function<void(EncodableValue)> emit)
      : port_(std::move(port)), handle_(handle), emit_(std::move(emit)) {}

  ~SerialConnection() { Stop(false); }

  void Start() {
    running_ = true;
    reader_ = std::thread([this]() { ReadLoop(); });
  }

  void Stop(bool notify) {
    bool expected = true;
    if (!running_.compare_exchange_strong(expected, false) &&
        handle_ == INVALID_HANDLE_VALUE) {
      return;
    }
    if (handle_ != INVALID_HANDLE_VALUE) {
      CancelIoEx(handle_, nullptr);
    }
    if (reader_.joinable()) {
      reader_.join();
    }
    if (handle_ != INVALID_HANDLE_VALUE) {
      CloseHandle(handle_);
      handle_ = INVALID_HANDLE_VALUE;
    }
    if (notify) {
      auto event = MakeEvent(port_);
      event[EncodableValue("event")] = EncodableValue("disconnected");
      event[EncodableValue("remote")] = EncodableValue(false);
      event[EncodableValue("reason")] = EncodableValue("local_disconnect");
      emit_(EncodableValue(event));
    }
  }

  bool Write(const std::vector<uint8_t>& bytes) {
    if (handle_ == INVALID_HANDLE_VALUE || bytes.empty()) {
      return false;
    }
    DWORD written = 0;
    return WriteFile(handle_, bytes.data(), static_cast<DWORD>(bytes.size()),
                     &written, nullptr) &&
           written == bytes.size();
  }

  bool IsRunning() const { return running_; }

 private:
  void ReadLoop() {
    std::vector<uint8_t> buffer(512);
    while (running_) {
      DWORD read = 0;
      BOOL ok = ReadFile(handle_, buffer.data(), static_cast<DWORD>(buffer.size()),
                         &read, nullptr);
      if (!running_) {
        break;
      }
      if (ok && read > 0) {
        auto event = MakeEvent(port_);
        event[EncodableValue("bytes")] = EncodableValue(
            std::vector<uint8_t>(buffer.begin(), buffer.begin() + read));
        emit_(EncodableValue(event));
        continue;
      }
      if (!ok) {
        auto error = GetLastError();
        if (error == ERROR_OPERATION_ABORTED && !running_) {
          break;
        }
        running_ = false;
        auto event = MakeEvent(port_);
        event[EncodableValue("event")] = EncodableValue("disconnected");
        event[EncodableValue("remote")] = EncodableValue(true);
        event[EncodableValue("reason")] =
            EncodableValue("read_failed:" + std::to_string(error));
        emit_(EncodableValue(event));
        break;
      }
      Sleep(10);
    }
  }

  std::string port_;
  HANDLE handle_;
  std::atomic<bool> running_{false};
  std::thread reader_;
  std::function<void(EncodableValue)> emit_;
};

class SerialChannelState {
 public:
  void SetSink(std::unique_ptr<flutter::EventSink<EncodableValue>> sink) {
    std::lock_guard<std::mutex> lock(mutex_);
    sink_ = std::move(sink);
  }

  void ClearSink() {
    std::lock_guard<std::mutex> lock(mutex_);
    sink_.reset();
  }

  std::vector<std::string> ListPorts() {
    std::vector<std::string> ports;
    for (int i = 1; i <= 256; ++i) {
      std::wstring name = L"COM" + std::to_wstring(i);
      wchar_t target[512];
      if (QueryDosDeviceW(name.c_str(), target, 512) != 0) {
        ports.push_back("COM" + std::to_string(i));
      }
    }
    return ports;
  }

  bool Connect(const EncodableMap& args, std::string* error) {
    const std::string port = ValueString(args, "portName");
    const int baud_rate = ValueInt(args, "baudRate", 2400);
    const int data_bits = ValueInt(args, "dataBits", 8);
    const int stop_bits = ValueInt(args, "stopBits", 1);
    const std::string parity = ValueString(args, "parity", "none");
    if (port.empty()) {
      *error = "portName is empty";
      return false;
    }

    {
      std::lock_guard<std::mutex> lock(mutex_);
      auto existing = connections_.find(port);
      if (existing != connections_.end()) {
        if (existing->second->IsRunning()) {
          *error = "port already connected";
          return false;
        }
        connections_.erase(existing);
      }
    }

    std::wstring native_name = L"\\\\.\\" + Utf8ToWide(port);
    HANDLE handle = CreateFileW(native_name.c_str(), GENERIC_READ | GENERIC_WRITE,
                                0, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                                nullptr);
    if (handle == INVALID_HANDLE_VALUE) {
      *error = "open failed:" + std::to_string(GetLastError());
      return false;
    }

    SetupComm(handle, 4096, 4096);
    COMMTIMEOUTS timeouts{};
    timeouts.ReadIntervalTimeout = 50;
    timeouts.ReadTotalTimeoutConstant = 50;
    timeouts.ReadTotalTimeoutMultiplier = 10;
    timeouts.WriteTotalTimeoutConstant = 1000;
    timeouts.WriteTotalTimeoutMultiplier = 10;
    SetCommTimeouts(handle, &timeouts);

    DCB dcb{};
    dcb.DCBlength = sizeof(DCB);
    if (!GetCommState(handle, &dcb)) {
      *error = "GetCommState failed:" + std::to_string(GetLastError());
      CloseHandle(handle);
      return false;
    }
    dcb.BaudRate = baud_rate;
    dcb.ByteSize = static_cast<BYTE>(data_bits);
    dcb.StopBits = stop_bits == 2 ? TWOSTOPBITS : ONESTOPBIT;
    dcb.Parity = NOPARITY;
    if (parity == "odd") {
      dcb.Parity = ODDPARITY;
    } else if (parity == "even") {
      dcb.Parity = EVENPARITY;
    }
    dcb.fParity = dcb.Parity == NOPARITY ? FALSE : TRUE;
    dcb.fDtrControl = DTR_CONTROL_ENABLE;
    dcb.fRtsControl = RTS_CONTROL_ENABLE;
    if (!SetCommState(handle, &dcb)) {
      *error = "SetCommState failed:" + std::to_string(GetLastError());
      CloseHandle(handle);
      return false;
    }
    PurgeComm(handle, PURGE_RXCLEAR | PURGE_TXCLEAR);

    auto connection = std::make_unique<SerialConnection>(
        port, handle, [this](EncodableValue value) { Emit(std::move(value)); });
    connection->Start();
    std::lock_guard<std::mutex> lock(mutex_);
    connections_[port] = std::move(connection);
    return true;
  }

  bool Disconnect(const std::string& port) {
    std::unique_ptr<SerialConnection> connection;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      auto it = connections_.find(port);
      if (it == connections_.end()) {
        return true;
      }
      connection = std::move(it->second);
      connections_.erase(it);
    }
    connection->Stop(true);
    return true;
  }

  bool Write(const EncodableMap& args, std::string* error) {
    const std::string port = ValueString(args, "portName");
    auto data_it = args.find(EncodableValue("data"));
    if (data_it == args.end() ||
        !std::holds_alternative<std::vector<uint8_t>>(data_it->second)) {
      *error = "data is empty";
      return false;
    }
    const auto bytes = std::get<std::vector<uint8_t>>(data_it->second);
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = connections_.find(port);
    if (it == connections_.end()) {
      *error = "port is not connected";
      return false;
    }
    return it->second->Write(bytes);
  }

 private:
  void Emit(EncodableValue value) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (sink_) {
      sink_->Success(value);
    }
  }

  std::mutex mutex_;
  std::map<std::string, std::unique_ptr<SerialConnection>> connections_;
  std::unique_ptr<flutter::EventSink<EncodableValue>> sink_;
};

SerialChannelState& State() {
  static SerialChannelState state;
  return state;
}

}  // namespace

void RegisterWindowsSerialChannel(flutter::BinaryMessenger* messenger) {
  static std::unique_ptr<flutter::MethodChannel<EncodableValue>> method_channel;
  static std::unique_ptr<flutter::EventChannel<EncodableValue>> event_channel;

  method_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "solutionltcontrol/windows_serial",
      &flutter::StandardMethodCodec::GetInstance());
  event_channel = std::make_unique<flutter::EventChannel<EncodableValue>>(
      messenger, "solutionltcontrol/windows_serial_events",
      &flutter::StandardMethodCodec::GetInstance());

  event_channel->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<EncodableValue>>(
          [](const EncodableValue*,
             std::unique_ptr<flutter::EventSink<EncodableValue>>&& sink)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            State().SetSink(std::move(sink));
            return nullptr;
          },
          [](const EncodableValue*)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            State().ClearSink();
            return nullptr;
          }));

  method_channel->SetMethodCallHandler(
      [](const flutter::MethodCall<EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        const std::string& method = call.method_name();
        if (method == "listPorts") {
          flutter::EncodableList list;
          for (const auto& port : State().ListPorts()) {
            list.emplace_back(port);
          }
          result->Success(EncodableValue(list));
          return;
        }

        const auto* args = std::get_if<EncodableMap>(call.arguments());
        if (args == nullptr) {
          result->Error("bad_args", "Expected map arguments");
          return;
        }

        if (method == "connect") {
          std::string error;
          if (!State().Connect(*args, &error)) {
            result->Error("connect_failed", error);
            return;
          }
          result->Success(EncodableValue(true));
          return;
        }
        if (method == "disconnect") {
          State().Disconnect(ValueString(*args, "portName"));
          result->Success();
          return;
        }
        if (method == "write") {
          std::string error;
          if (!State().Write(*args, &error)) {
            result->Error("write_failed", error);
            return;
          }
          result->Success();
          return;
        }
        result->NotImplemented();
      });
}
