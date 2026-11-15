# 书 · 读书笔记（站点源码）

这个仓库是 <https://123456dad.github.io/> 的源码。内容来自本地笔记目录 `D:/My_Desktop/书`，
由 `tools/gen_site.py` 同步成 MkDocs 站点，GitHub Actions 构建后发布到 GitHub Pages。

## 目录

```
mkdocs.yml            站点配置（nav 由脚本生成，其余可手改）
requirements.txt      构建依赖（mkdocs-material + jieba 中文分词）
home/index.md         首页正文模板（含 {{CARDS}} 等占位符）
home/about.md         「关于」页正文模板
theme/extra.css       自定义样式
theme/mathjax.js      按需加载 MathJax 的小脚本
theme/favicon.svg     站点图标
tools/gen_site.py     同步脚本：笔记目录 -> docs/，并刷新 mkdocs.yml 的 nav
docs/                 【生成物】站点正文，不要在 docs/ 里直接改
.github/workflows/    GitHub Actions：push 到 master 即构建并部署
```

## 笔记是怎么搬进来的

`tools/gen_site.py` 做的事：

1. 每个笔记目录复制到 `docs/<slug>/`（`程序员的自我修养笔记` → `prog-self-cultivation`，URL 更干净）；
2. `README.md` 改名为 `index.md`，作为该目录首页；没有 README 的目录自动生成一个目录页；
3. 复制 `images/` 下的图片（跳过 `_src/`，那里面是自绘图的工程文件）；
4. 根目录的实验脚本（`elf_*.sh`、`*.out.txt`、`pe_dll_lab.sh`）复制到 `docs/` 根，
   这样笔记里 `../elf_xxx.sh` 的相对链接仍然有效，访客也能直接下载脚本复现实验；
5. 修正链接：`README.md` → `index.md`、跨目录链接按 slug 重写、指向目录的链接补 `index.md`；
6. 重新生成 `mkdocs.yml` 里 `NAV BEGIN` / `NAV END` 之间的 nav 块。

## 本地更新流程

改完 `D:/My_Desktop/书` 里的某篇笔记后：

```bash
cd /d/My_Desktop/book-blog
.venv/Scripts/python.exe tools/gen_site.py     # 同步笔记 -> docs/
.venv/Scripts/python.exe -m mkdocs serve       # 本地预览 http://127.0.0.1:8000
git add -A && git commit -m "更新：xxx"
git push
```

push 之后 GitHub Actions 会自动构建并发布，一两分钟后线上生效。

## 首次部署需要做的一次性设置

仓库 **Settings → Pages → Build and deployment → Source** 选 **GitHub Actions**
（不是 "Deploy from a branch"）。这是唯一需要手工点的地方，之后每次 push 都自动发布。

## 说明

- 书里的 PDF **不进仓库**，只发布 `.md` 与配图；
- `docs/` 是生成物，改动会在下次同步时被覆盖——要改内容请改 `D:/My_Desktop/书` 里的原文件；
- 中文搜索依赖 `jieba` 分词，`requirements.txt` 里已固定。
