import '../../data/models/parsed_data.dart';

/// 数据存储接口
abstract class BaseDataStorage {
  /// 保存一条数据
  Future<void> saveData(ParsedData data);

  /// 获取全部数据
  Future<List<ParsedData>> getAllData();

  /// 清空数据
  Future<void> clear();
}

/// 内存存储实现（开发/调试用）
class MemoryDataStorage implements BaseDataStorage {
  final List<ParsedData> _cache = [];

  @override
  Future<void> saveData(ParsedData data) async {
    _cache.add(data);
  }

  @override
  Future<List<ParsedData>> getAllData() async {
    return List.unmodifiable(_cache);
  }

  @override
  Future<void> clear() async {
    _cache.clear();
  }
}
