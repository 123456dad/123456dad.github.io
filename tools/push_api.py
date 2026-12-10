#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 book-blog 的本地提交推送到 GitHub（走 REST API，不走 git 传输协议）。

为什么要这个脚本
----------------
沙箱 / 本机对 github.com 的 git 传输通道经常不可靠（`git push` 会挂住或超时），
但 api.github.com 一直是通的。这个脚本用 Git Data API 手工造 commit 再移动 ref，
效果等价于一次 fast-forward push。

凭据
----
调用 `git credential fill` 取令牌。全局 config 已把 github.com 的 helper 设为
`wincred`（Windows 凭据管理器里的 `git:https://github.com` 条目），所以取令牌
是**静默**的，不会弹 Git Credential Manager 的授权窗口。

用法
----
    python tools/push_api.py          # 推送当前 HEAD
前置条件：远端 master 必须正好是本地 HEAD 的父提交（脚本会校验，防止覆盖别人的提交）。
"""

from __future__ import annotations

import base64
import datetime
import json
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

REPO = "123456dad/123456dad.github.io"
BASE = f"https://api.github.com/repos/{REPO}"
WD = str(Path(__file__).resolve().parent.parent)


def git(*args: str, binary: bool = False):
    r = subprocess.run(["git", "-C", WD, *args], capture_output=True, check=True)
    return r.stdout if binary else r.stdout.decode("utf-8").strip()


def token() -> str:
    out = subprocess.run(
        ["git", "-C", WD, "credential", "fill"],
        input=b"protocol=https\nhost=github.com\n\n",
        capture_output=True, check=True,
        env={**__import__("os").environ, "GIT_TERMINAL_PROMPT": "0"},
    ).stdout.decode()
    for line in out.splitlines():
        if line.startswith("password="):
            return line.split("=", 1)[1]
    sys.exit("未取到凭据：请检查 `git config --global credential.https://github.com.helper`（应为 wincred）")


T = token()


def api(method: str, url: str, payload=None, tries: int = 4):
    data = json.dumps(payload).encode() if payload is not None else None
    last = None
    for k in range(tries):
        req = urllib.request.Request(url, data=data, method=method)
        req.add_header("Authorization", f"token {T}")
        req.add_header("Accept", "application/vnd.github+json")
        req.add_header("Content-Type", "application/json")
        req.add_header("User-Agent", "book-blog-push")
        try:
            with urllib.request.urlopen(req, timeout=90) as r:
                body = r.read().decode()
                return json.loads(body) if body else {}
        except urllib.error.HTTPError as e:
            body = e.read().decode()[:300]
            if e.code in (500, 502, 503, 504):
                last = f"HTTP {e.code}"
                time.sleep(2 * (k + 1))
                continue
            print("HTTP", e.code, body)
            raise
        except Exception as e:  # 连接被断
            last = repr(e)
            time.sleep(2 * (k + 1))
    raise SystemExit(f"请求连续失败：{url} ({last})")


head = git("rev-parse", "HEAD")
parent = git("rev-parse", "HEAD~1")
tree_local = git("rev-parse", "HEAD^{tree}")
msg = subprocess.run(["git", "-C", WD, "log", "-1", "--format=%B"],
                     capture_output=True, check=True).stdout.decode("utf-8").rstrip("\n")
# 注意：GitHub 造 commit 时消息**不带**结尾换行，而 git commit 写的是带换行的。
# 这一个字节的差别会让 sha 不同，所以下面推送完会用同样的字节在本地重建该提交对象，
# 再用 update-ref 把本地 master 指过去 —— 本地与远端就完全一致了。
an, ae, ad = (git("log", "-1", "--format=%an"), git("log", "-1", "--format=%ae"),
              git("log", "-1", "--format=%aI"))

print(f"本地 HEAD   {head}")
print(f"父提交      {parent}")
print(f"本地 tree   {tree_local}", flush=True)

ref = api("GET", f"{BASE}/git/ref/heads/master")
print(f"远端 master {ref['object']['sha']}")
if ref["object"]["sha"] != parent:
    sys.exit("远端已变化（不等于本地父提交），中止。先 git fetch/对齐再推。")

# ---- 解析 diff（含改名 R / 删除 D）
raw = subprocess.run(["git", "-C", WD, "-c", "core.quotePath=false", "diff",
                      "--name-status", "-M", "-z", parent, head],
                     capture_output=True, check=True).stdout.decode("utf-8")
parts = [p for p in raw.split("\0") if p]
todo, deleted, i = [], [], 0
while i < len(parts):
    code = parts[i][0]
    if code in ("R", "C"):
        old, new = parts[i + 1], parts[i + 2]
        if code == "R":
            deleted.append(old)
        todo.append(new)
        i += 3
    else:
        p = parts[i + 1]
        (deleted if code == "D" else todo).append(p)
        i += 2

base_tree = api("GET", f"{BASE}/git/commits/{parent}")["tree"]["sha"]
known = {e["sha"] for e in api("GET", f"{BASE}/git/trees/{base_tree}?recursive=1").get("tree", [])
         if e.get("type") == "blob"}
print(f"改动 {len(todo)} 个，删除/改名旧路径 {len(deleted)} 个；可复用 blob {len(known)} 个", flush=True)

entries = [{"path": p, "mode": "100644", "type": "blob", "sha": None} for p in deleted]
uploaded = reused = 0
for path in todo:
    sha = git("rev-parse", f"{head}:{path}")
    if sha in known:
        entries.append({"path": path, "mode": "100644", "type": "blob", "sha": sha})
        reused += 1
        continue
    blob = api("POST", f"{BASE}/git/blobs",
               {"content": base64.b64encode(git("show", f"{head}:{path}", binary=True)).decode(),
                "encoding": "base64"})
    entries.append({"path": path, "mode": "100644", "type": "blob", "sha": blob["sha"]})
    uploaded += 1
    if uploaded % 5 == 0:
        print(f"  上传 {uploaded} ...", flush=True)
print(f"复用 {reused} 个，新上传 {uploaded} 个", flush=True)

tree = api("POST", f"{BASE}/git/trees", {"base_tree": base_tree, "tree": entries})
print(f"新 tree     {tree['sha']}  {'OK' if tree['sha'] == tree_local else 'MISMATCH'}")
if tree["sha"] != tree_local:
    local = {line.split("\t", 1)[1]: line.split("\t", 1)[0].split()[2]
             for line in git("ls-tree", "-r", head).splitlines()}
    remote = {e["path"]: e["sha"] for e in
              api("GET", f"{BASE}/git/trees/{tree['sha']}?recursive=1").get("tree", [])
              if e.get("type") == "blob"}
    print("  只在远端:", list(set(remote) - set(local))[:6])
    print("  只在本地:", list(set(local) - set(remote))[:6])
    print("  内容不同:", [k for k in set(remote) & set(local) if remote[k] != local[k]][:6])
    sys.exit("tree 不一致，中止")

commit = api("POST", f"{BASE}/git/commits", {
    "message": msg, "tree": tree["sha"], "parents": [parent],
    "author": {"name": an, "email": ae, "date": ad},
    "committer": {"name": an, "email": ae, "date": ad}})
print(f"新 commit   {commit['sha']}")
api("PATCH", f"{BASE}/git/refs/heads/master", {"sha": commit["sha"], "force": False})
after = api("GET", f"{BASE}/git/ref/heads/master")["object"]["sha"]
print(f"远端 master 现为 {after}")
if after != commit["sha"]:
    sys.exit("PUSH_MISMATCH：远端 ref 未指向新提交")

# ---- 把远端那个 commit 对象在本地重建出来，并让本地 master 指过去
# API 生成的提交 = 同样字段 + 消息不带结尾换行，逐字节拼出来即可复现同一个 sha。
dt = datetime.datetime.fromisoformat(ad)          # 2026-12-11T01:25:24+08:00
off = dt.utcoffset() or datetime.timedelta(0)
minutes = int(off.total_seconds()) // 60
tz = f"{'+' if minutes >= 0 else '-'}{abs(minutes) // 60:02d}{abs(minutes) % 60:02d}"
epoch = str(int(dt.timestamp()))
obj = (f"tree {tree['sha']}\nparent {parent}\n"
       f"author {an} <{ae}> {epoch} {tz}\n"
       f"committer {an} <{ae}> {epoch} {tz}\n\n{msg}").encode("utf-8")
local_sha = subprocess.run(["git", "-C", WD, "hash-object", "-t", "commit", "-w", "--stdin"],
                           input=obj, capture_output=True, check=True).stdout.decode().strip()
if local_sha == commit["sha"]:
    subprocess.run(["git", "-C", WD, "update-ref", "refs/heads/master", local_sha, head], check=True)
    subprocess.run(["git", "-C", WD, "reset", "-q"], check=True)
    print(f"本地 master 已对齐远端 {local_sha[:7]}，工作区干净")
else:
    print(f"提示：本地重建 {local_sha[:7]} 与远端 {commit['sha'][:7]} 不同（时区/时间戳口径差异），"
          "不影响站点，下次推送脚本仍以远端 HEAD 为父提交。")
print(f"REMOTE_SHA={commit['sha']}")
