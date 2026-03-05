using Gtk;
using Adw;
using GLib;

errordomain AppError {
    COMMAND_FAILED
}

class AppstateBackupApp : Adw.Application {
    private Gtk.Label status_label;
    private Gtk.Button backup_button;
    private Gtk.Button open_desktop_button;
    private Gtk.CheckButton? flatpak_check;
    private Gtk.CheckButton? snap_check;
    private bool running = false;
    private string last_backup_path = "";
    private string log_path = "";

    public AppstateBackupApp () {
        Object (
            application_id: "com.example.AppstateBackup",
            flags: ApplicationFlags.FLAGS_NONE
        );
    }

    protected override void activate () {
        if (this.active_window != null) {
            this.active_window.present ();
            return;
        }

        var window = new Adw.ApplicationWindow (this) {
            title = "Appstate Backup",
            default_width = 560,
            default_height = 420
        };

        var header = new Adw.HeaderBar ();

        var stack = new Adw.ViewStack () {
            hexpand = true,
            vexpand = true
        };
        var switcher = new Adw.ViewSwitcher () {
            stack = stack
        };
        header.set_title_widget (switcher);

        var root = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        root.append (stack);

        var status_sep = new Gtk.Separator (Gtk.Orientation.HORIZONTAL);
        root.append (status_sep);

        status_label = new Gtk.Label ("Ready") {
            xalign = 0.0f,
            margin_start = 12,
            margin_end = 12,
            margin_top = 8,
            margin_bottom = 8
        };
        root.append (status_label);

        stack.add_titled (build_backup_page (), "backup", "Backup");
        stack.add_titled (build_restore_page (), "restore", "Restore");

        var toolbar = new Adw.ToolbarView ();
        toolbar.add_top_bar (header);
        toolbar.content = root;

        window.set_content (toolbar);
        window.present ();
    }

    private Gtk.Widget build_backup_page () {
        var page = new Gtk.Box (Gtk.Orientation.VERTICAL, 16) {
            margin_top = 24,
            margin_bottom = 24,
            margin_start = 24,
            margin_end = 24
        };

        var intro = new Gtk.Label ("Select platforms to back up:") {
            xalign = 0.0f
        };
        page.append (intro);

        bool has_flatpak = program_exists ("flatpak");
        bool has_snap = program_exists ("snap");

        if (!has_flatpak && !has_snap) {
            var none_label = new Gtk.Label ("No app platforms detected") {
                xalign = 0.0f
            };
            page.append (none_label);
        } else {
            if (has_flatpak) {
                flatpak_check = new Gtk.CheckButton.with_label ("Flatpak") {
                    active = true
                };
                flatpak_check.toggled.connect (() => update_backup_button_state ());
                page.append (flatpak_check);
            }

            if (has_snap) {
                snap_check = new Gtk.CheckButton.with_label ("Snap") {
                    active = true
                };
                snap_check.toggled.connect (() => update_backup_button_state ());
                page.append (snap_check);
            }
        }

        backup_button = new Gtk.Button.with_label ("Backup") {
            halign = Gtk.Align.START,
            margin_top = 8
        };
        backup_button.clicked.connect (on_backup_clicked);
        page.append (backup_button);

        open_desktop_button = new Gtk.Button.with_label ("Open Desktop") {
            halign = Gtk.Align.START,
            margin_top = 4,
            visible = false
        };
        open_desktop_button.clicked.connect (on_open_desktop_clicked);
        page.append (open_desktop_button);

        update_backup_button_state ();

        return page;
    }

    private Gtk.Widget build_restore_page () {
        var page = new Gtk.Box (Gtk.Orientation.VERTICAL, 12) {
            margin_top = 24,
            margin_bottom = 24,
            margin_start = 24,
            margin_end = 24
        };

        var label = new Gtk.Label ("Restore functionality will be added in a future release.") {
            wrap = true,
            xalign = 0.0f
        };
        page.append (label);

        return page;
    }

    private bool program_exists (string name) {
        if (Environment.find_program_in_path (name) != null) {
            return true;
        }

        string path = "/usr/bin/" + name;
        return FileUtils.test (path, FileTest.EXISTS);
    }

    private void update_backup_button_state () {
        if (running) {
            backup_button.sensitive = false;
            return;
        }

        bool any_selected = false;
        if (flatpak_check != null && flatpak_check.active) {
            any_selected = true;
        }
        if (snap_check != null && snap_check.active) {
            any_selected = true;
        }

        backup_button.sensitive = any_selected;
    }

    private void set_controls_sensitive (bool sensitive) {
        if (flatpak_check != null) {
            flatpak_check.sensitive = sensitive;
        }
        if (snap_check != null) {
            snap_check.sensitive = sensitive;
        }
        if (open_desktop_button != null) {
            open_desktop_button.sensitive = sensitive;
        }

        if (sensitive) {
            update_backup_button_state ();
        } else {
            backup_button.sensitive = false;
        }
    }

    private void on_backup_clicked () {
        if (running) {
            return;
        }

        running = true;
        last_backup_path = "";
        if (log_path == "") {
            log_path = build_log_path ();
        }
        set_controls_sensitive (false);
        set_open_desktop_visible (false);

        new Thread<void> ("backup-worker", () => {
            run_backup ();
            return;
        });
    }

    private void run_backup () {
        string temp_dir = "";
        string temp_zip = "";
        string[] files = {};

        try {
            temp_dir = DirUtils.make_tmp ("appstate-XXXXXX");
            log_message ("Created temp dir: " + temp_dir);

            if (flatpak_check != null && flatpak_check.active) {
                post_status ("Collecting Flatpak packages...");
                string output = run_command ("flatpak list --app --columns=application,origin");

                post_status ("Writing package lists...");
                string path = Path.build_filename (temp_dir, "flatpaks.txt");
                FileUtils.set_contents (path, output);
                files += path;
                log_message ("Wrote flatpaks list: " + path);
            }

            if (snap_check != null && snap_check.active) {
                post_status ("Collecting Snap packages...");
                string output = run_command (
                    "snap list --unicode=never | " +
                    "awk '($5 !~ /canonical|kde|mozilla|\\*\\*$/) {print $1;}' | " +
                    "tail -n +2"
                );

                post_status ("Writing package lists...");
                string path = Path.build_filename (temp_dir, "snaps.txt");
                FileUtils.set_contents (path, output);
                files += path;
                log_message ("Wrote snaps list: " + path);
            }

            if (files.length == 0) {
                throw new AppError.COMMAND_FAILED ("No platforms selected");
            }

            post_status ("Creating backup archive...");
            string timestamp = make_timestamp ();
            temp_zip = Path.build_filename (temp_dir, "appstate-" + timestamp + ".zip");
            log_message ("Preparing zip: " + temp_zip);

            string zip_cmd = "zip -j -q " + Shell.quote (temp_zip);
            foreach (var file_path in files) {
                zip_cmd += " " + Shell.quote (file_path);
            }
            log_message ("Zip command: " + zip_cmd);
            run_command (zip_cmd);
            log_message ("Zip created: " + temp_zip);

            string desktop_dir = get_desktop_dir ();
            if (!FileUtils.test (desktop_dir, FileTest.IS_DIR)) {
                throw new AppError.COMMAND_FAILED ("Desktop folder not found: " + desktop_dir);
            }

            string desktop_zip = build_desktop_backup_path (timestamp);
            log_message ("Moving zip to: " + desktop_zip);
            var src = File.new_for_path (temp_zip);
            var dest = File.new_for_path (desktop_zip);
            src.move (dest, FileCopyFlags.NONE, null, null);

            if (!FileUtils.test (desktop_zip, FileTest.EXISTS)) {
                throw new AppError.COMMAND_FAILED ("Backup file not found after write: " + desktop_zip);
            }

            last_backup_path = desktop_zip;
            log_message ("Backup verified: " + desktop_zip);
            post_status ("Backup saved: " + desktop_zip);
            set_open_desktop_visible (true);
        } catch (Error e) {
            log_message ("Error: " + e.message);
            post_status ("Error: " + e.message);
        } finally {
            cleanup_temp (temp_dir, temp_zip, files);

            Idle.add (() => {
                running = false;
                set_controls_sensitive (true);
                return false;
            });
        }
    }

    private void cleanup_temp (string temp_dir, string temp_zip, string[] files) {
        foreach (var file_path in files) {
            FileUtils.remove (file_path);
        }

        if (temp_zip != "" && FileUtils.test (temp_zip, FileTest.EXISTS)) {
            FileUtils.remove (temp_zip);
        }

        if (temp_dir != "") {
            DirUtils.remove (temp_dir);
        }
    }

    private void on_open_desktop_clicked () {
        try {
            string desktop = get_desktop_dir ();
            if (!FileUtils.test (desktop, FileTest.IS_DIR)) {
                throw new AppError.COMMAND_FAILED ("Desktop folder not found: " + desktop);
            }

            string[] argv = { "xdg-open", desktop };
            Pid pid;
            Process.spawn_async (null, argv, null, SpawnFlags.SEARCH_PATH, null, out pid);
        } catch (Error e) {
            post_status ("Error: " + e.message);
        }
    }

    private string run_command (string cmd) throws AppError {
        try {
            var argv = new string[] { "/bin/sh", "-c", cmd };
            var proc = new Subprocess.newv (
                argv,
                SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_PIPE
            );

            string stdout;
            string stderr;
            proc.communicate_utf8 (null, null, out stdout, out stderr);

            if (!proc.get_successful ()) {
                string msg = stderr.strip ();
            if (msg.length == 0) {
                msg = "Command failed";
            }
            log_message ("Command failed: " + msg);
            throw new AppError.COMMAND_FAILED (msg);
        }

        return stdout;
        } catch (Error e) {
            throw new AppError.COMMAND_FAILED (e.message);
        }
    }

    private void post_status (string message) {
        Idle.add (() => {
            status_label.label = message;
            return false;
        });
    }

    private void set_open_desktop_visible (bool visible) {
        Idle.add (() => {
            open_desktop_button.visible = visible;
            return false;
        });
    }

    private string build_log_path () {
        string cache_dir = Path.build_filename (Environment.get_home_dir (), ".cache");
        if (!FileUtils.test (cache_dir, FileTest.IS_DIR)) {
            DirUtils.create (cache_dir, 0700);
        }
        return Path.build_filename (cache_dir, "appstate-backup.log");
    }

    private void log_message (string message) {
        try {
            if (log_path == "") {
                log_path = build_log_path ();
            }

            string line = (new DateTime.now_local ()).format ("%Y-%m-%d %H:%M:%S") + " " + message + "\n";
            var file = File.new_for_path (log_path);
            var stream = file.append_to (FileCreateFlags.NONE);
            stream.write (line.data);
            stream.close ();
        } catch (Error e) {
            // Logging failure should not block the main flow.
        }
    }
}

int main (string[] args) {
    var app = new AppstateBackupApp ();
    return app.run (args);
}
