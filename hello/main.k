# The package: one web container behind the ingress gateway. Replace it with yours.
import schema
import engine

# Hello: a web page greeting its visitors. (The comments of the config schema are what
# `kplan describe` shows service owners: write them for yours.)
schema ConfigHello(schema.InstanceConfig):
    # the greeting on the page (default: "Hello")
    greeting?: str


# Identity and requirements of the package, at the top level so that `kplan describe` shows
# them to service owners without an instance configuration: owner, contact, the images with
# their release notes, storage requirements (persistence), custom resource handlers.
metadata = schema.Metadata {
    name = "hello"
    owner = "team-a"
    description = "A web page greeting its visitors"
    # The images, by name; the units take them from here (image = metadata.images.app), and
    # Renovate updates their tags here. The release notes of the version an image has, with
    # {version} for the number in its tag (v2.0.22-alpine: 2.0.22) or {tag} for the tag, e.g.
    # releaseNotes = "https://github.com/<org>/<app>/releases/tag/v{version}"
    images = {
        app = {
            repository = "nginxdemos/hello"
            tag = "0.4"
        }
    }
}

# The application model, separate from rendering so that tests can inspect it.
application = lambda _instance_config: ConfigHello -> schema.Application {
    _application = schema.Application {
        metadata = metadata
        components = {
            (metadata.name) = schema.ComponentService {
                units = {
                    (metadata.name) = schema.ServiceUnit {
                        image = metadata.images.app
                        env = {
                            GREETING = {
                                value = _instance_config.greeting or "Hello"
                            }
                        }
                        ports = {
                            http = {
                                port = 80
                                protocol = "http"
                            }
                        }
                        health = {
                            readiness = {
                                http = "/"
                            }
                        }
                    }
                }
            }
        }
    }
    _application
}

# Entry point used by instances: render all manifests as a YAML stream.
pkg = lambda _instance_config: ConfigHello, settings: any -> any {
    engine.render( application( _instance_config ), settings, _instance_config )
}
