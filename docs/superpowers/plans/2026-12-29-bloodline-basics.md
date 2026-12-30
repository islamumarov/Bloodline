# Bloodline Basics Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build phase 1 of Bloodline: a macOS Git client in Blood, drawn on the GPU, good enough for a normal day's work and ready for custom diffs in phase 2.

**Architecture:** A workspace of three packages. `bloodline.core` is pure (parsing, graph, diffs), `bloodline.repo` is a `Repo` service over the user's own `git`, and `bloodline` is the window. The main thread runs only the window loop. Lanes (forked jobs) do the work, put answers in a channel and wake the loop through a pipe.

**Tech Stack:** Blood 0.0.25; packages `ui`, `ui.app`, `diff`, `syntax`, `git`, `watch`; Git 2.40 or later.

**Spec:** [2026-12-29-bloodline-basics-design.md](../specs/2026-12-29-bloodline-basics-design.md). Read it with this plan.

## Global Constraints

- Pin `toolchain: "0.0.25"` in `workspace.blood`. macOS 15 or later, Apple Silicon, dark theme only.
- `bloodline.core` has `caps: []`, and no function in it declares `needs`.
- The main thread never touches files, processes or Git once the window is open.
- Every Git call goes through `Git` (Task 2), which always sets `GIT_TERMINAL_PROMPT=0`, `GIT_EDITOR=true`, `SSH_ASKPASS=/usr/bin/false` and `SSH_ASKPASS_REQUIRE=force`.
- Commands that take file paths go through `Git.run_paths`. It adds `GIT_LITERAL_PATHSPECS=1` and sends the paths on standard input. No other command gets that variable: hooks inherit it, and a commit hook that lists `*.js` would then find nothing.
- Never run `git push --force`, `git clean`, `git reset --hard` or `git hash-object --path`.
- Ask before discarding a file, dropping a stash, force-deleting a branch or aborting a merge or rebase.
- When Git fails, show the command and Git's own output.
- Commands that print commits, `git log` and `git stash list` included, get `--no-show-signature --encoding=UTF-8`, and `log` ends in `--`. Otherwise the user's settings change what the parser reads.
- Tests never touch a real repository or the user's Git configuration. They use temporary folders with `GIT_CONFIG_GLOBAL=/dev/null` and `GIT_CONFIG_SYSTEM=/dev/null`.
- Before using Blood in a shell: `export PATH=$HOME/.blood/bin:$PATH`.

**Every task follows the same cycle,** so tasks list only what is specific: write the named tests, run them and see them fail because the function is missing, implement, run `scripts/check.sh` until it ends with `ALL OK`, then commit with the message given. Test code below fixes names and expected values. If the compiler wants a different spelling, change the spelling and keep the assertion.

## Review Focus

Problems the design implies but doesn't spell out, most likely first. Each has a test in the task named.

1. **File names Git reads as patterns** (`[id].tsx`, `*.txt`). Discarding one file must leave every other file alone. Without `GIT_LITERAL_PATHSPECS`, `git restore -- '[id].t'` also wiped edits in `i.t` when tried. (Task 12)
2. **Commit hooks.** They must see the same Git they see in a terminal, and one that leaves a program running must not hold up the app. (Task 13)
3. **A file edited after its diff was drawn.** "Stage hunk" must stage what was on screen, or refuse. (Task 12)
4. **Stashes renumber when one is dropped elsewhere.** Pop and drop must hit the stash the user picked, or refuse. (Task 15)
5. **Switching repositories while work is queued.** A queued change must run in the repository it was asked for. (Task 12)

## Already proven

Throwaway programs, since discarded, showed that:

- A forked job can stream `git log` through a channel and wake `Runner.next` with one byte on a pipe watched by `Shell.fd`. All 4,688 commits loaded, with first rows at 41 to 58 ms.
- A `shareable service` with a stateful layer (`std.sync.Mutex` held in a typed layer `let`), a callback parameter and a `std.sync.Atomic` stop flag compiles and runs from a forked job.
- Every type and signature in this plan compiles together as empty stubs, with a stand-in for `syntax`: all 31 `Repo` operations, both layers, the five lanes and `Halt`.
- `IoChild.abort` on a child started with `own_group: true` also ends its children. It took 11 ms.

**Not proven:** smooth scrolling on a real screen (Task 3 decides), and `diff`, `git`, `watch` and `syntax`, which aren't on this Mac yet.

## Small gaps to close on the way

Found in the review of Tasks 1 to 4. None can lose work.

- Task 6: a failed open must not clear `loading` while another repository's history is still arriving.
- Task 18: opening a folder that doesn't exist says "git: No such file or directory". Name the folder instead.
- Task 20: if no window can be opened, say so and exit. Today the loop would wait on the empty wake pipe.
- Task 13: Git before 2.45 may follow only one level of a tag on another tag (not reproduced). Check with the oldest Git the app accepts.
- Task 19: mark what is picked in the sidebar. Set a smallest window size: at 400 pt wide the subjects vanish.
- Task 19: write out characters that change direction in the message panel too, as names and subjects do.
- Task 20: in a clone without file contents (`--filter=blob:none`) and without network, a commit with an edited rename shows Git's error instead of its files. Trying again without `-M` would work.

Interfaces that changed after the review of Tasks 5 and 6:

- `Git.read` is for commands that change nothing and `Git.run` for the ones that do. `Repo.stop()` ends every read when the window closes and lets a running change finish, so Task 12 and later must use `Git.run`, `run_input` or `run_paths` for changes.
- `Queues` holds the channels of all lanes. `hand_out(work, queues)` picks the lane. Files have a lane of their own.
- `Graph.new(columns)` limits how many columns a row describes.
- `Stash` has `base` and `untracked`. New files in a stash are in the commit `untracked`.
- `take_answers` stops after 4 ms and goes on in the next turn.

Interfaces settled in Task 7:

- `FileDiff.line` returns `Option<[u8]>`, because a slice is a view already. Only `build` can make a `FileDiff`: it also holds where each line starts.
- Starts in `Part` and `Hunk` count from 1. On a side without lines they name the line that comes next.
- Every hunk has a `Gap` row above it, also when `skipped` is 0. There is none after the last hunk.
- `whole_only` is also true for `TooLarge`. Without a text body `with_hunks` gives the old bytes, so unstaging would drop everything staged in that file. Task 12 must refuse such a diff itself, not rely on hidden buttons.
- `word_marks` can mark a line's ending. Task 9 draws a sign there, never the character itself.

Interfaces settled in Tasks 8 and 9:

- `Repo.commit_diff(place, change, force, halt)` reads both versions and compares them. The package `git` reads the objects, and Git itself takes over for anything the package can't.
- `commit_files` and `commit_diff` take a `Halt`, since both can wait for the network. `Queues.wanted` holds the numbers the window waits for, and `hand_out` notes them. A read that was replaced ends without an answer. Any new kind of read in that lane needs the same.
- `Painted` also holds the word marks, the rows of both modes and the longest line, so drawing a frame computes none of them.
- `FileDiff.old_line(n)`, `new_line(n)`, `old_count()` and `new_count()` give lines by number.
- `RowList` has a `height`, so lists can have rows of another height. `replace(count, row)` swaps the rows and puts one of them first.
- `FileDiff.ending()` is the ending most lines of a file have.
- `State.clip` is text on its way to the clipboard. `main` takes it after each turn.
- The wheel goes to the innermost `on_input` only. Anything inside a scrolling pane that has its own `on_input` must send the wheel on.
- A text node draws no background. Put a box around it.

Interfaces settled in Tasks 10 to 12:

- `Repo.status` and `Repo.work_diff` take a `Halt` too. An `Entry` in conflict compares our side with the file. `Entry.readable` is false when a name isn't valid text: such a file gets no buttons.
- A working file is converted by Git itself, in a copy of the index, before it is compared. So what a hunk stages is what Git would have stored.
- Watching is a plain function, `repo.watch_place`, because Blood 0.0.25 refuses a layer that reaches the standard library's watch calls. `watch_lane` takes it as a parameter. `Repo.ignored` asks Git which names don't matter.
- `Touched.git` means branches or commits moved, `Touched.files` everything else, staging included. A refresh that is asked for while one is running follows it once.
- `State.failed` says which kind of work the message on screen is about. When that kind works again, `worked` takes the message back.
- All changes are one request, `Ask.Change { seq, place, change: Change }`, sent with `Do.Write`. `make` in `app/lanes.blood` is the only place that knows them all. The answer is `Changed { seq }`, or `Failed` with kind `.Change`. Both already ask for the status. Task 13 and later need the branches as well.
- `write_lane` takes the shell's name first. `Queues` holds `quitting` and `env_ready`; Task 17's network lane waits for the latter.
- `Repo.Live` makes a `Git` for each call, from settings that `load_shell_env` replaces. Task 18's setting for Git's path belongs there.
- `discard` and `unstage` fail with `Blocked` before touching anything. Task 14 shows the reason as it is.
- `discard` moves the files aside while Git works and puts them back if it fails, because Git deletes a file before it has the new contents. Task 15's `abort` and switching leave that to Git.
- Whoever sends a change takes its number from `State.change_seq += 1`. A change that was already waiting when another one failed doesn't take back that message.
- `ShellReady` asks for the status again. A repository that couldn't be opened isn't tried again; Task 18 does that, since it knows the path.
- To open a working file in Task 14: set `State.work`, call `drop_diff`, then `compare_again`. It compares one run at a time.
- Commands that take paths as arguments start with `AS_THEY_ARE`. Paths on stdin need nothing.
- Task 14 still has to ask before unstaging a new file that is gone from disk, since the index holds the only copy. It also has to say when an untracked folder is a repository of its own, because staging that records only a link.

## Files

```
workspace.blood  .gitignore  README.md
scripts/  check.sh  bundle.sh  speed.sh
core/     history  graph  refs  changes  diff  words  status            (each .blood + _tests.blood)
repo/     git  repo  live  memory  place  reader  clean  watcher  changes  shell_env  sync
          testkit_tests.blood   (temporary repositories for tests)
app/      main  wake  lanes  state  update  actions  settings  system  paint  pacing
          view/  window  sidebar  history  details  diff  worktree  dialogs  start
```

`core/` holds package `bloodline.core`, `repo/` holds `bloodline.repo`, `app/` holds `bloodline`. Below, `core.X` means `bloodline.core.X` and `repo.X` means `bloodline.repo.X`.

---

## Milestone 1: prove the risky parts

### Task 1: Workspace and history parser

**Files:** Create `workspace.blood`, `.gitignore`, `scripts/check.sh`, `core/package.blood`, `core/history.blood`, `core/history_tests.blood`

**Interfaces — Produces:**
```blood
pub const LOG_FORMAT: str = "%H%x1f%P%x1f%an%x1f%ae%x1f%at%x1f%B"
pub struct Commit { id: str, parents: Vec<str>, author: str, email: str, time: i64, subject: str, message: str }
pub fn LogReader.new() -> LogReader
pub fn LogReader.feed(mut r: LogReader, bytes: [u8]) fails { std.Malformed }
pub fn LogReader.ready(r: LogReader) -> u64
pub fn LogReader.take(mut r: LogReader, most: u64) -> Vec<Commit>
```

- [ ] **Step 1:** Run `git init -b main` in the project folder. `.gitignore` holds `.blood/`, `build/` and `.DS_Store`.
- [ ] **Step 2:** `workspace.blood` is `Workspace { members: ["core"], toolchain: "0.0.25" }`. Tasks 2 and 3 add `"repo"` and `"app"`. `core/package.blood` is `Package { name: "bloodline.core", caps: [], deps: [] }`.
- [ ] **Step 3:** `scripts/check.sh` runs `blood check`, then `blood test`, then fails if `grep -nE 'needs *\{' core/*.blood` finds anything outside `*_tests.blood`. It prints `ALL OK` last.
- [ ] **Step 4:** Tests:
```blood
test "one record" {
    let r = LogReader.new()
    r.feed(std.bytes.of_str("aa\u{1f}bb cc\u{1f}Ann\u{1f}a@x\u{1f}1700000000\u{1f}Fix it\nnow\n\nBody\n\u{0}"))?
    let c = r.take(10)
    assert c.len() == 1 && c[0].parents.len() == 2 && c[0].time == 1700000000
    assert c[0].subject == "Fix it now" && c[0].message == "Fix it\nnow\n\nBody"
}
```
Also: `"byte by byte equals all at once"`; `"root commit has no parents"`; `"separator inside a message is kept"` (split on the first five only); `"bytes that aren't UTF-8 are replaced, not refused"`; `"a record with too few fields fails"`.
- [ ] **Step 5:** Implement. Records end in NUL. The subject is the first paragraph with its lines joined by spaces.
- [ ] **Step 6:** Commit `feat: workspace and history parser`

### Task 2: Git command layer and streamed history

**Files:** Create `repo/package.blood`, `repo/git.blood`, `repo/place.blood`, `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`, `repo/testkit_tests.blood`, `repo/git_tests.blood`, `repo/history_tests.blood`. Modify `workspace.blood`.

**Interfaces**
- Consumes: `core.LogReader`, `core.LOG_FORMAT`, `core.Commit`
- Produces:
```blood
pub enum Fault { Git { command: str, output: str, code: u8 }, Io { message: str }, Blocked { reason: str },
                 Unmerged { branch: str }, Diverged, Rejected { output: str }, Stale, Cancelled }   // @derive(Show)
@derive(Eq, Show) pub struct Place { root: str, git_dir: str, common_dir: str }
pub struct Git { program: str, env: Vec<str> }                      // env entries are "KEY=value"
pub struct Halt { latest: view std.sync.Atomic<u64>, mine: u64 }    // stopped once latest != mine
pub fn Halt.stopped(h: Halt) -> bool
pub fn Git.run(g: Git, root: str, args: [str]) -> Vec<u8> needs { std.sys.Process } fails { Fault }
pub fn Git.run_input(g: Git, root: str, args: [str], input: [u8]) -> Vec<u8> needs { std.sys.Process } fails { Fault }
pub fn Git.run_paths(g: Git, root: str, args: [str], paths: [str]) -> Vec<u8> needs { std.sys.Process } fails { Fault }
pub fn Git.stream(g: Git, root: str, args: [str], halt: Halt, on_bytes: ([u8]) -> ()) needs { std.sys.Process } fails { Fault }

pub shareable service Repo {
    fn open(path: str) -> Place fails { Fault }
    fn history(place: Place, halt: Halt, on_part: (move Vec<core.Commit>) -> ()) fails { Fault }
}
pub layer Repo.Live(move program: str, move env: Vec<str>): Repo
pub layer Repo.Memory(move script: Script): Repo      // Script has one field of canned answers per operation
```
Every operation takes its `Place`, so queued work can never run in the wrong repository. A layer's `let` needs a written type, and its value can't contain a nested call, so build state in a small helper function.

- [ ] **Step 1:** `repo/package.blood`: name `bloodline.repo`, `ffi: Ffi {}` (for `std.os.Libc` in Task 11), `caps: [.Fs, .Process, .Clock]`, dep `bloodline.core` with `caps: []`, `test_caps: [.Env, .Stdio, .Scheduler]`.
- [ ] **Step 2:** `testkit_tests.blood`: `TestRepo.new()`, `.git(args) -> str`, `.write(path, text)`, `.read(path) -> str`, `.place() -> Place`, `.live_env() -> Vec<str>`, `.close()`. It uses `std.r#test.TempDir` and the isolated configuration from Global Constraints, with the author fixed to `Ann <ann@example.com>`.
- [ ] **Step 3:** Tests:
  - `"failure carries Git's words"`: `status` in a folder that isn't a repository gives `.Git { output, code: 128, .. }` with output containing `not a git repository`.
  - `"large output on both streams doesn't hang"`: 1 MB on each stream returns within 5 s, for `run` and for `stream`. Use a shell script as `program`.
  - `"open finds the root from a subfolder"` and `"open works in a linked worktree"`, where `git_dir` and `common_dir` differ.
  - `"history covers every branch once, newest first"`; `"a stash adds no commits"`; `"an empty repository gives no parts and no fault"`.
  - `"history stops when halted"`: change `latest` in the first callback, expect `.Cancelled` and no second callback.
- [ ] **Step 4:** Implement.
  - `run` uses `std.sys.run_bytes` with a 256 MB limit. A truncated result is `.Io`.
  - `Fault.Git.output` is what Git wrote to stderr, then stdout if there was any.
  - `run_paths` is `run_input` with `--pathspec-from-file=- --pathspec-file-nul` added and the paths joined by NUL.
  - `run_input` uses `spawn_io` with both streams captured apart: write everything, close stdin, read to the end. A failure carries both.
  - `stream` uses `own_group: true`, reads both streams in turn with a 50 ms timeout, checks `halt` between reads and calls `IoChild.abort` when stopped.
  - `open` runs `git rev-parse --path-format=absolute --show-toplevel --git-dir --git-common-dir`.
  - `history` first checks `git for-each-ref --count=1` and `git rev-parse -q --verify HEAD`, leaves `HEAD` out if it doesn't resolve, and returns at once if there is nothing. Then it streams `git log --branches --tags --remotes HEAD --topo-order --no-show-signature --encoding=UTF-8 -z --format=<LOG_FORMAT> --` in parts of 1,000 commits.
- [ ] **Step 5:** Commit `feat: git command layer and streamed history`

### Task 3: A window that streams and scrolls. STOP HERE if it fails

**Files:** Create `app/package.blood`, `app/main.blood`, `app/wake.blood`, `app/lanes.blood`, `app/state.blood`, `app/update.blood`, `app/view/window.blood`, `app/view/history.blood`, `app/pacing.blood`, `app/lanes_tests.blood`, `app/update_tests.blood`. Modify `workspace.blood`.

**Interfaces**
- Consumes: `repo.Repo`, `repo.Place`, `repo.Halt`, `core.Commit`
- Produces:
```blood
pub struct Wake { read: i32, write: i32 }                         // from the C function pipe
pub enum Ask { Open { path: str }, History { seq: u64, place: repo.Place } }
pub enum Answer { Opened { place: repo.Place }, History { seq: u64, part: Vec<core.Commit> },
                  HistoryDone { seq: u64 }, Failed { seq: u64, what: str, fault: repo.Fault } }
pub fn post(out: std.sync.Channel<Answer>, wake: i32, move a: Answer) needs { Pipe }
pub fn history_lane(asks: std.sync.Channel<Ask>, out: std.sync.Channel<Answer>, wake: i32, latest: std.sync.Atomic<u64>) needs { repo.Repo, Pipe }
pub enum Do { Read(Ask), History(Ask), Quit }                     // work for main to hand out
@derive(Copy, Eq) pub enum Screen { Start, Main }                  // Start is a bare message until Task 18
pub fn update(mut s: State, move m: Msg) -> Vec<Do>               // pure
pub fn apply(mut s: State, move a: Answer) -> Vec<Do>             // pure; ignores old seq numbers
pub fn draw(s: State, mut v: ui.View<Msg>)
```
**Naming rule for later tasks.** Each new `Repo` operation adds one `Ask` variant named after it (`stage_hunks` → `StageHunks`) with `seq`, `place` and the operation's own parameters. A reading operation adds an `Answer` variant of the same name with `seq` and its result. Every change answers `Changed { seq: u64, what: str }`. All failures use `Failed`.


- [ ] **Step 1:** `app/package.blood`: name `bloodline`, entry `bloodline.main`, `ffi: Ffi { symbols: ["pipe", "read", "write"] }`, deps on `bloodline.core`, `bloodline.repo`, and:
```blood
Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }
Dep { name: "ui.app", source: .Blood, allow_ffi: true }
```
Run `blood pkg lock --offline`. Both are already on this Mac.
- [ ] **Step 2:** Tests: `"parts append in order"`; `"an answer with an old seq changes nothing"`; `"a failure is kept for display"`; `"history_lane posts parts, then done"` with `Repo.Memory`; `"the list draws only visible rows"` (10,000 commits in a 1000×800 `ui.Scene` give fewer than 80 items).
- [ ] **Step 3:** Implement. `main` provides `std.sys.Host`, `Pipe`, `std.tasks.PoolTasks`, `ui.WindowHost` and `repo.Repo.Live`, forks the lanes inside `scope`, and loops on `Runner.next`. The shell declares `sh.fd(wake.read, .Wake)` every turn. On `.Wake`, read up to 64 bytes from the pipe, then empty the channel. On quit, store `u64.MAX` in `latest` so the history job stops, close the channels and the window, then let `scope` join. The environment for `Repo.Live` comes from `std.sys.Env.vars()`. The path is `std.sys.Env.arg(0)`, which is the first argument, not the program. Rows are 24 pt. `VList` offsets are in 1/64 pt.
- [ ] **Step 4:** `bloodline PATH --scroll-test 10` scrolls 60 pt per turn from the moment the window opens, so loading and scrolling overlap, with `sh.frame()` declared. It prints `frames`, `median_us`, `late` (longer than 1.5 × median) and `worst_us`, then quits.
- [ ] **Step 5: The gate.** Build with `--release` and run on a repository of about 5,000 commits. Pass means all of:
  - `median_us` is within 10% of the display's frame time (8,333 at 120 Hz, 16,667 at 60 Hz). If not, the test isn't measuring frames, so fix it first.
  - `late` as a share of `frames`, added up over three runs, is no higher than for an empty repository run in turn with it. `worst_us` is under 50,000.
  - `first_rows_frame` is at most 2: rows are there by the window's second frame.
  - The owner scrolls with a trackpad and finds it smooth.

  **If any fails after one honest attempt at a fix, stop and take the numbers to the owner.**
- [ ] **Step 6:** Commit `feat: window streams and scrolls history`

---

## Milestone 2: history, graph, branches, details

### Task 4: Graph layout

**Files:** Create `core/graph.blood`, `core/graph_tests.blood`

**Interfaces — Produces:**
```blood
@derive(Copy, Eq, Show) pub struct GraphLine { from: u32, to: u32, color: u8 }
pub struct GraphRow { node: u32, color: u8, top: Vec<GraphLine>, bottom: Vec<GraphLine>, width: u32 }
pub fn Graph.new() -> Graph
pub fn Graph.push(mut g: Graph, id: str, parents: Vec<str>) -> GraphRow
```
`top` lines run from the row's upper edge to its middle, `bottom` lines from the middle to the lower edge.

**Rules.** Each lane holds the commit id it is waiting for, or is free. For commit `c`:
1. The node goes in the leftmost lane waiting for `c`, else the first free lane, else a new one.
2. `top`: each busy lane `i` draws `i → node` if it waits for `c`, else `i → i`. Then free every lane that waited for `c`.
3. The first parent takes the node's lane, even if another lane waits for it too. Each other parent uses a lane already waiting for it, else the first free lane.
4. `bottom`: `node → lane` for each parent, and `i → i` for every lane that was still busy after step 2. A lane a parent joins gets both lines.
5. A lane gets the next of 8 colours when it becomes busy and keeps it until freed. The node's lane passes to the first parent without being freed, so a branch keeps its colour from commit to commit. A line has the colour of its outer end.

- [ ] **Step 1:** Tests:
```blood
test "branch and merge" {
    let g = Graph.new()
    let m = g.push("M", ["A", "B"]); assert m.node == 0 && ends(m.bottom) == [(0, 0), (0, 1)]
    let b = g.push("B", ["C"]);      assert b.node == 1 && ends(b.bottom) == [(0, 0), (1, 1)]
    let a = g.push("A", ["C"]);      assert a.node == 0 && ends(a.bottom) == [(0, 0), (1, 1)]
    let c = g.push("C", []);         assert c.node == 0 && ends(c.top) == [(0, 0), (1, 0)] && c.bottom.len() == 0
}
```
(`ends` is a test helper giving `(from, to)` pairs sorted.) Also: `"straight line stays in lane 0"`; `"two unrelated roots"`; `"three-parent merge"`; and a seeded property test over random histories: the `to` lanes of one row's `bottom` equal the `from` lanes of the next row's `top`.
- [ ] **Step 2:** Implement and commit `feat: commit graph layout`

### Task 5: Branches, tags, stashes and commit files

**Files:** Create `core/refs.blood`, `core/changes.blood`, tests for both, `repo/refs_tests.blood`. Modify `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`.

**Interfaces — Produces:**
```blood
@derive(Copy, Eq, Show) pub enum RefKind { Branch, Remote, Tag }
pub struct Ref { full: str, name: str, kind: RefKind, commit: str, upstream: Option<str>, ahead: u64, behind: u64, gone: bool, current: bool }
pub struct Stash { name: str, commit: str, time: i64, message: str }
@derive(Copy, Eq, Show) pub enum Change { Same, Added, Modified, Deleted, Renamed, Copied, TypeChanged, Unmerged, Untracked }
pub struct FileChange { path: str, old_path: Option<str>, kind: Change, old_id: str, new_id: str, old_mode: u32, new_mode: u32, readable: bool }
pub const REF_FORMAT: str = "%(refname)%1f%(objectname)%1f%(*objectname)%1f%(symref)%1f%(upstream:short)%1f%(upstream:track,nobracket)%1f%(HEAD)"
pub const STASH_FORMAT: str = "%gd%x1f%H%x1f%at%x1f%gs"
pub fn parse_refs(bytes: [u8]) -> Vec<Ref> fails { std.Malformed }
pub fn parse_stashes(bytes: [u8]) -> Vec<Stash> fails { std.Malformed }
pub fn parse_diff_tree(bytes: [u8]) -> Vec<FileChange> fails { std.Malformed }
// added to Repo
fn refs(place: Place) -> Vec<core.Ref> fails { Fault }
fn stashes(place: Place) -> Vec<core.Stash> fails { Fault }
fn commit_files(place: Place, id: str, first_parent: Option<str>) -> Vec<core.FileChange> fails { Fault }
```

- [ ] **Step 1:** Parser tests on captured bytes (`@` stands for NUL):
  - `:100644 100644 7898… 7898… R100@a@b c@` gives `old_path` `a`, `path` `b c`, `Renamed`. The old path comes first here.
  - Tracking text `ahead 2, behind 1`, `gone` and empty.
  - Ref records end in a newline, stash and `diff-tree` records in NUL.
  - An annotated tag uses `%(*objectname)`, its commit. `refs/remotes/origin/HEAD` has a `symref` and is skipped.
  - A path that isn't valid UTF-8 gives `readable: false` and a replaced name. Such files are shown but can't be changed from the app.
- [ ] **Step 2:** `Repo.Live` tests on a `TestRepo`: current branch marked; root commit lists its files as added; a merge commit is compared with its first parent.
- [ ] **Step 3:** Implement with `git for-each-ref`, `git stash list -z --no-show-signature --encoding=UTF-8`, and `git diff-tree -r -z -M` (two commits when there is a parent, `--root --no-commit-id` when there isn't).
- [ ] **Step 4:** Commit `feat: refs, stashes and commit files`

### Task 6: Main window, read-only

**Files:** Create `app/view/sidebar.blood`, `app/view/details.blood`. Modify `app/state.blood`, `app/update.blood`, `app/update_tests.blood`, `app/lanes_tests.blood`, `app/lanes.blood`, `app/view/window.blood`, `app/view/history.blood`.

**Interfaces**
- Consumes: Tasks 3 to 5
- Produces:
```blood
@derive(Eq) pub enum Pick { WorkingTree, Commit { id: str } }
@derive(Copy) pub struct Panes { sidebar: f32 = 220.0, history: f32 = 0.5, files: f32 = 320.0 }   // history is a share of the height
pub fn read_lane(asks: std.sync.Channel<Ask>, out: std.sync.Channel<Answer>, wake: i32) needs { repo.Repo, Pipe }
pub fn matches(c: core.Commit, query: str) -> bool     // message, author, email, start of id; ignores case
```

- [ ] **Step 1:** Tests: `"picking a commit asks for its files with a new seq"`; `"files for an earlier pick are ignored"`; `"read_lane skips a request replaced by a newer one of the same kind"`; `"search matches message body, author and id prefix"`; `"clearing search restores the selection"`; `"panes stay within limits"` (sidebar 140 to 480, history 0.15 to 0.85, files 200 to 640); `"detached HEAD shows the short id"`; `"draws at 900×600 and 1600×1000"`.
- [ ] **Step 2:** Implement the layout in the design's sketch. Each graph row is its own `canvas_static`, 14 pt per lane, at most 24 lanes drawn. While a search is active, rows show a dot instead of the graph. Dividers use `v.on_drag` with `ResizeEW` and `ResizeNS`. Colours come from the `ui` dark theme, the panels are its raised rounded cards, and the current branch uses its accent. Movement uses the theme's short springs.
- [ ] **Step 3:** Run it on two real repositories. Compare the graph with `git log --graph --oneline -30` by eye, and take a screenshot for the owner.
- [ ] **Step 4:** Commit `feat: read-only main window`

---

## Milestone 3: diffs

### Task 7: Packages and the diff model

**This task downloads code.** `diff`, `git`, `watch`, `syntax` and `walk` come from `github.com/anomalyco/blood` at tag `v0.0.25`, about 3.3 MB of source. **Get the owner's yes first.** `package.lock` then pins them.

**Files:** Create `core/diff.blood`, `core/words.blood`, tests for both. Modify `core/package.blood`, `repo/package.blood`, `app/package.blood`, `workspace.blood`.

**Interfaces**
- Consumes: `core.Change`
- Produces:
```blood
pub const MAX_BYTES: u64 = 2_097_152
pub const MAX_LINES: u64 = 50_000
pub struct Side { path: str, id: str, mode: u32, bytes: Vec<u8> }              // id is the blob id of bytes
@derive(Copy, Eq, Show) pub enum LineOp { Same, Removed, Added }
pub struct Part { op: LineOp, old_start: u64, old_count: u64, new_start: u64, new_count: u64 }
pub struct Hunk { old_start: u64, old_count: u64, new_start: u64, new_count: u64, parts: Vec<Part> }
pub enum Body { Text { hunks: Vec<Hunk> }, Binary, TooLarge, Submodule }
pub struct FileDiff { kind: Change, old: Side, new: Side, body: Body, whole_only: bool }
@derive(Eq, Show) pub struct LineAddr { path: str, content: str, line: u64 }   // lines count from 1
pub enum Row { Gap { hunk: u64, skipped: u64 }, Line { op: LineOp, hunk: u64, old_line: Option<u64>, new_line: Option<u64> } }
pub enum SplitRow { Gap { hunk: u64, skipped: u64 }, Pair { hunk: u64, left: Option<u64>, right: Option<u64>, changed: bool } }
@derive(Copy, Eq, Show) pub struct Range { start: u64, end: u64 }
pub fn build(kind: Change, move old: Side, move new: Side, force: bool) -> FileDiff
pub fn FileDiff.unified(d: FileDiff) -> Vec<Row>
pub fn FileDiff.split(d: FileDiff) -> Vec<SplitRow>
pub fn FileDiff.address(d: FileDiff, row: Row) -> Option<LineAddr>    // removed lines point at old, the rest at new
pub fn FileDiff.line(d: FileDiff, a: LineAddr) -> Option<view [u8]>   // None when a.content matches neither side
pub struct Picked { removed: Vec<u64>, added: Vec<u64> }              // line numbers in old and in new
pub fn FileDiff.picked(d: FileDiff, hunks: [u64]) -> Picked
pub fn FileDiff.with_lines(d: FileDiff, p: Picked) -> Vec<u8>         // old contents with only these changes made
pub fn FileDiff.with_hunks(d: FileDiff, hunks: [u64]) -> Vec<u8>      // with_lines of picked
pub fn word_marks(old_line: [u8], new_line: [u8]) -> (Vec<Range>, Vec<Range>)
```

- [ ] **Step 1:** Add the deps with `source: .Blood`. `core`: `diff` (`caps: []`, `allow_ffi: true`). `repo`: `git` (`caps: [.Env, .Fs]`, `allow_ffi: true`) and `watch` (`caps: [.Clock, .Env, .Fs]`, `allow_ffi: true`), and add `.Env` to the package's own `caps`. `app`: `syntax` (`caps: []`). Put the `Grant` lines that `blood pkg add --dry-run` prints into `workspace.blood`, then run `blood pkg lock`.
- [ ] **Step 2:** Tests:
```blood
test "no final newline survives staging one of two hunks" {
    let d = build(.Modified, side("a\nb\nc\nd\ne\nf\ng\nh\ni\nj"), side("A\nb\nc\nd\ne\nf\ng\nh\ni\nJ"), false)
    assert d.with_hunks([0]) == std.bytes.of_str("A\nb\nc\nd\ne\nf\ng\nh\ni\nj")
    assert d.with_hunks([1]) == std.bytes.of_str("a\nb\nc\nd\ne\nf\ng\nh\ni\nJ")
}
```
  - `"single lines can be picked"`: old `a\nb\n`, new `A\nb\nc\n`; picking only added line 3 gives `a\nb\nc\n`.
  - `"a line added after an unfinished last line starts on its own line"`: old `a`, new `a\nb`; picking only added line 2 gives `a\nb`.
  - Seeded property, for random files with LF, CRLF and mixed endings: `with_hunks` of every hunk equals the new bytes, and of none equals the old bytes.
  - `"line returns None for an address from another version"`.
  - `"NUL in the first 8,000 bytes is binary"`; `"over 2 MB or 50,000 lines is TooLarge unless forced"`; `"mode 160000 is Submodule"`.
  - `whole_only` is true for symlinks, submodules, binary files, conflicts, and files being added or deleted.
  - `"split pairs the nth removed with the nth added line"`; `"let x = 1 against let y = 1 marks only x and y"`; `"lines sharing under 30% of their text get no marks"`.
- [ ] **Step 3:** Implement. Use `diff.diff_lines` and `diff.group_hunks` with 3 lines of context, and check in the first test whether their positions count lines from 0. Lines keep their endings. Within a run of changes, removed lines that weren't picked stay, and picked added lines follow them. If a line without an ending is then followed by another, give it the file's usual ending. Words are runs of letters, digits, `_` and non-ASCII bytes; runs of spaces; or one other byte. Compare them with a plain longest-common-subsequence table, and give no marks over 400 words a side.
- [ ] **Step 4:** Commit `feat: diff model with addressable lines`

### Task 8: Reading stored files

**Files:** Create `repo/reader.blood`, `repo/reader_tests.blood`. Modify `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`.

**Interfaces**
- Consumes: `core.build`, `core.FileChange`, `Git`
- Produces:
```blood
pub fn Reader.new() -> Reader
pub fn Reader.blob(mut r: Reader, g: Git, place: Place, id: str) -> Vec<u8> needs { std.sys.Fs, std.sys.Process } fails { Fault }
// added to Repo
fn commit_diff(place: Place, change: core.FileChange, force: bool) -> core.FileDiff fails { Fault }
```

- [ ] **Step 1:** Tests:
  - `"same bytes as git cat-file"`: build a 200-commit repository and compare kind and bytes of every object listed by `git cat-file --batch-all-objects --batch-check` with `git.object.Store.read`, and every blob with `Reader.blob`, before and after `git gc`.
  - `"finds an object packed after opening"`: read once, add a commit and run `git gc` elsewhere, read the new blob.
  - `"an all-zero id is an empty file"`; `"switching place reopens the store"`; `"a submodule change reads no object"`.
  - `"falls back to git"`: with a multi-pack index written by `git multi-pack-index write`, reads still succeed.
- [ ] **Step 2:** Implement over `git.object.Store`. On any miss or error, reopen once, then use `git cat-file blob`. `Repo.Live` holds one `Reader` in a `Mutex`, used only from the read lane. If the compiler won't allow `Store` there, keep these signatures, run one long-lived `git cat-file --batch` inside `Reader` instead, and tell the owner.
- [ ] **Step 3:** Commit `feat: object reader with git fallback`

### Task 9: Diff view

**Files:** Create `app/paint.blood`, `app/view/diff.blood`, tests for both. Modify `app/state.blood`, `app/update.blood`, `app/lanes.blood`, `app/view/details.blood`.

**Interfaces**
- Consumes: `core.FileDiff`, `core.word_marks`, `syntax.Lexer`
- Produces:
```blood
pub struct Painted { diff: core.FileDiff, old: Vec<Vec<syntax.Span>>, new: Vec<Vec<syntax.Span>> }
pub fn paint(move d: core.FileDiff) -> Painted                      // runs in the read lane
pub fn language(path: str) -> syntax.Lang                          // from the extension; unknown is .Generic
@derive(Copy, Eq) pub enum DiffMode { Unified, Split }
pub struct LineSelection { from: core.LineAddr, to: core.LineAddr }
pub fn copied_text(d: core.FileDiff, sel: LineSelection) -> str
```

- [ ] **Step 1:** Tests: `"a block comment keeps its colour across lines"`; `"cs, go and java are Generic"`; `"copy gives whole lines with their endings"`; `"a selection from another version is cleared"`; `"switching mode keeps the top line in view"`; `"TooLarge shows Load anyway, which asks again with force"`; `"Binary shows both sizes"`; `"a 50,000-line diff draws under 120 rows"`.
- [ ] **Step 2:** Implement. 18 pt rows in `FACE_MONO` on the sunken background. Added and removed lines use the theme's `ok` and `danger` as tints, with changed words tinted more strongly. Tabs draw as 4 spaces, control characters as `\u{FFFD}`. Long lines are clipped, and sideways scrolling moves both sides together. Click selects a line, Shift-click extends, and Cmd-C copies with `Window.clipboard_write` through `Runner.with_window`.
- [ ] **Step 3:** With a 1,000-line diff, time from click to first drawn frame. It must be under 50 ms in a `--release` build. Take a screenshot for the owner.
- [ ] **Step 4:** Commit `feat: unified and split diff view`

---

## Milestone 4: working tree

### Task 10: Status and working files

**Files:** Create `core/status.blood`, `repo/clean.blood`, tests for both. Modify `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`.

**Interfaces — Produces:**
```blood
pub struct Entry { path: str, old_path: Option<str>, staged: Change, unstaged: Change, conflict: bool, submodule: bool,
                   head_mode: u32, index_mode: u32, work_mode: u32, head_id: str, index_id: str, readable: bool }
pub struct Status { head: Option<str>, branch: Option<str>, upstream: Option<str>, ahead: u64, behind: u64, entries: Vec<Entry> }
pub fn parse_status(bytes: [u8]) -> Status fails { std.Malformed }
// repo/clean.blood: the bytes Git would store for a working file, with their blob id
pub fn clean_side(g: Git, place: Place, path: str) -> core.Side needs { std.sys.Fs, std.sys.Process } fails { Fault }
// added to Repo
fn status(place: Place) -> core.Status fails { Fault }
fn work_diff(place: Place, entry: core.Entry, staged: bool, force: bool) -> core.FileDiff fails { Fault }
```

- [ ] **Step 1:** Parser tests on captured bytes:
  - `# branch.oid (initial)` gives `head: .None`; `# branch.head (detached)` gives `branch: .None`.
  - `2 R. N... 100644 100644 100644 <id> <id> R100 b c@a@` gives `path` `b c`, `old_path` `a`. The new path comes first here, the opposite of `diff-tree`.
  - A `u UU` record is a conflict and takes `index_id` from stage 2. `? notes.md` is untracked.
  - Spaces, quotes, newlines and `é` in names.
- [ ] **Step 2:** `clean_side` tests, each comparing with the blob a real `git add` stores in a copy of the repository: a file stored with CRLF under `core.autocrlf=true`; an `eol=crlf` attribute; a new file under `autocrlf`; a file that needs no conversion; a symlink (its target text). Each also asserts that the repository's index file and object count are unchanged.
- [ ] **Step 3:** `work_diff` tests: staged compares `HEAD` with the index; unstaged compares the index with `clean_side`; untracked compares with nothing; a conflict compares stage 2 with the working file and is `whole_only`.
- [ ] **Step 4:** Implement `status` with the design's exact command. An untracked folder ends in `/` and shows "Untracked folder. Stage it to see its files." Conversion is possible when `core.autocrlf` is `true` or `input` and `text` isn't unset, or when `git check-attr -z --stdin text eol filter ident working-tree-encoding` reports any of them set. Only then use the scratch index:
  1. Copy the index to a temporary folder.
  2. Through `command`'s `extra` list, set `GIT_INDEX_FILE` and `GIT_OBJECT_DIRECTORY` to that folder, and `GIT_ALTERNATE_OBJECT_DIRECTORIES` to `<common_dir>/objects`. `Git.env` won't do: `command` drops these variables from it, so Git would change the real index.
  3. Run `git add` on the path, read its id with `git ls-files -s -z` and its bytes with `git cat-file blob`.
  4. Delete the folder, also on failure.
- [ ] **Step 5:** Commit `feat: status and working file diffs`

### Task 11: Live refresh

**Files:** Create `repo/watcher.blood`, `repo/watcher_tests.blood`. Modify `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`, `app/lanes.blood`, `app/update.blood`, `app/main.blood`.

**Interfaces — Produces:**
```blood
@derive(Copy, Eq, Show) pub struct Touched { files: bool, git: bool }
// added to Repo; returns when halted, fails with .Io when the folder is gone
fn watch(place: Place, halt: Halt, on_change: (Touched) -> ()) fails { Fault }
// app/lanes.blood
pub fn watch_lane(asks: std.sync.Channel<Ask>, out: std.sync.Channel<Answer>, wake: i32, latest: std.sync.Atomic<u64>) needs { repo.Repo, Pipe }
// Do gains: Watch(Ask)
```

- [ ] **Step 1:** Tests: `"saving a file reports files within 300 ms"`; `"a commit from the terminal reports git"`; `"an ignored file reports nothing"`; `"changes under .git/objects and *.lock report nothing"`; `"in a linked worktree, both git_dir and common_dir are watched"`; `"deleting the folder ends the watch with .Io"`.
- [ ] **Step 2:** `update` tests: `files` asks for status and the open work diff; `git` also asks for refs and stashes, and for history if any ref moved; a burst of ten changes leads to at most two status runs; `"folder gone returns to Screen.Start with one message, and doesn't retry"`.
- [ ] **Step 3:** Implement with `coalesce_ms: 50`, `gitignore: true` and a 200 ms wait, so stopping is quick. Treat overflow as both flags set. `Repo.Live` now also needs `std.os.Libc`, provided in `main`. Also refresh when the window gains focus, in case an event was missed.
- [ ] **Step 4:** Commit `feat: live refresh`

### Task 12: Staging, discarding and the write lane

**Files:** Create `repo/changes.blood`, `repo/changes_tests.blood`, `repo/shell_env.blood`, `repo/shell_env_tests.blood`. Modify `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`, `app/lanes.blood`, `app/lanes_tests.blood`, `app/main.blood`.

**Interfaces — Produces:**
```blood
// added to Repo
fn load_shell_env(shell: str) fails { Fault }       // replaces the environment used by every later Git call
fn stage(place: Place, paths: Vec<str>) fails { Fault }
fn unstage(place: Place, paths: Vec<str>) fails { Fault }
fn discard(place: Place, paths: Vec<str>) fails { Fault }
fn stage_hunks(place: Place, d: core.FileDiff, chosen: Vec<u64>) fails { Fault }
fn unstage_hunks(place: Place, d: core.FileDiff, chosen: Vec<u64>) fails { Fault }
// app/lanes.blood
pub fn write_lane(asks: std.sync.Channel<Ask>, out: std.sync.Channel<Answer>, wake: i32, quitting: std.sync.Atomic<bool>, env_ready: std.sync.WaitFlag) needs { repo.Repo, Pipe }
// Do gains: Write(Ask)
```

- [ ] **Step 1:** Staging tests on a `TestRepo`, each checked with `git diff --cached`: stage and unstage new, changed, deleted and renamed files; unstage before the first commit; stage one of three hunks, then unstage it; a file with CRLF stored under `autocrlf`; a file with no final newline; the executable bit is kept.
- [ ] **Step 2:** Safety tests:
```blood
test "discarding [id].t leaves i.t alone" {
    // both files committed, both edited
    Repo.discard(t.place(), ["[id].t"])?
    assert t.read("i.t") == "edit\n" && t.read("[id].t") == "x\n"
}
```
  - The same for `stage` and `unstage`, and for a file named `*.txt`.
  - `"editing after the diff was made stages what was shown"`: change the working file between `work_diff` and `stage_hunks`; the index holds the shown contents and the working file keeps the newer edit.
  - `"index changed since the diff gives Stale and writes nothing"`.
  - `"a whole_only diff is refused with Blocked and writes nothing"`, for staging and for unstaging hunks.
  - `"discard keeps staged changes"`; `"discard refuses conflicted and untracked files with Blocked"`.
  - `"a held index.lock shows Git's message and isn't retried"`.
- [ ] **Step 3:** Lane tests with `Repo.Memory`: changes run one at a time, in order; `"a change queued before switching repositories still uses its own place"`; on quit, the running change finishes and queued ones are dropped; nothing runs before `load_shell_env` returns.
- [ ] **Step 4:** Implement.
  - All of these use `run_paths`. `stage` is `git add -A`; `unstage` is `git restore --staged`, or `git rm --cached` when `HEAD` doesn't resolve; `discard` is `git restore`. A rename passes both paths to `unstage`.
  - `stage_hunks`: check that `git --literal-pathspecs ls-files -s -z -- <path>` still reports `d.old.id`, else `.Stale`. (`ls-files` can't read paths from standard input, and runs no hooks.) Then `d.with_hunks(chosen)` → `git hash-object -w --stdin` → `git update-index --add --cacheinfo <mode>,<id>,<path>`, keeping the index's mode.
  - `unstage_hunks`: `d` is the staged diff, so check `d.new.id` and write `with_hunks` of the hunks *not* chosen.
  - `load_shell_env` runs `<shell> -lic "printf '\0BLOODLINE\0'; /usr/bin/env -0"` with a 5 s limit and reads only what follows the marker. On failure, keep the current environment and report it once. The write lane calls it first, then sets `env_ready`.
  - `Git.start` finds a bare `git` through the `PATH` inside `Git.env`. Blood searches the app's own `PATH`, which from Finder means Apple's Git, for hooks too. Test: `"a git first in the environment's PATH is the one that runs"`.
- [ ] **Step 5:** Commit `feat: staging, discarding and ordered writes`

### Task 13: Commit and amend

**Files:** Create `repo/commit_tests.blood`. Modify `repo/changes.blood`, `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`.

**Interfaces — Produces:**
```blood
// added to Repo
fn commit(place: Place, message: str, amend: bool) fails { Fault }
fn amend_block(place: Place) -> Option<str> fails { Fault }        // why amend is off, or None
```

- [ ] **Step 1:** Tests: `"a line starting with # is kept"`; `"a failing hook shows its output and makes no commit"`; `"a hook running git diff --cached --name-only -- '*.js' sees the staged .js file"`; `"a hook that leaves sleep 30 running doesn't delay the commit"`; `"amend replaces the last commit"`; `"amend is blocked once pushed"` (`This commit is already on origin/main. Amending it would need a force push.`); `"amend is allowed with no upstream"`; `"amend before the first commit is blocked"` (`There is no commit to amend yet.`); `"commit with amend re-checks and refuses with Blocked"`.
- [ ] **Step 2:** Implement with `git commit -F -`, plus `--amend`. The block is `git merge-base --is-ancestor HEAD @{upstream}` exiting 0.
- [ ] **Step 3:** Commit `feat: commit and amend`

### Task 14: Working tree screen

**Files:** Create `app/view/worktree.blood`, `app/view/dialogs.blood`, `app/system.blood`, `app/worktree_tests.blood`. Modify `app/state.blood`, `app/update.blood`, `app/view/window.blood`, `app/view/diff.blood`.

**Interfaces**
- Consumes: Tasks 9 to 13
- Produces:
```blood
pub struct Notice { command: str, output: str }
pub struct Confirm { title: str, body: str, verb: str, then: Do }
pub fn open_in_editor(editor: str, path: str) needs { std.sys.Process } fails { repo.Fault }   // empty editor uses /usr/bin/open -t
// Do gains: Copy { text: str }, Edit { path: str }. The read lane runs Edit, so it now also needs std.sys.Process
```

- [ ] **Step 1:** Tests: `"staged and unstaged lists split a file changed in both"`; `"discard asks first and names the file"`; `"cancel does nothing"`; `"the message clears only after the commit succeeds"`; `"the message survives picking another commit"`; `"Commit is off with an empty message or nothing staged"`, except when amending or finishing a merge; `"turning on Amend fills in the last message only when the box is empty"`; `"a failure shows command and output with Copy"`; `"Stale refreshes and says: The file changed. Check it and try again."`; `"whole_only diffs have no hunk buttons"`; `"unreadable names have no action buttons"`.
- [ ] **Step 2:** Implement. Always refresh after a change, without waiting for the watcher. Use `v.editor` for the message. Untracked files get no discard.
- [ ] **Step 3:** Use it for real: make this task's own commit with Bloodline, staging at least one file by hunk. Compare with `git show`.
- [ ] **Step 4:** Commit `feat: working tree screen`

---

## Milestone 5: branches, merge, stash

### Task 15: Branch, merge and stash operations

**Files:** Create `repo/branch_tests.blood`, `repo/stash_tests.blood`. Modify `repo/changes.blood`, `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`.

**Interfaces — Produces:**
```blood
@derive(Copy, Eq, Show) pub enum UnfinishedKind { Merge, Rebase, CherryPick, Revert }
// added to Repo
fn switch_to(place: Place, r: core.Ref) fails { Fault }                 // a remote branch makes a tracking branch
fn create_branch(place: Place, name: str, at: str, switch: bool) fails { Fault }
fn delete_branch(place: Place, name: str, force: bool) fails { Fault }  // .Unmerged when -d refuses for that reason
fn merge(place: Place, from: str) fails { Fault }
fn unfinished(place: Place) -> Option<UnfinishedKind> fails { Fault }
fn resume(place: Place, kind: UnfinishedKind) fails { Fault }
fn abort(place: Place, kind: UnfinishedKind) fails { Fault }
fn stash_save(place: Place, message: str, untracked: bool) fails { Fault }
fn stash_apply(place: Place, s: core.Stash, drop: bool) fails { Fault }
fn stash_drop(place: Place, s: core.Stash) fails { Fault }
```

- [ ] **Step 1:** Tests: switching with a conflicting edit shows Git's message and keeps the edit; `"bad name"` with a space is refused; `"deleting an unmerged branch gives Unmerged, and force works"`; a clean merge; a conflicting merge reports `.Merge`, then stage and `resume` finish it; `abort` restores the files; a stopped rebase reports `.Rebase` even when `CHERRY_PICK_HEAD` also exists; stash with and without untracked files; a pop that conflicts keeps the stash; and `"dropping a stash that has moved gives Stale"`: save two, drop `stash@{0}` from the terminal, then drop the second through `Repo`.
- [ ] **Step 2:** Implement.
  - Merging is `git merge --no-edit`. `resume` and `abort` are `--continue` and `--abort` of `merge`, `rebase`, `cherry-pick` or `revert`.
  - Check names with `git check-ref-format --branch`.
  - `-d` failed for being unmerged when `git merge-base --is-ancestor refs/heads/<name> HEAD`, or the same against its upstream, exits 1.
  - `unfinished` looks for `rebase-merge` or `rebase-apply` first, then `MERGE_HEAD`, `CHERRY_PICK_HEAD` and `REVERT_HEAD` in `git_dir`.
  - Before `pop` or `drop`, `git rev-parse <name>` must equal `s.commit`, else `.Stale`. `apply` uses the commit id directly.
- [ ] **Step 3:** Commit `feat: branches, merge and stash`

### Task 16: Menus, banner and dialogs

**Files:** Create `app/actions.blood`, `app/actions_tests.blood`. Modify `app/update.blood`, `app/view/sidebar.blood`, `app/view/history.blood`, `app/view/worktree.blood`, `app/view/dialogs.blood`, `app/view/window.blood`.

**Interfaces — Produces:**
```blood
@derive(Copy, Eq, Show) pub enum Act { OpenRepo, Refresh, Search, WorkingTree, ToggleDiffMode, Copy, StageToggle, Discard, Commit,
    NewBranch, Switch, Merge, DeleteBranch, StashSave, StashApply, StashPop, StashDrop, Continue, Abort, EditFile, MarkResolved, Fetch, Pull, Push, Cancel, Settings, Shortcuts }
@derive(Copy, Eq) pub enum Menu { Commit, Branch, File, Stash }
pub struct Action { act: Act, label: str, menu: Option<Menu>, button: bool, key: Option<(ui.KeyIn, ui.Mods)> }   // key stays .None until Task 19
pub const ACTIONS: [Action; 27]
pub fn enabled(s: State, act: Act) -> Result<(), str>              // .Err says why not
```

- [ ] **Step 1:** Tests: `"every Act appears once in ACTIONS"`; `"no two share a shortcut"`; `"delete is off for the current branch"`; `"Unmerged leads to a confirm before force"`; `"the banner shows Merge in progress, 2 conflicts"`; `"Continue is off while conflicts remain"`; `"Mark resolved stages the file"`; `"dropping a stash and aborting ask first"`.
- [ ] **Step 2:** Implement. Menus use `ui.kit.menu_with`, opened by a right click through `v.on_input`. Buttons, menus and shortcuts all go through `ACTIONS` and `enabled`, and a disabled item shows its reason on hover. Picking a branch in the sidebar shows Switch, Merge and Delete buttons under the list. Picking a stash shows Apply, Pop and Drop.
- [ ] **Step 3:** By hand in a scratch repository: branch, conflict, resolve in an editor, continue, stash, pop, delete. Compare with `git log --graph` and `git status`.
- [ ] **Step 4:** Commit `feat: branch, merge and stash screens`

---

## Milestone 6: network

### Task 17: Fetch, pull and push

**Files:** Create `repo/sync.blood`, `repo/sync_tests.blood`. Modify `repo/repo.blood`, `repo/live.blood`, `repo/memory.blood`, `app/lanes.blood`, `app/lanes_tests.blood`, `app/update.blood`, `app/view/window.blood`, `app/view/dialogs.blood`.

**Interfaces — Produces:**
```blood
@derive(Copy, Eq) pub enum PullHow { Configured, Merge, Rebase }
// added to Repo
fn remotes(place: Place) -> Vec<str> fails { Fault }
fn fetch(place: Place, remote: Option<str>, halt: Halt) fails { Fault }
fn pull_in(place: Place, how: PullHow) fails { Fault }                         // no network; runs in the write lane
fn push(place: Place, set_upstream: Option<str>, branch: str, halt: Halt) fails { Fault }
// app/lanes.blood
pub fn network_lane(asks: std.sync.Channel<Ask>, out: std.sync.Channel<Answer>, wake: i32, latest: std.sync.Atomic<u64>, env_ready: std.sync.WaitFlag) needs { repo.Repo, Pipe }
// Do gains: Net(Ask)
```

- [ ] **Step 1:** Tests with local bare repositories as remotes: fast-forward pull; diverged with `pull.rebase` true and with false; `"diverged with no setting gives Diverged and changes nothing"`, then `.Merge` and `.Rebase` each work; push; first push sets the upstream; `"a rejected push gives Rejected"`; `"cancel ends the whole process group within 1 s"` with `GIT_SSH_COMMAND` set to a script that sleeps; `"a missing password fails at once with Git's message"`.
- [ ] **Step 2:** App tests: `"a commit runs while a fetch is waiting"`; `"pull is fetch, then pull_in"`; `"Rejected offers Pull"`; `"Diverged asks Merge or Rebase, then runs that one"`; `"several remotes ask which one"`; `"push and pull are off with no branch checked out"`; quitting cancels a running fetch.
- [ ] **Step 3:** Implement.
  - `pull_in` is `git pull . <full name>`, where the full name comes from `git rev-parse --symbolic-full-name @{upstream}` (it can be a local branch). An explicit choice adds `--no-rebase` or `--rebase`. For `.Configured`, return `.Diverged` first if `git rev-list --left-right --count HEAD...@{upstream}` shows commits on both sides and `git config --get-regexp '^(pull\.(rebase|ff)|branch\.<name>\.rebase)$'` finds nothing.
  - `fetch` and `push` run through `Git.stream`, so they can be cancelled. First change how `stream` stops: send SIGTERM to the process group, wait up to 1 s for it to end, and only then `IoChild.abort`. Killing a fetch outright left hundreds of stale `.lock` files, and the next fetch failed. Test: `"a fetch works after a cancelled one"`.
  - `push` is `git push --porcelain`, with `--set-upstream <remote> <branch>` when asked. An output line that starts with `!` and contains `[rejected]` means `.Rejected`.
- [ ] **Step 4:** Try a real fetch and push with the owner's own remote. **Ask first which repository to use.**
- [ ] **Step 5:** Commit `feat: fetch, pull and push`

---

## Milestone 7: a finished app

### Task 18: Start screen and settings

**Files:** Create `app/settings.blood`, `app/settings_tests.blood`, `app/view/start.blood`. Modify `app/system.blood`, `app/main.blood`, `app/state.blood`, `app/update.blood`, `app/lanes.blood`.

**Interfaces — Produces:**
```blood
@derive(std.Json) pub struct Settings { version: u64 = 1, recent: Vec<str> = [], sidebar: f32 = 220.0, history: f32 = 0.5, files: f32 = 320.0,
                                        split_diff: bool = false, editor: str = "", git: str = "git", width: f32 = 1280.0, height: f32 = 800.0 }
pub fn load(path: str) -> (Settings, Option<str>) needs { std.sys.Fs }     // the second value is a warning to show
pub fn save(path: str, s: Settings) needs { std.sys.Fs } fails { std.sys.IoError }
pub fn reduced_motion() -> bool needs { std.sys.Process }
// Do gains: PickFolder, SaveSettings. The read lane runs SaveSettings, so it now also needs std.sys.Fs
```

- [ ] **Step 1:** Tests: `"a missing file gives defaults and no warning"`; `"a broken file is kept as settings.json.bad and gives defaults"`; `"unknown fields are ignored"`; `"recent keeps 12, newest first, no repeats"`; `"a missing recent folder is greyed out and can be removed"`; `"opening a folder that isn't a repository shows Git's message on the start screen"`; `"git older than 2.40, or missing, says so with the path tried"`.
- [ ] **Step 2:** Implement at `~/Library/Application Support/Bloodline/settings.json`, written with `Fs.write_atomic` from the read lane one second after the last change, and on quit. A settings dialog edits the editor command and the path to `git`. A new `git` path is used from the next launch, and the dialog says so. The Open button uses `ui.desktop.open_files` with folders only. `reduced_motion` is `defaults read com.apple.universalaccess reduceMotion` printing `1`. A missing key means off. Read it once before the window opens and pass it as `WindowSpec.motion`.
- [ ] **Step 3:** Commit `feat: start screen and settings`

### Task 19: Shortcuts

**Files:** Modify `app/actions.blood`, `app/actions_tests.blood`, `app/view/window.blood`, `app/view/dialogs.blood`

- [ ] **Step 1:** Tests: `"every Act has a button or a shortcut"`, since a menu item alone isn't enough; `"shortcuts don't fire while typing in a field, except Cmd ones"`; `"Escape closes the top dialog only"`; `"arrow keys move the selection and keep it in view"`.
- [ ] **Step 2:** Implement: Cmd-O open, Cmd-R refresh, Cmd-F search, Cmd-1 working tree, Cmd-D unified or split, Cmd-C copy, Space stage or unstage, Cmd-Enter commit, Cmd-B new branch, Cmd-Shift-S stash, Cmd-E edit file, Cmd-Shift-F fetch, Cmd-Shift-L pull, Cmd-Shift-P push, Cmd-comma settings, Cmd-/ shortcut list. The list is drawn from `ACTIONS`.
- [ ] **Step 3:** Commit `feat: keyboard shortcuts`

### Task 20: Bloodline.app and final measurements

**Files:** Create `scripts/bundle.sh`, `scripts/speed.sh`, `README.md`. Modify `app/main.blood`.

- [ ] **Step 1:** `scripts/bundle.sh` builds `--release` into `build/Bloodline.app`, with an `Info.plist` holding `CFBundleIdentifier` `local.bloodline`, `CFBundleName` `Bloodline`, `LSMinimumSystemVersion` `15.0` and `NSHighResolutionCapable` true, then signs it for this Mac only with `codesign -s -`.
- [ ] **Step 2:** Open it from Finder, not a terminal. Commit in a scratch repository whose hook needs a tool found only through the login shell's `PATH`. It must succeed.
- [ ] **Step 3:** `scripts/speed.sh REPO` runs with `BLOODLINE_TRACE=1` and prints `first_rows_frame`, `status_ms`, `diff_ms`, and the scroll test numbers for history and for a diff. On about 5,000 commits: rows by the window's second frame, status within 300 ms, a diff within 50 ms, and no larger share of late frames than an empty window.
- [ ] **Step 4:** Build a 100,000-commit repository with `git fast-import`. It must open, scroll and search without a stall over 100 ms once loaded.
- [ ] **Step 5:** `README.md`: what it is, how to build and test, the limits from the design's "Not in phase 1", and the measured numbers.
- [ ] **Step 6:** The owner uses it for a day. Fix what they find, then commit `feat: Bloodline.app`.

After this, design phase 2.
