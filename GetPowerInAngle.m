function [power_in_angle, convergence] = GetPowerInAngle( ...
    taper_db, theta_half_deg, radius, phys, initial_N, max_refinements, ...
    verbose, beam_half_angle_deg, target_power)
%GETPOWERINANGLE Integrate Gaussian-beam power inside a half angle.
%
%   power_in_angle = GetPowerInAngle(taper_db, theta_half_deg, radius, phys)
%
%   [power_in_angle, convergence] = GetPowerInAngle( ...
%       taper_db, theta_half_deg, radius, phys, initial_N, max_refinements)
%
%   A transformed Clenshaw-Curtis grid covers only
%
%       0 <= theta <= theta_half.
%
%   Therefore, the existing get_power function integrates only this angular
%   region without requiring any modification. The Clenshaw-Curtis endpoint
%   lies exactly at theta_half for every N.
%
%   The convergence test starts at initial_N and doubles N until the
%   relative power change is smaller than 1e-6.
%
%   An optional eighth input separates the Gaussian-beam taper angle from
%   the integration limit:
%
%       GetPowerInAngle(..., verbose, beam_half_angle_deg)
%
%   Example:
%
%       phys = gen_phys(2e9);
%       [P, result] = GetPowerInAngle(-12, 55, 1, phys);

    if nargin < 5 || isempty(initial_N)
        initial_N = 32;
    end

    if nargin < 6 || isempty(max_refinements)
        max_refinements = 4;
    end

    if nargin < 7 || isempty(verbose)
        verbose = true;
    end

    if nargin < 8 || isempty(beam_half_angle_deg)
        beam_half_angle_deg = theta_half_deg;
    end

    validate_inputs( ...
        taper_db, theta_half_deg, radius, phys, initial_N, max_refinements);

    if ~isscalar(beam_half_angle_deg) || ~isfinite(beam_half_angle_deg) || ...
            beam_half_angle_deg <= 0 || beam_half_angle_deg > 180
        error('beam_half_angle_deg must be in the interval (0, 180].');
    end

    if nargin<9, target_power=[]; end  % preserve historical raw-watt API
    scale=GaussianFeedScale(taper_db,beam_half_angle_deg,phys,4*pi);
    if ~isempty(target_power) && (~isreal(target_power) || ~isscalar(target_power) || ...
            ~isfinite(target_power) || target_power<=0)
        error('DRD:GaussianPower','target_power must be a positive finite scalar or empty.');
    end
    relative_tolerance = 1e-6;
    if abs(scale.kb)>128
        % Integrate the same angular power analytically when a finite
        % full-sphere grid would undersample the narrow lobe.
        inv_x=0.5/abs(scale.kb);
        q=(2*sin(theta_half_deg*(pi/360))^2)/inv_x;
        if scale.kb>0
            fraction=(gammainc(q,1)-inv_x*gammainc(q,2)+ ...
                (0.5*inv_x^2)*gammainc(q,3))/(1-inv_x+0.5*inv_x^2);
            log_fraction=log(fraction);
        else
            u=(2*sin((180-theta_half_deg)*(pi/360))^2)/inv_x;
            % Integrate from u to u+q without subtracting two tiny tails.
            if u>1e150
                log_fraction=2*log(u)-log(2)+log(gammainc(q,1))-u;
            else
                log_fraction=log(0.5*u^2*gammainc(q,1)+u*gammainc(q,2)+gammainc(q,3))-u;
            end
        end
        if isempty(target_power), log_total=scale.log_unnormalized_power; else, log_total=log(target_power); end
        power_in_angle=exp(log_total+log_fraction);
        if ~isfinite(power_in_angle)
            error('DRD:GaussianRange','Unnormalized cap power exceeds numeric range; specify target_power.');
        end
        convergence=struct('converged',true,'method','analytic_gaussian_cap','refinements',0, ...
            'N',0,'power',power_in_angle,'relative_change',NaN,'relative_tolerance',relative_tolerance, ...
            'theta_endpoint_deg',theta_half_deg,'beam_half_angle_deg',beam_half_angle_deg);
        return;
    end

    N_history = zeros(max_refinements, 1);
    power_history = zeros(max_refinements, 1);
    relative_change_history = NaN(max_refinements, 1);
    theta_endpoint_history_deg = zeros(max_refinements, 1);

    previous_power = NaN;
    converged = false;
    N = initial_N;

    for refinement = 1:max_refinements

        % #################################################################
        % # TRANSFORMED CLENSHAW-CURTIS GRID
        % #################################################################

        angle_grid = generate_grid_in_angle(N, theta_half_deg);

        % #################################################################
        % # GAUSSIAN FIELD AND POWER INSIDE THE HALF ANGLE
        % #################################################################

        gaussian_beam = gaussian_far( ...
            taper_db, beam_half_angle_deg, radius, phys, angle_grid,target_power);

        current_power = get_power(gaussian_beam, angle_grid, radius);

        N_history(refinement) = N;
        power_history(refinement) = current_power;
        theta_endpoint_history_deg(refinement) = ...
            angle_grid.theta(end) * 180 / pi;

        if refinement > 1
            relative_change = ...
                abs(current_power - previous_power) / abs(current_power);
            relative_change_history(refinement) = relative_change;

            if verbose
                fprintf(['N = %d, theta endpoint = %.15g deg, ', ...
                         'power = %.15g W, relative change = %.3e\n'], ...
                         N, theta_endpoint_history_deg(refinement), ...
                         current_power, relative_change);
            end

            if relative_change < relative_tolerance
                converged = true;
                break;
            end
        else
            if verbose
                fprintf(['N = %d, theta endpoint = %.15g deg, ', ...
                         'power = %.15g W\n'], ...
                         N, theta_endpoint_history_deg(refinement), current_power);
            end
        end

        previous_power = current_power;
        N = 2 * N;

        clear gaussian_beam angle_grid;
    end

    used_entries = 1:refinement;
    power_in_angle = power_history(refinement);

    convergence.converged = converged;
    convergence.relative_tolerance = relative_tolerance;
    convergence.refinements = refinement;
    convergence.N = N_history(used_entries);
    convergence.power = power_history(used_entries);
    convergence.relative_change = relative_change_history(used_entries);
    convergence.theta_endpoint_deg = ...
        theta_endpoint_history_deg(used_entries);
    convergence.beam_half_angle_deg = beam_half_angle_deg;

    if converged && verbose
        fprintf('Relative convergence tolerance %.3e reached.\n', ...
            relative_tolerance);
    elseif ~converged
        warning(['GetPowerInAngle did not reach convergence within ', ...
                 '%d refinements.'], max_refinements);
    end
end


function grid = generate_grid_in_angle(N, theta_half_deg)
%GENERATE_GRID_IN_ANGLE Create a Clenshaw-Curtis grid on a spherical cap.
%
%   The original Clenshaw-Curtis nodes x and weights w cover [-1, 1].
%   They are transformed to
%
%       cos(theta_half) <= mu <= 1,
%
%   where mu = cos(theta). The transformed endpoint mu = cos(theta_half)
%   guarantees that theta_half is represented exactly by a grid endpoint.

    ps = 2 * N + 1;
    ts = 2 * N + 2;

    [x, w] = clenshaw_curtis_weights(ts);

    theta_half = theta_half_deg * pi / 180;

    % #####################################################################
    % # LINEAR CLENSHAW-CURTIS INTERVAL TRANSFORMATION
    % #####################################################################

    interval_scale = sin(theta_half/2)^2;
    half_chord = sqrt(max(0,(1-x)/2))*sin(theta_half/2);
    theta = 2*asin(min(1,half_chord));
    mu = cos(theta);
    wmu = interval_scale * w;

    % #####################################################################
    % # GRID STRUCTURE ANALOGOUS TO GEN_GRID
    % #####################################################################

    dphi = 2 * pi / ps;
    dmu = 2*interval_scale / (ts - 1);
    phi = (0:ps-1).' * dphi;

    [mu_grid, phi_grid] = meshgrid(mu, phi);
    theta_grid = repmat(theta(:).',numel(phi),1);
    theta_grid_lin = theta_grid(:).';
    mu_grid_lin = mu_grid(:).';
    phi_grid_lin = phi_grid(:).';

    grid.MN0 = N + 1;
    grid.M = 2 * N + 1;
    grid.N = N;
    grid.ts = ts;
    grid.theta = theta;
    grid.theta_grid = theta_grid;
    grid.theta_grid_lin = theta_grid_lin;
    grid.mu = mu;
    grid.mu_grid = mu_grid;
    grid.mu_grid_lin = mu_grid_lin;
    grid.dmu = dmu;
    grid.wmu = wmu;
    grid.ps = ps;
    grid.phi = phi;
    grid.phi_grid = phi_grid;
    grid.phi_grid_lin = phi_grid_lin;
    grid.dphi = dphi;
    grid.name = 'cc_angle';
    grid.theta_half = theta_half;
    grid.theta_half_deg = theta_half_deg;
end


function validate_inputs( ...
    taper_db, theta_half_deg, radius, phys, initial_N, max_refinements)

    if ~isscalar(taper_db) || ~isfinite(taper_db)
        error('taper_db must be a finite scalar.');
    end

    if ~isscalar(theta_half_deg) || ~isfinite(theta_half_deg) || ...
            theta_half_deg <= 0 || theta_half_deg > 180
        error('theta_half_deg must be in the interval (0, 180].');
    end

    if ~isscalar(radius) || ~isfinite(radius) || radius <= 0
        error('radius must be a positive finite scalar.');
    end

    if ~isstruct(phys) || ~isfield(phys, 'k') || ...
            ~isfield(phys, 'eta_0_admit')
        error('phys must be a structure returned by gen_phys.');
    end

    if ~isscalar(initial_N) || initial_N < 1 || initial_N ~= fix(initial_N)
        error('initial_N must be a positive integer.');
    end

    if ~isscalar(max_refinements) || max_refinements < 2 || ...
            max_refinements ~= fix(max_refinements)
        error('max_refinements must be an integer greater than or equal to 2.');
    end
end
