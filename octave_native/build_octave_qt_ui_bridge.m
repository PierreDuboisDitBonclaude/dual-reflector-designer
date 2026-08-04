function output_file = build_octave_qt_ui_bridge()
%BUILD_OCTAVE_QT_UI_BRIDGE Build the process-local Qt UI helper.

    if exist('OCTAVE_VERSION', 'builtin') == 0
        error('Run this build function with GNU Octave.');
    end
    if ~ispc
        error('The current helper build is intended for Windows.');
    end
    if ~__have_feature__('QT6')
        error('GNU Octave with Qt 6 is required.');
    end

    octave_home = getenv('OCTAVE_HOME');
    if isempty(octave_home)
        error('OCTAVE_HOME is not defined by this Octave installation.');
    end

    native_dir = fileparts(mfilename('fullpath'));
    source_file = fullfile(native_dir, 'drd_set_combo_animation.cc');
    output_dir = fullfile(native_dir, 'build', ...
        ['octave-', char(OCTAVE_VERSION)]);
    if exist(output_dir, 'dir') == 0
        mkdir(output_dir);
    end
    output_file = fullfile(output_dir, 'drd_set_combo_animation.oct');

    qt_root = fullfile(octave_home, 'qt6');
    include_root = fullfile(qt_root, 'include');
    library_root = fullfile(qt_root, 'lib');
    arguments = { ...
        ['-I' include_root], ...
        ['-I' fullfile(include_root, 'QtWidgets')], ...
        ['-I' fullfile(include_root, 'QtGui')], ...
        ['-I' fullfile(include_root, 'QtCore')], ...
        ['-L' library_root], ...
        '-lQt6Widgets', '-lQt6Gui', '-lQt6Core', ...
        source_file, '-o', output_file};

    original_path = getenv('PATH');
    restore_path = onCleanup(@() setenv('PATH', original_path));
    setenv('PATH', [fullfile(octave_home, 'bin'), pathsep, original_path]);
    mkoctfile(arguments{:});
    clear restore_path
    fprintf('Octave Qt UI helper built:\n  %s\n', output_file);
end
