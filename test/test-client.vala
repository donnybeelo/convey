/*
 * Copyright 2016-2017 Michael Gratton <mike@vee.net>
 *
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */


int main(string[] args) {
    /*
     * Set env vars right up front to avoid weird bugs
     */

    // Use the memory GSettings DB so we a) always start with default
    // values, and b) don't persist any changes made during a test
    Environment.set_variable("GSETTINGS_BACKEND", "memory", true);

    // Let GSettings know where to find the dev schema
    Environment.set_variable("GSETTINGS_SCHEMA_DIR", Config.GSETTINGS_DIR, true);

    // Constructing any widget makes GTK build an AT-SPI context, which
    // warns when there is no accessibility bus -- and warnings are fatal
    // under the test harness. There is no a11y bus in the Flatpak build
    // sandbox, so disable the backend outright. Set here rather than in
    // the meson test env because it must be in place before Gtk.init().
    Environment.set_variable("GTK_A11Y", "none", true);

    try {
        string home = GLib.DirUtils.make_tmp("convey-client-test-XXXXXX");
        Environment.set_variable("XDG_DATA_HOME", home + "/data", true);
        Environment.set_variable("XDG_CONFIG_HOME", home + "/config", true);
        Environment.set_variable("XDG_CACHE_HOME", home + "/cache", true);
    } catch (GLib.Error err) {
        GLib.error("Unable to create a test home: %s", err.message);
    }

    /*
     * Initialise all the things.
     */

    GLib.Intl.setlocale(LocaleCategory.ALL, "C.UTF-8");

    Gtk.init();
    Test.init(ref args);

    Convey.RFC822.init();
    Convey.HTML.init();
    Convey.Logging.init();
    if (GLib.Test.verbose()) {
        GLib.Log.set_writer_func(Convey.Logging.default_log_writer);
        Convey.Logging.log_to(GLib.stdout);
    }

    /*
     * Hook up all tests into appropriate suites
     */

    TestSuite client = new TestSuite("client");

    // Keep this before other ClientWebView based tests since it tests
    // WebContext init
    client.add_suite(new Accounts.ManagerTest().steal_suite());
    client.add_suite(new Application.CertificateManagerTest().steal_suite());
    client.add_suite(new Application.ClientTest().steal_suite());
    client.add_suite(new Application.ConfigurationTest().steal_suite());
    client.add_suite(new Application.MainWindowTest().steal_suite());
    client.add_suite(new Components.WebViewTest().steal_suite());
    client.add_suite(new Components.ValidatorTest().steal_suite());
    // Keep this before the composer tests. Their OpenPGP key checks can
    // block every background thread if a web process is started at the
    // same time, and email bodies then never load.
    client.add_suite(new ConversationListBoxTest().steal_suite());
    client.add_suite(new ConversationViewerTest().steal_suite());
    client.add_suite(new Composer.WebViewTest().steal_suite());
    client.add_suite(new Composer.WidgetTest().steal_suite());
    client.add_suite(new Util.Cache.Test().steal_suite());
    client.add_suite(new Util.Email.Test().steal_suite());
    client.add_suite(new Util.JS.Test().steal_suite());

    /*
     * Run the tests
     */
    unowned TestSuite root = TestSuite.get_root();
    root.add_suite((owned) client);

    MainLoop loop = new MainLoop();

    int ret = -1;
    Idle.add(() => {
        ret = Test.run();
        loop.quit();
        return Source.REMOVE;
    });

    loop.run();
    return ret;
}
