import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';

import '../inspection_view_model.dart';
import 'inspection_base_widget.dart';

class InspectionBaseInfomationWidget extends InspectionBaseWidget {
  const InspectionBaseInfomationWidget({super.key});

  @override
  State<InspectionBaseInfomationWidget> createState() =>
      _InspectionBaseInfomationWidgetState();
}

class _InspectionBaseInfomationWidgetState
    extends InspectionBaseWidgetState<InspectionBaseInfomationWidget> {
  bool _isRefreshing = false;
  bool _isProcessingPhoto = false; // ✅ 新增：照片处理状态

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<InspectionViewModel>();
    final currentInspection = viewModel.currentInspection;
    final lang = context.watch<DownloadLanguageProvider>();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // 上方照片区域 - ✅ 添加处理中提示
          GestureDetector(
            onTap: _isProcessingPhoto
                ? null
                : () => _takePictureWithLoading(viewModel, context),
            child: Container(
              width: double.infinity,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey),
                borderRadius: BorderRadius.circular(8),
                color: Colors.grey[100],
              ),
              child: Stack(
                children: [
                  // 照片或空状态
                  if (currentInspection?.photo != null && !_isProcessingPhoto)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        currentInspection!.photo!,
                        fit: BoxFit.contain,
                        width: double.infinity,
                      ),
                    )
                  else if (!_isProcessingPhoto)
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.camera_alt,
                            size: 60,
                            color: Colors.grey,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            lang.translate('inspection.take_photo'),
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),

                  // ✅ 处理中提示层
                  if (_isProcessingPhoto)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const CircularProgressIndicator(
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white),
                              strokeWidth: 3,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              lang.translate('watermark.processing'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              lang.translate(
                                  'inspection.photo.processing_hint'),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 下方信息表单
          Column(
            children: [
              // 巡检名称
              TextField(
                controller: viewModel.nameController,
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  labelText: lang.translate('inspection.name_label'),
                  labelStyle: const TextStyle(fontSize: 14),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.assignment, size: 20),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onChanged: (value) => viewModel.saveInspectionInfoName(),
              ),
              const SizedBox(height: 16),

              // 巡检人姓名
              TextField(
                controller: viewModel.inspectorController,
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  labelText: lang.translate('inspection.inspector_label'),
                  labelStyle: const TextStyle(fontSize: 14),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.person, size: 20),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onChanged: (value) => viewModel.saveInspectionInfoUserName(),
              ),
              const SizedBox(height: 16),

              // 巡检地址
              GestureDetector(
                onTap: () => _refreshAddress(viewModel),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.blue.shade200),
                    borderRadius: BorderRadius.circular(4),
                    color: Colors.blue[50],
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.location_on,
                        color: Colors.blue[700],
                        size: 20,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  lang.translate('inspection.address'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.blue[700],
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    lang.translate('inspection.tap_to_refresh'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              viewModel.addressController.text.isEmpty
                                  ? lang.translate(
                                      'inspection.tap_to_get_location',
                                    )
                                  : viewModel.addressController.text,
                              style: TextStyle(
                                fontSize: 16,
                                color: viewModel.addressController.text.isEmpty
                                    ? Colors.grey[400]
                                    : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.refresh, color: Colors.blue[700], size: 24),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 巡检时间
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(4),
                  color: Colors.grey[50],
                ),
                child: Row(
                  children: [
                    Icon(Icons.access_time, color: Colors.grey[600], size: 20),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lang.translate('inspection.time'),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            DateFormat(
                              'yyyy-MM-dd HH:mm',
                            ).format(currentInspection!.time),
                            style: const TextStyle(fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 提示信息
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue[200]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue[700], size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        lang.translate('inspection.address_tip'),
                        style: TextStyle(fontSize: 12, color: Colors.blue[700]),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ✅ 新增：拍照并显示处理状态
  Future<void> _takePictureWithLoading(
      InspectionViewModel viewModel, BuildContext context) async {
    setState(() {
      _isProcessingPhoto = true;
    });

    try {
      await viewModel.takePictureWithWatermark(context);
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingPhoto = false;
        });
      }
    }
  }

  Future<void> _refreshAddress(InspectionViewModel viewModel) async {
    if (_isRefreshing) return;
    setState(() {
      _isRefreshing = true;
    });

    try {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Text(
                context.read<DownloadLanguageProvider>().translate(
                      'inspection.getting_location',
                    ),
              ),
            ],
          ),
          duration: const Duration(seconds: 2),
        ),
      );

      await viewModel.refreshLocationAndWatermark();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.read<DownloadLanguageProvider>().translate(
                  'inspection.location_updated',
                ),
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${context.read<DownloadLanguageProvider>().translate('inspection.location_failed_prefix')}: $e',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
        });
      }
    }
  }
}
