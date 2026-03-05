project(
  'appstate-backup',
  ['vala', 'c'],
  version: '0.1.0',
  meson_version: '>=0.60'
)

gtk_dep = dependency('gtk4', version: '>=4.10')
adw_dep = dependency('libadwaita-1', version: '>=1.4')
glib_dep = dependency('glib-2.0')

executable(
  'appstate-backup',
  ['src/main.vala', 'src/utils.vala'],
  dependencies: [gtk_dep, adw_dep],
  install: true
)

install_data(
  'data/appstate-backup.desktop',
  install_dir: join_paths(get_option('datadir'), 'applications')
)

install_data(
  'data/appstate-backup.svg',
  install_dir: join_paths(get_option('datadir'), 'icons', 'hicolor', 'scalable', 'apps')
)

test_exe = executable(
  'appstate-backup-tests',
  ['tests/test_utils.vala', 'src/utils.vala'],
  dependencies: [glib_dep]
)

test('utils', test_exe)
