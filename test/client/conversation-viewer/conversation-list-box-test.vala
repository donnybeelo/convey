/*
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */

public class ConversationListBoxTest : TestCase {


    private const string MESSAGE =
        "From: Alice <alice@example.net>\r\n" +
        "To: Bob <bob@example.com>\r\n" +
        "Subject: Test %d\r\n" +
        "Date: Fri, 21 Nov 1997 10:01:10 -0600\r\n" +
        "Message-ID: <test%d@example.net>\r\n" +
        "References: <test1@example.net>\r\n" +
        "MIME-Version: 1.0\r\n" +
        "Content-Type: text/html; charset=utf-8\r\n" +
        "\r\n" +
        "<p>Hello</p><img src=\"https://example.net/%d.png\">\r\n";

    private const int64 TIMEOUT_USEC = 5 * 1000000;


    private Application.Configuration? config = null;
    private Mock.Account? account = null;
    private Convey.App.EmailStore? email_store = null;
    private Application.ContactStore? contacts = null;
    private Convey.App.ConversationMonitor? monitor = null;
    private Convey.App.Conversation? conversation = null;
    private Gtk.Window? window = null;
    private Gtk.ScrolledWindow? scroller = null;

    private GLib.LogLevelFlags fatal_mask;
    private int web_views_seen = 0;
    private int widgets_alive = 0;


    public ConversationListBoxTest() {
        base("ConversationListBoxTest");
        add_test("freed_when_loaded", freed_when_loaded);
        add_test("freed_when_load_interrupted", freed_when_load_interrupted);
    }

    public override void set_up() throws GLib.Error {
        // GTK warns about the email actions' targets not being set yet
        // as the menus are constructed, and contacts aren't loaded
        // without a main window, so don't treat either as fatal
        this.fatal_mask = GLib.Log.set_always_fatal(LEVEL_ERROR);

        Util.Date.init();
        this.config = new Application.Configuration(Application.Client.SCHEMA_ID);
        Components.WebView.init_web_context(
            this.config,
            GLib.File.new_for_path(Config.BUILD_ROOT_DIR).get_child("src")
        );
        Components.WebView.load_resources(GLib.File.new_for_path("/tmp"));
        ConversationWebView.load_resources();

        this.account = new Mock.Account(
            new Convey.AccountInformation(
                "test",
                OTHER,
                new Mock.CredentialsMediator(),
                new Convey.RFC822.MailboxAddress(null, "bob@example.com")
            )
        );
        this.email_store = new Convey.App.EmailStore(this.account);
        this.contacts = new Application.ContactStore(
            this.account, Folks.IndividualAggregator.dup()
        );

        var root = new Convey.FolderRoot("#test", false);
        var folder = new Mock.Folder(
            this.account, null, root.get_child("test"), NONE, null
        );
        // Conversations can only be constructed by a monitor. Have each
        // message reference the first so they all share the same one.
        var emails = new Gee.ArrayList<Convey.Email>();
        for (int i = 1; i <= 3; i++) {
            emails.add(new_email(i));
        }
        // See ConversationMonitorTest.setup_monitor for this sequence
        folder.expect_call("open_async");
        folder.expect_call("list_email_by_id_async").returns_object(emails);
        for (int i = 0; i < 3; i++) {
            this.account.expect_call("get_special_folder");
        }
        for (int i = 0; i < emails.size; i++) {
            this.account.expect_call("local_search_message_id_async");
        }
        this.account.expect_call("get_containing_folders_async")
            .returns_object(new_folder_paths(emails, folder.path));

        this.monitor = new Convey.App.ConversationMonitor(
            folder, ConversationEmail.REQUIRED_FOR_LOAD, 1
        );
        this.monitor.start_monitoring.begin(NONE, null, this.async_completion);
        this.monitor.start_monitoring.end(async_result());
        int64 end = GLib.get_monotonic_time() + TIMEOUT_USEC;
        while (this.monitor.size == 0 && GLib.get_monotonic_time() < end) {
            iterate_for(10000);
        }
        this.conversation = Convey.Collection.first(this.monitor.read_only_view);
        assert_equal<int?>(this.conversation.get_count(), 3);

        this.scroller = new Gtk.ScrolledWindow();
        this.window = new Gtk.Window();
        this.window.set_default_size(600, 600);
        this.window.child = this.scroller;
        this.window.present();

        this.web_views_seen = 0;
        this.widgets_alive = 0;
    }

    public override void tear_down() {
        this.window.destroy();
        this.window = null;
        this.scroller = null;
        this.conversation = null;
        this.monitor = null;
        this.contacts = null;
        this.email_store = null;
        this.account = null;
        this.config = null;
        GLib.Log.set_always_fatal(this.fatal_mask);
    }

    public void freed_when_loaded() throws GLib.Error {
        show_and_remove_list(-1);
        assert_true(this.web_views_seen > 0, "No web views were created");
        assert_all_freed();
    }

    public void freed_when_load_interrupted() throws GLib.Error {
        // Interrupt before, during and after web views are created,
        // mapped, and have loaded
        foreach (int64 delay in new int64[] { 0, 5000, 20000, 60000, 200000 }) {
            show_and_remove_list(delay);
            assert_all_freed();
        }
    }

    // Waits for the list to load fully if the given delay is negative
    private void show_and_remove_list(int64 delay_usec) throws GLib.Error {
        var list = new ConversationListBox(
            this.conversation,
            true,
            this.email_store,
            this.contacts,
            this.config,
            this.scroller.vadjustment
        );
        this.scroller.child = list;

        list.load_conversation.begin(
            Gee.Collection.empty<Convey.EmailIdentifier>(),
            null,
            this.async_completion
        );
        if (delay_usec < 0) {
            list.load_conversation.end(async_result());
            // Let the rest of the conversation load in the background
            iterate_for(1000000);
        } else {
            iterate_for(delay_usec);
        }

        track(list);
        this.scroller.child = null;
        list.cancel_conversation_load();
        if (delay_usec >= 0) {
            try {
                list.load_conversation.end(async_result());
            } catch (GLib.IOError.CANCELLED err) {
                // Expected
            }
        }
    }

    private void track(Gtk.Widget widget) {
        if (widget is ConversationListBox ||
            widget is ConversationEmail ||
            widget is ConversationMessage ||
            widget is ConversationWebView) {
            this.widgets_alive++;
            widget.weak_ref(on_widget_freed);
        }
        if (widget is ConversationWebView) {
            this.web_views_seen++;
        }
        for (unowned Gtk.Widget? child = widget.get_first_child();
             child != null;
             child = child.get_next_sibling()) {
            track(child);
        }
    }

    private void on_widget_freed(GLib.Object widget) {
        this.widgets_alive--;
    }

    private void assert_all_freed() throws GLib.Error {
        int64 end = GLib.get_monotonic_time() + TIMEOUT_USEC;
        while (this.widgets_alive > 0 && GLib.get_monotonic_time() < end) {
            iterate_for(50000);
        }
        assert_equal<int?>(this.widgets_alive, 0, "Leaked widgets");
    }

    private void iterate_for(int64 usec) {
        int64 end = GLib.get_monotonic_time() + usec;
        while (GLib.get_monotonic_time() < end) {
            if (!GLib.MainContext.default().iteration(false)) {
                GLib.Thread.usleep(1000);
            }
        }
    }

    private Gee.MultiMap<Convey.EmailIdentifier,Convey.FolderPath>
        new_folder_paths(Gee.Collection<Convey.Email> emails,
                         Convey.FolderPath path) {
        var paths = new Gee.HashMultiMap<
            Convey.EmailIdentifier,Convey.FolderPath
        >();
        foreach (var email in emails) {
            paths.set(email.id, path);
        }
        return paths;
    }

    private Convey.Email new_email(int id) throws GLib.Error {
        var email = new Convey.Email.from_message(
            new Mock.EmailIdentifer(id),
            new Convey.RFC822.Message.from_buffer(
                new Convey.Memory.StringBuffer(MESSAGE.printf(id, id, id))
            )
        );
        email.set_message_preview(
            new Convey.RFC822.PreviewText.from_string("Hello")
        );
        email.set_flags(new Convey.EmailFlags());
        email.set_email_properties(
            new Mock.EmailProperties(new GLib.DateTime.now_local())
        );
        return email;
    }

}
