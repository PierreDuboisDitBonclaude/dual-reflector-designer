function phase_series = PatternRelativePhase(series, visible_mask)
%PATTERNRELATIVEPHASE Add wrapped relative phase to pattern plot series.
%
%   The reference is selected independently for every source and phi cut.
%   The first available Co component is evaluated at the sample closest to
%   theta = 0 deg. If that sample is numerically weak, the strongest sample
%   of the same Co component is used instead.

    if nargin < 2 || isempty(visible_mask)
        visible_mask = true(1, 8);
    end
    visible_mask = logical(visible_mask(:).');
    if numel(visible_mask) ~= 8
        error('visible_mask must contain eight logical values.');
    end

    phase_series = series;
    if isempty(phase_series)
        return;
    end

    phase_available = true(numel(phase_series), 1);
    if isfield(phase_series, 'phase_available')
        phase_available = logical([phase_series.phase_available].');
    end
    phase_series = phase_series(phase_available);
    if isempty(phase_series)
        return;
    end

    for series_index = 1:numel(phase_series)
        phase_series(series_index).phase_deg = ...
            NaN(size(phase_series(series_index).field_value));
        phase_series(series_index).phase_reference_curve_index = NaN;
        phase_series(series_index).phase_reference_theta_deg = NaN;
    end

    processed = false(numel(phase_series), 1);
    for first_index = 1:numel(phase_series)
        if processed(first_index)
            continue;
        end

        group_mask = false(numel(phase_series), 1);
        for candidate_index = 1:numel(phase_series)
            group_mask(candidate_index) = same_source_cut( ...
                phase_series(first_index), phase_series(candidate_index));
        end
        group_indices = find(group_mask);
        processed(group_indices) = true;

        reference_index = reference_series_index( ...
            phase_series, group_indices);
        [reference_value, reference_theta] = phase_reference_sample( ...
            phase_series(reference_index));
        reference_rotation = conj(reference_value) ./ abs(reference_value);

        for group_index = group_indices(:).'
            field_value = phase_series(group_index).field_value(:);
            field_maximum = max(abs(field_value(isfinite(field_value))));
            if isempty(field_maximum) || ~isfinite(field_maximum)
                field_maximum = 0;
            end
            phase_deg = angle(field_value .* reference_rotation) .* ...
                (180 / pi);
            phase_deg(abs(field_value) <= ...
                max(realmin, 1e-14 * field_maximum)) = NaN;
            phase_series(group_index).phase_deg = phase_deg;
            phase_series(group_index).phase_reference_curve_index = ...
                phase_series(reference_index).curve_index;
            phase_series(group_index).phase_reference_theta_deg = ...
                reference_theta;
        end
    end

    keep = false(numel(phase_series), 1);
    for series_index = 1:numel(phase_series)
        curve_index = phase_series(series_index).curve_index;
        keep(series_index) = curve_index >= 1 && curve_index <= 8 && ...
            visible_mask(curve_index);
    end
    phase_series = phase_series(keep);
end

function value = same_source_cut(first, second)
    value = strcmp(first.source_kind, second.source_kind) && ...
        first.source_index == second.source_index && ...
        first.cut_index == second.cut_index && ...
        abs(first.phi_deg - second.phi_deg) <= 1e-9;
end

function reference_index = reference_series_index(series, group_indices)
    for preferred_curve = [1 3 5 7]
        for group_index = group_indices(:).'
            if series(group_index).curve_index == preferred_curve
                reference_index = group_index;
                return;
            end
        end
    end
    error('A relative phase reference requires at least one Co component.');
end

function [reference_value, reference_theta] = phase_reference_sample(item)
    theta = item.theta_deg(:);
    field_value = item.field_value(:);
    finite_mask = isfinite(theta) & isfinite(field_value);
    theta = theta(finite_mask);
    field_value = field_value(finite_mask);
    if isempty(field_value)
        error('The phase reference curve contains no finite samples.');
    end

    [~, reference_sample] = min(abs(theta));
    field_maximum = max(abs(field_value));
    if abs(field_value(reference_sample)) <= ...
            max(realmin, 1e-12 * field_maximum)
        [~, reference_sample] = max(abs(field_value));
    end
    reference_value = field_value(reference_sample);
    reference_theta = theta(reference_sample);
end
