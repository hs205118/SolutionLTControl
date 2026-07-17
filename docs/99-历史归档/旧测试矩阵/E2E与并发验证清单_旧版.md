# E2E and Concurrency Validation Checklist

> **文档状态**：历史版本  
> **评审日期**：2026-07-17  
> **适用范围**：旧三端范围  
> **整理说明**：保留原文，当前清单见测试策略。  

## 1. Account and Device Binding
- [ ] Register and login from mobile.
- [ ] Register and login from WPF user module.
- [ ] Bind relay hardware id from mobile device registry page.
- [ ] Create manual device from mobile and verify it appears after relogin/reinstall.

## 2. Relay Ingest Pipeline
- [ ] Send valid signed relay payload to `/api/relayIngest/upload`.
- [ ] Verify record written to `relay_ingress_records`.
- [ ] Verify `device_stream_meta.total_packets` increments.
- [ ] Send invalid signature and verify request is rejected.

## 3. Dashboard WebView Flow
- [ ] Open `/api/dashboard/board` directly in browser.
- [ ] Open dashboard from mobile WebView page.
- [ ] Open dashboard from WPF dashboard window.
- [ ] Confirm refresh action works in both clients.

## 4. Direct Connection Coexistence
- [ ] WPF serial direct collection remains functional.
- [ ] Mobile BLE direct collection remains functional.
- [ ] Existing `data_sync` upload/download still works with login user.
- [ ] New modules do not alter existing parser outputs.

## 5. Activation and Payment
- [ ] Create activation code record and redeem via mobile page.
- [ ] Create mock order via WeChat channel.
- [ ] Create mock order via Alipay channel.
- [ ] Mark order paid with `/api/billing/mockPaid` and verify status transition.

## 6. Sharing and Authorization
- [ ] Grant a second user access to one business device.
- [ ] Verify second user can list granted device.
- [ ] Verify non-owner cannot re-grant permissions.

## 7. Concurrency / Load Smoke
- [ ] Relay ingest 100 concurrent requests for 1 minute.
- [ ] Measure p95 response latency.
- [ ] Check error rate < 1%.
- [ ] Verify no duplicate stream metadata corruption.

## 8. Regression Guard
- [ ] No change in old API routes behavior:
  - `/api/auth/*`
  - `/api/dataSync/*`
- [ ] Existing mobile startup and DI complete without exceptions.
- [ ] Existing WPF main scan/data panels work unchanged.

## Suggested Command Set
- `python run.py` (start server)
- mobile: run app and trigger profile pages
- WPF: launch app and switch Main/Data/User tabs
