# HackerRank endpoints

Undocumented. Observed with `curl` on 2026-12-29. No bot protection blocked any
request. Sample responses are in `tests/fixtures/hackerrank/`.

Site: `https://www.hackerrank.com`. `$C` = `/rest/contests/master`.
Authenticated requests send `Cookie: _hrank_session=…`.

## Session

| Need | Request | Response |
|------|---------|----------|
| Login state | `GET $C/hackers/me` | 200 both ways. `model` is `null` when logged out, else `model.username` |
| CSRF token | `GET /prefetch_data?contest_slug=master` with the cookie | `_csrf_token`. The session cookie is not rotated |

POST requests send `X-CSRF-Token` and `Content-Type: application/json`.

## Run

`POST $C/challenges/{slug}/compile_tests`
`{"code": "...", "language": "go", "customtestcase": false}` → `model.id`

Poll `GET $C/challenges/{slug}/compile_tests/{id}`. `model.status` 0 = pending,
1 = done. When done:

- Compile error: `result` 1, `compilemessage` set, `testcase_status` empty.
- Otherwise `testcase_status[i]` 1 = passed, 0 = failed, with
  `testcase_message[i]`, `stdin[i]`, `stdout[i]`, `expected_output[i]`.
  `result` is 0 even for a wrong answer.

## Submit

`POST $C/challenges/{slug}/submissions` `{"code", "language"}` → `model.id`

Poll `GET $C/challenges/{slug}/submissions/{id}`. `model.status` is a string:
`Processing`/`Queued` pending, `Accepted` or a failure name when done. Fields:
`status_code`, `testcase_status`, `testcase_message`, `compile_message`,
`display_score`. No input or output is returned.

## Code

`code` is the whole program. The judge does not add template head or tail: a Go
function body alone fails with `expected 'package', found 'func'`.

## List

`GET $C/tracks/{track}/challenges?offset=&limit=&filters[...][]=` →
`models`, `total`. With the cookie each model has `solved` (boolean) and
`filters[status][]=solved|unsolved` works. Without it, `solved` returns nothing and
`unsolved` returns everything.

## Account

`{u}` = username.

| Need | Request | Shape |
|------|---------|-------|
| Profile | `GET $C/hackers/{u}/profile` | `model` |
| Badges | `GET /rest/hackers/{u}/badges` | `models[]`: `badge_name`, `stars`, `solved`, `hacker_rank` |
| Score and rank | `GET /rest/hackers/{u}/scores_elo` | array: `name`, `slug`, `practice.score`, `practice.rank` |
| Recently solved | `GET /rest/hackers/{u}/recent_challenges?limit=5&response_version=v2` | `models[]`: `name`, `ch_slug`, `created_at` |
| Recent submissions | `GET $C/submissions/?offset=0&limit=5` | `models[]`: `challenge.name`, `language`, `status`, `time_ago` |
