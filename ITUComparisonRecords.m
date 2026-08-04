function bundle = ITUComparisonRecords(mask_key, model_context, ...
        source_series, input_power_w)
%ITUCOMPARISONRECORDS Build traceable ITU-R comparison records.
%
%   Gain recommendations create one immutable limit record in dBi.
%   ITU-R S.524 creates an immutable e.i.r.p.-density limit and a separate
%   derived record for the selected antenna-gain curves:
%
%       EIRP_B(theta,phi) = G(theta,phi) + 10*log10(P_B / 1 W)
%
%   The source gain records are never modified.

    if nargin < 4
        input_power_w = [];
    end
    mask_key = lower(strtrim(char(mask_key)));
    validate_model_context(model_context);
    source_series = usable_gain_series(source_series);
    if isempty(source_series)
        error(['At least one visible antenna-gain curve is required ', ...
            'to create an ITU-R comparison.']);
    end

    diameter_m = model_context.diameter_m;
    frequency_hz = model_context.frequency_hz;
    wavelength_m = model_context.wavelength_m;
    phi_values_deg = unique([source_series.phi_deg], 'stable');
    point_count = max(3601, maximum_theta_count(source_series));

    maximum_gain_dbi = source_maximum_gain(source_series);
    if isfield(model_context, 'maximum_gain_dbi') && ...
            isfinite(model_context.maximum_gain_dbi)
        maximum_gain_dbi = model_context.maximum_gain_dbi;
    end
    diameter_lambda = diameter_m / wavelength_m;
    efficiency = 10^(maximum_gain_dbi / 10) / ...
        max(realmin, (pi * diameter_lambda)^2);
    efficiency = min(max(efficiency, realmin), 1);

    masks = ITU_R_Antenna_Pattern_Masks( ...
        'Diameter_m', diameter_m, ...
        'Frequency_Hz', frequency_hz, ...
        'Efficiency', efficiency, ...
        'S1855PlaneAngle_deg', 0, ...
        'PointCount', point_count, ...
        'CreatePlot', false, ...
        'PrintSummary', false);

    definition = mask_definition(mask_key, masks, maximum_gain_dbi);
    if ~definition.valid
        error('%s is not valid for D/lambda = %.6g.', ...
            definition.recommendation, diameter_lambda);
    end
    if ~any(isfinite(definition.values))
        error('%s produced no finite mask samples.', ...
            definition.recommendation);
    end

    source_names = unique({source_series.source_record_name}, 'stable');
    selected_fields = selected_field_names(source_series);
    metadata = base_metadata(definition, model_context, source_names, ...
        selected_fields);

    mask_name = mask_record_name(definition, metadata);
    mask_payload = generic_mask_payload( ...
        masks.phi_deg(:), definition.values(:), phi_values_deg, ...
        definition, mask_name, metadata);
    mask_metadata = metadata;
    mask_metadata.kind = 'itu_limit_mask';
    mask_metadata.input_power_w = NaN;
    mask_metadata.input_power_dbw = NaN;
    bundle.mask_record = make_record(mask_name, 'itu_mask', 'limit', ...
        phi_values_deg, mask_payload, mask_metadata);

    bundle.eirp_record = struct([]);
    bundle.requires_power = definition.requires_power;
    bundle.quantity_kind = definition.quantity_kind;
    bundle.absolute_unit = definition.absolute_unit;
    bundle.reference_bandwidth_hz = definition.reference_bandwidth_hz;

    if ~definition.requires_power
        return;
    end

    validate_positive_scalar(input_power_w, ...
        'Input power in the reference bandwidth');
    input_power_dbw = 10 * log10(input_power_w);
    eirp_metadata = metadata;
    eirp_metadata.kind = 'derived_eirp_density_pattern';
    eirp_metadata.input_power_w = input_power_w;
    eirp_metadata.input_power_dbw = input_power_dbw;
    eirp_name = eirp_record_name( ...
        definition, eirp_metadata, input_power_w, input_power_dbw);
    eirp_payload = generic_eirp_payload(source_series, input_power_dbw, ...
        definition, eirp_name, eirp_metadata);
    bundle.eirp_record = make_record( ...
        eirp_name, 'eirp_derived', 'derived', ...
        phi_values_deg, eirp_payload, eirp_metadata);
end

function validate_model_context(context)
    required = {'diameter_m', 'frequency_hz', 'wavelength_m'};
    for field_index = 1:numel(required)
        name = required{field_index};
        if ~isfield(context, name)
            error('model_context.%s is required.', name);
        end
        validate_positive_scalar(context.(name), ['model_context.', name]);
    end
end

function validate_positive_scalar(value, name)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value <= 0
        error('%s must be a positive finite scalar.', name);
    end
end

function series = usable_gain_series(series)
    if isempty(series)
        return;
    end
    keep = false(numel(series), 1);
    for series_index = 1:numel(series)
        item = series(series_index);
        quantity_kind = item_field_or_default( ...
            item, 'quantity_kind', 'gain');
        normalization_role = item_field_or_default( ...
            item, 'normalization_role', 'data');
        keep(series_index) = strcmp(quantity_kind, 'gain') && ...
            strcmp(normalization_role, 'data') && ...
            any(isfinite(item.absolute_dbi));
    end
    series = series(keep);
end

function value = item_field_or_default(item, name, default_value)
    if isfield(item, name) && ~isempty(item.(name))
        value = char(item.(name));
    else
        value = default_value;
    end
end

function count = maximum_theta_count(series)
    count = 0;
    for series_index = 1:numel(series)
        count = max(count, numel(series(series_index).theta_deg));
    end
end

function maximum_gain_dbi = source_maximum_gain(series)
    maximum_gain_dbi = -Inf;
    preferred = ismember([series.curve_index], [1 3 5 7]);
    if any(preferred)
        candidate_indices = find(preferred);
    else
        candidate_indices = 1:numel(series);
    end
    for series_index = candidate_indices
        values = series(series_index).absolute_dbi;
        values = values(isfinite(values));
        if ~isempty(values)
            maximum_gain_dbi = max(maximum_gain_dbi, max(values));
        end
    end
    if ~isfinite(maximum_gain_dbi)
        error('The selected source contains no finite gain samples.');
    end
end

function definition = mask_definition(mask_key, masks, maximum_gain_dbi)
    definition = struct( ...
        'key', mask_key, ...
        'recommendation', '', ...
        'description', '', ...
        'values', [], ...
        'valid', true, ...
        'curve_index', 1, ...
        'quantity_kind', 'gain', ...
        'absolute_unit', 'dBi', ...
        'reference_bandwidth_hz', NaN, ...
        'requires_power', false, ...
        'maximum_gain_dbi', maximum_gain_dbi, ...
        'plane_angle_deg', NaN);

    switch mask_key
        case 's465_6'
            definition.recommendation = 'ITU-R S.465-6';
            definition.description = 'Co-polar reference gain';
            definition.values = masks.S465_6.gain_dbi;
            definition.valid = masks.S465_6.valid;
        case 's580_6'
            definition.recommendation = 'ITU-R S.580-6';
            definition.description = 'GSO sidelobe design objective';
            definition.values = masks.S580_6.gain_dbi;
            definition.valid = masks.S580_6.valid;
        case 's1844_0'
            definition.recommendation = 'ITU-R S.1844-0';
            definition.description = 'Cross-polar VSAT reference gain';
            definition.values = masks.S1844_0.gain_dbi;
            definition.valid = masks.S1844_0.valid;
            definition.curve_index = 2;
        case 's1855_0'
            definition.recommendation = 'ITU-R S.1855-0';
            definition.description = 'Alternative GSO reference gain';
            definition.values = masks.S1855_0.gain_dbi;
            definition.valid = masks.S1855_0.valid;
            definition.plane_angle_deg = 0;
        case 's524_9_6_general'
            definition = eirp_definition(definition, ...
                '6 GHz general', ...
                masks.S524_9.eirp_6GHz_general_dBW_per_4kHz, 4e3);
        case 's524_9_6_new'
            definition = eirp_definition(definition, ...
                '6 GHz new antennas', ...
                masks.S524_9.eirp_6GHz_new_dBW_per_4kHz, 4e3);
        case 's524_9_13_14'
            definition = eirp_definition(definition, ...
                '13/14 GHz', ...
                masks.S524_9.eirp_13_14GHz_dBW_per_40kHz, 40e3);
        case 's524_9_30'
            definition = eirp_definition(definition, ...
                '30 GHz', ...
                masks.S524_9.eirp_30GHz_dBW_per_40kHz, 40e3);
        otherwise
            error('Unknown ITU-R mask key: %s.', mask_key);
    end
end

function definition = eirp_definition( ...
        definition, band_description, values, bandwidth_hz)
    definition.recommendation = 'ITU-R S.524-9';
    definition.description = ...
        ['Principal off-axis e.i.r.p. density, ', band_description];
    definition.values = values;
    definition.quantity_kind = sprintf( ...
        'eirp_density_%g_hz', bandwidth_hz);
    definition.absolute_unit = bandwidth_unit(bandwidth_hz);
    definition.reference_bandwidth_hz = bandwidth_hz;
    definition.requires_power = true;
end

function unit = bandwidth_unit(bandwidth_hz)
    if abs(bandwidth_hz - 4e3) < 0.5
        unit = 'dB(W/4 kHz)';
    elseif abs(bandwidth_hz - 40e3) < 0.5
        unit = 'dB(W/40 kHz)';
    else
        unit = sprintf('dB(W/%.10g Hz)', bandwidth_hz);
    end
end

function metadata = base_metadata( ...
        definition, context, source_names, selected_fields)
    sequence = NaN;
    if isfield(context, 'sequence') && ...
            isscalar(context.sequence) && isfinite(context.sequence)
        sequence = context.sequence;
    end
    metadata = struct( ...
        'kind', '', ...
        'sequence', sequence, ...
        'recommendation', definition.recommendation, ...
        'mask_key', definition.key, ...
        'description', definition.description, ...
        'quantity_kind', definition.quantity_kind, ...
        'unit', definition.absolute_unit, ...
        'frequency_hz', context.frequency_hz, ...
        'wavelength_m', context.wavelength_m, ...
        'diameter_m', context.diameter_m, ...
        'diameter_lambda', context.diameter_m / context.wavelength_m, ...
        'reference_bandwidth_hz', ...
            definition.reference_bandwidth_hz, ...
        'input_power_w', NaN, ...
        'input_power_dbw', NaN, ...
        'maximum_gain_dbi', definition.maximum_gain_dbi, ...
        'plane_angle_deg', definition.plane_angle_deg, ...
        'source_pattern_names', {source_names}, ...
        'selected_fields', {selected_fields});
end

function names = selected_field_names(series)
    curve_names = {'Total Co', 'Total Cross', 'Main Co', 'Main Cross', ...
        'Sub Co', 'Sub Cross', 'Direct Feed Co', 'Direct Feed Cross'};
    indices = unique([series.curve_index], 'stable');
    indices = indices(indices >= 1 & indices <= numel(curve_names));
    names = curve_names(indices);
end

function name = mask_record_name(definition, metadata)
    prefix = 'ITU-R mask';
    if isfinite(metadata.sequence)
        prefix = sprintf('ITU %03d', round(metadata.sequence));
    end
    name = sprintf('%s | %s | %s | f=%.6g GHz | D=%.6g m', ...
        prefix, definition.recommendation, definition.description, ...
        metadata.frequency_hz / 1e9, metadata.diameter_m);
    if isfinite(definition.reference_bandwidth_hz)
        name = sprintf('%s | BW=%s', name, ...
            bandwidth_short_label(definition.reference_bandwidth_hz));
    elseif strcmp(definition.key, 's1844_0')
        name = sprintf('%s | Gmax=%.6g dBi', ...
            name, definition.maximum_gain_dbi);
    elseif strcmp(definition.key, 's1855_0')
        name = sprintf('%s | plane=%.6g deg', ...
            name, definition.plane_angle_deg);
    end
end

function name = eirp_record_name( ...
        definition, metadata, input_power_w, input_power_dbw)
    fields = strjoin(metadata.selected_fields, '+');
    prefix = 'EIRP';
    if isfinite(metadata.sequence)
        prefix = sprintf('EIRP %03d', round(metadata.sequence));
    end
    name = sprintf([ ...
        '%s | %s | %s | f=%.6g GHz | D=%.6g m | ', ...
        'P=%.6g W/%s (%.6g dBW/%s)'], ...
        prefix, definition.recommendation, fields, ...
        metadata.frequency_hz / 1e9, metadata.diameter_m, ...
        input_power_w, bandwidth_short_label( ...
            definition.reference_bandwidth_hz), input_power_dbw, ...
        bandwidth_short_label(definition.reference_bandwidth_hz));
end

function label = bandwidth_short_label(bandwidth_hz)
    if abs(bandwidth_hz - 4e3) < 0.5
        label = '4 kHz';
    elseif abs(bandwidth_hz - 40e3) < 0.5
        label = '40 kHz';
    else
        label = sprintf('%.10g Hz', bandwidth_hz);
    end
end

function payload = generic_mask_payload(theta_deg, values, phi_values, ...
        definition, record_name, metadata)
    payload = struct();
    payload.kind = 'generic_series';
    payload.metadata = metadata;
    payload.series = repmat(generic_item(), 0, 1);
    for phi_index = 1:numel(phi_values)
        item = generic_item();
        item.theta_deg = theta_deg;
        item.phi_deg = phi_values(phi_index);
        item.absolute_value = values;
        item.curve_index = definition.curve_index;
        item.name = sprintf('%s, phi=%.10g deg', ...
            record_name, phi_values(phi_index));
        item.quantity_kind = definition.quantity_kind;
        item.absolute_unit = definition.absolute_unit;
        item.normalization_role = 'limit';
        item.phase_available = false;
        payload.series(end + 1, 1) = item;
    end
end

function payload = generic_eirp_payload(source_series, input_power_dbw, ...
        definition, record_name, metadata)
    payload = struct();
    payload.kind = 'generic_series';
    payload.metadata = metadata;
    payload.series = repmat(generic_item(), 0, 1);
    for series_index = 1:numel(source_series)
        source = source_series(series_index);
        item = generic_item();
        item.theta_deg = source.theta_deg(:);
        item.phi_deg = source.phi_deg;
        item.absolute_value = source.absolute_dbi(:) + input_power_dbw;
        item.curve_index = source.curve_index;
        item.name = sprintf('%s: %s', record_name, source.name);
        item.quantity_kind = definition.quantity_kind;
        item.absolute_unit = definition.absolute_unit;
        item.normalization_role = 'data';
        item.phase_available = false;
        payload.series(end + 1, 1) = item;
    end
end

function item = generic_item()
    item = struct( ...
        'theta_deg', [], ...
        'phi_deg', 0, ...
        'absolute_value', [], ...
        'curve_index', 0, ...
        'name', '', ...
        'quantity_kind', '', ...
        'absolute_unit', '', ...
        'normalization_role', '', ...
        'phase_available', false);
end

function record = make_record(name, source_kind, role, ...
        phi_values_deg, payload, metadata)
    record = struct( ...
        'name', char(name), ...
        'source_kind', char(source_kind), ...
        'role', char(role), ...
        'phi_values_deg', phi_values_deg(:), ...
        'payload', payload, ...
        'metadata', metadata);
end
