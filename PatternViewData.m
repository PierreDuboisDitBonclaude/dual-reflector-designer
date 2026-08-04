function view = PatternViewData(pattern, visible_mask, normalized)
%PATTERNVIEWDATA Prepare the eight PO curves for a common plot reference.
%
%   Normalized curves share the largest field amplitude among the currently
%   visible curves. Hidden curves never change that reference. If every
%   curve is hidden, all curves provide a stable fallback reference while
%   the returned visible mask remains empty.

    curve_keys = {'total_co', 'total_cross', 'main_co', 'main_cross', ...
        'sub_co', 'sub_cross', 'feed_co', 'feed_cross'};
    curve_names = {'Total Co', 'Total Cross', 'Main Co', 'Main Cross', ...
        'Sub Co', 'Sub Cross', 'Direct Feed Co', 'Direct Feed Cross'};
    complex_fields = {'E_total_co', 'E_total_cross', 'E_main_co', ...
        'E_main_cross', 'E_sub_co', 'E_sub_cross', 'E_feed_co', ...
        'E_feed_cross'};
    absolute_fields = {'E_total_co_dbi', 'E_total_cross_dbi', ...
        'E_main_co_dbi', 'E_main_cross_dbi', 'E_sub_co_dbi', ...
        'E_sub_cross_dbi', 'E_feed_co_dbi', 'E_feed_cross_dbi'};

    curve_count = numel(curve_keys);
    if nargin < 2 || isempty(visible_mask)
        visible_mask = true(1, curve_count);
    end
    if nargin < 3 || isempty(normalized)
        normalized = true;
    end
    visible_mask = logical(visible_mask(:).');
    if numel(visible_mask) ~= curve_count
        error('visible_mask must contain exactly eight logical values.');
    end
    if ~isfield(pattern, 'theta_deg')
        error('PatternViewData requires pattern.theta_deg.');
    end

    theta_deg = pattern.theta_deg(:);
    sample_count = numel(theta_deg);
    amplitudes = zeros(sample_count, curve_count);
    absolute_dbi = zeros(sample_count, curve_count);
    for curve_index = 1:curve_count
        complex_field = complex_fields{curve_index};
        absolute_field = absolute_fields{curve_index};
        if ~isfield(pattern, complex_field) || ~isfield(pattern, absolute_field)
            error('Pattern is missing %s or %s.', complex_field, absolute_field);
        end
        amplitudes(:, curve_index) = abs(pattern.(complex_field)(:));
        absolute_dbi(:, curve_index) = pattern.(absolute_field)(:);
    end

    reference_mask = visible_mask;
    if ~any(reference_mask)
        reference_mask(:) = true;
    end
    reference_values = amplitudes(:, reference_mask);
    reference_values = reference_values(isfinite(reference_values));
    if isempty(reference_values)
        reference_amplitude = 1;
    else
        reference_amplitude = max(reference_values);
        if reference_amplitude <= 0
            reference_amplitude = 1;
        end
    end

    if normalized
        magnitude_db = 20 * log10(max(amplitudes, realmin) ./ ...
            reference_amplitude);
        magnitude_unit = 'dB';
        magnitude_label = 'Relative magnitude [dB]';
    else
        magnitude_db = absolute_dbi;
        magnitude_unit = 'dBi';
        magnitude_label = 'Magnitude [dBi]';
    end

    view = struct();
    view.theta_deg = theta_deg;
    view.curve_keys = curve_keys;
    view.curve_names = curve_names;
    view.complex_fields = complex_fields;
    view.absolute_fields = absolute_fields;
    view.visible_mask = visible_mask;
    view.normalized = logical(normalized);
    view.reference_amplitude = reference_amplitude;
    view.magnitude_db = magnitude_db;
    view.magnitude_unit = magnitude_unit;
    view.magnitude_label = magnitude_label;
end
