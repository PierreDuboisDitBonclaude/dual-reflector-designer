function [model, green_data] = GreenSubToMain( ...
        model, calculate_main_incident_e, execution_options)
%GREENSUBTOMAIN Blocked PO propagation from Sub to Main reflector.
%
%   [model, green_data] = GreenSubToMain(model)
%   [model, green_data] = GreenSubToMain(model, true)
%
%   The regular Revision-6 workflow calculates H_inc,main for every Main
%   point in one matrix call and obtains J_main = 2*n_main x H_inc,main.
%   Passing true additionally evaluates the complete electric field.

    if nargin < 2 || isempty(calculate_main_incident_e)
        calculate_main_incident_e = false;
    end
    if nargin < 3
        execution_options = struct();
    end
    if ~isscalar(calculate_main_incident_e) || ...
            ~(islogical(calculate_main_incident_e) || ...
            isnumeric(calculate_main_incident_e))
        error('calculate_main_incident_e must be a logical scalar.');
    end
    calculate_main_incident_e = logical(calculate_main_incident_e);

    require_green_inputs(model);
    main = model.main;
    sub = model.sub;

    [sub_surface, sub_storage] = POGetIntegrationSurface(sub, 'sub');
    [main_surface, main_storage] = POGetIntegrationSurface(main, 'main');
    sub_points = sub_surface.x_global;
    sub_normals = sub_surface.normal_global;
    sub_h_inc = sub_surface.field.H_xyz;
    sub_weight = sub_surface.integration_weight;
    main_points = main_surface.x_global;
    main_normals = main_surface.normal_global;
    ptd_settings = PTDSettings(model);
    sub_self_data = struct('enabled', false);

    if ptd_settings.enabled && ptd_settings.sub_self_illumination_enabled
        sub_self_edges = PTDEdgeGeometry(model, 'sub', ptd_settings);
        sub_self_incident = PTDFeedEdgeIncident( ...
            model, sub_self_edges, ptd_settings);
        [sub_self_fringe, sub_self_build] = PTDBuildFringeSources( ...
            model, 'sub', sub_self_edges, sub_self_incident, ...
            ptd_settings);
        [~, sub_self_h, sub_self_execution] = POGreenPropagation( ...
            sub_points, sub_self_fringe.x_global, ...
            sub_self_fringe.current.j_xyz, ...
            sub_self_fringe.integration_weight, model.phys, false, ...
            execution_options);
        sub_h_inc = sub_h_inc + sub_self_h;
        sub_surface.field.H_xyz = sub_h_inc;
        sub_self_data = struct( ...
            'enabled', true, ...
            'incident_h', sub_self_h, ...
            'edges', sub_self_edges, ...
            'fringe_surface', sub_self_fringe, ...
            'build', sub_self_build, ...
            'execution', sub_self_execution);
    end

    % Physical-optics current on all Sub patches at once.
    sub_current_j = 2 * cross_rows(sub_normals, sub_h_inc);
    sub_surface.current = struct();
    sub_surface.current.j_xyz = sub_current_j;

    % Main observation patches are divided into consecutive blocks. Every
    % block still contains the complete sum over all Sub source patches.
    [main_incident_e, main_incident_h, green_execution] = ...
        POGreenPropagation( ...
        main_points, sub_points, sub_current_j, sub_weight, model.phys, ...
        calculate_main_incident_e, execution_options);

    if ptd_settings.enabled
        ptd_data = PTDSubToMainSommerfeld( ...
            model, sub_surface, main_surface, execution_options, ...
            calculate_main_incident_e);
        main_incident_h = main_incident_h + ...
            ptd_data.main_incident_h_from_sub_ptd;
        if calculate_main_incident_e
            main_incident_e = main_incident_e + ...
                ptd_data.main_incident_e_from_sub_ptd;
        end
        sub_surface.ptd = struct( ...
            'enabled', true, ...
            'settings', ptd_settings, ...
            'edges', ptd_data.sub_edges, ...
            'edge_incident', {ptd_data.sub_edge_incident}, ...
            'fringe_surface', ptd_data.sub_fringe_surface);
        main_surface.ptd = struct( ...
            'enabled', true, ...
            'settings', ptd_settings, ...
            'edges', ptd_data.main_edges, ...
            'edge_incident', {ptd_data.main_edge_incident_cells}, ...
            'fringe_surface', ptd_data.main_fringe_surface, ...
            'edge_incident_diagnostics', ptd_data.main_edge_incident);
    else
        ptd_data = struct('enabled', false);
    end

    main_current_j = 2 * cross_rows(main_normals, main_incident_h);
    main_surface.field = struct();
    main_surface.field.incident_from_sub = struct();
    main_surface.field.incident_from_sub.e_xyz = main_incident_e;
    main_surface.field.incident_from_sub.h_xyz = main_incident_h;
    main_surface.current = struct();
    main_surface.current.j_xyz = main_current_j;

    green_data = struct();
    green_data.sub_points = sub_points;
    green_data.sub_normals = sub_normals;
    green_data.sub_integration_weight = sub_weight;
    green_data.sub_incident_h = sub_h_inc;
    green_data.sub_current_j = sub_current_j;
    green_data.main_points = main_points;
    green_data.main_normals = main_normals;
    green_data.main_incident_e = main_incident_e;
    green_data.main_incident_h = main_incident_h;
    green_data.main_current_j = main_current_j;
    green_data.execution = green_execution;
    green_data.ptd = ptd_data;
    green_data.ptd.sub_self_illumination = sub_self_data;

    main.(main_storage) = main_surface;
    sub.(sub_storage) = sub_surface;
    model.main = main;
    model.sub = sub;
end

function require_green_inputs(model)
    if ~isstruct(model) || ~isfield(model, 'design') || ...
            ~isfield(model, 'phys') || ~isfield(model, 'feed') || ...
            ~isfield(model, 'main') || ~isfield(model, 'sub')
        error('Input must be a model struct with design, feed, main and sub.');
    end

    require_surface_fields('main', model.main, false);
    require_surface_fields('sub', model.sub, true);
end

function require_surface_fields(name, reflector, require_feed_field)
    surface = POGetIntegrationSurface(reflector, name);
    required_fields = {'x_global', 'normal_global', 'integration_weight'};
    for i = 1:numel(required_fields)
        if ~isfield(surface, required_fields{i})
            error('%s integration data requires %s for GreenSubToMain.', ...
                name, required_fields{i});
        end
    end
    if isempty(surface.x_global)
        error('%s integration point matrix is empty.', name);
    end

    if require_feed_field && ...
            (~isfield(surface, 'field') || ~isfield(surface.field, 'H_xyz'))
        error('Sub integration data requires field.H_xyz.');
    end
end

function c = cross_rows(a, b)
    if size(a, 1) == 1 && size(b, 1) > 1
        a = repmat(a, size(b, 1), 1);
    elseif size(b, 1) == 1 && size(a, 1) > 1
        b = repmat(b, size(a, 1), 1);
    end

    c = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end
