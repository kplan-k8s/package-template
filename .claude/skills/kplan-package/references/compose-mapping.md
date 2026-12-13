# Compose to KPlan

How the parts of a docker-compose file map onto a package. `<i>` is the instance name, set by
whoever deploys the package.

## Services

| Compose service | KPlan |
|---|---|
| the application, with ports others use | `components.(metadata.name) = schema.ComponentService` with a `ServiceUnit` |
| a further long-running container with ports (e.g. a machine-learning service, Tika) | another `ComponentService`, named after its role (`ml`, `tika`) |
| a long-running container without ports (worker, queue consumer) | `schema.ComponentWorker` with an `ExecutableUnit` |
| a one-shot container that must run on every deployment (migrations) | `schema.ComponentTask { runOnDeploy = True }`; `timeout` if it may take longer than 600 s. Not if the application migrates on start (check its documentation or entrypoint): then a long startup `budget` instead |
| a one-shot setup before the app starts, in the same pod | an `InitUnit` in the application's component |
| a scheduled job (cron container, `ofelia` labels) | `schema.ComponentTask { schedule = "…" }` |
| a sidecar sharing the app's network or volumes | a second unit in the same component |
| `postgres`, `mariadb`, `mysql`, `mongo`, `couchdb` | `services.db = schema.Database { type = … }`; no container. MySQL → `"mariadb"`. If the application supports several, take the one its documentation recommends; an application that also runs on its built-in SQLite may keep it. Extensions (pgvector, VectorChord, PostGIS): `extensions = ["vector"]`, by the names `CREATE EXTENSION` uses, including those created through `CASCADE`; rights the application needs to create them go into the comment above `Config<Name>` |
| `redis`, `valkey`, `keydb` | `services.redis = schema.Redis {}`; no container, no password |
| `memcached` | `services.cache = schema.Memcached {}` |
| reverse proxies (`traefik`, `nginx` in front, `caddy`), `watchtower`, backup containers | nothing: the platform's business |

## Keys of a service

| Compose | KPlan |
|---|---|
| `image: repo:tag` | `metadata.images.<name> = { repository, tag }`; the unit: `image = metadata.images.<name>` |
| `ports: ["8080:80"]` | the **container** port (right side): `ports.http = { port = 80, protocol = "http" }`. A web UI keeps `expose = "ingress"` (default); a port only other components use: `expose = "no"`; a non-HTTP port for clients outside the cluster: `protocol = "tcp"`, `expose = "direct"` |
| `expose:` | ports with `expose = "no"` |
| `environment:`, `env_file:` | `env.NAME = { value = "…" }`, one block per variable. See "Environment" below |
| `volumes:` named volume, or a bind-mounted host folder with data | a storage requirement in `metadata.persistence` and `storage.<name> = { mountPath }` |
| `volumes:` bind mount of a config file | a `schema.Configuration` data item, mounted via `storage` (see "Files") |
| `tmpfs:`, scratch volumes | `data.<name> = schema.Persistence { volume = schema.VolumeEmpty { maxSize = "…" } }`, mounted via `storage` |
| `healthcheck: test` (or the image's `HEALTHCHECK`, when compose has none or says `disable: false`) | probes: `curl …/path` or `wget …/path` → `http = "/path"` (redirects count as success; prefer a health path); other commands → `command = [ … ]`; a TCP check → `socket = "<port name>"`. Use it for `startup` (with `budget` = start period), `readiness` and `liveness`. Applications that check the Host header: `http = { path = "/…", hostHeader = True }` |
| `user: "1000:1000"` | `uid` / `gid` of the component. No `user` and no numeric `USER` in the image: `uid = 0` (see "Security" in the skill) |
| `command:` | `args` of the unit: it goes to the image's entrypoint |
| `entrypoint:` | `command` of the unit |
| `depends_on:` | nothing: pods retry; give the dependent container a startup probe with enough `budget` |
| `restart:`, `networks:`, `container_name:`, `labels:` (proxy), `logging:` | nothing |
| `deploy.resources` | `sizing = { memory = "small", speed = "economic" }` classes; the platform sets the numbers, the instance owner adjusts them |
| `deploy.replicas` > 1 | `criticality = "high"` (2) or `"critical"` (3), only if the app supports several replicas |
| TLS certificate files for a non-HTTP port (IMAP, MQTT, …; HTTP gets TLS at the gateway) | `data.tls = schema.Certificate { dnsSuffix = "<that of the direct ports>" }`, mounted via `storage.tls = { mountPath = "…" }`: files `tls.crt`, `tls.key`. As an option: a setting `certificate: bool`, else the application's own or self-signed one. An existing Secret instead: `SecretReference` items `"tls.crt"`/`"tls.key"` with `name` and `volume` |
| `cap_add:` | `security = { <name> = schema.SecurityCapabilities { … } }` on the application; ask first |
| `privileged: true`, `network_mode: host`, devices | ask: usually not possible on a shared platform |

## Environment

| Value in compose | KPlan |
|---|---|
| a fixed value | `{ value = "…" }` (always a string: `"true"`, `"8080"`) |
| a password, token, key, secret | `data.<name> = schema.Secret { env = "NAME" }`; the instance owner stores it at `/<i>/<name>` in the secret store |
| `${VAR}` an operator must choose (domain, mail sender, log level) | a setting in `Config<Name>` with a default, `{ value = _instance_config.<setting> }` |
| the app's own public URL / host name | `{ resolve = { code = "url" } }` / `{ resolve = { code = "fqdn" } }` |
| the URL of another container, e.g. `http://ml:3003` | `{ resolve = { code = "component-url", param = "ml" } }`: the engine builds it (scheme, Service name, port); `"ml.<port name>"` if the component has several http ports. Only a host name: `{ resolve = { code = "incluster", param = "ml" } }`. If the application has no variable for the address, say so in the report |
| the container's own port | `{ resolve = { code = "port" } }` |
| trusted proxies (`TRUSTED_PROXIES`, `TRUSTED_PROXY_CIDRS`): the gateway's addresses | `{ resolve = { code = "net-range", param = "hosts" } }` |
| time zone (`TZ`) | nothing: the platform sets `TZ` |
| an application-specific time zone variable (`APP_TIME_ZONE`) | `{ resolve = { code = "tz" } }` |
| database host, port, name, user, password | `env` of `schema.Database`: `{ DB_HOST = "server", DB_PORT = "port", DB_NAME = "database", DB_USER = "username", DB_PASSWORD = "password" }`; the owner stores `dbUser` and `dbPassword`. Prefer separate variables: `"url"` is not built by the engine but read from the credentials Secret (`dbURL`), which the owner has to write correctly; use it only for applications that take nothing else (check the application's configuration code, not only its documentation). PostgreSQL applications often take the libpq variables (`PGHOST`, …) too |
| Redis host, port, URL | `env` of `schema.Redis`: `"server"`, `"port"`, `"url"`; leave password variables out (no authentication) |
| SMTP settings | `services.mail = schema.EMailSettings { sender = _instance_config.mailFrom, env = { SMTP_HOST = "host", … } }`, added only when `mailFrom` is set; the `sender*` codes need `sender`; the owner stores `smtpUser`, `smtpPassword` if the platform's server needs them. The platform gives no TLS mode: if the application needs one, a setting with the common default (`starttls`; for two booleans such as `EMAIL_USE_TLS`/`EMAIL_USE_SSL`, derive both from it). Applications that keep mail settings in their own database (set in their UI) need no service |
| OIDC issuer, client id and secret | `services.sso = schema.AuthenticationSettings { env = { OIDC_ISSUER = "issuer", OIDC_CLIENT_ID = "clientId", OIDC_CLIENT_SECRET = "clientSecret" } }`, optional through a setting; the owner stores `clientId`, `clientSecret`. Scopes: `"scopes"` (separated by ","), `"scopes_space"` (by spaces) |
| LDAP | `services.ldap = schema.LDAPSettings { env = { … } }` |
| nothing: the application has no login (docs suggest basic auth or a proxy in front) | `services.login = schema.AuthenticationSettings { upfront = True }`: instances that set `requireLogin` get a login at the gateway, others are public; say so in the comment above `Config<Name>` |

Keep upstream's defaults. Settings the application keeps in its own database (set in its admin
UI) stay there; name in the comment above `Config<Name>` those the owner must set after the first
start.

Variables that only matter to compose (`COMPOSE_*`, `PUID`/`PGID` when `user` is set instead,
proxy settings) are left out. Of a long `.env.example`, keep what every instance needs and
offer few settings; optional integrations (OAuth providers, telemetry, external services) stay
out unless asked for.

## Files

A configuration file the compose setup bind-mounts:

```kcl
        data = {
            settings = schema.Configuration {
                value = _settingsFile( _instance_config )
                key = "config.yaml"
            }
        }
        ...
                        storage = {
                            settings = {
                                mountPath = "/etc/app"
                                readOnly = True
                            }
                        }
```

Generate the content in a lambda of its own from the instance settings; keep the file's format.

## Storage requirements

Each named volume the application writes to becomes a requirement the instance binds:

```kcl
    persistence = {
        data = schema.PersistenceSpecs { pattern = "database", size = "1Gi" }
    }
```

| Content | `pattern` |
|---|---|
| a database or index the app keeps itself (SQLite, search index) | `"database"` |
| uploads, user files the app manages | `"objects"` |
| files mostly read (libraries, media) | `"objectstore"` |
| files written for others (exports, backups) | `"filestore"` |
| files created elsewhere, read here (imports, media libraries) | `"import"`; several libraries: `multiple = True` |
| a cache that can be rebuilt | `"cachestore"` (persistent) or a `VolumeEmpty` (not) |
| logs | `"logs"` |
| configuration the app writes once | `"config"` |

`size` is the default the instance may change; `optional = True` if the app works without it.
An instance that doesn't bind an optional requirement gets no volume, so the path stays in the
container's file system.
