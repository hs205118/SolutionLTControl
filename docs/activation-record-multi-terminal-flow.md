<!-- 修改时间：2026-05-31  修改原因：补充激活卡与激活记录管理的多终端协同操作流程，作为测试执行基线 -->

# 激活卡与激活记录管理 多终端协同流程报告

## 1. 目标与范围

本流程用于验证以下业务链路是否闭环：

1. 管理员创建激活卡类别并批量生成激活卡。
2. 用户端使用激活卡完成会员激活。
3. 系统写入激活记录并可在管理端查询。
4. 激活后数据上传权限放开；未激活时应被拦截。

## 2. 终端角色分工

### 终端 A（服务端运行终端）

- 角色：启动 Flask 服务，提供 API 与后台页面。
- 建议目录：LTControlServerPy。
- 核心命令：

```powershell
cd /d E:\Project\SolutionLTControl\LTControlServerPy
venv_win\Scripts\activate
python run.py
```

- 预期输出：监听地址可访问，例如 http://127.0.0.1:6688。

### 终端 B（管理员操作终端）

- 角色：管理员登录后台并创建激活卡。
- 可选方式：
1. 浏览器后台页面操作（推荐，贴近真实场景）。
2. API 直接调用（适合自动化和回归）。

- API 方式核心步骤：
1. 建立管理员会话（Cookie）。
2. 创建激活卡类别。
3. 批量生成激活卡并解析 csv_base64 获取明文卡号。
4. 查询激活卡列表确认状态。

### 终端 C（用户操作终端）

- 角色：普通用户登录、激活、上传数据。
- 核心步骤：
1. 注册并登录获取 JWT。
2. 激活前尝试上传，预期 403（MEMBERSHIP_REQUIRED）。
3. 使用终端 B 生成的明文激活卡调用激活接口。
4. 激活后再次上传，预期成功。

### 终端 D（验证终端，可与 B 合并）

- 角色：验证激活记录与状态变化。
- 核心步骤：
1. 管理员查询激活记录列表。
2. 校验记录中的用户、激活类型、天数、生效区间。
3. 校验激活卡状态从未使用变为已使用。

## 3. 终端协同时序

1. 终端 A 启动服务并保持运行。
2. 终端 C 创建普通用户并获取 Token。
3. 终端 C 先执行未激活上传，确认被拦截。
4. 终端 B 创建激活卡类别并生成 1 张激活卡。
5. 终端 B 将明文卡号传递给终端 C。
6. 终端 C 调用激活接口完成会员激活。
7. 终端 C 再次上传数据，确认成功。
8. 终端 D 查询激活记录与卡状态，确认链路闭环。

## 4. 接口与断言清单

### 管理员端

1. POST /login
2. POST /api/admin/membership/card-categories
3. POST /api/admin/membership/cards/generate
4. GET /api/admin/membership/cards
5. GET /api/admin/membership/records

### 用户端

1. POST /api/auth/register
2. POST /api/auth/login
3. POST /api/measurement/upload（激活前，预期 403）
4. POST /api/membership/activateCard
5. GET /api/membership/status
6. POST /api/measurement/upload（激活后，预期 200）

### 关键断言

1. 激活前上传返回 Code=MEMBERSHIP_REQUIRED。
2. 激活接口返回 Success=True，包含到期时间。
3. 记录接口中新增 activation_type=card 的记录。
4. 激活卡列表中对应卡号显示已使用。

## 5. 自动化测试映射

对应测试文件：LTControlServerPy/tests/test_membership_sync_workflow.py。

关键测试点：

1. test_no_membership_blocks_manual_upload
2. test_admin_can_create_category_and_generate_card
3. test_activate_card_success_and_status_active
4. test_activated_user_can_sync_manual_data
5. test_activated_user_can_sync_relay_data

## 6. 执行注意事项

1. 管理员接口依赖登录会话（不是 JWT）。
2. 用户接口依赖 Authorization: Bearer Token。
3. 激活卡明文只在生成时返回一次，数据库只存哈希。
4. 测试建议使用 SQLite 内存库，避免污染生产数据。

## 7. 故障记录模板

测试过程中每个问题记录：

1. 现象：接口、状态码、返回体。
2. 复现步骤：在哪个终端、何种输入。
3. 根因定位：文件、函数、条件分支。
4. 修复方案：修改点、回归范围。
5. 当前状态：已修复或待补充数据。
