import '../../data/models/parsed_data.dart';
import 'data_storage.dart';

class DataStatistics {
  double min = double.infinity;
  double max = -double.infinity;
  double sum = 0.0;
  int count = 0;

  void add(double v) {
    if (v < min) min = v;
    if (v > max) max = v;
    sum += v;
    count++;
  }

  double get avg => count == 0 ? 0.0 : sum / count;
}

class SimpleDataProcessor {
  final BaseDataStorage storage;
  final int latestCount;
  final Map<String, DataStatistics> statsBySource = {};
  final Map<String, List<ParsedData>> latestBySource = {};

  SimpleDataProcessor({required this.storage, this.latestCount = 20});

  Future<void> process(ParsedData d) async {
    // save to persistent storage
    await storage.saveData(d);

    // update stats
    statsBySource.putIfAbsent(d.sourceId, () => DataStatistics()).add(d.value);

    // update latest list
    final list = latestBySource.putIfAbsent(d.sourceId, () => []);
    list.insert(0, d);
    if (list.length > latestCount) list.removeLast();
  }

  DataStatistics? getStats(String sourceId) => statsBySource[sourceId];

  List<ParsedData> getLatest(String sourceId) => latestBySource[sourceId] ?? [];
}
