/*
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */

namespace LayoutAssertions {

    public const int PHONE_WIDTH = 360;
    public const int PHONE_HEIGHT = 294;
    public const double[] TEXT_SCALES = { 1.0, 1.25, 1.5 };

    public void set_up_display() throws GLib.Error {
        Gtk.Settings.get_default().gtk_decoration_layout = ":minimize,maximize,close";
        Gtk.Settings.get_default().gtk_enable_animations = false;
        var css = new Gtk.CssProvider();
        css.load_from_resource("/net/donnybeelo/Convey/style.css");
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        );
        var no_frame = new Gtk.CssProvider();
        no_frame.load_from_string("window.solid-csd { padding: 0; margin: 0; border-width: 0; box-shadow: none; }");
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), no_frame, Gtk.STYLE_PROVIDER_PRIORITY_USER
        );
    }

    public void set_text_scale(double scale) {
        Gtk.Settings.get_default().gtk_xft_dpi = (int) (96 * 1024 * scale);
    }

    public Gtk.Window show(Gtk.Widget child) {
        var window = new Gtk.Window() {
            child = child,
            default_width = PHONE_WIDTH,
            default_height = PHONE_HEIGHT
        };
        window.present();
        while (GLib.MainContext.default().iteration(false));
        return window;
    }

    /** Returns null if everything is inside the window at the given size. */
    public string? window_overflow(Gtk.Window window,
                                   int width = PHONE_WIDTH,
                                   int height = PHONE_HEIGHT) {
        if (window.get_width() > width || window.get_height() > height) {
            return "window grew to %dx%d".printf(window.get_width(), window.get_height());
        }
        width = window.get_width();
        height = window.get_height();
        var adw_window = window as Adw.ApplicationWindow;
        Gtk.Widget content = adw_window != null ? adw_window.content : window.child;
        string? too_wide = overflow(content, width);
        if (too_wide != null) {
            return "too wide, " + too_wide;
        }
        int min_height, nat, min_baseline, nat_baseline;
        content.measure(VERTICAL, width, out min_height, out nat, out min_baseline, out nat_baseline);
        if (min_height > height) {
            return "too tall, %dpx high, more than %dpx".printf(min_height, height);
        }
        return outside(window, content, true, true);
    }

    public void iterate() {
        int64 end = GLib.get_monotonic_time() + 100000;
        while (GLib.get_monotonic_time() < end) {
            GLib.MainContext.default().iteration(false);
        }
    }

    private string? outside(Gtk.Window window, Gtk.Widget widget, bool check_x, bool check_y) {
        if (!widget.get_mapped() ||
            (widget is Gtk.Native && widget != window) ||
            (widget.get_type().name() == "AdwGizmo" && widget.get_first_child() == null)) {
            return null;
        }
        Graphene.Rect bounds;
        if (widget.compute_bounds(window, out bounds)) {
            if (bounds.origin.x >= window.get_width() || bounds.origin.y >= window.get_height()) {
                return null;
            }
            bool past_x = check_x && bounds.origin.x + bounds.size.width > window.get_width() + 1;
            bool past_y = check_y && bounds.origin.y + bounds.size.height > window.get_height() + 1;
            if (past_x || past_y) {
                string path = describe(widget);
                for (var parent = widget.get_parent(); parent != null && parent != window; parent = parent.get_parent()) {
                    path = describe(parent) + " > " + path;
                }
                return "%s ends at %g,%g, outside the %dx%d window".printf(
                    path,
                    bounds.origin.x + bounds.size.width,
                    bounds.origin.y + bounds.size.height,
                    window.get_width(),
                    window.get_height()
                );
            }
        }
        if (widget is Gtk.Scrollbar) {
            return null;
        }
        var scroller = widget as Gtk.ScrolledWindow;
        if (scroller != null) {
            check_x = check_x && scroller.hscrollbar_policy == NEVER;
            check_y = check_y && scroller.vscrollbar_policy == NEVER;
        }
        for (var child = widget.get_first_child(); child != null; child = child.get_next_sibling()) {
            string? problem = outside(window, child, check_x, check_y);
            if (problem != null) {
                return problem;
            }
        }
        return null;
    }

    /** Returns null if root fits, otherwise the path to the widest widgets. */
    public string? overflow(Gtk.Widget root, int width) {
        int min = measure_width(root);
        if (min <= width) {
            return null;
        }
        string path = describe(root);
        Gtk.Widget current = root;
        while (true) {
            Gtk.Widget? widest = null;
            for (var child = current.get_first_child(); child != null; child = child.get_next_sibling()) {
                if (child.visible && (widest == null || measure_width(child) > measure_width(widest))) {
                    widest = child;
                }
            }
            if (widest == null || measure_width(widest) <= width) {
                break;
            }
            current = widest;
            path += " > %s (%dpx)".printf(describe(current), measure_width(current));
        }
        return "%dpx wide, more than %dpx: %s".printf(min, width, path);
    }

    private int measure_width(Gtk.Widget widget) {
        int min, nat, min_baseline, nat_baseline;
        widget.measure(HORIZONTAL, -1, out min, out nat, out min_baseline, out nat_baseline);
        return min;
    }

    private string describe(Gtk.Widget widget) {
        string? id = widget.get_buildable_id();
        return id != null ? "%s#%s".printf(widget.get_type().name(), id) : widget.get_type().name();
    }
}
