#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把笔记源目录（默认 D:/My_Desktop/书）同步成 MkDocs 站点，并刷新 mkdocs.yml 的 nav。

用法
----
    python tools/gen_site.py           # 同步 docs/ + 刷新 nav
    python tools/gen_site.py --check   # 只统计，不写文件

同步规则
--------
1. 每个笔记目录 -> docs/<slug>/
   - README.md 改名为 index.md（做该目录的首页）
   - 其余 *.md 原样复制，保留中文文件名（URL 由 MkDocs 自动百分号编码）
   - images/ 下的图片复制到 docs/<slug>/images/，跳过 _src/（那里面是自绘图的工程文件）
   - code/ 下的实测脚本与输出原样复制到 docs/<slug>/code/（笔记里 `code/xxx.py` 链接才不悬空）
2. 根目录的实验脚本（elf_*.sh / *.out.txt / pe_dll_lab.sh）复制到 docs/ 根，
   这样笔记里 `../elf_xxx.sh` 这类相对链接依然有效，访客也能直接下载脚本。
3. 跨目录链接中的目录名按 slug 重写（例如 ../RDMA杂谈笔记/ -> ../rdma/）。
4. 用 home/index.md 生成首页（替换 {{CARDS}} 等占位符），home/about.md 生成「关于」。
"""

from __future__ import annotations

import argparse
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = Path(r"D:/My_Desktop/书")
DOCS = ROOT / "docs"
IMG_EXT = {".png", ".jpg", ".jpeg", ".svg", ".webp", ".gif"}

# ---------------------------------------------------------------- 站点结构
# group: 导航一级（会渲染成顶部 tab）
# slug:  docs/ 下的目录名（纯 ASCII，URL 干净）
# src:   源目录名
# title: 显示名
# desc:  卡片副标题（篇数由脚本自动追加）
# icon:  Material Icon 名
SECTIONS = [
    dict(group="计算机系统", slug="prog-self-cultivation", src="程序员的自我修养笔记",
         title="程序员的自我修养", desc="链接、装载与库 · 全章换 x86-64 实测", icon="memory"),
    dict(group="计算机系统", slug="asm", src="汇编语言笔记",
         title="汇编语言", desc="王爽《汇编语言（第4版）》· 8086 主线 + x86-64 实测对照", icon="cpu-32-bit"),
    dict(group="计算机系统", slug="cod-riscv", src="计算机组成与设计笔记",
         title="计算机组成与设计", desc="硬件软件接口 · RISC-V 版", icon="cpu-64-bit"),
    dict(group="计算机系统", slug="noc", src="片上互连网络笔记",
         title="片上互连网络", desc="拓扑 / 路由 / 流控 / 路由器微架构", icon="transit-connection-variant"),
    dict(group="计算机系统", slug="cuda", src="CUDA",
         title="CUDA 与 GPU 架构", desc="十代架构 → 编程模型 → 性能优化", icon="expansion-card"),
    dict(group="计算机系统", slug="cuda-base", src="CUDA编程基础与实践笔记",
         title="CUDA 编程基础与实践", desc="樊哲勇 · 14 章 · 内存层次 / 原子函数 / 流 / 统一内存", icon="rocket-launch"),
    dict(group="编程语言", slug="cpp20", src="C++20高级编程笔记",
         title="C++20 高级编程", desc="Professional C++ 第 5 版 · 第 1–11 章", icon="code-tags"),
    dict(group="编程语言", slug="cpp-core", src="C++核心概念",
         title="C++ 核心概念", desc="类型系统专题 · 推导 / 转换 / 重载 / 组合 / 值类别，标准条款 + gcc 实测", icon="language-cpp"),
    dict(group="编程语言", slug="fluent-python", src="流畅的Python笔记",
         title="流畅的 Python", desc="Fluent Python 第 2 版", icon="language-python"),
    dict(group="编程语言", slug="eop", src="编程原本笔记",
         title="编程原本", desc="Elements of Programming · 代数结构 → 算法", icon="math-integral"),
    dict(group="编程语言", slug="cppreference", src="cppreference",
         title="cppreference 速查", desc="标识符与关键字，逐条对着标准核", icon="book-open-page-variant"),
    dict(group="数学", slug="math", src="数学笔记",
         title="数学笔记", desc="5 本教材 · 线性代数 / 概率论 / 微积分 / 统计学 / 群论 · 64 张原书插图", icon="math-compass",
         children=[
             dict(src="线性代数应该这样学笔记", slug="linear-algebra", title="线性代数应该这样学",
                  desc="Axler, *Linear Algebra Done Right* 4e · 定义定理中英对照"),
             dict(src="普林斯顿概率论读本笔记", slug="probability", title="普林斯顿概率论读本",
                  desc="Miller · 第 1–25 章 + 附录 A–D"),
             dict(src="斯图尔特微积分笔记", slug="calculus", title="斯图尔特微积分",
                  desc="Stewart 9e · 第 1–16 章"),
             dict(src="基础统计学笔记", slug="statistics", title="基础统计学",
                  desc="Triola 14e · 第 1–15 章 + 附录 A"),
             dict(src="群论彩图版笔记", slug="group-theory", title="群论彩图版",
                  desc="Carter, *Visual Group Theory* · 第 1–10 章"),
         ]),
    dict(group="AI 与大模型", slug="llm-components", src="LLM组件笔记",
         title="LLM 组件笔记", desc="分词器 / 位置编码 / 注意力 / FFN / MoE / Norm / 残差的算法形式", icon="puzzle"),
    dict(group="AI 与大模型", slug="llm-parallel", src="大模型并行训练笔记",
         title="大模型并行训练", desc="DP / TP / PP / SP / CP / EP 到底谁是谁", icon="brain"),
    dict(group="AI 与大模型", slug="inference-eng", src="Inference Engineering笔记",
         title="Inference Engineering", desc="推理的三层栈 · 从瓶颈判据到生产部署", icon="speedometer"),
    dict(group="AI 与大模型", slug="deepseek", src="DeepSeek笔记",
         title="DeepSeek 逐代模型笔记", desc="15 篇官方报告逐篇拆解 · LLM → V4.1-Flash", icon="magnify-scan"),
    dict(group="AI 与大模型", slug="llm-reports", src="大模型技术报告",
         title="大模型技术报告索引", desc="国产 52 + 海外 16 · 官方 arXiv 报告篇目/页数/演进",
         icon="file-pdf-box", count=68),
    dict(group="高性能网络", slug="rdma", src="RDMA杂谈笔记",
         title="RDMA 杂谈", desc="知乎专栏全文整理 · 从协议到 verbs", icon="lan-connect"),
    dict(group="高性能网络", slug="rdma-review", src="RDMA杂谈笔记（复习版）",
         title="RDMA 复习版", desc="按主题重排的六篇速通", icon="lightning-bolt"),
]

# 根目录要一并发布的实验脚本 / 日志：自动收集，以后新增脚本不用再改这里
LAB_FILES = sorted(
    p.name
    for p in SRC.iterdir()
    if p.is_file() and (p.suffix == ".sh" or p.name.endswith(".out.txt"))
)

NAV_BEGIN = "# === NAV BEGIN（由 tools/gen_site.py 生成，勿手改）==="
NAV_END = "# === NAV END ==="


# ---------------------------------------------------------------- 工具函数
def natural_key(p: Path):
    """按文件名开头的数字排序，没有数字的排在最后。"""
    m = re.match(r"(\d+)\.\s*(.*)", p.stem)
    if m:
        return (0, int(m.group(1)), p.stem)
    return (1, 0, p.stem)


def nav_label(p: Path) -> str:
    m = re.match(r"(\d+)\.\s*(.+)", p.stem)
    if m:
        return f"{m.group(1)} {m.group(2)}"
    return p.stem


def rewrite_links(text: str) -> str:
    """修正被搬动/改名后的链接，保证站内跳转不断。

    1. README.md -> index.md（本脚本会重命名它；含 ../README.md 回上一层目录首页）
    2. 跨目录链接里的源目录名换成 slug（含 children 子书的目录名 -> 子 slug）
    3. 指向目录的链接补成 index.md（MkDocs 只认具体文件）
    """
    text = re.sub(r"\]\((?:\./)?README\.md", "](index.md", text)
    text = re.sub(r"\]\(\.\./README\.md", "](../index.md", text)
    for s in SECTIONS:
        src, slug = re.escape(s["src"]), s["slug"]
        text = re.sub(rf"\]\(\.\./{src}/", f"](../{slug}/", text)
        text = re.sub(rf"\]\({src}/", f"]({slug}/", text)
        for c in s.get("children", []):
            csrc, cslug = re.escape(c["src"]), c["slug"]
            text = re.sub(rf"\]\(\.\./{csrc}/", f"](../{cslug}/", text)
            text = re.sub(rf"\]\({csrc}/README\.md", f"]({cslug}/index.md", text)
            text = re.sub(rf"\]\({csrc}/", f"]({cslug}/", text)
    for s in SECTIONS:
        slugs = [s["slug"]] + [f'{s["slug"]}/{c["slug"]}' for c in s.get("children", [])]
        for slug in slugs:
            text = re.sub(rf"\]\((\.\./)?{re.escape(slug)}/\)", rf"](\g<1>{slug}/index.md)", text)
    return text


def copy_md(src_file: Path, dst_dir: Path) -> Path:
    dst = dst_dir / ("index.md" if src_file.name.lower() == "readme.md" else src_file.name)
    dst.write_text(rewrite_links(src_file.read_text(encoding="utf-8")),
                   encoding="utf-8", newline="\n")
    return dst


def copy_images(src_dir: Path, dst_dir: Path) -> int:
    """复制 images/ 下的图片，跳过 _src/。返回复制张数。"""
    src_img = src_dir / "images"
    if not src_img.is_dir():
        return 0
    n = 0
    for f in src_img.rglob("*"):
        if not f.is_file() or f.suffix.lower() not in IMG_EXT:
            continue
        rel = f.relative_to(src_img)
        if rel.parts and rel.parts[0] == "_src":
            continue
        out = dst_dir / "images" / rel
        out.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(f, out)
        n += 1
    return n


def write_auto_index(section: dict, dst_dir: Path, md_files) -> None:
    """源目录没有 README.md 时，生成一个简单的目录页。"""
    items = [p for p in sorted(md_files, key=natural_key)]
    lines = [
        f"# {section['title']}",
        "",
        f"> {section['desc']}",
        "",
        f"## 目录（共 {len(items)} 篇）",
        "",
    ]
    for p in items:
        lines.append(f"- [{nav_label(p)}]({p.name})")
    (dst_dir / "index.md").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def count_chars(paths) -> int:
    total = 0
    for p in paths:
        t = p.read_text(encoding="utf-8", errors="ignore")
        total += len(re.sub(r"\s+", "", t))
    return total


# ---------------------------------------------------------------- 主流程
def build(check_only: bool = False) -> int:
    if not SRC.is_dir():
        print(f"× 找不到笔记源目录：{SRC}", file=sys.stderr)
        return 1

    if not check_only:
        if DOCS.exists():
            shutil.rmtree(DOCS)
        DOCS.mkdir(parents=True)
        (DOCS / "assets").mkdir()
        for name in ("extra.css", "extra.js", "mathjax.js", "favicon.svg"):
            shutil.copy2(ROOT / "theme" / name, DOCS / "assets" / name)

    per_section: list[tuple[dict, int, list[Path]]] = []
    total_images = 0

    def install_unit(unit_src: Path, unit_dst: Path, meta: dict) -> list[Path]:
        """把一个平铺的笔记目录（*.md + images/ + code/）装进 docs。支持 children 递归为多个子目录。"""
        nonlocal total_images
        mds = sorted([p for p in unit_src.glob("*.md")], key=natural_key)
        if not check_only:
            unit_dst.mkdir(parents=True, exist_ok=True)
            for f in mds:
                copy_md(f, unit_dst)
            if not any(p.name.lower() == "readme.md" for p in mds):
                write_auto_index(meta, unit_dst, mds)
            total_images += copy_images(unit_src, unit_dst)
            src_code = unit_src / "code"
            if src_code.is_dir():
                for f in src_code.rglob("*"):
                    if not f.is_file():
                        continue
                    out = unit_dst / "code" / f.relative_to(src_code)
                    out.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(f, out)
        return mds

    for s in SECTIONS:
        src_dir = SRC / s["src"]
        if not src_dir.is_dir():
            print(f"! 跳过缺失目录：{src_dir}", file=sys.stderr)
            per_section.append((s, 0, []))
            continue
        dst_dir = DOCS / s["slug"]
        md_files: list[Path] = []
        children = s.get("children") or []
        # 有 children 的套书：源目录本身只放总目录 README，各子书在子目录里各成一组
        md_files += install_unit(src_dir, dst_dir, s)
        for c in children:
            child_src = src_dir / c["src"]
            if not child_src.is_dir():
                print(f"! 跳过缺失子目录：{child_src}", file=sys.stderr)
                continue
            md_files += install_unit(child_src, dst_dir / c["slug"], c)
        chapter_count = sum(1 for p in md_files if p.name.lower() != "readme.md")
        per_section.append((s, chapter_count, md_files))

    # 实验脚本
    if not check_only:
        for name in LAB_FILES:
            f = SRC / name
            if f.is_file():
                shutil.copy2(f, DOCS / name)

    # 统计
    all_pages = [p for s, _, mds in per_section for p in mds]
    total_chapters = sum(c for _, c, _ in per_section)
    total_pages = len(all_pages)
    total_chars = count_chars(all_pages)
    total_words = f"{total_chars / 10000:.0f}"

    # ------------------------------------------------------------ 首页
    cards = []
    groups: list[str] = []
    for s, n, _ in per_section:
        if s["group"] not in groups:
            groups.append(s["group"])
    for g in groups:
        cards.append(f"### {g}\n\n<div class=\"grid cards\" markdown>\n")
        for s, n, _ in per_section:
            if s["group"] != g:
                continue
            cards.append(
                f"-   :material-{s['icon']}:{{ .lg .middle }} __{s['title']}__\n\n"
                f"    ---\n\n"
                f"    {s['desc']} · **{s.get('count', n)}** 篇\n\n"
                f"    [:octicons-arrow-right-24: 阅读]({s['slug']}/index.md)\n"
            )
        cards.append("\n</div>\n")
    cards_md = "\n".join(cards)

    tokens = {
        "{{CARDS}}": cards_md,
        "{{TOTAL_PAGES}}": str(total_pages),
        "{{TOTAL_CHAPTERS}}": str(total_chapters),
        "{{TOTAL_WORDS}}": total_words,
        "{{TOTAL_SECTIONS}}": str(len([s for s, _, _ in per_section if s])),
    }

    def expand(text: str) -> str:
        for k, v in tokens.items():
            text = text.replace(k, v)
        return text

    if not check_only:
        (DOCS / "index.md").write_text(
            expand((ROOT / "home" / "index.md").read_text(encoding="utf-8")),
            encoding="utf-8", newline="\n")
        (DOCS / "about.md").write_text(
            expand((ROOT / "home" / "about.md").read_text(encoding="utf-8")),
            encoding="utf-8", newline="\n")

    # ------------------------------------------------------------ nav
    lines = ["nav:", "  - 首页: index.md"]
    for g in groups:
        lines.append(f"  - {g}:")
        for s, n, _ in per_section:
            if s["group"] != g:
                continue
            lines.append(f"      - {s['title']}:")
            lines.append(f'          - 总览: "{s["slug"]}/index.md"')
            children = s.get("children") or []
            if children:
                for c in children:
                    csrc = SRC / s["src"] / c["src"]
                    lines.append(f"          - {c['title']}:")
                    lines.append(f'              - 总览: "{s["slug"]}/{c["slug"]}/index.md"')
                    for p in sorted(csrc.glob("*.md"), key=natural_key):
                        if p.name.lower() == "readme.md":
                            continue
                        lines.append(f'              - {nav_label(p)}: "{s["slug"]}/{c["slug"]}/{p.name}"')
                continue
            for p in sorted((SRC / s["src"]).glob("*.md"), key=natural_key):
                if p.name.lower() == "readme.md":
                    continue
                lines.append(f'          - {nav_label(p)}: "{s["slug"]}/{p.name}"')
    lines.append("  - 关于: about.md")
    nav_block = "\n".join(lines)

    if not check_only:
        cfg = (ROOT / "mkdocs.yml").read_text(encoding="utf-8")
        cfg = re.sub(rf"{re.escape(NAV_BEGIN)}.*?{re.escape(NAV_END)}",
                     f"{NAV_BEGIN}\n{nav_block}\n{NAV_END}", cfg, flags=re.S)
        (ROOT / "mkdocs.yml").write_text(cfg, encoding="utf-8", newline="\n")

    print(f"· 分类 {len(groups)} 个，笔记目录 {len(SECTIONS)} 个")
    print(f"· 页面 {total_pages} 篇（其中正文章节 {total_chapters} 篇），约 {total_words} 万字，{total_images} 张本地图片")
    for s, n, mds in per_section:
        print(f"    {s['slug']:<24} {n:>3} 篇  {s['title']}")
    return 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="只统计，不写文件")
    args = ap.parse_args()
    raise SystemExit(build(check_only=args.check))
