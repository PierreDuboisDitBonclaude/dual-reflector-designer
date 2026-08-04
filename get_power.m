function [power, poynting_radial] = get_power(field, sphere_grid, radius)
%GET_POWER Integrate radial electromagnetic power over a sphere.
%
%   power = get_power(field, sphere_grid, radius)
%
%   The spherical grid is integrated in phi with its uniform spacing and
%   in mu = cos(theta) with the quadrature weights stored in sphere_grid.

    if ~isstruct(field)
        poynting_radial = abs(field).^2;
        power = sum(poynting_radial(:));
        return;
    end

    if nargin < 2 || isempty(sphere_grid)
        sphere_grid = field.grid;
    end

    if nargin < 3 || isempty(radius)
        radius = field.r;
    end

    required_fields = {'E_theta', 'E_phi', 'H_theta', 'H_phi'};
    for k = 1:numel(required_fields)
        if ~isfield(field, required_fields{k})
            error('field must contain %s.', required_fields{k});
        end
    end

    % Time-averaged radial Poynting-vector component:
    % S_r = 1/2 Re{E_theta H_phi* - E_phi H_theta*}.
    poynting_radial = 0.5 * real( ...
        field.E_theta .* conj(field.H_phi) - ...
        field.E_phi .* conj(field.H_theta));

    if size(poynting_radial, 2) ~= numel(sphere_grid.wmu)
        error('Grid weights do not match the theta dimension of the field.');
    end

    phi_integral = sum(poynting_radial, 1) * sphere_grid.dphi;
    power = radius^2 * sum(phi_integral(:) .* sphere_grid.wmu(:));
end
