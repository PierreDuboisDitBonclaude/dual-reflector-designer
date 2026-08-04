function metric = POConvergenceInteractionMetric( ...
        pattern_00, pattern_10, pattern_01, pattern_11, options)
%POCONVERGENCEINTERACTIONMETRIC Measure Sub/Main discretization coupling.
%
%   pattern_00: Sub coarse, Main coarse
%   pattern_10: Sub fine,   Main coarse
%   pattern_01: Sub coarse, Main fine
%   pattern_11: Sub fine,   Main fine

    options = POConvergenceOptions(options);
    component_metrics = repmat(struct( ...
        'name', '', 'maximum_complex_relative', inf, ...
        'complex_equivalent_db', inf, 'mask_point_count', 0, ...
        'pass', false), numel(options.compare_components), 1);
    maximum_error_db = 0;

    for component_index = 1:numel(options.compare_components)
        component = options.compare_components{component_index};
        field_name = ['E_total_', component];
        dbi_field_name = [field_name, '_dbi'];
        fields = {pattern_00, pattern_10, pattern_01, pattern_11};
        for pattern_index = 1:numel(fields)
            require_field(fields{pattern_index}, field_name);
            require_field(fields{pattern_index}, dbi_field_name);
        end

        field_00 = pattern_00.(field_name)(:);
        field_10 = pattern_10.(field_name)(:);
        field_01 = pattern_01.(field_name)(:);
        field_11 = pattern_11.(field_name)(:);
        fine_dbi = pattern_11.(dbi_field_name)(:);
        fine_peak_dbi = max(fine_dbi);
        mask = isfinite(fine_dbi) & ...
            fine_dbi >= fine_peak_dbi - options.db_below_peak;

        interaction = field_11 - field_10 - field_01 + field_00;
        denominator = max(abs(field_11(mask)), realmin);
        relative = abs(interaction(mask)) ./ denominator;
        maximum_relative = max(relative);
        equivalent_db = 20 * log10(1 + maximum_relative);
        maximum_error_db = max(maximum_error_db, equivalent_db);

        component_metrics(component_index) = struct( ...
            'name', component, ...
            'maximum_complex_relative', maximum_relative, ...
            'complex_equivalent_db', equivalent_db, ...
            'mask_point_count', sum(mask), ...
            'pass', equivalent_db <= options.delta_db);
    end

    metric = struct();
    metric.maximum_error_db = maximum_error_db;
    metric.pass = maximum_error_db <= options.delta_db;
    metric.components = component_metrics;
end

function require_field(pattern, field_name)
    if ~isstruct(pattern) || ~isfield(pattern, field_name)
        error('Pattern field %s is required for the interaction metric.', ...
            field_name);
    end
end
