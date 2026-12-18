# 自托管 PlanTree 同步服务

服务端采用 Go 1.27.4 与 SQLite，内置 Web 管理后台（`/admin`）和标准 SMTP 邮箱验证服务。Compose 默认只在宿主机回环地址监听，数据库与加密密钥保存在 `plantree-data` 卷。

## 快速启动与管理后台

在 `server/` 目录复制 `.env.example` 为 `.env`，设置 `ADMIN_PASSWORD`（至少 8 位，包含字母/数字/符号中至少两种）：

```sh
cp .env.example .env
# 编辑 .env 设置 ADMIN_PASSWORD，如需局域网访问可设置 PLANTREE_BIND_HOST=0.0.0.0
docker compose up --build -d --wait
curl --fail http://127.0.0.1:8080/api/v1/health
```

启动后在浏览器打开 `http://127.0.0.1:8080/admin` 即可登录管理后台：
- **总览**：查看用户数、在线设备、任务总量、数据库大小，一键清理过期记录；
- **用户管理**：新建用户、重置密码（自动全端下线）、禁用/启用账号、查看与踢下线单个设备；
- **邮件与注册**：实时开关「开放注册」与「强制邮箱验证码注册」，配置标准 SMTP（支持 QQ/163/阿里云 465 隐式 TLS 与 Gmail/Outlook/Resend 587 STARTTLS，密码使用 AES-256-GCM 加密存储）并一键发送测试邮件；
- **系统与安全**：一键下载 SQLite 一致性热备快照、修改管理员密码。

如需通过命令行重置管理员或创建账户（密码从 stdin 传入）：

```bash
printf 'AdminNew123!' | docker compose exec -T plantree plantree-server set-admin admin
printf 'UserPass123!' | docker compose exec -T plantree plantree-server add-user my_plan
```

<a id="v3-upgrade"></a>

## 升级到 v3.0.0

**升级服务和启用账号的双树同步是两个步骤。** 服务首次启动会迁移数据库。已有账号可以继续使用原同步方式。某个账号确认启用双树同步后，只有支持新协议的客户端能继续同步这个账号。

1. 让每台设备完成同步，安排维护窗口。下载并验证 SQLite 一致性备份，另行妥善保存原 `.env`、数据卷中的密钥和旧版程序或镜像。备份应保存在卷外。[备份和恢复步骤](#保存和恢复服务器数据库)
2. 将服务端源码更新至 `v3.0.0`。在原 `server/` 目录沿用 Compose 项目名、配置和数据卷，运行 `docker compose up --build -d --wait`。保留原 HTTPS 域名、反向代理和端口映射。
3. 在主机上请求 `curl --fail http://127.0.0.1:8080/api/v1/health`，按实际端口调整。再从 HTTPS 入口核对同一路径。应看到 `status` 为 `ok`、`server_version` 为 `3.0.0`，以及 `capabilities.long_term_goals`、`capabilities.plan_history` 和 `capabilities.task_colors` 都为 `true`。确认旧账号的已有任务能正常同步。
4. 将同一账号的所有客户端更新至 V3 后，由用户从「设置 → 双树与计划历史」备份并确认启用。其余设备随后加入并核对草稿。[客户端步骤](../对外使用文档.md#sync-v3)

**需要回退时**，先暂停写入，另存当前库和新增数据，再停服。使用与旧版本匹配的升级前快照、配置和密钥，按恢复步骤执行 `rotate-sync-epoch` 后启动旧服务。旧程序无法打开新版服务数据库。恢复后设备和管理员需要重新登录，升级后新增的数据需要另行核对。

## 升级至 v2.0.6 使用任务色标

1. 从正在运行的服务下载 SQLite 热备，或使用下面的备份命令，并将备份留在数据卷之外。[备份与恢复](#保存和恢复服务器数据库)
2. 将服务端源码更新到 `v2.0.6`。在 `server/` 目录沿用现有 `.env` 与数据卷，执行 `docker compose up --build -d --wait`。服务启动时迁移同步库，保留已有任务、同步历史与批次回执。
3. 请求 `/api/v1/health`，确认 `capabilities.task_colors` 为 `true`。Windows 和 Android 客户端连接服务后即可编辑并同步任务色标。

旧版客户端仍可使用新版服务器。旧服务能同步未使用色标的工作区。带色标的工作区连到旧服务时会暂停同步并保留本地数据与待发修改。升级后重新同步即可继续处理。

## 对外提供 HTTPS 与反代限流

把同一台宿主机上的反向代理设为 `https://plan.example.com`，上游指向 `http://127.0.0.1:8080`，并在 `.env` 中设置 `TRUSTED_PROXY_CIDRS=127.0.0.1/32`（Docker 桥接反代可包含 `172.16.0.0/12`），服务端会自动提取真实访客 IP 进行限流：

```nginx
location /api/ {
  proxy_pass http://127.0.0.1:8080;
  proxy_http_version 1.1;
  proxy_set_header Connection "";
  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
  proxy_set_header X-Forwarded-Proto $scheme;
  proxy_buffering off;
  proxy_read_timeout 75s;
}

location /admin {
  proxy_pass http://127.0.0.1:8080;
  proxy_set_header Host $host;
  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
  proxy_set_header X-Forwarded-Proto $scheme;
}
```

## 保存和恢复服务器数据库

除了在 `/admin` 的「系统与安全」一键下载热备，也可通过命令行生成快照：

```sh
docker compose exec -T plantree plantree-server backup /data/plantree-backup-2026-12-02.sqlite
docker compose cp plantree:/data/plantree-backup-2026-12-02.sqlite ./plantree-backup-2026-12-02.sqlite
```

恢复到历史快照前，先停服务并替换卷内 `plantree.sqlite`（确保 `10001` 用户可读写），再执行 `docker compose run --rm --no-deps plantree rotate-sync-epoch`。该命令在一个事务内轮换同步世代、清除旧批次回执、吊销设备及管理员会话，并作废未使用的邮箱验证码。命令成功后再启动服务，客户端与管理员需重新登录。

服务端将新同步提交和 Push 回执限制为 24 MiB，给客户端的 32 MiB 响应上限留出余量。超限的 Push 会回滚并提示减少修改。如果是删除父任务产生的超限提交，可先分批解除部分直属子任务的挂载，再重试删除。新上限只检查新写入的数据。升级前可对 SQLite 备份以只读方式检查旧历史的体积，命中后保留备份和完整日志再单独处理。

```sql
SELECT seq, length(CAST(commit_json AS BLOB)) AS bytes
FROM sync_commits
WHERE length(CAST(commit_json AS BLOB)) > 25165824;
```

## 开发和验证

```sh
go vet ./...
go test -race ./...
docker compose config -q
docker compose up --build -d --wait
```
