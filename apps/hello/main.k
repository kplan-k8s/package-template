# A test instance, as a service owner would write it: the package `hello` on the platform's
# settings `prod`.
import packages.hello as pkg
import platform.prod

pkg.pkg( pkg.ConfigHello {
    greeting = "Grüezi"
}, prod.settings )
