import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:io';

// --- 核心修正：修改 import 语句 ---
// 1. 移除 'dart:ui' as img;
// 2. 将 'package:image/image.dart' 的别名设为 img
import 'package:image/image.dart' as img;

class WatermarkResult {
  Uint8List? imageBytes;
  String address = "";

  WatermarkResult({this.imageBytes, this.address = ""});
}

class WatermarkHelper {
  final ImagePicker _picker = ImagePicker();

  /// 拍照并添加水印（位置和时间）
  Future<WatermarkResult?> takePictureWithWatermark({
    BuildContext? context,
    bool showLoading = true,
  }) async {
    if (Platform.isWindows) {
      // 如果是 Windows 平台，调用桌面版的文件选择逻辑。
      return await _pickImageWithWatermarkForDesktop(
        context: context,
        showLoading: showLoading,
      );
    } else {
      // 否则，调用移动端的拍照逻辑。
      return await _takePictureWithWatermarkForMobile(
        context: context,
        showLoading: showLoading,
      );
    }
  }

  Future<WatermarkResult?> _pickImageWithWatermarkForDesktop({
    BuildContext? context,
    bool showLoading = true,
  }) async {
    try {
      // 1. 打开文件选择器让用户选择图片。
      if (showLoading && context != null && context.mounted) {
        _showMessage(context, '请选择一张照片...');
      }
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.gallery, // 从图库选择
        imageQuality: 85,
      );

      if (photo == null) {
        if (context != null && context.mounted) {
          _showMessage(context, '取消选择');
        }
        return null;
      }

      // 2. 显示处理中提示。
      if (showLoading && context != null && context.mounted) {
        _showLoadingDialog(context, '正在处理照片...');
      }

      // 3. 使用固定的模拟位置信息进行测试。
      const String address = "Windows 模拟测试地点";

      // 4. 读取照片数据。
      Uint8List imageBytes = await photo.readAsBytes();

      // 5. 添加水印。
      Uint8List? watermarkedImage = await _addWatermark(
        imageBytes,
        address: address,
      );

      // 6. 关闭加载对话框。
      if (showLoading && context != null && context.mounted) {
        Navigator.of(context).pop();
      }

      if (watermarkedImage == null) {
        if (context != null && context.mounted) {
          _showMessage(context, '添加水印失败');
        }
        return null;
      }

      // 7. 显示成功提示。
      if (context != null && context.mounted) {
        _showMessage(context, '处理成功');
      }

      return WatermarkResult(imageBytes: watermarkedImage, address: address);
    } catch (e) {
      print('[WatermarkHelper] Desktop Error: $e');
      if (context != null && context.mounted) {
        // 确保关闭可能存在的加载对话框
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
        _showMessage(context, '处理失败: $e');
      }
      return null;
    }
  }

  /// **移动端专用**: 拍照并添加水印。
  Future<WatermarkResult?> _takePictureWithWatermarkForMobile({
    BuildContext? context,
    bool showLoading = true,
  }) async {
    try {
      // 1. 请求相机权限
      bool hasPermission = await _requestCameraPermission(context);
      if (!hasPermission) {
        if (context != null && context.mounted) {
          _showMessage(context, '相机权限被拒绝，无法拍照');
        }
        return null;
      }

      // 2. 打开相机拍照
      if (showLoading && context != null && context.mounted) {
        _showMessage(context, '正在打开相机...');
      }
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );

      if (photo == null) {
        if (context != null && context.mounted) {
          _showMessage(context, '取消拍照');
        }
        return null;
      }

      // 3. 显示处理中提示
      if (showLoading && context != null && context.mounted) {
        _showLoadingDialog(context, '正在处理照片...');
      }

      // 4. 获取真实位置信息
      String address = await _getLocationAddress(context);

      // 5. 读取照片数据
      Uint8List imageBytes = await photo.readAsBytes();

      // 6. 添加水印
      Uint8List? watermarkedImage = await _addWatermark(
        imageBytes,
        address: address,
      );

      // 7. 关闭加载对话框
      if (showLoading && context != null && context.mounted) {
        Navigator.of(context).pop();
      }

      if (watermarkedImage == null) {
        if (context != null && context.mounted) {
          _showMessage(context, '添加水印失败');
        }
        return null;
      }

      // 8. 显示成功提示
      if (context != null && context.mounted) {
        _showMessage(context, '拍照成功');
      }

      return WatermarkResult(imageBytes: watermarkedImage, address: address);
    } catch (e) {
      print('[WatermarkHelper] Mobile Error: $e');
      if (context != null && context.mounted) {
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
        _showMessage(context, '拍照失败: $e');
      }
      return null;
    }
  }

  /// 核心私有方法：添加水印到图片。
  Future<Uint8List?> _addWatermark(
    Uint8List imageBytes, {
    required String address,
  }) async {
    try {
      // 解码图片
      img.Image? image = img.decodeImage(imageBytes);
      if (image == null) {
        print('[WatermarkHelper] Failed to decode image');
        return null;
      }

      // 获取当前时间
      DateTime now = DateTime.now();
      String timeStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}:'
          '${now.second.toString().padLeft(2, '0')}';

      // 设置水印文字
      String watermarkText1 = '时间: $timeStr';
      String watermarkText2 = '地点: $address';

      // --- 使用 image 包绘制水印 ---
      // 计算字体大小和位置
      int padding = (image.width * 0.02).toInt().clamp(10, 50);
      int fontSize = (image.width * 0.03).toInt().clamp(20, 48);

      // 为了简单起见，我们使用预设的字体大小。
      // 注意：image 包的字体渲染能力有限，这里使用 arial_48 字体。
      // 如果需要更复杂的字体，需要加载自定义的 .zip 字体文件。
      final font = img.arial48;

      // 绘制半透明背景
      img.fillRect(
        image,
        x1: 0,
        y1: image.height - (font.lineHeight * 2) - (padding * 2),
        x2: image.width,
        y2: image.height,
        color: img.ColorRgba8(0, 0, 0, 128), // 黑色，50%透明度
      );

      // 绘制文字
      img.drawString(
        image,
        watermarkText1,
        font: font,
        x: padding,
        y: image.height - (font.lineHeight * 2) - padding,
        color: img.ColorRgb8(255, 255, 255),
      );

      img.drawString(
        image,
        watermarkText2,
        font: font,
        x: padding,
        y: image.height - font.lineHeight - padding,
        color: img.ColorRgb8(255, 255, 255),
      );

      // 编码为JPEG
      List<int> jpg = img.encodeJpg(image, quality: 85);
      return Uint8List.fromList(jpg);
    } catch (e) {
      print('[WatermarkHelper] Add watermark error: $e');
      return null;
    }
  }

  /// 请求相机权限
  Future<bool> _requestCameraPermission(BuildContext? context) async {
    try {
      // 检查相机权限
      PermissionStatus cameraStatus = await Permission.camera.status;

      if (cameraStatus.isGranted) {
        return true;
      }

      if (cameraStatus.isDenied) {
        // 请求权限
        cameraStatus = await Permission.camera.request();
      }

      if (cameraStatus.isPermanentlyDenied) {
        // 权限被永久拒绝，引导用户去设置
        if (context != null && context.mounted) {
          final result = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('需要相机权限'),
              content: const Text('请在系统设置中开启相机权限，以便使用拍照功能'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop(true);
                    openAppSettings();
                  },
                  child: const Text('去设置'),
                ),
              ],
            ),
          );
          return result ?? false;
        }
        return false;
      }

      return cameraStatus.isGranted;
    } catch (e) {
      print('[WatermarkHelper] Permission error: $e');
      return false;
    }
  }

  /// 获取位置地址
  Future<String> _getLocationAddress(BuildContext? context) async {
    try {
      // 检查位置权限
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        print('[WatermarkHelper] Location services are disabled');
        return '位置服务未开启';
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          print('[WatermarkHelper] Location permissions are denied');
          return '无位置权限';
        }
      }

      if (permission == LocationPermission.deniedForever) {
        print('[WatermarkHelper] Location permissions are permanently denied');
        return '位置权限被拒绝';
      }

      // 获取当前位置（超时5秒）
      Position position =
          await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
          ).timeout(
            const Duration(seconds: 5),
            onTimeout: () {
              throw Exception('获取位置超时');
            },
          );

      // 反向地理编码获取地址
      List<Placemark> placemarks =
          await placemarkFromCoordinates(
            position.latitude,
            position.longitude,
            //localeIdentifier: 'zh_CN',
          ).timeout(
            const Duration(seconds: 5),
            onTimeout: () {
              // 超时返回坐标
              return [];
            },
          );

      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        String address = '';

        // 组合地址
        if (place.administrativeArea != null &&
            place.administrativeArea!.isNotEmpty) {
          address += place.administrativeArea!;
        }
        if (place.locality != null && place.locality!.isNotEmpty) {
          address += place.locality!;
        }
        if (place.subLocality != null && place.subLocality!.isNotEmpty) {
          address += place.subLocality!;
        }
        if (place.street != null && place.street!.isNotEmpty) {
          address += place.street!;
        }

        if (address.isEmpty) {
          address =
              '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';
        }

        return address;
      } else {
        // 如果没有地址信息，返回坐标
        return '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';
      }
    } catch (e) {
      print('[WatermarkHelper] Get location error: $e');
      return '无法获取位置';
    }
  }

  /// 显示加载对话框
  void _showLoadingDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => WillPopScope(
        onWillPop: () async => false,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(message),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 显示提示消息
  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }
}

// 使用示例
class WatermarkCameraExample extends StatefulWidget {
  const WatermarkCameraExample({super.key});

  @override
  State<WatermarkCameraExample> createState() => _WatermarkCameraExampleState();
}

class _WatermarkCameraExampleState extends State<WatermarkCameraExample> {
  final WatermarkHelper _watermarkHelper = WatermarkHelper();
  WatermarkResult? _result;

  Future<void> _takePicture() async {
    final result = await _watermarkHelper.takePictureWithWatermark(
      context: context,
      showLoading: true,
    );

    if (result != null && mounted) {
      setState(() {
        _result = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('拍照水印示例')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_result?.imageBytes != null) ...[
                Container(
                  constraints: const BoxConstraints(maxHeight: 400),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _result!.imageBytes!,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Colors.blue,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            '照片信息',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const Divider(),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.location_on,
                            size: 18,
                            color: Colors.red,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '地点: ${_result!.address}',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.photo,
                            size: 18,
                            color: Colors.green,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '大小: ${(_result!.imageBytes!.length / 1024).toStringAsFixed(2)} KB',
                            style: const TextStyle(fontSize: 14),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ] else
                const Column(
                  children: [
                    Icon(Icons.camera_alt, size: 80, color: Colors.grey),
                    SizedBox(height: 16),
                    Text(
                      '点击下方按钮拍照',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  ],
                ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _takePicture,
                icon: const Icon(Icons.camera_alt, size: 28),
                label: const Text('拍照并添加水印', style: TextStyle(fontSize: 18)),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
