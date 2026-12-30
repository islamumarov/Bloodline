<div align="center">

<img src="assets/logo.svg" width="150" alt="Bloodline logo: a drop of blood with a commit graph inside">

# Bloodline

**A fast desktop Git client, written in [Blood](https://github.com/anomalyco/blood) and drawn on the GPU.**

![Platform: macOS 15+](https://img.shields.io/badge/macOS_15+-Apple_Silicon-18181b?style=flat-square)
![Blood 0.0.25](https://img.shields.io/badge/Blood-0.0.25-dc2626?style=flat-square)
![Status: early](https://img.shields.io/badge/status-early-fbbf24?style=flat-square)

<img src="assets/history.png" width="900" alt="The main window: branches on the left, the commit graph on the right, and the picked commit's files and message below">

</div>

Bloodline starts from the everyday parts of a Git client. The goal is what comes after them: our own diff view, with AI features.

> [!NOTE]
> Bloodline is at an early stage. Browsing, committing, branches, merges, stashes, fetch, pull and push work, but few people have used them yet, so try it on a repository you can afford to lose.

## What works today

- **Commit graph.** Every branch, tag and remote in one history, with coloured lines and labels.
- **Sidebar.** Branches, remotes, tags and stashes in groups that fold. Names with a `/`, such as `features/login`, are in folders. Click a branch to jump to its commit.
- **Search.** Filter by message, author or the start of a commit id as you type.
- **Commit details.** The changed files, renames included, and the full message.
- **Diffs.** One column or side by side, with coloured code and changed words marked. Click and Shift-click select lines, Cmd-C copies them.
- **Diffs side by side.** Double-click a file to open its diff in a window of its own, as many as you like. The window of a file you are working on follows your edits.
- **Live refresh.** Commits and branches made in a terminal or an editor show up by themselves.
- **Resizable layout.** Drag the gaps between the panels.

<div align="center">
<img src="assets/search.png" width="900" alt="Searching for the word map leaves 4 of 23 commits">
</div>

## The working tree

The first row above the history, "Working tree: 3 changed", opens it.

- **Two lists.** Staged files and other changes, each file with its own diff. A file changed in both is in both.
- **Staging.** Stage or unstage a file, a whole list or a single hunk.
- **Discarding.** Puts a file back to its staged version, or to the last commit. It asks first, and untracked files are never deleted.
- **Commit box.** Several lines, with selection and undo. The message stays while you look at other commits, and clears only once the commit is made.
- **Amend.** Fills in the last message. It is off, with the reason shown, when the commit is already on the upstream branch.
- **Open in your editor.** Edit opens the file on screen in the Mac's default text editor.
- **Clear failures.** When Git or a hook refuses, you see the command and what it said, with a button to copy it.

## Branches, merges and stashes

- **Branches.** Create one at any commit, switch, merge and delete. Deleting a branch with unmerged commits asks first.
- **Conflicts.** A bar at the top says what is unfinished and how many conflicts are left. Edit the file, mark it resolved, then continue, or abort. It also finishes a rebase you started in a terminal.
- **Stashes.** Save your changes with a message, new files too if you like. Apply, pop or drop them later.
- **Menus.** Right-click a commit, branch, stash or changed file. What can't be done right now is grey, and says why under the pointer.

## Fetch, pull and push

The buttons are at the top, next to how far your branch is ahead and behind.

- **Fetch.** Gets what is new. With several remotes, it asks which one.
- **Pull.** Fetches, then merges or rebases, whichever your Git settings say. Without a setting, it asks when both sides have new commits. It never overwrites a file that Git ignores.
- **Push.** Sends the current branch. The first push asks where to if there are several remotes, and the branch follows that one from then on. If the other side has commits you don't have, it offers to pull first. It never forces a push.
- **Cancel.** Ends a fetch or push that hangs. You can keep browsing and committing while one runs.
- **Signing in.** Uses the SSH keys and saved passwords that Git already uses. Bloodline has no password window: if Git needs one it doesn't have, you see Git's message.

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
- [x] Working tree: status, staging by file and hunk, committing
- [x] Creating, switching, merging and deleting branches, and stashing
- [x] Fetch, pull and push
- [ ] A proper `Bloodline.app` with settings and shortcuts
- [ ] Custom diffs with AI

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
