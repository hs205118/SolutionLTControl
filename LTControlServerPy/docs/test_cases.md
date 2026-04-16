# Meter Helper Server 测试用例

> 每次修改后运行此测试用例清单，确保核心功能正常。
> 服务器地址: `$SERVER` (本地 http://localhost:6688 / 远程 http://8.136.101.9)
> 最后更新: 2026-04-16

## 1. 基础连通性

| # | 测试项 | 命令 | 期望结果 |
|---|--------|------|----------|
| 1.1 | 首页 | `curl -s -o /dev/null -w "%{http_code}" $SERVER/` | 200 |
| 1.2 | 登录页 | `curl -s -o /dev/null -w "%{http_code}" $SERVER/login` | 200 |
| 1.3 | 忘记密码页 | `curl -s -o /dev/null -w "%{http_code}" $SERVER/forgot_password` | 200 |
| 1.4 | 服务验证 | `curl -s $SERVER/api/verifyServer/verify` | `{"success":true}` |

## 2. 认证 - 登录

| # | 测试项 | 请求 | 期望 |
|---|--------|------|------|
| 2.1 | 账号登录 | `POST /api/auth/login {"UserCode":"adminlt","UserPwd":"admin123"}` | Success=true, 返回UserCode=adminlt |
| 2.2 | 邮箱登录 | `POST /api/auth/login {"UserCode":"admin@ltcontrol.com","UserPwd":"admin123"}` | Success=true, 返回UserCode=adminlt (非邮箱) |
| 2.3 | 错误密码 | `POST /api/auth/login {"UserCode":"adminlt","UserPwd":"wrong"}` | Success=false, 密码错误 |
| 2.4 | 不存在用户 | `POST /api/auth/login {"UserCode":"nouser","UserPwd":"xxx"}` | Success=false, 用户不存在 |
| 2.5 | 空字段 | `POST /api/auth/login {"UserCode":"","UserPwd":""}` | Success=false |
| 2.6 | 邮箱登录返回账号 (2026-04-16) | 用邮箱登录后检查UserCode字段 | UserCode=login_name, 不包含@ |

## 3. 认证 - 注册

| # | 测试项 | 请求 | 期望 |
|---|--------|------|------|
| 3.1 | 正常注册 | `POST /api/auth/register {"UserCode":"newuser","UserName":"New","UserPwd":"123456"}` | Success=true |
| 3.2 | 带邮箱注册 | `POST /api/auth/register {"UserCode":"eu","UserName":"E","Email":"e@t.com","UserPwd":"123456"}` | Success=true |
| 3.3 | 用户名重复 | 再提交同UserCode | Success=false, 用户名已存在 |
| 3.4 | 邮箱重复 | 再提交同Email | Success=false, 该邮箱已被注册 |
| 3.5 | 缺少必填项 | `POST /api/auth/register {"UserCode":"x"}` | Success=false |

## 4. 认证 - Token

| # | 测试项 | 请求 | 期望 |
|---|--------|------|------|
| 4.1 | 有效Token | `GET /api/auth/authToken` (Authorization: Bearer xxx) | Success=true, 含UserCode |
| 4.2 | 无Token | `GET /api/auth/authToken` | Success=false |
| 4.3 | 过期Token | 使用过期的token | Success=false |

## 5. 忘记密码

| # | 测试项 | 请求 | 期望 |
|---|--------|------|------|
| 5.1 | 发送验证码 | `POST /api/auth/forgot_password/send_code {"Email":"xxx@xxx.com"}` | 已注册则Success=true |
| 5.2 | 未注册邮箱 | `POST /api/auth/forgot_password/send_code {"Email":"nope@x.com"}` | Success=false |
| 5.3 | 重置密码 | `POST /api/auth/forgot_password/reset {"Email":..,"Code":..,"NewPassword":..}` | Success=true |
| 5.4 | 错误验证码 | 同上但Code错误 | Success=false |

## 6. 数据同步 - 上传

| # | 测试项 | 请求 | 期望 |
|---|--------|------|------|
| 6.1 | 采集数据上传(新增) | `POST /api/dataSync/collection/upload` {Records:[{UId,Version:1,...,Packets:[...]}]} | Success=true, NewCount=1 |
| 6.2 | 采集数据上传(更新) | 同UId, Version:2 | UpdatedCount=1 |
| 6.3 | 采集数据上传(跳过) | 同UId, Version:1 (≤服务端) | SkippedCount=1 |
| 6.4 | 原始数据上传 | `POST /api/dataSync/rawCollection/upload` 含RawData(base64) | Success=true |
| 6.5 | 巡检数据上传 | `POST /api/dataSync/inspection/upload` 含Points→Packets三级 | Success=true, NewCount≥1 |
| 6.6 | 巡检大照片上传 (2026-04-16) | inspection/upload含1.5MB Photo(base64) | Success=true, ErrorCount=0 |
| 6.7 | 空Records上传 | upload {Records:[]} | Success=true, TotalCount=0 |
| 6.8 | 缺少UId | upload {Records:[{Version:1}]} (无UId) | ErrorCount=1 |
| 6.9 | 无Token上传 | 同上无Authorization | 401 |
| 6.10 | 删除记录上传 | `POST /api/dataSync/deletedRecords/upload` {Records:[{TableName,RecordUid}]} | Success=true |
| 6.11 | 删除不存在记录 | deletedRecords/upload 不存在的UId | Success=true (幂等) |
| 6.12 | 通知删除 | `POST /api/dataSync/notifyDeletions` {Uids:["uid1"]} | Success=true |

## 7. 数据同步 - 下载

| # | 测试项 | 请求 | 期望 |
|---|--------|------|------|
| 7.1 | 采集记录下载 | `POST /api/dataSync/collectionRecords/download` {} | Success=true, Data=array |
| 7.2 | 采集包下载 | `POST /api/dataSync/collectionPackets/download` {} | Success=true |
| 7.3 | 原始采集记录下载 | `POST /api/dataSync/rawCollectionRecords/download` {} | Success=true |
| 7.4 | 原始采集包下载 | `POST /api/dataSync/rawCollectionPackets/download` {} | Success=true |
| 7.5 | 巡检记录下载 | `POST /api/dataSync/inspectionRecords/download` {} | Success=true |
| 7.6 | 巡检测点下载 | `POST /api/dataSync/inspectionPoints/download` {} | Success=true |
| 7.7 | 巡检包下载 | `POST /api/dataSync/inspectionPackets/download` {} | Success=true |
| 7.8 | 增量下载 | download {LastSyncTime:"2026-04-16T00:00:00"} | 只返回此时间后的数据 |
| 7.9 | PageSize限制 (2026-04-16) | download {PageSize:1000} | 实际最多返回500条 |
| 7.10 | HasMore分页 | 数据>PageSize时 | HasMore=true, LastRecordTime非空 |
| 7.11 | 删除记录下载 | `POST /api/dataSync/deletedRecords/download` | Success=true, Data=[] |
| 7.12 | 获取已删除ID | `POST /api/dataSync/getDeletedIds` | success=true, data.uids=array |

## 8. 配置包下载

| # | 测试项 | 请求 | 期望 |
|---|--------|------|------|
| 8.1 | 获取配置列表 (2026-04-16) | `GET /api/settingConfig/getConfigs` | success=true, data不含PrivacyPolicyVersion |
| 8.2 | 隐私政策版本 | `GET /api/settingConfig/version` | Success=true, Version=x.x.x |
| 8.3 | 下载配置文件 | `GET /api/settingConfig/download/<uid>` | 返回JSON文件内容 |

## 9. 管理后台

| # | 测试项 | 操作 | 期望 |
|---|--------|------|------|
| 9.1 | 登录管理后台 | 浏览器访问 /login, 输入 adminlt/admin123 | 进入仪表盘 |
| 9.2 | 品牌名称 (2026-04-16) | 检查登录页、侧边栏、标题 | 显示"Meter Helper"而非"LTControl" |
| 9.3 | 中英文切换 (2026-04-16) | 点击右上角语言切换按钮 | 界面文字切换(按钮在topbar) |
| 9.4 | 软件版本信息 (2026-04-16) | 查看仪表盘首页 | 显示Meter Helper v1.0.0及Build日期 |
| 9.5 | 用户管理 | 进入用户管理页 | 显示用户列表 |
| 9.6 | 系统设置 | 进入邮箱设置页 | 显示SMTP配置表单,默认发件人名Meter Helper |

## 10. 手机端关键流程

| # | 测试项 | 操作 | 期望 |
|---|--------|------|------|
| 10.1 | 登录(账号) | 输入账号+密码 | 登录成功, userCode=账号 |
| 10.2 | 登录(邮箱) (2026-04-16) | 输入邮箱+密码 | 登录成功, userCode=账号(非邮箱) |
| 10.3 | 注册 | 填写各字段注册 | 注册成功 |
| 10.4 | 忘记密码 | 输入邮箱→发送验证码→重置 | 密码重置成功 |
| 10.5 | 数据同步 | 采集数据→同步上传 | 上传成功，管理后台可见 |
| 10.6 | 多语言 | 切换语言→检查登录/注册页 | 文字正确切换 |
| 10.7 | 配置包下载 (2026-04-16) | 个人中心→配置包下载 | 不显示隐私政策版本 |

## 自动化测试脚本

```bash
#!/bin/bash
SERVER="${1:-http://8.136.101.9}"
PASS=0; FAIL=0

check() {
    local name="$1" expected="$2" actual="$3"
    if echo "$actual" | grep -q "$expected"; then
        echo "  ✓ $name"; ((PASS++))
    else
        echo "  ✗ $name (expected: $expected, got: $actual)"; ((FAIL++))
    fi
}

echo "Testing $SERVER"

# 1. Connectivity
check "Homepage" "200" "$(curl -s -o /dev/null -w '%{http_code}' $SERVER/)"
check "Login page" "200" "$(curl -s -o /dev/null -w '%{http_code}' $SERVER/login)"
check "Verify" "success" "$(curl -s $SERVER/api/verifyServer/verify)"

# 2. Login
LOGIN=$(curl -s -X POST $SERVER/api/auth/login -H 'Content-Type: application/json' -d '{"UserCode":"adminlt","UserPwd":"admin123"}')
check "Account login" "Success" "$LOGIN"
check "Login returns UserCode" "UserCode" "$LOGIN"

# 2.6 Email login returns account name
EMAIL_LOGIN=$(curl -s -X POST $SERVER/api/auth/login -H 'Content-Type: application/json' -d '{"UserCode":"admin@ltcontrol.com","UserPwd":"admin123"}')
echo "$EMAIL_LOGIN" | python3 -c "import sys,json; d=json.load(sys.stdin); uc=d.get('UserCode',''); print('  ✓ Email login returns account' if uc and '@' not in uc else '  ✗ Email login returns account (got: '+uc+')')"

check "Wrong password" "false" "$(curl -s -X POST $SERVER/api/auth/login -H 'Content-Type: application/json' -d '{"UserCode":"adminlt","UserPwd":"wrong"}')"

# 3. Register
TS=$(date +%s)
check "Register" "Success" "$(curl -s -X POST $SERVER/api/auth/register -H 'Content-Type: application/json' -d "{\"UserCode\":\"test$TS\",\"UserName\":\"Test\",\"UserPwd\":\"test123456\"}")"

# 8. Config - no privacy in getConfigs
CONFIGS=$(curl -s $SERVER/api/settingConfig/getConfigs)
echo "$CONFIGS" | python3 -c "import sys,json; d=json.load(sys.stdin); items=[x for x in d.get('data',[]) if x.get('Code')=='PrivacyPolicyVersion']; print('  ✓ getConfigs excludes privacy' if len(items)==0 else '  ✗ getConfigs includes privacy')"

# 6. Data Sync (upload + download)
TOKEN=$(echo "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('Token',''))")
AUTH="Authorization: Bearer $TOKEN"

# Upload collection
check "Collection upload" "Success" "$(curl -s -X POST $SERVER/api/dataSync/collection/upload -H 'Content-Type: application/json' -H "$AUTH" -d '{"Records":[],"DeviceId":"test"}')"

# Upload inspection (empty)
check "Inspection upload" "Success" "$(curl -s -X POST $SERVER/api/dataSync/inspection/upload -H 'Content-Type: application/json' -H "$AUTH" -d '{"Records":[],"DeviceId":"test"}')"

# Upload raw collection
check "RawCollection upload" "Success" "$(curl -s -X POST $SERVER/api/dataSync/rawCollection/upload -H 'Content-Type: application/json' -H "$AUTH" -d '{"Records":[],"DeviceId":"test"}')"

# Download endpoints
for EP in collectionRecords collectionPackets rawCollectionRecords rawCollectionPackets inspectionRecords inspectionPoints inspectionPackets deletedRecords; do
  check "Download $EP" "Success" "$(curl -s -X POST $SERVER/api/dataSync/$EP/download -H 'Content-Type: application/json' -H "$AUTH" -d '{}')"
done

# getDeletedIds
check "getDeletedIds" "success" "$(curl -s -X POST $SERVER/api/dataSync/getDeletedIds -H 'Content-Type: application/json' -H "$AUTH" -d '{}')"

# notifyDeletions
check "notifyDeletions" "Success" "$(curl -s -X POST $SERVER/api/dataSync/notifyDeletions -H 'Content-Type: application/json' -H "$AUTH" -d '{"Uids":[]}')"

# deletedRecords upload
check "DeletedRecords upload" "Success" "$(curl -s -X POST $SERVER/api/dataSync/deletedRecords/upload -H 'Content-Type: application/json' -H "$AUTH" -d '{"Records":[],"DeviceId":"test"}')"

# 9. Branding
check "Login branding" "Meter Helper" "$(curl -s $SERVER/login)"

echo ""
echo "Results: $PASS passed, $FAIL failed"
```
