# redmine_gantt_speedup

[![Redmine](https://img.shields.io/badge/Redmine-6.0%20%7C%206.1%20%7C%207.0-B32024?logo=redmine)](https://www.redmine.org/)
[![tests](https://github.com/yukkes/redmine_gantt_speedup/actions/workflows/tests.yml/badge.svg)](https://github.com/yukkes/redmine_gantt_speedup/actions/workflows/tests.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](MIT-LICENSE)
[![Code style: RuboCop](https://img.shields.io/badge/code_style-rubocop-brightgreen.svg)](https://github.com/rubocop/rubocop)

A Redmine plugin that removes the N+1 queries of the gantt chart and the
roadmap. The pages render the same HTML as core; only the number of queries
and the CPU time change.

- Redmine 6.0 / 6.1 / 7.0
- No settings, no database tables, no migrations. Install it and restart Redmine.

## Results

Measured on a copy of a production database (34,563 issues in the project,
675 of them open, 56 shared versions) with Redmine 7.0 on AWS Fargate (ARM64)
and Aurora PostgreSQL Serverless v2. Each value is one request by a non-admin
member, measured in the same process with and without the patches.

| Page | vCPU | Without the plugin | With the plugin |
|---|---|---|---|
| Gantt chart (default query: open issues) | 0.25 | 30.1 s, 4,301 queries | 8.0 s, 162 queries |
| Gantt chart (default query: open issues) | 1 | 8.5 s, 4,301 queries | 1.8 s, 159 queries |
| Gantt chart (all statuses, 24 months) | 0.25 | 11.1 s, 818 queries | 7.3 s, 109 queries |
| Roadmap | 0.25 | 19.8 s, 3,021 queries | 3.2 s, 130 queries |
| Roadmap | 1 | 5.5 s, 3,009 queries | 0.7 s, 130 queries |

The time left with the plugin is mostly spent rendering the HTML of the chart
(about 2 MB for 1,000 rows). The version page (`/versions/:id`) is not faster,
because its cost is rendering the issue list, not queries.

## How it works

The plugin prepends three patches. Each one keeps core's logic and only
changes how the records are loaded.

**Version progress** (`FixedIssuesExtension`). Every version row on the gantt
chart and the roadmap calls `Version#completed_percent`, `#closed_percent` and
`#behind_schedule?`. Core loads the issues of the version, and for each parent
issue `Issue#total_estimated_hours` runs one `SUM` query. `issues_progress`
then reloads the open and the closed issues through `open(open)`, which drops
the memoized sums, so the same `SUM` runs several times per row. The plugin
loads the issues once, gets the sums of all parent issues with one grouped
query (with the same visibility condition, `Issue.visible`), and splits open
and closed issues in memory.

**Issue sorting** (`Redmine::Helpers::Gantt.sort_issues!`). Core builds the
sort key of each issue by walking up `issue.parent`, one query per level and
per issue. The plugin loads the missing ancestors level by level and builds
the same keys.

**Child issues** (`Issue#children`). The subject of each parent issue on the
gantt chart checks `issue.children`, which runs one query each time (and again
for each pass over the rows). The plugin loads the children of all parent
issues of the chart with one query and returns them as an already loaded
relation. Chaining, such as `issue.children.open`, builds a new relation and
queries as usual. Only the issue objects of the chart being rendered are
affected.

## Installation

```sh
cd /path/to/redmine/plugins
git clone https://github.com/yukkes/redmine_gantt_speedup.git
```

Restart Redmine. There is nothing to migrate or configure.

To uninstall, remove the `plugins/redmine_gantt_speedup` directory and restart
Redmine.

## Tests

The tests compare the results with core in the same process. While
`GanttSpeedup.without { ... }` runs, the patches call core's code as is.

- Version progress (`completed_percent`, `closed_percent`, `behind_schedule?`)
  is the same as core for anonymous, admin and member users, including a child
  issue in a private project.
- The HTML of the gantt chart and the roadmap is the same as core.
- `sort_issues!` returns the same order as core, and the number of queries
  goes down.

Run them with Docker or Podman:

```sh
bin/build                                   # Redmine 7.0
bin/build --build-arg REDMINE_VERSION=6.1   # another version
bin/test
```

## License

MIT. See [MIT-LICENSE](MIT-LICENSE).
