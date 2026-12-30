# Glossary

**Change**: a command that makes cached data stale, stated by the kind of what is stale.

**Mutation**: a change that also reopens a picker. Terminal commands and one-off commands are not mutations: they are changes that only drop.

**Item action**: something that can be done with the items picked from a list. It takes each of them, only one, or all together, and what it changes is stale afterwards, even when it runs in a terminal.

**Script run**: one run of a `package.json` script in a project: its command, its place in the history and its output. Running it again and showing its output act on it.

**Resource list**: a picker over loaded items (a cached resource or any other source), with filters, refresh and its own keys, that a change to its items can reopen: confirming a choice hands on the way to reopen it. Over a repo's data, it stays in the flow repo it was opened in until it is opened anew.

**Repo account**: the GitHub login that matches the repo's git user name, under which GitHub data is read and changed. When it cannot be used, reads go ahead with a warning and changes made to GitHub through `gh` are refused.

**Item source**: what a form field offers to complete with. A form asks it once, and again only when a field it depends on changes. A source that fails to load is not one with no items: only the latter refuses a choice.

**Field kind**: what a form field's value is: a choice (one item), a list (comma separated items) or text (anything, kept as typed, items are hints).

**Flow repo**: the repo a git or GitHub flow was opened in. Everything the flow reads and changes is there, wherever Neovim is by then. A git flow runs from the directory it was started in, so that `.` keeps its meaning. A record listed from a repo carries it, and its actions act through the flow repo of that record.
