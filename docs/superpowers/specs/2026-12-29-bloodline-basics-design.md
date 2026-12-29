# Bloodline: the basics

Design for phase 1. Written and approved 2026-12-29.

## What this is and why

Bloodline is a desktop Git client written in Blood, with its interface drawn on the GPU. It starts from the everyday parts of SmartGit.

The reason to build it is phase 2: our own diff view, in Blood style, with AI features. Phase 1 makes a client good enough to use every day and gives phase 2 a solid base. When a choice in phase 1 is close, pick the one that helps the diff view.

**Decided by the owner:** Blood, GPU-drawn UI, SmartGit basics first, then custom diffs with AI, the name Bloodline, and splitting Git work by job (see Approaches). Everything else here is a proposal, and the bigger calls are listed at the end.

## Goals

1. Do a normal day's Git work without leaving the app: look at history, stage, commit, switch branches, merge, sync, stash.
2. Never lose work or damage a repository.
3. Stay smooth. The window never waits for Git.
4. Hold diffs as structured data in memory, never as patch text.

## Not in phase 1

- AI features and custom diff styles (phase 2)
- Interactive rebase, blame, file history, submodule management, LFS screens
- A conflict editor. Conflicts are listed and can be marked resolved, but the editing happens in your own editor
- Force push, amending a commit that is already pushed, deleting untracked files, discarding single hunks
- Staging selected lines. Hunks only for now, though `core` works on sets of changed lines, so adding it later is interface work
- Pull requests and hosting services
- Linux and Windows releases, and a light theme

**It fails if** status is ever wrong, a click loses work without warning, or phase 2 has to rewrite the diff code.

## Constraints

- Blood 0.0.25 is pre-alpha and breaks between versions. Pin `toolchain: "0.0.25"` and upgrade only on purpose.
- macOS 15 or later on Apple Silicon, with Git 2.40 or later installed.
- The official `git` package only reads. Its README says it is missing multi-pack-index and reftable support. It doesn't say how it handles partial clones, use from several threads, or packs that arrive after a fetch.
- `v.canvas` draws at most 256 strokes, so each graph row gets its own small canvas.
- `ui.app.Shell` declares its windows, timers and file-descriptor wakes every turn. `watch` has no descriptor to wait on: it blocks until a batch arrives or a timeout passes.

## Approaches

| | Trade-off |
|---|---|
| 1. The `git` command for everything | Simplest, and always agrees with the terminal. Diffs arrive as text to parse back, and each call costs about 11 ms to start. |
| **2. Split by job (chosen)** | `git` answers anything that depends on configuration or changes the repository. Blood reads stored objects and computes diffs in memory. Two ways of reading have to stay in step. |
| 3. Blood for all reading | Most Blood code. Status would rest on an early package that isn't known to follow the user's Git configuration. |

Writing commits and network sync in Blood was dropped: months of work, with a risk of damaging repositories.

Option 2 won because stored objects never change once written, so reading them ourselves is low risk, and it gives phase 2 real file contents and structured hunks. Timed on four local repositories: status took 14 to 33 ms, and the full history of 4,688 commits took 48 ms.

## How it is put together

A workspace with three packages. The compiler limits what each may touch.

| Package | Job | Host access |
|---|---|---|
| `bloodline.core` | Parse `git` output, lay out the graph, build diffs, work out the result of staging hunks | None. `caps: []`, plus a check that no function in it declares `needs` |
| `bloodline.repo` | The `Repo` service, the `git` command layer, the object reader, the file watcher | Files, processes, clock |
| `bloodline` | Windows, state, drawing, background jobs, settings | What `ui` and `repo` need |

`Repo` is a Blood `service`. `Repo.Live` talks to a real repository, and `Repo.Memory` is scripted for interface tests. The UI only ever sees the service.

### Threads

- **Main thread:** the `ui.app.Runner` loop. No file, process or Git work happens here.
- **Read jobs:** status, refs and diffs. One job owns the object reader, so it is never shared.
- **Write lane:** local changes, one at a time, in order.
- **Network lane:** fetch and push, one at a time, with a Cancel button. A slow network never holds up staging or committing.
- **History job:** streams `git log` and hands over rows in batches of 1,000.
- **Watcher job:** loops on `watch.next_batch`.

Finished jobs put a result in a channel and write one byte to a pipe. The loop watches that pipe with `Shell.fd`, wakes, and takes the results. Every request carries a number, and the app ignores answers to requests that have since been replaced. Closing the window cancels all jobs, including network ones, except that a running local change is allowed to finish.

### Reading

- **Status:** `git --no-optional-locks status --porcelain=v2 --branch -z`. The flag keeps background refreshes from getting in the way of the user's own Git commands.
- **History:** `git log --branches --tags --remotes HEAD --topo-order -z` with a fixed format. Not `--all`, which would also draw the internal commits behind the newest stash. A repository with no commits yet skips this.
- **Refs and stashes:** `git for-each-ref`, and `git stash list -z` with a format.
- **File contents:** the object reader, using the blob ids that status and `git diff-tree` report. If an object is missing, reopen the reader once, then fall back to `git cat-file`. That covers new packs and partial clones.
- **Working files:** read from disk. If `git check-attr` or `core.autocrlf` shows that Git may convert the file, ask Git for the form it would store: copy the index to a temporary folder, run `git add` on that copy with `GIT_INDEX_FILE` and `GIT_OBJECT_DIRECTORY` pointing there, and read the resulting blob. Tested on three kinds of line-ending setup: the result was the same as a real `git add`, and the user's index and objects were untouched. Don't use `git hash-object --path` for this. It ignores what is already in the index and gave wrong line endings in the same test.

### Changing things

Every change runs the user's own `git`, so hooks, signing and credentials keep working.

- **Stage or unstage files:** `git add` and `git restore --staged`. Before the first commit, unstaging uses `git rm --cached`.
- **Stage or unstage hunks:** `core` works out the full new contents of the staged file, `git hash-object -w --stdin` stores it, and `git update-index --add --cacheinfo` points the index at it. No patch text is involved. Tested with a file that has no final newline. Before writing, check that the staged blob is still the one the diff was made from. If it isn't, refresh and ask the user to try again.
- **Commit and amend:** `git commit -F -`. Amend is switched off, with the reason shown, when the commit is already on the upstream branch. Pushing the result would need a force push.
- **Branches:** switch, create, and delete with `git branch -d`. Git refuses to delete an unmerged branch, and the app then asks before using `-D`.
- **Merge:** `git merge --no-edit`.
- **Discard a file:** `git restore`, which brings back the staged version. Staged changes are kept. Conflicted files can't be discarded.
- **Fetch, pull, push:** pull is `git fetch` in the network lane, then `git pull . <tracking ref>` in the write lane. The second part needs no network and still follows the user's pull settings (tested). If Git refuses because the branches diverged, ask whether to merge or rebase. A push with no upstream sets one, asking which remote if there are several. A rejected push explains why and offers to pull.
- **Stash:** save (with an option for untracked files), apply, pop and drop.
- **Unfinished merge or rebase:** a banner shows what is in progress, with Continue and Abort. Conflicted files get Open in editor and Mark resolved.

Ask before discarding a file, dropping a stash, force-deleting a branch or aborting.

Git runs with no terminal: `GIT_TERMINAL_PROMPT=0`, `GIT_EDITOR=true`, and `SSH_ASKPASS_REQUIRE=force` with an `SSH_ASKPASS` that always fails, so `ssh` can't sit waiting for an answer nobody sees. If a password is missing, show Git's own message.

An app started from Finder gets a minimal environment. At startup, read the full environment from the user's login shell and lay it over the app's own, so `PATH`, signing and SSH settings match the terminal. This took 0.85 seconds here, so do it in the background and hold only the first change until it is ready.

When a command fails, show the command and Git's output in a panel, with a copy button. Never replace Git's words with a vague message.

## Diffs

This is the part phase 2 builds on.

- A `FileDiff` holds both file contents, the kind of change, and hunks made of line ranges from the `diff` package.
- Unified and side-by-side views are both worked out from the same `FileDiff`.
- Every line has an address: file, the id of that version's contents, and line number. Selecting and staging use addresses. In phase 2, AI notes attach to them too. Because the address names an exact version, a note can never silently point at the wrong line. If phase 2 wants notes to follow later edits, it can diff the two versions to find the new line.
- Changed words inside a line are marked. The `diff` package works on whole lines, so `core` splits paired lines into words itself.
- Colouring uses `syntax`. Languages it doesn't list, such as C#, Go and Java, get its generic colouring.
- Files over 2 MB or 50,000 lines show a "Load anyway" button. Binary files show their sizes only.
- Selection is by whole lines, and copying copies those lines.

## The window

```
┌──────────────────────────────────────────────────────────────────────────┐
│ ● ● ●  bloodline ▾    ⎇ main  ↑2 ↓0          Fetch   Pull   Push   Stash │
├──────────────┬───────────────────────────────────────────────────────────┤
│ BRANCHES     │ ●    Working tree: 3 changed                              │
│ ● main       │ ●    main  Add graph lanes            Ann        2h ago   │
│   feature/x  │ ├─●  feature/x  Try new colours       Ann        5h ago   │
│ REMOTES      │ ●─┘  Merge branch 'fix'               Sam        1d ago   │
│ ▸ origin     │ ●    Fix status parser                Sam        1d ago   │
│ TAGS         ├──────────────────────┬────────────────────────────────────┤
│   v0.1       │ STAGED (1)           │ src/graph.blood   Unified | Split  │
│ STASHES      │ M src/graph.blood    │ @@ lanes                Stage hunk │
│   wip        │ CHANGES (2)          │  12   let lane = free(lanes)       │
│              │ M src/app.blood      │  13 - lanes.push(lane)             │
│              │ ? notes.md           │  13 + lanes.insert(lane, id)       │
│              ├──────────────────────┤                                    │
│              │ Message…     Commit  │                                    │
└──────────────┴──────────────────────┴────────────────────────────────────┘
```

- Selecting "Working tree" shows staged and changed files with the commit box. Selecting a commit shows its message and files instead. A merge commit is compared with its first parent.
- The dividers can be dragged, and their positions are remembered.
- Right-click menus on commits, branches, files and stashes. Every action also has a button or a shortcut.
- A search box filters loaded commits by message, author or id.
- One repository is open at a time. The start screen lists recent ones and has an Open button.

**Blood style here means** the `ui` package's own dark theme: a sunken pane for code, raised rounded cards, Blood red for the current branch and main actions, green and coral for added and removed lines, and short spring motion. `ui` doesn't read the Mac's reduced-motion setting yet, so the app reads it at startup and passes it to the window.

Settings (recent repositories, divider positions, diff mode, editor, path to `git`) live in `~/Library/Application Support/Bloodline/settings.json`.

## Speed targets

Measured on a repository with about 5,000 commits:

- First history rows by the window's second frame. Opening the window takes macOS about 185 ms by itself
- Status on screen within 300 ms of saving a file
- A 1,000-line diff within 50 ms of selecting it
- No more late frames while scrolling history or a diff than the same window has when empty

History is built for up to 100,000 commits. Beyond that it still works, but the first rows can take longer.

## Testing

- **`core`:** unit and property tests. Parsers run on output captured from real `git`, including spaces, quotes and non-English file names. For hunk staging, choosing every hunk must give exactly the new file, and choosing none exactly the old one.
- **`repo`:** tests against real temporary repositories. For each staging case, `git diff --cached` must agree with what the app expected. Line-ending cases must match a real `git add`, including files already stored with Windows line endings.
- **Agreement check:** the object reader and `git cat-file` must return the same bytes for every object in a sample repository.
- **UI:** headless tests with `ui.FakeShell` and `Repo.Memory`.
- Before each milestone counts as done, run the real app and use it.

## Order of work

Each step leaves something that runs.

1. **Prove the risky parts:** a window that streams history from a background job and scrolls smoothly, woken through the pipe. If this fails, stop and rethink.
2. History, graph, branch list and commit details, read-only
3. Diff view, unified and side by side
4. Working tree: status, live refresh, staging files and hunks, commit, amend
5. Branches, merge, stash, and the in-progress banner
6. Fetch, pull and push
7. Start screen, settings, shortcuts and a `Bloodline.app` you can open from Finder

After step 7, design phase 2.

## Left to the builder

File layout inside packages, message and type names, exact spacing and shortcuts, how the graph picks lanes and colours, how long lines scroll, and batch sizes.

## Calls made for you

Check these while reading:

- macOS only and dark only for now
- One repository open at a time
- No force push, so no amending a commit you've already pushed. This is the one most likely to annoy you day to day
- Staging by file or hunk, not by selected lines
- Discarding a file keeps its staged changes
- No deleting untracked files and no discarding single hunks
- Conflicts are fixed in your own editor
- Copying from a diff copies whole lines
- C#, Go and Java get generic colouring at first
