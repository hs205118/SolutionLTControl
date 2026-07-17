# 修改时间：2026-05-31  修改原因：新增网关/反向代理限流与WAF配置建议，防止应用层被打穿

> **文档状态**：当前有效  
> **评审日期**：2026-07-17  
> **适用范围**：LTControlServerPy / Nginx  
> **整理说明**：作为部署安全基线。  

# Meter Helper 反向代理安全基线（Nginx）

## 1. IP 级限流

```nginx
# 全局限流区（按 IP）
limit_req_zone $binary_remote_addr zone=api_per_ip:20m rate=10r/s;
limit_req_zone $binary_remote_addr zone=pay_notify_per_ip:20m rate=2r/s;
limit_conn_zone $binary_remote_addr zone=conn_per_ip:20m;

server {
    listen 443 ssl;
    server_name your-domain.com;

    # 通用 API：突发 20，超出直接 429
    location /api/ {
        limit_req zone=api_per_ip burst=20 nodelay;
        limit_conn conn_per_ip 30;
        proxy_pass http://127.0.0.1:6688;
        include proxy_params;
    }

    # 支付回调：更严格
    location = /api/billing/wechat/notify {
        limit_req zone=pay_notify_per_ip burst=3 nodelay;
        limit_conn conn_per_ip 5;
        proxy_pass http://127.0.0.1:6688;
        include proxy_params;
    }

    location = /api/billing/alipay/notify {
        limit_req zone=pay_notify_per_ip burst=3 nodelay;
        limit_conn conn_per_ip 5;
        proxy_pass http://127.0.0.1:6688;
        include proxy_params;
    }
}
```

> 上述 10 r/s 是保守安全基线，不适用于已启用 Redis 分区 writer 的中转压测入口。
> 当前生产并发模板在 `deploy/nginx-http-concurrency.conf` 和
> `deploy/nginx-site-concurrency.conf`，默认对 `/api/relayIngest/upload` 使用
> 200 r/s/IP、burst 300、每 IP 30 连接。容量选择与故障处理见
> `docs/高并发架构与容量调优指南.md`。

## 2. WAF（ModSecurity）

```nginx
# 需要安装 ModSecurity + OWASP CRS
modsecurity on;
modsecurity_rules_file /etc/nginx/modsec/main.conf;
```

建议规则：
- 启用 OWASP CRS 基础规则集。
- 对 `/api/billing/*/notify` 开启更严格规则：
  - 限制请求体最大尺寸（例如 64KB）。
  - 只允许 `POST`。
  - 拒绝异常 Content-Type。

## 3. 访问控制

支付回调建议：
- 仅暴露 `notify` 的公网入口。
- 其他管理接口通过 VPN 或固定办公 IP 白名单访问。
- 全站强制 HTTPS。

## 4. 日志与告警

建议采集以下日志并接入告警：
- Nginx `429` 激增。
- `/api/billing/*/notify` 4xx/5xx 激增。
- 单 IP 高频请求峰值。

## 5. 可直接使用的策略建议

- 回调接口限流：`2r/s`，`burst=3`。
- 非回调 API 限流：`10r/s`，`burst=20`。
- 连接数限制：单 IP `30`，回调路径 `5`。
- 建议和应用侧黑名单联动封禁 15 分钟。
