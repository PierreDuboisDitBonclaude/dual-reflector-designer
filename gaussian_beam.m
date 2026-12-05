function gb = gaussian_beam(feed, ray_points, phys, evaluation_mode, target_power)
%GAUSSIAN_BEAM Evaluate the selected ideal Gaussian source model.
%
%   gb = gaussian_beam(feed, ray_points, phys)
%   gb = gaussian_beam(feed, ray_points, phys, evaluation_mode)
%   gb = gaussian_beam(feed, ray_points, phys, evaluation_mode, target_power)
%
%   ray_points contains [r, theta, phi] in the current feed coordinate
%   system. evaluation_mode is either:
%       'source'   - use feed.field_model
%       'farfield' - use the analytic far-field limit of that source
%
%   The near-field branch follows the complex-source-point Huygens source
%   used by HERAS. New calls use the standard 180-degree field phase reference.
%   Set feed.phase_reference='drd_legacy' to reproduce beta.5 phasors.

    if nargin < 4 || isempty(evaluation_mode)
        evaluation_mode = 'source';
    end
    if nargin < 5
        target_power = 4 * pi;
    end

    validate_inputs(feed, ray_points, phys, evaluation_mode);

    ray_points = double(ray_points);
    r = ray_points(:, 1);
    theta = ray_points(:, 2);
    phi = ray_points(:, 3);
    field_model = canonical_field_model(feed);
    polarization = canonical_polarization(feed);
    evaluation_mode = lower(strtrim(char(evaluation_mode)));

    k = phys.k;
    theta_beam_rad = feed.deg * pi / 180;
    scale = GaussianFeedScale(feed.taper_db, feed.deg, phys, target_power);
    phase_reference = 'standard_180';
    if isfield(feed,'phase_reference'), phase_reference=lower(strtrim(char(feed.phase_reference))); end
    if ~any(strcmp(phase_reference,{'standard_180','drd_legacy'}))
        error('DRD:GaussianPhase','Unknown Gaussian phase reference: %s.',phase_reference);
    end

    e_r = [ ...
        sin(theta) .* cos(phi), ...
        sin(theta) .* sin(phi), ...
        cos(theta)];
    e_theta = [ ...
        cos(theta) .* cos(phi), ...
        cos(theta) .* sin(phi), ...
        -sin(theta)];
    e_phi = [ ...
        -sin(phi), ...
        cos(phi), ...
        zeros(size(phi))];

    use_far_field = strcmp(evaluation_mode, 'farfield') || ...
        strcmp(field_model, 'gaussian_farfield');
    if use_far_field
        [E_xyz, H_xyz] = evaluate_far_field( ...
            r, theta, phi, e_theta, e_phi, polarization, ...
            k, scale, phys.eta_0_imp);
        evaluated_model = 'gaussian_farfield';
    else
        [E_xyz, H_xyz] = evaluate_csp_near_field( ...
            r, theta, phi, polarization, k, scale, phys.eta_0_imp);
        evaluated_model = 'gaussian_nearfield_heras_csp';
    end

    if strcmp(phase_reference,'standard_180')
        E_xyz=-E_xyz; H_xyz=-H_xyz;
    end
    if any(~isfinite(E_xyz(:))) || any(~isfinite(H_xyz(:)))
        error('DRD:GaussianRange','Gaussian field is outside the representable range.');
    end
    E_r = sum(E_xyz .* e_r, 2);
    E_theta = sum(E_xyz .* e_theta, 2);
    E_phi = sum(E_xyz .* e_phi, 2);
    H_r = sum(H_xyz .* e_r, 2);
    H_theta = sum(H_xyz .* e_theta, 2);
    H_phi = sum(H_xyz .* e_phi, 2);

    gb = struct();
    gb.field_model = field_model;
    gb.evaluated_model = evaluated_model;
    gb.evaluation_mode = evaluation_mode;
    gb.polarization = polarization;
    gb.taper = feed.taper_db;
    gb.taper_angle = theta_beam_rad;
    gb.r = r;
    gb.theta = theta;
    gb.phi = phi;
    gb.ray_points = ray_points;
    gb.E_r = E_r;
    gb.E_theta = E_theta;
    gb.E_phi = E_phi;
    gb.E_spherical = [E_r, E_theta, E_phi];
    gb.H_r = H_r;
    gb.H_theta = H_theta;
    gb.H_phi = H_phi;
    gb.H_spherical = [H_r, H_theta, H_phi];
    gb.e_r = e_r;
    gb.e_theta = e_theta;
    gb.e_phi = e_phi;
    gb.E_xyz = E_xyz;
    gb.H_xyz = H_xyz;
    gb.phys = phys;
    gb.b = scale.b;
    gb.phase_reference = phase_reference;
    gb.norm_const = scale.norm_const;
    gb.log_norm_const = scale.log_norm_const;
    gb.log_unnormalized_power = scale.log_unnormalized_power;
    gb.target_power = target_power;
    gb.unnormalized_power = scale.unnormalized_power;
    gb.heras_global_phase_removed = strcmp( ...
        evaluated_model, 'gaussian_nearfield_heras_csp');
end

function [E_xyz, H_xyz] = evaluate_far_field( ...
    r, theta, phi, e_theta, e_phi, polarization, k, scale, eta_0)

    common = GaussianFarEnvelope(scale,theta,r,k) .* exp(-1j*k.*r);

    switch polarization
        case 'linear_x'
            E_theta = common .* cos(phi);
            E_phi = -common .* sin(phi);
        case 'linear_y'
            E_theta = common .* sin(phi);
            E_phi = common .* cos(phi);
        case 'rhcp'
            E_theta = common .* exp(-1j * phi) ./ sqrt(2);
            E_phi = -1j .* E_theta;
        case 'lhcp'
            E_theta = common .* exp(1j * phi) ./ sqrt(2);
            E_phi = 1j .* E_theta;
        otherwise
            error('Unsupported feed polarization: %s', polarization);
    end

    E_xyz = bsxfun(@times, e_theta, E_theta) + ...
        bsxfun(@times, e_phi, E_phi);
    H_theta = -E_phi ./ eta_0;
    H_phi = E_theta ./ eta_0;
    H_xyz = bsxfun(@times, e_theta, H_theta) + ...
        bsxfun(@times, e_phi, H_phi);
end

function [E_xyz, H_xyz] = evaluate_csp_near_field( ...
    r, theta, phi, polarization, k, scale, eta_0)

    x = r .* sin(theta) .* cos(phi);
    y = r .* sin(theta) .* sin(phi);
    z = r .* cos(theta);
    b=scale.b;
    R_vec = [x, y, z + 1j * b];
    R = sqrt(sum(R_vec .^ 2, 2));

    singular_tolerance = 100 * eps * max(1, max(abs(k .* R)));
    if any(abs(k .* R) <= singular_tolerance)
        error(['Gaussian CSP evaluation reached its singular source ring. ', ...
            'Move the evaluation points outside the CSP branch region.']);
    end

    q1 = 1j ./ (k .* R) + 1 ./ (k .* R) .^ 2;
    q2 = 1 - 1j ./ (k .* R);

    [ue, um] = source_orientation('linear_x');
    [E_x_source, H_x_source] = csp_huygens_pair( ...
        R_vec, R, q1, q2, ue, um, eta_0);

    switch polarization
        case 'linear_x'
            E_shape = E_x_source;
            H_shape = H_x_source;
        case 'linear_y'
            [ue, um] = source_orientation('linear_y');
            [E_shape, H_shape] = csp_huygens_pair( ...
                R_vec, R, q1, q2, ue, um, eta_0);
        case {'rhcp', 'lhcp'}
            [ue, um] = source_orientation('linear_y');
            [E_y_source, H_y_source] = csp_huygens_pair( ...
                R_vec, R, q1, q2, ue, um, eta_0);
            if strcmp(polarization, 'rhcp')
                circular_factor = -1j;
            else
                circular_factor = 1j;
            end
            E_shape = (E_x_source + circular_factor .* E_y_source) ./ sqrt(2);
            H_shape = (H_x_source + circular_factor .* H_y_source) ./ sqrt(2);
        otherwise
            error('Unsupported feed polarization: %s', polarization);
    end

    exponent=k.*imag(R)-scale.shift;
    if scale.normalized && b~=0
        % R-(|z|+i|b|) = rho^2/(R+|z|+i|b|) on the forward branch.
        % Its imaginary part retains the small attenuation of a narrow beam.
        j=imag(R)>0;
        ratio=hypot(x(j),y(j))./abs(R(j)+abs(z(j))+1i*abs(b));
        exponent(j)=-(ratio.^2).*(k.*imag(R(j))+abs(scale.kb));
    end
    amplitude=exp((scale.log_scaled_norm-log(k))-log(abs(R))+exponent);
    scalar_field=amplitude.*exp(-1j*k.*real(R)).*(conj(R)./abs(R));
    E_xyz = bsxfun(@times, E_shape, scalar_field);
    H_xyz = bsxfun(@times, H_shape, scalar_field);
end

function [E_shape, H_shape] = csp_huygens_pair( ...
    R_vec, R, q1, q2, ue, um, eta_0)

    point_count = size(R_vec, 1);
    ue_rows = repmat(ue, point_count, 1);
    um_rows = repmat(um, point_count, 1);

    electric_radial = bsxfun(@times, R_vec, ...
        2 .* q1 .* sum(R_vec .* ue_rows, 2));
    electric_transverse = bsxfun(@times, ...
        cross_rows(cross_rows(R_vec, ue_rows), R_vec), 1 - q1);
    electric_huygens = bsxfun(@rdivide, ...
        electric_radial + electric_transverse, R .^ 2);
    electric_magnetic_source = bsxfun(@times, ...
        bsxfun(@rdivide, cross_rows(R_vec, um_rows), R), q2);
    E_shape = electric_huygens - electric_magnetic_source;

    magnetic_electric_source = bsxfun(@times, ...
        bsxfun(@rdivide, cross_rows(R_vec, ue_rows), R), q2);
    magnetic_radial = bsxfun(@times, R_vec, ...
        2 .* q1 .* sum(R_vec .* um_rows, 2));
    magnetic_transverse = bsxfun(@times, ...
        cross_rows(cross_rows(R_vec, um_rows), R_vec), 1 - q1);
    magnetic_huygens = bsxfun(@rdivide, ...
        magnetic_radial + magnetic_transverse, R .^ 2);
    H_shape = (magnetic_electric_source + magnetic_huygens) ./ eta_0;
end

function [ue, um] = source_orientation(polarization)
    switch polarization
        case 'linear_x'
            ue = [1, 0, 0];
            um = [0, 1, 0];
        case 'linear_y'
            ue = [0, 1, 0];
            um = [-1, 0, 0];
        otherwise
            error('Unknown linear source orientation: %s', polarization);
    end
end

function result = cross_rows(a, b)
    result = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end

function field_model = canonical_field_model(feed)
    if ~isfield(feed, 'field_model') || isempty(feed.field_model)
        field_model = 'gaussian_farfield';
        return;
    end
    value = lower(strtrim(char(feed.field_model)));
    if any(strcmp(value, {'gaussian_farfield', 'farfield', 'gaussian_far'}))
        field_model = 'gaussian_farfield';
    elseif any(strcmp(value, {'gaussian_nearfield_heras_csp', ...
            'gaussian_nearfield', 'nearfield', 'heras_csp'}))
        field_model = 'gaussian_nearfield_heras_csp';
    else
        error('Unknown Gaussian field model: %s', value);
    end
end

function polarization = canonical_polarization(feed)
    if ~isfield(feed, 'polarization') || isempty(feed.polarization)
        polarization = 'linear_x';
        return;
    end
    value = lower(strtrim(char(feed.polarization)));
    if any(strcmp(value, {'linear_x', 'horizontal', 'horizontal_linear'}))
        polarization = 'linear_x';
    elseif any(strcmp(value, {'linear_y', 'vertical', 'vertical_linear'}))
        polarization = 'linear_y';
    elseif any(strcmp(value, {'rhcp', 'right_hand_circular'}))
        polarization = 'rhcp';
    elseif any(strcmp(value, {'lhcp', 'left_hand_circular'}))
        polarization = 'lhcp';
    else
        error('Unknown feed polarization: %s', value);
    end
end

function validate_inputs(feed, ray_points, phys, evaluation_mode)
    if ~isstruct(feed) || ~isfield(feed, 'taper_db') || ~isfield(feed, 'deg')
        error('feed.taper_db and feed.deg are required.');
    end
    if ~isnumeric(ray_points) || size(ray_points, 2) ~= 3 || ...
            any(~isfinite(ray_points(:))) || any(ray_points(:, 1) <= 0)
        error('ray_points must be a finite Nx3 matrix [r, theta, phi] with r > 0.');
    end
    if ~isstruct(phys) || ~isfield(phys, 'k') || ~isfield(phys, 'eta_0_imp')
        error('phys.k and phys.eta_0_imp are required.');
    end
    mode = lower(strtrim(char(evaluation_mode)));
    if ~any(strcmp(mode, {'source', 'farfield'}))
        error('evaluation_mode must be ''source'' or ''farfield''.');
    end
end
