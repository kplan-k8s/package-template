# Tests of the package, run by `make check` (kplan package-test) with the modules of its test
# instance; not published. They see the package's own names: application, metadata, ConfigHello.
test_greeting = lambda {
    _app = application(ConfigHello { greeting = "Grüezi" })
    assert _app.components.hello.units.hello.env.GREETING.value == "Grüezi"
}

test_default_greeting = lambda {
    _app = application(ConfigHello {})
    assert _app.components.hello.units.hello.env.GREETING.value == "Hello", "the default greeting"
}
