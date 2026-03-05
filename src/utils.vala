using GLib;

string make_timestamp () {
    return (new DateTime.now_local ()).format ("%Y%m%d-%H%M%S");
}

string build_desktop_backup_path (string timestamp) {
    return Path.build_filename (
        get_desktop_dir (),
        "appstate-" + timestamp + ".zip"
    );
}

string get_desktop_dir () {
    string? special = Environment.get_user_special_dir (UserDirectory.DESKTOP);
    if (special != null && special != "") {
        return special;
    }
    return Path.build_filename (Environment.get_home_dir (), "Desktop");
}
