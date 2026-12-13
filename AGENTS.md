# Instructions for coding agents

This repository is a KPlan package library: application packages in KCL, one directory each,
test instances in `apps/`, checked with `make check`.

To create or change a package, e.g. from an application's docker-compose file, follow
`.claude/skills/kplan-package/SKILL.md` and the references next to it:

- `references/compose-mapping.md`: compose services and keys to KPlan;
- `references/file-layout.md`: the exact structure of a package's files;
- `references/schema-cheatsheet.md`: the attributes and their values.

Verify every change with `make check P=<name>`. Don't commit, tag, release or push unless asked.
