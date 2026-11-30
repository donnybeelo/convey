/*
 * Copyright 2017 Michael Gratton <mike@vee.net>
 *
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */

class ConversationPageStateTest : Components.WebViewTestCase<ConversationWebView> {

    public ConversationPageStateTest() {
        base("ConversationPageStateTest");
        add_test("is_deceptive_text_not_url", is_deceptive_text_not_url);
        add_test("is_deceptive_text_identical_text", is_deceptive_text_identical_text);
        add_test("is_deceptive_text_matching_url", is_deceptive_text_matching_url);
        add_test("is_deceptive_text_common_href_subdomain", is_deceptive_text_common_href_subdomain);
        add_test("is_deceptive_text_common_text_subdomain", is_deceptive_text_common_text_subdomain);
        add_test("is_deceptive_text_deceptive_href", is_deceptive_text_deceptive_href);
        add_test("is_deceptive_text_non_matching_subdomain", is_deceptive_text_non_matching_subdomain);
        add_test("is_deceptive_text_different_domain", is_deceptive_text_different_domain);
        add_test("is_deceptive_text_embedded_domain", is_deceptive_text_embedded_domain);
        add_test("is_deceptive_text_innocuous", is_deceptive_text_innocuous);
        add_test("is_deceptive_text_gitlab", is_deceptive_text_gitlab);
        add_test("is_descendant_of", is_descendant_of);
        add_test("is_descendant_of_with_class", is_descendant_of_with_class);
        add_test("is_descendant_of_no_match", is_descendant_of_no_match);
        add_test("is_descendant_of_lax", is_descendant_of_lax);
        add_test("folded_quote_height", folded_quote_height);
        add_test("viewport_height_does_not_grow", viewport_height_does_not_grow);
        add_test("pinch_zooms_related_view", pinch_zooms_related_view);
        add_test("pinch_anchor_keeps_point_in_view", pinch_anchor_keeps_point_in_view);
        add_test("sliding_viewport_reports_scrolls", sliding_viewport_reports_scrolls);

        try {
            ConversationWebView.load_resources();
        } catch (GLib.Error err) {
            GLib.assert_not_reached();
        }
    }

    public void is_deceptive_text_not_url() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("ohhai!", "http://example.com") ==
               ConversationWebView.DeceptiveText.NOT_DECEPTIVE);
    }

    public void is_deceptive_text_identical_text() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("http://example.com", "http://example.com") ==
               ConversationWebView.DeceptiveText.NOT_DECEPTIVE);
    }

    public void is_deceptive_text_matching_url() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("example.com", "http://example.com") ==
               ConversationWebView.DeceptiveText.NOT_DECEPTIVE);
    }

    public void is_deceptive_text_common_href_subdomain() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("example.com", "http://foo.example.com") ==
               ConversationWebView.DeceptiveText.NOT_DECEPTIVE);
    }

    public void is_deceptive_text_common_text_subdomain() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("www.example.com", "http://example.com") ==
               ConversationWebView.DeceptiveText.NOT_DECEPTIVE);
    }

    public void is_deceptive_text_deceptive_href() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("www.example.com", "ohhai!") ==
               ConversationWebView.DeceptiveText.DECEPTIVE_HREF);
    }

    public void is_deceptive_text_non_matching_subdomain() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("www.example.com", "phishing.com") ==
               ConversationWebView.DeceptiveText.DECEPTIVE_DOMAIN);
    }

    public void is_deceptive_text_different_domain() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("www.example.com", "phishing.net") ==
               ConversationWebView.DeceptiveText.DECEPTIVE_DOMAIN);
    }

    public void is_deceptive_text_embedded_domain() throws GLib.Error {
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("Check out why phishing.net is bad!", "example.com") ==
               ConversationWebView.DeceptiveText.NOT_DECEPTIVE);
    }

    public void is_deceptive_text_innocuous() throws GLib.Error {
        // https://gitlab.gnome.org/GNOME/geary/issues/400
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("This will be fixed in the next freedesktop-sdk release (18.08.30)", "example.com") ==
               ConversationWebView.DeceptiveText.NOT_DECEPTIVE);
    }

    public void is_deceptive_text_gitlab() throws GLib.Error {
        // Link text in gitlab is "@user.name", which was previously false positive (@ can't be part of a domain)
        load_body_fixture("<p>my hovercraft is full of eels</p>");
        assert(exec_is_deceptive_text("@user.name", "http://gitlab.org/user.name") ==
               ConversationWebView.DeceptiveText.NOT_DECEPTIVE);
    }

    public void is_descendant_of() throws GLib.Error {
        load_body_fixture("<blockquote><div id='test'>ohhai</div></blockquote>");
        assert(
            Util.JS.to_bool(
                run_javascript("""
                    ConversationPageState.isDescendantOf(
                        document.getElementById('test'), "BLOCKQUOTE"
                    );
                """)
           )
        );
    }

    public void is_descendant_of_with_class() throws GLib.Error {
        load_body_fixture("<blockquote class='test-class'><div id='test'>ohhai</div></blockquote>");
        assert(
            Util.JS.to_bool(
                run_javascript("""
                    ConversationPageState.isDescendantOf(
                        document.getElementById('test'), "BLOCKQUOTE", "test-class"
                    );
                """)
           )
        );
    }

    public void is_descendant_of_no_match() throws GLib.Error {
        load_body_fixture("<blockquote class='test-class'><div id='test'>ohhai</div></blockquote>");
        assert(
            Util.JS.to_bool(
                run_javascript("""
                    ConversationPageState.isDescendantOf(
                        document.getElementById('test'), "DIV"
                    );
                """)
           )
        );
    }

    public void is_descendant_of_lax() throws GLib.Error {
        load_body_fixture("<blockquote class='test-class'><div id='test'>ohhai</div></blockquote>");
        assert(
            Util.JS.to_bool(
                run_javascript("""
                    ConversationPageState.isDescendantOf(
                        document.getElementById('test'), "DIV", null, false
                    );
                """)
           )
        );
    }


    public void folded_quote_height() throws GLib.Error {
        var window = new Gtk.Window();
        window.set_default_size(800, 600);
        window.child = (Gtk.Widget) this.test_view;
        window.present();

        string lines = "";
        for (int i = 0; i < 60; i++) {
            lines += "line<br>";
        }
        load_body_fixture("<p>hello</p><blockquote>" + lines + "</blockquote>");

        double folded = Util.JS.to_double(
            run_javascript("convey.getPreferredHeight()")
        );
        double unfolded = Util.JS.to_double(
            run_javascript("""
                document.querySelector(".convey-shower button").click();
                convey.getPreferredHeight();
            """)
        );
        window.destroy();

        assert(folded < 300);
        assert(unfolded > 900);
    }

    public void viewport_height_does_not_grow() throws GLib.Error {
        var window = new Gtk.Window();
        window.set_default_size(800, 600);
        window.child = (Gtk.Widget) this.test_view;
        window.present();

        load_body_fixture("<div style='min-height:100vh'>hello</div>");

        var loop = new GLib.MainLoop();
        GLib.Timeout.add(2000, () => {
            loop.quit();
            return GLib.Source.REMOVE;
        });
        loop.run();

        bool fits = Util.JS.to_bool(
            run_javascript("convey.getPreferredHeight() < screen.height + 100")
        );
        window.destroy();

        assert(fits);
    }

    public void pinch_zooms_related_view() throws GLib.Error {
        var related = new ConversationWebView.with_related_view(
            this.config, null, this.test_view
        );
        var box = new Gtk.Box(VERTICAL, 0);
        box.append(this.test_view);
        box.append(related);
        var window = new Gtk.Window();
        window.child = box;
        window.present();

        load_body_fixture("<p>hello</p>");
        related.load_html_headless("<p>hello</p>");
        unowned GLib.MainContext? main_context = GLib.MainContext.get_thread_default();
        while (!related.is_content_loaded) {
            main_context.iteration(true);
        }

        foreach (var view in new ConversationWebView[] { this.test_view, related }) {
            double before = view.zoom_level;
            var controllers = view.observe_controllers();
            for (uint i = 0; i < controllers.get_n_items(); i++) {
                var pinch = controllers.get_item(i) as Gtk.GestureZoom;
                if (pinch != null) {
                    GLib.Signal.emit_by_name(pinch, "begin", null);
                    GLib.Signal.emit_by_name(pinch, "scale-changed", 1.5);
                    GLib.Signal.emit_by_name(pinch, "end", null);
                }
            }
            var loop = new GLib.MainLoop();
            GLib.Timeout.add(500, () => {
                loop.quit();
                return GLib.Source.REMOVE;
            });
            loop.run();
            assert(view.zoom_level > before);
        }

        double magnified = Util.JS.to_double(
            run_javascript("visualViewport.scale")
        );
        window.destroy();

        assert(magnified == 1.0);
    }

    public void pinch_anchor_keeps_point_in_view() throws GLib.Error {
        var window = new Gtk.Window();
        window.set_default_size(800, 600);
        window.child = (Gtk.Widget) this.test_view;
        window.present();

        load_body_fixture("<div style='width:1500px'>wide</div>");
        for (int i = 0; i < 7; i++) {
            this.test_view.zoom_in();
            wait(100);
        }
        wait(500);

        string point = "document.scrollingElement.scrollLeft + 0.5 * document.scrollingElement.clientWidth";
        double before = Util.JS.to_double(run_javascript(
            "document.scrollingElement.scrollLeft = 100; convey.setPinchAnchor(0.5); " + point
        ));
        this.test_view.zoom_out();
        wait(100);
        this.test_view.zoom_out();
        wait(500);
        double after = Util.JS.to_double(run_javascript(point));
        window.destroy();

        assert(before > 100);
        assert(Math.fabs(after - before) < 10);
    }

    public void sliding_viewport_reports_scrolls() throws GLib.Error {
        var viewport = new ConversationWebViewport(this.test_view);
        var scroller = new Gtk.ScrolledWindow();
        scroller.child = viewport;
        var window = new Gtk.Window();
        window.set_default_size(800, 300);
        window.child = scroller;
        window.present();

        string lines = "";
        for (int i = 0; i < 400; i++) {
            lines += "line<br>";
        }
        load_body_fixture(lines);
        wait(500);

        int reported = 0;
        this.test_view.scrolled.connect(() => reported++);
        var adj = scroller.vadjustment;
        for (double y = 0; y < adj.upper - adj.page_size; y += 100) {
            adj.value = y;
            wait(30);
        }
        wait(500);
        window.destroy();

        assert(adj.upper > 3000);
        assert(reported > 0);
    }

    private void wait(uint ms) {
        var loop = new GLib.MainLoop();
        GLib.Timeout.add(ms, () => {
            loop.quit();
            return GLib.Source.REMOVE;
        });
        loop.run();
    }

    protected override ConversationWebView set_up_test_view(GLib.File cache_dir) {
        return new ConversationWebView(this.config, cache_dir);
    }

    private uint exec_is_deceptive_text(string text, string href)
        throws GLib.Error {
        uint ret = 0;
        try {
            ret = (uint) Util.JS.to_int32(
                run_javascript(@"ConversationPageState.isDeceptiveText(\"$text\", \"$href\")")
            );
        } catch (Util.JS.Error err) {
            print("Util.JS.Error: %s\n", err.message);
            assert_not_reached();
        } catch (Error err) {
            print("WKError: %s\n", err.message);
            assert_not_reached();
        }
        return ret;
    }

}
