# KPlan package library template

KPlan is a package manager for Kubernetes, built around the different roles involved. 
Application developers package their application once, without piling up options to adapt it 
to every environment. Platform operators describe their platform separately. 
An engine combines the two into Kubernetes manifests at deploy time, ready for a GitOps tool such as Argo CD.

This repository is a **template** for package authors: a library of packages, each in a
directory of its own and published on its own, as `<registry>/<category>/<name>:<version>` (or
`<registry>/<name>:<version>` without a category). Copy it,
replace the package `hello` with yours, test them with the instances in `apps/`, and publish
each package when it is ready.

## Tutorial

Learn how to create application packages. The
[package author tutorial](https://github.com/kplan-k8s/package-template/blob/main/docs/package-author.md)
walks through it with three real applications.

## Layout

```text
hello/                   a package; its directory is its name, at any depth (e.g. media/navidrome/)
  kplan.yaml               name, version, schema version: the only file to configure
  main.k                   the package (no kcl.mod: kplan run and make build write the ones needed)
apps/                    test instances, not published: like a service owner's repository
  kplan.yaml               the platform for all of them, from its registry (a base)
  hello/kplan.yaml         the package to test, from this checkout: { type: path, url: ../../hello }
  hello/main.k             the instance
Makefile                 check; version, release and publish one package (P=<name>)
renovate.json            new image tags of the packages
.github/workflows/       checks, release label, publishing (GitHub)
.gitea/workflows/        the same for Gitea
docs/setup.md            setting up the repository on GitHub or Gitea
.claude/skills/          a skill for coding agents creating packages (AGENTS.md for others)
```

## Your own packages

Prerequisites: [KCL](https://www.kcl-lang.io/docs/user_docs/getting-started/install) 0.13,
[kplan](https://github.com/kplan-k8s/cli#install), a registry you may publish to.

1. Copy this repository and set it up: [setup guide](docs/setup.md). With the [kplan
   wrapper](https://github.com/kplan-k8s/kplan), clone it next to the others and list it in
   `PACKAGE_DIRS` and, unless it is public, in `LEAK_EXEMPT`.
2. For each package, a directory with its `kplan.yaml` (`name` as the directory, the schema
   version of your platform) and its `main.k`, e.g. `mosquitto/main.k`, and no `kcl.mod`. Instances import
   it as `packages.<name>`. Group packages in directories as you like, as deep as you need
   (`iot/mqtt/mosquitto/`): a package is any directory with a `kplan.yaml` of kind
   `KPlanPackage`, outside `apps/` and `build/`. Its name is its directory's: lowercase letters,
   digits and `_`, as it is imported (`uptime_kuma/`, not `uptime-kuma/`). The directories above
   it are free, e.g. with `-` like registry paths.

   `category` (optional, one or more path elements, e.g. `messaging` or `services/messaging`) puts
   the package at `<registry>/messaging/mosquitto`
   and keeps packages of the same name apart; leave it out for registries without nested paths
   (Docker Hub). A package is identified by `<category>/<name>` (or `<name>`), also in its git
   tags. `P=` takes the directory, the name, or `<category>/<name>`. `make check` fails for
   duplicates, a package directory that is no valid name, a `name` that differs from the
   directory, an invalid category, or a `kcl.mod` in a package.
3. In `apps/kplan.yaml`, choose the platform to test with: your platform operator's, or the
   reference platform. For each test instance, a directory in `apps/` (at any depth) with a
   `kplan.yaml` naming the package by its path from there (`{ type: path, url: ../../hello }`)
   and the instance's `main.k`. `make check` takes every directory below `apps/` with a `main.k`
   whose spec names a package as an instance.
4. Set the version: `make version P=<name>` takes it from the package's image tag.
5. Test:

   ```sh
   kplan run apps/<instance>       # prints the manifests of an instance
   kcl run apps/<instance>/main.k      # the same, after a first kplan run
   kplan describe apps/<instance>  # what service owners see of the package
   kplan package-test apps/<instance>  # runs the package's tests (*_test.k)
   make check                          # checks the packages, renders every test instance, runs the tests
   make check-changed BASE=main        # the same, only for the packages changed since main
   ```

   `kplan describe` shows the package's metadata, which it defines at the top level of its
   module (`metadata = schema.Metadata {...}`, used by `application`): owner, contact,
   storage requirements, custom resource handlers; and its configuration schema with the
   comments above it. Write them for the service owners.

   `kplan run` renders an instance without a lock file and writes its `kcl.mod`, with the
   package from this checkout; afterwards `kcl run` and your editor see your edits at once. Run
   it again after changing a `kplan.yaml`. Test instances need no `resolve` and no lock file.

   `make check` compiles each package by rendering its test instances, and reports packages
   without one. A package's tests (`*_test.k` files in its directory, e.g. `hello/hello_test.k`)
   call its `application` and check the model; `kplan package-test` runs them with
   `kcl test`, against the modules of a test instance (`make check`: its first one). They are
   not published.

6. Commit the packages (`kplan.yaml`, `*.k`) and the test instances (`kplan.yaml`, `main.k`).
   `kcl.mod` and `kcl.mod.lock` files and `build/` depend on your machine; `.gitignore` keeps them
   out. `make build` writes the published `kcl.mod` of each package, with its name and version.

Service owners refer to a published package by its repository, which ends with its name:

```yaml
package: { type: oci, url: <registry>/<category>/<name>, version: 2.1.2 }
```

## Images

A package declares the images it deploys in its metadata, by name, with the release notes of
the version each has; the units take them from there. A package with one image names it `app`,
as `hello` does; with several, name them after what they are (`app`, `tiles`, `db`):

```kcl
metadata = schema.Metadata {
    name = "mosquitto"
    owner = "team-messaging"
    images = {
        app = {
            repository = "eclipse-mosquitto"
            tag = "2.0.22"
            releaseNotes = "https://github.com/eclipse-mosquitto/mosquitto/releases/tag/v{version}"
        }
    }
}
...
                image = metadata.images.app
```

`{version}` in `releaseNotes` is the version in the tag (as for `make version`, below), `{tag}`
the tag. Renovate updates the tag there, `make version` reads it, and `kplan describe` and
the lock workflow of the application specs show the images with their release notes to service
owners.

## Versions

A package version stands for one version of the application: the version of its image, e.g.
`2.1.2`. A change of the package alone, with the same image, adds a fourth number: `2.1.2.1`,
`2.1.2.2`. `make version P=<name>` finds it in the package's image tag: its number, without a
prefix of letters or a suffix (`v2.1.2`, `release-2.1.2`, `2.1.2-alpine`: `2.1.2`), plus the next free
fourth number if `<name>/<version>` is a git tag already (also for a new image of the same version,
`-ls200` to `-ls201`). With several different image tags, mark the one that sets the version with
a comment on its line, `tag = "33.0.10-apache"  # kplan:version`. Tags that are no release
(`latest`, `2.1.3-rc.1`, `RELEASE.2025-06-01T…`) need `make version P=<name> V=<version>`, and so
can't be released with the label `release`; release candidates too (`V=2.1.3-rc.1`).

## Schema updates

A package names the schema version it is written for (`spec.schema.version` in its `kplan.yaml`).
Platforms render it with any newer schema that is still compatible with it (each schema release
declares how far back that is), so a new schema version needs no change to the packages:

```sh
make upgrade                 # the latest platform for the test instances in apps/kplan.yaml
make check                   # renders the test instances with it
```

Renovate proposes a new platform for the test instances, too: a pull request changing
`apps/kplan.yaml`, checked by rendering all of them.

Raise a package's schema version when it needs something newer, and give it a new version
(`make version P=<name>`: the next fourth number, `2.1.2.1`); its users then need a platform
whose engine renders that schema. When a schema release breaks compatibility, `make check` fails
for the packages written for an older schema: adapt them one after the other. Until then, their
test instances can stay on an older platform with a `platform:` line of their own in
`apps/<name>/kplan.yaml`.

## Publishing

Merging a change publishes nothing. Each package is published by its author, in one of three ways:

- **Release tag**, e.g. after testing a release candidate:

  ```sh
  make version P=mosquitto V=2.1.3-rc.1   # optional: a release candidate to test
  make release P=mosquitto                # commit, tag mosquitto/2.1.3-rc.1, push
  make version P=mosquitto                # 2.1.3, from the image tag
  make release P=mosquitto
  ```

  The tag `<category>/<name>/<version>` (or `<name>/<version>`) starts the publishing workflow.
  A release whose tag is pushed already, e.g. while the workflow was off, is published by
  starting the workflow by hand: *Actions* → *publish* → *Run workflow*, with the tag.

- **Label `release`** on a pull request, for updates that are expected to just work: the
  workflow sets the version of each package the pull request changes and commits it to the pull
  request. Merged with the label, the packages are published and tagged. Merged without it,
  nothing is published.
  Merge only after the workflow has pushed its version commit; add the label last. With "rebase
  and merge", the version commit must be the last commit.
- **Label `release-merge`**: the same, and then the pull request is merged once its required
  checks pass; the merge publishes. It needs `RELEASE_TOKEN` and a required check (see the
  [setup guide](docs/setup.md)).

Renovate (`renovate.json`) proposes new image tags and platforms for the test instances; it merges minor and patch updates of its own
image itself once the checks pass. Whether its pull requests get a label is your call, e.g. for
all updates of some packages, or for patch updates; with `release-merge` they need no one at all.
Add rules like these to the `packageRules` of `renovate.json`, after the template's own (a later
rule overrides the labels of an earlier one):

```json
{
  "description": "Patch updates of the packages: version, merge once the checks pass, publish",
  "matchManagers": ["custom.regex"],
  "matchUpdateTypes": ["patch"],
  "labels": ["release-merge"]
},
{
  "description": "Minor updates of mosquitto: version and publish when merged (by you)",
  "matchManagers": ["custom.regex"],
  "matchFileNames": ["mosquitto/**"],
  "matchUpdateTypes": ["minor"],
  "labels": ["release"]
}
```

`matchFileNames` takes the package's directory. Without such rules, the pull requests get no
label: merged, they publish nothing until you release the packages (`make release`).

A version is published once: a git tag `[<category>/]<name>/<version>` exists only once, and a pull request
merged with the label fails if a version it raises is tagged already (on another commit). If
publishing fails for some of its packages, the others are still published and tagged; re-run the
failed job: it skips the packages tagged on that commit and publishes the rest. Without the workflows (or
another CI), `make publish P=<name> REGISTRY=<base>` does the same; `make build push` pushes to
`PACKAGE_OCI` (default `<CUSTOM_OCI>/packages`), as `<PACKAGE_OCI>/<category>/<name>`. Both push
with `kplan push`, with the credentials of the Docker config file (`docker login`, or
`DOCKER_CONFIG`). Push many release tags in small batches.

## Setup

The workflows (`.github/workflows/`, `.gitea/workflows/`) need some settings in the repository:
see the [setup guide](docs/setup.md).

Other CI systems run the same `make` targets: `make check-changed BASE=<ref>` on pull requests
and on pushes to the default branch (the packages changed since the base branch or the commit
before the push, or all if a change touches a shared file such as `apps/kplan.yaml`; a change to
documentation or the workflows checks only the packages' structure), `make check` when started
by hand, `make version` for
the packages `make changed BASE=<ref>` lists, `make publish` for the packages `make raised
BASE=<ref>` lists or a tag names.

## License

MIT-0, see [LICENSE](LICENSE): repositories made from this template need no licence text or
copyright notice.
