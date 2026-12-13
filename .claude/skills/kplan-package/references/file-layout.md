# File layout

Every package looks the same, so that a reader finds everything at a glance. Write it exactly in
this order and style: sections separated by an empty line (two before `metadata`), one attribute
per line, one environment variable per block, the main component and unit named
`(metadata.name)`. Don't compress: readable beats short.

The example is a made-up application, `bookshelf`: a web application with a search service, a
PostgreSQL database, Redis, a secret, optional mail and an optional admin account. Take its
structure, not its values.

## Names

| What | Form | Example |
|---|---|---|
| package directory, `name` in `kplan.yaml` | lowercase, `_` instead of `-` (imported as `packages.<name>`) | `uptime_kuma` |
| `metadata.name`, component and unit names | lowercase, `-` | `uptime-kuma` |
| config schema | `Config` + the name in CamelCase | `ConfigUptimeKuma` |
| `category` | the kind of application; in a library grouped in directories, their path (which may use `-`) | `media`, `user-apps/media` |
| `owner` | who maintains the package; ask, or use the placeholder `team-a` and say so | `team-a` |

In tests, names with `-` need the index form: `_app.components["uptime-kuma"]`.

## `<category>/<name>/kplan.yaml`

```yaml
apiVersion: kplan.io/v1alpha1
kind: KPlanPackage
name: bookshelf
category: library
version: 0.0.0               # until `make version P=bookshelf` sets it
spec:
  schema:
    version: 0.1.17          # copy it from hello/kplan.yaml; raise it only for newer features
```

## `<category>/<name>/main.k`

The comments in the example are part of the layout, but write their content for this
application: the comment above `Config<Name>` and above each setting is what service owners read
in `kplan describe`. Name the secrets the owner must store there, how to create them
(`openssl rand -hex 32`) and which must never change (encryption keys).

```kcl
import schema
import engine

# Bookshelf: a catalogue of the books of a library. Store in the platform's secret store before
# the first deployment: `secretKey`, the database's `dbUser` and `dbPassword`, with `adminUser`
# `adminPassword`, with `mailFrom` `smtpUser` and `smtpPassword` if the mail server needs them.
schema ConfigBookshelf(schema.InstanceConfig):
    # language of the user interface
    language: "en" | "de" | "fr" = "en"
    # name of the first administrator; without it, the first user who signs up becomes one
    adminUser?: str
    # sender of mails, "Name <address>"; without it, no mails are sent
    mailFrom?: str


metadata = schema.Metadata {
    name = "bookshelf"
    owner = "team-a"
    description = "A catalogue of the books of a library"
    persistence = {
        data = schema.PersistenceSpecs { pattern = "database", size = "1Gi" }
        covers = schema.PersistenceSpecs { pattern = "objects", size = "10Gi" }
    }
    images = {
        app = {
            repository = "ghcr.io/example/bookshelf"
            tag = "v2.4.1"  # kplan:version
            releaseNotes = "https://github.com/example/bookshelf/releases/tag/{tag}"
        }
        search = {
            repository = "docker.io/example/bookshelf-search"
            tag = "1.8.0"
        }
    }
}

application = lambda _instance_config: ConfigBookshelf -> schema.Application {
    _application = schema.Application {
        metadata = metadata
        components = {
            (metadata.name) = schema.ComponentService {
                # one pod at a time: the data volume is written by a single process
                rolling = False
                units = {
                    (metadata.name) = schema.ServiceUnit {
                        image = metadata.images.app
                        env = {
                            BOOKSHELF_URL = {
                                resolve = { code = "url" }
                            }
                            BOOKSHELF_SEARCH_URL = {
                                resolve = { code = "component-url", param = "search" }
                            }
                            BOOKSHELF_TIMEZONE = {
                                resolve = { code = "tz" }
                            }
                            BOOKSHELF_LANGUAGE = {
                                value = _instance_config.language
                            }
                            if _instance_config.adminUser:
                                BOOKSHELF_ADMIN_USER = {
                                    value = _instance_config.adminUser
                                }
                        }
                        ports = {
                            http = {
                                port = 8000
                                protocol = "http"
                                ingress = {
                                    root = schema.HttpRoute {
                                        timeout = 300
                                    }
                                }
                            }
                        }
                        health = {
                            startup = {
                                http = { path = "/health", hostHeader = True }
                                budget = 300
                            }
                            readiness = {
                                http = { path = "/health", hostHeader = True }
                            }
                            liveness = {
                                http = { path = "/health", hostHeader = True }
                            }
                        }
                        sizing = { memory = "medium", speed = "normal" }
                        storage = {
                            data = {
                                mountPath = "/var/lib/bookshelf"
                            }
                            covers = {
                                mountPath = "/var/lib/bookshelf/covers"
                            }
                        }
                    }
                }
            }
            search = schema.ComponentService {
                uid = 999
                gid = 999
                units = {
                    search = schema.ServiceUnit {
                        image = metadata.images.search
                        ports = {
                            http = {
                                port = 7700
                                protocol = "http"
                                expose = "no"
                            }
                        }
                        health = {
                            readiness = {
                                socket = "http"
                            }
                        }
                        sizing = { memory = "small", speed = "economic" }
                    }
                }
            }
        }
        data = {
            secretKey = schema.Secret {
                env = "BOOKSHELF_SECRET_KEY"
                component = [metadata.name]
            }
        } | ({
            adminPassword = schema.Secret {
                env = "BOOKSHELF_ADMIN_PASSWORD"
                component = [metadata.name]
            }
        } if _instance_config.adminUser else {})
        services = {
            db = schema.Database {
                type = "postgresql"
                env = {
                    BOOKSHELF_DB_HOST = "server"
                    BOOKSHELF_DB_PORT = "port"
                    BOOKSHELF_DB_NAME = "database"
                    BOOKSHELF_DB_USER = "username"
                    BOOKSHELF_DB_PASSWORD = "password"
                }
                component = [metadata.name]
            }
            redis = schema.Redis {
                env = {
                    BOOKSHELF_REDIS_URL = "url"
                }
                component = [metadata.name]
            }
        } | ({
            mail = schema.EMailSettings {
                sender = _instance_config.mailFrom
                env = {
                    BOOKSHELF_SMTP_HOST = "host"
                    BOOKSHELF_SMTP_PORT = "port"
                    BOOKSHELF_SMTP_USER = "username"
                    BOOKSHELF_SMTP_PASSWORD = "password"
                    BOOKSHELF_MAIL_FROM = "sender"
                }
                component = [metadata.name]
            }
        } if _instance_config.mailFrom else {})
    }
    _application
}

pkg = lambda _instance_config: ConfigBookshelf, settings: any -> any {
    engine.render( application( _instance_config ), settings, _instance_config )
}
```

Notes:
- The lambda body must start with an assignment (`_application = …`), then return it; a bare
  `schema.Application {` there is a syntax error.
- **Optional parts:** an `if` line inside the block works only in `env` (and other blocks with
  one value type). For `data`, `services` and `components`, append with `|`:
  `{ … } | ({ … } if _instance_config.x else {})`. An `if` there fails with "Cannot add member
  '…' to 'schemas [...]'".
- **Optional components** depend on a setting the same way; their storage requirements stay in
  `metadata.persistence` and must be bound anyway.
- **Optional secrets** depend on a setting: every `Secret` item must exist in the secret store,
  or the instance's ExternalSecret fails.
- **Mail:** the `sender*` codes need `EMailSettings.sender`; tie it to a setting such as
  `mailFrom` and add the service only when it is set, as above.
- `hostHeader = True` sends the instance's public host name: needed for applications that only
  accept requests for their own URL (Django's `ALLOWED_HOSTS`, apps with a configured base URL).
- Larger generated content (a configuration file, an env block shared by components) goes into a
  lambda of its own below `pkg`, named `_<what>`, e.g. `_settingsFile( _instance_config )`.
- Several images: `# kplan:version` marks the tag that sets the package version.
- One `if` line in `env` may guard several variables: indent them all below it.
- Booleans in env are strings: `{ value = "true" if _instance_config.x else "false" }`; lists:
  `{ value = ",".join( _instance_config.languages ) }`.

## `apps/<name>/kplan.yaml` and `apps/<name>/main.k`

```yaml
apiVersion: kplan.io/v1alpha1
kind: KPlan
spec:
  package: { type: path, url: ../../library/bookshelf }
```

```kcl
import packages.bookshelf as pkg
import platform.prod
import schema

pkg.pkg( pkg.ConfigBookshelf {
    language = "de"
    mailFrom = "Bookshelf <bookshelf@example.com>"
    persistence = {
        data = schema.VolumeRequest {}
        covers = schema.VolumeRequest { size = "20Gi" }
    }
}, prod.settings )
```

The instance binds every storage requirement that is not `optional` (`persistence`); rendering
fails otherwise. Set the optional settings that add parts (here `mailFrom`), so that the check
renders them too.

## `<category>/<name>/<name>_test.k` (optional)

```kcl
test_defaults = lambda {
    _app = application( ConfigBookshelf {} )
    assert _app.components.bookshelf.units.bookshelf.env.BOOKSHELF_LANGUAGE.value == "en"
    assert "mail" not in _app.services
    assert "adminPassword" not in _app.data
}

test_admin = lambda {
    _app = application( ConfigBookshelf { adminUser = "alice" } )
    assert "adminPassword" in _app.data
}
```
