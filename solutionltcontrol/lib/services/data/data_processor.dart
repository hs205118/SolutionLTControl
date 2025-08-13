import '../../data/models/parsed_data.dart';
import 'data_storage.dart';

/// 数据处理接口
abstract class BaseDataProcessor {
  final BaseDataStorage storage;

  BaseDataProcessor(this.storage);

  /// 处理一条解析后的数据
  Future<void> process(ParsedData data);
}

/// 简单处理器：直接存储
class SimpleDataProcessor extends BaseDataProcessor {
  SimpleDataProcessor(BaseDataStorage storage) : super(storage);

  @override
  Future<void> process(ParsedData data) async {
    // TODO: 可以加过滤、计算、统计等业务逻辑
    await storage.saveData(data);
  }
}
