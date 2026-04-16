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
| 6.1 | 采集数据上传 | `POST /api/dataSync/collection/upload` (JWT) | Success=true, NewCount≥0 |
| 6.2 | 巡检数据上传 | `POST /api/dataSync/inspection/upload` (JWT) | Success=true, NewCount≥0 |
| 6.3 | 无Token上传 | 同上无Authorization | 401 |

## 7. 数据同步 - 下载

| # | 测试项 | 请求 | 期望 |
|---|--------|------|------|
| 7.1 | 采集记录下载 | `POST /api/dataSync/collectionRecords/download` (JWT) | Success=true, Data=[] |
| 7.2 | 巡检记录下载 | `POST /api/dataSync/inspectionRecords/download` (JWT) | Success=true, Data=[] |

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

# 9. Branding
check "Login branding" "Meter Helper" "$(curl -s $SERVER/login)"

echo ""
echo "Results: $PASS passed, $FAIL failed"
```
