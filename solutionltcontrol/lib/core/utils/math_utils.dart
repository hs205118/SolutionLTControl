import 'dart:math' as math;

class MathUtils {
  static double calculateAverage(List<double> values) {
    if (values.isEmpty) return 0.0;
    return values.reduce((a, b) => a + b) / values.length;
  }

  static double findMax(List<double> values) {
    if (values.isEmpty) return 0.0;
    return values.reduce((a, b) => a > b ? a : b);
  }

  static double findMin(List<double> values) {
    if (values.isEmpty) return 0.0;
    return values.reduce((a, b) => a < b ? a : b);
  }

  static double calculateStandardDeviation(List<double> values) {
    if (values.isEmpty) return 0.0;

    double mean = calculateAverage(values);
    double sumSquaredDifferences = values
        .map((value) => (value - mean) * (value - mean))
        .reduce((a, b) => a + b);

    return math.sqrt(sumSquaredDifferences / values.length);
  }

  static double roundToDecimalPlaces(double value, int decimalPlaces) {
    double factor = math.pow(10, decimalPlaces).toDouble();
    return (value * factor).round() / factor;
  }

  static bool isInRange(double value, double min, double max) {
    return value >= min && value <= max;
  }

  static double clamp(double value, double min, double max) {
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }

  static List<double> smoothData(List<double> data, int windowSize) {
    if (data.length <= windowSize) return data;

    List<double> smoothedData = [];

    for (int i = 0; i < data.length; i++) {
      int start = math.max(0, i - windowSize ~/ 2);
      int end = math.min(data.length, i + windowSize ~/ 2 + 1);

      double sum = 0;
      for (int j = start; j < end; j++) {
        sum += data[j];
      }

      smoothedData.add(sum / (end - start));
    }

    return smoothedData;
  }
}
