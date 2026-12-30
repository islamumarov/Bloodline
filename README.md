<div align="center">

<img src="assets/logo.svg" width="150" alt="Bloodline logo: a drop of blood with a commit graph inside">

# Bloodline

**A fast desktop Git client, written in [Blood](https://github.com/anomalyco/blood) and drawn on the GPU.**

![Platform: macOS 15+](https://img.shields.io/badge/macOS_15+-Apple_Silicon-18181b?style=flat-square)
![Blood 0.0.25](https://img.shields.io/badge/Blood-0.0.25-dc2626?style=flat-square)
![Status: early](https://img.shields.io/badge/status-early-fbbf24?style=flat-square)

<img src="assets/history.jpg" width="900" alt="The main window: branches on the left, the commit graph on the right, and the picked commit's file, message and diff below">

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
- **Start screen.** Lists the repositories you opened last. Click the repository's name at the top left to get there and open another one.
- **Settings.** Choose the look, the editor that Edit opens, and which Git to run. Panel sizes and the window size are remembered.

<div align="center">
<img src="assets/search.jpg" width="900" alt="Searching for the word ship leaves 5 of 18 commits">
</div>

## Two looks

Pick one in the settings, under Appearance. A click shows it right away, Save keeps it.

- **Classic.** Grey and compact, as in the other pictures. This is what you start with.
- **Vein.** Dark red with larger text. Commits are drops, and the line of the checked-out branch runs through the graph as a thick red vein. Push turns red and says how many commits it would send.

<div align="center">
<img src="assets/vein.jpg" width="900" alt="The Vein look: a thick red line for the checked-out branch, drops for commits, and a red button that says Push 5, over the working tree and a diff">
</div>

## The working tree

The first row above the history, "Working tree: 3 changed", opens it.

<div align="center">
<img src="assets/working-tree.jpg" width="900" alt="The working tree: staged and changed files, the commit box, and a diff with a Stage hunk button above each hunk">
</div>

- **Two lists.** Staged files and other changes, each file with its own diff. A file changed in both is in both.
- **Staging.** Stage or unstage a file, a whole list or a single hunk.
- **Discarding.** Puts a file back to its staged version, or to the last commit. It asks first, and untracked files are never deleted.
- **Commit box.** Several lines, with selection and undo. The message stays while you look at other commits, and clears only once the commit is made. Each repository keeps its own until you quit.
- **Amend.** Fills in the last message. It is off, with the reason shown, when the commit is already on the upstream branch.
- **Open in your editor.** Edit opens the file on screen in the Mac's default text editor, or in the one from the settings.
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
- **Cancel.** Ends a fetch or push that hangs. You can keep browsing and committing while one runs. Another repository can be opened once a push is done.
- **Signing in.** Uses the SSH keys and saved passwords that Git already uses. Bloodline has no password window: if Git needs one it doesn't have, you see Git's message.

## Built to stay smooth

The window never waits for Git. All Git work runs in the background, and history appears while the rest is still loading.

Measured on an 8-core Apple Silicon Mac with `scripts/speed.sh`, in a made-up repository of 5,000 commits unless it says otherwise:

| Measured | Result |
|---|---|
| First commits on screen | on the window's 2nd frame, about 0.25 s after the start |
| A saved file shows up as changed | after 121 to 131 ms |
| A diff of 1,000 lines, from the click | 34 to 49 ms, once 116 ms in nine runs |
| Typical frame while scrolling | 8.3 ms |
| Late frames while scrolling the history | 1.1% (an empty window: 1.0%) |
| 100,000 commits: all loaded | 1.3 to 2.2 s after the start |
| 100,000 commits: longest frame while scrolling or searching | 25 ms |

## Try it

You need macOS 15 or later on Apple Silicon, Git 2.40 or later, and [Blood](https://github.com/anomalyco/blood) 0.0.25. Blood is young and changes between versions, so use exactly that one.

```bash
scripts/bundle.sh
```

```bash
open build/Bloodline.app
```

The app is signed for the Mac it was built on only. To open a repository from the terminal:

```bash
build/Bloodline.app/Contents/MacOS/Bloodline path/to/a/repository
```

Without a path, it opens the repository you are in, or else the start screen.

## Shortcuts

| Keys | |
|---|---|
| ⌘O, ⌘, and ⌘/ | open a repository, settings, all shortcuts |
| ⌘F, ⌘R | search, refresh |
| ⌘1, ↑ and ↓ | the working tree, move through the list you clicked last |
| Space | stage or unstage the file on screen |
| ⌘↩ | commit |
| ⌘D, ⇧⌘D | unified or split diff, diff in a new window |
| ⌘C, ⌘E | copy the selected lines, edit the file |
| ⌘B, ⇧⌘S | new branch, stash |
| ⇧⌘F, ⇧⌘L, ⇧⌘P | fetch, pull, push |
| Esc | close a dialog |

## What it can't do

- Interactive rebase, blame, file history, submodules and LFS
- Solve conflicts for you. It lists them, and you edit the files in your own editor
- Force push, amend a commit that is already pushed, delete untracked files, or discard a single hunk
- Stage single lines. Whole hunks only
- Pull requests
- Show files over 256 MB
- Run on Linux or Windows, or in a light theme

## Roadmap

- [x] Commit graph, search, branches, tags and stashes
- [x] Diff view
- [x] Working tree: status, staging by file and hunk, committing
- [x] Creating, switching, merging and deleting branches, and stashing
- [x] Fetch, pull and push
- [x] A proper `Bloodline.app` with settings and shortcuts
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

Measure a repository, on a copy of it, with:

```bash
scripts/speed.sh path/to/a/repository
```

Add `Vein` at the end to measure it in that look.

After changing `assets/logo.svg`, make the app's icon again with `scripts/icon.sh`.
