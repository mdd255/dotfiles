# HackerRank in Neovim Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Log in, filter, read, solve, run, submit and review HackerRank practice inside Neovim.

**Architecture:** Pure Lua modules under `lua/config/features/hackerrank/`, talking to HackerRank's undocumented REST endpoints through `curl`. Pure logic (query, HTML, solution file, results) is separate from network and UI, and is spec-tested headless.

**Tech Stack:** Neovim 0.12, `vim.system`, `curl`, `snacks.picker`.

**Spec:** `docs/superpowers/specs/2026-12-29-hackerrank-nvim-design.md`

## Global Constraints

- All paths are relative to `lazyvim/`. Work on branch `feat/hackerrank`, cut from `main`.
- No new plugin or runtime dependency. `curl` only.
- Base URL: `https://www.hackerrank.com/rest/contests/master`.
- The session cookie never appears in the repo, logs, notifications, fixtures or `curl` arguments. It lives in `stdpath("data")/hackerrank/session`, mode 0600.
- An existing solution file is never overwritten.
- No network call blocks the editor.
- Languages: `typescript` (`.ts`), `go` (`.go`), `mysql` (`.sql`).
- Specs: `nvim --headless -u NONE -l tests/<name>_spec.lua`, plain `assert`, starting with `package.path = "lua/?.lua;lua/?/init.lua;" .. package.path`. Success is exit code 0.
- Format with `stylua` before each commit. End commit messages with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`.
- Live submissions are limited to `solve-me-first` (TypeScript, Go) and `revising-the-select-query` (MySQL). Anything else needs the user's approval.

## Review Focus

1. Expired cookie during run or submit: one "log in again" message, code stays saved.
2. HTML or 403 bot-block page instead of JSON: says the request was blocked, no Lua error.
3. Pasted cookie with a `Cookie:` prefix, surrounding quotes or a newline: normalised; anything with a line break or `"` left inside is rejected.
4. Run or submit pressed twice, or the buffer closed while polling: second press refused, result still shown.
5. Result never finishes: polling stops at a timeout with a message.

---

### Task 1: Probe run, submit and account endpoints

Throwaway script. It decides whether approach 1 survives.

**Files:**
- Create: `tests/fixtures/hackerrank/*.json`, `docs/superpowers/specs/hackerrank-endpoints.md`
- Scratch (not committed): a probe script outside the repo

**Interfaces:**
- Produces: the endpoints document (method, path, headers, body, response fields, the status values for pending, accepted, wrong answer and compile error) and these fixtures: `run_ts_ok.json`, `run_go_wrong.json`, `run_go_compile_error.json`, `submit_ok.json`, `run_mysql.json`, `auth_me.json`, `account_*.json`.

- [ ] **Step 1: Ask the user for the cookie**

Ask them to run, in their own terminal, then paste the `_hrank_session` value and press Ctrl-D:
`mkdir -p ~/.local/share/nvim/hackerrank && (umask 077; cat > ~/.local/share/nvim/hackerrank/session)`
Wait for them.

- [ ] **Step 2: Probe login state and CSRF**

Candidates, to be confirmed: `GET https://www.hackerrank.com/rest/hackers/me`; CSRF token from `<meta name="csrf-token">` on a challenge page, sent as `X-CSRF-Token`. Pass the cookie with `curl -K -` on stdin.

- [ ] **Step 3: Probe run and submit**

Candidates: `POST /challenges/{slug}/compile_tests` and `POST /challenges/{slug}/submissions` with `{"code","language"}`, each polled with `GET .../{id}`. Determine whether `code` must include template head and tail. `solve-me-first` has no `typescript_template`, so write the program by hand.

- [ ] **Step 4: Probe account data**

Find endpoints for username, badges, score and rank per track, and recent submissions. Record any item with no working endpoint and tell the user.

- [ ] **Step 5: Gate**

If run or submit is blocked for `curl`, stop, tell the user, and do not start Task 2 (spec: move to approach 2).

- [ ] **Step 6: Save fixtures and document**

Strip names, emails, ids, usernames, avatars and tokens.
Run: `grep -rniE "hrank_session|csrf|@" tests/fixtures/hackerrank`
Expected: no matches.

- [ ] **Step 7: Commit** `docs: record hackerrank endpoints and fixtures`

### Task 2: Pure helpers: query and HTML

**Files:**
- Create: `lua/config/features/hackerrank/query.lua`, `lua/config/features/hackerrank/html.lua`, `tests/fixtures/hackerrank/statement_{warmup,sql}.html`
- Test: `tests/hackerrank_query_spec.lua`, `tests/hackerrank_html_spec.lua`

**Interfaces:**
- Produces: `query.build(track: string, filters: {status?: string[], skills?: string[], difficulty?: string[], subdomains?: string[]}, offset: integer, limit: integer): string` (path from `/tracks/...`)
- Produces: `html.to_markdown(html: string): string[]` (lines)

- [ ] **Step 1: Failing tests**

```lua
local q = require("config.features.hackerrank.query")
assert(q.build("algorithms", {}, 0, 50) == "/tracks/algorithms/challenges?offset=0&limit=50")
assert(q.build("sql", { difficulty = { "easy" }, skills = { "SQL (Basic)" } }, 50, 50)
  == "/tracks/sql/challenges?offset=50&limit=50&filters%5Bskills%5D%5B%5D=SQL%20%28Basic%29&filters%5Bdifficulty%5D%5B%5D=easy")
```

Filter order in the output is fixed: status, skills, difficulty, subdomains.

```lua
local h = require("config.features.hackerrank.html")
local function md(s) return table.concat(h.to_markdown(s), "\n") end
assert(md("<p>a &lt; b &amp;&amp; c</p>") == "a < b && c")
assert(md("<pre><code>1\n  2</code></pre>") == "```\n1\n  2\n```")
assert(md("<ul><li>x</li><li><code>y</code></li></ul>") == "- x\n- `y`")
assert(md("<p><strong>Constraints</strong></p><p>1 ≤ n ≤ 10<sup>5</sup></p>") == "**Constraints**\n\n1 ≤ n ≤ 10^5")
assert(md("<style>p{}</style><svg><g/></svg>") == "")
```

Also feed both fixtures (public `body_html` of `solve-me-first` and `revising-the-select-query`) and assert no `<div`, `<span` or `&nbsp;` remains and every sample value in them is present.

- [ ] **Step 2: Run both specs**, expect FAIL "module not found"
- [ ] **Step 3: Implement** with `gsub` passes; protect `<pre>` blocks before touching whitespace. Tables become Markdown tables (SQL statements use them).
- [ ] **Step 4: Run both specs**, expect exit 0
- [ ] **Step 5: Commit** `feat: add hackerrank query and statement helpers`

### Task 3: Solution files

**Files:**
- Create: `lua/config/features/hackerrank/solution.lua`
- Test: `tests/hackerrank_solution_spec.lua`

**Interfaces:**
- Produces:
  - `solution.LANGS`: `{ typescript = { ext = "ts", comment = "//" }, go = { ext = "go", comment = "//" }, mysql = { ext = "sql", comment = "--" } }`
  - `solution.path(root, track, slug, lang): string` → `root/track/slug/solution.ext`
  - `solution.compose(model: table, lang: string): string` (`model` is the challenge detail, fields `{lang}_template_head|_template|_template_tail`)
  - `solution.extract(text: string, lang: string): string?, string?` (code, error)
  - `solution.open_or_create(path, content): boolean` (true if created)

- [ ] **Step 1: Failing test**

```lua
local s = require("config.features.hackerrank.solution")
assert(s.path("/r", "sql", "a-b", "mysql") == "/r/sql/a-b/solution.sql")
local m = { go_template_head = "package main", go_template = "func f() {}", go_template_tail = "func main() {}" }
local text = s.compose(m, "go")
assert(text == "package main\n// hr:begin\nfunc f() {}\n// hr:end\nfunc main() {}\n")
assert(s.extract(text, "go") == "func f() {}")
assert(s.compose({}, "typescript") == "// hr:begin\n\n// hr:end\n")
for _, bad in ipairs({ "x", "// hr:begin\nx", text .. "// hr:end\n", "// hr:end\n// hr:begin\n" }) do
  local code, err = s.extract(bad, "go")
  assert(code == nil and err:match("marker"))
end
local p = vim.fn.tempname() .. "/a/solution.go"
assert(s.open_or_create(p, "one") == true)
assert(s.open_or_create(p, "two") == false)
assert(vim.fn.readfile(p)[1] == "one")
```

A marker is a line whose trimmed text is `<comment> hr:begin` or `<comment> hr:end`, so a formatter may re-indent it. If Task 1 found that head and tail must be sent, `extract` returns the whole file without marker lines; adjust that one assertion and record why.

- [ ] **Step 2: Run**, expect FAIL
- [ ] **Step 3: Implement**
- [ ] **Step 4: Run**, expect exit 0
- [ ] **Step 5: Commit** `feat: add hackerrank solution files`

### Task 4: Client, session and login

**Files:**
- Create: `lua/config/features/hackerrank/api.lua`, `lua/config/features/hackerrank/init.lua`, `lua/config/keymaps/hackerrank.lua`
- Modify: `lua/config/keymaps.lua` (require it, as the other keymap files are), `lua/plugins/which-key.lua` (add `{ "<Leader>H", group = " HackerRank" }`)
- Test: `tests/hackerrank_api_spec.lua`

**Interfaces:**
- Consumes: endpoints document
- Produces:
  - `api.clean_cookie(raw: string): string?, string?`
  - `api.decode(http_status: integer, body: string): table?, string?` errors: `"expired"`, `"blocked"`, `"http <n>"`
  - `api.request(method, path, body?: table, cb: fun(data?: table, err?: string))`; `cb` runs on the main loop. A path starting `/rest/` is taken from the site root, others from the contest base.
  - `api.save_session(cookie: string)`, `api.has_session(): boolean`
  - `init.setup(opts?: {root?: string, lang?: string, tracks?: string[]})`, `init.config` with defaults `~/hackerrank`, `"typescript"`, `{"algorithms","data-structures","mathematics","sql"}`
  - `:HackerRank <login|list|run|submit|account>` dispatching to `init.actions[name]`, with completion; keys `<Leader>Hi` login, `Hl` list, `Hr` run, `Hs` submit, `Ha` account

- [ ] **Step 1: Failing test**

```lua
local api = require("config.features.hackerrank.api")
assert(api.clean_cookie("Cookie: _hrank_session=abc; x=1\n") == "_hrank_session=abc; x=1")
assert(api.clean_cookie('"abc"') == "_hrank_session=abc")
assert(api.clean_cookie("a\nb") == nil and api.clean_cookie('a"b') == nil and api.clean_cookie("") == nil)
assert(select(2, api.decode(401, "{}")) == "expired")
assert(select(2, api.decode(403, "<html>Just a moment...</html>")) == "blocked")
assert(select(2, api.decode(200, "<html></html>")) == "blocked")
assert(api.decode(200, '{"model":1}').model == 1)
```

Add a case for the logged-out response recorded in Task 1. Also stub `vim.system` and assert no element of the argv contains the cookie.

- [ ] **Step 2: Run**, expect FAIL
- [ ] **Step 3: Implement**

Cookie and CSRF headers go in a `curl -K -` config on stdin; the JSON body goes through `--data-binary @<0600 temp file>`, removed afterwards. `--max-time 30`. Login uses `vim.fn.inputsecret`, saves only after the login-state request succeeds. Error messages: expired → `Session expired. Run :HackerRank login`; blocked → `HackerRank blocked the request`.

- [ ] **Step 4: Run**, expect exit 0. Then `nvim`, `:HackerRank login`, expect a success notification (user does this).
- [ ] **Step 5: Commit** `feat: add hackerrank client and login`

### Task 5: Problem list and solving view

**Files:**
- Create: `lua/config/features/hackerrank/list.lua`, `lua/config/features/hackerrank/problem.lua`
- Modify: `lua/config/features/hackerrank/init.lua`
- Test: `tests/hackerrank_list_spec.lua`

**Interfaces:**
- Consumes: `query.build`, `html.to_markdown`, `solution.*`, `api.request`, `init.config`
- Produces:
  - `list.items(models: table[]): {slug, track, subdomain, name, difficulty, score, solved: boolean, text}[]`
  - `list.load_state(path): {track: string, filters: table}`, `list.save_state(path, state)` (file: `stdpath("data")/hackerrank/state.json`)
  - `list.open()`, `problem.open(item)`
  - On a solution buffer: `vim.b.hackerrank = { slug = string, lang = string }`

- [ ] **Step 1: Failing test**

```lua
local list = require("config.features.hackerrank.list")
local it = list.items({ { slug = "a", name = "A", difficulty_name = "Easy", max_score = 10,
  track = { slug = "warmup" }, user_score = 0 } })[1]
assert(it.slug == "a" and it.difficulty == "Easy" and it.score == 10 and it.subdomain == "warmup" and it.solved == false)
local p = vim.fn.tempname()
assert(list.load_state(p).track == "algorithms")
vim.fn.writefile({ "not json" }, p)
assert(list.load_state(p).track == "algorithms")
list.save_state(p, { track = "sql", filters = { difficulty = { "easy" } } })
assert(list.load_state(p).filters.difficulty[1] == "easy")
```

Set `solved` from the field Task 1 or a logged-in list response shows (`status` or `solved_score`), and assert that case too.

- [ ] **Step 2: Run**, expect FAIL
- [ ] **Step 3: Implement the picker**

`snacks.picker`, sized with `layout.custom_layout`. Keys: `<C-t>` track, `<C-s>` status, `<C-l>` skill, `<C-d>` difficulty, `<C-b>` subdomain (each a `picker.menu_picker` with an "all" entry), `<C-n>` next page (50 per page). Skill and subdomain choices are collected from the track's unfiltered pages, once per session. Changing a filter saves state and reopens. Status without a session shows the login message.

- [ ] **Step 4: Implement `problem.open`**

Fetch detail, pick `init.config.lang` (`mysql` when the track is `sql`), `open_or_create`, edit the file, open a read-only Markdown scratch split on the left. `<Leader>HL` switches language between `typescript` and `go`, opening that file. If the challenge's `languages` lacks the choice, say so and stop.

- [ ] **Step 5: Run the spec**, expect exit 0. Live: `:HackerRank list`, open `solve-me-first`, expect statement left, `solution.ts` right with markers.
- [ ] **Step 6: Commit** `feat: add hackerrank problem list and view`

### Task 6: Run and submit

**Files:**
- Create: `lua/config/features/hackerrank/result.lua`, `lua/config/features/hackerrank/judge.lua`
- Modify: `lua/config/features/hackerrank/init.lua`
- Test: `tests/hackerrank_judge_spec.lua`

**Interfaces:**
- Consumes: `solution.extract`, `api.request`, `vim.b.hackerrank`, Task 1 fixtures
- Produces:
  - `result.parse(model: table): { done: boolean, status: string, compile_error?: string, cases: {ok: boolean, input?: string, expected?: string, actual?: string}[] }`
  - `result.lines(parsed): string[]`
  - `judge.send(kind: "run"|"submit", buf?: integer)`; `judge.opts = { interval_ms = 2000, timeout_ms = 60000 }`

- [ ] **Step 1: Failing test**

For each fixture, decode it and assert: `run_ts_ok` → `done`, every case `ok`; `run_go_wrong` → a case with `ok == false` and both `expected` and `actual` non-empty; `run_go_compile_error` → `compile_error` non-empty; `submit_ok` → `done`, `status == "Accepted"`; `run_mysql` → `expected` and `actual` present. `result.parse({})` → `done == false`.

Stub `api.request` to never finish, set `judge.opts = { interval_ms = 10, timeout_ms = 50 }`, call `send` twice on a tagged buffer: assert one POST, one "already running" notification, then one "timed out" notification within 500ms.

- [ ] **Step 2: Run**, expect FAIL
- [ ] **Step 3: Implement**

`send` writes the buffer, extracts, posts, polls with `vim.defer_fn`, and shows `lines` in a bottom scratch split reused between runs. On a marker error nothing is posted. The busy flag clears on every exit path.

- [ ] **Step 4: Run**, expect exit 0. Live: run and submit `solve-me-first`, expect Accepted.
- [ ] **Step 5: Commit** `feat: add hackerrank run and submit`

### Task 7: Account summary

**Files:**
- Create: `lua/config/features/hackerrank/account.lua`
- Modify: `lua/config/features/hackerrank/init.lua`, `README.md` (commands, keys, how to get the cookie)
- Test: `tests/hackerrank_account_spec.lua`

**Interfaces:**
- Consumes: `api.request`, `account_*.json`
- Produces: `account.lines(data: {profile?: table, badges?: table, tracks?: table, recent?: table}): string[]`, `account.open()`

- [ ] **Step 1: Failing test**

Build `data` from the fixtures and assert the joined lines contain the sanitised username, each badge name, each track's score and rank, and each recent challenge name. `account.lines({})` returns lines without error.

- [ ] **Step 2: Run**, expect FAIL
- [ ] **Step 3: Implement**; fetch in parallel, render once all return, omit a section whose request failed. Read-only scratch window, `q` closes.
- [ ] **Step 4: Run every `tests/hackerrank_*_spec.lua`**, expect exit 0. Live: `:HackerRank account`.
- [ ] **Step 5: Commit** `feat: add hackerrank account summary`
