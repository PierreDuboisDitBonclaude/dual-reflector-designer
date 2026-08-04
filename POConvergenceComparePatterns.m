function metric = POConvergenceComparePatterns( ...
        coarse_pattern, fine_pattern, options)
%POCONVERGENCECOMPAREPATTERNS Compare the selected far-field components.
%
%   Co is selected by default; Cross is optional. For every selected
%   component, the dB mask is formed independently from the finer pattern.
%   Absolute gain is retained. Only a constant phase reference at the
%   component peak is removed before the complex-field comparison.

    options = POConvergenceOptions(options);
    require_matching_grid(coarse_pattern, fine_pattern);

    component_metrics = repmat(empty_component_metric(), ...
        numel(options.compare_components), 1);
    maximum_error_db = 0;

    for component_index = 1:numel(options.compare_components)
        component = options.compare_components{component_index};
        complex_field_name = ['E_total_', component];
        dbi_field_name = [complex_field_name, '_dbi'];
        require_pattern_field(coarse_pattern, complex_field_name);
        require_pattern_field(fine_pattern, complex_field_name);
        require_pattern_field(coarse_pattern, dbi_field_name);
        require_pattern_field(fine_pattern, dbi_field_name);

        coarse_field = coarse_pattern.(complex_field_name)(:);
        fine_field = fine_pattern.(complex_field_name)(:);
        coarse_dbi = coarse_pattern.(dbi_field_name)(:);
        fine_dbi = fine_pattern.(dbi_field_name)(:);

        [fine_peak_dbi, peak_index] = max(fine_dbi);
        coarse_peak_dbi = max(coarse_dbi);
        mask = isfinite(fine_dbi) & ...
            fine_dbi >= fine_peak_dbi - options.db_below_peak;
        if ~any(mask)
            error('The %s convergence mask is empty.', component);
        end

        magnitude_delta = abs(fine_dbi(mask) - coarse_dbi(mask));
        magnitude_delta(~isfinite(magnitude_delta)) = inf;
        maximum_magnitude_delta_db = max(magnitude_delta);
        peak_delta_db = abs(fine_peak_dbi - coarse_peak_dbi);

        fine_reference = fine_field(peak_index);
        coarse_reference = coarse_field(peak_index);
        fine_aligned = align_phase(fine_field, fine_reference);
        coarse_aligned = align_phase(coarse_field, coarse_reference);
        denominator = max(abs(fine_aligned(mask)), realmin);
        complex_relative = abs( ...
            fine_aligned(mask) - coarse_aligned(mask)) ./ denominator;
        maximum_complex_relative = max(complex_relative);
        complex_equivalent_db = ...
            20 * log10(1 + maximum_complex_relative);

        component_error_db = max([maximum_magnitude_delta_db, ...
            peak_delta_db, complex_equivalent_db]);
        maximum_error_db = max(maximum_error_db, component_error_db);

        component_metrics(component_index) = struct( ...
            'name', component, ...
            'fine_peak_dbi', fine_peak_dbi, ...
            'coarse_peak_dbi', coarse_peak_dbi, ...
            'peak_delta_db', peak_delta_db, ...
            'maximum_magnitude_delta_db', ...
                maximum_magnitude_delta_db, ...
            'maximum_complex_relative', maximum_complex_relative, ...
            'complex_equivalent_db', complex_equivalent_db, ...
            'maximum_error_db', component_error_db, ...
            'mask_point_count', sum(mask), ...
            'total_point_count', numel(mask), ...
            'pass', component_error_db <= options.delta_db);
    end

    metric = struct();
    metric.maximum_error_db = maximum_error_db;
    metric.delta_db = options.delta_db;
    metric.db_below_peak = options.db_below_peak;
    metric.pass = maximum_error_db <= options.delta_db;
    metric.components = component_metrics;
end

function value = align_phase(value, reference)
    if abs(reference) > 0
        value = value .* exp(-1i * angle(reference));
    end
end

function require_matching_grid(coarse_pattern, fine_pattern)
    required = {'theta_deg', 'phi_deg'};
    for field_index = 1:numel(required)
        field_name = required{field_index};
        require_pattern_field(coarse_pattern, field_name);
        require_pattern_field(fine_pattern, field_name);
        coarse_value = coarse_pattern.(field_name)(:);
        fine_value = fine_pattern.(field_name)(:);
        if numel(coarse_value) ~= numel(fine_value) || ...
                any(abs(coarse_value - fine_value) > 1e-12)
            error('PO convergence patterns must use identical %s grids.', ...
                field_name);
        end
    end
end

function require_pattern_field(pattern, field_name)
    if ~isstruct(pattern) || ~isfield(pattern, field_name)
        error('Pattern field %s is required.', field_name);
    end
end

function value = empty_component_metric()
    value = struct( ...
        'name', '', ...
        'fine_peak_dbi', NaN, ...
        'coarse_peak_dbi', NaN, ...
        'peak_delta_db', inf, ...
        'maximum_magnitude_delta_db', inf, ...
        'maximum_complex_relative', inf, ...
        'complex_equivalent_db', inf, ...
        'maximum_error_db', inf, ...
        'mask_point_count', 0, ...
        'total_point_count', 0, ...
        'pass', false);
end
