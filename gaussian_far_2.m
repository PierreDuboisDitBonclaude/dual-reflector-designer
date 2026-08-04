function gb = gaussian_far_2(A, theta_beam, varargin)
%GAUSSIAN_FAR_2 Backward-compatible Gaussian far-field entry point.
%
%   New code should call gaussian_beam with a model.feed struct. This
%   wrapper preserves the historical signatures and x-linear polarization.

    target_power = 4 * pi;

    if nargin == 4 || nargin == 5
        ray_points = varargin{1};
        phys = varargin{2};
        if nargin == 5
            target_power = varargin{3};
        end
        if size(ray_points, 2) ~= 3
            error('ray_points must be an Nx3 matrix with columns [r, theta, phi].');
        end
    elseif nargin == 6 || nargin == 7
        r = varargin{1};
        theta = varargin{2};
        phi = varargin{3};
        phys = varargin{4};
        if nargin == 7
            target_power = varargin{5};
        end
        ray_points = [r(:), theta(:), phi(:)];
    else
        error(['Use gaussian_far_2(A, theta_beam, ray_points, phys) ', ...
            'or gaussian_far_2(A, theta_beam, r, theta, phi, phys).']);
    end

    feed = struct( ...
        'taper_db', A, ...
        'deg', theta_beam, ...
        'field_model', 'gaussian_farfield', ...
        'polarization', 'linear_x');
    gb = gaussian_beam(feed, ray_points, phys, 'farfield', target_power);
end
