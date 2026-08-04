function prepared = PTDShoreYaghjianPrepareSources( ...
        edges, incident, settings)
%PTDSHOREYAGHJIANPREPARESOURCES Prepare target-independent PTD data.
%
%   The public Shore-Yaghjian coefficient is unchanged. This function only
%   moves edge-local geometry, incident-field projections and constant
%   coefficient factors out of the source-target hot loop.

    if numel(incident) ~= numel(edges)
        error('One Shore-Yaghjian incident-field entry is required per edge.');
    end

    source_count = sum([edges.point_count]);
    prepared = empty_prepared(source_count);
    first_row = 1;

    contribution_scale = contribution_scale_for_edges(edges, settings);
    x_sign = settings.shore_frame_x_sign;
    y_sign = settings.shore_frame_y_sign;
    z_sign = x_sign .* y_sign;

    for edge_index = 1:numel(edges)
        edge = edges(edge_index);
        local_incident = incident{edge_index};
        validate_edge_incident(edge, local_incident);
        rows = first_row:(first_row + edge.point_count - 1);
        first_row = rows(end) + 1;

        x_hat = x_sign .* edge.x_hat;
        y_hat = y_sign .* edge.normal;
        z_hat = z_sign .* edge.t_hat;
        direction_to_source = normalize_rows( ...
            local_incident.direction_to_source);
        if strcmp(settings.shore_incident_vector, 'propagation')
            direction_to_source = -direction_to_source;
        end

        cos_theta_0 = clamp(sum(direction_to_source .* z_hat, 2));
        theta_0 = acos(cos_theta_0);
        sin_theta_0 = max(sin(theta_0), settings.minimum_sin_beta);
        phi_0 = mod(atan2( ...
            sum(direction_to_source .* y_hat, 2), ...
            sum(direction_to_source .* x_hat, 2)), 2 .* pi);

        % MATLAB/Octave dot(a,b) conjugates the complex first argument.
        E_iz = sum(conj(local_incident.E_xyz) .* z_hat, 2);
        H_iz = sum(conj(local_incident.H_xyz) .* z_hat, 2);
        if strcmp(settings.shore_phasor_mapping, 'public_edge')
            E_iz = -conj(E_iz);
            H_iz = -conj(H_iz);
        end

        cos_phi_0_half_abs = abs(cos(phi_0 ./ 2));
        side_sign = sign(pi - phi_0);
        side_sign(side_sign == 0) = 1;
        line_weight = z_sign .* edge.line_weight(:);
        spectral_axis = bsxfun(@times, sin_theta_0, x_hat) - ...
            bsxfun(@times, cos_theta_0, z_hat);

        prepared.point(rows, :) = edge.point;
        prepared.x_hat(rows, :) = x_hat;
        prepared.y_hat(rows, :) = y_hat;
        prepared.z_hat(rows, :) = z_hat;
        prepared.spectral_axis(rows, :) = spectral_axis;
        prepared.cos_theta_0(rows) = cos_theta_0;
        prepared.sin_theta_0(rows) = sin_theta_0;
        prepared.cos_phi_0_half_abs(rows) = cos_phi_0_half_abs;
        prepared.cot_theta_0(rows) = cos_theta_0 ./ sin_theta_0;
        prepared.tm_strength(rows) = contribution_scale .* line_weight .* ...
            settings.shore_tm_sign .* E_iz .* ...
            (2 .* sin(phi_0 ./ 2) ./ (sin_theta_0 .^ 2));
        prepared.te_strength(rows) = contribution_scale .* line_weight .* ...
            settings.shore_te_sign .* ...
            (-side_sign .* H_iz ./ sin_theta_0);
        prepared.theta_0(rows) = theta_0;
        prepared.phi_0(rows) = phi_0;
    end

    prepared.source_count = source_count;
    prepared.angle_ranges_rad = struct( ...
        'theta_0', [min(prepared.theta_0), max(prepared.theta_0)], ...
        'phi_0', [min(prepared.phi_0), max(prepared.phi_0)]);
end

function prepared = empty_prepared(source_count)
    prepared = struct();
    prepared.point = zeros(source_count, 3);
    prepared.x_hat = zeros(source_count, 3);
    prepared.y_hat = zeros(source_count, 3);
    prepared.z_hat = zeros(source_count, 3);
    prepared.spectral_axis = zeros(source_count, 3);
    prepared.cos_theta_0 = zeros(source_count, 1);
    prepared.sin_theta_0 = zeros(source_count, 1);
    prepared.cos_phi_0_half_abs = zeros(source_count, 1);
    prepared.cot_theta_0 = zeros(source_count, 1);
    prepared.tm_strength = complex(zeros(source_count, 1));
    prepared.te_strength = complex(zeros(source_count, 1));
    prepared.theta_0 = zeros(source_count, 1);
    prepared.phi_0 = zeros(source_count, 1);
end

function scale = contribution_scale_for_edges(edges, settings)
    scale = settings.shore_contribution_scale;
    if ~isempty(edges) && isfield(edges, 'name') && ...
            strncmpi(edges(1).name, 'Sub', 3)
        scale = scale .* settings.shore_sub_contribution_scale;
    elseif ~isempty(edges) && isfield(edges, 'name') && ...
            strncmpi(edges(1).name, 'Main', 4)
        scale = scale .* settings.shore_main_contribution_scale;
    end
end

function validate_edge_incident(edge, incident)
    required = {'E_xyz', 'H_xyz', 'direction_to_source'};
    for index = 1:numel(required)
        name = required{index};
        if ~isfield(incident, name) || ...
                size(incident.(name), 1) ~= edge.point_count || ...
                size(incident.(name), 2) ~= 3
            error(['Shore-Yaghjian incident field %s needs one row ', ...
                'per edge point.'], name);
        end
    end
end

function rows = normalize_rows(rows)
    magnitude = sqrt(sum(rows .^ 2, 2));
    if any(~isfinite(magnitude) | magnitude <= 0)
        error('A Shore-Yaghjian direction vector has zero length.');
    end
    rows = bsxfun(@rdivide, rows, magnitude);
end

function values = clamp(values)
    values = max(-1, min(1, real(values)));
end
