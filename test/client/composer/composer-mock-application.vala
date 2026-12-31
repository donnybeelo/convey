/*
 * Copyright © 2020 Michael Gratton <mike@vee.net>
 *
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */

internal class Composer.MockApplicationInterface :
    GLib.Object,
    Application.AccountInterface,
    ApplicationInterface,
    ValaUnit.TestAssertions,
    ValaUnit.MockObject {


    protected Gee.Queue<ValaUnit.ExpectedCall> expected {
        get; set; default = new Gee.LinkedList<ValaUnit.ExpectedCall>();
    }


    internal Application.AccountContext? get_context_for_account(Convey.AccountInformation account)  {
        try {
            return object_call<Application.AccountContext?>(
                "get_account_contexts",
                {account},
                null
            );
        } catch (GLib.Error err) {
            // fine
            return null;
        }
    }

    internal Gee.Collection<Application.AccountContext> get_account_contexts() {
        try {
            return object_call<Gee.Collection<Application.AccountContext>>(
                "get_account_contexts",
                {},
                Gee.Collection.empty()
            );
        } catch (GLib.Error err) {
            // fine
            return Gee.Collection.empty();
        }
    }

    public void report_problem(Convey.ProblemReport report) {
        try {
            void_call("report_problem", {report});
        } catch (GLib.Error err) {
            // fine
        }
    }

    internal async void send_composed_email(Widget composer) {
        try {
            void_call("send_composed_email", {composer});
        } catch (GLib.Error err) {
            // fine
        }
    }

    internal async void save_composed_email(Widget composer) {
        try {
            void_call("save_composed_email", {composer});
        } catch (GLib.Error err) {
            // fine
        }
    }

    internal async void discard_composed_email(Widget composer) {
        try {
            void_call("discard_composed_email", {composer});
        } catch (GLib.Error err) {
            // fine
        }
    }

    internal GLib.File get_web_cache_dir() {
        try {
            return File.new_for_path(DirUtils.make_tmp("convey-widget-test-XXXXXX"));
        } catch (GLib.Error err) {
            // We'll assert later
        }
        GLib.assert_not_reached();
    }
}
