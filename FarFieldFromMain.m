function [E_main, execution, components] = FarFieldFromMain( ...
        main, theta_deg, phi_deg, phys, observation_radius, execution_options)
%FARFIELDFROMMAIN Blocked far field of all Main-reflector currents.

    if nargin < 5 || isempty(observation_radius)
        observation_radius = 1;
    end
    if nargin < 6
        execution_options = struct();
    end

    surface = POGetIntegrationSurface(main, 'main');
    require_surface_data(surface, 'main');
    [E_po, po_execution] = POFarFieldPropagation( ...
        surface, theta_deg, phi_deg, phys, observation_radius, ...
        execution_options);
    [E_ptd, ptd_execution] = PTDFarFieldContribution( ...
        main, theta_deg, phi_deg, phys, observation_radius, ...
        execution_options);
    E_main = E_po + E_ptd;
    components = struct('po', E_po, 'ptd', E_ptd);
    execution = po_execution;
    execution.po = po_execution;
    execution.ptd = ptd_execution;
end

function require_surface_data(surface, name)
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
