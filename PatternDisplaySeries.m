function series = PatternDisplaySeries(current_pattern, comparison_records, ...
        active_record_indices, selected_phi_deg, visible_mask, ...
        polarization_basis, phys, normalized)
%PATTERNDISPLAYSERIES Build independent plot series for PO comparisons.
%
%   selected_phi_deg is either one physical phi value in degrees or NaN
%   for all available cuts. Each source keeps its original theta grid.

    if nargin < 2 || isempty(comparison_records)
        comparison_records = struct([]);
    end
    if nargin < 3 || isempty(active_record_indices)
        active_record_indices = [];
    end
    if nargin < 4 || isempty(selected_phi_deg)
        selected_phi_deg = NaN;
    end
    if nargin < 5 || isempty(visible_mask)
        visible_mask = true(1, 8);
    end
    if nargin < 6 || isempty(polarization_basis)
        polarization_basis = 'ludwig3_linear_x';
    end
    if nargin < 7 || isempty(phys)
        if isstruct(current_pattern) && isfield(current_pattern, 'phys')
            phys = current_pattern.phys;
        else
            error('phys is required to display imported absolute fields.');
        end
    end
    if nargin < 8
        normalized = false;
    end

    visible_mask = logical(visible_mask(:).');
    if numel(visible_mask) ~= 8
        error('visible_mask must contain eight logical values.');
    end

    series = empty_series();
    if isstruct(current_pattern) && ~isempty(current_pattern)
        current_pattern = ApplyPolarizationBasis( ...
            current_pattern, polarization_basis, phys);
        current_phis = pattern_phi_values(current_pattern);
        selected_indices = selected_phi_indices( ...
            current_phis, selected_phi_deg, 1e-7);
        for phi_index = selected_indices(:).'
            cut = extract_current_cut(current_pattern, ...
                current_phis(phi_index), phi_index);
            series = append_current_series(series, cut, visible_mask);
        end
    end

    active_record_indices = unique(round(active_record_indices(:).'), ...
        'stable');
    for active_index = 1:numel(active_record_indices)
        record_index = active_record_indices(active_index);
        if record_index < 1 || record_index > numel(comparison_records)
            continue;
        end
        record = comparison_records(record_index);
        if is_comparison_record(record) && ...
                strcmp(record.source_kind, 'calculated_po')
            saved_phys = phys;
            if isfield(record.payload, 'phys')
                saved_phys = record.payload.phys;
            end
            saved_pattern = ApplyPolarizationBasis( ...
                record.payload, polarization_basis, saved_phys);
            saved_phis = pattern_phi_values(saved_pattern);
            selected_indices = selected_phi_indices( ...
                saved_phis, selected_phi_deg, 1e-7);
            for phi_index = selected_indices(:).'
                cut = extract_current_cut(saved_pattern, ...
                    saved_phis(phi_index), phi_index);
                series = append_current_series(series, cut, ...
                    visible_mask, record.name, 'calculated_po', ...
                    record_index, phi_index);
            end
            continue;
        end

        if is_comparison_record(record) && ...
                isfield(record.payload, 'kind') && ...
                strcmp(record.payload.kind, 'generic_series')
            series = append_generic_record_series( ...
                series, record, record_index, selected_phi_deg, ...
                visible_mask);
            continue;
        end

        if is_comparison_record(record)
            dataset = record.payload;
            dataset.name = record.name;
            dataset.role = record.role;
        else
            % Backward-compatible path for direct parser datasets.
            dataset = record;
        end
        if ~isfield(dataset, 'cuts') || isempty(dataset.cuts)
            continue;
        end
        tolerance = dataset_tolerance(dataset);
        phi_values = [dataset.cuts.cut_phi_deg].';
        selected_indices = selected_phi_indices( ...
            phi_values, selected_phi_deg, tolerance);
        for phi_index = selected_indices(:).'
            projected = SphericalCutProject(dataset.cuts(phi_index), ...
                polarization_basis, phys);
            series = append_imported_series(series, projected, dataset, ...
                record_index, phi_index, visible_mask);
        end
    end

    if isempty(series)
        return;
    end

    if normalized
        quantity_kinds = unique({series.quantity_kind}, 'stable');
        for quantity_index = 1:numel(quantity_kinds)
            quantity_kind = quantity_kinds{quantity_index};
            quantity_mask = strcmp({series.quantity_kind}, quantity_kind);
            data_mask = quantity_mask & ...
                strcmp({series.normalization_role}, 'data');
            reference_indices = find(data_mask);
            if isempty(reference_indices)
                reference_indices = find(quantity_mask);
            end
            reference_db = -Inf;
            for series_index = reference_indices
                finite_values = series(series_index).absolute_dbi;
                finite_values = finite_values(isfinite(finite_values));
                if ~isempty(finite_values)
                    reference_db = max(reference_db, max(finite_values));
                end
            end
            if ~isfinite(reference_db)
                reference_db = 0;
            end
            for series_index = find(quantity_mask)
                series(series_index).magnitude_db = ...
                    series(series_index).absolute_dbi - reference_db;
                series(series_index).magnitude_unit = 'dB';
                series(series_index).normalization_reference_db = ...
                    reference_db;
            end
        end
    else
        for series_index = 1:numel(series)
            series(series_index).magnitude_db = ...
                series(series_index).absolute_dbi;
            series(series_index).magnitude_unit = ...
                series(series_index).absolute_unit;
            series(series_index).normalization_reference_db = 0;
        end
    end
end

function series = append_current_series(series, cut, visible_mask, ...
        source_name, source_kind, source_index, cut_index)
    if nargin < 4
        source_name = 'Current';
    end
    if nargin < 5
        source_kind = 'current';
    end
    if nargin < 6
        source_index = 0;
    end
    if nargin < 7
        cut_index = 0;
    end
    complex_fields = { ...
        'E_total_co', 'E_total_cross', ...
        'E_main_co', 'E_main_cross', ...
        'E_sub_co', 'E_sub_cross', ...
        'E_feed_co', 'E_feed_cross'};
    dbi_fields = { ...
        'E_total_co_dbi', 'E_total_cross_dbi', ...
        'E_main_co_dbi', 'E_main_cross_dbi', ...
        'E_sub_co_dbi', 'E_sub_cross_dbi', ...
        'E_feed_co_dbi', 'E_feed_cross_dbi'};
    names = curve_names();
    phi_value = cut_phi_value(cut);
    for curve_index = find(visible_mask)
        item = base_item();
        item.theta_deg = cut.theta_deg(:);
        item.phi_deg = phi_value;
        item.field_value = cut.(complex_fields{curve_index})(:);
        item.absolute_dbi = cut.(dbi_fields{curve_index})(:);
        item.absolute_unit = 'dBi';
        item.quantity_kind = 'gain';
        item.normalization_role = 'data';
        item.phase_available = true;
        item.curve_index = curve_index;
        item.source_kind = source_kind;
        item.source_index = source_index;
        item.source_record_name = source_name;
        item.cut_index = cut_index;
        if strcmp(source_kind, 'current')
            item.name = sprintf('Current %s, phi = %.10g deg', ...
                names{curve_index}, phi_value);
        else
            item.name = sprintf('%s: %s, phi = %.10g deg', ...
                source_name, names{curve_index}, phi_value);
        end
        series = append_item(series, item);
    end
end

function value = is_comparison_record(record)
    value = isfield(record, 'source_kind') && ...
        isfield(record, 'payload') && isfield(record, 'name') && ...
        isfield(record, 'role');
end

function series = append_imported_series(series, projected, dataset, ...
        dataset_index, cut_index, visible_mask)
    [co_index, cross_index] = role_curve_indices(dataset_role(dataset));
    names = curve_names();
    curve_indices = [co_index cross_index];
    field_values = {projected.E_co, projected.E_cross};
    absolute_values = {projected.E_co_dbi, projected.E_cross_dbi};
    for component_index = 1:2
        curve_index = curve_indices(component_index);
        if ~visible_mask(curve_index)
            continue;
        end
        item = base_item();
        item.theta_deg = projected.theta_deg(:);
        item.phi_deg = projected.phi_deg;
        item.field_value = field_values{component_index}(:);
        item.absolute_dbi = absolute_values{component_index}(:);
        item.absolute_unit = 'dBi';
        item.quantity_kind = 'gain';
        item.normalization_role = 'data';
        item.phase_available = true;
        item.curve_index = curve_index;
        item.source_kind = 'imported';
        item.source_index = dataset_index;
        item.source_record_name = dataset_name(dataset, dataset_index);
        item.cut_index = cut_index;
        item.name = sprintf('%s: %s, phi = %.10g deg', ...
            dataset_name(dataset, dataset_index), ...
            names{curve_index}, projected.phi_deg);
        series = append_item(series, item);
    end
end

function series = append_generic_record_series(series, record, ...
        record_index, selected_phi_deg, visible_mask)
    stored = record.payload.series;
    if isempty(stored)
        return;
    end
    phi_values = [stored.phi_deg].';
    if isnan(selected_phi_deg)
        selected_indices = 1:numel(stored);
    else
        selected_indices = find( ...
            abs(phi_values - selected_phi_deg) <= 1e-7);
    end
    for stored_index = selected_indices(:).'
        stored_item = stored(stored_index);
        normalization_role = generic_value( ...
            stored_item, 'normalization_role', 'data');
        curve_index = stored_item.curve_index;
        follows_visibility = ~strcmp(normalization_role, 'limit');
        if follows_visibility && ...
                (curve_index < 1 || curve_index > numel(visible_mask) || ...
                ~visible_mask(curve_index))
            continue;
        end

        item = base_item();
        item.theta_deg = stored_item.theta_deg(:);
        item.phi_deg = stored_item.phi_deg;
        item.field_value = nan(size(item.theta_deg));
        item.absolute_dbi = stored_item.absolute_value(:);
        item.absolute_unit = generic_value( ...
            stored_item, 'absolute_unit', 'dBi');
        item.quantity_kind = generic_value( ...
            stored_item, 'quantity_kind', 'gain');
        item.normalization_role = normalization_role;
        item.phase_available = logical(generic_scalar( ...
            stored_item, 'phase_available', false));
        item.curve_index = curve_index;
        item.source_kind = record.source_kind;
        item.source_index = record_index;
        item.source_record_name = record.name;
        item.cut_index = stored_index;
        item.name = char(stored_item.name);
        series = append_item(series, item);
    end
end

function value = generic_value(item, name, default_value)
    if isfield(item, name) && ~isempty(item.(name))
        value = char(item.(name));
    else
        value = default_value;
    end
end

function value = generic_scalar(item, name, default_value)
    if isfield(item, name) && ~isempty(item.(name))
        value = item.(name);
    else
        value = default_value;
    end
end

function cut = extract_current_cut(pattern, phi_value, phi_index)
    if isfield(pattern, 'cut_grid')
        cut = FarFieldPatternPhiCut(pattern, phi_value, 1e-7);
        return;
    end

    phi_vector = pattern.phi_deg(:);
    mask = abs(phi_vector - phi_value) <= 1e-7;
    if ~any(mask)
        error('Current pattern does not contain phi index %d.', phi_index);
    end
    cut = pattern;
    names = fieldnames(pattern);
    sample_count = numel(phi_vector);
    for field_index = 1:numel(names)
        name = names{field_index};
        value = pattern.(name);
        if isnumeric(value) && ~isscalar(value) && ...
                size(value, 1) == sample_count
            cut.(name) = value(mask, :);
        end
    end
    cut.cut_phi_deg = phi_value;
end

function values = pattern_phi_values(pattern)
    if isfield(pattern, 'cut_grid')
        values = pattern.cut_grid.phi_values_deg(:);
    elseif isfield(pattern, 'phi_deg')
        values = unique(pattern.phi_deg(:), 'stable');
    else
        values = 0;
    end
end

function indices = selected_phi_indices(values, selected_phi, tolerance)
    if isnan(selected_phi)
        indices = 1:numel(values);
        return;
    end
    differences = abs(values(:) - selected_phi);
    [minimum, index] = min(differences);
    if isempty(minimum) || minimum > tolerance
        indices = [];
    else
        indices = index;
    end
end

function value = cut_phi_value(cut)
    if isfield(cut, 'cut_phi_deg')
        value = cut.cut_phi_deg;
    elseif isfield(cut, 'phi_deg')
        value = cut.phi_deg(1);
    else
        value = 0;
    end
end

function tolerance = dataset_tolerance(dataset)
    if isfield(dataset, 'phi_match_tolerance_deg') && ...
            isfinite(dataset.phi_match_tolerance_deg)
        tolerance = dataset.phi_match_tolerance_deg;
    else
        tolerance = 1e-7;
    end
end

function role = dataset_role(dataset)
    if isfield(dataset, 'role')
        role = lower(strtrim(char(dataset.role)));
    else
        role = 'total';
    end
end

function name = dataset_name(dataset, dataset_index)
    if isfield(dataset, 'name') && ~isempty(strtrim(char(dataset.name)))
        name = strtrim(char(dataset.name));
    else
        name = sprintf('Imported CUT %d', dataset_index);
    end
end

function [co_index, cross_index] = role_curve_indices(role)
    switch role
        case 'total'
            co_index = 1;
        case 'main'
            co_index = 3;
        case 'sub'
            co_index = 5;
        case 'feed'
            co_index = 7;
        otherwise
            error('Unknown imported CUT role: %s', role);
    end
    cross_index = co_index + 1;
end

function names = curve_names()
    names = {'Total Co', 'Total Cross', 'Main Co', 'Main Cross', ...
        'Sub Co', 'Sub Cross', 'Direct Feed Co', 'Direct Feed Cross'};
end

function item = base_item()
    item = struct( ...
        'theta_deg', [], ...
        'phi_deg', 0, ...
        'field_value', [], ...
        'absolute_dbi', [], ...
        'absolute_unit', 'dBi', ...
        'magnitude_db', [], ...
        'magnitude_unit', '', ...
        'quantity_kind', 'gain', ...
        'normalization_role', 'data', ...
        'normalization_reference_db', 0, ...
        'phase_available', true, ...
        'curve_index', 0, ...
        'source_kind', '', ...
        'source_index', 0, ...
        'source_record_name', '', ...
        'cut_index', 0, ...
        'name', '');
end

function series = empty_series()
    series = repmat(base_item(), 0, 1);
end

function series = append_item(series, item)
    series(end + 1, 1) = item;
end
