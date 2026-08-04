function profile = DRDLoadHardwareProfile(input_options)
%DRDLOADHARDWAREPROFILE Load and validate the user's benchmark result.
%
%   A missing, malformed or no-longer-usable profile is never fatal. The
%   caller receives a safe status and POExecutionOptions remains able to
%   fall back to the serial CPU reference implementation.

    if nargin < 1 || isempty(input_options)
        input_options = struct();
    end
    if isfield(input_options, 'path')
        profile_path = char(input_options.path);
    else
        profile_path = DRDUserDataPath( ...
            'hardware_profile.json', false);
    end

    profile = struct( ...
        'available', false, ...
        'valid', false, ...
        'path', profile_path, ...
        'label', '', ...
        'generated_at', '', ...
        'options', struct(), ...
        'resolved_options', struct(), ...
        'reason', 'No saved hardware optimization profile exists.');
    if exist(profile_path, 'file') == 0
        return;
    end

    try
        file_id = fopen(profile_path, 'rt');
        if file_id < 0
            error('The profile file could not be opened.');
        end
        cleanup = onCleanup(@() fclose(file_id)); %#ok<NASGU>
        raw_text = fread(file_id, Inf, '*char').';
        value = jsondecode(raw_text);
        profile.available = true;

        if ~isstruct(value) || ~isfield(value, 'schema_version') || ...
                double(value.schema_version) ~= 1
            error('The profile schema is unsupported.');
        end
        if ~isfield(value, 'recommendation') || ...
                ~isstruct(value.recommendation) || ...
                ~isfield(value.recommendation, 'options')
            error('The profile contains no benchmark recommendation.');
        end
        if isfield(value.recommendation, 'label')
            profile.label = char(value.recommendation.label);
        end
        if isfield(value, 'generated_at')
            profile.generated_at = char(value.generated_at);
        end
        profile.options = value.recommendation.options;
        profile.options.allow_fallback = true;
        profile.resolved_options = POExecutionOptions(profile.options);
        if profile.resolved_options.fallback_applied
            profile.reason = ['Saved profile was adapted to this ', ...
                'session: ', profile.resolved_options.fallback_reason];
        else
            profile.reason = 'Saved benchmark recommendation is usable.';
        end
        profile.valid = true;
    catch err
        profile.valid = false;
        profile.reason = ['Saved profile is ignored: ', err.message];
    end
end
