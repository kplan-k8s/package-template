# Setting up a package repository

From an empty start to the first published package, on GitHub or Gitea. The workflows do
nothing until the variable `PACKAGE_REGISTRY` is set (step 5), so the order below is safe.

## 1. Create the repository

- **GitHub:** on the template's page, *Use this template* → *Create a new repository*.
- **Gitea**, or a copy without the template's history:

  ```sh
  git clone https://github.com/kplan-k8s/package-template packages && cd packages
  git remote set-url origin <url of your new, empty repository>
  git push -u origin main
  ```

Keep the package `hello` until the first release works (step 9).

## 2. The registry

Where the packages are published, as `<registry>/<category>/<name>`:

| Registry | `PACKAGE_REGISTRY`, e.g. | Preparation |
|----------|--------------------------|-------------|
| GitHub (ghcr.io) | `ghcr.io/<owner>/packages` | none. A package is private after its first push: on the package's page, *Package settings* → change the visibility, or grant your users read access |
| Gitea | `gitea.example.com/<owner>/packages` | none; `<owner>` in lowercase |
| Harbor | `harbor.example.com/<project>/packages` | create the project and a robot account with push and pull |

The test instances read their platform from its registry; a private one needs read access with
the same credentials.

## 3. Tokens

Create them with a bot user rather than your own account where you can: the workflows act as
the token's owner. Note the expiry date and renew in time.

- **Registry credentials** (not needed for ghcr.io, which takes the workflow's own token):
  - Gitea: *Settings* → *Applications* → *Generate New Token*, scope *package*: Read and Write.
  - Harbor: the robot account of step 2.
- **`RELEASE_TOKEN`**, needed for the label `release-merge`, and for version commits under a
  required check (step 7):
  - GitHub: *Settings* → *Developer settings* → *Personal access tokens* → *Fine-grained
    tokens* → *Generate new token*: *Repository access*: only this repository; *Permissions*:
    Contents and Pull requests, Read and write.
  - Gitea: *Settings* → *Applications* → *Generate New Token*, scope *repository*: Read and
    Write. The token's user needs write access to the repository.

## 4. Actions

- **GitHub:** *Settings* → *Actions* → *General*: allow actions; under *Workflow permissions*,
  *Read and write permissions* (the workflows commit versions and push tags).
- **Gitea:**
  - Actions must be enabled on the instance (administrator) and in the repository: *Settings* →
    *Repository* → *Enable Repository Actions*.
  - A runner (`act_runner`) with the label `ubuntu-latest` and job containers. Register it under
    *Settings* → *Actions* → *Runners* (repository, organisation or site). The jobs run in the
    image `ghcr.io/kplan-k8s/cmp`; a runner that can't reach `ghcr.io` needs a mirror
    (`KPLAN_CMP_IMAGE`). Runners on Kubernetes work: the jobs need no container options and no
    root.

## 5. Variables and secrets

GitHub: *Settings* → *Secrets and variables* → *Actions* (tabs *Secrets* and *Variables*).
Gitea: *Settings* → *Actions* → *Secrets* / *Variables*. Names are case-sensitive.

| Setting | GitHub | Gitea |
|---------|--------|-------|
| variable `PACKAGE_REGISTRY` | where to publish (step 2); set it last: it switches the workflows on | the same |
| variable `REGISTRY_USER`, secret `REGISTRY_PASSWORD` | only for a registry other than ghcr.io | the registry credentials (step 3) |
| secret `RELEASE_TOKEN` | for `release-merge` and for version commits under a required check (steps 3, 7) | the same |
| variables `KPLAN_SCHEMA_OCI`, `KPLAN_KCL_OCI` | — | optional: mirrors of the schema and the KCL modules (see kplan's [environment](https://github.com/kplan-k8s/cli#environment)) |
| variable `KPLAN_CMP_IMAGE` | optional: another cmp image, e.g. a mirror | the same |
| variable `RELEASE_MERGE_STYLE` | optional: `merge` (default), `squash` or `rebase` | optional: `merge` (default), `rebase`, `rebase-merge`, `squash`, `fast-forward-only` |

## 6. Labels

Create `release`, and `release-merge` if you use it: GitHub *Issues* → *Labels* → *New label*;
Gitea *Issues* → *Labels* → *New Label*.

## 7. Protect the default branch

Make the check workflow a required check, so that nothing merges while it is pending or failed:
neither you, nor `release-merge`, nor Renovate's automerge.

- **GitHub:** *Settings* → *Rules* → *Rulesets* → *New branch ruleset*: target the default
  branch, *Require status checks to pass*, add the check `check`. For `release-merge` also
  *Settings* → *General* → *Pull Requests* → *Allow auto-merge* and *Automatically delete head
  branches*.
- **Gitea:** *Settings* → *Branches* → add a protection rule with the default branch's name as
  pattern, tick *Enable Status Check*, pattern `check / check (pull_request)` (Gitea lists the
  check to pick after it ran once). Don't tick *Block merge on outdated branch*: each merge
  would block all other open pull requests. *Settings* → *Repository* → *Pull Requests*: tick
  *Delete pull request branch after merge by default*; `release-merge` asks for it, too.

A merged branch has to go: it keeps the version commit, so Renovate takes it as edited by someone
else and proposes no more updates of that package on it.

A commit pushed with the workflow's own token starts no workflow, so it gets no check: version
commits need `RELEASE_TOKEN` to be mergeable under this rule.

## 8. Renovate

`renovate.json` is ready; Renovate has to run for the repository.

- **GitHub:** install the [Renovate app](https://github.com/apps/renovate) for the repository;
  it opens an onboarding pull request.
- **Gitea:** run Renovate yourself, e.g. as a scheduled workflow or a Kubernetes CronJob, with a
  bot user's token (scopes *repository* and *issue*: Read and Write; *user* and *organization*:
  Read) and `RENOVATE_PLATFORM=gitea`, `RENOVATE_ENDPOINT=https://<gitea>/api/v1`,
  `RENOVATE_TOKEN`, `RENOVATE_REPOSITORIES=<owner>/<repository>`. Credentials for private image
  registries go into Renovate's `hostRules`. See the [Renovate
  documentation](https://docs.renovatebot.com/modules/platform/gitea/).

## 9. First run

1. Open a pull request with a small change to `hello`: the check runs and passes.
2. Merge it, then `make release P=hello`: the tag starts the publish workflow; the package
   appears in the registry.
3. Optionally, a pull request with the label `release`: the workflow adds a version commit.
4. Replace `hello` with your packages.

The logs name what the workflows found: `packages changed against ...` (release label),
`packages with a new version against ...` (publish); `none` means nothing was versioned or
published. Nothing runs at all: check `PACKAGE_REGISTRY` and, on Gitea, the runner.
