# RAG3

基于 RAG 的学术知识引擎：上传专业文献，通过语义检索 + 大模型生成，获得精准、可溯源的学术问答。

- 项目代码与详细文档：[`project/`](./project)（见 [project/README.md](./project/README.md)）
- 技术栈：React 18 + TypeScript + Vite + TailwindCSS / FastAPI + SQLAlchemy + Chroma
- `backend/experiment/` 内含切片与检索参数的单变量实验脚本与结果数据
- 生产部署（云服务器 + Docker Compose + HTTPS）：见 [`project/deploy/DEPLOY.md`](./project/deploy/DEPLOY.md)
