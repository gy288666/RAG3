# 部署手册（路径 B：云服务器 + Docker + HTTPS）

目标拓扑：**单台云主机，三个容器**——`nginx`（前端静态 + API 反代 + HTTPS）→ `backend`（FastAPI/uvicorn）→ `mysql8`，模型调用出站到 SiliconFlow。向量库与上传文件挂载持久卷。

```
用户 ──HTTPS──▶ nginx :443 ─┬─ /          → 前端静态文件（构建进镜像）
                            └─ /api/      → backend:8000（SSE 无缓冲）
                                             └─▶ mysql:3306（数据卷）
                                             └─▶ /app/data（chroma + uploads 卷）
                                             └─▶ 出站：api.siliconflow.cn
```

## 0. 前置准备

- 云主机：2C2G 起，Ubuntu 22.04/24.04；国内节点需 ICP 备案，不想备案选香港/海外节点
- 域名一个，A 记录指向服务器 IP
- 安全组放行 80、443（**22 仅限你的 IP**）

## 1. 服务器初始化（约 5 分钟）

```bash
ssh root@<服务器IP>
curl -fsSL https://get.docker.com | sh        # Docker Engine + compose 插件
adduser --disabled-password deploy && usermod -aG docker deploy
```

## 2. 拉代码与配置（约 5 分钟）

```bash
su - deploy
git clone https://github.com/gy288666/RAG3.git && cd RAG3/project/deploy
cp .env.production.example .env.production
openssl rand -hex 32   # 生成两次，填入 SECRET_KEY 与 CONFIG_ENCRYPTION_KEY
vim .env.production    # 改掉全部 change-me；CONFIG_ENCRYPTION_KEY 设定后不可更改
```

## 3. 启动（约 3 分钟）

```bash
docker compose up -d --build
docker compose logs -f backend    # 看到「应用启动完成」即成功
curl -s http://127.0.0.1/api/health
```

此时用服务器 IP 就能访问 http://<IP> 并登录管理员账号。**先登录后台改掉初始密码，再继续签证书。**

## 4. 模型配置

登录 → 系统配置 → 依次填入 SiliconFlow 的 API Key 与三个模型（LLM / Embedding / Rerank）。Key 经 AES-256 加密入库，接口只回显掩码。保存后「运行监控」应有调用量数据。

## 5. HTTPS（约 10 分钟，含 DNS 生效等待）

```bash
# DNS A 记录已指向本机后：
vim nginx.conf                          # server_name 改为你的域名
docker compose up -d --force-recreate nginx
docker compose run --rm certbot certonly --webroot -w /var/www/certbot \
    -d rag.example.com --email you@example.com --agree-tos
docker compose run --rm certbot --nginx || true   # 备选：让 certbot 自动改写 443 配置
docker compose exec nginx nginx -s reload
```

证书 90 天有效，续期 crontab（`crontab -e`）：

```cron
0 3 * * 1 cd /home/deploy/RAG3/project/deploy && docker compose run --rm certbot renew && docker compose exec -T nginx nginx -s reload
```

## 6. 日常运维

**更新版本**：
```bash
git pull && docker compose up -d --build
```

**备份（crontab 每日 4 点）**：
```cron
0 4 * * * docker compose -f /home/deploy/RAG3/project/deploy/docker-compose.yml exec -T mysql sh -c 'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" rag_high | gzip' > /home/deploy/backup/rag_$(date +\%F).sql.gz && tar czf /home/deploy/backup/chroma_$(date +\%F).tgz /home/deploy/RAG3/project/deploy/backend-data
```
> 注意：`backend-data` 卷内同时有 chroma 与 uploads，向量化可由文档重传重建，但**数据库与向量库必须一起备份**才能保证一致性恢复。恢复：解压 tar 覆盖 `backend-data/`（docker compose down 状态下）+ `gunzip < rag_xxx.sql.gz | docker compose exec -T mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" rag_high'`。

**日志**：`docker compose logs -f backend`；调用/token 统计直接看「运行监控」页。

## 7. 安全清单（上线前逐项确认）

- [ ] `.env.production` 三个 change-me 全部替换；该文件绝不提交 git
- [ ] 管理员初始密码已修改
- [ ] HTTPS 生效，HTTP 301 跳转（certbot --nginx 自动配置）
- [ ] 服务器 SSH 改密钥登录、禁 root 密码
- [ ] 开放注册是否需要收紧（对外建议管理员关注册/邀请制，见 backend `auth` 路由）
- [ ] 模型 Key 用量告警：SiliconFlow 控制台设置余额提醒，防止公开服务被打爆额度
- [ ] `DEV_MOCK_AI=false`（compose 已强制）

## 8. 常见问题

| 现象 | 处理 |
|---|---|
| 流式回答卡住不逐字出 | 确认 nginx.conf 的 `proxy_buffering off` 生效；中间有 CDN/代理时同样要关其缓冲 |
| 上传 50MB 文件 413 | nginx `client_max_body_size` 已设 60m；若前面还有别的代理需同步调整 |
| 首次上传扫描版 PDF 很慢 | OCR 回退到 tesseract，属正常；批量扫描件建议错峰 |
| 后端起不来报数据库连接失败 | `docker compose ps` 看 mysql 是否 healthy；密码改动后需 `docker compose down -v` 清卷重建（会删数据，慎用） |
| 想换端口 8080 | 改 compose 中 nginx 的 ports 映射，安全组同步放行 |
