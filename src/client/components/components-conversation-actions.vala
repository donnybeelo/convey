/*
 * Copyright © 2017 Software Freedom Conservancy Inc.
 * Copyright © 2021 Michael Gratton <mike@vee.net>
 *
 * This software is licensed under the GNU Lesser General Public License
 * (version 2.1 or later). See the COPYING file in this distribution.
 */

/**
 * A container of conversation-related actions.
 */
[GtkTemplate (ui = "/net/donnybeelo/Convey/components-conversation-actions.ui")]
public class Components.ConversationActions : Gtk.Box {

    public enum RemoveMode {
        TRASH,
        ARCHIVE,
        MIXED,
        DELETE
    }

    public bool show_conversation_actions {
        get { return this.action_buttons.visible; }
        set {
            if (this.action_buttons.visible == value)
                return;
            this.action_buttons.visible = value;
            notify_property("show-conversation-actions");
        }
    }

    public bool show_response_actions {
        get { return this.response_buttons.visible; }
        set {
            if (this.response_buttons.visible == value)
                return;
            this.response_buttons.visible = value;
            notify_property("show-conversation-actions");
        }
    }

    public bool show_reply_list {
        get { return !this.reply_all_button.visible; }
        set { this.reply_all_button.visible = !value; }
    }

    public bool selection_bar { get; construct; }

    public bool all_starred { get; private set; default = false; }

    public bool compact { get; set; default = false; }

    public FolderPopover copy_popover {
        get {
            unowned var popover = this.copy_message_button.popover as FolderPopover;
            return popover;
        }
    }

    public FolderPopover move_popover {
        get {
            unowned var popover = this.move_message_button.popover as FolderPopover;
            return popover;
        }
    }

    public int selected_conversations { get; set; }

    /** The folder the selected conversations are currently in. */
    public Convey.Folder? source_folder { get; set; }

    private Convey.Account _account;
    public Convey.Account account {
        get {
            return this._account;
        }
        set {
            this._account = value;
            this.update_conversation_buttons();
        }
    }

    [GtkChild] private unowned Gtk.Box response_buttons { get; }
    [GtkChild] private unowned Gtk.Button reply_sender_button;
    [GtkChild] private unowned Gtk.Button reply_all_button;
    [GtkChild] private unowned Gtk.Button reply_list_button;
    [GtkChild] private unowned Gtk.Button forward_button;
    [GtkChild] private unowned Gtk.MenuButton reply_menu_button;

    [GtkChild] private unowned Gtk.MenuButton mark_message_button { get; }
    [GtkChild] private unowned Gtk.MenuButton copy_message_button { get;  }
    [GtkChild] private unowned Gtk.MenuButton move_message_button { get;  }

    [GtkChild] private unowned Gtk.Box action_buttons;
    [GtkChild] private unowned Gtk.Button trash_delete_button;
    [GtkChild] private unowned Gtk.Button star_button;
    [GtkChild] private unowned Gtk.Button select_all_button;

    private RemoveMode remove_mode = TRASH;
    private bool trash_supported = true;
    private GLib.Menu remove_section = new GLib.Menu();
    private GLib.Menu mark_section = new GLib.Menu();
    private FolderPopover compact_copy_popover = new FolderPopover(false);

    static construct {
        set_css_name("components-conversation-actions");
    }

    // GObject style constuction to support loading via GTK Builder files
    construct {
        var mark_menu = new GLib.Menu();
        mark_menu.append_section(null, this.mark_section);
        mark_menu.append_section(null, this.remove_section);

        this.notify["selected-conversations"].connect(() => update_conversation_buttons());
        this.notify["service-provider"].connect(() => update_conversation_buttons());
        this.notify["compact"].connect(() => update_mark_section());
        update_mark_section();
        this.mark_message_button.menu_model = mark_menu;
        this.compact_copy_popover.set_parent(this.action_buttons);
        this.compact_copy_popover.copy_conversation.connect(
            (folder) => this.copy_popover.copy_conversation(folder)
        );
        this.bind_property(
            "compact", this.copy_message_button, "visible",
            SYNC_CREATE | INVERT_BOOLEAN
        );

        this.mark_message_button.notify["active"].connect(() => {
            if (this.mark_message_button.active)
                mark_message_button_toggled();
        });

        this.star_button.visible = this.selection_bar;
        this.star_button.clicked.connect(() => star_clicked());
        this.trash_delete_button.visible = !this.selection_bar;
        this.select_all_button.visible = this.selection_bar;
        this.select_all_button.clicked.connect(() => select_all_clicked());
    }

    public void init(Application.Configuration config) {
        this.copy_message_button.popover = new FolderPopover(false);
        this.move_message_button.popover = new FolderPopover(true);
        this.bind_property(
            "account", this.copy_message_button.popover,
            "account", BindingFlags.SYNC_CREATE
        );
        this.bind_property(
            "account", this.move_message_button.popover,
            "account", BindingFlags.SYNC_CREATE
        );
        this.bind_property(
            "source-folder", this.copy_message_button.popover,
            "source", BindingFlags.SYNC_CREATE
        );
        this.bind_property(
            "source-folder", this.move_message_button.popover,
            "source", BindingFlags.SYNC_CREATE
        );
        this.bind_property(
            "account", this.compact_copy_popover,
            "account", BindingFlags.SYNC_CREATE
        );
        this.bind_property(
            "source-folder", this.compact_copy_popover,
            "source", BindingFlags.SYNC_CREATE
        );
    }

    public override void dispose() {
        this.compact_copy_popover.unparent();
        base.dispose();
    }

    public void set_copy_sensitive(bool is_sensitive) {
        this.copy_message_button.sensitive = is_sensitive;
        this.move_message_button.sensitive = is_sensitive;
    }

    public void set_mark_sensitive(bool is_sensitive) {
        this.mark_message_button.sensitive = is_sensitive;
    }

    public void show_copy_menu() {
        if (this.compact) {
            this.compact_copy_popover.popup();
        } else {
            this.copy_message_button.active = true;
        }
    }

    public void set_menus_inverted() {
        foreach (var button in new Gtk.MenuButton[] {
                this.mark_message_button, this.reply_menu_button
            }) {
            button.direction = UP;
            button.icon_name = "pan-up-symbolic";
        }
    }

    public void show_button_labels() {
        foreach (var button in new Gtk.Button[] {
                this.reply_sender_button, this.reply_all_button,
                this.reply_list_button, this.forward_button
            }) {
            button.child = new Adw.ButtonContent() {
                icon_name = button.icon_name,
                label = button.tooltip_text,
                can_shrink = true
            };
        }
    }

    public void update_trash_button(RemoveMode mode, bool trash_supported) {
        this.remove_mode = mode;
        this.trash_supported = trash_supported;
        update_conversation_buttons();
    }

    public void update_star(bool any_starred, bool all_starred) {
        this.all_starred = all_starred;
        if (all_starred) {
            this.star_button.icon_name = "starred-symbolic";
            this.star_button.tooltip_text = _("Unstar");
        } else {
            this.star_button.icon_name = (
                any_starred ? "semi-starred-symbolic" : "non-starred-symbolic"
            );
            this.star_button.tooltip_text = _("Star");
        }
    }

    public static void configure_remove_button(Gtk.Button button,
                                               RemoveMode mode,
                                               int count,
                                               string? action = null) {
        switch (mode) {
        case ARCHIVE:
            button.icon_name = "mail-archive-symbolic";
            button.tooltip_text = ngettext(
                "Archive conversation",
                "Archive conversations",
                count
                );
            break;
        case MIXED:
            button.icon_name = "user-trash-symbolic";
            button.tooltip_text = ngettext(
                "Archive or move conversation to Trash",
                "Archive or move conversations to Trash",
                count
                );
            break;
        case TRASH:
            button.icon_name = "user-trash-symbolic";
            button.tooltip_text = ngettext(
                "Move conversation to Trash",
                "Move conversations to Trash",
                count
                );
            break;
        case DELETE:
            button.icon_name = "edit-delete-symbolic";
            button.tooltip_text = ngettext(
                "Delete conversation",
                "Delete conversations",
                count
                );
            break;
        }
        if (action == null) {
            action = (
                mode == DELETE
                ? Application.MainWindow.ACTION_DELETE_CONVERSATION
                : Application.MainWindow.ACTION_TRASH_OR_ARCHIVE_CONVERSATION
            );
        }
        button.action_name = Action.Window.prefix(action);
    }

    /** Fired when the user toggles the mark message button. */
    public signal void mark_message_button_toggled();

    public signal void star_clicked();

    public signal void select_all_clicked();

    /** Updates tooltip text depending on number of conversations selected. */
    private void update_conversation_buttons() {
        this.mark_message_button.tooltip_text = ngettext(
            "Mark conversation",
            "Mark conversations",
            this.selected_conversations
            );

        this.copy_message_button.tooltip_text = ngettext(
            "Copy conversation to a folder",
            "Copy conversations to a folder",
            this.selected_conversations
            );

        this.move_message_button.tooltip_text = ngettext(
            "Move conversation to a folder",
            "Move conversations to a folder",
            this.selected_conversations
            );

        this.remove_section.remove_all();
        if (this.remove_mode != ARCHIVE) {
            append_menu_item(
                this.remove_section,
                _("_Archive"),
                Application.MainWindow.ACTION_ARCHIVE_CONVERSATION
            );
        }
        if (this.remove_mode == ARCHIVE || this.remove_mode == MIXED) {
            if (this.trash_supported) {
                append_menu_item(
                    this.remove_section,
                    _("Move to _Trash"),
                    Application.MainWindow.ACTION_TRASH_CONVERSATION
                );
            } else {
                append_menu_item(
                    this.remove_section,
                    _("_Delete"),
                    Application.MainWindow.ACTION_DELETE_CONVERSATION
                );
            }
        }

        configure_remove_button(
            this.trash_delete_button, this.remove_mode, this.selected_conversations
        );
    }

    /** Lists only the actions that have no button in the current layout. */
    private void update_mark_section() {
        var section = this.mark_section;
        section.remove_all();
        append_menu_item(
            section, _("Mark as _Read"),
            Application.MainWindow.ACTION_MARK_AS_READ
        );
        append_menu_item(
            section, _("Mark as _Unread"),
            Application.MainWindow.ACTION_MARK_AS_UNREAD
        );
        if (!this.selection_bar) {
            append_menu_item(
                section, _("_Star"),
                Application.MainWindow.ACTION_MARK_AS_STARRED
            );
            append_menu_item(
                section, _("U_nstar"),
                Application.MainWindow.ACTION_MARK_AS_UNSTARRED
            );
        }
        append_menu_item(
            section, _("Mark as _Junk"),
            Application.MainWindow.ACTION_TOGGLE_JUNK
        );
        append_menu_item(
            section, _("Mark as _Not Junk"),
            Application.MainWindow.ACTION_MARK_NOT_JUNK
        );
        if (this.compact) {
            append_menu_item(
                section, _("_Copy to Folder…"),
                Application.MainWindow.ACTION_SHOW_COPY_MENU
            );
            append_menu_item(
                section, _("_Find in Conversation"),
                Application.MainWindow.ACTION_FIND_IN_CONVERSATION
            );
        }
    }

    private void append_menu_item(GLib.Menu section,
                                  string label,
                                  string action) {
        var item = new GLib.MenuItem(label, Action.Window.prefix(action));
        item.set_attribute_value(
            "hidden-when", new GLib.Variant.string("action-disabled")
        );
        section.append_item(item);
    }
}
