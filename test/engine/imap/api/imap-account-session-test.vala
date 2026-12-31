/*
 * Copyright 2026 The Convey contributors
 *
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */

class Convey.Imap.AccountSessionTest : TestCase {


    private const uint CONNECT_TIMEOUT = 5;

    private const string IMPORTANT_LIST =
        "* LIST (\\HasNoChildren \\Important) \"/\" \"[Gmail]/Important\"";
    private const string JUNK_LIST =
        "* LIST (\\HasNoChildren \\Junk) \"/\" \"[Gmail]/Spam\"";
    private const string IMPORTANT_STATUS =
        "* STATUS \"[Gmail]/Important\" (MESSAGES 926 RECENT 0 UIDNEXT 26428 UIDVALIDITY 9 UNSEEN 211)";
    private const string JUNK_STATUS =
        "* STATUS \"[Gmail]/Spam\" (MESSAGES 5 RECENT 0 UIDNEXT 3879 UIDVALIDITY 3 UNSEEN 2)";

    private TestServer? server = null;


    public AccountSessionTest() {
        base("Convey.Imap.AccountSessionTest");
        add_test("fetch_folder", fetch_folder);
        add_test("fetch_folder_late_list", fetch_folder_late_list);
        add_test("fetch_folder_late_status", fetch_folder_late_status);
        add_test("fetch_folder_only_late_list", fetch_folder_only_late_list);
    }

    protected override void set_up() throws GLib.Error {
        this.server = new TestServer();
    }

    protected override void tear_down() {
        this.server.stop();
        this.server = null;
    }

    public void fetch_folder() throws GLib.Error {
        assert_junk_fetched({ JUNK_LIST }, { JUNK_STATUS });
    }

    public void fetch_folder_late_list() throws GLib.Error {
        assert_junk_fetched({ IMPORTANT_LIST, JUNK_LIST }, { JUNK_STATUS });
    }

    public void fetch_folder_late_status() throws GLib.Error {
        assert_junk_fetched({ JUNK_LIST }, { IMPORTANT_STATUS, JUNK_STATUS });
    }

    public void fetch_folder_only_late_list() throws GLib.Error {
        ClientSession session = open_session(() => {
                add_list_script({ IMPORTANT_LIST });
            });
        try {
            fetch_junk(session);
            assert_not_reached();
        } catch (EngineError.NOT_FOUND err) {
            // All good
        }
        close_session(session);
    }

    private void assert_junk_fetched(string[] list, string[] status)
        throws GLib.Error {
        ClientSession session = open_session(() => {
                add_list_script(list);
                this.server.add_script_line(
                    RECEIVE_LINE,
                    "a005 STATUS \"[Gmail]/Spam\" (MESSAGES RECENT UIDNEXT UIDVALIDITY UNSEEN)"
                );
                foreach (string line in status) {
                    this.server.add_script_line(SEND_LINE, line);
                }
                this.server.add_script_line(SEND_LINE, "a005 OK Success");
            });

        Imap.Folder junk = fetch_junk(session);
        assert_equal<int?>(junk.properties.email_unread, 2);
        assert_equal<int?>(junk.properties.email_total, 5);
        assert_true(junk.properties.attrs.get_special_use() == JUNK);

        close_session(session);
    }

    private void add_list_script(string[] list) {
        this.server.add_script_line(
            RECEIVE_LINE, "a004 LIST \"\" \"[Gmail]/Spam\""
        );
        foreach (string line in list) {
            this.server.add_script_line(SEND_LINE, line);
        }
        this.server.add_script_line(SEND_LINE, "a004 OK Success");
    }

    private Imap.Folder fetch_junk(ClientSession session) throws GLib.Error {
        var root = new FolderRoot("#test");
        var article = new AccountSession(root, session);
        try {
            article.fetch_folder_async.begin(
                root.get_child("[Gmail]").get_child("Spam"),
                null,
                this.async_completion
            );
            return article.fetch_folder_async.end(async_result());
        } finally {
            article.close();
        }
    }

    private delegate void ScriptFunc();

    private ClientSession open_session(ScriptFunc add_script)
        throws GLib.Error {
        this.server.add_script_line(
            SEND_LINE,
            "* OK [CAPABILITY IMAP4rev1 LOGIN] localhost test server ready"
        );
        this.server.add_script_line(
            RECEIVE_LINE, "a001 login test password"
        );
        this.server.add_script_line(
            SEND_LINE, "a001 OK [CAPABILITY IMAP4rev1 NAMESPACE] ohhai"
        );
        this.server.add_script_line(RECEIVE_LINE, "a002 LIST \"\" INBOX");
        this.server.add_script_line(
            SEND_LINE, "* LIST (\\HasNoChildren) \"/\" INBOX"
        );
        this.server.add_script_line(SEND_LINE, "a002 OK there");
        this.server.add_script_line(RECEIVE_LINE, "a003 NAMESPACE");
        this.server.add_script_line(
            SEND_LINE, "* NAMESPACE ((\"\" \"/\")) NIL NIL"
        );
        this.server.add_script_line(SEND_LINE, "a003 OK there");
        add_script();
        this.server.add_script_line(WAIT_FOR_DISCONNECT, "");

        var session = new ClientSession(
            new Endpoint(this.server.get_client_address(), NONE, 10),
            new Quirks()
        );
        session.connect_async.begin(
            CONNECT_TIMEOUT, null, this.async_completion
        );
        session.connect_async.end(async_result());
        session.initiate_session_async.begin(
            new Credentials(PASSWORD, "test", "password"),
            null,
            this.async_completion
        );
        session.initiate_session_async.end(async_result());
        return session;
    }

    private void close_session(ClientSession session) throws GLib.Error {
        session.disconnect_async.begin(null, this.async_completion);
        session.disconnect_async.end(async_result());

        TestServer.Result result = this.server.wait_for_script(this.main_loop);
        assert_true(
            result.succeeded,
            result.error != null ? result.error.message : "Server result failed"
        );
    }

}
