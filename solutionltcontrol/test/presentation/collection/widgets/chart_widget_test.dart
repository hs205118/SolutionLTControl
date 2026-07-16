import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/chart_widget.dart';

void main() {
  group('formatChartAxisValue', () {
    // 修改时间：2026-07-15  修改原因：验证报告历史曲线的
    // 最大值、最小值等纵轴标签与历史记录统计值使用相同小数位。
    test('uses the device decimal places instead of one fixed decimal', () {
      expect(formatChartAxisValue(12, 0), '12');
      expect(formatChartAxisValue(12.3456, 3), '12.346');
      expect(formatChartAxisValue(-0.0049, 4), '-0.0049');
    });
  });
}
