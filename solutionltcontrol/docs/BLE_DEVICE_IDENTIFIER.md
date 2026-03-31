# SolutionLT BLE 设备标识实现指南

## 概述

本文档描述了如何在硬件设备中嵌入 SolutionLT 专属标记，使 App 能够识别并只扫描你出厂的设备。

## 标识格式

在 BLE 广播数据的 **制造商特定数据 (Manufacturer Specific Data)** 中嵌入以下格式的数据：

| 字段 | 偏移 | 长度 | 值 | 说明 |
|------|------|------|-----|------|
| Company ID | 0 | 2 bytes | `0xFFFF` | 蓝牙 SIG 公司 ID（测试用）|
| Magic Bytes | 2 | 4 bytes | `0x53, 0x4C, 0x54, 0x43` | "SLTC" ASCII 码 |
| Device Type | 6 | 1 byte | `0x01` - `0xFF` | 设备类型标识 |
| Protocol Ver | 7 | 1 byte | `0x01` | 协议版本 |
| Custom Data | 8+ | 可选 | - | 自定义扩展数据 |

### Magic Bytes 详解

```
'S' = 0x53
'L' = 0x4C  
'T' = 0x54
'C' = 0x43
```

组合起来就是 "SLTC" (SolutionLT Control)，这是你的专属标记。

### 设备类型定义

| 值 | 类型 | 说明 |
|----|------|------|
| `0x01` | Generic | 通用设备 |
| `0x02` | Sensor | 传感器设备 |
| `0x03` | Controller | 控制器设备 |
| `0x04` | Gateway | 网关设备 |
| `0x05-0xFF` | 保留 | 可自定义扩展 |

---

## ESP32 实现示例

### Arduino/ESP-IDF 风格

```c
#include "BLEDevice.h"
#include "BLEUtils.h"
#include "BLEServer.h"
#include "BLEAdvertising.h"

// SolutionLT 设备标识
#define SOLUTIONLT_COMPANY_ID   0xFFFF  // 测试用公司 ID
#define SOLUTIONLT_MAGIC_S      0x53    // 'S'
#define SOLUTIONLT_MAGIC_L      0x4C    // 'L'
#define SOLUTIONLT_MAGIC_T      0x54    // 'T'
#define SOLUTIONLT_MAGIC_C      0x43    // 'C'
#define DEVICE_TYPE_CONTROLLER  0x03
#define PROTOCOL_VERSION        0x01

void setupBLEAdvertising() {
    BLEDevice::init("SLT-Controller-001");
    
    BLEServer *pServer = BLEDevice::createServer();
    BLEAdvertising *pAdvertising = BLEDevice::getAdvertising();
    
    // 构建制造商数据
    // 注意：BLE 广播中 Company ID 会被自动处理，这里只需要填充后续数据
    uint8_t manufacturerData[] = {
        SOLUTIONLT_MAGIC_S,     // Magic byte 1: 'S'
        SOLUTIONLT_MAGIC_L,     // Magic byte 2: 'L'
        SOLUTIONLT_MAGIC_T,     // Magic byte 3: 'T'
        SOLUTIONLT_MAGIC_C,     // Magic byte 4: 'C'
        DEVICE_TYPE_CONTROLLER, // Device type
        PROTOCOL_VERSION        // Protocol version
    };
    
    // 创建制造商数据字符串（包含 Company ID）
    std::string mfgData = "";
    mfgData += (char)(SOLUTIONLT_COMPANY_ID & 0xFF);        // Company ID 低字节
    mfgData += (char)((SOLUTIONLT_COMPANY_ID >> 8) & 0xFF); // Company ID 高字节
    for (int i = 0; i < sizeof(manufacturerData); i++) {
        mfgData += (char)manufacturerData[i];
    }
    
    BLEAdvertisementData advData;
    advData.setManufacturerData(mfgData);
    advData.setFlags(ESP_BLE_ADV_FLAG_GEN_DISC | ESP_BLE_ADV_FLAG_BREDR_NOT_SPT);
    
    pAdvertising->setAdvertisementData(advData);
    pAdvertising->setScanResponse(true);
    pAdvertising->start();
    
    Serial.println("BLE Advertising started with SolutionLT identifier");
}

void setup() {
    Serial.begin(115200);
    setupBLEAdvertising();
}

void loop() {
    delay(1000);
}
```

### 使用 ESP-IDF 原生 API

```c
#include "esp_gap_ble_api.h"
#include "esp_bt.h"
#include "esp_bt_main.h"

// 制造商数据（包含 Company ID + SLTC 标记）
static uint8_t adv_manufacturer_data[] = {
    0xFF, 0xFF,             // Company ID (Little Endian: 0xFFFF)
    'S', 'L', 'T', 'C',     // Magic bytes: "SLTC"
    0x03,                   // Device type: Controller
    0x01                    // Protocol version: 1
};

// 广播数据配置
static esp_ble_adv_data_t adv_data = {
    .set_scan_rsp = false,
    .include_name = true,
    .include_txpower = true,
    .min_interval = 0x0006,
    .max_interval = 0x0010,
    .appearance = 0x00,
    .manufacturer_len = sizeof(adv_manufacturer_data),
    .p_manufacturer_data = adv_manufacturer_data,
    .service_data_len = 0,
    .p_service_data = NULL,
    .service_uuid_len = 0,
    .p_service_uuid = NULL,
    .flag = (ESP_BLE_ADV_FLAG_GEN_DISC | ESP_BLE_ADV_FLAG_BREDR_NOT_SPT),
};

void app_main() {
    // 初始化蓝牙并配置广播...
    esp_ble_gap_config_adv_data(&adv_data);
}
```

---

## nRF52 (Nordic) 实现示例

### 使用 nRF Connect SDK / Zephyr

```c
#include <zephyr/bluetooth/bluetooth.h>
#include <zephyr/bluetooth/hci.h>

// SolutionLT 制造商数据
static const uint8_t solutionlt_mfg_data[] = {
    0xFF, 0xFF,             // Company ID
    'S', 'L', 'T', 'C',     // Magic bytes
    0x02,                   // Device type: Sensor
    0x01                    // Protocol version
};

// 广播数据
static const struct bt_data ad[] = {
    BT_DATA_BYTES(BT_DATA_FLAGS, (BT_LE_AD_GENERAL | BT_LE_AD_NO_BREDR)),
    BT_DATA(BT_DATA_MANUFACTURER_DATA, solutionlt_mfg_data, sizeof(solutionlt_mfg_data)),
};

// 扫描响应数据（设备名称）
static const struct bt_data sd[] = {
    BT_DATA(BT_DATA_NAME_COMPLETE, "SLT-Sensor-001", 14),
};

void main(void) {
    int err;
    
    err = bt_enable(NULL);
    if (err) {
        printk("Bluetooth init failed (err %d)\n", err);
        return;
    }
    
    err = bt_le_adv_start(BT_LE_ADV_CONN, ad, ARRAY_SIZE(ad), sd, ARRAY_SIZE(sd));
    if (err) {
        printk("Advertising failed to start (err %d)\n", err);
        return;
    }
    
    printk("SolutionLT BLE device advertising started\n");
}
```

---

## STM32 (带蓝牙) 实现示例

### 使用 STM32CubeMX + BLE Stack

```c
#include "ble.h"
#include "app_ble.h"

// SolutionLT 制造商数据
#define SOLUTIONLT_MFG_DATA_LEN  8

static uint8_t solutionlt_mfg_data[SOLUTIONLT_MFG_DATA_LEN] = {
    0xFF, 0xFF,             // Company ID (Little Endian)
    0x53, 0x4C, 0x54, 0x43, // "SLTC"
    0x04,                   // Device type: Gateway
    0x01                    // Protocol version
};

void APP_BLE_SetManufacturerData(void) {
    tBleStatus ret;
    
    ret = aci_gap_update_adv_data(
        SOLUTIONLT_MFG_DATA_LEN + 2,  // Length (包含 AD Type 和长度字节)
        (uint8_t[]){
            SOLUTIONLT_MFG_DATA_LEN + 1,  // AD Length
            AD_TYPE_MANUFACTURER_SPECIFIC_DATA,  // AD Type (0xFF)
            // Manufacturer data follows...
            0xFF, 0xFF,             // Company ID
            0x53, 0x4C, 0x54, 0x43, // "SLTC"
            0x04,                   // Device type
            0x01                    // Protocol version
        }
    );
    
    if (ret != BLE_STATUS_SUCCESS) {
        // Handle error
    }
}
```

---

## 验证设备标识

### 使用 nRF Connect App 验证

1. 安装 nRF Connect for Mobile (iOS/Android)
2. 扫描 BLE 设备
3. 找到你的设备，点击查看详情
4. 在 "Advertising Data" 中查看 "Manufacturer Specific Data"
5. 确认数据格式：`FF FF 53 4C 54 43 XX XX`

### 预期的广播数据格式

```
Manufacturer Specific Data:
  Company ID: 0xFFFF (65535)
  Data: 53 4C 54 43 03 01
        ^^ ^^ ^^ ^^ ^^ ^^
        S  L  T  C  Type Version
```

---

## 注意事项

### 1. 公司 ID 申请

- `0xFFFF` 仅用于开发测试
- 正式产品需要向蓝牙 SIG 申请公司 ID
- 申请地址: https://www.bluetooth.com/specifications/assigned-numbers/company-identifiers/
- 申请费用约 $7,500 USD（一次性费用）

### 2. 广播数据长度限制

- BLE 4.x: 广播数据最大 31 字节
- BLE 5.x (Extended Advertising): 最大 254 字节
- 建议保持制造商数据在 8-16 字节以内

### 3. 安全考虑

- 此标记仅用于设备发现过滤，不能作为安全认证
- 真正的设备验证应在连接后通过加密通道进行
- 可以在连接后通过读取特定 Characteristic 进行二次验证

### 4. 自定义扩展

如需在制造商数据中添加更多信息（如序列号、固件版本等），可以扩展格式：

```
| Company ID | Magic | Type | Ver | Serial Number | FW Version |
| 2 bytes    | 4 bytes | 1 byte | 1 byte | 4 bytes | 2 bytes |
```

---

## Flutter App 端配置

在 `scan_bluetooth_widget.dart` 中，过滤器默认配置为只扫描 SolutionLT 设备：

```dart
final BleDeviceFilter deviceFilter = const BleDeviceFilter(
  onlySolutionLTDevices: true,  // 默认启用
);
```

如需扫描所有设备（开发调试时）：

```dart
final BleDeviceFilter deviceFilter = const BleDeviceFilter(
  onlySolutionLTDevices: false,
);
```

如需限制特定设备类型：

```dart
final BleDeviceFilter deviceFilter = const BleDeviceFilter(
  onlySolutionLTDevices: true,
  allowedDeviceTypes: [
    SolutionLTDeviceIdentifier.deviceTypeController,
    SolutionLTDeviceIdentifier.deviceTypeSensor,
  ],
);
```
