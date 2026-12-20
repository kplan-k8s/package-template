# Changelog

Decisions about the package library template, with their reasons; newest first. The template
has no versions of its own; each package's version is in its `kplan.yaml`. Which schema and
platform the test instances use is in `hello/kplan.yaml` and `apps/kplan.yaml`.

## 2026-12-20

- The workflows' default image is cmp 0.13.2 (kplan 0.13.2), was 0.12.2.

## 2026-12-19

- The check workflows check on a push to main only what the push changes (`make check-changed`
  against the commit before it), no longer every package: releasing packages one by one (`make
  version release`, a push each) queued a full check per package, which took hours. Every package
  is still checked when it changes, and its publish workflow checks it again. A full check runs
  when the workflow is started by hand, or when the previous commit is unknown (a forced push).
  On Gitea, the base branch of a pull request comes from the event, the log names event and base.
- A change to the workflows (`.github/`, `.gitea/`) no longer checks every package, as
  documentation: `check-changed` checks only the packages' structure (`make packages`). The
  changed workflow still runs from checkout to `make`, which is what such a change needs tested;
  rendering every instance took hours and tested nothing more. A full check: start the check
  workflow by hand.
- The Gitea check workflow checks out the pushed commit (`gitea.sha`), no longer the branch as it
  is when the job starts: releasing a list of packages pushes in a row, and a job started after
  later pushes compared the commit before its push with all of them, checking every package of
  the list. (GitHub's checkout takes the event's commit already.)

## 2026-12-16

- The test instances use the platform `ghcr.io/kplan-k8s/platforms/reference` 0.2.0 (the
  platform template's layered directories) and `import platform` with `platform.settings`,
  instead of `ghcr.io/kplan-k8s/platform` and `import platform.prod`: an instance then reads the
  same on every cluster, the cluster's `kplan.yaml` names the platform. Settings and toolchain
  (engine 0.1.25, schema 0.1.18) are those of platform 0.1.20.

## 2026-12-14

- The publish workflow takes tags of any depth (`*/**`): `<category>/<name>/<version>` with a
  category of several path elements started nothing. It can be started by hand with an existing
  release tag, e.g. for releases tagged while the workflow was off; for a tag push, GitHub and
  Gitea read the workflow of the tagged commit, so fixing the filter did not reach older tags.
  Publishing checks only the packages it publishes.

- Pull requests check only the packages they change (`make check-changed BASE=<ref>`): a
  package's directory or its test instances' directories. Rendering every test instance took
  minutes and held up `release-merge`. A shared file (`apps/kplan.yaml`, the Makefile, the
  workflows) still checks all of them, as does every push to the default branch.

- `renovate.json` has a manager for the test instances' platform (`apps/kplan.yaml`), so a new
  platform comes as a pull request, checked by rendering the test instances. Before, only a
  Renovate whose own configuration had a manager for `kplan.yaml` proposed it.

- `release-merge` deletes the merged branch on Gitea (`delete_branch_after_merge`); on GitHub the
  setup guide asks for *Automatically delete head branches*. A branch left behind keeps the
  version commit, so Renovate took it as edited and proposed no further updates of that package.

## 2026-12-13

- `make check` fails for a package directory that is no valid KCL name: the directory is the
  name imported as `packages.<name>`, so `-` there only failed at render time. The directories
  above it may use `-`.
- A package's `category` may have several path elements (`user-apps/media`), e.g. to mirror the
  library's directories in the registry. Needs kplan 0.12.2.
- The Makefile and workflows need kplan 0.12.0, the renamed kplan-cli (`KPLAN_CLI` defaults to
  `kplan`; argocd-cmp 0.12.0 in the workflows).
- Licence: MIT-0, copyright "The KPlan authors": package libraries made from the template
  should need no licence text or notice of it. The core is Apache-2.0, the package library
  MPL-2.0.

## 2026-12-12

- A package's schema version is the one it is written for, no longer the platform's: platforms
  choose a toolchain by it (kplan-cli 0.11.0). `make upgrade` therefore only moves the test
  instances' platform; a package's schema version is raised by hand when it needs something
  newer, and `# kplan:hold` is gone. The Makefile needs kplan-cli 0.11.0, whose `versions update`
  leaves packages' schema versions alone.

- Schema 0.1.17, test instances on platform 0.1.18 (`Certificate` data items, mountable
  `SecretReference`); the skill maps TLS for non-HTTP ports to `Certificate`.

- Schema 0.1.15, test instances on platform 0.1.16 (login at the gateway: `upfront`,
  `requireLogin`).

## 2026-12-11

- `make version` continues after the highest `<version>.<n>` tag even without a tag of the base
  version: a library that starts with a fresh history (tags only from later releases) got
  versions lower than its published ones. The base still comes from the image tag, so a new image
  starts again without a number.
- Schema 0.1.14, test instances on platform 0.1.15 (database extensions, the resolve code
  `component-url`).
- The package skill aims at a starting point that renders, not a finished package: some choices
  need the developer's judgement (e.g. the application's SQLite instead of the platform's
  database), so the agent takes the simpler option and says so. Images that are not clearly
  rootless run as root, with a recommendation to build a rootless image, rather than guessing how
  to run them as another user. Sizing stays with the classes until the sizing model is
  redesigned. Addresses of other components use `component-url`: in the evaluation, agents wrote
  container ports into URLs, which Services don't listen on.
- Schema 0.1.13, test instances on platform 0.1.14 (writable volumes by default, no service
  link variables, the scopes code `scopes_space`).
- The package skill after a first evaluation (five applications packaged from their compose
  files by agents, compared with hand-written packages): optional parts with `|` (an `if` fails
  in `data` and `services`), mail sender, optional secrets, `hostHeader`, running without root,
  `rolling = False`, startup budget, sizing by the kind of application, migrations on start, the
  upstream Dockerfile when `docker` is unavailable. Its example is a made-up application, so
  that it states nothing wrong about a real one.
- `make check P=<name>` renders only the test instances of that package.
- A skill for coding agents that create packages (`.claude/skills/kplan-package/`, with
  `AGENTS.md` for other agents): application developers first, from their compose files. It
  writes packages in the layout of the packages library, which humans recognise at a glance,
  rather than compact code.
- The package file is `main.k`, as in the packages library; `hello` takes the packages' layout,
  with an `application` lambda for its tests.
- The repository setup (registry, tokens, Actions, variables and secrets, labels, branch
  protection, Renovate) is a guide of its own, `docs/setup.md`, for engineers new to GitHub or
  Gitea settings; the README keeps only what the library is and how to work with it.
- The Makefile checks kplan-cli's version before the targets that use it (0.10.5 or newer:
  `package-test`), instead of the documentation naming minimum versions.
- `bin/migrate-images` is removed, with the help for packages of schema 0.1.9.
- Gitea, label `release-merge`: the merge is retried for up to two minutes while Gitea still
  checks whether the pull request can be merged (`405 Please try again later`, frequent right
  after the version commit).

## 2026-11-25

- `make upgrade` leaves packages alone that are marked `# kplan:hold` after their schema
  version: a library holds packages whose platforms move at different times.

## 2026-11-24

- Label `release-merge`: like `release`, then the pull request is merged once its required
  checks pass, and the merge publishes. Merges and pushes with the workflow's own token start no
  workflows, so it needs `RELEASE_TOKEN`; otherwise the version commit would get no check and the
  merge would publish nothing. Not compatible with Gitea's *Block merge on outdated branch*: each
  merge would block all other open pull requests.

## 2026-11-13

- Images in the package's metadata (`metadata.images`); a package's only image is named `app`,
  as in `hello`, so that packages made from the template differ from it as little as possible.
- `renovate.json`: Renovate's own image is merged automatically for minor and patch updates once
  the checks pass; major updates wait for review. The image regex tolerates other attributes,
  comments and braces in strings between repository and tag.

## 2026-11-07

- `make upgrade`: the latest schema for the packages, a new version for released ones, the
  latest platform for the test instances.

## 2026-10-31

- `make check` runs the packages' tests (`kplan-cli package-test`).
- `make version` takes the number in the image tag, without a prefix of letters or a suffix
  (`release-1.9.0`, `33.0.10-apache`); `# kplan:version` marks the tag that counts where there
  are several.
- Renovate finds repository and tag of an image in either order within one `{ ... }` block.

## 2026-10-30

- Gitea workflows run in the cmp image, as its user, without container options, in a directory
  of their own in `/tmp`, so that runners on Kubernetes run them. The publish workflow compares a
  merged pull request with the merge commit's first parent: Gitea's `pull_request.base.sha` is
  the merge commit itself.
- Publishing resumes after a partial failure: each package is published even if another fails;
  a re-run skips the packages tagged on that commit.

## 2026-10-29

- Packages have no `kcl.mod`; `make check` renders the test instances with `kplan-cli run`,
  without lock files, and `make build` writes the published `kcl.mod`.

## 2026-10-28

- A version is published once, guarded by its git tag `<id>/<version>`: a raised version whose
  tag exists elsewhere fails.
- Packages at any depth, identified by `<category>/<name>` (optional category in `kplan.yaml`):
  registry path, git tags and build directory.
- `make push` publishes to `PACKAGE_OCI` (default `<CUSTOM_OCI>/packages`), apart from modules of
  the same name (engine, schema, handlers).

## 2026-10-27

- A package library: one directory per package, each published on its own as an OCI artifact;
  versions from the image tag; release tags and the label `release` publish, a merge alone
  doesn't. One artifact per package rather than per library, so that an update of one
  application does not bring the changes of all others.

## 2026-10-25

- First version: a template for package authors, with the package author tutorial.
