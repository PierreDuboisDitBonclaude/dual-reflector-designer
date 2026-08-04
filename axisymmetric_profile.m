function profile = axisymmetric_profile(conic)
%AXISYMMETRIC_PROFILE Build z(rho) and dz/drho for a reflector profile.
%
%   The returned function handles are transient runtime helpers. The saved
%   model contains only numeric profile parameters in model.*.conic.

    if ~isstruct(conic)
        error('conic must be a struct.');
    end

    kind = 'standard_conic';
    if isfield(conic, 'profile_kind') && ~isempty(conic.profile_kind)
        kind = lower(strtrim(char(conic.profile_kind)));
    end

    profile = struct();
    profile.kind = kind;

    if strcmp(kind, 'standard_conic')
        require_fields(conic, {'roc', 'k'});
        roc = conic.roc;
        conic_constant = conic.k;
        profile.sagitta = @(rho) standard_sagitta( ...
            rho, roc, conic_constant);
        profile.dz_drho = @(rho) standard_derivative( ...
            rho, roc, conic_constant);
    elseif strcmp(kind, 'ringfocus_main')
        require_fields(conic, {'ring_radius', 'vertex_z', 'focal_length'});
        ring_radius = conic.ring_radius;
        vertex_z = conic.vertex_z;
        focal_length = conic.focal_length;
        profile.sagitta = @(rho) vertex_z + ...
            (rho - ring_radius) .^ 2 ./ (4 * focal_length);
        profile.dz_drho = @(rho) ...
            (rho - ring_radius) ./ (2 * focal_length);
    elseif strcmp(kind, 'ringfocus_sub')
        require_fields(conic, {'ellipse_center', 'ellipse_a', 'ellipse_b', ...
            'ellipse_e_major', 'ellipse_e_minor', 'theta_start', ...
            'theta_delta'});
        parameters = ringfocus_sub_parameters(conic);
        validate_ringfocus_sub_profile(parameters, conic);
        profile.sagitta = @(rho) ringfocus_sub_sagitta(rho, parameters);
        profile.dz_drho = @(rho) ringfocus_sub_derivative(rho, parameters);
    else
        error('Unknown axisymmetric profile kind: %s.', kind);
    end

    profile.surface_factor = @(rho) ...
        sqrt(1 + profile.dz_drho(rho) .^ 2);
end

function z = standard_sagitta(rho, roc, conic_constant)
    z = rho .^ 2 ./ ...
        (roc .* (1 + sqrt(1 - ...
        (1 + conic_constant) .* rho .^ 2 ./ roc .^ 2)));
end

function dz = standard_derivative(rho, roc, conic_constant)
    dz = rho ./ ...
        (roc .* sqrt(1 - ...
        (1 + conic_constant) .* rho .^ 2 ./ roc .^ 2));
end

function parameters = ringfocus_sub_parameters(conic)
    center = conic.ellipse_center(:).';
    e_major = conic.ellipse_e_major(:).';
    e_minor = conic.ellipse_e_minor(:).';

    if numel(center) ~= 2 || numel(e_major) ~= 2 || numel(e_minor) ~= 2
        error(['Ring-focus ellipse center and basis vectors must contain ', ...
            '[rho, z].']);
    end

    parameters = struct();
    parameters.center = center;
    parameters.a = conic.ellipse_a;
    parameters.b = conic.ellipse_b;
    parameters.e_major = e_major;
    parameters.e_minor = e_minor;
    parameters.theta_start = conic.theta_start;
    parameters.theta_end = conic.theta_start + conic.theta_delta;
    parameters.rho_cos = conic.ellipse_a * e_major(1);
    parameters.rho_sin = conic.ellipse_b * e_minor(1);
    parameters.rho_amplitude = hypot( ...
        parameters.rho_cos, parameters.rho_sin);
    parameters.rho_phase = atan2( ...
        parameters.rho_sin, parameters.rho_cos);
end

function validate_ringfocus_sub_profile(parameters, conic)
    if parameters.a <= 0 || parameters.b <= 0 || ...
            parameters.rho_amplitude <= 0
        error('Ring-focus ellipse parameters must be positive.');
    end
    if parameters.theta_start == parameters.theta_end
        error('Ring-focus ellipse arc must have nonzero angular extent.');
    end

    theta = linspace(parameters.theta_start, parameters.theta_end, 257).';
    rho = ellipse_rho(theta, parameters);
    tolerance = 1e-9 * max(1, conic.rho_max);
    delta_rho = diff(rho);

    if ~(all(delta_rho >= -tolerance) || all(delta_rho <= tolerance))
        error(['The selected ring-focus ellipse arc is not single-valued ', ...
            'in rho and cannot be represented as z(rho).']);
    end
    if min(rho) < conic.rho_min - tolerance || ...
            max(rho) > conic.rho_max + tolerance
        error('The ring-focus ellipse arc exceeds its radial limits.');
    end
end

function z = ringfocus_sub_sagitta(rho, parameters)
    theta = ringfocus_sub_theta(rho, parameters);
    z = parameters.center(2) + ...
        parameters.a .* cos(theta) .* parameters.e_major(2) + ...
        parameters.b .* sin(theta) .* parameters.e_minor(2);
end

function dz = ringfocus_sub_derivative(rho, parameters)
    theta = ringfocus_sub_theta(rho, parameters);
    dz_dtheta = ...
        -parameters.a .* sin(theta) .* parameters.e_major(2) + ...
        parameters.b .* cos(theta) .* parameters.e_minor(2);
    drho_dtheta = ...
        -parameters.a .* sin(theta) .* parameters.e_major(1) + ...
        parameters.b .* cos(theta) .* parameters.e_minor(1);

    tolerance = 1e-13 * max(1, parameters.rho_amplitude);
    if any(abs(drho_dtheta(:)) <= tolerance)
        error('Ring-focus ellipse has a vertical tangent in z(rho).');
    end
    dz = dz_dtheta ./ drho_dtheta;
end

function theta = ringfocus_sub_theta(rho, parameters)
    original_size = size(rho);
    rho_values = rho(:);
    cosine_argument = (rho_values - parameters.center(1)) ./ ...
        parameters.rho_amplitude;
    tolerance = 1e-10;

    if any(cosine_argument < -1 - tolerance | ...
            cosine_argument > 1 + tolerance)
        error('rho is outside the selected ring-focus ellipse.');
    end
    cosine_argument = max(-1, min(1, cosine_argument));
    alpha = acos(cosine_argument);

    theta = zeros(size(rho_values));
    lower_bound = min(parameters.theta_start, parameters.theta_end);
    upper_bound = max(parameters.theta_start, parameters.theta_end);
    interval_tolerance = 1e-10;

    for index = 1:numel(rho_values)
        base_candidates = [ ...
            parameters.rho_phase + alpha(index), ...
            parameters.rho_phase - alpha(index)];
        candidates = [];
        for turn = -2:2
            candidates = [candidates, ...
                base_candidates + 2 * pi * turn]; %#ok<AGROW>
        end
        on_arc = candidates >= lower_bound - interval_tolerance & ...
            candidates <= upper_bound + interval_tolerance;
        candidates = candidates(on_arc);

        if isempty(candidates)
            error('Could not locate rho on the selected ring-focus ellipse arc.');
        end

        residual = abs(ellipse_rho(candidates, parameters) - ...
            rho_values(index));
        [~, selected] = min(residual);
        theta(index) = candidates(selected);
    end

    theta = reshape(theta, original_size);
end

function rho = ellipse_rho(theta, parameters)
    rho = parameters.center(1) + ...
        parameters.a .* cos(theta) .* parameters.e_major(1) + ...
        parameters.b .* sin(theta) .* parameters.e_minor(1);
end

function require_fields(value, names)
    for index = 1:numel(names)
        if ~isfield(value, names{index}) || isempty(value.(names{index}))
            error('conic.%s is required for this profile.', names{index});
        end
    end
end
