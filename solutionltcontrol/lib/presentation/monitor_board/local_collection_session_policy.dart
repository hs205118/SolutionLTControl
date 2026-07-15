bool hasActiveLocalCollectionSession({
  required String? activeReportId,
  required bool localReceiving,
  required String measurementStatus,
  required bool managerReceiving,
}) {
  return activeReportId?.isNotEmpty == true ||
      localReceiving ||
      measurementStatus == 'running' ||
      measurementStatus == 'paused' ||
      managerReceiving;
}

bool shouldRestoreLocalCollectionReceiving({
  required String? activeReportId,
  required bool localReceiving,
  required String measurementStatus,
}) {
  return activeReportId?.isNotEmpty == true &&
      localReceiving &&
      measurementStatus == 'running';
}

bool canAcceptLocalCollectionPacket({
  required bool localReceiving,
  required String? activeReportId,
  required bool connectionMatches,
  required bool managerConnected,
  required bool managerReceiving,
}) {
  return localReceiving &&
      activeReportId?.isNotEmpty == true &&
      connectionMatches &&
      managerConnected &&
      managerReceiving;
}

List<T> mergeActiveLocalCollectionItems<T, K>({
  required Iterable<T> currentItems,
  required List<T> loadedItems,
  required K Function(T item) keyOf,
  required bool Function(T item) isActive,
  required void Function(T active, T loaded) copyRefreshableFields,
}) {
  final activeByKey = <K, T>{
    for (final item in currentItems)
      if (isActive(item)) keyOf(item): item,
  };
  return [
    for (final loaded in loadedItems)
      if (activeByKey[keyOf(loaded)] case final active?)
        (() {
          copyRefreshableFields(active, loaded);
          return active;
        })()
      else
        loaded,
  ];
}
