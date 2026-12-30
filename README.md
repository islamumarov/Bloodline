<div align="center">

<img src="docs/images/logo.svg" width="150" alt="Bloodline logo: a drop of blood with a commit graph inside">

# Bloodline

**A fast desktop Git client, written in [Blood](https://github.com/anomalyco/blood) and drawn on the GPU.**

![Platform: macOS 15+](https://img.shields.io/badge/macOS_15+-Apple_Silicon-18181b?style=flat-square)
![Blood 0.0.25](https://img.shields.io/badge/Blood-0.0.25-dc2626?style=flat-square)
![Status: early, read-only](https://img.shields.io/badge/status-early,_read--only-fbbf24?style=flat-square)

<img src="docs/images/history.png" width="900" alt="The main window: branches on the left, the commit graph on the right, and the picked commit's files and message below">

</div>

Bloodline starts from the everyday parts of a Git client. The goal is what comes after them: our own diff view, with AI features.

> [!NOTE]
> Bloodline is at an early stage. Today it shows a repository and never changes it. Staging and committing are still to come.

## What works today

- **Commit graph.** Every branch, tag and remote in one history, with coloured lines and labels.
- **Sidebar.** Branches, remotes, tags and stashes in groups that fold. Click a branch to jump to its commit.
- **Search.** Filter by message, author or the start of a commit id as you type.
- **Commit details.** The changed files, renames included, and the full message.
- **Diffs.** One column or side by side, with coloured code and changed words marked. Click and Shift-click select lines, Cmd-C copies them.
- **Live refresh.** Commits and branches made in a terminal or an editor show up by themselves.
- **Resizable layout.** Drag the gaps between the panels.

<div align="center">
<img src="docs/images/search.png" width="900" alt="Searching for the word map leaves 4 of 23 commits">
</div>

## Built to stay smooth

The window never waits for Git. All Git work runs in the background, and history appears while the rest is still loading.

| Measured | Result |
|---|---|
| First commits on screen, in a repository with 4,688 | on the window's 2nd frame |
| Typical frame while scrolling | 8.3 ms |
| Late frames while scrolling | 0.8% (an empty window: 0.7%) |
| Searching 100,000 made-up commits | about 11 ms |

## Try it

You need macOS 15 or later on Apple Silicon, Git 2.40 or later, and [Blood](https://github.com/anomalyco/blood) 0.0.25. Blood is young and changes between versions, so use exactly that one.

```bash
blood build app --release -o build/bloodline
```

```bash
./build/bloodline path/to/a/repository
```

Without a path, it opens the repository you are in.

## Roadmap

- [x] Commit graph, search, branches, tags and stashes
- [x] Diff view
- [ ] Working tree: status, staging by file and hunk, committing
- [ ] Branches, merging, stashing, fetch, pull and push
- [ ] A proper `Bloodline.app` with settings and shortcuts
- [ ] Custom diffs with AI

The [design](docs/superpowers/specs/2026-12-29-bloodline-basics-design.md) and the [build plan](docs/superpowers/plans/2026-12-29-bloodline-basics.md) have the details.

## How it is put together

| Package | Job |
|---|---|
| [`core`](core) | Parses Git's output and lays out the graph. Can't touch files, processes or the network. |
| [`repo`](repo) | Runs your own `git`, so your configuration always applies. |
| [`app`](app) | The window, its state and the background work. |

Run all checks and tests with:

```bash
scripts/check.sh
```
