# Schema cheat sheet

The attributes a package uses, with their values. Use only these names; the full reference is
the [schema reference](https://github.com/kplan-k8s/schema/blob/main/docs/reference.md), what the
engine makes of them the [engine reference](https://github.com/kplan-k8s/engine/blob/main/docs/reference/engine.md).

## Application

| Attribute | Type | Notes |
|---|---|---|
| `metadata` | `schema.Metadata` | the top-level `metadata` |
| `components` | `{str: ComponentService \| ComponentWorker \| ComponentTask \| ComponentDaemon}` | names: lowercase, digits, `-` |
| `data` | `{str: Configuration \| Secret \| SecretValue \| SecretReference \| Certificate \| Persistence}` | items mounted or passed as env |
| `services` | `{str: Database \| Redis \| Memcached \| EMailSettings \| LDAPSettings \| AuthenticationSettings \| NetTool}` | platform services |
| `security` | `{str: SecurityAccess \| SecurityCapabilities}` | Kubernetes API access, Linux capabilities |
| `customResources` | `{str: CustomResource}` | resources of handlers the platform installs |

## Metadata

`name` (required, lowercase, `-`), `owner` (required), `contact`, `description`,
`developmentStatus` ("alpha" | "beta" | "release-candidate" | "released"), `intendedStage`
("dev" | "eval" | "integration" | "prod"), `tags` (`{str: str}`),
`persistence` (`{str: PersistenceSpecs}`), `images` (`{str: ImageSpecs}`).

- `PersistenceSpecs`: `pattern` ("config" | "database" | "cache" | "objects" | "cachestore" |
  "objectstore" | "logs" | "filestore" | "import"), `size` ("1Gi"), `minSize`, `optional`,
  `multiple`.
- `ImageSpecs`: `repository`, `tag`, `secret` (pull secret name), `releaseNotes` (URL with
  `{version}`, `{tag}`).

## Components

| Schema | Kubernetes | Units |
|---|---|---|
| `ComponentService` | Deployment (`stateful = True`: StatefulSet) | at least one `ServiceUnit` with ports; `InitUnit`, `ExecutableUnit` |
| `ComponentWorker` | Deployment, no ports | `ExecutableUnit`, `InitUnit` |
| `ComponentTask` | Job; CronJob with `schedule` | `ExecutableUnit` |
| `ComponentDaemon` | DaemonSet | as `ComponentService` |

Common: `units` (required), `uid`, `gid` (default 1000; 0 = root), `criticality` ("low" |
"normal" | "high" | "critical"), `rolling` (False: Recreate).
`ComponentTask`: `schedule` (cron, five fields or "@daily"), `runOnDeploy`, `timeout` (seconds).

## Units

| Attribute | Units | Notes |
|---|---|---|
| `image` | all | `metadata.images.<name>` |
| `command`, `args` | all | `[str]` |
| `env` | all | `{NAME: ValueReference}` |
| `storage` | all | `{key: Storage}`; key = a data item, a `volume` of one, or a persistence requirement |
| `readOnlyRootFilesystem` | all | writable paths then need `VolumeEmpty` |
| `sizing` | Executable, Service | `{ memory = "tiny"…"xlarge", speed = "economic" \| "normal" \| "fast" \| "power" }`; `"advanced"` with `advancedDict = { requests = {…}, limits = {…} }` for exact values |
| `health` | Executable, Service | `{ startup, readiness, liveness }` |
| `ports` | Service | `{name: Port}`; names ≤ 15 characters, lowercase, digits, `-` |

- `ValueReference`: `{ value = "…" }`, `{ resolve = { code, param, format } }`, or
  `{ ref = "<data item>" }`.
- Resolve codes: `url` (`https://<i>.<domain><param>`), `fqdn` (`<i>[-<param>].<domain>`),
  `component-url` (param: a component, or `<component>.<port>`: the URL other components use),
  `incluster` (`<i>[-<param>]`, a host name), `domain`, `port` (param: port name), `tz`, `name`, `namespace`,
  `clusterDomain`, `net-range` (param `hosts` | `services`), `defaultSenderDomain`. `format`:
  `"{}/api"`.
- `Storage`: `mountPath` (required), `readOnly`, `subpath = { volume, path }`.
- `Port`: `port` (required), `protocol` ("http" | "https" | "tcp" | "udp"), `expose` ("ingress"
  default | "no" | "direct" | "hidden"), `dnsSuffix`, `ingress` (`{name: HttpRoute}`:
  `prefix`, `timeout`, `headers`).
- `HealthProbe`: exactly one of `http` (path, or `{ path, port, hostHeader }`; `port` is a port
  name, `hostHeader` a bool: send the public host name), `command` (`[str]`), `socket` (port
  name). `startup` also takes `budget` (seconds to start). `http` and
  `socket` only in a `ServiceUnit`.

## Data items

| Schema | For | Attributes |
|---|---|---|
| `Configuration` | a value or file in a ConfigMap | `value` (required), `key`, `volume`, `name`, `env`, `component` |
| `Secret` | a secret from the platform's secret store (`/<i>/<item>`) | `key`, `volume`, `name`, `env`, `component`, `provider`, `path` |
| `SecretReference` | a key of an existing Secret | `name`, `key`, `volume`, `env` |
| `Certificate` | a TLS certificate issued by the platform, mounted as `tls.crt`, `tls.key` (`ca.crt`) | `dnsSuffix` (that of the `direct` ports it is for; default: the instance's host name) |
| `SecretValue` | a secret written in the package (ends up in Git: avoid) | `value` |
| `Persistence` | a volume the package defines | `volume = schema.VolumeEmpty { maxSize = "1Gi" }` |

`env = "NAME"` passes the item as variable; otherwise mount it with a `storage` entry of the
item's name. `Secret` and `SecretReference` items need `volume` to be mounted.

## Services

| Schema | Attributes | `env` codes |
|---|---|---|
| `Database` | `type` ("mariadb" default \| "postgresql" \| "mongodb" \| "couchdb"), `database`, `extensions` (`["vector"]`) | `username`, `password`, `server`, `server:port`, `port`, `database`, `url` (from the credentials Secret, not built), `type` |
| `Redis` | — | `server`, `port`, `url` (`redis://<host>:6379`); runs without authentication |
| `Memcached` | — | `server`, `port`, `memory`, `connections` |
| `EMailSettings` | `sender` ("Name <addr>"; required for the `sender*` codes) | `server`, `host`, `port`, `username`, `password`, `sender`, `sender_email`, `sender_name`, `sender_domain`, `sender_username` |
| `LDAPSettings` | — | `host`, `port`, `url`, `username`, `password`, `tls` |
| `AuthenticationSettings` | `applicationId`, `scopes` (without "openid"), `upfront` (the app has no login: the gateway logs users in, if the instance sets `requireLogin`; no `env`) | `issuer`, `scopes` (separated by ","), `scopes_space` (by spaces), `clientId`, `clientSecret` |

All take `env` (`{VARIABLE: code}`) and `component` (`[name]`: only these components get the
variables).

Credentials the instance owner stores in the secret store (`/<i>/<key>`), for the codes used:
`Database` `dbUser`, `dbPassword` (`url`: `dbURL`); `EMailSettings` `smtpUser`, `smtpPassword`
(only if the platform's mail server needs them); `AuthenticationSettings` `clientId`,
`clientSecret`; `LDAPSettings` `ldapUser`, `ldapPassword` (unless the platform provides them).
Name them in the comment above `Config<Name>`.

## InstanceConfig (base of `Config<Name>`)

Instances may already set, without the package doing anything: `persistence` (the volume per
requirement), `volumeGid` (only for storage that needs another group than the components'
`gid`), `criticality`, `sizing` per component, `probeTiming`. A package's
config schema only adds the application's own settings.
