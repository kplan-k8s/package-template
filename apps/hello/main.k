# A test instance, as a service owner would write it: the package `hello` with the platform's
# settings.
import packages.hello as pkg
import platform

pkg.pkg( pkg.ConfigHello {
    greeting = "Grüezi"
}, platform.settings )
