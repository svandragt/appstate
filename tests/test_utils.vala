using GLib;

static void test_timestamp_format () {
    string ts = make_timestamp ();
    assert (ts.length == 15);
    assert (ts.get_char (8) == '-');

    for (int i = 0; i < ts.length; i++) {
        if (i == 8) {
            continue;
        }
        unichar c = ts.get_char (i);
        assert (c >= '0' && c <= '9');
    }
}

int main (string[] args) {
    Test.init (ref args);
    Test.add_func ("/utils/timestamp_format", test_timestamp_format);
    return Test.run ();
}
