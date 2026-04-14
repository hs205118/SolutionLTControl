import 'dart:typed_data';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/help/permission_purpose_dialog.dart';

import '../../core/utils/log.dart';

// 自定义异常：不支持的图片格式
class UnsupportedImageFormatException implements Exception {
  final String format;
  UnsupportedImageFormatException(this.format);

  @override
  String toString() => 'UnsupportedImageFormatException: $format';
}

class WatermarkResult {
  Uint8List? imageBytes;
  String address = "";

  WatermarkResult({this.imageBytes, this.address = ""});
}

// 添加结果类
class LocationResult {
  final bool success;
  final String data; // 成功时为地址，失败时为错误原因

  LocationResult({required this.success, required this.data});

  factory LocationResult.success(String address) =>
      LocationResult(success: true, data: address);

  factory LocationResult.failure(String error) =>
      LocationResult(success: false, data: error);
}

/// 顶层函数：在后台 isolate 中执行水印处理（compute 要求必须是顶层函数）
Uint8List? _processWatermarkInIsolate(Map<String, dynamic> params) {
  final Uint8List imageBytes = params['imageBytes'] as Uint8List;
  final String address = params['address'] as String;

  // 解码图片
  img.Image? image = img.decodeImage(imageBytes);
  if (image == null) {
    return null;
  }

  // 获取当前时间
  DateTime now = DateTime.now();
  String timeStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')} '
      '${now.hour.toString().padLeft(2, '0')}:'
      '${now.minute.toString().padLeft(2, '0')}:'
      '${now.second.toString().padLeft(2, '0')}';

  // 根据图片宽度自适应选择字体大小
  img.BitmapFont font;
  int baseLineHeight;

  if (image.width >= 3000) {
    font = img.arial48;
    baseLineHeight = 48;
  } else if (image.width >= 2000) {
    font = img.arial48;
    baseLineHeight = 48;
  } else if (image.width >= 1200) {
    font = img.arial24;
    baseLineHeight = 24;
  } else {
    font = img.arial14;
    baseLineHeight = 14;
  }

  // 根据图片尺寸计算各项参数
  int padding = (image.width * 0.03).toInt().clamp(20, 80);
  int iconSize = (baseLineHeight * 1.5).toInt();
  int lineSpacing = (baseLineHeight * 0.4).toInt();

  // 计算背景高度
  int bgHeight =
      iconSize + (baseLineHeight * 2) + (lineSpacing * 3) + (padding * 2);

  // 绘制渐变背景
  for (int y = image.height - bgHeight; y < image.height; y++) {
    double alpha = ((y - (image.height - bgHeight)) / bgHeight.toDouble());
    int alphaValue = (200 * (1 - alpha * 0.2)).toInt().clamp(120, 200);

    for (int x = 0; x < image.width; x++) {
      img.drawPixel(image, x, y, img.ColorRgba8(0, 0, 0, alphaValue));
    }
  }

  // 绘制时钟图标
  int iconX = padding;
  int iconY = image.height - bgHeight + padding;

  for (int r = iconSize ~/ 2 - 2; r <= iconSize ~/ 2; r++) {
    img.drawCircle(
      image,
      x: iconX + iconSize ~/ 2,
      y: iconY + iconSize ~/ 2,
      radius: r,
      color: img.ColorRgb8(255, 200, 0),
    );
  }

  int pointerThickness = (iconSize / 15).toInt().clamp(1, 3);

  for (int dy = -pointerThickness; dy <= pointerThickness; dy++) {
    img.drawLine(
      image,
      x1: iconX + iconSize ~/ 2 + dy,
      y1: iconY + iconSize ~/ 3,
      x2: iconX + iconSize ~/ 2 + dy,
      y2: iconY + iconSize ~/ 2,
      color: img.ColorRgb8(255, 255, 255),
    );
  }

  for (int dx = -pointerThickness; dx <= pointerThickness; dx++) {
    img.drawLine(
      image,
      x1: iconX + iconSize ~/ 2,
      y1: iconY + iconSize ~/ 2 + dx,
      x2: iconX + iconSize - iconSize ~/ 4,
      y2: iconY + iconSize ~/ 2 + dx,
      color: img.ColorRgb8(255, 255, 255),
    );
  }

  // 绘制时间文字
  int textY1 = iconY;
  String timeText = '⏰ $timeStr';

  for (int dx = 0; dx <= 1; dx++) {
    for (int dy = 0; dy <= 1; dy++) {
      img.drawString(
        image,
        timeText,
        font: font,
        x: iconX + iconSize + padding + dx,
        y: textY1 + dy,
        color: img.ColorRgb8(255, 220, 100),
      );
    }
  }

  // 绘制位置图标
  int locIconY = textY1 + baseLineHeight + lineSpacing;

  int markerRadius = (iconSize * 0.35).toInt();
  img.fillCircle(
    image,
    x: iconX + iconSize ~/ 2,
    y: locIconY + iconSize ~/ 3,
    radius: markerRadius,
    color: img.ColorRgb8(255, 100, 100),
  );

  for (int dy = 0; dy < iconSize ~/ 2; dy++) {
    int width = markerRadius - (dy * markerRadius ~/ (iconSize ~/ 2));
    if (width < 1) width = 1;

    for (int t = 0; t < 2; t++) {
      img.drawLine(
        image,
        x1: iconX + iconSize ~/ 2 - width,
        y1: locIconY + iconSize ~/ 3 + dy + t,
        x2: iconX + iconSize ~/ 2 + width,
        y2: locIconY + iconSize ~/ 3 + dy + t,
        color: img.ColorRgb8(255, 100, 100),
      );
    }
  }

  // 绘制地址文字
  int textY2 = locIconY;
  String addressText = '📍 $address';

  for (int dx = 0; dx <= 1; dx++) {
    for (int dy = 0; dy <= 1; dy++) {
      img.drawString(
        image,
        addressText,
        font: font,
        x: iconX + iconSize + padding + dx,
        y: textY2 + dy,
        color: img.ColorRgb8(100, 200, 255),
      );
    }
  }

  // 编码为JPEG
  List<int> jpg = img.encodeJpg(image, quality: 85);
  return Uint8List.fromList(jpg);
}

class WatermarkHelper {
  final ImagePicker _picker = ImagePicker();

  /// 拍照并添加水印（位置和时间）
  Future<WatermarkResult?> takePictureWithWatermark(
    BuildContext context, {
    bool showLoading = true,
    String? currentAddress,
  }) async {
    // 增加对 macOS 和 Linux 的支持（桌面端通常不支持直接调用相机，使用文件选择器）
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      return await _pickImageWithWatermarkForDesktop(
        context: context,
        showLoading: showLoading,
        currentAddress: currentAddress,
      );
    } else {
      return await _takePictureWithWatermarkForMobile(
        context,
        showLoading: showLoading,
        currentAddress: currentAddress,
      );
    }
  }

  Future<WatermarkResult?> _pickImageWithWatermarkForDesktop({
    BuildContext? context,
    bool showLoading = true,
    String? currentAddress,
  }) async {
    BuildContext? loadingDialogContext;
    final lang = context?.read<DownloadLanguageProvider>();
    try {
      // 1. 打开文件选择器让用户选择图片
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (photo == null) {
        if (context != null && context.mounted) {
          _showMessage(
            context,
            lang!.translate(
              'watermark.desktop.cancelled',
            ),
          );
        }
        return null;
      }

      // 2. 显示处理中提示（只在选择了照片后才显示）
      if (showLoading && context != null && context.mounted) {
        // 不使用 await，让对话框异步显示
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            loadingDialogContext = dialogContext;
            return PopScope(
              canPop: false,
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
                          lang!.translate('watermark.processing'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ).then((_) {
          // 对话框被关闭时清理引用
          loadingDialogContext = null;
        });

        // 等待一小段时间确保对话框已经显示
        await Future.delayed(const Duration(milliseconds: 100));
      }

      // 3. 使用固定的模拟位置信息进行测试
      String address = "";
      if (currentAddress != null && currentAddress.isNotEmpty) {
        address = currentAddress;
      } else {
        address = context != null && context.mounted
            ? context.read<DownloadLanguageProvider>().translate(
                  'watermark.desktop.simulated_address',
                )
            : "Windows 模拟测试地点";
      }

      // 4. 读取照片数据
      Uint8List imageBytes = await photo.readAsBytes();

      // 5. 添加水印
      Uint8List? watermarkedImage = await _addWatermark(
        imageBytes,
        address: address,
      );

      if (watermarkedImage == null) {
        if (context != null && context.mounted) {
          _showMessage(
            context,
            context.read<DownloadLanguageProvider>().translate(
                      'watermark.add_watermark_failed',
                    ) +
                '\n可能原因：图片格式不支持或文件已损坏',
          );
        }
        return null;
      }

      // 6. 显示成功提示
      if (context != null && context.mounted) {
        _showMessage(
          context,
          context.read<DownloadLanguageProvider>().translate(
                'watermark.process_success',
              ),
        );
      }

      return WatermarkResult(imageBytes: watermarkedImage, address: address);
    } on UnsupportedImageFormatException catch (e) {
      debugPrint('[WatermarkHelper] Unsupported format: ${e.format}');

      if (context != null && context.mounted) {
        _showMessage(
          context,
          '不支持的图片格式：${e.format}\n\n'
          '请选择以下格式的图片：\n'
          '• JPEG (.jpg, .jpeg)\n'
          '• PNG (.png)\n'
          '• GIF (.gif)\n'
          '• BMP (.bmp)\n'
          '• WebP (.webp)\n\n'
          '提示：如果您的图片是 ${e.format} 格式，\n'
          '请使用系统自带的图片编辑器将其\n'
          '转换为 JPEG 或 PNG 格式后再试。',
        );
      }
      return null;
    } catch (e) {
      debugPrint('[WatermarkHelper] Desktop Error: $e');

      if (context != null && context.mounted) {
        _showMessage(
          context,
          '${context.read<DownloadLanguageProvider>().translate('watermark.process_failed_prefix')}: $e',
        );
      }
      return null;
    } finally {
      // 确保关闭加载对话框
      if (loadingDialogContext != null && context != null) {
        try {
          // 等待一小段时间确保对话框已经完全显示
          await Future.delayed(const Duration(milliseconds: 50));

          if (context.mounted) {
            Navigator.of(loadingDialogContext!).pop();
          }
        } catch (e) {
          debugPrint('[WatermarkHelper] Error closing dialog: $e');
          // 如果第一次失败，再尝试一次
          try {
            await Future.delayed(const Duration(milliseconds: 100));
            if (context.mounted) {
              Navigator.of(loadingDialogContext!).pop();
            }
          } catch (e2) {
            debugPrint('[WatermarkHelper] Error closing dialog (retry): $e2');
          }
        }
        loadingDialogContext = null;
      }
    }
  }

  /// **移动端专用**: 拍照并添加水印
  Future<WatermarkResult?> _takePictureWithWatermarkForMobile(
    BuildContext context, {
    bool showLoading = true,
    String? currentAddress,
  }) async {
    final lang = context.read<DownloadLanguageProvider>();
    BuildContext? loadingDialogContext;

    debugPrint('[WatermarkHelper] _takePictureWithWatermarkForMobile started');

    try {
      // 1. 请求相机权限
      debugPrint('[WatermarkHelper] Requesting camera permission...');
      bool hasPermission = await _requestCameraPermission(context);
      if (!hasPermission) {
        if (context.mounted) {
          _showMessage(
            context,
            lang.translate(
              'watermark.camera.permission_denied_message',
            ),
          );
        }
        return null;
      }

      // 2. 检查相机是否可用，不可用则回退到相册
      bool cameraSupported = true;
      try {
        cameraSupported = _picker.supportsImageSource(ImageSource.camera);
        debugPrint('[WatermarkHelper] Camera supported: $cameraSupported');
      } catch (e) {
        debugPrint(
            '[WatermarkHelper] supportsImageSource check failed: $e, assuming camera is available');
      }

      XFile? photo;

      if (cameraSupported) {
        // 相机可用，正常拍照
        if (showLoading && context.mounted) {
          _showMessage(
            context,
            lang.translate('watermark.camera.opening'),
          );
        }

        debugPrint('[WatermarkHelper] Opening camera...');
        try {
          photo = await _picker.pickImage(
            source: ImageSource.camera,
            imageQuality: 85,
          );
        } catch (e, stackTrace) {
          debugPrint('[WatermarkHelper] Camera error: $e');
          debugPrint('[WatermarkHelper] Stack trace: $stackTrace');

          // 相机打开失败，询问用户是否从相册选择
          if (context.mounted) {
            final useGallery = await _showCameraFallbackDialog(context, lang);
            if (useGallery) {
              try {
                photo = await _picker.pickImage(
                  source: ImageSource.gallery,
                  imageQuality: 85,
                );
              } catch (e2) {
                debugPrint('[WatermarkHelper] Gallery fallback error: $e2');
              }
            }
          }
        }
        debugPrint('[WatermarkHelper] Opening camera end...');
      } else {
        // 相机不可用（如模拟器），自动使用相册
        debugPrint(
            '[WatermarkHelper] Camera not supported, falling back to gallery');
        if (context.mounted) {
          _showMessage(
            context,
            lang.translate('watermark.camera.not_available_using_gallery'),
          );
        }

        try {
          photo = await _picker.pickImage(
            source: ImageSource.gallery,
            imageQuality: 85,
          );
        } catch (e, stackTrace) {
          debugPrint('[WatermarkHelper] Gallery error: $e');
          debugPrint('[WatermarkHelper] Stack trace: $stackTrace');
        }
      }

      if (photo == null) {
        debugPrint('[WatermarkHelper] Photo selection cancelled');
        if (context.mounted) {
          _showMessage(
            context,
            lang.translate('watermark.camera.cancelled'),
          );
        }
        return null;
      }

      // 3. 显示处理中提示
      if (showLoading && context.mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            loadingDialogContext = dialogContext;
            return PopScope(
              canPop: false,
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
                          lang.translate('watermark.processing'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );

        // 等待一小段时间确保对话框已经显示并且 loadingDialogContext 已赋值
        await Future.delayed(const Duration(milliseconds: 100));
      }

      // 4. 获取真实位置信息
      debugPrint('[WatermarkHelper] Getting location address...');
      String address;
      if (currentAddress != null && currentAddress.isNotEmpty) {
        address = currentAddress;
        debugPrint('[WatermarkHelper] Using provided address: $address');
      } else {
        LocationResult locationResult;
        if (!context.mounted) {
          return null;
        }
        locationResult = await _getLocationAddress(context);
        debugPrint(
            '[WatermarkHelper] Location result: ${locationResult.success}, ${locationResult.data}');
        address = locationResult.data;
      }

      // 5. 读取照片数据
      debugPrint('[WatermarkHelper] Reading image bytes...');
      Uint8List imageBytes = await photo.readAsBytes();
      debugPrint('[WatermarkHelper] Image bytes read: ${imageBytes.length}');

      // 6. 添加水印
      debugPrint('[WatermarkHelper] Adding watermark...');
      Uint8List? watermarkedImage = await _addWatermark(
        imageBytes,
        address: address,
      );
      debugPrint(
          '[WatermarkHelper] Watermark added: ${watermarkedImage != null}');

      // 7. 对话框由 finally 块统一关闭

      if (watermarkedImage == null) {
        if (context.mounted) {
          _showMessage(
            context,
            lang.translate(
              'watermark.add_watermark_failed',
            ),
          );
        }
        return null;
      }

      // 8. 显示成功提示
      if (context.mounted) {
        _showMessage(
          context,
          lang.translate(
            'watermark.take_photo_success',
          ),
        );
      }

      return WatermarkResult(imageBytes: watermarkedImage, address: address);
    } catch (e) {
      debugPrint('[WatermarkHelper] Mobile Error: $e');

      if (context.mounted) {
        _showMessage(
          context,
          '${lang.translate('watermark.take_photo_failed_prefix')}: $e',
        );
      }
      return null;
    } finally {
      // 确保关闭加载对话框（无论成功还是失败）
      if (loadingDialogContext != null) {
        try {
          await Future.delayed(const Duration(milliseconds: 50));
          if (context.mounted) {
            Navigator.of(loadingDialogContext!).pop();
          }
        } catch (e) {
          debugPrint(
              '[WatermarkHelper] Error closing mobile loading dialog: $e');
        }
        loadingDialogContext = null;
      }
    }
  }

  /// 检测图片格式
  String _detectImageFormat(Uint8List imageBytes) {
    if (imageBytes.length < 20) return 'Unknown';

    // PNG: 89 50 4E 47
    if (imageBytes[0] == 0x89 &&
        imageBytes[1] == 0x50 &&
        imageBytes[2] == 0x4E &&
        imageBytes[3] == 0x47) {
      return 'PNG';
    }

    // JPEG: FF D8 FF
    if (imageBytes[0] == 0xFF &&
        imageBytes[1] == 0xD8 &&
        imageBytes[2] == 0xFF) {
      return 'JPEG';
    }

    // GIF: 47 49 46
    if (imageBytes[0] == 0x47 &&
        imageBytes[1] == 0x49 &&
        imageBytes[2] == 0x46) {
      return 'GIF';
    }

    // BMP: 42 4D
    if (imageBytes[0] == 0x42 && imageBytes[1] == 0x4D) {
      return 'BMP';
    }

    // WebP: RIFF....WEBP
    if (imageBytes[0] == 0x52 &&
        imageBytes[1] == 0x49 &&
        imageBytes[2] == 0x46 &&
        imageBytes[3] == 0x46 &&
        imageBytes[8] == 0x57 &&
        imageBytes[9] == 0x45 &&
        imageBytes[10] == 0x42 &&
        imageBytes[11] == 0x50) {
      return 'WebP';
    }

    // AVIF: ....ftypavif
    String header = String.fromCharCodes(imageBytes.take(20));
    if (header.contains('avif')) {
      return 'AVIF';
    }

    // HEIC/HEIF
    if (header.contains('heic') || header.contains('heif')) {
      return 'HEIC';
    }

    return 'Unknown';
  }

  /// 核心私有方法：添加水印到图片（使用 compute 在后台 isolate 执行，避免阻塞 UI）
  Future<Uint8List?> _addWatermark(
    Uint8List imageBytes, {
    required String address,
  }) async {
    try {
      debugPrint(
          '[WatermarkHelper] Starting watermark process, image size: ${imageBytes.length} bytes');

      // 检测图片格式（快速操作，在主 isolate 执行）
      String format = _detectImageFormat(imageBytes);
      debugPrint('[WatermarkHelper] Detected image format: $format');

      // 如果是不支持的格式，直接抛出
      if (format == 'AVIF' || format == 'HEIC') {
        throw UnsupportedImageFormatException(format);
      }

      // 使用 compute() 在后台 isolate 中执行耗时的图片处理
      // 这样不会阻塞 UI 线程，loading 动画可以正常显示
      debugPrint(
          '[WatermarkHelper] Starting watermark in background isolate...');
      Uint8List? result = await compute(
        _processWatermarkInIsolate,
        {
          'imageBytes': imageBytes,
          'address': address,
        },
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          debugPrint(
              '[WatermarkHelper] Watermark processing timed out after 30s');
          return null;
        },
      );

      debugPrint(
          '[WatermarkHelper] Watermark isolate finished. Result: ${result != null ? "${result.length} bytes" : "null"}');
      return result;
    } on UnsupportedImageFormatException {
      rethrow;
    } catch (e) {
      debugPrint('[WatermarkHelper] Add watermark error: $e');
      return null;
    }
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

      // 如果已授权，直接返回
      if (cameraStatus.isGranted) {
        return true;
      }

      // 如果是永久拒绝，引导用户去设置
      if (cameraStatus.isPermanentlyDenied) {
        if (context != null && context.mounted) {
          final lang = context.read<DownloadLanguageProvider>();
          final result = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(
                lang.translate('watermark.camera.permission_title'),
              ),
              content: Text(
                lang.translate(
                  'watermark.camera.permission_permanently_denied_content',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(lang.translate('common.cancel')),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.of(dialogContext).pop(true);
                    await openAppSettings();
                  },
                  child: Text(
                    lang.translate('watermark.camera.go_to_settings'),
                  ),
                ),
              ],
            ),
          );

          if (result == true) {
            // 用户选择去设置，等待3秒后再次检查权限
            await Future.delayed(const Duration(seconds: 3));
            cameraStatus = await Permission.camera.status;
            return cameraStatus.isGranted;
          }
        } else {
          // 没有 context 时直接打开设置
          await openAppSettings();
          await Future.delayed(const Duration(seconds: 3));
          cameraStatus = await Permission.camera.status;
          return cameraStatus.isGranted;
        }
        return false;
      }

      // 如果是拒绝状态（第一次或临时拒绝），先向用户说明权限用途再请求
      if (context != null && context.mounted) {
        final userAccepted = await showPermissionPurposeDialog(
          context,
          const [
            PermissionPurpose(
              icon: Icons.camera_alt,
              titleKey: 'permission.purpose.camera.title',
              descriptionKey: 'permission.purpose.camera.desc',
            ),
          ],
        );
        if (!userAccepted) {
          return false;
        }
      }

      cameraStatus = await Permission.camera.request();

      // 请求后再次检查状态
      if (cameraStatus.isGranted) {
        return true;
      }

      // 如果请求后变成永久拒绝，引导去设置
      if (cameraStatus.isPermanentlyDenied) {
        if (context != null && context.mounted) {
          final lang = context.read<DownloadLanguageProvider>();
          final result = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(
                lang.translate('watermark.camera.permission_title'),
              ),
              content: Text(
                lang.translate(
                  'watermark.camera.permission_permanently_denied_content',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(lang.translate('common.cancel')),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.of(dialogContext).pop(true);
                    await openAppSettings();
                  },
                  child: Text(
                    lang.translate('watermark.camera.go_to_settings'),
                  ),
                ),
              ],
            ),
          );

          if (result == true) {
            await Future.delayed(const Duration(seconds: 3));
            cameraStatus = await Permission.camera.status;
            return cameraStatus.isGranted;
          }
        } else {
          await openAppSettings();
          await Future.delayed(const Duration(seconds: 3));
          cameraStatus = await Permission.camera.status;
          return cameraStatus.isGranted;
        }
        return false;
      }

      // 临时拒绝，直接引导去设置（不再只是提示）
      if (context != null && context.mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        final result = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(
              lang.translate('watermark.camera.permission_title'),
            ),
            content: Text(
              lang.translate('watermark.camera.permission_denied_message'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(lang.translate('common.cancel')),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.of(dialogContext).pop(true);
                  await openAppSettings();
                },
                child: Text(
                  lang.translate('watermark.camera.go_to_settings'),
                ),
              ),
            ],
          ),
        );

        if (result == true) {
          // 等待用户从设置返回后检查权限
          await Future.delayed(const Duration(seconds: 3));
          cameraStatus = await Permission.camera.status;
          return cameraStatus.isGranted;
        }
      } else {
        // 没有 context 时直接打开设置
        await openAppSettings();
        await Future.delayed(const Duration(seconds: 3));
        cameraStatus = await Permission.camera.status;
        return cameraStatus.isGranted;
      }

      return false;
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
  Future<LocationResult> _getLocationAddress(BuildContext? context) async {
    Log.w('[WatermarkHelper] _getLocationAddress started');
    try {
      // 1. 检查位置服务是否开启
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      Log.i('[WatermarkHelper] serviceEnabled=$serviceEnabled');
      if (!serviceEnabled) {
        Log.w('[WatermarkHelper] Location services are disabled');
        if (context != null && context.mounted) {
          final lang = context.read<DownloadLanguageProvider>();
          final result = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(
                lang.translate('watermark.location.service_disabled_title'),
              ),
              content: Text(
                lang.translate('watermark.location.service_disabled_content'),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(lang.translate('common.cancel')),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.of(dialogContext).pop(true);
                    await Geolocator.openLocationSettings();
                  },
                  child: Text(
                    lang.translate('watermark.location.go_to_settings'),
                  ),
                ),
              ],
            ),
          );
          if (result != true) {
            return LocationResult.failure(
              lang.translate('watermark.location.service_disabled_short'),
            );
          }

          // 等待用户开启服务后重新检查
          await Future.delayed(const Duration(seconds: 3));
          serviceEnabled = await Geolocator.isLocationServiceEnabled();
          if (!serviceEnabled) {
            return LocationResult.failure(
              lang.translate('watermark.location.service_disabled_short'),
            );
          }
        } else {
          await Geolocator.openLocationSettings();
          await Future.delayed(const Duration(seconds: 3));
          serviceEnabled = await Geolocator.isLocationServiceEnabled();
          if (!serviceEnabled) {
            return LocationResult.failure('位置服务未开启');
          }
        }
      }

      // 2. 检查位置权限
      LocationPermission permission = await Geolocator.checkPermission();
      Log.i('[WatermarkHelper] checkPermission=$permission');

      // 如果是永久拒绝，引导用户去设置
      if (permission == LocationPermission.deniedForever) {
        Log.w(
          '[WatermarkHelper] Location permissions are permanently denied',
        );
        if (context != null && context.mounted) {
          final lang = context.read<DownloadLanguageProvider>();
          final result = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(
                lang.translate('watermark.location.permission_title'),
              ),
              content: Text(
                lang.translate(
                  'watermark.location.permission_permanently_denied_content',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(lang.translate('common.cancel')),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.of(dialogContext).pop(true);
                    await openAppSettings();
                  },
                  child: Text(
                    lang.translate('watermark.location.go_to_settings'),
                  ),
                ),
              ],
            ),
          );
          if (result != true) {
            return LocationResult.failure(
              lang.translate('watermark.location.permission_denied_short'),
            );
          }

          // 等待用户设置后重新检查
          await Future.delayed(const Duration(seconds: 3));
          permission = await Geolocator.checkPermission();
        } else {
          await openAppSettings();
          await Future.delayed(const Duration(seconds: 3));
          permission = await Geolocator.checkPermission();
        }

        // 重新检查后仍然是永久拒绝，返回失败
        if (permission == LocationPermission.deniedForever) {
          return LocationResult.failure(
            context != null && context.mounted
                ? context
                    .read<DownloadLanguageProvider>()
                    .translate('watermark.location.permission_denied_short')
                : '位置权限被永久拒绝',
          );
        }
      }

      // 如果是临时拒绝或首次，先向用户说明权限用途再请求
      if (permission == LocationPermission.denied) {
        if (context != null && context.mounted) {
          final userAccepted = await showPermissionPurposeDialog(
            context,
            const [
              PermissionPurpose(
                icon: Icons.location_on,
                titleKey: 'permission.purpose.location_watermark.title',
                descriptionKey: 'permission.purpose.location_watermark.desc',
              ),
            ],
          );
          if (!userAccepted) {
            final lang = context.read<DownloadLanguageProvider>();
            return LocationResult.failure(
              lang.translate('watermark.location.permission_denied_short'),
            );
          }
        }

        permission = await Geolocator.requestPermission();

        // 请求后再次检查
        if (permission == LocationPermission.denied) {
          Log.w('[WatermarkHelper] Location permissions are denied');

          // 临时拒绝后直接引导去设置（不再只是提示）
          if (context != null && context.mounted) {
            final lang = context.read<DownloadLanguageProvider>();
            final result = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(
                  lang.translate('watermark.location.permission_title'),
                ),
                content: Text(
                  lang.translate(
                      'watermark.location.permission_denied_message'),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: Text(lang.translate('common.cancel')),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      Navigator.of(dialogContext).pop(true);
                      await openAppSettings();
                    },
                    child: Text(
                      lang.translate('watermark.location.go_to_settings'),
                    ),
                  ),
                ],
              ),
            );

            if (result == true) {
              await Future.delayed(const Duration(seconds: 3));
              permission = await Geolocator.checkPermission();

              // 如果还是拒绝，返回失败
              if (permission == LocationPermission.denied ||
                  permission == LocationPermission.deniedForever) {
                return LocationResult.failure(
                  lang.translate('watermark.location.permission_denied_short'),
                );
              }
            } else {
              return LocationResult.failure(
                lang.translate('watermark.location.permission_denied_short'),
              );
            }
          } else {
            await openAppSettings();
            await Future.delayed(const Duration(seconds: 3));
            permission = await Geolocator.checkPermission();

            if (permission == LocationPermission.denied ||
                permission == LocationPermission.deniedForever) {
              return LocationResult.failure('无位置权限');
            }
          }
        }

        // 如果用户选择了"不再询问"
        if (permission == LocationPermission.deniedForever) {
          if (context != null && context.mounted) {
            final lang = context.read<DownloadLanguageProvider>();
            final result = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(
                  lang.translate('watermark.location.permission_title'),
                ),
                content: Text(
                  lang.translate(
                    'watermark.location.permission_permanently_denied_content',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: Text(lang.translate('common.cancel')),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      Navigator.of(dialogContext).pop(true);
                      await openAppSettings();
                    },
                    child: Text(
                      lang.translate('watermark.location.go_to_settings'),
                    ),
                  ),
                ],
              ),
            );
            if (result != true) {
              return LocationResult.failure(
                lang.translate('watermark.location.permission_denied_short'),
              );
            }

            await Future.delayed(const Duration(seconds: 3));
            permission = await Geolocator.checkPermission();
          } else {
            await openAppSettings();
            await Future.delayed(const Duration(seconds: 3));
            permission = await Geolocator.checkPermission();
          }

          if (permission == LocationPermission.deniedForever) {
            return LocationResult.failure(
              context != null && context.mounted
                  ? context
                      .read<DownloadLanguageProvider>()
                      .translate('watermark.location.permission_denied_short')
                  : '位置权限被拒绝',
            );
          }
        }
      }

      // 3. 获取当前位置
      // iOS CoreLocation 建议先用 medium 精度（接受 Wi-Fi 定位），否则
      // 纯 Wi-Fi 的 iPad 永远无法满足 high 精度而超时。
      // 同时超时设为 30 秒，GPS 首次冷启动通常需要 15-30 秒。
      Log.w('[WatermarkHelper] Geolocator.getCurrentPosition...');
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
        ).timeout(
          const Duration(seconds: 30),
          onTimeout: () {
            throw Exception('获取位置超时(30s)');
          },
        );
        Log.i(
            '[WatermarkHelper] position: lat=${position.latitude}, lng=${position.longitude}, acc=${position.accuracy}');
      } catch (e) {
        Log.w(
            '[WatermarkHelper] getCurrentPosition failed: $e, trying getLastKnownPosition...');
        // 降级：使用最近一次已知位置
        position = await Geolocator.getLastKnownPosition();
        if (position != null) {
          Log.i(
              '[WatermarkHelper] lastKnownPosition: lat=${position.latitude}, lng=${position.longitude}');
        } else {
          Log.w('[WatermarkHelper] No last known position available');
          rethrow;
        }
      }

      // 4. 反向地理编码获取地址
      // 单独 try-catch，因为 geocoding 包在部分平台（如鸿蒙）可能不支持，
      // 反向地理编码失败时降级使用经纬度坐标，不影响整体定位流程
      String coordsFallback =
          '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';

      try {
        Log.w('[WatermarkHelper] placemarkFromCoordinates...');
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
            address = coordsFallback;
          }

          return LocationResult.success(address);
        } else {
          return LocationResult.success(coordsFallback);
        }
      } catch (e) {
        // geocoding 在鸿蒙等平台可能抛出 Null check operator 异常，
        // 降级使用经纬度坐标
        Log.w(
            '[WatermarkHelper] Reverse geocoding failed (platform may not support it): $e');
        return LocationResult.success(coordsFallback);
      }
    } catch (e) {
      Log.w('[WatermarkHelper] Get location error: $e');
      return LocationResult.failure(
        context != null && context.mounted
            ? context
                .read<DownloadLanguageProvider>()
                .translate('watermark.location.unavailable')
            : '无法获取位置: $e',
      );
    }
  }
// ...existing code...

  /// 仅获取位置信息（不拍照）- 更新返回类型
  Future<LocationResult> getLocationOnly() async {
    return await _getLocationAddress(null);
  }
// ...existing code...

  /// 显示相机不可用时的回退对话框
  Future<bool> _showCameraFallbackDialog(
    BuildContext context,
    DownloadLanguageProvider lang,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(lang.translate('watermark.camera.unavailable_title')),
        content: Text(lang.translate('watermark.camera.unavailable_content')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(lang.translate('common.cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              lang.translate('watermark.camera.pick_from_gallery'),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// 显示提示消息
  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }
}
