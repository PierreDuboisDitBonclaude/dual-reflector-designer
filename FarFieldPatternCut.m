function pattern = FarFieldPatternCut( ...
    model, theta_deg, phi_deg, output_file, polarization_basis, ...
    execution_options)
%FARFIELDPATTERNCUT One-sided far-field cut from feed, sub and main fields.
%
%   pattern = FarFieldPatternCut(model)
%   pattern = FarFieldPatternCut(model, theta_deg, phi_deg)
%   pattern = FarFieldPatternCut(model, theta_deg, phi_deg, output_file)
%
%   Default cut:
%       theta = 0 deg ... 3 deg, 100 points
%       phi   = 0 deg
%
%   Required previous workflow:
%       simple_patch_model or gauss_trapezoid_model
%       RayData
%       GreenSubToMain

    if nargin < 2 || isempty(theta_deg)
        theta_deg = linspace(0, 3, 100).';
    else
        theta_deg = theta_deg(:);
    end

    if nargin < 3 || isempty(phi_deg)
        phi_deg = zeros(size(theta_deg));
    elseif isscalar(phi_deg)
        phi_deg = repmat(phi_deg, size(theta_deg));
    else
        phi_deg = phi_deg(:);
    end

    if nargin < 4
        output_file = '';
    end
    if nargin < 5 || isempty(polarization_basis)
        polarization_basis = 'ludwig3_linear_x';
    end
    if nargin < 6
        execution_options = struct();
    end

    if numel(theta_deg) ~= numel(phi_deg)
        error('theta_deg and phi_deg must have the same number of entries.');
    end

    require_far_field_inputs(model);
    feed = model.feed;
    main = model.main;
    sub = model.sub;

    phys = model.phys;
    observation_radius = 1;

    E_feed = direct_feed_far_field(feed, theta_deg, phi_deg, phys, observation_radius);
    [E_sub, sub_execution, sub_components] = FarFieldFromSub( ...
        sub, theta_deg, phi_deg, phys, observation_radius, execution_options);
    [E_main, main_execution, main_components] = FarFieldFromMain( ...
        main, theta_deg, phi_deg, phys, observation_radius, execution_options);
    E_total = E_feed + E_sub + E_main;
    E_sub_po = sub_components.po;
    E_sub_ptd = sub_components.ptd;
    E_main_po = main_components.po;
    E_main_ptd = main_components.ptd;
    E_ptd_total = E_sub_ptd + E_main_ptd;

    E_feed_abs = vector_magnitude(E_feed);
    E_sub_abs = vector_magnitude(E_sub);
    E_main_abs = vector_magnitude(E_main);
    E_total_abs = vector_magnitude(E_total);

    [E_feed_theta, E_feed_phi] = xyz_to_spherical_components( ...
        E_feed, theta_deg, phi_deg);
    [E_sub_theta, E_sub_phi] = xyz_to_spherical_components( ...
        E_sub, theta_deg, phi_deg);
    [E_main_theta, E_main_phi] = xyz_to_spherical_components( ...
        E_main, theta_deg, phi_deg);
    [E_total_theta, E_total_phi] = xyz_to_spherical_components( ...
        E_total, theta_deg, phi_deg);
    [E_sub_po_theta, E_sub_po_phi] = xyz_to_spherical_components( ...
        E_sub_po, theta_deg, phi_deg);
    [E_sub_ptd_theta, E_sub_ptd_phi] = xyz_to_spherical_components( ...
        E_sub_ptd, theta_deg, phi_deg);
    [E_main_po_theta, E_main_po_phi] = xyz_to_spherical_components( ...
        E_main_po, theta_deg, phi_deg);
    [E_main_ptd_theta, E_main_ptd_phi] = xyz_to_spherical_components( ...
        E_main_ptd, theta_deg, phi_deg);
    [E_ptd_total_theta, E_ptd_total_phi] = xyz_to_spherical_components( ...
        E_ptd_total, theta_deg, phi_deg);

    reference = max(E_total_abs);
    if reference <= 0
        reference = 1;
    end

    pattern = struct();
    pattern.theta_deg = theta_deg;
    pattern.phi_deg = phi_deg;
    pattern.observation_radius = observation_radius;
    pattern.E_feed = E_feed;
    pattern.E_sub = E_sub;
    pattern.E_main = E_main;
    pattern.E_total = E_total;
    pattern.E_sub_po = E_sub_po;
    pattern.E_sub_ptd = E_sub_ptd;
    pattern.E_main_po = E_main_po;
    pattern.E_main_ptd = E_main_ptd;
    pattern.E_ptd_total = E_ptd_total;
    pattern.E_feed_abs = E_feed_abs;
    pattern.E_sub_abs = E_sub_abs;
    pattern.E_main_abs = E_main_abs;
    pattern.E_total_abs = E_total_abs;
    pattern.E_feed_theta = E_feed_theta;
    pattern.E_sub_theta = E_sub_theta;
    pattern.E_main_theta = E_main_theta;
    pattern.E_total_theta = E_total_theta;
    pattern.E_feed_phi = E_feed_phi;
    pattern.E_sub_phi = E_sub_phi;
    pattern.E_main_phi = E_main_phi;
    pattern.E_total_phi = E_total_phi;
    pattern.E_sub_po_theta = E_sub_po_theta;
    pattern.E_sub_po_phi = E_sub_po_phi;
    pattern.E_sub_ptd_theta = E_sub_ptd_theta;
    pattern.E_sub_ptd_phi = E_sub_ptd_phi;
    pattern.E_main_po_theta = E_main_po_theta;
    pattern.E_main_po_phi = E_main_po_phi;
    pattern.E_main_ptd_theta = E_main_ptd_theta;
    pattern.E_main_ptd_phi = E_main_ptd_phi;
    pattern.E_ptd_total_theta = E_ptd_total_theta;
    pattern.E_ptd_total_phi = E_ptd_total_phi;
    pattern.E_feed_db = db20(E_feed_abs, reference);
    pattern.E_sub_db = db20(E_sub_abs, reference);
    pattern.E_main_db = db20(E_main_abs, reference);
    pattern.E_total_db = db20(E_total_abs, reference);
    pattern.reference = reference;
    pattern.phys = phys;
    pattern.execution = struct('sub_far_field', sub_execution, ...
        'main_far_field', main_execution);
    pattern = ApplyPolarizationBasis(pattern, polarization_basis, phys);

    if ~isempty(output_file)
        plot_pattern(pattern, output_file);
    end
end

function [E_theta, E_phi] = xyz_to_spherical_components(E_xyz, theta_deg, phi_deg)
    theta = theta_deg(:) * pi / 180;
    phi = phi_deg(:) * pi / 180;

    e_theta = [ ...
        cos(theta) .* cos(phi), ...
        cos(theta) .* sin(phi), ...
        -sin(theta)];

    e_phi = [ ...
        -sin(phi), ...
        cos(phi), ...
        zeros(size(phi))];

    E_theta = sum(E_xyz .* e_theta, 2);
    E_phi = sum(E_xyz .* e_phi, 2);
end

function E_feed = direct_feed_far_field(feed, theta_deg, phi_deg, phys, observation_radius)
    theta = theta_deg(:) * pi / 180;
    phi = phi_deg(:) * pi / 180;

    ray_points = [ ...
        observation_radius * ones(size(theta)), ...
        theta, ...
        phi];

    gb = gaussian_beam(feed, ray_points, phys, 'farfield', 4 * pi);
    E_feed = gb.E_xyz;

    feed_position = feed.position(:).';
    k = phys.k;

    for m = 1:numel(theta)
        r_hat = [sin(theta(m)) * cos(phi(m)), ...
                 sin(theta(m)) * sin(phi(m)), ...
                 cos(theta(m))];

        % The feed field is centered at feed.position. gaussian_beam
        % provides the phase for a source at the global origin. The
        % additional factor aligns the feed contribution with the global
        % phase reference used by the patch-current far fields.
        phase = exp(1j * k * dot(r_hat, feed_position));
        E_feed(m, :) = E_feed(m, :) * phase;
    end
end

function value = vector_magnitude(E)
    value = sqrt(sum(abs(E) .^ 2, 2));
end

function value = db20(amplitude, reference)
    floor_value = 1e-300;
    value = 20 * log10(max(amplitude, floor_value) ./ reference);
end

function plot_pattern(pattern, output_file)
    fig = figure('Visible', 'off');
    common_line_width = 1.0;
    plot(pattern.theta_deg, pattern.E_total_co_dbi, 'k-', ...
        'LineWidth', common_line_width);
    hold on;
    plot(pattern.theta_deg, pattern.E_total_cross_dbi, 'm:', ...
        'LineWidth', common_line_width);
    plot(pattern.theta_deg, pattern.E_sub_co_dbi, ...
        'Color', [0.05 0.25 0.75], 'LineStyle', '-', ...
        'LineWidth', common_line_width);
    plot(pattern.theta_deg, pattern.E_sub_cross_dbi, ...
        'Color', [0.00 0.65 0.75], 'LineStyle', ':', ...
        'LineWidth', common_line_width);
    plot(pattern.theta_deg, pattern.E_feed_co_dbi, 'Color', [0.1 0.55 0.1], ...
        'LineStyle', '-', 'LineWidth', common_line_width);
    grid on;
    xlabel('\theta [deg]');
    ylabel('Magnitude [dB]');
    title([pattern.polarization_basis_label, ...
        ' far-field cut, \phi = 0 deg']);
    legend({'total co', 'total cross', 'sub co', 'sub cross', ...
        'direct feed co'}, ...
        'Location', 'southwest');
    apply_pattern_axes(gca, pattern);
    xlim([min(pattern.theta_deg), max(pattern.theta_deg)]);

    [folder_name, ~, ~] = fileparts(output_file);
    if ~isempty(folder_name) && ~exist(folder_name, 'dir')
        mkdir(folder_name);
    end

    print(fig, output_file, '-dpng', '-r150');
    close(fig);
end

function apply_pattern_axes(axis_handle, pattern)
    x_max = max(pattern.theta_deg);
    x_ticks = 0:0.5:x_max;
    if isempty(x_ticks) || x_ticks(end) < x_max
        x_ticks = [x_ticks, x_max];
    end

    y_values = [pattern.E_total_co_dbi(:); pattern.E_feed_co_dbi(:)];
    y_values = y_values(isfinite(y_values));
    if isempty(y_values)
        y_values = [0; 1];
    end

    y_min = 5 * floor(min(y_values) / 5);
    y_max = 5 * ceil(max(y_values) / 5);
    if y_max <= y_min
        y_max = y_min + 5;
    end

    y_ticks = y_min:5:y_max;

    set(axis_handle, ...
        'XTick', x_ticks, ...
        'YTick', y_ticks, ...
        'XMinorTick', 'on', ...
        'YMinorTick', 'on');
    ylim(axis_handle, [y_min, y_max]);

    set_minor_tick_values(axis_handle, x_ticks, y_ticks);
end

function set_minor_tick_values(axis_handle, x_ticks, y_ticks)
    try
        x_minor = minor_tick_values(x_ticks);
        y_minor = minor_tick_values(y_ticks);
        axis_handle.XAxis.MinorTickValues = x_minor;
        axis_handle.YAxis.MinorTickValues = y_minor;
    catch
        % Octave does not expose MinorTickValues. XMinorTick/YMinorTick
        % still gives the intended visual cue there.
    end
end

function values = minor_tick_values(major_ticks)
    values = [];

    for i = 1:(numel(major_ticks) - 1)
        step = (major_ticks(i + 1) - major_ticks(i)) / 5;
        values = [values, major_ticks(i) + step * (1:4)]; %#ok<AGROW>
    end
end

function require_far_field_inputs(model)
    if ~isstruct(model) || ~isfield(model, 'design') || ...
            ~isfield(model, 'phys') || ~isfield(model, 'feed') || ...
            ~isfield(model, 'main') || ...
            ~isfield(model, 'sub')
        error('Input must be a model struct with design, feed, main and sub.');
    end

    feed = model.feed;
    main = model.main;
    sub = model.sub;
    required_feed = {'taper_db', 'deg', 'position'};
    for i = 1:numel(required_feed)
        if ~isfield(feed, required_feed{i})
            error('feed.%s is required for FarFieldPatternCut.', required_feed{i});
        end
    end

    require_surface_matrices('main', main);
    require_surface_matrices('sub', sub);
end

function require_surface_matrices(name, reflector)
    surface = POGetIntegrationSurface(reflector, name);
    required = {'x_global', 'integration_weight', 'current'};
    for i = 1:numel(required)
        if ~isfield(surface, required{i})
            error('%s integration data requires %s.', name, required{i});
        end
    end
    if ~isfield(surface.current, 'j_xyz')
        error('%s integration data requires current.j_xyz.', name);
    end
end
