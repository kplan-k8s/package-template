---
name: kplan-package
description: Create or update a KPlan application package (KCL) in a package library made from the KPlan package template, e.g. from an application's docker-compose file, its container image and its documentation. Use when asked to package an application for KPlan, convert a compose file to KPlan, add a package to this library, or change an existing one (new settings, images, storage, database).
---

# Creating a KPlan package

A KPlan package describes **what** an application needs: containers, ports, probes, settings,
storage, databases, secrets. **Where** it runs (storage classes, gateways, sizes, secret stores)
is the platform's business; an engine turns both into Kubernetes manifests. A package never names
cluster specifics.

This repository is a package library: one directory per package, test instances in `apps/`,
`make check` to verify. Read the README's "Your own packages" once if you haven't.

The result is a **starting point** that renders and passes `make check`, not a finished package:
the developer reviews it, and some choices need their judgement. Where there are several sound
options (the application's built-in SQLite or the platform's database, settings kept in the
application or in the package), take the simpler one, say so in the report and move on.

## Workflow

1. **Collect the facts.** From the compose file (and `.env`, `env_file`s), the application's
   documentation, and the image: `docker image inspect` if available, else the image's
   Dockerfile upstream (`USER`, `EXPOSE`, `ENTRYPOINT`, `HEALTHCHECK` and the script it calls).
   Note for each container: image and tag, ports, environment, volumes, user, healthcheck,
   command, dependencies. Also find out:
   - whether the application migrates its database itself on start (then no migration task);
   - whether a first start asks interactive questions (setup wizard, database choice) that an
     environment variable answers: set it;
   - whether the image runs as non-root (a numeric `USER`, a documented rootless variant).

   List what you could not determine.
2. **Map it** with [compose mapping](references/compose-mapping.md): which containers become
   components, which are platform services (databases, Redis, mail, LDAP, OIDC), what becomes
   storage, configuration files, secrets.
3. **Decide the settings** an instance owner may change: few, in the application's terms (log
   level, features, a mail sender), each with a default. Everything else is fixed in the package.
4. **Ask** before writing if a decision is not yours to make (see "Ask, don't guess").
5. **Write the package** in `<category>/<name>/`: `kplan.yaml` and `main.k`, exactly in the
   [file layout](references/file-layout.md); use the [schema cheat
   sheet](references/schema-cheatsheet.md) and nothing else for attribute names.
6. **Write a test instance**: `apps/<name>/kplan.yaml` (the package by `path`) and
   `apps/<name>/main.k` with typical settings, binding every storage requirement
   (`persistence`) and setting the optional settings that add parts (mail, secrets), so that the
   check renders them; optionally `<category>/<name>/<name>_test.k`.
7. **Set the version**: `make version P=<name>` (from the image tag; write `version: 0.0.0` in
   `kplan.yaml` until then).
8. **Check, repeat until it passes**:
   ```sh
   make check P=<name>              # compiles, renders the package's test instances, runs its tests
   kplan run apps/<name>        # the manifests, to review
   kplan describe apps/<name>   # what a service owner sees
   ```
   Fix the cause of an error; never silence a check with `advancedDict`. `make check` doesn't
   see everything; in the output of `kplan run`, check that every `secretKeyRef` names a key
   the ExternalSecret fills, that addresses of other components match their Service names, and
   that each volume is mounted where the application expects it.
9. **Report**: the files, the settings and their defaults, what the instance owner must provide
   (secrets in the secret store and their names, storage to bind), what you assumed, open
   questions, recommendations (e.g. a rootless image). Do not commit, tag, release or push
   unless asked.

## Rules

- **Layout:** follow [file layout](references/file-layout.md) exactly: the section order, the
  names (`Config<Name>`, `metadata`, `application`, `pkg`, `_instance_config`), one attribute per
  line, one environment variable per block. Readable beats compact.
- **Images:** in `metadata.images`, pinned to an exact tag (never `latest`); a package with one
  image names it `app`, further images by their role (`ml`, `search`). Add `releaseNotes` with
  `{version}` or `{tag}` when upstream has release notes per version and the link fits the tag.
- **Secrets** (passwords, tokens, keys) are `schema.Secret` items: the instance owner puts them
  into the platform's secret store. Never write a secret value into the package.
- **Platform services** instead of containers: a database (PostgreSQL, MariaDB, MongoDB, CouchDB)
  is `schema.Database` (with `extensions` if it needs any, e.g. `["vector"]`), Redis/Valkey is
  `schema.Redis` (no authentication: only the codes `server`, `port`, `url`), Memcached
  `schema.Memcached`; mail, LDAP and OIDC come from the platform too. Their credentials come
  from the secret store too: name them in the report (see the cheat sheet).
- **Security:** containers run as uid/gid 1000 by default; volumes are writable for the `gid`.
  If the image clearly runs as non-root (a `USER` whose uid the Dockerfile shows, or a rootless
  mode upstream documents), set `uid`/`gid` to that user; name features the rootless mode lacks
  in the settings' comments. Otherwise set `uid = 0` and recommend in the report
  that the developer builds or chooses a rootless image; don't try to make a root image run as
  another user.
- **One pod at a time** (`rolling = False`) when a single process may write the data: SQLite or
  another embedded database, a volume written by one writer, migrations on start (unless
  upstream says several instances may run during migrations).
- **Startup:** a `startup` probe with a `budget` (seconds) long enough for a first start,
  including migrations (e.g. 300 for an application that migrates on start).
- **Sizing:** a class by the kind of application (`small` for light services, `medium` for
  typical web applications, `large` for JVM and heavy processing); the instance owner adjusts it.
- **Own URLs and host names** come from resolve codes (`url`, `fqdn`, `component-url`,
  `incluster`), never hard-coded domains or ports; the URL of another component is
  `component-url` with the component's name.
- **Settings have defaults**, so that an instance without settings renders. Comments above the
  config schema and its attributes are what service owners read in `kplan describe`: write
  them for this application, and list there the secrets the owner must store.
- **Optional parts** (mail, a secret that only some instances need) depend on a setting; see
  [file layout](references/file-layout.md) for the `|` form they need in `data` and `services`.
- **Escape hatches** (`advancedDict`, `advancedList`, `SecretValue`) only where the schema has no
  attribute, with a comment why.

## Ask, don't guess

Ask the user, with your proposal, when:
- a volume's purpose (persistent data, cache, imported files) or its size is unclear;
- it is unclear which settings instance owners need;
- the application needs something the schema can't express.

## When `make check` fails

| Message | Usually |
|---|---|
| `attribute '…' not found` / `TypeError` | wrong attribute name or type: check the cheat sheet |
| `Cannot add member '…' to 'schemas [...]'` | an `if` line inside `data`, `services` or `components`: use `{ … } \| ({ … } if cond else {})` |
| a variable renders empty (`value: ''`) | a code without its source, e.g. `sender_email` without `EMailSettings.sender` |
| `Check failed on the condition: …` | the message names the rule; e.g. port names ≤ 15 characters |
| `missing spec for platform` / registry errors | the test instance's `kplan.yaml`, or registry access: report, don't work around |
| `storage key '…'` | a `storage` entry names no data item, volume or requirement |

The engine's [troubleshooting guide](https://github.com/kplan-k8s/engine/blob/main/docs/guides/troubleshooting.md)
lists more.
