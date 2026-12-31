/*
 * Copyright © 2016 Software Freedom Conservancy Inc.
 * Copyright © 2017-2020 Michael Gratton <mike@vee.net>
 *
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later).  See the COPYING file in this distribution.
 */

public class ConversationWebView : Components.WebView {


    private const string DECEPTIVE_LINK_CLICKED = "deceptive_link_clicked";
    private const string SCROLLED = "scrolled";
    private const double MAGIC_SCROLL_FACTOR = 2.5;

    /** Specifies the type of deceptive link text when clicked. */
    public enum DeceptiveText {
        // Keep this in sync with JS ConversationPageState
        /** No deceptive text found. */
        NOT_DECEPTIVE = 0,
        /** The link had an invalid HREF value. */
        DECEPTIVE_HREF = 1,
        /** The domain of the link's text did not match the HREF. */
        DECEPTIVE_DOMAIN = 2;
    }

    private static WebKit.UserStyleSheet? app_stylesheet = null;
    private static WebKit.UserScript? app_script = null;

    public static new void load_resources()
        throws Error {
        ConversationWebView.app_script = Components.WebView.load_app_script(
            "conversation-web-view.js"
        );
        ConversationWebView.app_stylesheet = Components.WebView.load_app_stylesheet(
            "conversation-web-view.css"
        );
    }


    private bool scrolls_internally = false;
    private string? find_term = null;

    /** Emitted when the user clicks on a link with deceptive text. */
    public signal void deceptive_link_clicked(
        DeceptiveText reason, string text, string href, Gdk.Rectangle location
    );


    /**
     * Constructs a new web view for displaying an email message body.
     *
     * A new WebKitGTK WebProcess will be constructed for this view.
     */
    public ConversationWebView(Application.Configuration config, GLib.File? cache_dir) {
        base(config, cache_dir);
        init();

        // These only need to be added when creating a new WebProcess,
        // not when sharing one
        this.user_content_manager.add_script(ConversationWebView.app_script);
        this.user_content_manager.add_style_sheet(ConversationWebView.app_stylesheet);
    }

    /**
     * Constructs a new web view for displaying an email message body.
     *
     * The WebKitGTK WebProcess will be shared with the related view's
     * process.
     */
    internal ConversationWebView.with_related_view(
        Application.Configuration config,
        GLib.File? cache_dir,
        ConversationWebView related
    ) {
        base.with_related_view(config, related);
        init();
    }

    /**
     * Constructs a web view that scrolls its own content.
     *
     * The WebKitGTK WebProcess will be shared with the related view's
     * process.
     */
    internal ConversationWebView.standalone(
        Application.Configuration config,
        ConversationWebView related
    ) {
        base.with_related_view(config, related);
        this.scrolls_internally = true;
        init();
    }

    /**
     * Returns the current selection, for prefill as find text.
     */
    public async string? get_selection_for_find() throws Error{
        return yield call_returning<string?>(
            Util.JS.callable("getSelectionForFind"), null
        );
    }

    /**
     * Returns the current selection, for quoting in a message.
     */
    public async string? get_selection_for_quoting() throws Error {
        return yield call_returning<string?>(
            Util.JS.callable("getSelectionForQuoting"), null
        );
    }

    /**
     * Returns the y value for a element, by its id
     */
    public async int? get_anchor_target_y(string anchor_body)
        throws GLib.Error {
        return yield call_returning<int?>(
            Util.JS.callable("getAnchorTargetY").string(anchor_body), null
        );
    }

    /**
     * Highlights user search terms in the message view.
     *
     * Returns the number of matching search terms.
     */
    public async uint highlight_search_terms(Gee.Collection<string> terms,
                                             GLib.Cancellable cancellable)
        throws GLib.IOError.CANCELLED {
        WebKit.FindController controller = get_find_controller();
        this.find_term = Convey.Collection.first(terms);

        // Remove existing highlights
        controller.search_finish();

        // Browser engines don't deal with the multiple
        // highlighting required by search folder matches, only
        // single highlighting for a find-like interface. For now,
        // just highlight the first term

        uint found = 0;
        bool finished = false;

        SourceFunc callback = this.highlight_search_terms.callback;
        ulong found_handler = controller.found_text.connect((count) => {
                if (!finished) {
                    found = count;
                    callback();
                }
            });
        ulong not_found_handler = controller.failed_to_find_text.connect(() => {
                if (!finished) {
                    callback();
                }
            });
        ulong cancelled_handler = cancellable.cancelled.connect(() => {
                if (!finished) {
                    // Do this at idle since per the docs for
                    // GLib.Cancellable.disconnect, disconnecting a
                    // handler from within a handler causes a deadlock.
                    GLib.Idle.add(() => callback());
                }
            });

        controller.search(
            Convey.Collection.first(terms),
            WebKit.FindOptions.CASE_INSENSITIVE |
            WebKit.FindOptions.WRAP_AROUND,
            128
        );

        yield;

        finished = true;
        controller.disconnect(found_handler);
        controller.disconnect(not_found_handler);
        cancellable.disconnect(cancelled_handler);

        if (cancellable.is_cancelled()) {
            throw new IOError.CANCELLED(
                "ConversationWebView highlight search terms cancelled"
            );
        }

        return found;
    }

    /**
     * Unmarks any search terms highlighted in the message view.
     */
    public void unmark_search_terms() {
        this.find_term = null;
        get_find_controller().search_finish();
    }

    /**
     * Selects the next or previous highlighted search term.
     *
     * Returns the match's y position in widget pixels, or -1 if none.
     */
    public async int find_match(bool backwards, bool from_edge)
        throws GLib.Error {
        if (this.find_term == null) {
            return -1;
        }
        int? y = yield call_returning<int?>(
            Util.JS.callable("findMatch")
                .string(this.find_term)
                .bool(backwards)
                .bool(from_edge),
            null
        );
        if (y == null || y < 0) {
            return -1;
        }
        return (int) (y * this.zoom_level * get_text_scale());
    }

    public override void measure(Gtk.Orientation orientation,
                                 int for_size,
                                 out int minimum,
                                 out int natural,
                                 out int minimum_baseline,
                                 out int natural_baseline) {
        minimum = natural = 0;
        minimum_baseline = natural_baseline = -1;
    }

    internal void scroll_to(int y) {
        call_js(
            Util.JS.callable("scrollToY").double(
                y / (this.zoom_level * get_text_scale())
            )
        );
    }

    protected override void scroll_zoom(bool increase) {
        if (!activate_action("win.zoom", "s", increase ? "in" : "out")) {
            base.scroll_zoom(increase);
        }
    }

    internal signal void scrolled();

    private void init() {
        register_message_callback(SCROLLED, (parameters) => scrolled());
        register_message_callback(
            DECEPTIVE_LINK_CLICKED, on_deceptive_link_clicked
        );
        this.content_loaded.connect(send_user_zoom);
        this.notify["zoom-level"].connect(send_user_zoom);
        if (!this.scrolls_internally) {
            this.content_loaded.connect(
                () => call_js(Util.JS.callable("disableScrolling"))
            );
        }

        // Unless standalone, the view is allocated its full content
        // height so it never scrolls internally. Drop WebKit's own scroll
        // controller so scroll gestures bubble to the surrounding
        // ScrolledWindow whole and get stock GTK mechanics (kinetic
        // deceleration, etc). The base class's Ctrl+scroll zoom
        // controller is vertical-only, so leave that one in place.
        var to_remove = new Gee.ArrayList<Gtk.EventController>();
        var controllers = observe_controllers();
        for (uint i = 0; i < controllers.get_n_items(); i++) {
            var scroll = controllers.get_item(i) as Gtk.EventControllerScroll;
            if (scroll != null &&
                scroll.flags != Gtk.EventControllerScrollFlags.VERTICAL) {
                to_remove.add(scroll);
            }
        }
        foreach (var scroll in to_remove) {
            remove_controller(scroll);
        }

        var kinetic = new Gtk.EventControllerScroll(
            Gtk.EventControllerScrollFlags.BOTH_AXES |
            Gtk.EventControllerScrollFlags.KINETIC
        );
        if (this.scrolls_internally) {
            kinetic.scroll.connect(on_page_scroll);
        } else {
            kinetic.scroll.connect(on_horizontal_scroll);
        }
        kinetic.decelerate.connect((controller, vx, vy) => {
                if (controller.get_unit() == Gdk.ScrollUnit.SURFACE) {
                    vx *= MAGIC_SCROLL_FACTOR;
                    vy *= MAGIC_SCROLL_FACTOR;
                }
                fling(vx, vy);
            });
        kinetic.scroll_begin.connect(() => fling(0, 0));
        add_controller(kinetic);
    }

    private void fling(double vx, double vy) {
        string name = this.scrolls_internally ? "flingPage" : "flingHorizontally";
        call_js(Util.JS.callable(name).double(vx).double(vy));
    }

    private bool on_page_scroll(Gtk.EventControllerScroll controller,
                                double dx, double dy) {
        if (controller.get_unit() == Gdk.ScrollUnit.WHEEL) {
            dx *= Math.pow(get_width(), 2.0 / 3.0);
            dy *= Math.pow(get_height(), 2.0 / 3.0);
        } else {
            dx *= MAGIC_SCROLL_FACTOR;
            dy *= MAGIC_SCROLL_FACTOR;
        }
        call_js(Util.JS.callable("scrollPage").double(dx).double(dy));
        return true;
    }

    private bool on_horizontal_scroll(Gtk.EventControllerScroll controller,
                                      double dx, double dy) {
        bool wheel = controller.get_unit() == Gdk.ScrollUnit.WHEEL;
        bool shift = wheel && (controller.get_current_event_state() & Gdk.ModifierType.SHIFT_MASK) != 0;
        double d = shift ? dy : dx;
        if (d != 0) {
            call_js(Util.JS.callable("scrollHorizontally").double(wheel ? d * 50 : d * MAGIC_SCROLL_FACTOR));
        }
        return shift;
    }

    private void send_user_zoom() {
        if (this.is_content_loaded) {
            call_js(Util.JS.callable("setUserZoom").double(this.user_zoom));
        }
    }

    private void on_deceptive_link_clicked(GLib.Variant? parameters) {
        var dict = new GLib.VariantDict(parameters);
        uint reason = (uint) dict.lookup_value(
            "reason", GLib.VariantType.DOUBLE
        ).get_double();

        string href = dict.lookup_value(
            "href", GLib.VariantType.STRING
        ).get_string();

        string text = dict.lookup_value(
            "text", GLib.VariantType.STRING
        ).get_string();

        Gdk.Rectangle location = Gdk.Rectangle();
        var location_dict = new GLib.VariantDict(
            dict.lookup_value("location", GLib.VariantType.VARDICT)
        );
        location.x = (int) location_dict.lookup_value(
            "x", GLib.VariantType.DOUBLE
        ).get_double();
        location.y = (int) location_dict.lookup_value(
            "y", GLib.VariantType.DOUBLE
        ).get_double();
        location.width = (int) location_dict.lookup_value(
            "width", GLib.VariantType.DOUBLE
        ).get_double();
        location.height = (int) location_dict.lookup_value(
            "height", GLib.VariantType.DOUBLE
        ).get_double();

        deceptive_link_clicked(
            (DeceptiveText) reason, text, href, location
        );
    }

}


/**
 * Reserves a message body's full height but only shows a screen-sized
 * slice of the web view, moved and scrolled to follow the visible area.
 */
public class ConversationWebViewport : Gtk.Widget {

    public ConversationWebView web_view { get; private set; }

    private Gtk.ScrolledWindow? scroller = null;
    private int top = 0;
    private int slice = 0;
    private int scrolled_to = -1;
    private Gdk.Paintable? frozen = null;
    private int frozen_top = 0;

    public ConversationWebViewport(ConversationWebView web_view) {
        this.web_view = web_view;
        web_view.set_parent(this);
        web_view.scrolled.connect(() => {
            this.frozen = null;
            queue_draw();
        });
        web_view.notify["preferred-height"].connect(() => {
            this.scrolled_to = -1;
            queue_resize();
        });
    }

    public override void dispose() {
        if (this.web_view != null) {
            this.web_view.unparent();
            this.web_view = null;
        }
        base.dispose();
    }

    public override void map() {
        base.map();
        this.scroller = get_ancestor(
            typeof(Gtk.ScrolledWindow)
        ) as Gtk.ScrolledWindow;
        if (this.scroller != null) {
            this.scroller.vadjustment.value_changed.connect(queue_allocate);
        }
    }

    public override void unmap() {
        if (this.scroller != null) {
            this.scroller.vadjustment.value_changed.disconnect(queue_allocate);
            this.scroller = null;
        }
        base.unmap();
    }

    public override void measure(Gtk.Orientation orientation,
                                 int for_size,
                                 out int minimum,
                                 out int natural,
                                 out int minimum_baseline,
                                 out int natural_baseline) {
        this.web_view.measure(orientation, for_size, null, null, null, null);
        minimum = natural = (orientation == VERTICAL)
            ? this.web_view.preferred_height
            : 0;
        minimum_baseline = natural_baseline = -1;
    }

    public override void size_allocate(int width, int height, int baseline) {
        int screen = height;
        int visible_top = 0;
        Graphene.Point point = { 0, 0 };
        if (this.scroller != null &&
            compute_point(this.scroller, { 0, 0 }, out point)) {
            screen = this.scroller.get_height();
            visible_top = (int) (-point.y);
        }
        visible_top = visible_top.clamp(0, height);
        int visible_bottom = int.min(height, visible_top + screen);

        int max_slice = max_slice_height(width);
        int slice = int.min(height, int.min(screen * 3, max_slice));
        int margin = screen / 2;
        bool near_top = visible_top < this.top + margin && this.top > 0;
        bool near_bottom = visible_bottom > this.top + this.slice - margin &&
            this.top + this.slice < height;
        if (near_top || near_bottom || slice != this.slice) {
            int centre = (visible_top + visible_bottom - slice) / 2;
            this.top = centre.clamp(0, int.max(0, height - slice));
            this.slice = slice;
        }

        this.web_view.allocate(
            width, this.slice, -1,
            new Gsk.Transform().translate({ 0, this.top })
        );
        if (this.top != this.scrolled_to) {
            if (this.frozen == null && this.scrolled_to >= 0) {
                this.frozen = new Gtk.WidgetPaintable(this.web_view).get_current_image();
                this.frozen_top = this.scrolled_to;
            }
            this.scrolled_to = this.top;
            this.web_view.scroll_to(this.top);
        }
    }

    public override void snapshot(Gtk.Snapshot snapshot) {
        base.snapshot(snapshot);
        if (this.frozen != null) {
            snapshot.save();
            snapshot.translate({ 0, this.frozen_top });
            this.frozen.snapshot(
                snapshot,
                this.frozen.get_intrinsic_width(),
                this.frozen.get_intrinsic_height()
            );
            snapshot.restore();
        }
    }

    private int max_slice_height(int width) {
        const uint max_pixels = 8 * 1024 * 1024;
        const int max_texture_size = 16384;
        int height = max_texture_size / get_scale_factor();
        if (width > 0) {
            height = int.min(height, (int) (max_pixels / width));
        }
        return height;
    }
}
