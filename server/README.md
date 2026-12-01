# 自托管 PlanTree 同步服务

服务端采用 Go 1.27.4 与 SQLite。Compose 默认只在宿主机回环地址监听，数据库和自动生成的签名密钥保存在 `plantree-data` 卷。正式客户端通过 HTTPS 连接。

## 启动并创建账户

在 `server/` 目录运行

```sh
docker compose up --build -d --wait
curl --fail http://127.0.0.1:8080/api/v1/health
```

开放注册默认关闭。可由管理员创建账户，以下命令在 Bash 中读取密码并通过标准输入发送到容器。

```bash
read -rsp 'PlanTree password: ' PLANTREE_PASSWORD
printf '\n'
printf '%s' "$PLANTREE_PASSWORD" | docker compose exec -T plantree plantree-server add-user my_plan
unset PLANTREE_PASSWORD
```

也可将 `.env.example` 复制为 `.env`，设置 `ALLOW_REGISTRATION=true` 并运行 `docker compose up -d`，让用户从客户端注册。修改宿主机端口使用 `PLANTREE_PORT`。服务使用容器内固定的 8080 端口。

## 对外提供 HTTPS

把同一台宿主机上的反向代理设为 `https://plan.example.com`，上游指向 `http://127.0.0.1:8080`。下面是 Nginx 中 `/api/` 路径的代理配置，放在已经配置证书的 HTTPS 虚拟主机下。

```nginx
location /api/ {
  proxy_pass http://127.0.0.1:8080;
  proxy_http_version 1.1;
  proxy_set_header Connection "";
  proxy_buffering off;
  proxy_read_timeout 75s;
}
```

服务端使用实际连接地址做基础限流。若多个账号共用同一个代理地址，请在代理入口按实际访客 IP 另行设置限流。保持 8080 仅供本机或私网代理访问。直接运行 Go 二进制时可通过 `BIND_HOST`、`PORT`、`DATA_DIR`、`TLS_CERT_FILE` 与 `TLS_KEY_FILE` 配置原生 TLS。

## 保存和恢复服务器数据库

每日备份可以直接在运行中的容器内生成一致 SQLite 快照。文件名应唯一，命令会拒绝覆盖已有文件。

```sh
docker compose exec -T plantree plantree-server backup /data/plantree-backup-2026-12-02.sqlite
docker compose cp plantree:/data/plantree-backup-2026-12-02.sqlite ./plantree-backup-2026-12-02.sqlite
```

将快照存放到有访问控制的独立位置。备份含账号密码哈希、会话和任务。若希望重部署后保留已发放访问令牌，也应在独立密钥备份中保存数据卷内的 `jwt-secret`，或安全保存部署时提供的 `JWT_SECRET`。`docker compose down` 保留数据卷。

恢复到更早的快照时，先停服务并另存当前数据卷，向新卷写入恢复后的 `plantree.sqlite`，确保 10001 用户可访问。重新对外提供服务前，通过 `docker compose run --rm --no-deps plantree rotate-sync-epoch` 更新同步世代并吊销快照中的设备会话。客户端重新登录后从权威数据恢复同步。恢复流程应在独立卷演练后再用于正在服务的实例。

## 开发和验证

```sh
go vet ./...
go test -race ./...
docker compose config -q
docker compose up --build -d --wait
```

协议从 `/api/v1/health` 返回 `sync_epoch`。Push 使用 Bearer access token、服务器世代 `epoch` 和设备身份，重试保留原始批次 ID 和请求。Pull 从游标 `0` 重放按事务分页的提交日志，每页返回 `commits`、`next_seq`、`has_more`、`epoch`。`sync_reset_required` 表示服务器已换世代，客户端应先保存待发修改，再重新取得基线。SSE 只发送拉取提示，客户端应继续支持普通 Pull。
