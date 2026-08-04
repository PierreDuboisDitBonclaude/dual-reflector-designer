function applied = DRDConfigureOctaveQt()
%DRDCONFIGUREOCTAVEQT Disable the slow Qt combo-box roll animation.

% The setting is local to the current Octave process. MATLAB and Windows
% user-interface settings are not changed.

    persistent configured_version

    applied = false;
    if exist('OCTAVE_VERSION', 'builtin') == 0 || ~ispc
        return;
    end

    octave_version = char(OCTAVE_VERSION);
    if ~isempty(configured_version) && ...
            strcmp(configured_version, octave_version)
        applied = true;
        return;
    end

    try
        if ~feval('__have_feature__', 'QT6')
            return;
        end
    catch
        return;
    end

    root_dir = fileparts(mfilename('fullpath'));
    helper_dir = fullfile(root_dir, 'octave_native', 'build', ...
        ['octave-', octave_version]);
    helper_file = fullfile(helper_dir, 'drd_set_combo_animation.oct');
    if exist(helper_file, 'file') == 0
        return;
    end

    try
        addpath(helper_dir, '-begin');
        animation_enabled = drd_set_combo_animation(false);
        applied = ~logical(animation_enabled);
        if applied
            configured_version = octave_version;
        end
    catch err
        warning('DRD:OctaveQtComboAnimation', ...
            'Qt combo-box animation could not be disabled: %s', ...
            err.message);
    end
end
