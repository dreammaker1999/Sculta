# 上游同步流程（upstream → Sculta）

本仓库是 [`wrong-nebula/sculta`](https://github.com/wrong-nebula/sculta) 的下游分支：Rust 核心实现
（`crates/`、`grammar/`、`wasm/`、`assets/` 等）与上游保持一致，差异**只**在绑定层与构建配置：

| 本地改动 | 说明 |
| --- | --- |
| 删除 `sandbox/sculta.py` | 上游的 Python 绑定（零依赖 CLI wrapper） |
| 新增 `julia/` | 等价的 Julia 绑定（`Project.toml` + `src/Sculta.jl` + `test/runtests.jl`） |
| 文档段落 | `README.md`、`llms.txt`、`docs/README.md`、`docs/reference/cli.md`、`docs/how-to/connect-ai-agents.md`、`docs/how-to/deploy-http-server.md` 中把 Python sandbox 描述改为 Julia |
| CI / 发布 | `.github/workflows/ci.yml` 新增 `julia-binding` job；`.github/workflows/server-release.yml` 的离线 kit 打包 `julia/` 而不是 `sandbox/sculta.py` |

因此**不能**用上游快照整体覆盖本地工作树。同步时先拉取上游，再把上述绑定层改动重新应用并解决冲突。

## 基线

- 首次导入基线：`bdf85539a2b458ba50e2acd92ec8a15d3bbc048b`（`main`，2026-12-15）
- 之后每次同步都要在提交信息与本文件“同步记录”中写明所用的上游 SHA。

## 一次性配置：把上游加为独立 remote

```bash
git remote add upstream https://github.com/wrong-nebula/sculta.git
git remote -v          # 确认 origin = 团队仓库，upstream = 上游
```

`origin` 只用于推送团队仓库，`upstream` 只读，用于拉取。两者互不干扰。

## 同步步骤

### 1. 拉取上游最新 `main` 并固定 SHA

```bash
git fetch upstream main --tags
UPSTREAM_SHA=$(git rev-parse upstream/main)
echo "$UPSTREAM_SHA"      # 记下来，写进提交信息
git log -1 --oneline "$UPSTREAM_SHA"
```

### 2. 在独立分支上合并上游

```bash
git switch main && git pull --ff-only origin main
git switch -c sync/upstream-$(git rev-parse --short upstream/main)
git merge --no-ff --no-commit "$UPSTREAM_SHA"
```

冲突按下面的固定策略处理（只处理这些文件即可，核心代码不应有冲突）：

| 冲突类型 | 处理方式 |
| --- | --- |
| `sandbox/sculta.py` 被上游修改（modify/delete） | `git rm sandbox/sculta.py`，维持删除 |
| `julia/` 下文件（上游通常没有） | 保留本地版本 |
| `README.md`、`llms.txt`、`docs/*.md` 的绑定段落 | 保留本地的 Julia 描述，其余内容取上游 |
| `.github/workflows/ci.yml`、`server-release.yml` | 保留 `julia-binding` job 与 `julia/` 打包改动，其余取上游 |

上游若新增了与绑定无关的文件或功能，直接接受上游版本即可。

### 3. 校验（必须全绿再提交）

```bash
# 核心实现可按上游要求构建与测试
cargo build --release -p sculta-cli
cargo test --locked --release -p sculta-core -p sculta-lang

# Julia 绑定：加载 + 主要接口
SCULTA_BIN="$PWD/target/release/sculta" \
  julia --project=julia -e 'using Pkg; Pkg.instantiate(); Pkg.test()'
```

如果上游改动了 CLI 参数或输出格式，先更新 `julia/src/Sculta.jl` 与
`julia/test/runtests.jl`，再重复本步骤；不允许让绑定静默返回错误值——
无法映射的接口必须抛出带上游诊断信息的异常。

### 4. 提交并推送

```bash
git add -A
git commit -m "sync: merge upstream bdf8553 (upstream $(git rev-parse --short $UPSTREAM_SHA))"
git push -u origin sync/upstream-$(git rev-parse --short upstream/main)
```

合并到团队 `main` 后，在下方“同步记录”追加一行。

## 可选：保持线性历史（rebase 方式）

如果希望团队 `main` 上始终是“上游快照 + 一个绑定层提交”，可以改用 rebase：

```bash
git fetch upstream main --tags
git switch -c sync/upstream-rebase main
git rebase --onto upstream/main bdf85539a2b458ba50e2acd92ec8a15d3bbc048b main
```

rebase 时同样按上表策略解决冲突（删除的 `sandbox/sculta.py` 若上游有更新会再次出现，需再次 `git rm`），
然后执行第 3 步校验。两种方式二选一，不要混用，避免历史分叉。

## 同步记录

| 日期 | 上游 SHA | 方式 | 备注 |
| --- | --- | --- | --- |
| 2026-12-20 | `bdf85539a2b458ba50e2acd92ec8a15d3bbc048b` | 初始导入 | 删除 `sandbox/sculta.py`，新增 Julia 绑定 |
