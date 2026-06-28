import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;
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

Map<String, dynamic>? _prepareWatermarkImageInIsolate(
    Map<String, dynamic> params) {
  final Uint8List imageBytes = params['imageBytes'] as Uint8List;
  final int maxSide = params['maxSide'] as int;

  img.Image? image = img.decodeImage(imageBytes);
  if (image == null) {
    return null;
  }

  final longestSide = math.max(image.width, image.height);
  if (longestSide > maxSide) {
    final scale = maxSide / longestSide;
    image = img.copyResize(
      image,
      width: (image.width * scale).round(),
      height: (image.height * scale).round(),
      interpolation: img.Interpolation.average,
    );
  }

  final jpg = img.encodeJpg(image, quality: 90);
  return {
    'imageBytes': Uint8List.fromList(jpg),
    'width': image.width,
    'height': image.height,
  };
}

Uint8List _encodeRgbaJpgInIsolate(Map<String, dynamic> params) {
  final Uint8List rgbaBytes = params['rgbaBytes'] as Uint8List;
  final int width = params['width'] as int;
  final int height = params['height'] as int;
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgbaBytes.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  final jpg = img.encodeJpg(image, quality: 88);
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
        maxWidth: 1800,
        maxHeight: 1800,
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
            maxWidth: 1800,
            maxHeight: 1800,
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
                  maxWidth: 1800,
                  maxHeight: 1800,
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
            maxWidth: 1800,
            maxHeight: 1800,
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

  /// 核心私有方法：添加水印到图片。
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

      final prepared = await compute(
        _prepareWatermarkImageInIsolate,
        {
          'imageBytes': imageBytes,
          'maxSide': 1800,
        },
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          debugPrint(
              '[WatermarkHelper] Watermark preparation timed out after 30s');
          return null;
        },
      );

      if (prepared == null) {
        return null;
      }

      final preparedBytes = prepared['imageBytes'] as Uint8List;
      final codec = await ui.instantiateImageCodec(preparedBytes);
      final frame = await codec.getNextFrame();
      final sourceImage = frame.image;
      final width = sourceImage.width;
      final height = sourceImage.height;

      final now = DateTime.now();
      final timeStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}:'
          '${now.second.toString().padLeft(2, '0')}';
      final displayAddress =
          address.trim().isEmpty ? '未获取到定位信息' : address.trim();

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final imageRect =
          Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
      canvas.drawImageRect(
        sourceImage,
        imageRect,
        imageRect,
        Paint()..filterQuality = FilterQuality.high,
      );

      final baseFontSize = (width * 0.046).clamp(34.0, 72.0);
      final padding = (width * 0.03).clamp(24.0, 48.0);
      final maxPanelWidth = width * 0.86;
      final textMaxWidth = maxPanelWidth - padding * 2;
      final timePainter = TextPainter(
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '...',
        text: TextSpan(
          text: '时间 $timeStr',
          style: TextStyle(
            color: const Color(0xFFFFF3B0),
            fontSize: baseFontSize,
            fontWeight: FontWeight.w700,
            height: 1.1,
            shadows: const [
              Shadow(
                  color: Colors.black87, blurRadius: 4, offset: Offset(1, 1)),
            ],
          ),
        ),
      )..layout(maxWidth: textMaxWidth);

      final addressPainter = TextPainter(
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '...',
        text: TextSpan(
          text: '位置 $displayAddress',
          style: TextStyle(
            color: Colors.white,
            fontSize: baseFontSize * 0.92,
            fontWeight: FontWeight.w700,
            height: 1.15,
            shadows: const [
              Shadow(
                  color: Colors.black87, blurRadius: 4, offset: Offset(1, 1)),
            ],
          ),
        ),
      )..layout(maxWidth: textMaxWidth);

      final gap = baseFontSize * 0.22;
      final panelWidth = math.min(
        maxPanelWidth,
        math.max(timePainter.width, addressPainter.width) + padding * 2,
      );
      final panelHeight =
          padding * 2 + timePainter.height + gap + addressPainter.height;
      final panelLeft = (width * 0.05).clamp(16.0, 80.0);
      final panelTop = (height * 0.07).clamp(16.0, 100.0);
      final panelRect = Rect.fromLTWH(
        panelLeft,
        panelTop,
        panelWidth,
        panelHeight,
      );
      final radius = Radius.circular((width * 0.018).clamp(14.0, 28.0));

      canvas.drawRRect(
        RRect.fromRectAndRadius(panelRect.shift(const Offset(3, 3)), radius),
        Paint()..color = Colors.black.withValues(alpha: 0.22),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(panelRect, radius),
        Paint()..color = Colors.black.withValues(alpha: 0.56),
      );

      final textX = panelLeft + padding;
      var textY = panelTop + padding;
      timePainter.paint(canvas, Offset(textX, textY));
      textY += timePainter.height + gap;
      addressPainter.paint(canvas, Offset(textX, textY));

      final picture = recorder.endRecording();
      final watermarkedImage = await picture.toImage(width, height);
      final rgba = await watermarkedImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      picture.dispose();
      sourceImage.dispose();
      watermarkedImage.dispose();

      if (rgba == null) {
        return null;
      }

      final result = await compute(
        _encodeRgbaJpgInIsolate,
        {
          'rgbaBytes': rgba.buffer.asUint8List(),
          'width': width,
          'height': height,
        },
      );

      debugPrint(
          '[WatermarkHelper] Watermark isolate finished. Result: ${result.length} bytes');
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
