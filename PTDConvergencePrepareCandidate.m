function state = PTDConvergencePrepareCandidate( ...
        base_model, counts, execution_options)
%PTDCONVERGENCEPREPARECANDIDATE Build only the PTD-dependent near-field state.
%
%   The converged PO currents in base_model are retained. This function
%   evaluates the Sub-edge correction on the Main surface and Main edges,
%   then stores the induced Main-current increment separately.

    if nargin < 3
        execution_options = struct();
    end
    counts = validate_counts(counts);
    require_base_model(base_model);

    model = base_model;
    if ~isfield(model, 'po') || ~isstruct(model.po)
        model.po = struct();
    end
    if ~isfield(model.po, 'ptd') || ~isstruct(model.po.ptd)
        model.po.ptd = struct();
    end
    model.po.ptd.enabled = true;
    model.po.ptd.sub_outer_edge_points = counts(1);
    model.po.ptd.main_outer_edge_points = counts(2);
    model.po.ptd.main_inner_edge_points = counts(3);
    settings = PTDSettings(model);

    [sub_surface, sub_storage] = ...
        POGetIntegrationSurface(model.sub, 'sub');
    [main_surface, main_storage] = ...
        POGetIntegrationSurface(model.main, 'main');
    base_main_current = main_surface.current.j_xyz;

    start_time = tic;
    ptd_data = PTDSubToMainSommerfeld( ...
        model, sub_surface, main_surface, execution_options, false);
    delta_main_current = 2 .* cross_rows( ...
        main_surface.normal_global, ...
        ptd_data.main_incident_h_from_sub_ptd);

    sub_surface.ptd = struct( ...
        'enabled', true, ...
        'settings', settings, ...
        'edges', ptd_data.sub_edges, ...
        'edge_incident', {ptd_data.sub_edge_incident}, ...
        'fringe_surface', ptd_data.sub_fringe_surface);
    main_surface.ptd = struct( ...
        'enabled', true, ...
        'settings', settings, ...
        'edges', ptd_data.main_edges, ...
        'edge_incident', {ptd_data.main_edge_incident_cells}, ...
        'fringe_surface', ptd_data.main_fringe_surface, ...
        'edge_incident_diagnostics', ptd_data.main_edge_incident);

    delta_main_surface = struct();
    delta_main_surface.x_global = main_surface.x_global;
    delta_main_surface.integration_weight = ...
        main_surface.integration_weight;
    delta_main_surface.current = struct();
    delta_main_surface.current.j_xyz = delta_main_current;
    combined_main_surface = main_surface;
    combined_main_surface.current.j_xyz = ...
        base_main_current + delta_main_current;

    model.sub.(sub_storage) = sub_surface;
    model.main.(main_storage) = combined_main_surface;

    state = struct();
    state.counts = counts;
    state.model = model;
    state.settings = settings;
    state.delta_main_surface = delta_main_surface;
    state.sub_edge_point_count = sum([ptd_data.sub_edges.point_count]);
    state.main_edge_point_count = sum([ptd_data.main_edges.point_count]);
    state.main_surface_point_count = size(main_surface.x_global, 1);
    state.elapsed_near_s = toc(start_time);
end

function counts = validate_counts(counts)
    if ~isnumeric(counts) || numel(counts) ~= 3 || ...
            any(~isfinite(counts(:))) || any(counts(:) < 1) || ...
            any(counts(:) ~= round(counts(:)))
        error(['PTD counts must contain three positive integers: ', ...
            'Sub, Main outer and Main inner.']);
    end
    counts = reshape(counts, 1, 3);
end

function require_base_model(model)
    if ~isstruct(model) || ~isfield(model, 'phys') || ...
            ~isfield(model, 'sub') || ~isfield(model, 'main')
        error('A converged PO model is required for PTD convergence.');
    end
    sub_surface = POGetIntegrationSurface(model.sub, 'sub');
    main_surface = POGetIntegrationSurface(model.main, 'main');
    if ~isfield(sub_surface, 'current') || ...
            ~isfield(sub_surface.current, 'j_xyz') || ...
            ~isfield(main_surface, 'current') || ...
            ~isfield(main_surface.current, 'j_xyz')
        error('The PTD convergence base model requires PO currents.');
    end
end

function c = cross_rows(a, b)
    c = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end
