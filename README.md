# SolutionLTControl

mysql -u root -N -e "USE ltcontrol; SELECT table_name, table_rows FROM information_schema.tables WHERE table_schema = 'ltcontrol' AND table_rows > 0;"


已经帮你连上了。

原因是：服务器 MySQL 正常运行，但之前只监听：

```text
127.0.0.1:3306
```

所以外部访问 `8.136.101.9:3306` 会被服务器主动拒绝。你打开云端 3306 端口还不够，MySQL 自己也必须监听公网网卡。

我已处理：

```text
MySQL bind-address: 127.0.0.1 -> 0.0.0.0
MySQL 服务已重启
3306 当前已可从本机访问
已授权 ltcontrol 用户允许当前电脑公网 IP 223.73.212.177 登录
业务服务 ltcontrol 仍为 active
```

本机连接验证成功：

```text
mysql_version: 8.0.46-0ubuntu0.24.04.3
db_name: ltcontrol
login_user: ltcontrol@223.73.212.177
table_count: 42
```

你现在在当前电脑可以这样连接：

```bash
/usr/local/mysql/bin/mysql -h 8.136.101.9 -P 3306 -u ltcontrol -p ltcontrol
```

输入服务器 `/opt/ltcontrol/.env` 里的 `DB_PASSWORD` 即可。

我也留了配置备份：

```text
/etc/mysql/mysql.conf.d/mysqld.cnf.bak.20260708_210121
```

注意：我只授权了当前电脑公网 IP。如果你换网络、换宽带、开关代理后公网 IP 变了，可能会变成 `Access denied`，那时需要给新的 IP 再加一次 MySQL 授权。安全组最好也限制成 `223.73.212.177/32`，不要长期对 `0.0.0.0/0` 开 3306。






#### 介绍
{**以下是 Gitee 平台说明，您可以替换此简介**
Gitee 是 OSCHINA 推出的基于 Git 的代码托管平台（同时支持 SVN）。专为开发者提供稳定、高效、安全的云端软件开发协作平台
无论是个人、团队、或是企业，都能够用 Gitee 实现代码托管、项目管理、协作开发。企业项目请看 [https://gitee.com/enterprises](https://gitee.com/enterprises)}

#### 软件架构
软件架构说明


#### 安装教程

1.  xxxx
2.  xxxx
3.  xxxx

#### 使用说明

1.  xxxx
2.  xxxx
3.  xxxx

#### 参与贡献

1.  Fork 本仓库
2.  新建 Feat_xxx 分支
3.  提交代码
4.  新建 Pull Request


#### 特技

1.  使用 Readme\_XXX.md 来支持不同的语言，例如 Readme\_en.md, Readme\_zh.md
2.  Gitee 官方博客 [blog.gitee.com](https://blog.gitee.com)
3.  你可以 [https://gitee.com/explore](https://gitee.com/explore) 这个地址来了解 Gitee 上的优秀开源项目
4.  [GVP](https://gitee.com/gvp) 全称是 Gitee 最有价值开源项目，是综合评定出的优秀开源项目
5.  Gitee 官方提供的使用手册 [https://gitee.com/help](https://gitee.com/help)
6.  Gitee 封面人物是一档用来展示 Gitee 会员风采的栏目 [https://gitee.com/gitee-stars/](https://gitee.com/gitee-stars/)
