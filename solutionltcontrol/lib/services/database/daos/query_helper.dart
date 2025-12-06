/// Query condition builder for shared database operations
class QueryCondition {
  final String? where;
  final List<dynamic> args;

  QueryCondition({
    required this.where,
    required this.args,
  });
}

/// Mixin for common query condition builders
mixin QueryBuilderMixin {
  /// 构建 userName 查询条件
  /// 规则：
  /// - 如果 userName 为空，查询 userName IS NULL 的记录
  /// - 如果 userName 不为空，查询 userName = ? OR userName IS NULL 的记录
  QueryCondition buildUserNameCondition(String? userName,
      {bool bSync = false}) {
    if (bSync) {
      //如果是同步
      if (userName == null || userName.isEmpty) {
        return QueryCondition(
          where: '(userName IS ?)',
          //给个空值
          args: ['nnxnxnxn'],
        );
      } else {
        return QueryCondition(
          where: '(userName = ?)',
          args: [userName],
        );
      }
    } else {
      if (userName == null || userName.isEmpty) {
        return QueryCondition(
          where: 'userName IS NULL',
          args: [],
        );
      } else {
        return QueryCondition(
          where: '(userName = ? OR userName IS NULL  OR userName IS \'\')',
          args: [userName],
        );
      }
    }
  }

  /// 构建时间范围查询条件
  QueryCondition buildTimeRangeCondition({
    required String timeColumn,
    DateTime? startTime,
    DateTime? endTime,
  }) {
    List<String> conditions = [];
    List<dynamic> args = [];

    if (startTime != null) {
      conditions.add('$timeColumn >= ?');
      args.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      conditions.add('$timeColumn <= ?');
      args.add(endTime.toIso8601String());
    }

    return QueryCondition(
      where: conditions.isNotEmpty ? conditions.join(' AND ') : null,
      args: args,
    );
  }

  /// 构建删除标记查询条件
  QueryCondition buildisDeletedCondition() {
    return QueryCondition(
      where: '(isDeleted IS NULL OR isDeleted = 0)',
      args: [],
    );
  }

  /// 构建关键词搜索条件（用于巡检记录）
  QueryCondition buildSearchCondition(String? searchKeyword) {
    if (searchKeyword == null || searchKeyword.trim().isEmpty) {
      return QueryCondition(where: null, args: []);
    }

    final keyword = '%${searchKeyword.trim()}%';
    return QueryCondition(
      where:
          '(inspecetionName LIKE ? OR inspecetionPerson LIKE ? OR inspecetionMark LIKE ?)',
      args: [keyword, keyword, keyword],
    );
  }

  /// 合并多个查询条件
  QueryCondition combineConditions(List<QueryCondition> conditions) {
    final validConditions = conditions
        .where((c) => c.where != null && c.where!.isNotEmpty)
        .toList();

    if (validConditions.isEmpty) {
      return QueryCondition(where: null, args: []);
    }

    return QueryCondition(
      where: validConditions.map((c) => '(${c.where})').join(' AND '),
      args: validConditions.expand((c) => c.args).toList(),
    );
  }
}
