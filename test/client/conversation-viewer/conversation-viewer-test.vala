/*
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */

public class ConversationViewerTest : TestCase {

    public ConversationViewerTest() {
        base("ConversationViewerTest");
        add_test("fits_phone_width", fits_phone_width);
    }

    public void fits_phone_width() throws GLib.Error {
        LayoutAssertions.set_up_display();
        var config = new Application.Configuration(Application.Client.SCHEMA_ID);
        foreach (double scale in LayoutAssertions.TEXT_SCALES) {
            LayoutAssertions.set_text_scale(scale);
            var viewer = new ConversationViewer(
                config,
                new Application.DecryptedSubjects(
                    GLib.File.new_for_path(GLib.Environment.get_tmp_dir()).get_child("convey-no-legacy-subjects")
                )
            );
            viewer.headerbar.compact = true;
            var window = LayoutAssertions.show(viewer);
            string? problem = LayoutAssertions.window_overflow(window);
            assert_true(problem == null, "At text scale %g, %s".printf(scale, problem ?? ""));
            window.destroy();
        }
    }
}
