/*
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */

public class Application.MainWindowTest : TestCase {

    private enum Page { FOLDERS, CONVERSATIONS, VIEWER, COMPOSER }

    private Client? client = null;
    private AccountContext? account = null;

    public MainWindowTest() {
        base("Application.MainWindowTest");
        add_test("fits_every_size", fits_every_size);
    }

    public override void set_up() throws GLib.Error {
        this.client = new Client();
        this.client.flags |= GLib.ApplicationFlags.NON_UNIQUE;
        this.client.start_controller = false;
        string[] args = { Config.INSTALL_PREFIX + "/bin/convey", "-v" };
        unowned string[] unowned_args = args;
        int status;
        this.client.local_command_line(ref unowned_args, out status);
        this.client.register(null);

        var info = new Convey.AccountInformation(
            "account_01",
            Convey.ServiceProvider.OTHER,
            new Mock.CredentialsMediator(),
            new Convey.RFC822.MailboxAddress("A Long Account Name", "a.long.address@example.com")
        );
        var mock_account = new Mock.Account(info);
        this.account = new AccountContext(
            mock_account,
            new Convey.App.SearchFolder(mock_account, new Convey.FolderRoot("", false)),
            new Convey.App.EmailStore(mock_account),
            new ContactStore(mock_account, Folks.IndividualAggregator.dup())
        );
    }

    public override void tear_down() {
        this.account = null;
        this.client = null;
    }

    public void fits_every_size() throws GLib.Error {
        LayoutAssertions.set_up_display();
        GLib.Test.log_set_fatal_handler(
            (domain, level, message) => !(domain == "Adwaita" && "exceeds" in message)
        );
        int[] widths = { LayoutAssertions.PHONE_WIDTH, 600, 1000, 1400 };
        Page[] pages = { FOLDERS, CONVERSATIONS, VIEWER, COMPOSER };

        foreach (double scale in LayoutAssertions.TEXT_SCALES) {
            LayoutAssertions.set_text_scale(scale);
            foreach (int width in widths) {
                foreach (Page page in pages) {
                    var window = new MainWindow(this.client);
                    window.maximized = false;
                    window.set_default_size(width, LayoutAssertions.PHONE_HEIGHT);
                    window.present();
                    LayoutAssertions.iterate();
                    show_page(window, page);
                    LayoutAssertions.iterate();

                    string? problem = LayoutAssertions.window_overflow(
                        window, width, LayoutAssertions.PHONE_HEIGHT
                    );
                    assert_true(
                        problem == null,
                        "%d wide at text scale %g showing %s: %s".printf(
                            width, scale, page.to_string(), problem ?? ""
                        )
                    );
                    window.destroy();
                    LayoutAssertions.iterate();
                }
            }
        }
    }

    private void show_page(MainWindow window, Page page) {
        var outer = (Adw.NavigationSplitView) window.get_template_child(typeof(MainWindow), "outer_view");
        var inner = (Adw.OverlaySplitView) window.get_template_child(typeof(MainWindow), "inner_view");
        switch (page) {
        case FOLDERS:
            outer.show_content = false;
            inner.show_sidebar = true;
            break;
        case CONVERSATIONS:
            outer.show_content = false;
            inner.show_sidebar = false;
            break;
        case VIEWER:
            outer.show_content = true;
            break;
        case COMPOSER:
            outer.show_content = true;
            var composer = new Composer.Widget(
                new Composer.MockApplicationInterface(), this.client.config, this.account
            );
            composer.load_empty_body.begin(null, this.async_completion);
            composer.load_empty_body.end(async_result());
            window.conversation_viewer.do_compose(composer);
            break;
        }
    }
}
