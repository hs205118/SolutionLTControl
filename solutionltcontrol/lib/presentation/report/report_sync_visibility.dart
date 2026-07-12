// 修改时间：2026-07-11  修改原因：“同步未同步数据”是账号同步
// 操作，未登录时必须统一隐藏，避免各报告子页出现不一致的入口。
bool shouldShowReportSyncButton({
  required bool isLoggedIn,
  required bool supportsServerSync,
}) =>
    isLoggedIn && supportsServerSync;
