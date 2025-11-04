import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';

import '../../core/utils/log.dart';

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
      return await _pickImageWithWatermarkForDesktop(
        context: context,
        showLoading: showLoading,
      );
    } else {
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
    BuildContext? loadingDialogContext;

    try {
      // 1. 打开文件选择器让用户选择图片
      if (showLoading && context != null && context.mounted) {
        context.read<DownloadLanguageProvider>().translate(
              'watermark.desktop.pick_photo_hint',
            );
      }

      final XFile? photo = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (photo == null) {
        if (context != null && context.mounted) {
          _showMessage(
            context,
            context.read<DownloadLanguageProvider>().translate(
                  'watermark.desktop.cancelled',
                ),
          );
        }
        return null;
      }

      // 2. 显示处理中提示
      if (showLoading && context != null && context.mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            loadingDialogContext = dialogContext;
            return WillPopScope(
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
                        Text(
                          dialogContext
                              .read<DownloadLanguageProvider>()
                              .translate('watermark.processing'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      }

      // 3. 使用固定的模拟位置信息进行测试
      String address = context != null && context.mounted
          ? context.read<DownloadLanguageProvider>().translate(
                'watermark.desktop.simulated_address',
              )
          : "Windows 模拟测试地点";

      // 4. 读取照片数据
      Uint8List imageBytes = await photo.readAsBytes();

      // 5. 添加水印
      Uint8List? watermarkedImage = await _addWatermark(
        imageBytes,
        address: address,
      );

      // 6. 关闭加载对话框
      if (loadingDialogContext != null && context != null && context.mounted) {
        Navigator.of(loadingDialogContext!).pop();
        loadingDialogContext = null;
      }

      if (watermarkedImage == null) {
        if (context != null && context.mounted) {
          _showMessage(
            context,
            context.read<DownloadLanguageProvider>().translate(
                  'watermark.add_watermark_failed',
                ),
          );
        }
        return null;
      }

      // 7. 显示成功提示
      if (context != null && context.mounted) {
        _showMessage(
          context,
          context.read<DownloadLanguageProvider>().translate(
                'watermark.process_success',
              ),
        );
      }

      return WatermarkResult(imageBytes: watermarkedImage, address: address);
    } catch (e) {
      debugPrint('[WatermarkHelper] Desktop Error: $e');

      // 确保关闭加载对话框
      if (loadingDialogContext != null && context != null && context.mounted) {
        try {
          Navigator.of(loadingDialogContext!).pop();
        } catch (_) {}
      }

      if (context != null && context.mounted) {
        _showMessage(
          context,
          '${context.read<DownloadLanguageProvider>().translate('watermark.process_failed_prefix')}: $e',
        );
      }
      return null;
    }
  }

  /// **移动端专用**: 拍照并添加水印
  Future<WatermarkResult?> _takePictureWithWatermarkForMobile({
    BuildContext? context,
    bool showLoading = true,
  }) async {
    BuildContext? loadingDialogContext;

    try {
      // 1. 请求相机权限
      bool hasPermission = await _requestCameraPermission(context);
      if (!hasPermission) {
        if (context != null && context.mounted) {
          _showMessage(
            context,
            context.read<DownloadLanguageProvider>().translate(
                  'watermark.camera.permission_denied_message',
                ),
          );
        }
        return null;
      }

      // 2. 打开相机拍照
      if (showLoading && context != null && context.mounted) {
        _showMessage(
          context,
          context.read<DownloadLanguageProvider>().translate(
                'watermark.camera.opening',
              ),
        );
      }

      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );

      if (photo == null) {
        if (context != null && context.mounted) {
          _showMessage(
            context,
            context.read<DownloadLanguageProvider>().translate(
                  'watermark.camera.cancelled',
                ),
          );
        }
        return null;
      }

      // 3. 显示处理中提示
      if (showLoading && context != null && context.mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            loadingDialogContext = dialogContext;
            return WillPopScope(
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
                        Text(
                          dialogContext
                              .read<DownloadLanguageProvider>()
                              .translate('watermark.processing'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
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
      if (loadingDialogContext != null && context != null && context.mounted) {
        Navigator.of(loadingDialogContext!).pop();
        loadingDialogContext = null;
      }

      if (watermarkedImage == null) {
        if (context != null && context.mounted) {
          _showMessage(
            context,
            context.read<DownloadLanguageProvider>().translate(
                  'watermark.add_watermark_failed',
                ),
          );
        }
        return null;
      }

      // 8. 显示成功提示
      if (context != null && context.mounted) {
        _showMessage(
          context,
          context.read<DownloadLanguageProvider>().translate(
                'watermark.take_photo_success',
              ),
        );
      }

      return WatermarkResult(imageBytes: watermarkedImage, address: address);
    } catch (e) {
      debugPrint('[WatermarkHelper] Mobile Error: $e');

      // 确保关闭加载对话框
      if (loadingDialogContext != null && context != null && context.mounted) {
        try {
          Navigator.of(loadingDialogContext!).pop();
        } catch (_) {}
      }

      if (context != null && context.mounted) {
        _showMessage(
          context,
          '${context.read<DownloadLanguageProvider>().translate('watermark.take_photo_failed_prefix')}: $e',
        );
      }
      return null;
    }
  }

  /// 核心私有方法：添加水印到图片
  Future<Uint8List?> _addWatermark(
    Uint8List imageBytes, {
    required String address,
  }) async {
    try {
      // 解码图片
      img.Image? image = img.decodeImage(imageBytes);
      if (image == null) {
        debugPrint('[WatermarkHelper] Failed to decode image');
        return null;
      }

      // 获取当前时间
      DateTime now = DateTime.now();
      String timeStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}:'
          '${now.second.toString().padLeft(2, '0')}';

      // 使用 arial_24 字体
      final font = img.arial24;

      // 计算尺寸
      int padding = (image.width * 0.025).toInt().clamp(12, 60);
      int iconSize = (image.width * 0.04).toInt().clamp(20, 40);
      int lineSpacing = (font.lineHeight * 0.3).toInt();

      // 计算背景高度（包含图标和两行文字）
      int bgHeight =
          iconSize + (font.lineHeight * 2) + (lineSpacing * 3) + (padding * 2);

      // ✅ 绘制渐变背景（从半透明黑色到透明）
      for (int y = image.height - bgHeight; y < image.height; y++) {
        double alpha = ((y - (image.height - bgHeight)) / bgHeight.toDouble());
        int alphaValue = (180 * (1 - alpha * 0.3)).toInt().clamp(100, 180);

        for (int x = 0; x < image.width; x++) {
          img.drawPixel(image, x, y, img.ColorRgba8(0, 0, 0, alphaValue));
        }
      }

      // ✅ 绘制时钟图标（简化版）
      int iconX = padding;
      int iconY = image.height - bgHeight + padding;

      // 绘制时钟圆圈
      img.drawCircle(
        image,
        x: iconX + iconSize ~/ 2,
        y: iconY + iconSize ~/ 2,
        radius: iconSize ~/ 2,
        color: img.ColorRgb8(255, 200, 0), // 金黄色
      );

      // 绘制时钟指针（简化的十字）
      img.drawLine(
        image,
        x1: iconX + iconSize ~/ 2,
        y1: iconY + 4,
        x2: iconX + iconSize ~/ 2,
        y2: iconY + iconSize ~/ 2,
        color: img.ColorRgb8(255, 255, 255),
      );
      img.drawLine(
        image,
        x1: iconX + iconSize ~/ 2,
        y1: iconY + iconSize ~/ 2,
        x2: iconX + iconSize - 4,
        y2: iconY + iconSize ~/ 2,
        color: img.ColorRgb8(255, 255, 255),
      );

      // ✅ 绘制时间文字（金黄色）
      int textY1 = iconY + 2;
      img.drawString(
        image,
        '⏰ $timeStr',
        font: font,
        x: iconX + iconSize + padding,
        y: textY1,
        color: img.ColorRgb8(255, 220, 100), // 金黄色
      );

      // ✅ 绘制位置图标（简化版标记）
      int locIconY = textY1 + font.lineHeight + lineSpacing;

      // 绘制位置标记（简化的三角形）
      img.fillCircle(
        image,
        x: iconX + iconSize ~/ 2,
        y: locIconY + iconSize ~/ 3,
        radius: iconSize ~/ 4,
        color: img.ColorRgb8(255, 100, 100), // 红色
      );

      // 绘制位置标记底部
      for (int dy = 0; dy < iconSize ~/ 2; dy++) {
        int width = (iconSize ~/ 4) - (dy * iconSize ~/ 8 ~/ (iconSize ~/ 2));
        if (width < 1) width = 1;

        img.drawLine(
          image,
          x1: iconX + iconSize ~/ 2 - width,
          y1: locIconY + iconSize ~/ 3 + dy,
          x2: iconX + iconSize ~/ 2 + width,
          y2: locIconY + iconSize ~/ 3 + dy,
          color: img.ColorRgb8(255, 100, 100),
        );
      }

      // ✅ 绘制地址文字（浅蓝色）
      int textY2 = locIconY;
      img.drawString(
        image,
        '📍 $address',
        font: font,
        x: iconX + iconSize + padding,
        y: textY2,
        color: img.ColorRgb8(100, 200, 255), // 浅蓝色
      );

      // 编码为JPEG
      List<int> jpg = img.encodeJpg(image, quality: 85);
      return Uint8List.fromList(jpg);
    } catch (e) {
      debugPrint('[WatermarkHelper] Add watermark error: $e');
      return null;
    }
  }

  /// 仅获取位置信息（不拍照）
  Future<String> getLocationOnly() async {
    return await _getLocationAddress(null);
  }

  /// 给已有图片添加水印
  Future<Uint8List?> addWatermarkToExistingImage(
    Uint8List imageBytes, {
    required String address,
  }) async {
    return await _addWatermark(imageBytes, address: address);
  }

  /// 请求相机权限
  Future<bool> _requestCameraPermission(BuildContext? context) async {
    try {
      PermissionStatus cameraStatus = await Permission.camera.status;

      if (cameraStatus.isGranted) {
        return true;
      }

      if (cameraStatus.isDenied) {
        cameraStatus = await Permission.camera.request();
      }

      if (cameraStatus.isPermanentlyDenied) {
        if (context != null && context.mounted) {
          final result = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(
                dialogContext.read<DownloadLanguageProvider>().translate(
                      'watermark.camera.permission_title',
                    ),
              ),
              content: Text(
                dialogContext.read<DownloadLanguageProvider>().translate(
                      'watermark.camera.permission_content',
                    ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(
                    dialogContext.read<DownloadLanguageProvider>().translate(
                          'cancel',
                        ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(true);
                    openAppSettings();
                  },
                  child: Text(
                    dialogContext.read<DownloadLanguageProvider>().translate(
                          'watermark.camera.go_to_settings',
                        ),
                  ),
                ),
              ],
            ),
          );
          return result ?? false;
        }
        return false;
      }

      return cameraStatus.isGranted;
    } catch (e, st) {
      Log.e(
        '[WatermarkHelper] Permission error:',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  /// 获取位置地址
  Future<String> _getLocationAddress(BuildContext? context) async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('[WatermarkHelper] Location services are disabled');
        return '位置服务未开启';
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint('[WatermarkHelper] Location permissions are denied');
          return '无位置权限';
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint(
          '[WatermarkHelper] Location permissions are permanently denied',
        );
        return '位置权限被拒绝';
      }

      // 获取当前位置（超时5秒）
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          throw Exception('获取位置超时');
        },
      );

      // 反向地理编码获取地址
      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      ).timeout(const Duration(seconds: 5), onTimeout: () => []);

      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        String address = '';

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
        return '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';
      }
    } catch (e) {
      debugPrint('[WatermarkHelper] Get location error: $e');
      return '无法获取位置';
    }
  }

  /// 显示提示消息
  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }
}
