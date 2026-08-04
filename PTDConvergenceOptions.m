function options = PTDConvergenceOptions(user_options)
%PTDCONVERGENCEOPTIONS Validate settings for the three-edge PTD search.

    if nargin < 1 || isempty(user_options)
        user_options = struct();
    end
    if ~isstruct(user_options)
        error('PTD convergence options must be a struct.');
    end

    options = struct();
    options.db_below_peak = option_value( ...
        user_options, 'db_below_peak', 85);
    options.delta_db = option_value(user_options, 'delta_db', 0.5);
    options.compare_components = option_value( ...
        user_options, 'compare_components', {'co'});
    options.initial_counts = option_value( ...
        user_options, 'initial_counts', [64, 64, 16]);
    options.initial_count_policy = lower(strtrim(char(option_value( ...
        user_options, 'initial_count_policy', 'configured'))));
    options.full_grid_fast_start = logical(option_value( ...
        user_options, 'full_grid_fast_start', false));
    options.use_reduced_probe = logical(option_value( ...
        user_options, 'use_reduced_probe', true));
    options.probe_theta_count = option_value( ...
        user_options, 'probe_theta_count', 257);
    options.search_factor = option_value( ...
        user_options, 'search_factor', sqrt(2));
    options.max_search_factor = option_value( ...
        user_options, 'max_search_factor', 2.0);
    options.verification_factor = option_value( ...
        user_options, 'verification_factor', 1.15);
    options.anchor_factor = option_value( ...
        user_options, 'anchor_factor', 2.0);
    options.required_joint_passes = option_value( ...
        user_options, 'required_joint_passes', 2);
    options.max_levels = option_value(user_options, 'max_levels', 12);
    options.max_full_levels = option_value( ...
        user_options, 'max_full_levels', 8);
    options.max_coordinate_sweeps = option_value( ...
        user_options, 'max_coordinate_sweeps', 5);
    options.backtrack_scale_factor = option_value( ...
        user_options, 'backtrack_scale_factor', 1.15);
    options.required_scaled_passes = option_value( ...
        user_options, 'required_scaled_passes', 2);
    options.state_cache_limit = option_value( ...
        user_options, 'state_cache_limit', 3);
    options.progress_callback = option_value( ...
        user_options, 'progress_callback', []);
    options.report_directory = char(option_value( ...
        user_options, 'report_directory', ''));

    require_positive_scalar('db_below_peak', options.db_below_peak);
    require_positive_scalar('delta_db', options.delta_db);
    require_positive_integer('probe_theta_count', ...
        options.probe_theta_count);
    require_positive_scalar('search_factor', options.search_factor);
    require_positive_scalar('max_search_factor', ...
        options.max_search_factor);
    require_positive_scalar('verification_factor', ...
        options.verification_factor);
    require_positive_scalar('anchor_factor', options.anchor_factor);
    require_positive_integer('required_joint_passes', ...
        options.required_joint_passes);
    require_positive_integer('max_levels', options.max_levels);
    require_positive_integer('max_full_levels', ...
        options.max_full_levels);
    require_positive_integer('max_coordinate_sweeps', ...
        options.max_coordinate_sweeps);
    require_positive_scalar('backtrack_scale_factor', ...
        options.backtrack_scale_factor);
    require_positive_integer('required_scaled_passes', ...
        options.required_scaled_passes);
    require_positive_integer('state_cache_limit', ...
        options.state_cache_limit);
    if options.search_factor <= 1
        error('search_factor must be greater than one.');
    end
    if options.max_search_factor < options.search_factor
        error('max_search_factor must be at least search_factor.');
    end
    if options.verification_factor <= 1
        error('verification_factor must be greater than one.');
    end
    if options.anchor_factor <= 1
        error('anchor_factor must be greater than one.');
    end
    if options.backtrack_scale_factor <= 1
        error('backtrack_scale_factor must be greater than one.');
    end
    if ~isnumeric(options.initial_counts) || ...
            numel(options.initial_counts) ~= 3 || ...
            any(~isfinite(options.initial_counts(:))) || ...
            any(options.initial_counts(:) < 1) || ...
            any(options.initial_counts(:) ~= ...
                round(options.initial_counts(:)))
        error(['initial_counts must contain three positive integers: ', ...
            '[Sub edge, Main outer edge, Main inner edge].']);
    end
    options.initial_counts = round(reshape( ...
        options.initial_counts, 1, 3));
    if ~any(strcmp(options.initial_count_policy, ...
            {'configured', 'po_nphi'}))
        error(['initial_count_policy must be configured or ', ...
            'po_nphi.']);
    end
    require_logical_scalar('full_grid_fast_start', ...
        options.full_grid_fast_start);
    require_logical_scalar('use_reduced_probe', ...
        options.use_reduced_probe);
    if ischar(options.compare_components)
        options.compare_components = {options.compare_components};
    end
    if ~iscell(options.compare_components) || ...
            isempty(options.compare_components)
        error('compare_components must be a nonempty cell array.');
    end
    for index = 1:numel(options.compare_components)
        component = lower(strtrim(char( ...
            options.compare_components{index})));
        if ~any(strcmp(component, {'co', 'cross'}))
            error('Only co and cross convergence are supported.');
        end
        options.compare_components{index} = component;
    end
    if ~isempty(options.progress_callback) && ...
            ~isa(options.progress_callback, 'function_handle')
        error('progress_callback must be empty or a function handle.');
    end
end

function require_logical_scalar(name, value)
    if ~islogical(value) || ~isscalar(value)
        error('%s must be a logical scalar.', name);
    end
end

function value = option_value(options, field_name, default_value)
    if isfield(options, field_name)
        value = options.(field_name);
    else
        value = default_value;
    end
end

function require_positive_scalar(name, value)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value <= 0
        error('%s must be a positive finite scalar.', name);
    end
end

function require_positive_integer(name, value)
    require_positive_scalar(name, value);
    if value ~= round(value)
        error('%s must be a positive integer.', name);
    end
end
