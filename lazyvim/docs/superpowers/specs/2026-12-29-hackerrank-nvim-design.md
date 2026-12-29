# HackerRank in Neovim: design

Status: draft, awaiting approval.

## Intent

Daily HackerRank practice without leaving Neovim. The measure of success is how
little friction sits between "I want to practise" and "submitted".

## Goals

- Log in to HackerRank.
- List problems with the same filters the website offers.
- Read a problem.
- Solve it in a split next to the statement.
- Run tests.
- Submit.
- See a summary of the account.

## Non-goals (builder's proposal, not requested)

- Contests, certifications and interview kits.
- Custom test input. "Run test" means the sample tests HackerRank runs.
- Editorials, discussions and leaderboards.
- Publishing as a standalone plugin.
- Preparation kits.
- Languages other than TypeScript, Go and SQL.

## Anti-goals

- The session cookie ending up in the dotfiles repo, in logs, in notifications
  or in the process list.
- Overwriting a solution the user has already written.
- Freezing the editor while waiting on the network.

## Approaches

1. **Pure Lua, `curl` and a pasted session cookie.** Light, no extra runtime,
   reuses existing helpers. Fails if bot protection blocks `curl`. **Chosen.**
2. **Lua UI with a Python helper.** May pass bot protection by imitating a
   browser. Two languages and a dependency to install.
3. **Lua with a real browser for login and submit.** Most robust against bot
   protection and can capture the cookie. Heaviest, slowest, breaks on page
   changes.

Chosen by the user: 1. Fallback if `curl` is blocked on run or submit: stop, tell
the user, and move to approach 2.

## Constraints

- There is no official API. All endpoints are undocumented and may change.
- Lives in this LazyVim config, following its patterns: modules under
  `lua/config/features/`, keymaps under `lua/config/keymaps/`, pickers through
  `snacks`, specs run with `nvim --headless -u NONE -l tests/<name>_spec.lua`.
- No new plugin or runtime dependency. `curl` only.

## What is known about the endpoints

Base: `https://www.hackerrank.com/rest/contests/master`. Checked without login
on 2026-12-29:

| Need | Request | Result |
|------|---------|--------|
| List | `GET /tracks/{track}/challenges?offset=&limit=` | works, returns `total` |
| Filter | `filters[difficulty][]`, `filters[subdomains][]`, `filters[skills][]` | works |
| Filter | `filters[status][]` | returns nothing without login |
| Detail | `GET /challenges/{slug}` | works; has `body_html` and per-language `*_template`, `*_template_head`, `*_template_tail` |

Not checked: login state, run tests, submit, results polling, account summary,
CSRF handling.

## Build order

The first step is a throwaway probe using `curl` and the session cookie, which
the user saves to the path given under Login. The user has agreed that run and
submit are tested on their real account. It submits `solve-me-first` in
TypeScript and Go, and `revising-the-select-query` in MySQL. It establishes the
request shapes (including whether template head and tail are sent) and whether
approach 1 works at all. Nothing else is built until it passes. Captured responses, with
personal data removed, become test fixtures.

## Design

### Login

`:HackerRank login` prompts for the session cookie with hidden input, checks it
against an authenticated endpoint, and stores it in
`stdpath("data")/hackerrank/session` with mode 0600. Requests hand the cookie to
`curl` on stdin, never as an argument. An expired session produces one clear
message that says to log in again. Listing and reading work without a login.

### Problem list

A `snacks` picker showing name, difficulty, subdomain, score and solved state.
Filters mirror the website: track, status, skill, difficulty and subdomain.
They are changed from inside the picker and remembered between sessions. The
list loads page by page.

### Solving

Opening a problem shows the statement as Markdown in one split and the solution
file in the other. The HTML to Markdown conversion must keep samples,
constraints and code blocks readable.

Solutions are real files, so LSP and formatting work:
`~/hackerrank/<track>/<slug>/solution.<ext>`. One directory per problem keeps Go
from reporting `main` redeclared. The directory is configurable.

A new file holds the full program: template head, editable template and tail,
with comment markers around the editable part. Run and submit send what the
website would send: the whole file without the marker lines, edits outside the
markers included. If a marker is missing or duplicated, nothing is sent and the
user is told why. Some problems have no head or tail. An existing file is opened
untouched.

Supported: TypeScript (`.ts`), Go (`.go`) and SQL in the MySQL dialect (`.sql`).
The default is configurable and can be switched per problem. SQL problems are
MySQL only.

### Run and submit

Both save the buffer, send it, poll until HackerRank finishes and show the
result in a result window: each test case's status, and for failed sample tests
the input, expected output and actual output, plus compiler errors.

### Account summary

A read-only window with what the account endpoints provide: username, badges,
score and rank per track, and recent submissions. Items with no working endpoint
are left out and reported to the user.

### Commands and keys

`:HackerRank <login|list|run|submit|account>`, with keymaps under `<leader>H`.

## Testing

Specs for the pure parts: building filter queries, HTML to Markdown, parsing
results from fixtures, solution file paths, and never overwriting a file.
Network calls are not made in specs.

## Left to the builder

Module split, window sizes, keys inside the picker, polling interval and
timeouts, and the exact statement and result layouts.
