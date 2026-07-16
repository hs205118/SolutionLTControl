bool shouldShowReportSourceTabs({
  required bool isLoggedIn,
  required bool syncEnabled,
}) {
  return isLoggedIn && syncEnabled;
}
