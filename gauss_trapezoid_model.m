function model = gauss_trapezoid_model(model)
%GAUSS_TRAPEZOID_MODEL Build direct surface-quadrature points and weights.
%
%   Radial integration uses Gauss-Legendre points on the complete radius.
%   Every radial Gauss point forms one "Gauss ring". Azimuthal integration
%   on that ring uses the periodic trapezoidal rule. These points are not
%   finite geometric patches; integration_weight is an effective area
%   weight in square metres.

    require_model(model);
    main = build_reflector_quadrature(model, 'main');
    sub = build_reflector_quadrature(model, 'sub');

    main.po_surface_kind = 'gauss_trapezoid';
    sub.po_surface_kind = 'gauss_trapezoid';
    model.main = main;
    model.sub = sub;
    model.po.surface_integration = 'gauss_trapezoid';
end

function reflector = build_reflector_quadrature(model, reflector_name)
    reflector = model.(reflector_name);
    settings = reflector.integration_settings;
    radial_count = settings.radial_count;
    center_segments = settings.center_segments;
    validate_positive_integer([reflector_name, '_radial_count'], radial_count);
    validate_positive_integer([reflector_name, '_center_segments'], ...
        center_segments);

    geometry = conic_construct(model, reflector_name);
    [rho, radial_weight] = lgwt( ...
        radial_count, geometry.rho_min, geometry.rho_max);
    [rho, order] = sort(rho(:), 'ascend');
    radial_weight = radial_weight(order);

    gauss_ring = (1:radial_count).';
    [phi_point_count, phi_rule] = POAzimuthPointCounts( ...
        rho, geometry.rho_max, settings, gauss_ring);
    total_point_count = sum(phi_point_count);

    radial_index = zeros(total_point_count, 1);
    azimuth_index = zeros(total_point_count, 1);
    rho_point = zeros(total_point_count, 1);
    phi_point = zeros(total_point_count, 1);
    radial_weight_point = zeros(total_point_count, 1);
    azimuth_weight_point = zeros(total_point_count, 1);

    write_start = 1;
    for radial_index_value = 1:radial_count
        count = phi_point_count(radial_index_value);
        rows = write_start:(write_start + count - 1);
        delta_phi = 2 * pi / count;

        radial_index(rows) = radial_index_value;
        azimuth_index(rows) = (1:count).';
        rho_point(rows) = rho(radial_index_value);
        phi_point(rows) = (0:(count - 1)).' .* delta_phi;
        radial_weight_point(rows) = radial_weight(radial_index_value);
        azimuth_weight_point(rows) = delta_phi;
        write_start = write_start + count;
    end

    surface_jacobian = rho_point .* geometry.surface_factor(rho_point);
    integration_weight = radial_weight_point .* ...
        azimuth_weight_point .* surface_jacobian;
    x_local = geometry.point_local(rho_point, phi_point);
    normal_local = geometry.normal_local(rho_point, phi_point);

    quadrature = struct();
    quadrature.kind = 'gauss_trapezoid';
    quadrature.count = total_point_count;
    quadrature.radial_count = radial_count;
    quadrature.center_segments = center_segments;
    quadrature.radial_index = radial_index;
    quadrature.azimuth_index = azimuth_index;
    quadrature.rho = rho_point;
    quadrature.phi = phi_point;
    quadrature.x_local = x_local;
    quadrature.normal_local = normal_local;
    quadrature.integration_weight = integration_weight;
    quadrature.surface_jacobian = surface_jacobian;
    quadrature.radial_weight = radial_weight_point;
    quadrature.azimuth_weight = azimuth_weight_point;
    quadrature.rule = struct( ...
        'radial', 'gauss-legendre', ...
        'azimuthal', 'periodic-trapezoidal', ...
        'phi_count_rule', phi_rule.name, ...
        'phi_count_formula', phi_rule.formula, ...
        'phi_reference', phi_rule.phi_reference);
    quadrature.sampling = struct( ...
        'rho', rho, ...
        'radial_weight', radial_weight, ...
        'gauss_ring', gauss_ring, ...
        'rho_min', geometry.rho_min, ...
        'rho_max', geometry.rho_max, ...
        'normalized_radius', phi_rule.normalized_radius, ...
        'phi_point_count', phi_point_count, ...
        'surface_area_estimate', sum(integration_weight));

    reflector.quadrature = quadrature;
end

function require_model(model)
    if ~isstruct(model) || ~isfield(model, 'design') || ...
            ~isfield(model, 'phys') || ~isfield(model, 'po') || ...
            ~isfield(model, 'feed') || ~isfield(model, 'main') || ...
            ~isfield(model, 'sub')
        error('Input must contain design, phys, po, feed, main and sub.');
    end
    require_reflector_settings(model.main, 'main');
    require_reflector_settings(model.sub, 'sub');
end

function require_reflector_settings(reflector, name)
    if ~isfield(reflector, 'conic') || ~isstruct(reflector.conic)
        error('model.%s.conic is required.', name);
    end
    if ~isfield(reflector, 'integration_settings') || ...
            ~isstruct(reflector.integration_settings)
        error('model.%s.integration_settings is required.', name);
    end
end

function validate_positive_integer(name, value)
    if ~isnumeric(value) || ~isscalar(value) || ~isfinite(value) || ...
            value < 1 || value ~= round(value)
        error('%s must be a positive integer.', name);
    end
end
