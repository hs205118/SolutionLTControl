import '../../data/models/parsed_data.dart';

abstract class BaseDataStorage {
  Future<void> saveData(ParsedData data);
  Future<List<ParsedData>> getAllData();
  Future<void> clear();
}

class MemoryDataStorage implements BaseDataStorage {
  final List<ParsedData> _list = [];

  @override
  Future<void> saveData(ParsedData data) async {
    _list.add(data);
  }

  @override
  Future<List<ParsedData>> getAllData() async => List.unmodifiable(_list);

  @override
  Future<void> clear() async => _list.clear();
}
