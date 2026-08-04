function model = simple_patch_model(model)
%SIMPLE_PATCH_MODEL Build the finite geometric patch model.
%
%   model = simple_patch_model(model)
%
%   Patch data are written to model.main.patch and model.sub.patch. The
%   default azimuth rule gives equal projected patch areas. The optional
%   The square-root azimuth rule changes only the azimuth counts. Reflector
%   geometry is evaluated by transient conic_construct helpers.

    require_model(model);
    main = model.main;
    sub = model.sub;

    main_radial_parts = 5;
    main_center_segments = 4;
    sub_radial_parts = 5;
    sub_center_segments = 4;

    if isfield(main, 'integration_settings')
        main_radial_parts = main.integration_settings.radial_count;
        main_center_segments = main.integration_settings.center_segments;
    end
    if isfield(sub, 'integration_settings')
        sub_radial_parts = sub.integration_settings.radial_count;
        sub_center_segments = sub.integration_settings.center_segments;
    end

    validate_positive_integer('main_radial_parts', main_radial_parts);
    validate_positive_integer('main_center_segments', main_center_segments);
    validate_positive_integer('sub_radial_parts', sub_radial_parts);
    validate_positive_integer('sub_center_segments', sub_center_segments);

    integration = struct();
    integration.method = 'gauss-legendre';
    integration.order_low = 16;
    integration.order_high = 32;

    main_geometry = conic_construct(model, 'main');
    main_ring_index = (1:main_radial_parts).';
    main_ring_outer_radius = main_geometry.rho_min + ...
        (main_geometry.rho_max - main_geometry.rho_min) .* ...
        main_ring_index ./ main_radial_parts;
    [main_segment_count, main_phi_rule] = POAzimuthPointCounts( ...
        main_ring_outer_radius, main_geometry.rho_max, ...
        main.integration_settings, ...
        main_ring_index);
    main_radial = radial_segmentierung( ...
        main.d, main_radial_parts, main_center_segments, false, '', false, ...
        main_segment_count, main_geometry.rho_min);
    main_radial.phi_rule = main_phi_rule;

    sub_geometry = conic_construct(model, 'sub');
    sub_ring_index = (1:sub_radial_parts).';
    sub_ring_outer_radius = sub_geometry.rho_min + ...
        (sub_geometry.rho_max - sub_geometry.rho_min) .* ...
        sub_ring_index ./ sub_radial_parts;
    [sub_segment_count, sub_phi_rule] = POAzimuthPointCounts( ...
        sub_ring_outer_radius, sub_geometry.rho_max, ...
        sub.integration_settings, ...
        sub_ring_index);
    sub_radial = radial_segmentierung( ...
        sub.d, sub_radial_parts, sub_center_segments, false, '', false, ...
        sub_segment_count, sub_geometry.rho_min);
    sub_radial.phi_rule = sub_phi_rule;

    [main_segmentation, main_patch_data] = build_reflector_patches( ...
        model, 'main', main_radial, integration);

    [sub_segmentation, sub_patch_data] = build_reflector_patches( ...
        model, 'sub', sub_radial, integration);

    main.patch = main_patch_data;
    main.patch.radial_parts = main_radial_parts;
    main.patch.center_segments = main_center_segments;
    main.patch.integration = integration;
    main.patch.segmentation = main_segmentation;
    main.patch.phi_rule = main_phi_rule;
    main.po_surface_kind = 'simple_patch';

    sub.patch = sub_patch_data;
    sub.patch.radial_parts = sub_radial_parts;
    sub.patch.center_segments = sub_center_segments;
    sub.patch.integration = integration;
    sub.patch.segmentation = sub_segmentation;
    sub.patch.phi_rule = sub_phi_rule;
    sub.po_surface_kind = 'simple_patch';

    model.main = main;
    model.sub = sub;
    model.po.surface_integration = 'simple_patch';
end

function [segmentation, patch_data] = build_reflector_patches( ...
    model, reflector_name, radial, integration)
%BUILD_REFLECTOR_PATCHES Calculate ring data and matrix-valued patch data.

    geometry = conic_construct(model, reflector_name);

    % #####################################################################
    % # WICHTIGER RECHENTEIL: Sagitta, Ableitung und Flaechennormale
    % #####################################################################

    % Sagitta z(rho), analytical derivative dz/drho and the surface factor
    % sqrt(1 + (dz/drho)^2) are provided by conic_construct.
    z = geometry.sagitta;
    dz_drho = geometry.dz_drho;
    surface_factor = geometry.surface_factor;

    % The normal is evaluated per segment after rho_c and phi_c are known:
    % normal = [-dz_c*cos(phi_c), -dz_c*sin(phi_c), 1] ...
    %          / sqrt(1 + dz_c^2)

    % #####################################################################
    % # ENDE WICHTIGER RECHENTEIL
    % #####################################################################

    ring_count = numel(radial.ring_number);
    surface_area = zeros(ring_count, 1);
    rho_c = zeros(ring_count, 1);
    z_c = zeros(ring_count, 1);
    dz_drho_c = zeros(ring_count, 1);
    integration_error_i0 = zeros(ring_count, 1);
    integration_error_i1 = zeros(ring_count, 1);

    for ring_index = 1:ring_count
        rho_min = radial.rho_min(ring_index);
        rho_max = radial.rho_max(ring_index);
        delta_phi = radial.delta_phi(ring_index);

        % #################################################################
        % # WICHTIGER RECHENTEIL: Flaeche und flaechengewichteter Radius
        % #################################################################

        % I0 is the radial part of the true curved surface area.
        i0_function = @(rho) rho .* surface_factor(rho);

        % I1 is the first radial surface moment.
        i1_function = @(rho) rho .^ 2 .* surface_factor(rho);

        i0_low = gauss_legendre_integral(i0_function, rho_min, rho_max, integration.order_low);
        i0_high = gauss_legendre_integral(i0_function, rho_min, rho_max, integration.order_high);
        i1_low = gauss_legendre_integral(i1_function, rho_min, rho_max, integration.order_low);
        i1_high = gauss_legendre_integral(i1_function, rho_min, rho_max, integration.order_high);

        surface_area(ring_index) = delta_phi * i0_high;
        rho_c(ring_index) = i1_high / i0_high;
        z_c(ring_index) = z(rho_c(ring_index));
        dz_drho_c(ring_index) = dz_drho(rho_c(ring_index));
        integration_error_i0(ring_index) = abs(i0_high - i0_low);
        integration_error_i1(ring_index) = abs(i1_high - i1_low);

        % #################################################################
        % # ENDE WICHTIGER RECHENTEIL
        % #################################################################

    end

    % Each row of the following arrays represents exactly one patch. The
    % patch ordering is unchanged: all segments of ring 1, followed by all
    % segments of ring 2, and so on.
    segment_count = radial.segment_count(:);
    patch_count = sum(segment_count);
    ring_number = repelem((1:ring_count).', segment_count);
    ring_start = cumsum([1; segment_count(1:end - 1)]);
    segment_number = (1:patch_count).' - ...
        repelem(ring_start - 1, segment_count);

    patch_delta_phi = radial.delta_phi(ring_number);
    phi_min = (segment_number - 1) .* patch_delta_phi;
    phi_max = segment_number .* patch_delta_phi;
    phi_c = (phi_min + phi_max) ./ 2;

    patch_rho_c = rho_c(ring_number);
    patch_z_c = z_c(ring_number);

    x_local = [ ...
        patch_rho_c .* cos(phi_c), ...
        patch_rho_c .* sin(phi_c), ...
        patch_z_c];
    normal_local = geometry.normal_local(patch_rho_c, phi_c);

    patch_data = struct();
    patch_data.count = patch_count;
    patch_data.ring_number = ring_number;
    patch_data.segment_number = segment_number;
    patch_data.rho_bounds = [ ...
        radial.rho_min(ring_number), radial.rho_max(ring_number)];
    patch_data.phi_bounds = [phi_min, phi_max];
    patch_data.delta_phi = patch_delta_phi;
    patch_data.surface_area = surface_area(ring_number);
    patch_data.integration_weight = patch_data.surface_area;
    patch_data.rho_c = patch_rho_c;
    patch_data.phi_c = phi_c;
    patch_data.x_local = x_local;
    patch_data.normal_local = normal_local;

    segmentation = struct();
    segmentation.ring_number = radial.ring_number;
    segmentation.rho_min = radial.rho_min;
    segmentation.rho_max = radial.rho_max;
    segmentation.segment_count = radial.segment_count;
    segmentation.delta_phi = radial.delta_phi;
    segmentation.aperture_segment_area = ...
        repmat(radial.segment_area, ring_count, 1);
    segmentation.surface_area = surface_area;
    segmentation.rho_c = rho_c;
    segmentation.z_c = z_c;
    segmentation.dz_drho_c = dz_drho_c;
    segmentation.integration_error_i0 = integration_error_i0;
    segmentation.integration_error_i1 = integration_error_i1;
    segmentation.phi_rule = radial.phi_rule;
end

function integral_value = gauss_legendre_integral(function_handle, lower_limit, upper_limit, order)
%GAUSS_LEGENDRE_INTEGRAL Integrate with the project-provided lgwt function.

    [nodes, weights] = lgwt(order, lower_limit, upper_limit);
    integral_value = sum(weights .* function_handle(nodes));
end

function require_model(model)
    if ~isstruct(model) || ~isfield(model, 'design') || ...
            ~isfield(model, 'phys') || ...
            ~isfield(model, 'feed') || ~isfield(model, 'main') || ...
            ~isfield(model, 'sub')
        error('Input must be a model struct with design, feed, main and sub.');
    end

    if ~isfield(model.main, 'conic') || ~isstruct(model.main.conic) || ...
            ~isfield(model.sub, 'conic') || ~isstruct(model.sub.conic)
        error('model.main.conic and model.sub.conic must be structs.');
    end
end

function validate_positive_integer(name, value)
    if ~isnumeric(value) || ~isscalar(value) || ~isfinite(value) || ...
            value < 1 || value ~= round(value)
        error('%s must be a positive integer.', name);
    end
end
